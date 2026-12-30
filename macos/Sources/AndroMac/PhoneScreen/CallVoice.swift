// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
@preconcurrency import AVFoundation

/// Talking on the phone's call through this Mac, over the debugging connection the phone's screen uses.
/// macOS 26 and later hand no app a call's sound over Bluetooth, and Android hands it to no app at all, only
/// to the shell: a small program (CallLine.java) runs there while the call is on the Mac, and nothing is kept.
@MainActor
final class CallVoice: ObservableObject {
    static let shared = CallVoice()
    static let available = true

    enum Phase { case off, opening, on, closing }
    @Published private(set) var phase = Phase.off
    /// The phone whose call it is.
    @Published private(set) var deviceID: String?
    @Published private(set) var error: String?
    /// Shown while the call is on the Mac.
    @Published private(set) var warning: String?
    @Published private(set) var muted = false

    var busy: Bool { phase != .off }
    private var line: Line?
    private var attempt = UUID()

    private init() {
        // The phone gets its microphone and volume back as soon as the connection closes.
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { CallVoice.shared.stop() }
        }
    }

    func isOn(_ id: String?) -> Bool { id != nil && deviceID == id && (phase == .on || phase == .opening) }

    func toggle(on phone: AppState.DeviceState?) {
        if busy { return stop() }
        guard let phone, !DemoMode.isOn else { return }
        error = nil
        (phase, deviceID, muted) = (.opening, phone.id, phone.callSound?.muted == true)
        let attempt = UUID()
        self.attempt = attempt
        Task {
            guard await AVCaptureDevice.requestAccess(for: .audio) else {
                return over(attempt, String(localized: "Allow microphone access in System Settings to use call audio on your Mac"))
            }
            let adb: ScreenMirror.Adb, serial: String
            switch await ScreenMirror.shared.callLine(to: phone) {
            case .open(let to, let at, let warning):
                (adb, serial) = (to, at)
                self.warning = warning
            case .unencrypted(shizuku: true):
                return over(attempt, String(localized: "Shizuku keeps an unencrypted debugging connection open on your phone, so the call stays there. Turn off TCP mode in Shizuku’s settings."))
            case .unencrypted:
                return over(attempt, String(localized: "Your phone’s debugging connection is not encrypted, so the call stays on the phone. Restart the phone, then turn on Wireless debugging."))
            case .none:
                return over(attempt, String(localized: "Turn on Wireless debugging on the phone to talk through this Mac. Both have to be on the same Wi-Fi."))
            }
            guard self.attempt == attempt, phase == .opening else { return over(attempt, nil) }
            await tell(muted ? "muted" : "on")
            guard let line = await Line.open(adb: adb, serial: serial, muted: muted, heard: { [self] in
                guard self.attempt == attempt, phase == .opening else { return }
                phase = .on
                Journal.note("calls: voice over Wi-Fi on")
            }, ended: { [self] status in
                // 3: the call was already over.
                over(attempt, status == 0 || status == 3 ? nil : String(localized: "The phone did not hand over the call’s sound. Continue the call on the phone."))
            }) else {
                return over(attempt, String(localized: "The phone did not hand over the call’s sound. Continue the call on the phone."))
            }
            self.line = line
            line.mute(muted)                               // may have been pressed while it opened
            if phase != .opening { line.close() }          // pressed again in the meantime
        }
    }

    func stop() {
        guard busy else { return }
        phase = .closing
        line?.close()
    }

    func toggleMute() {
        muted.toggle()
        line?.mute(muted)
        Task { await tell(muted ? "muted" : "on") }
    }

    /// The user had muted themselves on the phone before the call came here.
    func wasMuted(on id: String) {
        guard deviceID == id, busy else { return }
        muted = true
        line?.mute(true)
    }

    /// The phone takes its microphone and volume back by itself when this Mac is lost.
    private func tell(_ how: String) async {
        if let deviceID, busy { _ = await Server.shared.send(["t": "call_audio", "mac": how], to: deviceID) }
    }

    private func over(_ attempt: UUID, _ problem: String?) {
        guard self.attempt == attempt else { return }
        // Stopped by the user: whatever the program said on its way out is no problem of theirs.
        error = phase == .closing ? nil : problem
        warning = nil
        if let problem { Journal.note("calls: voice over Wi-Fi ended, \(phase): \(problem.prefix(40))") }
        line = nil
        if let id = deviceID { Task { _ = await Server.shared.send(["t": "call_audio", "mac": "off"], to: id) } }
        (phase, deviceID, muted) = (.off, nil, false)
        ScreenMirror.shared.callLineClosed()
    }
}

/// The program on the phone, this Mac's microphone and its speaker. Off the main thread throughout.
private final class Line: @unchecked Sendable {
    private static let rate = 16_000.0
    /// 20 ms of 16 bit sound.
    private static let frame = 640
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let sending = DispatchQueue(label: "dev.andromac.call.send", qos: .userInteractive)
    private let audio = DispatchQueue(label: "dev.andromac.call.audio", qos: .userInitiated)
    private let lock = NSLock()
    // Under the lock.
    private var muted = false
    private var waiting = 0
    private var queued = 0
    // On `sending`.
    private var held = Data()
    // On `audio`.
    private var engine: AVAudioEngine?
    private var closed = false
    private var watch: NSObjectProtocol?
    private let player = AVAudioPlayerNode()
    private let caller = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false)!

    static func open(adb: ScreenMirror.Adb, serial: String, muted: Bool, heard: @escaping @MainActor () -> Void,
                     ended: @escaping @MainActor (Int32) -> Void) async -> Line? {
        guard let jar = Bundle.main.url(forResource: "call-line", withExtension: "jar") else { return nil }
        let there = "/data/local/tmp/andromac-call-line.jar"
        guard await ScreenMirror.run(adb, ["-s", serial, "push", jar.path, there]).status == 0 else { return nil }
        let line = Line()
        line.mute(muted)
        return line.start(adb, serial, there, heard: heard, ended: ended) ? line : nil
    }

    private func start(_ adb: ScreenMirror.Adb, _ serial: String, _ jar: String,
                       heard: @escaping @MainActor () -> Void, ended: @escaping @MainActor (Int32) -> Void) -> Bool {
        process.executableURL = adb.url
        process.environment = adb.environment
        // However it ends, a lost connection included, the phone gets its microphone and volume back.
        process.arguments = ["-s", serial, "shell", "-T", "trap '' HUP PIPE; export CLASSPATH=\(jar); app_process / CallLine; s=$?; app_process / CallLine restore; rm -f \(jar); exit $s"]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        // A write to a program that has gone is an error to catch, not a signal that ends the app.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        process.terminationHandler = { [self] process in
            stopSound()
            let status = process.terminationStatus
            Task { @MainActor in ended(status) }
        }
        do { try process.run() } catch { return false }
        Thread.detachNewThread { [self] in listen(heard) }
        // The phone answers within a second or two; one that does not never will.
        DispatchQueue.global().asyncAfter(deadline: .now() + 10) { [self] in
            if lock.withLock({ !began }), process.isRunning { process.terminate() }
        }
        return true
    }

    private var began = false

    private func listen(_ heard: @escaping @MainActor () -> Void) {
        let handle = output.fileHandleForReading
        var odd = Data()
        while case let data = handle.availableData, !data.isEmpty {
            if lock.withLock({ let first = !began; began = true; return first }) {
                startSound()
                Task { @MainActor in heard() }
            }
            odd.append(data)
            let whole = odd.count & ~1
            play(odd.prefix(whole))
            odd = Data(odd.dropFirst(whole))
        }
    }

    func mute(_ value: Bool) { lock.withLock { muted = value } }

    /// The end of its input is what the program waits for; one that hangs is ended.
    func close() {
        stopSound()
        sending.async { [self] in try? input.fileHandleForWriting.close() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 4) { [self] in if process.isRunning { process.terminate() } }
    }

    // MARK: sound

    private func startSound() {
        audio.async { [self] in
            // Headphones put on or taken off in the middle of the call: the engine stops and has to be made again.
            watch = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: nil) { [weak self] note in
                let changed = note.object as? AVAudioEngine
                self?.audio.async { [weak self] in
                    guard let self, let engine, engine === changed, !engine.isRunning else { return }
                    makeEngine()
                }
            }
            makeEngine()
        }
    }

    private func stopSound() {
        audio.async { [self] in
            closed = true
            if let watch { NotificationCenter.default.removeObserver(watch) }
            watch = nil
            engine?.inputNode.removeTap(onBus: 0)
            engine?.stop()
            engine = nil
        }
    }

    private func makeEngine() {
        guard !closed else { return }
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine?.detach(player)
        lock.withLock { queued = 0 }
        let engine = AVAudioEngine()
        self.engine = engine
        // Without its echo cancelling the caller would hear themselves from this Mac's speaker.
        do { try engine.inputNode.setVoiceProcessingEnabled(true) } catch { Journal.note("calls: no echo cancelling, \(error.localizedDescription)") }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: caller)
        let from = engine.inputNode.outputFormat(forBus: 0)
        guard from.sampleRate > 0,
              let one = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: from.sampleRate, channels: 1, interleaved: false),
              let wire = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: Self.rate, channels: 1, interleaved: true),
              let converter = AVAudioConverter(from: one, to: wire) else { return Journal.note("calls: no microphone") }
        // shortcut: a tap adds up to 100 ms; an AVAudioSinkNode when that is felt in a talk.
        engine.inputNode.installTap(onBus: 0, bufferSize: 960, format: from) { [weak self] buffer, _ in
            self?.speak(buffer, one, wire, converter)
        }
        do { try engine.start() } catch { return Journal.note("calls: no sound, \(error.localizedDescription)") }
        player.play()
    }

    private func speak(_ buffer: AVAudioPCMBuffer, _ one: AVAudioFormat, _ wire: AVAudioFormat, _ converter: AVAudioConverter) {
        // Echo cancelling gives several channels; the first is the voice.
        guard let voice = buffer.floatChannelData?[0], let mono = AVAudioPCMBuffer(pcmFormat: one, frameCapacity: buffer.frameLength),
              let out = AVAudioPCMBuffer(pcmFormat: wire, frameCapacity: UInt32(Double(buffer.frameLength) * Self.rate / one.sampleRate) + 32)
        else { return }
        mono.frameLength = buffer.frameLength
        mono.floatChannelData![0].update(from: voice, count: Int(buffer.frameLength))
        nonisolated(unsafe) var given = false
        nonisolated(unsafe) let given1 = mono
        converter.convert(to: out, error: nil) { _, status in
            status.pointee = given ? .noDataNow : .haveData
            defer { given = true }
            return given ? nil : given1
        }
        guard out.frameLength > 0 else { return }
        send(Data(bytes: out.int16ChannelData![0], count: Int(out.frameLength) * 2))
    }

    private func send(_ sound: Data) {
        // A network that stands still must not build up a delay.
        guard lock.withLock({ guard waiting < 5 else { return false }; waiting += 1; return true }) else { return }
        sending.async { [self] in
            defer { lock.withLock { waiting -= 1 } }
            held.append(sound)
            while held.count >= Self.frame {
                let quiet = lock.withLock { muted }
                let voice = quiet ? Data(count: Self.frame) : Data(held.prefix(Self.frame))
                held = Data(held.dropFirst(Self.frame))
                do { try input.fileHandleForWriting.write(contentsOf: Data([quiet ? 1 : 0]) + voice) } catch { return }
            }
        }
    }

    private func play(_ sound: Data) {
        let count = sound.count / 2
        guard count > 0, let buffer = AVAudioPCMBuffer(pcmFormat: caller, frameCapacity: UInt32(count)) else { return }
        buffer.frameLength = UInt32(count)
        sound.withUnsafeBytes { raw in
            for i in 0..<count { buffer.floatChannelData![0][i] = Float(raw.loadUnaligned(fromByteOffset: i * 2, as: Int16.self)) / 32768 }
        }
        nonisolated(unsafe) let ready = buffer
        audio.async { [self] in
            // At most a quarter of a second waits to be heard.
            guard engine?.isRunning == true, lock.withLock({ guard queued < Int(Self.rate / 4) else { return false }; queued += count; return true }) else { return }
            player.scheduleBuffer(ready) { [weak self] in self?.lock.withLock { self?.queued -= count } }
        }
    }
}
