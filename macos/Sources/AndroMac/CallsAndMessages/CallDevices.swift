// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
@preconcurrency import AVFoundation
import CoreAudio

/// The microphone and the speaker of a call that is talked on through this Mac: what the Mac itself uses, or devices
/// chosen for calls. Only for sound over Wi-Fi: over Bluetooth macOS plays the call and always takes its own devices.
enum CallDevices {
    enum Side: String {
        case microphone = "callMicrophone", speaker = "callSpeaker"

        fileprivate var scope: AudioObjectPropertyScope { self == .microphone ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput }
        fileprivate var ofTheMac: AudioDeviceID {
            read(AudioObjectID(kAudioObjectSystemObject), self == .microphone ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice, or: 0)
        }
    }

    struct Device {
        let id: AudioDeviceID
        /// Stays the same when it is unplugged and comes back, unlike `id`.
        let uid: String
        let name: String
        let wireless: Bool
    }

    /// Those the Mac's own Sound settings list. Echo cancelling takes no device that is made up of others.
    static func present(_ side: Side) -> [Device] {
        numbers(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDevices).compactMap { id in
            let kind = read(id, kAudioDevicePropertyTransportType, or: UInt32(0))
            let uid = read(id, kAudioDevicePropertyDeviceUID, or: "" as CFString) as String
            guard read(id, kAudioDevicePropertyDeviceCanBeDefaultDevice, side.scope, or: UInt32(0)) == 1, !uid.isEmpty,
                  kind != kAudioDeviceTransportTypeAggregate, kind != kAudioDeviceTransportTypeAutoAggregate,
                  side == .speaker || !onlyListensToItself(id) else { return nil }
            return Device(id: id, uid: uid, name: read(id, kAudioObjectPropertyName, or: "" as CFString) as String,
                          wireless: kind == kAudioDeviceTransportTypeBluetooth || kind == kAudioDeviceTransportTypeBluetoothLE)
        }
    }

    /// While echo is cancelled a speaker has an input too, of no known kind: what it plays. It is no microphone.
    private static func onlyListensToItself(_ id: AudioDeviceID) -> Bool {
        !numbers(id, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput).isEmpty
            && numbers(id, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput)
                .allSatisfy { read($0, kAudioStreamPropertyTerminalType, or: UInt32(0)) == kAudioStreamTerminalTypeUnknown }
    }

    private static func chosen(_ side: Side) -> String? { UserDefaults.standard.string(forKey: side.rawValue) }

    @MainActor
    private static func choose(_ uid: String?, as side: Side) {
        guard !DemoMode.isOn else { return }
        UserDefaults.standard.set(uid, forKey: side.rawValue)
        CallVoice.shared.devicesChanged()
    }

    /// What a call takes now; nil when that is what the Mac uses, which the engine follows by itself.
    static func wanted() -> CallDevicePair? {
        func byName(_ side: Side) -> [String: AudioDeviceID] { Dictionary(present(side).map { ($0.uid, $0.id) }) { first, _ in first } }
        return CallDevicePair(microphone: chosen(.microphone), speaker: chosen(.speaker),
                              microphones: byName(.microphone), speakers: byName(.speaker),
                              mac: (Side.microphone.ofTheMac, Side.speaker.ofTheMac))
    }

    /// Before the engine starts, with its echo cancelling already on: that is one unit, with the microphone on its
    /// element 1 and the speaker on 0. A device it refuses leaves that side with the Mac's own.
    static func use(in engine: AVAudioEngine) -> CallDevicePair? {
        _ = listening
        guard let wanted = wanted(), let unit = engine.inputNode.audioUnit else { return nil }
        for (element, device) in [(AudioUnitElement(1), wanted.microphone), (0, wanted.speaker)] {
            var device = device
            let status = AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, element,
                                              &device, UInt32(MemoryLayout<AudioDeviceID>.size))
            if status != noErr { Journal.note("calls: \(element == 1 ? "microphone" : "speaker") refused, \(status)") }
        }
        return wanted
    }

    /// From the first call on: a chosen device that is unplugged or comes back, and the Mac's own choice beside it.
    private static let listening: Void = {
        for what in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultInputDevice, kAudioHardwarePropertyDefaultOutputDevice] {
            var key = address(what)
            AudioObjectAddPropertyListener(AudioObjectID(kAudioObjectSystemObject), &key, { _, _, _, _ in
                Task { @MainActor in CallVoice.shared.devicesChanged() }
                return noErr
            }, nil)
        }
    }()

    // MARK: the menu

    /// In the words and the order of FaceTime's own menu.
    @MainActor
    static func menu(stop: @escaping () -> Void) -> [PanelMenu.Item] {
        [.action(String(localized: "Use phone audio"), symbol: "smartphone", run: stop), .separator]
            + rows(.microphone, String(localized: "Microphone"), symbol: "mic")
            + rows(.speaker, String(localized: "Speaker"), symbol: "speaker.wave.2")
            // Voice Isolation is the user's to turn on, in the system's own panel.
            + [.separator, .action(String(localized: "Mic Mode…"), symbol: "waveform.and.mic") {
                AVCaptureDevice.showSystemUserInterface(.microphoneModes)
            }]
    }

    @MainActor
    private static func rows(_ side: Side, _ title: String, symbol: String) -> [PanelMenu.Item] {
        let devices = present(side), chosen = chosen(side).flatMap { uid in devices.first { $0.uid == uid }?.uid }
        return [.header(title), .action(String(localized: "Use System Setting"), symbol: "gearshape", checked: chosen == nil) { choose(nil, as: side) }]
            + devices.map { device in
                .action(device.name, symbol: device.wireless ? "headphones" : symbol, checked: device.uid == chosen) { choose(device.uid, as: side) }
            }
    }

    // MARK: Core Audio

    private static func address(_ what: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: what, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func numbers(_ object: AudioObjectID, _ what: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [AudioObjectID] {
        var key = address(what, scope), size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(object, &key, 0, nil, &size) == noErr, size > 0 else { return [] }
        var found = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(object, &key, 0, nil, &size, &found) == noErr else { return [] }
        return Array(found.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    private static func read<Value>(_ object: AudioObjectID, _ what: AudioObjectPropertySelector,
                                    _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, or none: Value) -> Value {
        var key = address(what, scope), value = none, size = UInt32(MemoryLayout<Value>.size)
        let status = withUnsafeMutablePointer(to: &value) { AudioObjectGetPropertyData(object, &key, 0, nil, &size, $0) }
        return status == noErr ? value : none
    }
}
