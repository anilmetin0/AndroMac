// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppIntents
import CoreSpotlight

// What Siri, Shortcuts and Spotlight can do with the phone. `build.sh` extracts the metadata that Xcode
// would; the phrases and the two summaries are translated in Resources/Localization/*.lproj/AppShortcuts.strings.

struct RingPhone: AppIntent {
    static let title: LocalizedStringResource = "Ring Phone"
    static let description = IntentDescription(
        "Makes the Android phone ring loudly so that you can find it, even when it is silent. Running it again while it rings stops it.",
        searchKeywords: ["find", "lost", "locate"])

    @MainActor func perform() async throws -> some IntentResult {
        // Through the app's own state, so the panel's button follows.
        let phone = try await IntentError.phone(with: "find_phone")
        guard await AppState.shared.ring(phone.id) else { throw IntentError.away }
        return .result()
    }
}

struct PhoneBattery: AppIntent {
    static let title: LocalizedStringResource = "Get Phone Battery"
    static let description = IntentDescription(
        "Gets the Android phone’s battery level in percent, and whether it is charging.", searchKeywords: ["charge", "power"])

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        var phone = try await IntentError.phone(with: "battery")
        // It follows the connection within a moment.
        for _ in 0..<8 where phone.battery == nil {
            try await Task.sleep(for: .milliseconds(250))
            phone = AppState.shared.focusedDevice ?? phone
        }
        guard let battery = phone.battery else { throw IntentError.noBattery }
        let name = AppState.displayName(phone.name) ?? phone.name
        return .result(value: battery.level, dialog: battery.charging
            ? "\(name) is at \(battery.level)% and charging."
            : "\(name) is at \(battery.level)%.")
    }
}

struct SendTextToPhone: AppIntent {
    static let title: LocalizedStringResource = "Send Text to Phone"
    static let description = IntentDescription(
        "Puts a text or a link on the Android phone’s clipboard, ready to paste there.", searchKeywords: ["copy", "clipboard", "link"])
    /// It leaves the Mac, and Siri also listens on the lock screen.
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication

    @Parameter(title: "Text", description: "The text or link to send, exactly as it should be pasted",
               inputOptions: String.IntentInputOptions(multiline: true))
    var text: String

    static var parameterSummary: some ParameterSummary { Summary("Send \(\.$text) to the phone", table: "AppShortcuts") }

    @MainActor func perform() async throws -> some IntentResult {
        _ = try await IntentError.phone(with: "clipboard")
        guard Store.shared.syncClipboard else { throw IntentError.clipboardOff }
        guard await ClipboardWatcher.shared.sendManually(text) else { throw IntentError.away }
        return .result()
    }
}

#if !APPSTORE
struct ShowPhoneScreen: AppIntent {
    static let title: LocalizedStringResource = "Show Phone Screen"
    static let description = IntentDescription(
        "Opens the Android phone’s screen in a window on this Mac, to see and control it.", searchKeywords: ["mirror", "display"])
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresLocalDeviceAuthentication

    @MainActor func perform() async throws -> some IntentResult {
        let phone = try await IntentError.phoneNearby()
        ScreenMirror.shared.start(deviceID: phone.id, host: phone.host, title: phone.name, fromMenu: true)
        return .result()
    }
}

/// Also what a click on one of the phone's apps in Spotlight runs, which looks for an `OpenIntent`.
struct OpenPhoneApp: OpenIntent {
    static let title: LocalizedStringResource = "Open Phone App"
    static let description = IntentDescription(
        "Opens an app that is installed on the Android phone in its own window on this Mac.", searchKeywords: ["launch", "mirror"])
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresLocalDeviceAuthentication
    /// The app's own window comes to the front by itself.
    static let openAppWhenRun = false

    @Parameter(title: "App", description: "The app on the phone")
    var target: PhoneAppEntity

    static var parameterSummary: some ParameterSummary { Summary("Open \(\.$target) from the phone", table: "AppShortcuts") }

    @MainActor func perform() async throws -> some IntentResult {
        let phone = try await IntentError.phoneNearby()
        guard let app = PhoneApp(pkg: target.id, label: target.name) else { throw IntentError.away }
        PhoneApps.open(app, on: phone, fromMenu: true)
        return .result()
    }
}
#endif

struct SendFilesToPhone: AppIntent {
    static let title: LocalizedStringResource = "Send Files to Phone"
    static let description = IntentDescription(
        "Sends files or photos from this Mac to the Android phone.", searchKeywords: ["share", "photo", "document"])
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication

    @Parameter(title: "Files", description: "The files or photos to send")
    var files: [IntentFile]

    static var parameterSummary: some ParameterSummary { Summary("Send \(\.$files) to the phone", table: "AppShortcuts") }

    @MainActor func perform() async throws -> some IntentResult {
        let phone = try await IntentError.phone(with: "file")
        // One made by an earlier action has no place on disk yet.
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let urls = try files.map { file in
            if let url = file.fileURL { return url }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appending(path: (file.filename as NSString).lastPathComponent)
            try file.data.write(to: url)
            return url
        }
        guard FileSending.send(urls, to: phone.id) else { throw IntentError.away }
        return .result()
    }
}

enum PhoneRinger: String, AppEnum {
    case normal, vibrate, silent
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Phone Ringer"
    static let caseDisplayRepresentations: [PhoneRinger: DisplayRepresentation] = [
        .normal: "Ring", .vibrate: "Vibrate", .silent: "Silent",
    ]
}

struct SetPhoneRinger: AppIntent {
    static let title: LocalizedStringResource = "Set Phone Ringer"
    static let description = IntentDescription(
        "Makes the Android phone ring, vibrate or stay silent for calls and notifications.", searchKeywords: ["mute", "quiet", "sound"])

    @Parameter(title: "Mode", description: "Whether the phone rings, vibrates or stays silent")
    var mode: PhoneRinger

    static var parameterSummary: some ParameterSummary { Summary("Set the phone to \(\.$mode)", table: "AppShortcuts") }

    @MainActor func perform() async throws -> some IntentResult {
        let phone = try await IntentError.phone(with: "system")
        // Android refuses a silent ringer without Do Not Disturb access.
        guard mode != .silent || phone.controls.system?.canSilence != false else { throw IntentError.cannotSilence }
        AppState.shared.setRinger(mode.rawValue, on: phone.id)
        return .result()
    }
}

enum PhonePlayerAction: String, AppEnum {
    case play, pause, next, previous
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Player Action"
    static let caseDisplayRepresentations: [PhonePlayerAction: DisplayRepresentation] = [
        .play: "Play", .pause: "Pause", .next: "Next", .previous: "Previous",
    ]
}

struct ControlPhoneMusic: AppIntent {
    static let title: LocalizedStringResource = "Control Phone Music"
    static let description = IntentDescription(
        "Plays, pauses or skips what the Android phone plays.", searchKeywords: ["song", "media", "track", "podcast"])

    @Parameter(title: "Action", description: "What the phone’s player should do")
    var action: PhonePlayerAction

    static var parameterSummary: some ParameterSummary { Summary("\(\.$action) on the phone", table: "AppShortcuts") }

    @MainActor func perform() async throws -> some IntentResult {
        let phone = try await IntentError.phone(with: "media")
        guard phone.controls.media != nil else { throw IntentError.nothingPlays }
        switch action {
        case .play, .pause: AppState.shared.setPlaying(action == .play, on: phone.id)
        case .next, .previous: AppState.shared.media(action.rawValue, on: phone.id)
        }
        return .result()
    }
}

#if !APPSTORE
struct PhoneAppEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Android App"
    static let defaultQuery = PhoneAppQuery()

    /// The package name, the same on every phone.
    let id: String
    @Property(title: "App Name") var name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    init(_ app: PhoneApp) {
        id = app.pkg
        name = app.label
    }
}

/// Found by name in Spotlight (`PhoneApps.updateSpotlight`).
@available(macOS 15, *) extension PhoneAppEntity: IndexedEntity {}

struct PhoneAppQuery: EnumerableEntityQuery {
    @MainActor func allEntities() async throws -> [PhoneAppEntity] {
        guard let phone = AppState.shared.focusedDevice else { return [] }
        return (PhoneApps.shared.apps(on: phone.id) ?? []).map(PhoneAppEntity.init)
    }

    @MainActor func entities(for ids: [String]) async throws -> [PhoneAppEntity] {
        // A saved shortcut may be what started the app: the phone and its list need a few seconds.
        var apps = try await allEntities()
        for _ in 0..<24 where apps.isEmpty {
            try await Task.sleep(for: .milliseconds(250))
            apps = try await allEntities()
        }
        return apps.filter { ids.contains($0.id) }
    }
}
#endif

enum IntentError: Error, CustomLocalizedStringResourceConvertible {
    case away, elsewhere, noBattery, clipboardOff, cannotSilence, nothingPlays

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .away: "The phone is not connected to this Mac. Open AndroMac on the phone and try again."
        case .elsewhere: "The phone is on another network. Its screen opens only on the same Wi-Fi."
        case .noBattery: "The phone has not sent its battery level. Its switch may be off in AndroMac’s settings."
        case .clipboardOff: "Clipboard sync is off in AndroMac’s settings."
        case .cannotSilence: "Allow Do Not Disturb access on the phone to silence it"
        case .nothingPlays: "Nothing is playing on the phone. Start something there first."
        }
    }

    /// The phone in use. Siri may have just started the app, and the phone needs a few seconds to be back.
    @MainActor static func phone(with capability: String? = nil) async throws -> AppState.DeviceState {
        for _ in 0..<24 {
            if let phone = AppState.shared.focusedDevice, capability.map(phone.caps.contains) ?? true { return phone }
            try await Task.sleep(for: .milliseconds(250))
        }
        throw IntentError.away
    }

    @MainActor static func phoneNearby() async throws -> AppState.DeviceState {
        let phone = try await phone()
        guard !phone.remote else { throw IntentError.elsewhere }
        return phone
    }
}

struct PhoneShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: RingPhone(), phrases: [
            "Ring my phone with \(.applicationName)",
            "Find my phone with \(.applicationName)",
        ], shortTitle: "Ring Phone", systemImageName: "bell.and.waves.left.and.right")
        AppShortcut(intent: PhoneBattery(), phrases: [
            "Get my phone’s battery from \(.applicationName)",
            "How full is my phone in \(.applicationName)",
        ], shortTitle: "Phone Battery", systemImageName: "battery.75percent")
        AppShortcut(intent: SendTextToPhone(), phrases: [
            "Send text to my phone with \(.applicationName)",
        ], shortTitle: "Send Text to Phone", systemImageName: "doc.on.clipboard")
#if !APPSTORE
        AppShortcut(intent: ShowPhoneScreen(), phrases: [
            "Show my phone’s screen with \(.applicationName)",
        ], shortTitle: "Phone Screen", systemImageName: "macbook.and.iphone")
        AppShortcut(intent: OpenPhoneApp(), phrases: [
            "Open \(\.$target) with \(.applicationName)",
        ], shortTitle: "Phone App", systemImageName: "square.grid.2x2")
#endif
        AppShortcut(intent: SetPhoneRinger(), phrases: [
            "Set my phone to \(\.$mode) with \(.applicationName)",
        ], shortTitle: "Phone Ringer", systemImageName: "bell")
        AppShortcut(intent: ControlPhoneMusic(), phrases: [
            "\(\.$action) my phone’s music with \(.applicationName)",
        ], shortTitle: "Phone Music", systemImageName: "music.note")
        AppShortcut(intent: SendFilesToPhone(), phrases: [
            "Send files to my phone with \(.applicationName)",
        ], shortTitle: "Send Files to Phone", systemImageName: "folder")
    }
}

// Siri’s own model may choose these by itself when a request names AndroMac.
@available(macOS 27.3, *) extension RingPhone: ToolIntent {}
@available(macOS 27.3, *) extension PhoneBattery: ToolIntent {}
@available(macOS 27.3, *) extension SendTextToPhone: ToolIntent {}
#if !APPSTORE
@available(macOS 27.3, *) extension ShowPhoneScreen: ToolIntent {}
@available(macOS 27.3, *) extension OpenPhoneApp: ToolIntent {}
#endif
@available(macOS 27.3, *) extension SendFilesToPhone: ToolIntent {}
@available(macOS 27.3, *) extension SetPhoneRinger: ToolIntent {}
@available(macOS 27.3, *) extension ControlPhoneMusic: ToolIntent {}
