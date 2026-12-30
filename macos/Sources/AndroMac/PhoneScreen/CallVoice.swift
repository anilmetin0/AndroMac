// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
@preconcurrency import AVFoundation
import os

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
    /// The phone whose Shizuku is in the way.
    @Published private(set) var blocked: AppState.DeviceState?
    /// Shown while the call is on the Mac.
    @Published private(set) var warning: String?
    /// The phone those two are about.
    private(set) var tried: String?
    @Published private(set) var muted = false

    var busy: Bool { phase != .off }
    private var line: Line?
    /// Its sound is starting, its program not yet.
    private var warm: Line?
    private var attempt = UUID()

    private init() {
        // The phone gets its microphone and volume back as soon as the connection closes.
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { CallVoice.shared.stop() }
        }
    }

    func isOn(_ id: String?) -> Bool { id != nil && deviceID == id && (phase == .on || phase == .opening) }

    func toggle(on phone: AppState.DeviceState?) {
        if busy { stop() } else { start(on: phone) }
    }

    /// A call answered or dialled on this Mac is talked on here, without another press. Only with a phone whose screen
    /// has opened here before, and without a word where it cannot be: the call then goes on at the phone.
    /// `answering`: it was answered here this moment and has not begun yet. All that takes time starts now.
    func bring(from phone: AppState.DeviceState?, answering: Bool = false) {
        guard !busy, let phone, Store.shared.phoneCodecs[phone.id] != nil else { return }
        start(on: phone, asked: false, answering: answering)
    }

    func start(on phone: AppState.DeviceState?, asked: Bool = true, answering: Bool = false, stopsShizuku: Bool = false) {
        guard !busy, let phone, !DemoMode.isOn else { return }
        (error, blocked, tried) = (nil, nil, phone.id)
        let began = ContinuousClock.now
        (phase, deviceID, muted) = (.opening, phone.id, phone.callSound?.muted == true)
        let attempt = UUID()
        self.attempt = attempt
        Task {
            guard await AVCaptureDevice.requestAccess(for: .audio) else {
                return over(attempt, String(localized: "Allow microphone access in System Settings to use call audio on your Mac"))
            }
            guard AVCaptureDevice.default(for: .audio) != nil else {
                return over(attempt, String(localized: "Connect a microphone to this Mac to talk on the call here."))
            }
            // The phone gives its microphone and sound to a Mac that asks, which older versions cannot.
            guard phone.caps.contains("adb_plain") else { return over(attempt, asked ? String(localized: "Update AndroMac on the phone") : nil) }
            guard self.attempt == attempt, phase == .opening else { return over(attempt, nil) }
            // The Mac's sound takes a second to start, and finding the phone and its program take as long.
            let line = Line()
            warm = line
            line.mute(muted)
            line.startSound()
            let adb: ScreenMirror.Adb, serial: String
            switch await ScreenMirror.shared.callLine(to: phone, stopsShizuku: stopsShizuku, wanted: { self.attempt == attempt && phase == .opening }) {
            case .open(let to, let at):
                (adb, serial) = (to, at)
                if self.attempt == attempt, AdbOutput.isWireless(at) { warning = ScreenMirror.unpatched(phone.id) }
            case .unencrypted(let shizuku):
                if shizuku, self.attempt == attempt, phase == .opening { blocked = phone }
                return over(attempt, ScreenMirror.unencrypted(shizuku: shizuku))
            case .closed: return over(attempt, ScreenMirror.allowAgain)
            case .stranger, .gone:
                return over(attempt, asked ? String(localized: "Turn on Wireless debugging on the phone to talk through this Mac. Both have to be on the same Wi-Fi.") : nil)
            }
            guard self.attempt == attempt, phase == .opening else { return over(attempt, nil) }
            await tell(muted ? "muted" : "on", starts: true)
            guard await line.open(adb: adb, serial: serial, answering: answering, heard: { [self] in
                guard self.attempt == attempt, phase == .opening else { return }
                phase = .on
                // The phone's call screen shows the Mac from now on.
                Task { await tell(muted ? "muted" : "on") }
                Journal.note("calls: voice over Wi-Fi on after \(began.duration(to: .now).formatted(.units(allowed: [.seconds], fractionalPart: .show(length: 1))))")
            }, ended: { [self] status in
                // 3: the call was already over. 4: it is an app's own.
                over(attempt, status == 0 || status == 3 || status == 4 && !asked ? nil : phase == .on ? String(localized: "The connection to the phone was lost. Continue the call on the phone.") : status == 4 ? String(localized: "Calls in apps such as WhatsApp stay on the phone. Only a normal phone call can move to this Mac.") : String(localized: "The phone did not hand over the call’s sound. Continue the call on the phone."))
            }) else {
                return over(attempt, String(localized: "The phone did not hand over the call’s sound. Continue the call on the phone."))
            }
            guard self.attempt == attempt, busy else { return line.close() }      // pressed again in the meantime, or over already
            (self.line, warm) = (line, nil)
            line.mute(muted)                               // may have been pressed while it opened
        }
    }

    func stop() {
        guard busy else { return }
        if let deviceID, BluetoothCalls.shared.isPhone(deviceID) { BluetoothCalls.shared.leftToPhone() }
        // Still looking for the phone, which can take a while: what comes of it is nobody's any more.
        guard let line else {
            over(attempt, nil)
            return attempt = UUID()
        }
        phase = .closing
        line.close()
    }

    func toggleMute() {
        muted.toggle()
        line?.mute(muted)
        Task { await tell(muted ? "muted" : "on") }
    }

    /// Another microphone or speaker was chosen for calls, or one came or went.
    func devicesChanged() { (line ?? warm)?.devicesChanged() }

    /// The user had muted themselves on the phone before the call came here.
    func wasMuted(on id: String) {
        guard deviceID == id, busy else { return }
        muted = true
        line?.mute(true)
    }

    /// The phone or its speaker was chosen in the phone's call screen.
    func wentBack(on id: String) { if deviceID == id { stop() } }

    /// The phone takes its microphone and volume back by itself when this Mac is lost.
    private func tell(_ how: String, starts: Bool = false) async {
        if let deviceID, busy { _ = await Server.shared.send(["t": "call_audio", "mac": how, "start": starts], to: deviceID) }
    }

    private func over(_ attempt: UUID, _ problem: String?) {
        guard self.attempt == attempt else { return ScreenMirror.shared.callLineClosed() }
        // Stopped by the user: whatever the program said on its way out is no problem of theirs.
        error = phase == .closing ? nil : problem
        warning = nil
        if let problem { Journal.note("calls: voice over Wi-Fi ended, \(phase): \(problem.prefix(40))") }
        line = nil
        warm?.stopSound()
        warm = nil
        if let id = deviceID { Task { _ = await Server.shared.send(["t": "call_audio", "mac": "off"], to: id) } }
        (phase, deviceID, muted) = (.off, nil, false)
        ScreenMirror.shared.callLineClosed()
    }
}

/// The program on the phone, this Mac's microphone and its speaker. Off the main thread throughout.
private final class Line: @unchecked Sendable {
    private static let rate = 16_000.0
    /// 10 ms of 16 bit sound.
    private static let frame = 320
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let sending = DispatchQueue(label: "dev.andromac.call.send", qos: .userInteractive)
    private let audio = DispatchQueue(label: "dev.andromac.call.audio", qos: .userInitiated)
    private let lock = NSLock()
    // Under the lock.
    private var muted = false
    private var waiting = 0
    /// The loudest sample of this Mac's microphone and of the caller, for the problem report: which side was silent.
    private var loudest: (here: Int16, there: Int16) = (0, 0)
    // On `sending`.
    private var held = Data()
    // On `audio`.
    private var engine: AVAudioEngine?
    private var closed = false
    private var devices: CallDevicePair?
    private var watch: NSObjectProtocol?
    /// Plays the caller a touch faster or slower, as their buffer asks.
    private let pace = AVAudioUnitVarispeed()
    /// The sound hardware takes from it: a lock that lends its holder the priority of who waits.
    private let caller = OSAllocatedUnfairLock(initialState: CallBuffer())

    func open(adb: ScreenMirror.Adb, serial: String, answering: Bool, heard: @escaping @MainActor () -> Void,
              ended: @escaping @MainActor (Int32) -> Void) async -> Bool {
        guard let jar = Bundle.main.url(forResource: "call-line", withExtension: "jar") else { return false }
        let there = "/data/local/tmp/andromac-call-line.jar"
        guard await ScreenMirror.run(adb, ["-s", serial, "push", jar.path, there]).status == 0,
              !audio.sync(execute: { closed }) else { return false }         // stopped in the meantime: the phone is left alone
        return start(adb, serial, there, answering: answering, heard: heard, ended: ended)
    }

    private func start(_ adb: ScreenMirror.Adb, _ serial: String, _ jar: String, answering: Bool,
                       heard: @escaping @MainActor () -> Void, ended: @escaping @MainActor (Int32) -> Void) -> Bool {
        process.executableURL = adb.url
        process.environment = adb.environment
        // However it ends, a lost connection included, the phone gets its microphone and volume back.
        process.arguments = ["-s", serial, "shell", "-T", "trap '' HUP PIPE; export CLASSPATH=\(jar); app_process / CallLine\(answering ? " answering" : ""); s=$?; app_process / CallLine restore; exit $s"]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        // A write to a program that has gone is an error to catch, not a signal that ends the app.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        process.terminationHandler = { [self] process in
            stopSound()
            let (here, there) = lock.withLock { loudest }
            let (gaps, piled) = caller.withLock { ($0.gaps, $0.piled) }
            Journal.note("calls: voice over Wi-Fi closed, loudest \(String(format: "%.1f %% here, %.1f %% there", Double(here) / 327.67, Double(there) / 327.67)), \(gaps) gaps, \(piled) ms cut at the start")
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

    func startSound() {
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

    func stopSound() {
        audio.async { [self] in
            closed = true
            if let watch { NotificationCenter.default.removeObserver(watch) }
            watch = nil
            endEngine()
        }
    }

    func devicesChanged() {
        audio.async { [self] in if engine != nil, CallDevices.wanted() != devices { makeEngine() } }
    }

    /// With its echo cancelling left on, one in three of the engines made after it runs without a sound either way.
    private func endEngine() {
        engine?.stop()
        try? engine?.inputNode.setVoiceProcessingEnabled(false)
        engine?.detach(pace)
        engine = nil
    }

    private func makeEngine() {
        guard !closed else { return }
        endEngine()
        let engine = AVAudioEngine()
        self.engine = engine
        // Without its echo cancelling the caller would hear themselves from this Mac's speaker.
        do { try engine.inputNode.setVoiceProcessingEnabled(true) } catch { Journal.note("calls: no echo cancelling, \(error.localizedDescription)") }
        devices = CallDevices.use(in: engine)
        // Not a player node: its play() ends the app when headphones take their time to start.
        let sound = AVAudioFormat(standardFormatWithSampleRate: Self.rate, channels: 1)!
        let speaker = AVAudioSourceNode(format: sound) { [caller] _, _, count, list in
            guard let out = list.pointee.mBuffers.mData else { return noErr }
            caller.withLockUnchecked { $0.take(.init(start: out.assumingMemoryBound(to: Float.self), count: Int(count))) }
            return noErr
        }
        engine.attach(speaker)
        engine.attach(pace)
        pace.rate = 1
        engine.connect(speaker, to: pace, format: sound)
        engine.connect(pace, to: engine.mainMixerNode, format: sound)
        let from = engine.inputNode.outputFormat(forBus: 0)
        guard from.sampleRate > 0,
              let one = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: from.sampleRate, channels: 1, interleaved: false),
              let wire = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: Self.rate, channels: 1, interleaved: true),
              let converter = AVAudioConverter(from: one, to: wire) else { return Journal.note("calls: no microphone") }
        // Not a tap, which hands the sound over 100 ms late. Echo cancelling gives several channels; the first is the voice.
        let microphone = AVAudioSinkNode { [weak self] _, count, list in
            // Not before the phone's program is there, and a network that stands still must not build up a delay.
            guard let self, let voice = list.pointee.mBuffers.mData,
                  lock.withLock({ guard began, waiting < 10 else { return false }; waiting += 1; return true }) else { return noErr }
            let sound = Data(bytes: voice, count: Int(count) * MemoryLayout<Float>.size)
            sending.async { [self] in
                speak(sound, one, wire, converter)
                lock.withLock { waiting -= 1 }
            }
            return noErr
        }
        engine.attach(microphone)
        engine.connect(engine.inputNode, to: microphone, format: from)
        do { try engine.start() } catch { return Journal.note("calls: no sound, \(error.localizedDescription)") }
        // Nothing from while the engine started.
        let fresh = CallBuffer()
        caller.withLock { $0 = fresh }
        // Now and then one still runs without a sound. Headphones may take a second or two to begin.
        audio.asyncAfter(deadline: .now() + 3) { [weak self, weak engine] in
            guard let self, let engine, engine === self.engine, !caller.withLock({ $0.asked }) else { return }
            Journal.note("calls: the sound did not start, trying again")
            makeEngine()
        }
    }

    private func speak(_ sound: Data, _ one: AVAudioFormat, _ wire: AVAudioFormat, _ converter: AVAudioConverter) {
        let count = UInt32(sound.count / MemoryLayout<Float>.size)
        guard let mono = AVAudioPCMBuffer(pcmFormat: one, frameCapacity: count),
              let out = AVAudioPCMBuffer(pcmFormat: wire, frameCapacity: UInt32(Double(count) * Self.rate / one.sampleRate) + 32)
        else { return }
        mono.frameLength = count
        _ = sound.copyBytes(to: UnsafeMutableBufferPointer(start: mono.floatChannelData![0], count: Int(count)))
        nonisolated(unsafe) var given = false
        nonisolated(unsafe) let given1 = mono
        converter.convert(to: out, error: nil) { _, status in
            status.pointee = given ? .noDataNow : .haveData
            defer { given = true }
            return given ? nil : given1
        }
        guard out.frameLength > 0 else { return }
        let peak = Self.peak(UnsafeBufferPointer(start: out.int16ChannelData![0], count: Int(out.frameLength)))
        lock.withLock { loudest.here = max(loudest.here, peak) }
        send(Data(bytes: out.int16ChannelData![0], count: Int(out.frameLength) * 2))
    }

    private static func peak(_ sound: some Sequence<Int16>) -> Int16 { sound.reduce(0) { max($0, $1 == .min ? .max : abs($1)) } }

    /// On `sending`.
    private func send(_ sound: Data) {
        held.append(sound)
        while held.count >= Self.frame {
            let quiet = lock.withLock { muted }
            let voice = quiet ? Data(count: Self.frame) : Data(held.prefix(Self.frame))
            held = Data(held.dropFirst(Self.frame))
            do { try input.fileHandleForWriting.write(contentsOf: Data([quiet ? 1 : 0]) + voice) } catch { return }
        }
    }

    private func play(_ sound: Data) {
        let samples = sound.withUnsafeBytes { raw in (0..<raw.count / 2).map { raw.loadUnaligned(fromByteOffset: $0 * 2, as: Int16.self) } }
        guard !samples.isEmpty else { return }
        let peak = Self.peak(samples)
        lock.withLock { loudest.there = max(loudest.there, peak) }
        guard let rate = caller.withLock({ $0.add(samples) }) else { return }
        audio.async { [self] in pace.rate = rate }
    }
}
