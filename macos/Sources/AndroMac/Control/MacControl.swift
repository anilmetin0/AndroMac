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
    @Published private(set) var trusted = !DemoMode.isOn && CGPreflightPostEventAccess()

    private struct Report: Equatable {
        var allowed: Bool, pointer: Bool, volume: Int?, muted: Bool, track: MacTrack?
    }

    private var watchers: [String: Report?] = [:]
    private var output = AudioObjectID(kAudioObjectUnknown)
    private var listening = false

    private var heldBy: String?
    private var lastClick: (at: Date, point: CGPoint, count: Int)?
    private var scrollRest = CGPoint.zero

    /// The last one announced, and by which player. Kept from launch on: a player says nothing when asked.
    private var track: (track: MacTrack, player: String)?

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
        if let new = MacTrack(note.userInfo) {
            // A second player that is only paused does not take over from the one that plays.
            if let old = track, old.player != player, old.track.playing, !new.playing { return }
            track = (new, player)
        } else if track?.player == player { track = nil }
        report()
    }

    private var playing: MacTrack? {
        track.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0.player).isEmpty ? nil : $0.track }
    }

    /// A switch in Settings or the Accessibility access changed.
    func refresh() {
        let now = !DemoMode.isOn && CGPreflightPostEventAccess()
        if trusted != now { trusted = now }
        if !pointerOn { release() }
        report()
    }

    func askForAccess() {
        guard !DemoMode.isOn, !CGPreflightPostEventAccess() else { return refresh() }
        CGRequestPostEventAccess()
    }

    /// The Allow button: macOS lists AndroMac as asking, its pane opens, and the guide beside it.
    func allow() {
        askForAccess()
        guard !DemoMode.isOn, !trusted else { return }
        SystemPermissions.openPane("com.apple.preference.security?Privacy_Accessibility")
        AccessGuide.show()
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

    private var pointerOn: Bool { Store.shared.macControl && Store.shared.macPointer && trusted }

    func handle(_ command: MacCommand, from deviceID: String) {
        switch command {
        case .watch(let on):
            if on { watchers.updateValue(nil, forKey: deviceID) } else { watchers.removeValue(forKey: deviceID) }
            if !on, heldBy == deviceID { release() }
            watchSound(!watchers.isEmpty)
            report()
        case .settings: AppState.shared.showMainWindow(.setting(.control))
        case _ where !Store.shared.macControl || command.needsPointer && !pointerOn: break
        case .volume(let value): setVolume(value)
        case .mute(let on): setMuted(on)
        case .displayOff: turnDisplayOff()
        case .lock: lock()
        case .media(let key): SystemPlayer.shared.ignoreKeys(); press(key)
        case .move(let x, let y): move(x, y)
        case .scroll(let x, let y): scroll(x, y)
        case .click(let right): click(right)
        case .hold(let down): if down { hold(for: deviceID) } else { release() }
        case .key(let key): press(key)
        case .type(let delete, let text): type(delete: delete, text)
        }
    }

    func sessionEnded(_ deviceID: String) {
        if heldBy == deviceID { release() }
        guard watchers.removeValue(forKey: deviceID) != nil else { return }
        watchSound(!watchers.isEmpty)
    }

    private func report() {
        guard !watchers.isEmpty else { return }
        let now = Report(allowed: Store.shared.macControl, pointer: pointerOn, volume: volume, muted: muted,
                         track: Store.shared.macControl ? playing : nil)
        for (deviceID, last) in watchers where last != now {
            watchers[deviceID] = now
            Task {
                var message: [String: Any] = ["t": "mac_system", "allowed": now.allowed, "pointer": now.pointer, "muted": now.muted]
                message["volume"] = now.volume
                if let track = now.track {
                    message["track"] = ["title": track.title, "artist": track.artist, "playing": track.playing] as [String: Any]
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
        let code = switch key {
        case .play: 16
        case .next: 17
        case .previous: 18
        }
        for state in [0xA, 0xB] {
            NSEvent.otherEvent(
                with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(state << 8)), timestamp: 0,
                windowNumber: 0, context: nil, subtype: 8, data1: code << 16 | state << 8, data2: -1
            )?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
}
