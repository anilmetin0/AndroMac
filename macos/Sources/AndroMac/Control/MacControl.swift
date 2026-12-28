// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import AudioToolbox
import CoreAudio

/// This Mac under a paired phone's control (PROTOCOL §5 `mac_control`): volume and display, and,
/// only with its own switch on, the pointer and keyboard.
///
/// Nothing is watched until a phone opens its control page, and it stops with the last one.
@MainActor
final class MacControl: NSObject, ObservableObject {
    static let shared = MacControl()

    /// macOS lets AndroMac move the pointer and type: Accessibility in Privacy & Security, which
    /// macOS 27.3 calls System & App Protection Override.
    @Published private(set) var trusted = allowed

    static var allowed: Bool {
#if APPSTORE
        return false
#else
        guard !DemoMode.isOn else { return false }
        // This answer stays as it was when AndroMac started; the next one is asked anew each time.
        if CGPreflightPostEventAccess() { return true }
        // Without a target it also says yes to an app that may control only some others.
        if #available(macOS 27.3, *) {
            return AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionTargetBundleIdentifier: kAXTrustedCheckTargetAllApplications] as CFDictionary)
        }
        return AXIsProcessTrusted()
#endif
    }

    private struct Report: Equatable {
        var allowed: Bool, pointer: Bool, volume: Int?, muted: Bool, track: MacTrack?
        var place: AppState.Media.Progress?, order: MacTrack.Order?, cover: Data?, player: Bool, ask: Bool, pointerAsk: Bool

        /// For a phone that shows only the song: the same at every volume, so the phone hears of nothing else.
        var song: Report {
            var song = self
            (song.pointer, song.volume, song.muted, song.pointerAsk) = (false, nil, false, false)
            return song
        }
    }

    private var watchers: [String: Report?] = [:]
    private var songOnly: Set<String> = []
    /// The song each phone has the cover of: it keeps it for as long as that song stays.
    private var covered: [String: MacTrack] = [:]
    private var output = AudioObjectID(kAudioObjectUnknown)
    private var listening = false

    private var heldBy: String?
    private var lastClick: (at: Date, point: CGPoint, count: Int)?
    private var scrollRest = CGPoint.zero

    /// The last one announced, and by which player. Kept from launch on: a player says nothing when asked.
    private var track: (track: MacTrack, player: String)?
    /// Where that song is, read when it changes; this Mac and the phone count on from there.
    private var place: AppState.Media.Progress?
    /// Shuffle and repeat, read with it.
    private var order: MacTrack.Order?
    /// That song's cover, for as long as it is the one that plays.
    private var cover: (song: MacTrack, picture: Data)?
    /// What macOS lets AndroMac do with each player that runs.
    @Published private var grants: [String: SystemPermissions.Grant] = [:]
    private var asking = false

    private override init() {
        super.init()
        // Sent when any app's Accessibility access changes; the answer is right only a moment later.
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.apple.accessibility.api"), object: nil, queue: .main
        ) { _ in
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(300))
                MacControl.shared.refresh()
            }
        }
    }

    /// Costs nothing while nothing plays: the players call, nothing here asks.
    func followPlayers() {
        for name in MacTrack.players.keys {
            // Without this an app in the background gets them only once it comes forward.
            DistributedNotificationCenter.default().addObserver(
                self, selector: #selector(playerChanged), name: .init(name), object: nil, suspensionBehavior: .deliverImmediately)
        }
    }

    @objc private func playerChanged(_ note: Notification) {
        guard let player = MacTrack.players[note.name.rawValue] else { return }
        if let new = MacTrack(note.userInfo, after: track?.player == player ? track?.track : nil) {
            // A second player that is only paused does not take over from the one that plays.
            if let old = track, old.player != player, old.track.playing, !new.playing { return }
            track = (new, player)
        } else if track?.player == player { track = nil }
        place = nil
        guard !watchers.isEmpty else { return }
        // With its place in one message, or the phone's seek bar would go and come back.
        if track.flatMap({ grants[$0.player] }) != .allowed { report() }
        lookAtPlayers()
    }

    /// What macOS allows for the players that run, and for a phone that watches, where the song is.
    func lookAtPlayers() {
        let players = MacTrack.players.values.compactMap(MacPlayer.init)
        let current = watchers.isEmpty ? nil : track
        let known = current.map { cover?.song.sameSong(as: $0.track) == true } ?? true
        Task {
            let (found, position, order, picture) = await MacPlayer.run {
                let found = Dictionary(uniqueKeysWithValues: players.map { ($0.id, $0.grant(asking: false)) })
                let player = players.first { $0.id == current?.player && found[$0.id] == .allowed }
                return (found, player?.position(), player?.order(), known ? nil : player?.cover())
            }
            if grants != found { grants = found }
            if let current, let track, current == track {
                place = if let position, let duration = track.track.duration {
                    .init(position: min(max(0, position), duration), duration: duration)
                } else { nil }
                self.order = order
                if let picture { cover = (track.track, picture) }
            }
            report()
        }
    }

    /// The player a phone cannot control yet, for the row in Settings.
    var lockedPlayer: (player: MacPlayer, grant: SystemPermissions.Grant)? {
        for id in [track?.player].compactMap(\.self) + MacTrack.players.values.sorted() {
            if let grant = grants[id], grant == .notAsked || grant == .denied, let player = MacPlayer(id) { return (player, grant) }
        }
        return nil
    }

    /// macOS asks once for each player; after a no, only System Settings can change it.
    func allowPlayer() {
        guard let locked = lockedPlayer else { return }
        if locked.grant == .denied { SystemPermissions.openPane("com.apple.preference.security?Privacy_Automation") }
        else { ask(for: locked.player) }
    }

    /// Whoever is at the Mac answers; what was pressed on the phone follows a yes.
    private func ask(for player: MacPlayer, then command: MacCommand? = nil) {
        Task { await answer(for: player, then: command) }
    }

    private func answer(for player: MacPlayer, then command: MacCommand? = nil) async {
        guard !asking, !DemoMode.isOn else { return }
        asking = true
        let grant = await MacPlayer.run { player.grant(asking: true) }
        asking = false
        grants[player.id] = grant
        if grant == .allowed, let command { tell(command) } else { lookAtPlayers() }
    }

    /// The setup's Allow asks about the player that runs, so that the question does not come out of nowhere later.
    func askPlayer() async {
        if let locked = lockedPlayer, locked.grant == .notAsked { await answer(for: locked.player) }
    }

    /// To the player itself where macOS allows that, or as a media key where the pointer's switch does.
    private func tell(_ command: MacCommand) {
        let player = playing == nil ? nil : track.flatMap { MacPlayer($0.player) }
        let grant = player.flatMap { grants[$0.id] }
        if let player, grant == .allowed {
            Task {
                // The player announces play, pause and another song itself, but not a jump within one.
                var announced = false
                if case .media(let key) = command { announced = await MacPlayer.run { player.press(key) } && (key == .play || key == .next) }
                if case .seek(let to) = command { await MacPlayer.run { player.seek(to: to) } }
                if !announced { lookAtPlayers() }
            }
        } else if pointerOn {
#if !APPSTORE
            if case .media(let key) = command { SystemPlayer.shared.ignoreKeys(); press(key) }
#endif
        } else if let player, grant == .notAsked { ask(for: player, then: command) }
    }

    private var playing: MacTrack? {
        track.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0.player).isEmpty ? nil : $0.track }
    }

    /// A switch in Settings or the Accessibility access changed.
    func refresh() {
        let now = Self.allowed
        if trusted != now { trusted = now }
        if !pointerOn { release() }
        report()
    }

#if !APPSTORE
    /// The Allow button: macOS lists AndroMac as asking, its pane opens, and the guide beside it.
    func allow() {
        refresh()
        guard !DemoMode.isOn, !trusted else { return }
        Task {
            await Self.forgetOldAccess()
            CGRequestPostEventAccess()
            SystemPermissions.openPane("com.apple.preference.security?Privacy_Accessibility")
            AccessGuide.show()
        }
    }

    /// macOS keeps the entry of an AndroMac that was signed another way: it stays in the list, allows
    /// nothing, and adding the app again leaves it as it was. Only AndroMac's own entries go.
    private static func forgetOldAccess() async {
        guard let id = Bundle.main.bundleIdentifier else { return }
        for service in ["Accessibility", "PostEvent"] {
            let task = Process()
            task.executableURL = URL(filePath: "/usr/bin/tccutil")
            task.arguments = ["reset", service, id]
            task.standardOutput = FileHandle.nullDevice
            await withCheckedContinuation { done in
                task.terminationHandler = { _ in done.resume() }
                do { try task.run() } catch { task.terminationHandler = nil; done.resume() }
            }
        }
    }

    private func turnDisplayOff() {
        let task = Process()
        task.executableURL = URL(filePath: "/usr/bin/pmset")
        task.arguments = ["displaysleepnow"]
        try? task.run()
    }

    /// The Apple menu's Lock Screen. macOS has no public call for it; without this one the display
    /// goes off, which locks a Mac that asks for its password right away.
    private func lock() {
        guard let login = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
              let call = dlsym(login, "SACLockScreenImmediate") else { return turnDisplayOff() }
        _ = unsafeBitCast(call, to: (@convention(c) () -> Int32).self)()
    }
#endif

    private var pointerOn: Bool { Store.shared.macControl && Store.shared.macPointer && trusted }

    func handle(_ command: MacCommand, from deviceID: String) {
        switch command {
        case .watch(let on, let song):
            if on { watchers.updateValue(nil, forKey: deviceID) } else { watchers.removeValue(forKey: deviceID) }
            if on, song { songOnly.insert(deviceID) } else { songOnly.remove(deviceID) }
            if !on, heldBy == deviceID { release() }
            watchSound(watchers.count > songOnly.count)
            report()
            if on { lookAtPlayers() }
        case .settings: AppState.shared.showMainWindow(.setting(.control))
        case _ where !Store.shared.macControl || command.needsPointer && !pointerOn: break
        case .volume(let value): setVolume(value)
        case .mute(let on): setMuted(on)
#if !APPSTORE
        case .displayOff: turnDisplayOff()
        case .lock: lock()
#else
        case .displayOff, .lock: break
#endif
        case .media, .seek: tell(command)
#if !APPSTORE
        case .move(let x, let y): move(x, y)
        case .scroll(let x, let y): scroll(x, y)
        case .click(let right): click(right)
        case .hold(let down): if down { hold(for: deviceID) } else { release() }
        case .key(let key): press(key)
        case .type(let delete, let text): type(delete: delete, text)
#else
        case .move, .scroll, .click, .hold, .key, .type: break
#endif
        }
    }

    func sessionEnded(_ deviceID: String) {
        if heldBy == deviceID { release() }
        songOnly.remove(deviceID)
        covered.removeValue(forKey: deviceID)
        guard watchers.removeValue(forKey: deviceID) != nil else { return }
        watchSound(watchers.count > songOnly.count)
    }

    private func report() {
        guard !watchers.isEmpty else { return }
        let playing = Store.shared.macControl ? playing : nil, grant = playing == nil ? nil : track.flatMap { grants[$0.player] }
        let full = Report(allowed: Store.shared.macControl, pointer: pointerOn, volume: volume, muted: muted, track: playing,
                          place: playing == nil ? nil : place, order: playing == nil ? nil : order,
                          cover: playing.flatMap { song in cover.flatMap { $0.song.sameSong(as: song) ? $0.picture : nil } }, player: pointerOn || grant == .allowed, ask: grant == .notAsked,
                          pointerAsk: Store.shared.macControl && Store.shared.macPointer && !trusted)
        for (deviceID, last) in watchers {
            let now = songOnly.contains(deviceID) ? full.song : full
            guard last != now else { continue }
            watchers[deviceID] = now
            var art: Data?
            if let song = now.track, let cover = now.cover, covered[deviceID]?.sameSong(as: song) != true {
                art = cover
                covered[deviceID] = song
            }
            Task { [art] in
                var message: [String: Any] = ["t": "mac_system", "allowed": now.allowed, "pointer": now.pointer, "muted": now.muted,
                                              "player": now.player, "ask": now.ask, "pointer_ask": now.pointerAsk]
#if APPSTORE
                message["lock"] = false      // macOS lets no app from the App Store do that
#endif
                message["volume"] = now.volume
                if let track = now.track {
                    var song: [String: Any] = ["title": track.title, "artist": track.artist, "playing": track.playing]
                    if let place = now.place {
                        song["pos"] = place.position(playing: track.playing, now: Date())
                        song["dur"] = place.duration
                    }
                    song["shuffle"] = now.order?.shuffle
                    song["repeat"] = now.order?.repeats.rawValue
                    song["art"] = art?.base64EncodedString()
                    message["track"] = song
                }
                await Server.shared.send(message, to: deviceID)
            }
        }
    }

    // MARK: sound

    private static let volumeKey = AudioObjectPropertyAddress(
        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    private static let muteKey = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute,
        mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    private static let outputKey = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    private static let system = AudioObjectID(kAudioObjectSystemObject)

    private static func read<T: BitwiseCopyable>(_ object: AudioObjectID, _ key: AudioObjectPropertyAddress, _ value: T) -> T? {
        var key = key, value = value, size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(object, &key, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func write<T: BitwiseCopyable>(_ object: AudioObjectID, _ key: AudioObjectPropertyAddress, _ value: T) {
        var key = key, value = value
        AudioObjectSetPropertyData(object, &key, 0, nil, UInt32(MemoryLayout<T>.size), &value)
    }

    private var device: AudioObjectID { Self.read(Self.system, Self.outputKey, AudioObjectID(0)) ?? 0 }
    /// Nil for an output that has none, such as a display over HDMI.
    private var volume: Int? { Self.read(device, Self.volumeKey, Float32(0)).map { Int(($0 * 100).rounded()) } }
    private var muted: Bool { Self.read(device, Self.muteKey, UInt32(0)) == 1 }

    private func setVolume(_ value: Int) {
        Self.write(device, Self.volumeKey, Float32(value) / 100)
        if value > 0, muted { setMuted(false) }          // as the volume keys do
    }

    private func setMuted(_ on: Bool) { Self.write(device, Self.muteKey, UInt32(on ? 1 : 0)) }

    // Functions, not blocks: Swift hands Core Audio a new block every time, so one could never be removed.
    nonisolated private static let soundChanged: AudioObjectPropertyListenerProc = { _, _, _, _ in
        Task { @MainActor in MacControl.shared.report() }
        return noErr
    }
    nonisolated private static let outputChanged: AudioObjectPropertyListenerProc = { _, _, _, _ in
        Task { @MainActor in MacControl.shared.followOutput(); MacControl.shared.report() }
        return noErr
    }

    private func watchSound(_ on: Bool) {
        guard on != listening else { return }
        listening = on
        var key = Self.outputKey
        if on { AudioObjectAddPropertyListener(Self.system, &key, Self.outputChanged, nil) }
        else { AudioObjectRemovePropertyListener(Self.system, &key, Self.outputChanged, nil) }
        followOutput()
    }

    private func followOutput() {
        for var key in [Self.volumeKey, Self.muteKey] where output != kAudioObjectUnknown {
            AudioObjectRemovePropertyListener(output, &key, Self.soundChanged, nil)
        }
        output = listening ? device : AudioObjectID(kAudioObjectUnknown)
        for var key in [Self.volumeKey, Self.muteKey] where output != kAudioObjectUnknown {
            AudioObjectAddPropertyListener(output, &key, Self.soundChanged, nil)
        }
    }

#if APPSTORE
    private func release() {}
#else
    // MARK: pointer

    private var pointer: CGPoint { CGEvent(source: nil)?.location ?? .zero }

    private func post(_ type: CGEventType, at point: CGPoint, button: CGMouseButton = .left, clicks: Int = 0, dx: Double = 0, dy: Double = 0) {
        guard let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: button) else { return }
        if clicks > 0 { event.setIntegerValueField(.mouseEventClickState, value: Int64(clicks)) }
        event.setDoubleValueField(.mouseEventDeltaX, value: dx)
        event.setDoubleValueField(.mouseEventDeltaY, value: dy)
        event.post(tap: .cghidEventTap)
    }

    private func move(_ x: Double, _ y: Double) {
        let from = pointer
        var to = CGPoint(x: from.x + x, y: from.y + y)
        if !Self.onScreen(to), let screen = Self.screen(at: from) {
            to.x = min(max(to.x, screen.minX), screen.maxX - 1)
            to.y = min(max(to.y, screen.minY), screen.maxY - 1)
        }
        post(heldBy == nil ? .mouseMoved : .leftMouseDragged, at: to, clicks: heldBy == nil ? 0 : 1, dx: x, dy: y)
    }

    private static func screen(at point: CGPoint) -> CGRect? {
        var id = CGDirectDisplayID(), count: UInt32 = 0
        guard CGGetDisplaysWithPoint(point, 1, &id, &count) == .success, count > 0 else { return nil }
        return CGDisplayBounds(id)
    }
    private static func onScreen(_ point: CGPoint) -> Bool { screen(at: point) != nil }

    private func click(_ right: Bool) {
        let point = pointer
        if right {
            post(.rightMouseDown, at: point, button: .right, clicks: 1)
            post(.rightMouseUp, at: point, button: .right, clicks: 1)
            return
        }
        var count = 1
        if let last = lastClick, Date().timeIntervalSince(last.at) < NSEvent.doubleClickInterval,
           hypot(last.point.x - point.x, last.point.y - point.y) < 5 { count = last.count % 3 + 1 }
        lastClick = (Date(), point, count)
        post(.leftMouseDown, at: point, clicks: count)
        post(.leftMouseUp, at: point, clicks: count)
    }

    private func hold(for deviceID: String) {
        guard heldBy == nil else { return }
        heldBy = deviceID
        post(.leftMouseDown, at: pointer, clicks: 1)
    }

    private func release() {
        guard heldBy != nil else { return }
        heldBy = nil
        post(.leftMouseUp, at: pointer, clicks: 1)
    }

    private func scroll(_ x: Double, _ y: Double) {
        // Whole pixels only; the rest waits for the next one, or a slow scroll would not move.
        scrollRest.x += x
        scrollRest.y += y
        let dx = scrollRest.x.rounded(.towardZero), dy = scrollRest.y.rounded(.towardZero)
        guard dx != 0 || dy != 0 else { return }
        scrollRest.x -= dx
        scrollRest.y -= dy
        CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(dy), wheel2: Int32(dx), wheel3: 0)?
            .post(tap: .cghidEventTap)
    }

    // MARK: keys

    private func press(code: CGKeyCode) {
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
            event?.flags = []                       // not whatever is held on the Mac's own keyboard
            event?.post(tap: .cghidEventTap)
        }
    }

    private func press(_ key: MacCommand.Key) {
        let code: CGKeyCode = switch key {
        case .return: 36
        case .tab: 48
        case .delete: 51
        case .escape: 53
        case .left: 123
        case .right: 124
        case .down: 125
        case .up: 126
        }
        press(code: code)
    }

    /// What was typed is never logged or kept.
    private func type(delete: Int, _ text: String) {
        for _ in 0..<delete { press(.delete) }
        for character in text {
            if character.isNewline { press(.return); continue }
            let units = Array(character.utf16)
            for down in [true, false] {
                let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)
                event?.flags = []
                event?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
                event?.post(tap: .cghidEventTap)
            }
        }
    }

    /// The media keys of a keyboard: whatever plays on the Mac answers them.
    private func press(_ key: MacCommand.MediaKey) {
        let code: Int? = switch key {
        case .play: 16
        case .next: 17
        case .previous: 18
        case .shuffle, .repeat: Int?.none // a keyboard has no key for them
        }
        guard let code else { return }
        for state in [0xA, 0xB] {
            NSEvent.otherEvent(
                with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(state << 8)), timestamp: 0,
                windowNumber: 0, context: nil, subtype: 8, data1: code << 16 | state << 8, data2: -1
            )?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
#endif
}
