// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

// Shows a phone app's notifications under that app's own name and icon (AppBanners.swift). AndroMac
// starts it with what to show on standard input, and it ends as soon as that is done. macOS starts it
// when one of its notifications is clicked; the answer goes to AndroMac, which does everything else.

import AppKit
import UserNotifications

@MainActor
final class Helper: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()
    private var presented = Set<String>()
    /// Answers on their way to AndroMac, which the helper waits for before it ends.
    private var answering = 0

    // Before launching ends, or macOS drops the click that started the helper.
    func applicationWillFinishLaunching(_ notification: Notification) { center.delegate = self }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Task {
            guard CommandLine.arguments.contains("--commands") else {
                try? await Task.sleep(for: .seconds(10))
                exit(0)
            }
            let input = await Task.detached { FileHandle.standardInput.readDataToEndOfFile() }.value
            let commands = (try? JSONDecoder().decode([AppBanner.Command].self, from: input)) ?? []
            let outcome = await run(commands)
            while answering > 0 { try? await Task.sleep(for: .milliseconds(20)) }
            exit(outcome.rawValue)
        }
    }

    private func run(_ commands: [AppBanner.Command]) async -> AppBanner.Outcome {
        var shown = Set<String>(), failed = false
        for command in commands {
            switch command {
            case .ask:
                return (try? await center.requestAuthorization(options: [.alert, .sound])) == true ? .done : .refused
            case .remove(let id):
                center.removeDeliveredNotifications(withIdentifiers: [id])
            case .removeAll:
                center.removeAllDeliveredNotifications()
            case .show(let banner):
                switch await center.notificationSettings().authorizationStatus {
                case .authorized, .provisional: break
                case .notDetermined: return .notAsked
                default: return .refused
                }
                // One that fails does not hold up the others, nor bring them back under AndroMac's name.
                do { try await center.add(await request(for: banner)) } catch { failed = true; continue }
                shown.insert(banner.id)
            }
        }
        // macOS asks how to present each one while the helper runs, and removals are not awaited.
        for _ in 0..<14 {
            try? await Task.sleep(for: .milliseconds(50))
            if !shown.isEmpty, shown.isSubset(of: presented) { break }
        }
        return failed && shown.isEmpty ? .refused : .done
    }

    private func request(for banner: AppBanner) async -> UNNotificationRequest {
        let actions = banner.buttons.map { button in
            button.kind == .reply
                ? UNTextInputNotificationAction(identifier: button.id, title: button.title, options: [],
                                                textInputButtonTitle: banner.send, textInputPlaceholder: "")
                : UNNotificationAction(identifier: button.id, title: button.title, options: button.kind == .delete ? [.destructive] : [])
        }
        // The banners still on screen keep their buttons while their categories stay registered.
        var categories = await center.notificationCategories().filter { $0.identifier != banner.category }
        if categories.count >= 32 { categories = [] }
        categories.insert(UNNotificationCategory(identifier: banner.category, actions: actions, intentIdentifiers: [], options: []))
        center.setNotificationCategories(categories)

        let content = UNMutableNotificationContent()
        content.title = banner.title
        content.body = banner.body
        content.threadIdentifier = banner.thread
        content.categoryIdentifier = banner.category
        content.sound = banner.quiet ? nil : banner.sound.map { $0.isEmpty ? .default : UNNotificationSound(named: .init($0)) }
        if banner.quiet { content.interruptionLevel = .passive }
        content.userInfo = ["ticket": banner.ticket, "quiet": banner.quiet]
        if let picture = banner.picture,
           let attachment = try? UNNotificationAttachment(identifier: "image", url: URL(filePath: picture)) {
            content.attachments = [attachment]
        }
        return UNNotificationRequest(identifier: banner.id, content: content, trigger: nil)
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        let quiet = notification.request.content.userInfo["quiet"] as? Bool == true
        let id = notification.request.identifier
        await MainActor.run { _ = presented.insert(id) }
        return quiet ? [.list] : [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let opened = response.actionIdentifier == UNNotificationDefaultActionIdentifier
        await MainActor.run { answering += 1 }
        defer { Task { @MainActor in answering -= 1 } }
        guard response.actionIdentifier != UNNotificationDismissActionIdentifier,
              let ticket = response.notification.request.content.userInfo["ticket"] as? String,
              let host = Self.androMac() else { return }
        var link = URLComponents()
        link.scheme = "andromac"
        link.host = "banner"
        link.queryItems = [.init(name: "ticket", value: ticket), .init(name: "action", value: opened ? "open" : response.actionIdentifier)]
        if let typed = (response as? UNTextInputNotificationResponse)?.userText { link.queryItems?.append(.init(name: "reply", value: typed)) }
        // A "+" is a space to some readers of a link, and both the ticket and a reply can have one.
        link.percentEncodedQuery = link.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = link.url else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        // Only a click on the notification itself brings a window forward.
        configuration.activates = opened
        _ = try? await NSWorkspace.shared.open([url], withApplicationAt: host, configuration: configuration)
        if !CommandLine.arguments.contains("--commands") { exit(0) }
    }
}

extension Helper {
    /// Looked up each time, since AndroMac may have been moved, and only the one that made this helper:
    /// the answer may be a private message.
    nonisolated static func androMac() -> URL? {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "AndroMacHost") as? String,
              let text = Bundle.main.object(forInfoDictionaryKey: "AndroMacRequirement") as? String else { return nil }
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess else { return nil }
        return NSWorkspace.shared.urlsForApplications(withBundleIdentifier: id).first { url in
            var code: SecStaticCode?
            return SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess && code != nil
                && SecStaticCodeCheckValidity(code!, SecCSFlags(rawValue: kSecCSDoNotValidateResources), requirement) == errSecSuccess
        }
    }
}

let app = NSApplication.shared
let helper = Helper()
app.delegate = helper
app.run()
