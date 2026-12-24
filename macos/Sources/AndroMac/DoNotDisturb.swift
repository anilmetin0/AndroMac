// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import Intents

/// Do Not Disturb shared with the phones, as macOS shares a Focus with an iPhone. Off until it is
/// turned on in Settings; `FocusSync` decides who follows whom.
///
/// macOS lets an app read the Focus once it is allowed to, and lets none set it. Only a shortcut may,
/// so AndroMac brings one the owner adds with a click.
@MainActor
final class DoNotDisturb: NSObject, ObservableObject, INShareFocusStatusIntentHandling {
    static let shared = DoNotDisturb()
    private nonisolated static let shortcut = "AndroMac Focus"

    /// Whether the shortcut is in the Shortcuts app; nil until looked for.
    @Published private(set) var hasShortcut: Bool?
    /// Whether macOS tells AndroMac about the Mac's own Focus.
    @Published private(set) var canRead = INFocusStatusCenter.default.authorizationStatus == .authorized
    private var watching: Task<Void, Never>?

    var on: Bool { Store.shared.shareFocus }

    /// The switch moved, the app started, or its settings came up.
    func refresh() {
        watching?.cancel(); watching = nil
        guard on, !DemoMode.isOn else { return }
        canRead = INFocusStatusCenter.default.authorizationStatus == .authorized
        Task { hasShortcut = await Self.shortcuts(["list"]).output.split(separator: "\n").contains { $0 == Self.shortcut } }
        guard canRead else { return }
        read()
        // macOS tells an app at once (`handle`); this is for the times it does not.
        watching = Task { [weak self] in
            while (try? await Task.sleep(for: .seconds(15), tolerance: .seconds(10))) != nil {
                guard let self else { return }
                if !AppState.shared.devices.isEmpty { read() }
            }
        }
    }

    func turn(_ on: Bool) {
        Store.shared.shareFocus = on
        Store.shared.focusSync = FocusSync()
        refresh()
        guard on else { return }
        for device in AppState.shared.devices { phoneReported(device.id) }
    }

    func askToRead() {
        guard INFocusStatusCenter.default.authorizationStatus == .notDetermined else {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Focus")!)
            return
        }
        INFocusStatusCenter.default.requestAuthorization { _ in Task { @MainActor in DoNotDisturb.shared.refresh() } }
    }

    func addShortcut() {
        guard let file = Bundle.main.url(forResource: Self.shortcut, withExtension: "shortcut") else { return }
        NSWorkspace.shared.open(file)
    }

    /// Notifications of a phone that is not to be disturbed arrive here without a banner.
    func isQuiet(_ deviceID: String) -> Bool {
        on && AppState.shared.devices.first { $0.id == deviceID }?.controls.system?.dnd == true
    }

    func phoneReported(_ deviceID: String) {
        guard on, let dnd = AppState.shared.devices.first(where: { $0.id == deviceID })?.controls.system?.dnd else { return }
        follow { $0.phone(deviceID, dnd) }
    }

    nonisolated func handle(intent: INShareFocusStatusIntent, completion: @escaping (INShareFocusStatusIntentResponse) -> Void) {
        Task { @MainActor in DoNotDisturb.shared.read() }
        completion(INShareFocusStatusIntentResponse(code: .success, userActivity: nil))
    }

    private func read() {
        guard on, let focused = INFocusStatusCenter.default.focusStatus.isFocused else { return }
        follow { $0.mac(focused, connected: AppState.shared.devices.filter { $0.controls.system?.dnd != nil }.map(\.id)) }
    }

    private func follow(_ change: (inout FocusSync) -> [FocusSync.Action]) {
        var sync = Store.shared.focusSync
        let before = sync, actions = change(&sync)
        if sync != before { Store.shared.focusSync = sync }
        for action in actions {
            switch action {
            case .phone(let id, let on): Task { await Server.shared.send(["t": "system_control", "cmd": "dnd", "on": on], to: id) }
            case .mac(let on): Task { if await !Self.set(on) { hasShortcut = false } }
            }
        }
    }

    private nonisolated static func set(_ on: Bool) async -> Bool {
        let input = FileManager.default.temporaryDirectory.appending(path: "andromac-focus-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: input) }
        guard (try? Data((on ? "on" : "off").utf8).write(to: input)) != nil else { return false }
        return await shortcuts(["run", shortcut, "--input-path", input.path]).ok
    }

    private nonisolated static func shortcuts(_ arguments: [String]) async -> (ok: Bool, output: String) {
        await withCheckedContinuation { done in
            let process = Process(), pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            process.arguments = arguments
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            process.terminationHandler = { ended in
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                done.resume(returning: (ended.terminationStatus == 0, String(decoding: data, as: UTF8.self)))
            }
            do { try process.run() } catch { done.resume(returning: (false, "")) }
        }
    }
}
