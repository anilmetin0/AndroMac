// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import Combine
import SwiftUI

/// What is under way on the phones: a timer, a route, a delivery (PROTOCOL §5 `live`). Each one
/// comes up in the menu bar by itself and leaves when it is over.
///
/// Not ActivityKit: it starts an activity only for an app in the foreground, and only from macOS 27.3.
@MainActor @Observable
final class LiveActivities {

    static let shared = LiveActivities()

    struct Item: Identifiable, Equatable {
        let peer: String
        var activity: LiveActivity
        var id: String { peer + "\n" + activity.id }
    }

    /// The switch in Settings. What the phones sent is kept while it is off: a running timer is a
    /// single message, so nothing would bring it back when the switch is turned on again.
    var enabled: Bool { SharedSettings.shared[.live] }
    func switched() { draw(); SystemPlayer.shared.refresh() }
    /// Off keeps them in the panel only.
    var inMenuBar = Store.shared.liveInMenuBar { didSet { Store.shared.liveInMenuBar = inMenuBar; switched() } }
    /// Every app that has shown one, by package, and the ones switched off in Settings.
    private(set) var apps = Store.shared.liveApps { didSet { Store.shared.liveApps = apps } }
    var off = Store.shared.liveOff { didSet { Store.shared.liveOff = off; draw() } }
    /// The newest first; an update keeps its place.
    private var all: [Item] = []
    /// A call comes twice while the phone is also a Bluetooth headset's phone: that one brings its sound.
    var items: [Item] {
        guard enabled else { return [] }
        return all.filter { item in
            !off.contains(item.activity.pkg) && !isOff(item.peer)
                && !(item.activity.call != nil && BluetoothCalls.shared.shows(item.activity.pkg, on: item.peer))
        }
    }
    /// A phone whose alerts are off brings nothing up here either. The panel still has its call and its player.
    func isOff(_ peer: String) -> Bool { Store.shared.alerts(from: peer) == "off" }
    /// The phones that say they have a call, ringing or under way.
    var inCall: Set<String> { Set(all.lazy.filter { $0.activity.call != nil }.map(\.peer)) }
    /// Hidden from the menu bar until they are over. The panel still lists them.
    private var hidden = Set<String>()
    var shown: [Item] { inMenuBar ? items.filter { !hidden.contains($0.id) } : [] }

    /// What a phone plays, after whatever is under way: the capsule shows its cover, the island the
    /// panel's own player. The panel itself has that card anyway.
    struct Music: Equatable {
        let peer: String
        let pkg: String
        let title: String
        let art: Data?
    }
    var musicOn = Store.shared.liveMusic { didSet { Store.shared.liveMusic = musicOn; switched() } }
    private var playing: Music?
    private var musicHidden = false
    /// From macOS 27.3 the menu bar has a capsule of its own for what plays (`SystemPlayer`).
    private static let systemHasIt = if #available(macOS 27.3, *) { !DemoMode.isOn } else { false }
    var music: Music? { !Self.systemHasIt && enabled && musicOn && inMenuBar && !musicHidden ? playing : nil }
    @ObservationIgnored private var watching: AnyCancellable?
    @ObservationIgnored private var pausing: Task<Void, Never>?

    /// Called once at launch: follows the players of the connected phones.
    func followMusic() {
        watching = AppState.shared.$devices.merge(with: AppState.shared.mediaChanged)
            .map { devices -> Music? in
                devices.first { $0.controls.media?.playing == true && !LiveActivities.shared.isOff($0.id) }.flatMap { phone in
                    phone.controls.media.map { Music(peer: phone.id, pkg: $0.pkg, title: $0.title, art: $0.art) }
                }
            }
            .removeDuplicates()
            .sink { music in MainActor.assumeIsolated { LiveActivities.shared.plays(music) } }
    }

    private func plays(_ music: Music?) {
        pausing?.cancel()
        if let music {
            playing = music
            return draw()
        }
        // Between two songs a player says "paused" for a moment, and a pause from the island must
        // leave its Play button there for a while.
        pausing = Task { [weak self] in
            try? await Task.sleep(for: .seconds(20), tolerance: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            playing = nil
            musicHidden = false
            draw()
        }
    }

    /// A call over Bluetooth comes before everything else.
    struct Call: Equatable {
        let name: String
        let ringing: Bool
        let since: Date?

        func label(at now: Date) -> String {
            if ringing { return String(localized: "Incoming call") }
            guard let since else { return String(localized: "Calling…") }
            let passed = Duration.seconds(max(0, Int(now.timeIntervalSince(since))))
            return passed.formatted(.time(pattern: passed < .seconds(3600) ? .minuteSecond : .hourMinuteSecond))
        }
    }
    /// Since when the call shown over Bluetooth has been going on, as its phone's notification counts it.
    var callStart: Date? {
        all.lazy.compactMap { item -> Date? in
            guard item.activity.call == .ongoing, case .running(let zero, false) = item.activity.timer,
                  BluetoothCalls.shared.shows(item.activity.pkg, on: item.peer) else { return nil }
            return zero
        }.first
    }
    private var callHidden = false
    var call: Call? {
        let calls = BluetoothCalls.shared
        guard enabled, inMenuBar, !callHidden, calls.busy, !calls.isOff else { return nil }
        return Call(name: calls.who, ringing: calls.incoming, since: calls.startedAt)
    }

    /// Opens the island. False where there is no capsule for it to grow from. `byItself`: nobody asked for it.
    @discardableResult
    func openIsland(byItself: Bool = false) -> Bool {
        guard call != nil || shown.contains(where: { $0.activity.call != nil || $0.activity.alarm }) else { return false }
        menuItem.openSoon(byItself: byItself)
        return true
    }

    /// Nobody has picked up yet, neither here nor on the phone.
    var ringing: Bool { call?.ringing == true || shown.contains { $0.activity.call == .ringing } }
    /// The island has opened for the call that rings, as a call of an iPhone opens on the Mac: it needs no banner.
    @ObservationIgnored private var ringsOnIsland = false

    /// Whether that is the call of this phone; nil for the one over Bluetooth.
    func ringsOnIsland(from peer: String?) -> Bool {
        guard ringsOnIsland else { return false }
        guard let peer else { return call?.ringing == true }
        return shown.contains { $0.peer == peer && $0.activity.call == .ringing }
    }

    func rang(quiet: Bool) {
        ringsOnIsland = !quiet && !Snooze.active && !DoNotDisturb.macIsFocused && openIsland(byItself: true)
    }

    /// The call answered here, until it has begun and can be brought to this Mac. It may be over instead, and a dialer
    /// uses one notification for all of its calls.
    @ObservationIgnored private var answered: (id: String, at: Date)?

    /// A button of a notification, on its banner or its card.
    func pressed(_ index: Int, of id: String, from peer: String) {
        guard let item = all.first(where: { $0.peer == peer && $0.activity.id == id }), item.activity.call == .ringing,
              item.activity.actions.contains(where: { $0.index == index && $0.call == .answer }) else { return }
        answered = (item.id, Date())
        // Only a call that rings over Bluetooth too: one in WhatsApp, say, stays on the phone.
        if BluetoothCalls.shared.incoming, BluetoothCalls.shared.isPhone(peer) {
            CallVoice.shared.bring(from: AppState.shared.devices.first { $0.id == peer && !$0.remote }, answering: true)
        }
        openIsland()
    }

    /// Calendars mostly remind 10 or 15 minutes ahead; a clock announces an alarm hours before, and
    /// for that long it would only stand in the menu bar.
    private static let lead: TimeInterval = 15 * 60
    /// What a phone has announced, until it begins.
    @ObservationIgnored private var coming: [String: Task<Void, Never>] = [:]

    /// An ordinary notification that says when something begins gets a quiet card for the last minutes
    /// before it. Nil takes it back.
    func expect(_ activity: LiveActivity?, id: String, from peer: String) {
        let key = peer + "\n" + id
        coming.removeValue(forKey: key)?.cancel()
        // One that stays is updated in place: taken away first, it closed an open island and undid Hide.
        if (activity?.starts?.timeIntervalSinceNow ?? .infinity) > Self.lead { drop { $0.id == key && $0.activity.starts != nil } }
        guard let activity, let starts = activity.starts,
              coming.keys.count(where: { $0.hasPrefix(peer + "\n") }) < Self.perPhone else { return }
        coming[key] = Task { [weak self] in
            let wait = starts.timeIntervalSinceNow - Self.lead
            if wait > 0 { try? await Task.sleep(for: .seconds(wait), tolerance: .seconds(1)) }
            guard !Task.isCancelled else { return }
            self?.arrived(activity, from: peer)
            try? await Task.sleep(for: .seconds(max(starts.timeIntervalSinceNow, 0)))
            guard !Task.isCancelled else { return }
            self?.expect(nil, id: id, from: peer)
        }
    }

    @ObservationIgnored private lazy var menuItem = LiveMenuItem()
    @ObservationIgnored private var ticker: Task<Void, Never>?
    /// What a phone may hold here; the oldest goes first.
    private static let perPhone = 8
    /// A phone's own word for its apps; no more of it than a list can show.
    private static let maxApps = 60

    private init() {
        // The count stands still while the display sleeps; see [draw].
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main
        ) { _ in MainActor.assumeIsolated { LiveActivities.shared.draw() } }
    }

    func arrived(_ activity: LiveActivity, from peer: String) {
        let item = Item(peer: peer, activity: activity)
        if !activity.pkg.isEmpty, apps[activity.pkg] != activity.app, apps.count < Self.maxApps { apps[activity.pkg] = activity.app }
        // The alarm a notification announced rings now.
        if activity.starts == nil { coming.removeValue(forKey: item.id)?.cancel() }
        var index = all.firstIndex { $0.id == item.id }
        let before = index.map { all[$0] }
        // A timer that is over begins to ring under the same id.
        let rings = activity.alarm && index.map { all[$0].activity.alarm } != true
        if rings, let old = index { all.remove(at: old); index = nil }
        if rings { hidden.remove(item.id) }
        if let index {
            all[index] = item
        } else {
            // Newest first, a call before everything else and an alarm after it. What only comes up is last.
            all.insert(item, at: activity.call != nil ? 0 : activity.starts != nil ? all.count
                : all.firstIndex { $0.activity.call == nil && (activity.alarm || !$0.activity.alarm) } ?? all.count)
            if all.count(where: { $0.peer == peer }) > Self.perPhone,
               let last = all.lastIndex(where: { $0.peer == peer }) { hidden.remove(all.remove(at: last).id) }
            if !DemoMode.isOn { _ = IconCache.shared.cachedURLOrRequest(activity.pkg, from: peer) }
            // It may have begun as an ordinary notification ("Order received"). A ringing call stays one too.
            if activity.call == nil, activity.starts == nil, items.contains(where: { $0.id == item.id }) {
                NotificationMirror.shared.remove(activity.id, from: peer)
            }
        }
        if activity.call == .ongoing, let start = callStart { BluetoothCalls.shared.began(start) }
        if activity.call == .ongoing, let begun = answered, begun.id == item.id {
            answered = nil
            if -begun.at.timeIntervalSinceNow < 15 { CallVoice.shared.bring(from: AppState.shared.devices.first { $0.id == peer && !$0.remote }) }
        }
        let quiet = !AppModes.shared.showsBanner(activity.pkg) || AppModes.shared.isQuiet(activity.pkg)
            || ["history", "off"].contains(Store.shared.alerts(from: peer))
        let calls = activity.call == .ringing && before?.activity.call != .ringing && shown.contains { $0.id == item.id }
        draw()
        if rings, !Snooze.active, !quiet { openIsland(byItself: true) }
        if calls { rang(quiet: quiet || DoNotDisturb.shared.isQuiet(peer)) }
    }

    func clear() { apps = [:]; off = [] }

    func removed(_ id: String, from peer: String) { drop { $0.peer == peer && $0.activity.id == id } }
    func sessionEnded(_ peer: String) {
        for key in coming.keys where key.hasPrefix(peer + "\n") { coming.removeValue(forKey: key)?.cancel() }
        drop { $0.peer == peer }
    }

    /// Not with every session that ends: a phone that dials again keeps its player, and says nothing new about it.
    func phoneLeft(_ peer: String) {
        guard playing?.peer == peer else { return }
        pausing?.cancel()
        playing = nil
        musicHidden = false
        draw()
    }

    private func drop(_ over: (Item) -> Bool) {
        guard all.contains(where: over) else { return }
        all.removeAll(where: over)
        hidden.formIntersection(all.map(\.id))
        draw()
    }

    func hide() {
        hidden.formUnion(items.map(\.id))
        musicHidden = playing != nil
        callHidden = BluetoothCalls.shared.busy
        draw()
    }

    /// Redraw the menu bar item, and once a second only while it shows a running timer that
    /// someone can see: not under the phone's own chip text, and not with the display asleep.
    func draw() {
        guard !DemoMode.isOn else { return }
        ticker?.cancel()
        ticker = nil
        let shown = shown
        if !BluetoothCalls.shared.busy { callHidden = false }
        if !ringing { ringsOnIsland = false }
        let call = call
        menuItem.show(shown, music: music, call: call)
        if let since = call?.since {
            guard CGDisplayIsAsleep(CGMainDisplayID()) == 0 else { return }
            let passed = Date().timeIntervalSince(since)
            ticker = Task { [weak self] in
                try? await Task.sleep(for: .seconds(1 - passed.truncatingRemainder(dividingBy: 1)), tolerance: .milliseconds(50))
                if !Task.isCancelled { self?.draw() }
            }
            return
        }
        guard call == nil, let first = shown.first?.activity, first.short.isEmpty, let wait = first.nextTick(after: Date()),
              CGDisplayIsAsleep(CGMainDisplayID()) == 0 else { return }
        ticker = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait), tolerance: .milliseconds(50))
            if !Task.isCancelled { self?.draw() }
        }
    }
}

private extension LiveActivity {
    func label(at now: Date) -> String {
        if call == .ringing { return String(localized: "Incoming call") }
        if let left = minutesLeft(at: now) { return String(localized: "\(left) min") }
        return compact(at: now) { String(localized: "\($0)%") }
    }
}

/// The Mac's own live activity in the menu bar: a dark capsule with the app's icon and the few
/// characters that matter, a small one for what else is under way, and an arrow in a light capsule
/// while the island is open.
///
/// A picture, not a SwiftUI view in the button: the menu bar copies the item to the other displays
/// on every redraw, the copy laid the view out, and that asked for the next redraw (55% CPU).
private struct LiveCapsule {
    var text = ""
    var timed = false
    var progress: Double?
    /// Music: the cover, and the bars of a player where the text would be.
    var wave = false
    var call = false
    var icon: NSImage?
    /// The only other activity's icon, when it is another app's; else how many there are.
    var second: NSImage?
    var more = ""
    /// 0...1, on the way between closed and open, and between gone and there. `joined`: the small
    /// capsule, which comes out from behind the main one.
    var open: CGFloat = 0
    var visible: CGFloat = 0
    var joined: CGFloat = 1
    /// Open, macOS 27 lays its own plate under the whole item; one of ours in it made two.
    var ownPlate = true

    var both: Bool { second != nil || !more.isEmpty }

    private static let side: CGFloat = 16, gap: CGFloat = 5
    /// Icons are round and share their centre with the capsule's round end.
    private static var inset: CGFloat { (height - side) / 2 }
    private static let orange = NSColor(srgbRed: 1, green: 0.624, blue: 0.039, alpha: 1)
    static var height: CGFloat { min(22, NSStatusBar.system.thickness - 2) }

    /// Nothing but its place on the way changed: no new layout, no new label.
    func same(as other: LiveCapsule) -> Bool {
        text == other.text && timed == other.timed && progress == other.progress && wave == other.wave && call == other.call && icon === other.icon
            && second === other.second && more == other.more
    }

    /// A name or an app's own words longer than this end in "…": the menu bar has other things in it.
    private static let textRoom: CGFloat = 72
    /// Open it holds only the arrow, in a capsule as wide as the Mac's own.
    private static let openWidth: CGFloat = 46
    /// The progress ring's outer width.
    private static let ring: CGFloat = 12.5

    private static func string(_ text: String, _ size: CGFloat, _ color: NSColor) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .medium), .foregroundColor: color])
    }

    /// How wide the main capsule is; the island grows out of it.
    var mainWidth: CGFloat {
        let icon = Self.inset + Self.side
        if wave { return icon + Self.gap + 16 + 7 }
        if progress != nil { return icon + Self.gap + Self.ring / 2 + Self.height / 2 }
        if !text.isEmpty { return icon + Self.gap + min(ceil(Self.string(text, 13, .white).size().width), Self.textRoom) + 8 }
        return Self.height
    }

    var image: NSImage {
        let height = Self.height, main = mainWidth
        let extra = !both ? 0
            : second != nil ? height : max(height, ceil(Self.string(more, 11, .white).size().width) + 10)
        let beside = extra > 0 ? (4 + extra) * joined : 0
        let size = NSSize(width: main + beside, height: height)
        // Narrower while it is open, about the middle: the menu bar around it stays still.
        let width = ownPlate ? main - max(main - Self.openWidth, 0) * open : main, start = (main - width) / 2
        return NSImage(size: size, flipped: false) { [self] rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            func layer(_ alpha: CGFloat, scale: CGFloat, about middle: CGPoint, _ draw: () -> Void) {
                guard alpha > 0.01 else { return }
                context.saveGState()
                context.translateBy(x: middle.x, y: middle.y)
                context.scaleBy(x: scale, y: scale)
                context.translateBy(x: -middle.x, y: -middle.y)
                context.setAlpha(alpha)
                context.beginTransparencyLayer(auxiliaryInfo: nil)
                draw()
                context.endTransparencyLayer()
                context.restoreGState()
            }
            layer(visible, scale: 0.4 + 0.6 * visible, about: CGPoint(x: rect.midX, y: rect.midY)) {
                if extra > 0 {
                    // A drop leaving the main capsule: whole all the way, hidden only where that one covers it.
                    context.saveGState()
                    let outside = NSBezierPath(rect: rect)
                    outside.append(NSBezierPath(roundedRect: NSRect(x: start, y: 0, width: width, height: height), xRadius: height / 2, yRadius: height / 2))
                    outside.windingRule = .evenOdd
                    outside.addClip()
                    layer(ownPlate ? 1 : 1 - open, scale: 1, about: .zero) {
                        self.bubble(in: NSRect(x: start + width + 4 - (1 - joined) * (4 + extra), y: 0, width: extra, height: height))
                    }
                    context.restoreGState()
                }
                let box = NSRect(x: start, y: 0, width: width, height: height)
                NSColor.black.withAlphaComponent(0.75 * (1 - open)).setFill()
                NSBezierPath(roundedRect: box, xRadius: height / 2, yRadius: height / 2).fill()
                NSColor.labelColor.withAlphaComponent(ownPlate ? 0.14 * open : 0).setFill()
                NSBezierPath(roundedRect: box, xRadius: height / 2, yRadius: height / 2).fill()
                let middle = CGPoint(x: box.midX, y: box.midY)
                // One after the other: the arrow never lies over the text.
                layer(1 - 2 * open, scale: 1 - 0.3 * open, about: middle) { content(in: NSRect(x: 0, y: 0, width: main, height: height)) }
                let plate = ownPlate ? box : rect
                layer(2 * open - 1, scale: 0.7 + 0.3 * open, about: CGPoint(x: plate.midX, y: plate.midY)) {
                    Self.symbol("chevron.up", .labelColor, centeredIn: plate)
                }
            }
            return true
        }
    }

    private func bubble(in box: NSRect) {
        NSColor.black.withAlphaComponent(0.75).setFill()
        NSBezierPath(roundedRect: box, xRadius: box.height / 2, yRadius: box.height / 2).fill()
        if let second {
            Self.icon(second, in: box.insetBy(dx: (box.width - Self.side) / 2, dy: Self.inset))
        } else {
            let count = Self.string(more, 11, .white.withAlphaComponent(0.85)), size = count.size()
            count.draw(at: NSPoint(x: box.midX - size.width / 2, y: box.midY - size.height / 2))
        }
    }

    private func content(in box: NSRect) {
        var x = Self.inset
        let place = NSRect(x: x, y: Self.inset, width: Self.side, height: Self.side)
        if let icon { Self.icon(icon, in: place) } else { Self.symbol(call ? "phone.fill" : timed ? "timer" : wave ? "music.note" : "app.badge", call ? .systemGreen : .white, centeredIn: place) }
        x += Self.side + Self.gap
        if wave {
            Self.symbol("waveform", .white, centeredIn: NSRect(x: x, y: 0, width: 16, height: box.height))
        } else if let progress {
            let center = NSPoint(x: box.maxX - box.height / 2, y: box.midY)
            for (color, end) in [(NSColor.white.withAlphaComponent(0.25), 1), (.white, max(progress, 0.02))] {
                let ring = NSBezierPath()
                ring.appendArc(withCenter: center, radius: (Self.ring - 2.5) / 2, startAngle: 90, endAngle: 90 - 360 * end, clockwise: true)
                ring.lineWidth = 2.5
                ring.lineCapStyle = end == 1 ? .butt : .round
                color.setStroke()
                ring.stroke()
            }
        } else if !text.isEmpty {
            let label = Self.string(text, 13, call ? .systemGreen : timed ? Self.orange : .white)
            let height = label.size().height
            label.draw(with: NSRect(x: x, y: (box.height - height) / 2, width: Self.textRoom, height: height),
                       options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        }
    }

    private static func icon(_ image: NSImage, in box: NSRect) {
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(ovalIn: box).addClip()
        NSGraphicsContext.current?.imageInterpolation = .high
        // A cover need not be square: filled, not squeezed.
        let side = min(image.size.width, image.size.height)
        image.draw(in: box, from: NSRect(x: (image.size.width - side) / 2, y: (image.size.height - side) / 2, width: side, height: side),
                   operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func symbol(_ name: String, _ color: NSColor, centeredIn box: NSRect) {
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .semibold).applying(.init(paletteColors: [color]))) else { return }
        image.draw(in: NSRect(x: box.midX - image.size.width / 2, y: box.midY - image.size.height / 2,
                              width: image.size.width, height: image.size.height))
    }
}

/// The menu bar item. A click opens the island under it.
@MainActor
private final class LiveMenuItem: NSObject, NSWindowDelegate {

    private var item: NSStatusItem?
    private var face = LiveCapsule()
    private var motions: [WritableKeyPath<LiveCapsule, CGFloat>: Motion] = [:]
    private var link: CADisplayLink?
    /// The small capsule is on its way back behind the main one, with what it held.
    private var parting = false
    private let island = IslandState()
    private var panel: NSPanel?
    /// On its way out, for 0.36 s.
    private var closing: NSPanel?
    /// What is left to do of the last opening or closing; the next click takes over from it.
    private var turn: Task<Void, Never>?
    private var outside: Any?
    private var leaving = false
    /// The island opened by itself, for an alarm or a call. Nobody asked for it, so it leaves the keyboard where it is.
    private var byItself = false
    /// The mouse presses that opened and closed the island, by the system's own count. A press on the capsule
    /// closes it at once, and the menu bar then asks for it again for that same press.
    private var openedBy: UInt32?, closedBy: UInt32?

    private static var presses: UInt32 { CGEventSource.counterForEventType(.combinedSessionState, eventType: .leftMouseDown) }
    private static var still: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    override init() {
        super.init()
        NotificationCenter.default.addObserver(
            self, selector: #selector(settle), name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    /// A part of the capsule on its way. Turned round halfway it keeps its speed, as every SwiftUI spring does.
    private struct Motion {
        static let spring = Spring(duration: 0.28)
        let start, end, speed: CGFloat
        let then: () -> Void
        /// Its first frame, not the moment it was asked for: a busy main thread cut its beginning off.
        var begun: CFTimeInterval?

        private func passed(_ time: CFTimeInterval) -> TimeInterval { max(time - (begun ?? time), 0) }
        func value(at time: CFTimeInterval) -> CGFloat {
            min(max(start + Self.spring.value(target: end - start, initialVelocity: speed, time: passed(time)), 0), 1)
        }
        func speed(at time: CFTimeInterval) -> CGFloat {
            Self.spring.velocity(target: end - start, initialVelocity: speed, time: passed(time))
        }
        func over(at time: CFTimeInterval) -> Bool { passed(time) >= Self.spring.duration && abs(value(at: time) - end) < 0.005 }
    }

    /// The capsule's own motion: a picture per frame of the display it is on, and only until it is there.
    private func move(_ part: WritableKeyPath<LiveCapsule, CGFloat>, to end: CGFloat, then: @escaping () -> Void = {}) {
        let now = CACurrentMediaTime(), start = face[keyPath: part]
        let speed = motions.removeValue(forKey: part)?.speed(at: now) ?? 0
        // The screen's link, not the button's: the menu bar is drawn by another process. It rests while
        // the display sleeps, where nobody would see the way there.
        guard start != end, !Self.still, CGDisplayIsAsleep(CGMainDisplayID()) == 0,
              let screen = item?.button?.window?.screen ?? NSScreen.main else {
            face[keyPath: part] = end
            draw()
            return then()
        }
        motions[part] = Motion(start: start, end: end, speed: speed, then: then)
        guard link == nil else { return }
        link = screen.displayLink(target: self, selector: #selector(step))
        link?.add(to: .main, forMode: .common)
    }

    @objc private func step(_ sender: CADisplayLink) {
        let time = sender.targetTimestamp
        for part in motions.keys where motions[part]?.begun == nil { motions[part]?.begun = time }
        let over = motions.filter { $0.value.over(at: time) }
        for (part, motion) in motions { face[keyPath: part] = over[part] == nil ? motion.value(at: time) : motion.end }
        draw()
        over.keys.forEach { motions[$0] = nil }
        over.values.forEach { $0.then() }
        if motions.isEmpty { link?.invalidate(); link = nil }
    }

    /// Straight to the end: a display that is unplugged takes its link with it, which then never fires again.
    @objc private func settle() {
        guard link != nil else { return }
        link?.invalidate()
        link = nil
        let left = motions
        motions = [:]
        for (part, motion) in left { face[keyPath: part] = motion.end }
        draw()
        left.values.forEach { $0.then() }
    }

    private func draw() { item?.button?.image = face.image }

    func show(_ shown: [LiveActivities.Item], music: LiveActivities.Music?, call: LiveActivities.Call?) {
        // What opened the island is over: the alarm is off, the call declined, or answered on the phone.
        if byItself, !shown.contains(where: { $0.activity.alarm }), !LiveActivities.shared.ringing { close() }
        let cover = music.flatMap { $0.art.flatMap(NowPlaying.decoded) ?? IconCache.shared.image(for: $0.pkg) }
        if let call {
            var next = LiveCapsule()
            next.call = true
            next.text = call.ringing && !call.name.isEmpty ? call.name : call.label(at: Date())
            let others = shown.count + (music == nil ? 0 : 1)
            next.second = others != 1 ? nil : cover ?? shown.first.flatMap { IconCache.shared.image(for: $0.activity.pkg) }
            next.more = others > 0 ? "+\(others)" : ""
            return put(next, name: call.ringing ? String(localized: "Incoming call") + ": " + call.name : call.name)
        }
        guard let activity = shown.first?.activity else {
            guard let music else { return leave() }
            var next = LiveCapsule()
            next.wave = true
            next.icon = cover
            return put(next, name: music.title)
        }
        var next = LiveCapsule()
        let who = activity.title.isEmpty ? activity.app : activity.title
        // Who is calling fits where "Incoming call" did not; the island under it says the rest.
        next.text = activity.call == .ringing && !who.isEmpty || activity.alarm ? who : activity.label(at: Date())
        next.call = activity.call != nil
        next.timed = (activity.timer != nil || activity.alarm) && !next.call
        next.progress = activity.timer == nil && activity.short.isEmpty ? activity.progress : nil
        next.icon = next.call ? nil : IconCache.shared.image(for: activity.pkg)
        let others = shown.count - 1 + (music == nil ? 0 : 1)
        // A timer of the same app has the same icon: a number says more there.
        next.second = others != 1 ? nil : music != nil ? cover
            : shown[1].activity.pkg != activity.pkg ? IconCache.shared.image(for: shown[1].activity.pkg) : nil
        next.more = others > 0 ? "+\(others)" : ""
        put(next, name: activity.call == .ringing ? String(localized: "Incoming call") + ": " + who
            : activity.title.isEmpty ? activity.app : "\(activity.app): \(activity.title)")
    }

    private func put(_ content: LiveCapsule, name: String) {
        let new = item == nil
        let item = item ?? make()
        self.item = item
        var next = content
        next.open = face.open
        next.ownPlate = face.ownPlate
        next.visible = face.visible
        next.joined = new || leaving ? 1 : face.joined
        var after: () -> Void = {}
        if new || leaving {
            parting = false
            after = { [self] in leaving = false; move(\.visible, to: 1) }
        } else if face.both, !next.both {
            (next.second, next.more) = (face.second, face.more)
            if !parting {
                parting = true
                after = { [self] in
                    move(\.joined, to: 0) { [self] in
                        parting = false
                        (face.second, face.more, face.joined) = (nil, "", 1)
                        draw()
                    }
                }
            }
        } else if next.both, !face.both || parting {
            if !parting { next.joined = 0 }
            parting = false
            after = { [self] in move(\.joined, to: 1) }
        }
        if new || !next.same(as: face) {
            face = next
            draw()
        }
        after()
        guard let button = item.button else { return }
        if button.toolTip != name { button.toolTip = name }
        button.setAccessibilityLabel([name, content.text, content.more].filter { !$0.isEmpty }.joined(separator: ", "))
    }

    /// The last one is over: the capsule shrinks away, then its place in the menu bar goes.
    private func leave() {
        close()
        guard item != nil, !leaving else { return }
        leaving = true
        face.open = 0
        move(\.visible, to: 0) { [self] in
            leaving = false
            if let item { NSStatusBar.system.removeStatusItem(item) }
            item = nil
        }
    }

    private func make() -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "live"
        guard let button = item.button else { return item }
        button.imagePosition = .imageOnly
        (button.cell as? NSButtonCell)?.highlightsBy = []       // the capsule is its own highlight
        if #available(macOS 27, *) {
            // The menu bar there says itself when the island is asked for, by the pointer or the
            // keyboard, and when it is to go.
            item.expandedInterfaceDelegate = self
        } else {
            button.target = self
            button.action = #selector(clicked)
        }
        let secondary = NSClickGestureRecognizer(target: self, action: #selector(menu))
        secondary.buttonMask = 0x2
        button.addGestureRecognizer(secondary)
        return item
    }

    @objc private func menu() {
        guard let button = item?.button else { return }
        close()
        let menu = NSMenu()
        menu.addItem(withTitle: String(localized: "Hide"), action: #selector(hide), keyEquivalent: "").target = self
        menu.items[0].showSymbol("eye.slash")
        menu.addItem(withTitle: String(localized: "Settings…"), action: #selector(settings), keyEquivalent: "").target = self
        menu.items[1].showSymbol("gearshape")
        menu.drop(under: button)
    }

    @objc private func clicked() {
        defer { closedBy = nil }
        if closedBy == Self.presses { return }
        openedBy = Self.presses
        if panel != nil { close() } else { open() }
    }

    // MARK: The island

    /// A borderless panel can only take the keyboard when it says so; Escape closes it.
    private final class Island: NSPanel {
        var onCancel: () -> Void = {}
        override var canBecomeKey: Bool { true }
        override func cancelOperation(_ sender: Any?) { onCancel() }
    }

    /// Its buttons take the first click, also while another app has the keyboard.
    private final class IslandHost<Content: View>: NSHostingView<Content> {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    /// The capsule may be only just on its way into the menu bar, and grows out of its place there.
    func openSoon(byItself: Bool) {
        // Answered on it: it stays for the call.
        if !byItself { self.byItself = false }
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            if panel == nil, item != nil, !leaving { face.ownPlate = true; self.byItself = byItself; open() }
        }
    }

    private func open() {
        // Clicked again while it shrinks: the same island grows back from where it is.
        if let closing {
            self.closing = nil
            closing.ignoresMouseEvents = false
            return raise(closing, new: false)
        }
        guard let capsule, let screen = item?.button?.window?.screen?.visibleFrame else { return }
        // The panel is clear, and reaches from the capsule's own place in the menu bar to the bottom of
        // the screen: the island comes out of the capsule and goes back into it.
        let width = LiveCards.width + 2 * LiveCards.margin
        // The arrow's middle, not the item's: that one also has the small capsule beside it.
        let middle = face.ownPlate ? capsule.minX + (capsule.width - face.image.size.width + face.mainWidth) / 2 : capsule.midX
        let x = min(max(middle - width / 2, screen.minX + Theme.Space.small - LiveCards.margin),
                    screen.maxX - width - Theme.Space.small + LiveCards.margin)
        let top = min(capsule.minY, screen.maxY)
        let panel = Island(contentRect: NSRect(x: x, y: screen.minY, width: width, height: capsule.maxY - screen.minY),
                           styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.onCancel = { [weak self] in self?.close() }
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.hasShadow = false
        panel.animationBehavior = .none     // the island has its own way in and out
        panel.backgroundColor = .clear
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.appearance = NSAppearance(named: .darkAqua)
        island.open = false
        island.start = CGSize(width: face.mainWidth, height: LiveCapsule.height)
        island.top = capsule.maxY - top + Theme.Space.hair
        island.offset = CGSize(width: middle - (x + width / 2),
                               height: (capsule.height - LiveCapsule.height) / 2 - island.top)
        let host = IslandHost(rootView: LiveCards(island: island).environmentObject(AppState.shared).themed())
        host.sizingOptions = []
        host.safeAreaRegions = []
        panel.contentView = host
        host.layoutSubtreeIfNeeded()       // measures the height it grows to
        raise(panel, new: true)
    }

    private func raise(_ panel: NSPanel, new: Bool) {
        panel.delegate = self
        self.panel = panel
        if byItself { panel.orderFrontRegardless() } else { panel.makeKeyAndOrderFront(nil) }
        // Another menu bar item or the desktop takes the click without taking the keyboard.
        outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.clickedOutside() }
        }
        move(\.open, to: 1)
        turn?.cancel()
        turn = Task { [island] in
            // A frame later: opened in the same update as the measuring, it took that one's animation.
            if new { try? await Task.sleep(for: .milliseconds(16)) }
            if Task.isCancelled { return }
            // Past its size and back once, as the island on an iPhone.
            withAnimation(Self.still ? nil : .spring(duration: 0.42, bounce: 0.26)) { island.open = true }
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled { island.settled = true }
        }
    }

    private func close() {
        guard let panel else { return }
        self.panel = nil
        byItself = false
        if let outside { NSEvent.removeMonitor(outside) }
        outside = nil
        panel.delegate = nil
        panel.ignoresMouseEvents = true
        if #available(macOS 27, *) { item?.expandedInterfaceSession?.cancel() }
        move(\.open, to: 0)
        island.settled = false
        withAnimation(Self.still ? nil : .spring(duration: 0.3, bounce: 0.08)) { island.open = false }
        closing = panel
        turn?.cancel()
        turn = Task {
            try? await Task.sleep(for: .milliseconds(360))
            if Task.isCancelled { return }
            closing = nil
            panel.orderOut(nil)
        }
    }

    /// Where the capsule is on the screen.
    private var capsule: NSRect? {
        guard let button = item?.button, let window = button.window else { return nil }
        return window.convertToScreen(button.convert(button.bounds, to: nil))
    }

    func windowDidResignKey(_ notification: Notification) { clickedOutside() }

    /// The menu bar belongs to another process, so a press on the capsule comes here too.
    private func clickedOutside() {
        if capsule?.contains(NSEvent.mouseLocation) == true {
            // The one that opened it may only arrive now.
            if openedBy == Self.presses { return }
            closedBy = Self.presses
        } else if byItself, LiveActivities.shared.ringing {
            return      // somebody at work clicks all the time; a call rings until it is answered, declined or over
        }
        close()
    }

    @objc private func hide() { LiveActivities.shared.hide() }
    @objc private func settings() { AppState.shared.showMainWindow(.setting(.live)) }
}

@available(macOS 27, *)
extension LiveMenuItem: @MainActor NSStatusItemExpandedInterfaceDelegate {
    func statusItem(_ statusItem: NSStatusItem, didBegin session: NSStatusItemExpandedInterfaceSession) {
        // A secondary click begins one too, around its menu. One that opened by itself has no session,
        // so the click that closes it begins one.
        if NSEvent.pressedMouseButtons & 0x2 != 0 { return session.cancel() }
        if panel == nil { face.ownPlate = false }
        clicked()
        if panel == nil { session.cancel() }
    }

    func statusItemDidEndExpandedInterfaceSession(_ statusItem: NSStatusItem, animated: Bool) {
        if panel != nil, capsule?.contains(NSEvent.mouseLocation) == true { closedBy = Self.presses }
        close()
    }
}

private extension Color {
    /// The orange of the Mac's own timer in the menu bar, and a darker one that reads on a light card.
    static let liveTimer = Color(nsColor: NSColor(name: nil) {
        $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(srgbRed: 1, green: 0.624, blue: 0.039, alpha: 1)
            : NSColor(srgbRed: 0.76, green: 0.34, blue: 0, alpha: 1)
    })
}

/// Where the island grows from: the capsule's size, and how far it is from the open card's place.
@MainActor @Observable
final class IslandState {
    var open = false
    /// Grown: digits roll from here on. Rolling ones are drawn outside a shape that is still growing.
    var settled = false
    var start = CGSize(width: 60, height: 22)
    var offset = CGSize.zero
    /// The open card's distance from the top of its panel.
    var top: CGFloat = 0
}

/// The open island: everything under way on dark glass, in light mode too. The capsule's shape
/// grows into the card's, and the content comes into focus in it.
struct LiveCards: View {
    @EnvironmentObject private var state: AppState
    let island: IslandState
    @ObservedObject private var calls = BluetoothCalls.shared
    @State private var height: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Room for the shadow and for the spring to swing.
    static let margin: CGFloat = 32
    /// The Mac's own player has these: the inset, a picture of 38 points, a grey second line, the corners.
    static let width: CGFloat = 300
    static let inset: CGFloat = 16
    static let row: CGFloat = 38
    static let detail = Color.white.opacity(0.7)

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: island.open ? 26 : island.start.height / 2, style: .continuous) }

    var body: some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            // It comes into focus once the shape is on its way, and is gone before the shape is small.
            .animation(island.open ? .smooth(duration: 0.3).delay(0.07) : .smooth(duration: 0.15)) {
                $0.blur(radius: island.open ? 0 : 12).opacity(island.open ? 1 : 0)
            }
            // As wide as the shape around it at every moment, so nothing is cut off while it grows.
            .scaleEffect(island.open ? 1 : island.start.width / LiveCards.width, anchor: .top)
            .frame(width: island.open ? LiveCards.width : island.start.width,
                   height: island.open ? height : island.start.height, alignment: .top)
            .clipShape(shape)
            .modifier(DarkGlass(shape: shape, dim: height < 90 ? 0.48 : 0.34))
            // The glass is there before it grows and until it has shrunk; the content fades in it.
            .animation(island.open ? .smooth(duration: 0.12) : .smooth(duration: 0.18).delay(0.15)) {
                $0.opacity(island.open ? 1 : 0)
            }
            .offset(island.open ? .zero : island.offset)
            .animation(island.open && !reduceMotion ? .smooth(duration: 0.26) : nil, value: height)
            .padding(.top, island.top)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .environment(\.colorScheme, .dark)
    }

    private var content: some View {
        let shown = LiveActivities.shared.shown, music = LiveActivities.shared.music
        return VStack(spacing: 0) {
            if LiveActivities.shared.call != nil {
                CallCard(island: true)
                if !shown.isEmpty { IslandLine() }
            }
            ForEach(shown) { item in
                LiveCard(item: item, island: true, rolls: island.settled)
                if item.id != shown.last?.id { IslandLine() }
            }
            if let music, let media = state.devices.first(where: { $0.id == music.peer })?.controls.media {
                // Its own colours reach the island's edges, as the Mac's own player does.
                if !shown.isEmpty || LiveActivities.shared.call != nil { IslandLine() }
                NowPlaying(media: media, deviceID: music.peer, island: true)
            }
        }
        .foregroundStyle(.white)        // glass over a white window would turn it black
        .frame(width: LiveCards.width)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Liquid Glass, darkened only until white text, on the buttons too, reads over a white window.
    private struct DarkGlass: ViewModifier {
        let shape: RoundedRectangle
        /// The system's glass is lighter on a small shape than on a large one.
        let dim: Double
        @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

        func body(content: Content) -> some View {
            if reduceTransparency {
                content.background(shape.fill(Color(white: 0.11)))
            } else if #available(macOS 26.0, *) {
                // The fill is dark from the first frame; the glass takes a moment to form.
                content.background(shape.fill(.black.opacity(dim))).background { Color.clear.glassEffect(.regular.tint(.black.opacity(0.3)), in: shape) }
            } else {
                content.background(shape.fill(.black.opacity(0.55))).background(.ultraThickMaterial, in: shape)
            }
        }
    }
}

/// Between the island's sections, from edge to edge.
struct IslandLine: View {
    var body: some View { Rectangle().fill(.white.opacity(0.14)).frame(height: 1) }
}

/// Thick on the island, as on the Mac's own live activities; thin on the panel, as its other bars.
private struct ActivityProgress: View {
    let value: Double
    let height: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Capsule().fill(.primary.opacity(0.22))
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Rectangle().fill(.primary.opacity(0.85)).frame(width: geo.size.width * value)
                }
            }
            .clipShape(Capsule())
            .frame(height: height)
            .animation(reduceMotion ? nil : .smooth, value: value)
            .accessibilityElement()
            .accessibilityValue(Text(value, format: .percent.precision(.fractionLength(0))))
    }
}

/// The phone's buttons in the island, as the Mac's own there.
private struct IslandActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13))
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(height: 24)
            .foregroundStyle(.white)
            .background(Capsule().fill(.white.opacity(configuration.isPressed ? 0.3 : 0.16)))
            .contentShape(Capsule())
            .animation(Theme.Motion.hover, value: configuration.isPressed)
    }
}

/// One activity: what it is on the left, the number to watch on the right, its progress and the
/// phone's own buttons under them.
struct LiveCard: View {
    let item: LiveActivities.Item
    /// In the open island everything is a little larger, on black.
    var island = false
    /// Rolling digits only in the open island: the panel keeps drawing while it is hidden.
    var rolls = false
    /// Under its phone's own tab, which says whose it is.
    var underPhone = false
    @EnvironmentObject private var state: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.onScreen) private var onScreen
    /// The button pressed here, until the phone answers with what became of it.
    @State private var asked: Int?

    private var activity: LiveActivity { item.activity }
    private var title: String { activity.title.isEmpty ? activity.app : activity.title }
    private var detail: String {
        activity.call == .ringing ? String(localized: "Incoming call") : !activity.text.isEmpty && !activity.textRepeats ? activity.text : activity.alarm ? String(localized: "Ringing") : activity.title.isEmpty ? "" : activity.app
    }
    /// With two phones here, the same alarm rings on both and one clock's timers look alike.
    private var phoneName: String? {
        guard !underPhone, state.devices.count > 1 else { return nil }
        return state.devices.first { $0.id == item.peer }.flatMap { AppState.displayName($0.name) }
    }

    private func open(_ app: PhoneApp, on phone: AppState.DeviceState) {
#if !APPSTORE
        PhoneApps.open(app, on: phone, fromMenu: true)
#endif
    }

    /// The phone and the app, when a click can open it in a window of its own.
    private var window: (phone: AppState.DeviceState, app: PhoneApp)? {
#if APPSTORE
        return nil
#else
        guard let phone = state.devices.first(where: { $0.id == item.peer }), phone.caps.contains("apps"),
              let app = PhoneApp(pkg: activity.pkg, label: activity.app) else { return nil }
        return (phone, app)
#endif
    }

    var body: some View {
        let buttons = activity.actions.filter { !$0.reply && $0.call == nil }
        VStack(alignment: .leading, spacing: island ? 0 : Theme.Space.small) {
            HStack(spacing: Theme.Space.small) {
                if let window {
                    Button { open(window.app, on: window.phone) } label: { header.contentShape(Rectangle()) }
                        .buttonStyle(PressDown())
                        .help("Open \(activity.app) in a window")
                } else {
                    header
                }
                ForEach(activity.actions.filter { $0.call != nil }, id: \.index) { action in
                    CallButton(ends: action.call == .end, size: island ? LiveCards.row : 36, title: Text(verbatim: action.title)) { press(action) }
                        .opacity(asked == action.index ? 0.5 : 1)
                }
            }
            .padding(island ? LiveCards.inset : 0)
            if let sound {
                if island { IslandLine() }
                CallSoundControls(sound: sound, peer: item.peer, island: island).padding(island ? LiveCards.inset : 0)
            }
            if activity.progress != nil || activity.indeterminate || !buttons.isEmpty {
                if island { IslandLine() }
                VStack(spacing: island ? LiveCards.inset : Theme.Space.small) {
                    if let progress = activity.progress {
                        ActivityProgress(value: progress, height: island ? 8 : 4)
                    } else if activity.indeterminate {
                        ProgressView().progressViewStyle(.linear)
                    }
                    if !buttons.isEmpty {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: Theme.Space.small) { actions(buttons) }
                            VStack(spacing: Theme.Space.small) { actions(buttons) }
                        }
                    }
                }
                .padding(island ? LiveCards.inset : 0)
            }
        }
        .onChange(of: activity) { asked = nil }
    }

    private var header: some View {
        HStack(spacing: Theme.Space.small) {
            AppIcon(pkg: activity.pkg, fallback: activity.app, size: island ? LiveCards.row : 34)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).font(Theme.Font.heading).lineLimit(activity.starts == nil ? 1 : 2)
                if inCall {
                    // Under the name, as on the card of a call over Bluetooth: the red button has the right side.
                    clock { activity.clock(at: $0) ?? "" }
                        .font(Theme.Font.label.monospacedDigit()).foregroundStyle(island ? LiveCards.detail : Theme.detail)
                } else if !detail.isEmpty {
                    Text(verbatim: detail).font(Theme.Font.label).foregroundStyle(island ? LiveCards.detail : Theme.detail).lineLimit(2)
                }
                if let phoneName {
                    Text(verbatim: phoneName).font(Theme.Font.label).foregroundStyle(island ? LiveCards.detail : Theme.detail)
                        .lineLimit(1).truncationMode(.middle)
                }
            }
            Spacer(minLength: Theme.Space.tight)
            if activity.call != .ringing, !inCall, activity.timer != nil || !activity.shortRepeats {
                count.frame(height: island ? LiveCards.row : nil)
            } else if island, activity.call == nil, window != nil {
                // What a click on the row does, as the Mac's own island marks what it is about.
                Image(systemName: "macwindow")
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: LiveCards.row, height: LiveCards.row)
                    .background(Circle().fill(.tint))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var sound: CallSound? {
        guard activity.call == .ongoing, let phone = state.devices.first(where: { $0.id == item.peer }) else { return nil }
        if let sound = phone.callSound, !sound.routes.isEmpty { return sound }
        // Without "Speaker and mute" the phone tells no routes, but a call of its own dialer can still come to this Mac.
        return CallVoice.available && !phone.remote && activity.timer != nil ? CallSound([:]) : nil
    }

    private var inCall: Bool { activity.call == .ongoing && activity.timer != nil }

    private var count: some View {
        clock { now in
            activity.minutesLeft(at: now).map { String(localized: "in \($0) min") } ?? activity.clock(at: now) ?? activity.label(at: now)
        }
        // Words beside the phone's own title, which needs the room: smaller than a number alone.
        .font(Font.system(size: activity.starts != nil ? 15 : activity.timer == nil ? (island ? 20 : 17) : island ? 28 : 24).monospacedDigit())
        .foregroundStyle(activity.timer != nil ? Color.liveTimer : island ? .white : .primary)
    }

    /// Redrawn on the second it changes, and only while the card is on screen.
    private func clock(_ text: @escaping (Date) -> String) -> some View {
        TimelineView(.periodic(from: lastTick, by: onScreen ? activity.step ?? 86_400 : 86_400)) { context in
            let now = text(context.date)
            // Its room is that of as many zeros: with the counting text in the layout, the whole phone page
            // was measured again every second.
            Text(verbatim: String(now.map { $0.isNumber ? "0" : $0 })).hidden().overlay {
                Text(verbatim: now)
                    .contentTransition(rolls ? .numericText(countsDown: activity.countsDown) : .identity)
                    .animation(rolls && !reduceMotion ? .snappy(duration: 0.35) : nil, value: context.date)
            }
        }
        .lineLimit(1)
        .fixedSize()
    }

    private var lastTick: Date {
        let now = Date()
        let step = activity.step ?? 1
        return now.addingTimeInterval((activity.nextTick(after: now) ?? step) - step)
    }

    private func actions(_ buttons: [NotificationAction]) -> some View {
        ForEach(buttons, id: \.index) { action in
            Button { press(action) } label: {
                Text(verbatim: action.title).opacity(asked == action.index ? 0.5 : 1).frame(maxWidth: .infinity)
            }
            .modifier(ActionLook(island: island))
        }
    }

    private func press(_ action: NotificationAction) {
        guard asked == nil else { return }
        asked = action.index
        LiveActivities.shared.pressed(action.index, of: item.activity.id, from: item.peer)
        Task { [item] in
            await Server.shared.send(["t": "notification_action", "id": item.activity.id, "action": action.index], to: item.peer)
            // "Lap" changes nothing here, and a phone that is out of reach never answers.
            try? await Task.sleep(for: .seconds(1))
            asked = nil
        }
    }

    private struct ActionLook: ViewModifier {
        let island: Bool
        func body(content: Content) -> some View {
            if island { content.buttonStyle(IslandActionStyle()) } else { content.buttonStyle(CardActionStyle()) }
        }
    }
}
