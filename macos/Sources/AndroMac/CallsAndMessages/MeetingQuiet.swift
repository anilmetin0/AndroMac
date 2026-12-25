// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import CoreAudio
import Foundation

/// Silences the phones while an app on this Mac uses a microphone, and puts their ringers back
/// afterwards. Off until it is turned on in Settings.
///
/// Core Audio says which processes record and when that changes, so nothing is polled. A device's own
/// "running" flag would not do: a headset is one device, and playing music on it looks the same.
@MainActor
final class MeetingQuiet {
    static let shared = MeetingQuiet()

    private var watched = Set<AudioObjectID>()
    private var listening = false
    private var settling: Task<Void, Never>?
    private(set) var inMeeting = false

    private static let listKey = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyProcessObjectList,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    private static let inputKey = AudioObjectPropertyAddress(
        mSelector: kAudioProcessPropertyIsRunningInput,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    // A function, not a block: Swift hands Core Audio a new block every time, so one could never be removed.
    nonisolated private static let changed: AudioObjectPropertyListenerProc = { _, _, _, _ in
        Task { @MainActor in MeetingQuiet.shared.follow() }
        return noErr
    }

    /// The switch changed, or the app has started.
    func refresh() {
        let on = Store.shared.quietInMeetings
        if on != listening {
            listening = on
            var key = Self.listKey
            let system = AudioObjectID(kAudioObjectSystemObject)
            if on { AudioObjectAddPropertyListener(system, &key, Self.changed, nil) }
            else { AudioObjectRemovePropertyListener(system, &key, Self.changed, nil) }
        }
        follow()
    }

    private func follow() {
        let now = listening ? Self.processes() : []
        var key = Self.inputKey
        // A process that has quit took its listener with it.
        for gone in watched.subtracting(now) { AudioObjectRemovePropertyListener(gone, &key, Self.changed, nil) }
        for new in now.subtracting(watched) { AudioObjectAddPropertyListener(new, &key, Self.changed, nil) }
        watched = now
        let recording = now.contains(where: Self.records)
        settling?.cancel()
        guard recording != inMeeting else { return }
        // Dictating a sentence or recording a voice message is not a call.
        settling = Task {
            guard (try? await Task.sleep(for: .seconds(recording ? 5 : 3))) != nil else { return }
            inMeeting = recording
            for device in AppState.shared.devices { phoneReported(device.id) }
        }
    }

    /// Also called with every ringer report, so a phone that connects in the middle of a call goes
    /// quiet, and one that was away when it ended gets its ringer back.
    func phoneReported(_ deviceID: String) {
        guard let system = AppState.shared.devices.first(where: { $0.id == deviceID })?.controls.system else { return }
        var before = Store.shared.ringerBefore
        if inMeeting {
            // Once per call: a ringer the user turns on again during it stays on.
            guard before[deviceID] == nil, system.ringer == "normal" else { return }
            before[deviceID] = system.ringer
            Store.shared.ringerBefore = before
            PhoneControls.send("ringer", mode: system.canSilence ? "silent" : "vibrate", temporary: true, to: deviceID)
        } else if let old = before.removeValue(forKey: deviceID) {
            Store.shared.ringerBefore = before
            if system.ringer != old { PhoneControls.send("ringer", mode: old, to: deviceID) }
        }
    }

    /// This phone is disconnected during the call: nothing would give its ringer back later.
    func handBack(_ deviceID: String) -> [String: String] {
        Store.shared.ringerBefore.removeValue(forKey: deviceID).map { [deviceID: $0] } ?? [:]
    }

    /// The Mac is going to sleep or quitting, and the link with it: what each connected phone's
    /// ringer goes back to. A phone that is away gets its own when it is back.
    func handBack() -> [String: String] {
        settling?.cancel()
        inMeeting = false
        let here = Set(AppState.shared.devices.map(\.id))
        let ringers = Store.shared.ringerBefore.filter { here.contains($0.key) }
        if !ringers.isEmpty { Store.shared.ringerBefore = Store.shared.ringerBefore.filter { !here.contains($0.key) } }
        return ringers
    }

    private static func processes() -> Set<AudioObjectID> {
        var key = listKey, size = UInt32(0)
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &key, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &key, 0, nil, &size, &ids) == noErr else { return [] }
        return Set(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    private static func records(_ process: AudioObjectID) -> Bool {
        var key = inputKey, on = UInt32(0), size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(process, &key, 0, nil, &size, &on) == noErr, on == 1 else { return false }
        var name = "" as CFString
        key.mSelector = kAudioProcessPropertyBundleID
        size = UInt32(MemoryLayout<CFString>.size)
        let known = withUnsafeMutablePointer(to: &name) { AudioObjectGetPropertyData(process, &key, 0, nil, &size, $0) == noErr }
        // macOS's own listeners hold the microphone all day: Siri waiting for its name, and a daemon
        // that, unlike any app, has no bundle identifier.
        return known && !(name as String).isEmpty
            && (name as String).range(of: "speech|siri|assistantd", options: [.regularExpression, .caseInsensitive]) == nil
    }
}
