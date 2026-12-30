// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import AVFoundation
import CoreBluetooth
@preconcurrency import IOBluetooth
import SwiftUI
import UserNotifications

/// macOS also subscribes to the phone's text messages, reads each new one, and brings the app down with an exception
/// on one it cannot decode. Messages come over AndroMac's own connection, so the phone is never asked for them here.
private final class HandsFree: IOBluetoothHandsFreeDevice {
    override func send(atCommand command: String!) {
        if ["AT+CSMS", "AT+CMGF", "AT+CNMI", "AT+CNMA", "AT+CMGR"].contains(where: { command?.hasPrefix($0) == true }) { return }
        super.send(atCommand: command)
    }
}

/// HFP uses the system Bluetooth pairing, independently of AndroMac's encrypted LAN session.
/// No Android polling, call-log permission or default-dialer replacement is needed.
@MainActor
final class BluetoothCalls: NSObject, ObservableObject, IOBluetoothHandsFreeDeviceDelegate, IOBluetoothDeviceAsyncCallbacks {
    static let shared = BluetoothCalls()
    /// macOS 26 and later never open a call's sound for an app. `CallVoice` is the way there.
    static let carriesSound = if #available(macOS 26, *) { false } else { true }
    nonisolated static let notificationCategoryID = "andromac.calls"
    nonisolated static let answerAction = "andromac.call.answer"
    nonisolated static let declineAction = "andromac.call.decline"
    private var callToken = UUID().uuidString
    struct Phone: Identifiable, Equatable { let id: String; let name: String }
    @Published private(set) var phones: [Phone] = []
    @Published private(set) var connected = false
    @Published private(set) var connecting = false
    @Published private(set) var incoming = false {
        didSet {
            guard incoming != oldValue else { return }
            if incoming { forgetOldContact(); error = nil }
            LiveActivities.shared.draw()
            guard !DemoMode.isOn else { return }
            let center = UNUserNotificationCenter.current()
            center.removeDeliveredNotifications(withIdentifiers: [Self.notificationCategoryID])
            center.removePendingNotificationRequests(withIdentifiers: [Self.notificationCategoryID])
            callToken = UUID().uuidString
            firstBanner?.cancel(); firstBanner = nil
            guard incoming else { return }
            firstBanner = Task { [weak self] in
                try? await Task.sleep(for: .seconds(1))
                if !Task.isCancelled { self?.announce() }
            }
            LiveActivities.shared.rang(quiet: isQuiet)
            if contact != nil { announce() }
        }
    }
    @Published private(set) var active = false {
        didSet {
            guard active != oldValue else { return }
            startedAt = active ? LiveActivities.shared.callStart ?? Date() : nil
            LiveActivities.shared.draw()
        }
    }
    /// A call on its way out, from here or from the phone, until somebody picks up.
    @Published private(set) var dialing = false {
        didSet {
            guard dialing != oldValue else { return }
            if dialing { forgetOldContact() }
            dialedAt = dialing ? Date() : nil
            LiveActivities.shared.draw()
        }
    }
    private var dialedAt: Date?
    var busy: Bool { incoming || active || dialing }
    /// The phone was given a number and has not begun to call it: a second click would call twice.
    @Published private(set) var asking = false {
        didSet {
            askingEnds?.cancel()
            guard asking else { return }
            askingEnds = Task { [weak self] in
                try? await Task.sleep(for: .seconds(10))
                if !Task.isCancelled { self?.asking = false }
            }
        }
    }
    private var askingEnds: Task<Void, Never>?
    /// When this call was picked up: the phone's own count, else as far as this Mac saw it.
    @Published private(set) var startedAt: Date?
    /// The phone's count of a call that was already under way when this Mac joined it.
    func began(_ date: Date) {
        guard active, let own = startedAt, date < own.addingTimeInterval(-1) else { return }
        startedAt = date
        LiveActivities.shared.draw()
    }
    /// The Mac's microphone in this call; the next call starts with it on.
    @Published private(set) var muted = false
    @Published private(set) var audioConnected = false
    @Published private(set) var phoneName = ""
    @Published private(set) var caller = ""
    /// The contact's name, from the phone's own call notification. Bluetooth brings only the number.
    @Published private var contact: (name: String, pkg: String, at: Date)?
    /// The phone's notification may come just before the ring; an older one was another call's.
    private func forgetOldContact() { if let at = contact?.at, Date().timeIntervalSince(at) > 10 { contact = nil } }
    /// Whose number was dialled here, until the phone's own notification brings the name.
    private var dialled: (number: String, name: String)?
    var who: String {
        if let contact { return contact.name }
        if let dialled, dialled.number == caller { return dialled.name }
        return caller.isEmpty ? phoneName : caller
    }
    @Published private(set) var error: String?
    /// The number of a `tel:` link, until the keypad takes it over.
    @Published var linkedNumber: String?
    @Published var selectedID = UserDefaults.standard.string(forKey: "callPhone") ?? ""
    private var handsFree: IOBluetoothHandsFreeDevice?
    private var timeout: Task<Void, Never>?
    /// When the phone's call channel was last dialled: it gets a moment to answer before the next try.
    private var called = Date.distantPast
    private var renewed = false
    /// The last call's clean-up, a moment after it.
    private var ending: Task<Void, Never>?
    private var audioTimeout: Task<Void, Never>?
    private var audio = CallAudio()
    private var quiet = false
    /// Set while a connected phone is bonding with this Mac on its own (`bt_pair`).
    @Published private(set) var pairing = false
    @Published private(set) var pairNote: String?
    private var pairedBefore: Set<String> = []
    /// Asked to pair if the phone macOS already knows does not answer.
    private var fallback: String?
    private var pairTimeout: Task<Void, Never>?
    private var pairingDeviceID: String?

    static var notificationCategory: UNNotificationCategory {
        UNNotificationCategory(identifier: notificationCategoryID, actions: [
            UNNotificationAction(identifier: answerAction, title: String(localized: "Answer"), options: [.foreground]),
            UNNotificationAction(identifier: declineAction, title: String(localized: "Decline"), options: [.destructive]),
        ], intentIdentifiers: [])
    }

    /// The call's banner waits up to a second for the contact's name: the same banner sent again
    /// could cut its ring short.
    private var firstBanner: Task<Void, Never>?

    /// Rings the first time only.
    private func announce() {
        let first = firstBanner != nil
        firstBanner?.cancel(); firstBanner = nil
        let content = UNMutableNotificationContent()
        content.title = who
        content.body = String(localized: "Incoming call")
        content.categoryIdentifier = Self.notificationCategoryID
        content.userInfo = ["callToken": callToken]
        content.sound = first && !isQuiet && !alerts("silent") && Store.shared.notificationSound ? AlertSound.ring(for: contact?.pkg) : nil
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: Self.notificationCategoryID, content: content, trigger: nil))
    }

    private var isQuiet: Bool {
        contact.map { AppModes.shared.isQuiet($0.pkg) } == true
            || AppState.shared.devices.contains { isPhone($0.id) && DoNotDisturb.shared.isQuiet($0.id) }
            || alerts("history", "off")
    }

    var isOff: Bool { alerts("off") }

    /// Whether the user chose one of these for the alerts of the phone with the call.
    private func alerts(_ choices: String...) -> Bool {
        Store.shared.pairedDevices.contains { isPhone($0.id) && Store.shared.alerts(from: $0.id).map(choices.contains) == true }
    }

    func notificationAction(_ action: String, token: String) {
        guard incoming, token == callToken else { return }
        if action == Self.answerAction { answer() }
        else if action == Self.declineAction { endCall() }
        else if !LiveActivities.shared.openIsland() { AppState.shared.showMainWindow(.phone) }
    }

    /// The phone's notification of a call. True when the call is already shown here, so that one
    /// call does not bring two banners.
    func named(_ name: String, by pkg: String, on deviceID: String) -> Bool {
        guard connected, !name.isEmpty, isPhone(deviceID), !busy || shows(pkg, on: deviceID) else { return false }
        let news = contact?.name != name
        contact = (name, pkg, Date())
        if busy { LiveActivities.shared.draw() }
        if incoming, news { announce() }
        return busy
    }

    /// Bluetooth knows its phone by name only (`CallPhone`).
    func isPhone(_ deviceID: String) -> Bool {
        CallPhone.matches(deviceID, name: phoneName, phones: Store.shared.pairedDevices.map { ($0.id, $0.name) },
                          connected: AppState.shared.devices.count, inCall: LiveActivities.shared.inCall)
    }

    /// Whether a call the phone tells of is the one shown here, not another phone's or another app's.
    func shows(_ pkg: String, on deviceID: String) -> Bool {
        busy && isPhone(deviceID) && (contact == nil || contact?.pkg == pkg)
    }

    /// The switch in Settings, and the Bluetooth permission once it is given: finds the phone, or
    /// asks it to pair, and connects.
    func setUp() {
        guard !DemoMode.isOn, UserDefaults.standard.bool(forKey: "bluetoothCallsEnabled"), handsFree == nil, !pairing else { return }
        switch CBManager.authorization {
        case .allowedAlways: break
        case .notDetermined: return SystemPermissions.shared.request(.bluetooth)
        default: return
        }
        refresh()
        if let phone = AppState.shared.focusedDevice, phone.caps.contains("bt_pair") { pair(with: phone.id) } else { connect() }
    }

    func bootstrap() {
        guard UserDefaults.standard.bool(forKey: "bluetoothCallsEnabled") else { return }
        refresh()
        connect(quietly: true)
    }

    /// A phone's AndroMac link came up or spoke, or the panel was opened: calls that dropped out of
    /// range connect again by themselves.
    /// [reporting]: only a battery report. After a try that failed those wait a quarter of an hour: the
    /// phone's Bluetooth is off, and every percent would search for it again.
    func phoneArrived(reporting: Bool = false) {
        guard !reporting || Date() >= retryAfter, handsFree == nil, !DemoMode.isOn, UserDefaults.standard.bool(forKey: "bluetoothCallsEnabled"), CBManager.authorization == .allowedAlways,
              IOBluetoothHostController.default()?.powerState == kBluetoothHCIPowerStateON else { return }
        bootstrap()
    }

    func refresh() {
        guard !DemoMode.isOn else { return }
        // Listing is user-triggered, not a background discovery scan.
        let found = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []).compactMap { device -> Phone? in
            // Headphones and speakers are in the same list. Services are no guide: a phone may not
            // have told them yet.
            guard device.deviceClassMajor == kBluetoothDeviceClassMajorPhone, let address = device.addressString else { return nil }
            return Phone(id: address, name: device.name ?? address)
        }
        if found != phones { phones = found }
        if !phones.isEmpty, !phones.contains(where: { $0.id == selectedID }) {
            let here = AppState.shared.devices.map(\.name)
            selectedID = (phones.first { here.contains($0.name) } ?? phones[0]).id
        }
    }

    /// Asks a phone with a live AndroMac session to bond with this Mac.
    ///
    /// Android keeps its own Bluetooth address from apps, so the phone has to dial the Mac. Its
    /// address goes over the encrypted link; both screens then show the system pairing code.
    func pair(with deviceID: String) {
        guard !DemoMode.isOn else { return }
        guard let host = IOBluetoothHostController.default(),
              host.powerState == kBluetoothHCIPowerStateON,
              let raw = host.addressAsString() else {
            error = String(localized: "Turn on Bluetooth on your Mac, then try again.")
            return
        }
        // Paired already, by hand or before AndroMac was installed: nothing to confirm on the phone. Unless it may be
        // another phone of that name; this one is asked then, and answers by itself if it is paired.
        refresh()
        if fallback == nil, let name = AppState.shared.devices.first(where: { $0.id == deviceID })?.name,
           let known = phones.first(where: { $0.name == name }),
           phones.count(where: { $0.name == name }) >= Store.shared.pairedDevices.count(where: { $0.name == name }) {
            selectedID = known.id
            fallback = deviceID
            return connect()
        }
        fallback = nil
        let address = raw.replacingOccurrences(of: "-", with: ":").uppercased()
        pairedBefore = Set(pairedAddresses())
        pairingDeviceID = deviceID
        error = nil
        pairNote = String(localized: "Tap the AndroMac notification on your phone.")
        pairing = true
        restartPairTimeout()
        Task {
            if await !Server.shared.send(["t": "bt_pair", "addr": address], to: deviceID) { pairFailed() }
        }
    }

    /// The phone gives up after 120 s from the moment it shows its notification; so does the Mac.
    private func restartPairTimeout() {
        pairTimeout?.cancel()
        pairTimeout = Task { [weak self] in
            // Looks while it waits: the phone may also be paired by hand in Bluetooth settings.
            for _ in 0..<60 {
                try? await Task.sleep(for: .seconds(2), tolerance: .milliseconds(500))
                guard !Task.isCancelled, let self, pairing else { return }
                refresh()
                if let fresh = phones.first(where: { !self.pairedBefore.contains($0.id) }) { return paired(fresh) }
            }
            self?.pairFailed()
        }
    }

    /// `bt_pair_result` from the phone that was asked; any other phone's answer is ignored. `name`
    /// is its Bluetooth name, used only when the paired list did not grow (it was paired before).
    func pairResult(_ state: String, name: String, from deviceID: String) {
        guard pairing, deviceID == pairingDeviceID else { return }
        switch state {
        case "bonded":
            refresh()
            paired(phones.first { !pairedBefore.contains($0.id) } ?? phones.first { $0.name == name })
        case "confirm":
            pairNote = String(localized: "Tap the AndroMac notification on your phone.")
            restartPairTimeout()
        case "bluetooth_off":
            pairFailed(String(localized: "Turn on Bluetooth on your phone, then try again."))
        default:
            pairFailed()
        }
    }

    private func paired(_ phone: Phone?) {
        pairTimeout?.cancel(); pairTimeout = nil
        pairing = false; pairNote = nil; pairingDeviceID = nil
        if let phone { selectedID = phone.id }
        connect()
    }

    private func pairFailed(_ message: String? = nil) {
        pairTimeout?.cancel(); pairTimeout = nil
        pairing = false; pairNote = nil; pairingDeviceID = nil
        error = message ?? String(localized: "Pairing did not finish. Try again, or pair in Bluetooth settings.")
    }

    private var retryAfter = Date.distantPast

    private func pairedAddresses() -> [String] {
        (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []).compactMap(\.addressString)
    }

    /// [quietly]: nobody asked just now, so a phone that is away is not an error.
    func connect(quietly: Bool = false) {
        guard !DemoMode.isOn, let phone = phones.first(where: { $0.id == selectedID }) else { return }
        guard quietly || IOBluetoothHostController.default()?.powerState == kBluetoothHCIPowerStateON else {
            error = String(localized: "Turn on Bluetooth on your Mac, then try again.")
            return
        }
        // Forgotten in Bluetooth settings meanwhile: the list says so, and offers to pair.
        guard let device = IOBluetoothDevice(addressString: phone.id), device.isPaired() else { return refresh() }
        disconnect()
        guard dial(device) else {
            error = String(localized: "This phone does not support Bluetooth call control")
            return
        }
        phoneName = phone.name
        quiet = quietly
        error = nil
        connecting = true
        renewed = false
        // macOS keeps a refused channel to itself, as when the last connection is only just closing:
        // it answers within a second or not at all. So the phone is dialled again while it is in reach.
        timeout = Task { [weak self] in
            for _ in 0..<8 {
                try? await Task.sleep(for: .seconds(4))
                guard !Task.isCancelled, let self, !connected else { return }
                if device.isConnected(), Date().timeIntervalSince(called) > 3 { _ = dial(device) }
            }
            self?.notConnected()
        }
    }

    private func dial(_ device: IOBluetoothDevice) -> Bool {
        handsFree?.delegate = nil
        handsFree?.disconnect()
        handsFree = HandsFree(device: device, delegate: self)
        guard let hf = handsFree else { return false }
        // Caller ID and call state; do not advertise codec or conference features we do not implement.
        hf.supportedFeatures = 1 << 2 | 1 << 5
        // Without the phone's services macOS dials channel 0 and never answers. From macOS 26 asking for them
        // does nothing; opening the connection reads them.
        let known = device.isHandsFreeAudioGateway
        Journal.note("calls: dialling, phone in reach \(device.isConnected() ? 1 : 0), call service known \(known ? 1 : 0)")
        if known || device.openConnection(self) != kIOReturnSuccess { call(hf) }
        return true
    }

    private func call(_ hf: IOBluetoothHandsFreeDevice) {
        called = Date()
        hf.connect()
    }

    nonisolated func sdpQueryComplete(_ device: IOBluetoothDevice!, status: IOReturn) { reached(device, status, asked: true) }
    nonisolated func remoteNameRequestComplete(_ device: IOBluetoothDevice!, status: IOReturn) {}
    nonisolated func connectionComplete(_ device: IOBluetoothDevice!, status: IOReturn) { reached(device, status, asked: false) }

    /// [asked]: the answer to a question for the services, not to a new connection.
    private nonisolated func reached(_ device: IOBluetoothDevice?, _ status: IOReturn, asked: Bool) {
        let address = device?.addressString
        Task { @MainActor [weak self] in
            guard let self, connecting, let hf = handsFree, let device = hf.device, address == device.addressString else { return }
            let known = device.isHandsFreeAudioGateway
            Journal.note(String(format: "calls: %@, 0x%08x, call service %d", asked ? "asked for the services" : "connection", UInt32(bitPattern: status), known ? 1 : 0))
            if known { return call(hf) }
            guard asked else {
                if status == kIOReturnSuccess { _ = device.performSDPQuery(self) }   // a real question before macOS 26
                return
            }
            // Connected, by the phone for one, before macOS had read its services: only a new connection reads
            // them. It ends the phone's other Bluetooth links to this Mac, so only when the user is waiting.
            guard !quiet, !renewed else { return }
            renewed = true
            device.closeConnection()
            try? await Task.sleep(for: .seconds(1))
            if connecting, handsFree === hf { _ = device.openConnection(self) }
        }
    }

    private func notConnected() {
        Journal.note("calls: no connection")
        disconnect()
        guard !quiet else { return retryAfter = Date().addingTimeInterval(15 * 60) }
        // macOS remembers the phone, but the phone may have forgotten this Mac.
        if let fallback, AppState.shared.devices.contains(where: { $0.id == fallback && $0.caps.contains("bt_pair") }) {
            return pair(with: fallback)
        }
        error = String(localized: "Could not connect calls. In your phone’s Bluetooth settings, tap this Mac, allow phone calls and try again.")
    }

    func disconnect() {
        timeout?.cancel(); timeout = nil
        audioTimeout?.cancel(); audioTimeout = nil
        handsFree?.delegate = nil
        handsFree?.disconnect()
        handsFree = nil
        connected = false; connecting = false; incoming = false; active = false; dialing = false
        audioConnected = false
        callOver()
    }

    /// The program on the phone sees the end of a call by itself. One still being reached would keep this Mac's microphone on.
    private func endVoice() {
        if AppState.shared.devices.contains(where: { CallVoice.shared.isOn($0.id) && isPhone($0.id) }) { CallVoice.shared.stop() }
    }

    private func callOver() {
        audio.callEnded()
        muted = false; caller = ""; contact = nil
    }

    func disable() {
        UserDefaults.standard.set(false, forKey: "bluetoothCallsEnabled")
        if pairing { pairFailed() }
        fallback = nil
        error = nil
        disconnect()
    }

    func answer() {
        guard connected, incoming else { return }
        let answering = handsFree
        let token = callToken
        Task {
            guard await microphoneAllowed() else {
                // Says why it did not answer, where there is something to say it on.
                if incoming, !LiveActivities.shared.openIsland() { AppState.shared.showMainWindow(.phone) }
                return
            }
            guard connected, incoming, handsFree === answering, callToken == token else { return }
            audio.useMac()
            handsFree?.acceptCall()
            if !Self.carriesSound { CallVoice.shared.bring(from: AppState.shared.devices.first { !$0.remote && isPhone($0.id) }, answering: true) }
            LiveActivities.shared.openIsland()
        }
    }

    func endCall() { guard connected else { return }; handsFree?.endCall() }

    func dial(_ typed: String) {
        guard connected, !busy, !asking, let number = CallNumber.dialable(typed) else { return }
        let device = handsFree
        asking = true
        Task {
            guard await microphoneAllowed(), connected, !busy, handsFree === device else { return asking = false }
            asking = true          // the question about the microphone may have taken a while
            ending?.cancel()
            error = nil
            audio.useMac()
            dialled = PhoneCalls.shared.name(of: number).map { (number, $0) }
            caller = number
            contact = nil
            device?.dialNumber(number)
        }
    }

    /// A key pressed during a call, for menus that ask for one.
    func press(_ key: Character) {
        guard active, "0123456789*#".contains(key) else { return }
        handsFree?.sendDTMF(String(key))
    }

    func useMacAudio() {
        guard connected, active else { return }
        let routing = handsFree
        let token = callToken
        Task {
            guard await microphoneAllowed(), connected, active,
                  handsFree === routing, callToken == token else { return }
            audio.useMac()
            openAudio()
        }
    }

    func usePhoneAudio() {
        audio.usePhone()
        audioTimeout?.cancel(); audioTimeout = nil
        handsFree?.transferAudioToPhone()
    }

    /// The sound that came over Wi-Fi went back by hand, and stays there for the rest of the call.
    func leftToPhone() { audio.usePhone() }

    /// Bluetooth was pressed in the phone's call screen, says the phone. That opens this Mac's microphone, so its word
    /// alone is not enough: the phone has to be on a call over Bluetooth with this Mac, not with another computer.
    func chosen(on deviceID: String) -> Bool {
        connected && (active || dialing) && isPhone(deviceID) && audio.chosen()
    }

    func toggleMute() {
        guard audioConnected else { return }
        muted.toggle()
        handsFree?.isInputMuted = muted
    }

    /// Sample calls for the demo renders; nil is a phone that is ready for one.
    func showDemo(incoming: Bool?) {
        connected = true; phoneName = "Pixel 11"
        guard let incoming else { return }
        caller = "+90 555 010 20 30"; contact = ("Deniz", "", Date())
        self.incoming = incoming; active = !incoming; audioConnected = !incoming
    }

    private func microphoneAllowed() async -> Bool {
        guard Self.carriesSound else { return true }
        let allowed: Bool
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: allowed = true
        case .notDetermined: allowed = await AVCaptureDevice.requestAccess(for: .audio)
        default: allowed = false
        }
        if !allowed { error = String(localized: "Allow microphone access in System Settings to use call audio on your Mac") }
        return allowed
    }

    private func openAudio() {
        guard Self.carriesSound else { return CallVoice.shared.bring(from: AppState.shared.devices.first { !$0.remote && isPhone($0.id) }) }
        error = nil
        handsFree?.transferAudioToComputer()
        audioTimeout?.cancel()
        audioTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled, let self, !self.audioConnected, self.active else { return }
            self.audioFailed()
        }
    }

    private func audioFailed() {
        audio.usePhone()
        audioConnected = false
        handsFree?.transferAudioToPhone()
        error = String(localized: "macOS could not open Bluetooth call audio. Continue the call on your phone.")
    }

    private enum Event: Sendable {
        case connected(Int32), disconnected, callActive(Bool), setup(Int), incoming(String), current(String)
        case audioOpened(Int32), audioClosed
    }

    // IOBluetooth does not declare a callback queue. Move immutable values onto the main actor;
    // never send a framework device object between executors or accept an old connection's event.
    nonisolated private func receive(_ event: Event, from device: IOBluetoothHandsFree?) {
        guard let device else { return }
        let source = ObjectIdentifier(device)
        Task { @MainActor [weak self] in
            guard let self, let current = self.handsFree, ObjectIdentifier(current) == source else { return }
            self.handle(event, on: current)
        }
    }

    private func handle(_ event: Event, on device: IOBluetoothHandsFreeDevice) {
        switch event {
        case .connected(let status):
            Journal.note(String(format: "calls: answered 0x%08x", UInt32(bitPattern: status)))
            // Refused this time: the next dial tries again, until the time runs out.
            guard status == 0 else { return }
            timeout?.cancel(); timeout = nil
            connecting = false
            connected = true
            fallback = nil
            error = nil
            UserDefaults.standard.set(selectedID, forKey: "callPhone")
            UserDefaults.standard.set(true, forKey: "bluetoothCallsEnabled")
            active = device.indicator(IOBluetoothHandsFreeIndicatorCall) != 0
            incoming = device.indicator(IOBluetoothHandsFreeIndicatorCallSetup) == 1
            if active, caller.isEmpty { device.currentCallList() }
        case .disconnected:
            // Out of range or Bluetooth off; [phoneArrived] brings it back. While connecting, the next dial does.
            if connected { disconnect() }
        case .callActive(let value):
            active = value
            if active {
                incoming = false
                dialing = false
                if audio.wanted, !audioConnected { openAudio() }
                if caller.isEmpty { device.currentCallList() }
            } else {
                device.isInputMuted = false
                audioTimeout?.cancel(); audioTimeout = nil
                device.disconnectSCO()
                audioConnected = false
                if !busy { endVoice(); callOver() }
            }
        case .setup(let mode):
            // A number dialed here that the phone never called is not who is ringing now, nor whom the phone calls later.
            if mode == 1 || mode > 1 && !asking, !busy { audio.callEnded(); caller = "" }
            incoming = mode == 1
            dialing = mode > 1 && !active
            // Dialled on the phone, which tells the number only when asked.
            if dialing, caller.isEmpty { device.currentCallList() }
            // From the first ring of the other side on.
            if dialing, audio.wanted, !Self.carriesSound { openAudio() }
            asking = false
            // Setup can clear before the call-active indicator arrives after Answer. Keep the user's
            // audio request and the caller for that gap; without a call there is nothing to keep.
            if !busy {
                ending?.cancel()
                ending = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(1))
                    guard let self, !Task.isCancelled, !busy else { return }
                    device.disconnectSCO()
                    audioConnected = false
                    endVoice()
                    callOver()
                }
            }
        case .incoming(let number):
            let late = incoming && caller != number
            caller = number
            incoming = true
            if late, firstBanner == nil { announce() }        // the number comes after the first ring
        case .current(let number):
            if busy, caller.isEmpty { caller = number }
        case .audioOpened(let status):
            audioTimeout?.cancel(); audioTimeout = nil
            // A late SCO callback must not override a switch back to phone audio.
            guard audio.opened(since: startedAt ?? dialedAt) else {
                audioConnected = false
                device.transferAudioToPhone()
                return
            }
            Journal.note(String(format: "calls: call audio 0x%08x", UInt32(bitPattern: status)))
            guard status == 0 else { return audioFailed() }
            audioConnected = true
            error = nil
            device.isInputMuted = muted
            // Bluetooth was chosen on the phone: nothing has asked for the microphone here yet.
            Task { if await !microphoneAllowed(), handsFree === device { usePhoneAudio() } }
        case .audioClosed:
            audioConnected = false
        }
    }

    nonisolated func handsFree(_ device: IOBluetoothHandsFree!, connected status: NSNumber!) {
        receive(.connected(status?.int32Value ?? -1), from: device)
    }
    nonisolated func handsFree(_ device: IOBluetoothHandsFree!, disconnected status: NSNumber!) {
        receive(.disconnected, from: device)
    }
    nonisolated func handsFree(_ device: IOBluetoothHandsFreeDevice!, isCallActive value: NSNumber!) {
        receive(.callActive(value?.boolValue == true), from: device)
    }
    nonisolated func handsFree(_ device: IOBluetoothHandsFreeDevice!, callSetupMode value: NSNumber!) {
        receive(.setup(value?.intValue ?? 0), from: device)
    }
    nonisolated func handsFree(_ device: IOBluetoothHandsFreeDevice!, incomingCallFrom number: String!) {
        receive(.incoming(String((number ?? "").prefix(80))), from: device)
    }
    nonisolated func handsFree(_ device: IOBluetoothHandsFreeDevice!, currentCall: [AnyHashable: Any]!) {
        receive(.current(String((currentCall?[IOBluetoothHandsFreeCallNumber as String] as? String ?? "").prefix(80))), from: device)
    }
    nonisolated func handsFree(_ device: IOBluetoothHandsFree!, scoConnectionOpened status: NSNumber!) {
        receive(.audioOpened(status?.int32Value ?? -1), from: device)
    }
    nonisolated func handsFree(_ device: IOBluetoothHandsFree!, scoConnectionClosed status: NSNumber!) {
        receive(.audioClosed, from: device)
    }

}

struct BluetoothCallSettings: View {
    /// In the welcome window. The Calls page shows a call itself, in the keypad's place.
    var showsCall = false
    @ObservedObject private var calls = BluetoothCalls.shared
    @ObservedObject private var state = AppState.shared
    @ObservedObject private var permissions = SystemPermissions.shared
    @AppStorage("bluetoothCallsEnabled") private var enabled = false
    @State private var opensLinks = false

    /// A phone with a live session that can bond on its own; older app versions cannot.
    private var pairable: AppState.DeviceState? {
        guard let phone = state.focusedDevice, phone.caps.contains("bt_pair") else { return nil }
        // Another one was picked: that is the one to connect.
        if let known = calls.phones.first(where: { $0.name == phone.name }), known.id != calls.selectedID { return nil }
        return phone
    }

    private var on: Bool { enabled || DemoMode.isOn }

    /// What `CallVoice.bring` still waits for.
    private var soundNote: LocalizedStringKey? {
        if BluetoothCalls.carriesSound { return nil }
        if !CallVoice.available { return "The sound of a call stays on the phone" }
        guard let phone = state.focusedDevice, Store.shared.phoneCodecs[phone.id] == nil else { return nil }
        return "To hear calls on this Mac, open the phone’s screen here once"
    }

    /// Sections for a grouped `Form`: beside the Calls page, and the calls page of the welcome window.
    var body: some View {
        Section {
            Toggle(isOn: Binding { on } set: { value in
                enabled = value
                if value { calls.setUp() } else { calls.disable() }
            }) {
                SettingLabel(symbol: "phone", title: String(localized: "Calls on this Mac"),
                             detail: String(localized: "Start calls from this Mac over Bluetooth. Answering works without it"))
            }
            if on {
                if permissions.bluetooth == .denied {
                    LabeledContent {
                        Button("Open Settings") { SystemPermissions.openSettings(.bluetooth) }
                    } label: {
                        SettingLabel(symbol: "hand.raised", title: String(localized: "Bluetooth is not allowed"),
                                     detail: String(localized: "Allow AndroMac in System Settings"))
                    }
                } else {
                    phone
                }
                if showsCall, calls.busy { CallCard(row: true) }
                if !showsCall { numberLinks }
            }
            if let error = calls.error {
                Text(error)
                    .font(Theme.Font.label)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } footer: {
            if on, let soundNote { Text(soundNote).formNote() }
        }
        // Listing paired devices raises the Bluetooth prompt, so it runs only once that is answered.
        .task(id: permissions.bluetooth) {
            if on, permissions.bluetooth == .allowed { calls.refresh() }
        }
        if !showsCall { CallSoundSetting() }
    }

    /// Asked for here, never taken by itself: macOS keeps one app for number links, FaceTime at first.
    private var numberLinks: some View {
        LabeledContent {
            if opensLinks {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel(Text("On"))
            } else {
                Button("Open here") {
                    guard !DemoMode.isOn else { return }
                    Task {
                        // macOS may ask first, and a no there is an answer, not an error.
                        try? await NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpenURLsWithScheme: "tel")
                        checkLinks()
                    }
                }
            }
        } label: {
            SettingLabel(symbol: "link", title: String(localized: "Phone number links"),
                         detail: String(localized: "A number you click on a web page goes to the keypad. You start the call."))
        }
        .onAppear(perform: checkLinks)
    }

    private func checkLinks() {
        opensLinks = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "tel:112")!)
            .flatMap(Bundle.init(url:))?.bundleIdentifier == Bundle.main.bundleIdentifier
    }

    /// The phone, how its link is, and the one thing to do about it. With several phones paired, its
    /// name is the menu that picks one; while one is in use there is nothing to pick.
    private var phone: some View {
        LabeledContent {
            HStack(spacing: Theme.Space.small) {
                if calls.connecting || calls.pairing {
                    ProgressView().controlSize(.small).accessibilityLabel(Text(status))
                } else if calls.connected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true)
                } else {
                    if calls.phones.count > 1 {
                        Picker("Phone", selection: $calls.selectedID) {
                            ForEach(calls.phones) { phone in Text(phone.name).tag(phone.id) }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                    if let phone = pairable {
                        Button("Connect") { calls.pair(with: phone.id) }
                    } else if !calls.phones.isEmpty {
                        Button("Connect") { calls.connect() }
                    } else {
                        Button("Bluetooth settings…") { SystemPermissions.openPane("com.apple.BluetoothSettings") }
                    }
                }
            }
        } label: {
            SettingLabel(symbol: "smartphone", title: name, detail: status)
        }
    }

    private var name: String {
        if calls.connected || calls.connecting, !calls.phoneName.isEmpty { return calls.phoneName }
        return pairable?.name ?? calls.phones.first { $0.id == calls.selectedID }?.name ?? String(localized: "Phone")
    }

    private var status: String {
        if calls.connected { return String(localized: "Ready for calls") }
        if calls.connecting { return String(localized: "Connecting…") }
        if let note = calls.pairNote { return note }
        return calls.phones.isEmpty ? String(localized: "Not paired with this Mac over Bluetooth")
            : String(localized: "Not connected for calls")
    }
}

/// The red and the green round button of a call.
struct CallButton: View {
    let ends: Bool
    var size: CGFloat = 36
    let title: Text
    let action: () -> Void

    var body: some View {
        Button(action: action) { Self.face(ends: ends, size: size) }
            .buttonStyle(PressDown())
            .help(title)
            .accessibilityLabel(title)
    }

    static func face(ends: Bool, size: CGFloat) -> some View {
        Image(systemName: ends ? "phone.down.fill" : "phone.fill")
            .font(.system(size: size * 0.39, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(ends ? Color.red : Color.green))
            .contentShape(Circle())
    }
}

/// A call in progress or coming in: who it is, how long, and its controls.
struct CallCard: View {
    /// On the island, which is a surface of its own.
    var island = false
    /// In a form, whose plate it already stands on.
    var row = false
    /// The Calls page's column: a call screen of its own, as in FaceTime, with the red button at its foot.
    var tall = false
    @ObservedObject private var calls = BluetoothCalls.shared
    @ObservedObject private var voice = CallVoice.shared
    @ObservedObject private var state = AppState.shared
    @State private var keypad = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if tall { screen } else if island || row { content } else {
            content
                .padding(Theme.cardInset)
                .contentSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
        }
    }

    private var content: some View {
        let button = island ? LiveCards.row : 36
        return VStack(spacing: island ? 0 : Theme.Space.medium) {
            HStack(spacing: Theme.Space.small) {
                Image(systemName: "person.fill")
                    .font(.system(size: island ? 15 : 18))
                    .foregroundStyle(.secondary)
                    .frame(width: island ? LiveCards.row : 40, height: island ? LiveCards.row : 40)
                    .background(Circle().fill(Color(nsColor: .tertiarySystemFill)))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: calls.who)
                        .font(island ? Theme.Font.body : Theme.Font.heading)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    status.font(Theme.Font.label).lineLimit(1)
                    if state.devices.count > 1 {
                        Text(verbatim: calls.phoneName).font(Theme.Font.label).foregroundStyle(island ? LiveCards.detail : .secondary)
                            .lineLimit(1).truncationMode(.middle)
                    }
                }
                Spacer(minLength: 0)
                CallButton(ends: true, size: button, title: Text(calls.incoming ? "Decline" : "End call")) { calls.endCall() }
                if calls.incoming { CallButton(ends: false, size: button, title: Text("Answer")) { calls.answer() } }
            }
            .padding(island ? LiveCards.inset : 0)
            // The panel and Settings say it under the card.
            if island, let error = calls.error {
                Text(error)
                    .font(Theme.Font.label)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding([.horizontal, .bottom], LiveCards.inset)
            }
            if island, calls.active { IslandLine() }
            VStack(spacing: Theme.Space.medium) { controls }
                .padding(island && calls.active ? LiveCards.inset : 0)
        }
    }

    private var status: some View {
        Group {
            if calls.incoming {
                Text("Incoming call")
            } else if let start = calls.startedAt {
                Text(start, style: .timer).monospacedDigit()
            } else {
                Text("Calling…")
            }
        }
        .foregroundStyle(island ? LiveCards.detail : .secondary)
    }

    private var screen: some View {
        VStack(spacing: Theme.Space.large) {
            Spacer(minLength: 0)
            if !keypad { Initial(title: calls.who, size: 88).transition(.scale(scale: 0.8).combined(with: .opacity)) }
            VStack(spacing: Theme.Space.tight) {
                Text(verbatim: calls.who)
                    .font(.title2.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                status.font(Theme.Font.body)
            }
            controls
            Spacer(minLength: 0)
            HStack(spacing: Theme.Space.xxlarge * 2) {
                CallButton(ends: true, size: 58, title: Text(calls.incoming ? "Decline" : "End call")) { calls.endCall() }
                if calls.incoming { CallButton(ends: false, size: 58, title: Text("Answer")) { calls.answer() } }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, Theme.Space.large)
    }

    @ViewBuilder
    private var controls: some View {
        if calls.active {
            buttons
            CallVoiceNote(peer: state.devices.first { calls.isPhone($0.id) }?.id)
            if keypad { keys.glassGroup().transition(.opacity) }
        }
    }

    private var buttons: some View {
        HStack(spacing: Theme.Space.small) {
            if BluetoothCalls.carriesSound {
                control(calls.muted ? "mic.slash.fill" : "mic.fill", "Mute", on: calls.muted,
                        help: calls.muted ? "Unmute microphone" : "Mute microphone") { calls.toggleMute() }
                    .disabled(!calls.audioConnected)
                control(MacShape.current.symbol, "On this Mac", on: calls.audioConnected,
                        help: calls.audioConnected ? "Use phone audio" : "Use Mac audio") {
                    if calls.audioConnected { calls.usePhoneAudio() } else { calls.useMacAudio() }
                }
            } else {
                let phone = state.devices.first { calls.isPhone($0.id) }
                // The Mac may be carrying another phone's call.
                let here = voice.isOn(phone?.id)
                let muted = here ? voice.muted : phone?.callSound?.muted == true
                control(muted ? "mic.slash.fill" : "mic.fill", "Mute", on: muted, help: muted ? "Unmute microphone" : "Mute microphone") {
                    if here { voice.toggleMute() }
                    else if let phone { Task { await Server.shared.send(["t": "call_audio", "muted": !muted], to: phone.id) } }
                }
                .disabled(!here && phone?.callSound?.routes.isEmpty != false)
                if CallVoice.available { CallVoiceButton(phone: phone?.remote == false ? phone : nil, island: island) }
            }
            control("circle.grid.3x3.fill", "Keypad", on: keypad, help: "Keypad") {
                withAnimation(reduceMotion ? nil : Theme.Motion.move) { keypad.toggle() }
            }
        }
    }

    private var keys: some View {
        Grid(horizontalSpacing: Theme.Space.small, verticalSpacing: Theme.Space.tight) {
            ForEach(["123", "456", "789", "*0#"], id: \.self) { row in
                GridRow {
                    ForEach(Array(row), id: \.self) { key in
                        GlassKey(shape: .capsule, flat: island) {
                            calls.press(key)
                        } label: {
                            Text(String(key)).font(.title3.weight(.medium)).monospacedDigit()
                                .frame(maxWidth: .infinity, minHeight: 32)
                        }
                    }
                }
            }
        }
    }

    private func control(_ symbol: String, _ title: LocalizedStringKey, on: Bool, help: LocalizedStringKey,
                         action: @escaping () -> Void) -> some View {
        CallControl(symbol: symbol, title: Text(title), on: on, help: Text(help), island: island, action: action)
    }
}

/// One of the square buttons on a call's card: mute, speaker, keypad.
struct CallControl: View {
    let symbol: String
    let title: Text
    let on: Bool
    let help: Text
    let island: Bool
    /// A press opens a menu.
    var opensMenu = false
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous)
        Button(action: action) {
            VStack(spacing: 3) {
                HStack(spacing: 3) {
                    Image(systemName: symbol).font(.system(size: 14, weight: .semibold))
                    if opensMenu { Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)) }
                }
                .frame(height: 18)
                title.font(Theme.Font.label).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 4)
            // Plain black and white: glass turns the system's label colours into its own grey.
            .foregroundStyle(on ? (scheme == .dark ? Color.black : .white) : .primary)
            .frame(maxWidth: .infinity, minHeight: 46)
            // On, a plate and not tinted glass, which loses its colour, and the text with it, in a
            // window that is not in front.
            .background {
                if on { shape.fill(scheme == .dark ? .white : .black.opacity(0.85)) }
                else if island { shape.fill(Theme.key) }
                else { Color.clear.glassSurface(in: shape) }
            }
            .contentShape(shape)
        }
        .buttonStyle(PressDown())
        .help(help)
        .accessibilityLabel(help)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Moves the call to this Mac's microphone and speaker. While it is here, a menu of them, and the way back.
struct CallVoiceButton: View {
    let phone: AppState.DeviceState?
    let island: Bool
    /// Beside the phone, its speaker and headphones there is room for one word.
    var short = false
    @ObservedObject private var voice = CallVoice.shared
    @State private var anchor = MenuAnchor.Box()

    var body: some View {
        let on = voice.isOn(phone?.id)
        CallControl(symbol: MacShape.current.symbol, title: short ? Text(verbatim: "Mac") : Text("On this Mac"), on: on,
                    help: Text(on ? "Microphone and speaker" : "Use Mac audio"), island: island, opensMenu: on) {
            if on { PanelMenu.show(CallDevices.menu { voice.stop() }, under: anchor.view) } else { voice.toggle(on: phone) }
        }
        .background(MenuAnchor(box: anchor))
        .disabled(phone == nil)
    }
}

/// Why it did not work, or what to know while it does.
struct CallVoiceNote: View {
    let peer: String?
    @ObservedObject private var voice = CallVoice.shared

    var body: some View {
        if let error = voice.error ?? voice.warning, voice.tried == peer {
            VStack(alignment: .leading, spacing: Theme.Space.tight) {
                Text(error)
                    .font(Theme.Font.label)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                if let phone = voice.blocked {
                    QuietButton(String(localized: "Stop Shizuku and continue")) { voice.start(on: phone, stopsShizuku: true) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Where a call on the phone is heard, and its microphone: the buttons under the call's name.
struct CallSoundControls: View {
    let sound: CallSound
    let peer: String
    let island: Bool
    @ObservedObject private var voice = CallVoice.shared
    @ObservedObject private var state = AppState.shared

    var body: some View {
        let here = voice.isOn(peer)
        let muted = here ? voice.muted : sound.muted
        VStack(spacing: Theme.Space.small) {
            HStack(spacing: Theme.Space.small) {
                // Nothing to choose with a single one.
                ForEach(sound.routes.count > 1 || here ? sound.routes : []) { route in
                    CallControl(symbol: symbol(route.kind), title: title(route), on: route.on && !here, help: title(route), island: island) {
                        if here { voice.stop() }
                        send("route", route.id)
                    }
                }
                if CallVoice.available, let phone = state.devices.first(where: { $0.id == peer }), !phone.remote {
                    CallVoiceButton(phone: phone, island: island, short: !sound.routes.isEmpty)
                }
                if here || !sound.routes.isEmpty {
                    CallControl(symbol: muted ? "mic.slash.fill" : "mic.fill", title: Text("Mute"), on: muted,
                                help: Text(muted ? "Unmute microphone" : "Mute microphone"), island: island) {
                        if here { voice.toggleMute() } else { send("muted", !muted) }
                    }
                }
            }
            CallVoiceNote(peer: peer)
        }
    }

    private func symbol(_ kind: CallSound.Route.Kind) -> String {
        switch kind { case .phone: "smartphone"; case .speaker: "speaker.wave.2.fill"; case .headphones: "headphones" }
    }

    private func title(_ route: CallSound.Route) -> Text {
        switch route.kind {
        case .phone: Text("Phone")
        case .speaker: Text("Speaker")
        case .headphones: route.name.isEmpty ? Text("Headphones") : Text(verbatim: route.name)
        }
    }

    private func send(_ key: String, _ value: some Sendable) {
        Task { [peer] in await Server.shared.send(["t": "call_audio", key: value], to: peer) }
    }
}

#if !APPSTORE
/// The switch that lets this Mac do that, for the phone in front.
struct CallSoundSetting: View {
    @ObservedObject private var state = AppState.shared

    var body: some View {
        if let phone = state.focusedDevice, let sound = phone.callSound {
            Section {
                PhoneGrant(label: SettingLabel(symbol: "speaker.wave.2", title: String(localized: "Speaker and mute"),
                                               detail: String(localized: "During a call, choose the phone, its speaker or your headphones here, and mute yourself")),
                           on: sound.allowed) { await ScreenMirror.shared.letChangeCallSound($0, on: phone) }
            }
        }
    }
}

/// A permission on the phone that only this Mac can give, over the debugging connection.
struct PhoneGrant: View {
    let label: SettingLabel
    let on: Bool
    let set: (Bool) async -> Bool
    @State private var asking = false
    @State private var failed = false

    var body: some View {
        Toggle(isOn: Binding { on } set: { value in
            guard !DemoMode.isOn else { return }
            (asking, failed) = (true, false)
            Task {
                failed = !(await set(value))
                asking = false
            }
        }) { label }
        .disabled(asking)
        if failed {
            Text("This Mac could not reach the phone’s debugging connection. Open the phone’s screen here once, then try again.")
                .font(Theme.Font.label)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
#else
/// Turning it on takes adb. Where another AndroMac did, the buttons are here too.
struct CallSoundSetting: View { var body: some View { EmptyView() } }
#endif
