// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AppKit
import AVFoundation
import CoreBluetooth
@preconcurrency import IOBluetooth
import SwiftUI
import UserNotifications

/// HFP uses the system Bluetooth pairing, independently of AndroMac's encrypted LAN session.
/// No Android polling, call-log permission or default-dialer replacement is needed.
@MainActor
final class BluetoothCalls: NSObject, ObservableObject, IOBluetoothHandsFreeDeviceDelegate {
    static let shared = BluetoothCalls()
    nonisolated static let notificationCategoryID = "andromac.calls"
    nonisolated static let answerAction = "andromac.call.answer"
    nonisolated static let declineAction = "andromac.call.decline"
    private var callToken = UUID().uuidString
    struct Phone: Identifiable { let id: String; let name: String }
    @Published private(set) var phones: [Phone] = []
    @Published private(set) var connected = false
    @Published private(set) var connecting = false
    @Published private(set) var incoming = false {
        didSet {
            guard incoming != oldValue else { return }
            guard !DemoMode.isOn else { return }
            let center = UNUserNotificationCenter.current()
            center.removeDeliveredNotifications(withIdentifiers: [Self.notificationCategoryID])
            center.removePendingNotificationRequests(withIdentifiers: [Self.notificationCategoryID])
            callToken = UUID().uuidString
            if incoming { announce(sound: .default) }
        }
    }
    @Published private(set) var active = false { didSet { if active != oldValue { startedAt = active ? Date() : nil } } }
    /// When this call was picked up, as far as this Mac saw it.
    @Published private(set) var startedAt: Date?
    /// The Mac's microphone in this call; the next call starts with it on.
    @Published private(set) var muted = false
    @Published private(set) var audioConnected = false
    @Published private(set) var phoneName = ""
    @Published private(set) var caller = ""
    @Published private(set) var error: String?
    @Published var selectedID = UserDefaults.standard.string(forKey: "callPhone") ?? ""
    private var handsFree: IOBluetoothHandsFreeDevice?
    private var timeout: Task<Void, Never>?
    private var audioTimeout: Task<Void, Never>?
    private var wantsMacAudio = false
    private var quiet = false
    /// Set while a connected phone is bonding with this Mac on its own (`bt_pair`).
    @Published private(set) var pairing = false
    @Published private(set) var pairNote: String?
    private var pairedBefore: Set<String> = []
    private var pairTimeout: Task<Void, Never>?
    private var pairingDeviceID: String?

    static var notificationCategory: UNNotificationCategory {
        UNNotificationCategory(identifier: notificationCategoryID, actions: [
            UNNotificationAction(identifier: answerAction, title: String(localized: "Answer"), options: [.foreground]),
            UNNotificationAction(identifier: declineAction, title: String(localized: "Decline"), options: [.destructive]),
        ], intentIdentifiers: [])
    }

    private func announce(sound: UNNotificationSound?) {
        let content = UNMutableNotificationContent()
        content.title = caller.isEmpty ? phoneName : caller
        content.body = String(localized: "Incoming call")
        content.categoryIdentifier = Self.notificationCategoryID
        content.userInfo = ["callToken": callToken]
        content.sound = sound
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: Self.notificationCategoryID, content: content, trigger: nil))
    }

    func notificationAction(_ action: String, token: String) {
        guard incoming, token == callToken else { return }
        if action == Self.answerAction { answer() }
        else if action == Self.declineAction { endCall() }
        else { AppState.shared.showMainWindow(.setting(.calls)) }
    }

    func bootstrap() {
        guard UserDefaults.standard.bool(forKey: "bluetoothCallsEnabled") else { return }
        refresh()
        connect(quietly: true)
    }

    /// A phone's AndroMac link came up or spoke, or the panel was opened: calls that dropped out of
    /// range connect again by themselves.
    func phoneArrived() {
        guard handsFree == nil, !DemoMode.isOn, UserDefaults.standard.bool(forKey: "bluetoothCallsEnabled"), CBManager.authorization == .allowedAlways,
              IOBluetoothHostController.default()?.powerState == kBluetoothHCIPowerStateON else { return }
        bootstrap()
    }

    func refresh() {
        guard !DemoMode.isOn else { return }
        // Listing is user-triggered, not a background discovery scan.
        phones = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []).compactMap {
            guard let address = $0.addressString else { return nil }
            // A phone may not have cached SDP data yet; it can still be selected explicitly.
            return Phone(id: address, name: $0.name ?? address)
        }
        if selectedID.isEmpty { selectedID = phones.first?.id ?? "" }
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
            try? await Task.sleep(for: .seconds(125))
            guard !Task.isCancelled, let self, self.pairing else { return }
            self.pairFailed()
        }
    }

    /// `bt_pair_result` from the phone that was asked; any other phone's answer is ignored. `name`
    /// is its Bluetooth name, used only when the paired list did not grow (it was paired before).
    func pairResult(_ state: String, name: String, from deviceID: String) {
        guard pairing, deviceID == pairingDeviceID else { return }
        switch state {
        case "bonded":
            pairTimeout?.cancel(); pairTimeout = nil
            pairing = false; pairNote = nil; pairingDeviceID = nil
            refresh()
            let fresh = phones.first { !pairedBefore.contains($0.id) }
            if let phone = fresh ?? phones.first(where: { $0.name == name }) { selectedID = phone.id }
            connect()
        case "confirm":
            pairNote = String(localized: "Tap the AndroMac notification on your phone.")
            restartPairTimeout()
        case "bluetooth_off":
            pairFailed(String(localized: "Turn on Bluetooth on your phone, then try again."))
        default:
            pairFailed()
        }
    }

    private func pairFailed(_ message: String? = nil) {
        pairTimeout?.cancel(); pairTimeout = nil
        pairing = false; pairNote = nil; pairingDeviceID = nil
        error = message ?? String(localized: "Pairing did not finish. Try again, or pair in Bluetooth settings.")
    }

    private func pairedAddresses() -> [String] {
        (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []).compactMap(\.addressString)
    }

    /// [quietly]: nobody asked just now, so a phone that is away is not an error.
    func connect(quietly: Bool = false) {
        guard !DemoMode.isOn, let phone = phones.first(where: { $0.id == selectedID }),
              let device = IOBluetoothDevice(addressString: phone.id), device.isPaired() else { return }
        disconnect()
        guard let hf = IOBluetoothHandsFreeDevice(device: device, delegate: self) else {
            error = String(localized: "This phone does not support Bluetooth call control")
            return
        }
        handsFree = hf
        phoneName = phone.name
        quiet = quietly
        error = nil
        connecting = true
        // Caller ID and call state; do not advertise codec or conference features we do not implement.
        hf.supportedFeatures = 1 << 2 | 1 << 5
        hf.connect()
        timeout = Task { [weak self, weak hf] in
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled, let self, self.handsFree === hf, !self.connected else { return }
            self.disconnect()
            if !quietly { self.error = String(localized: "Could not connect calls. Pair your phone in Bluetooth settings and try again.") }
        }
    }

    func disconnect() {
        timeout?.cancel(); timeout = nil
        audioTimeout?.cancel(); audioTimeout = nil
        handsFree?.delegate = nil
        handsFree?.disconnect()
        handsFree = nil
        connected = false; connecting = false; incoming = false; active = false
        audioConnected = false; wantsMacAudio = false; muted = false; caller = ""
    }

    func disable() {
        UserDefaults.standard.set(false, forKey: "bluetoothCallsEnabled")
        disconnect()
    }

    func answer() {
        guard connected, incoming else { return }
        let answering = handsFree
        let token = callToken
        Task {
            guard await microphoneAllowed(), connected, incoming,
                  handsFree === answering, callToken == token else { return }
            wantsMacAudio = true
            handsFree?.acceptCall()
        }
    }

    func endCall() { guard connected else { return }; wantsMacAudio = false; handsFree?.endCall() }

    func useMacAudio() {
        guard connected, active else { return }
        let routing = handsFree
        let token = callToken
        Task {
            guard await microphoneAllowed(), connected, active,
                  handsFree === routing, callToken == token else { return }
            wantsMacAudio = true
            openAudio()
        }
    }

    func usePhoneAudio() {
        wantsMacAudio = false
        audioTimeout?.cancel(); audioTimeout = nil
        handsFree?.transferAudioToPhone()
    }

    func toggleMute() {
        guard audioConnected else { return }
        muted.toggle()
        handsFree?.isInputMuted = muted
    }

    /// Sample calls for the demo renders.
    func showDemo(incoming: Bool) {
        connected = true; phoneName = "Pixel 9"; caller = "+90 555 010 20 30"
        self.incoming = incoming; active = !incoming; audioConnected = !incoming
    }

    private func microphoneAllowed() async -> Bool {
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
        wantsMacAudio = false
        audioConnected = false
        handsFree?.transferAudioToPhone()
        error = String(localized: "macOS could not open Bluetooth call audio. Continue the call on your phone.")
    }

    private enum Event: Sendable {
        case connected(Int32), disconnected, callActive(Bool), setup(Int), incoming(String)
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
            timeout?.cancel(); timeout = nil
            connecting = false
            guard status == 0 else {
                disconnect()
                if !quiet { error = String(localized: "Could not connect calls. Pair your phone in Bluetooth settings and try again.") }
                return
            }
            connected = true
            error = nil
            UserDefaults.standard.set(selectedID, forKey: "callPhone")
            UserDefaults.standard.set(true, forKey: "bluetoothCallsEnabled")
            active = device.indicator(IOBluetoothHandsFreeIndicatorCall) != 0
            incoming = device.indicator(IOBluetoothHandsFreeIndicatorCallSetup) == 1
        case .disconnected:
            // Out of range or Bluetooth off; [phoneArrived] brings it back.
            disconnect()
        case .callActive(let value):
            active = value
            if active {
                incoming = false
                if wantsMacAudio { openAudio() }
            } else {
                wantsMacAudio = false
                muted = false
                device.isInputMuted = false
                audioTimeout?.cancel(); audioTimeout = nil
                device.disconnectSCO()
                audioConnected = false
                if !incoming { caller = "" }
            }
        case .setup(let mode):
            if mode == 1 && !incoming { wantsMacAudio = false }
            incoming = mode == 1
            // Setup can clear before the call-active indicator arrives after Answer. Preserve
            // the user's audio request until that event instead of losing it in this gap.
            if !incoming && !active { caller = "" }
        case .incoming(let number):
            if !incoming { wantsMacAudio = false }
            let late = incoming && caller != number
            caller = number
            incoming = true
            if late { announce(sound: nil) }        // the number comes after the first ring
        case .audioOpened(let status):
            audioTimeout?.cancel(); audioTimeout = nil
            // A late SCO callback must not override a switch back to phone audio.
            guard wantsMacAudio, active else {
                audioConnected = false
                device.transferAudioToPhone()
                return
            }
            if status == 0 { audioConnected = true; error = nil; device.isInputMuted = muted }
            else { audioFailed() }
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
    nonisolated func handsFree(_ device: IOBluetoothHandsFree!, scoConnectionOpened status: NSNumber!) {
        receive(.audioOpened(status?.int32Value ?? -1), from: device)
    }
    nonisolated func handsFree(_ device: IOBluetoothHandsFree!, scoConnectionClosed status: NSNumber!) {
        receive(.audioClosed, from: device)
    }

}

struct BluetoothCallSettings: View {
    @ObservedObject private var calls = BluetoothCalls.shared
    @ObservedObject private var state = AppState.shared

    /// A phone with a live session that can bond on its own; older app versions cannot.
    private var pairable: AppState.DeviceState? {
        state.focusedDevice.flatMap { $0.caps.contains("bt_pair") ? $0 : nil }
    }

    /// Sections for a grouped `Form`: Settings → Calls, and the calls page of the welcome window.
    var body: some View {
        // The automatic route first: the phone bonds on its own when it advertises `bt_pair`.
        Section {
            if let phone = pairable, !calls.connected, !calls.connecting {
                LabeledContent {
                    HStack(spacing: Theme.Space.small) {
                        if calls.pairing { ProgressView().controlSize(.small).accessibilityLabel(Text("Pair")) }
                        Button("Pair") { calls.pair(with: phone.id) }
                            .disabled(calls.pairing)
                    }
                } label: {
                    SettingLabel(symbol: "dot.radiowaves.left.and.right", title: phone.name,
                                 detail: String(localized: "Pairs with this Mac over Bluetooth"))
                }
            }
            if calls.phones.isEmpty {
                LabeledContent {
                    Text("None paired over Bluetooth")
                } label: {
                    SettingLabel(symbol: "phone", title: String(localized: "Phone"))
                }
            } else {
                Picker(selection: $calls.selectedID) {
                    ForEach(calls.phones) { phone in Text(phone.name).tag(phone.id) }
                } label: {
                    SettingLabel(symbol: "phone", title: String(localized: "Phone"),
                                 detail: String(localized: "Use this Bluetooth phone for calls."))
                }
                .disabled(calls.connected || calls.connecting)
            }
            HStack(spacing: Theme.Space.small) {
                Button("Bluetooth settings…") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings")!)
                }
                Button("Refresh") { calls.refresh() }
                Spacer(minLength: 0)
                if calls.connecting { ProgressView().controlSize(.small).accessibilityLabel(Text("Connect")) }
                if calls.connected || calls.connecting {
                    Button("Disconnect") { calls.disable() }
                } else if !calls.phones.isEmpty {
                    Button("Connect") { calls.connect() }
                }
            }
            if calls.incoming || calls.active { CallCard() }
            else if calls.connected { Label("Ready for calls", systemImage: "checkmark.circle.fill").foregroundStyle(.secondary) }
            if let error = calls.error {
                Text(error)
                    .font(Theme.Font.label)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            Text("Calls")
        } footer: {
            if let note = calls.pairNote { Text(note).formNote() }
            else { Text("If macOS can't open the call audio, the call stays on the phone").formNote() }
        }
        // Listing paired devices raises the Bluetooth prompt, so it runs on its own only once
        // that is answered; the Refresh button asks for it.
        .onAppear {
            if calls.phones.isEmpty, SystemPermissions.shared.bluetooth == .allowed { calls.refresh() }
        }
    }
}

/// A call in progress or coming in, as a card: who it is, how long, and round buttons.
struct CallCard: View {
    @ObservedObject private var calls = BluetoothCalls.shared

    var body: some View {
        HStack(spacing: Theme.Space.small) {
            Image(systemName: "person.fill")
                .font(.system(size: 18))
                .foregroundStyle(.secondary)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color(nsColor: .tertiarySystemFill)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(calls.caller.isEmpty ? calls.phoneName : calls.caller)
                    .font(Theme.Font.heading)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Group {
                    if calls.incoming {
                        Text("Incoming call")
                    } else if let start = calls.startedAt {
                        Text(start, style: .timer).monospacedDigit()
                    } else {
                        Text("On a call")
                    }
                }
                .font(Theme.Font.label)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            Spacer(minLength: 0)
            if calls.incoming {
                button("phone.down.fill", "Decline", fill: .red) { calls.endCall() }
                button("phone.fill", "Answer", fill: .green) { calls.answer() }
            } else {
                if calls.audioConnected {
                    button(calls.muted ? "mic.slash.fill" : "mic.fill", calls.muted ? "Unmute microphone" : "Mute microphone",
                           on: calls.muted) { calls.toggleMute() }
                    button("smartphone", "Use phone audio") { calls.usePhoneAudio() }
                } else {
                    button("laptopcomputer", "Use Mac audio") { calls.useMacAudio() }
                }
                button("phone.down.fill", "End call", fill: .red) { calls.endCall() }
            }
        }
        .padding(Theme.cardInset)
        .contentSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
    }

    private func button(_ symbol: String, _ title: LocalizedStringKey, fill: Color? = nil, on: Bool = false,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(fill != nil ? Color.white : on ? Color(nsColor: .windowBackgroundColor) : .primary)
                .frame(width: 34, height: 34)
                .background(Circle().fill(fill ?? (on ? Color.primary : Color(nsColor: .tertiarySystemFill))))
                .contentShape(Circle())
        }
        .buttonStyle(PressDown())
        .help(Text(title))
        .accessibilityLabel(Text(title))
    }
}
