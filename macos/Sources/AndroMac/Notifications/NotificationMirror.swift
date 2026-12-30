// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import CryptoKit
import Foundation
import Intents
@preconcurrency import UserNotifications

/// Shows the phone's notifications in the macOS Notification Center and sends actions back.
@MainActor
final class NotificationMirror: NSObject, UNUserNotificationCenterDelegate {

    /// When a banner was last clicked. macOS reopens the app for that click as well; the
    /// notification's own handler decides what opens (`AppDelegate.applicationShouldHandleReopen`).
    static var lastClick = Date.distantPast

    static let shared = NotificationMirror()
    fileprivate static let muteIdentifier = "andromac.mute"
    fileprivate static let muteHourIdentifier = "andromac.mute.hour"
    fileprivate static let linkIdentifier = "andromac.link"
    fileprivate static let codeIdentifier = "andromac.code"
    fileprivate static let fillIdentifier = "andromac.fill"
    fileprivate static let windowIdentifier = "andromac.window"

    private let center = UNUserNotificationCenter.current()
    private var categories: [String: UNNotificationCategory] = [:]
    /// A notification is answered once.
    private var usedTickets = Set<Data>()

    func bootstrap() {
        center.delegate = self
        // Banners from before this launch keep their buttons only while their categories stay registered.
        Task {
            for old in await center.notificationCategories() where old.identifier.hasPrefix("am.") && categories[old.identifier] == nil {
                categories[old.identifier] = old
            }
            center.setNotificationCategories(Set(categories.values).union([BluetoothCalls.notificationCategory]))
        }
    }

    /// macOS asks the first time and answers from memory afterwards.
    func askToNotify() async {
        do {
            if try await !center.requestAuthorization(options: [.alert, .sound, .badge, .providesAppNotificationSettings]) {
                Journal.note("notification permission was not granted")
            }
        } catch { Journal.note("notification permission error — \(Journal.why(error))") }
        refreshAuthorization()
    }

    /// Re-read the system grant so the Permissions row reflects a change made in System Settings.
    func refreshAuthorization() {
        center.getNotificationSettings { settings in
            let allowed = settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional
            Task { @MainActor in
                if AppState.shared.notificationsAuthorized != allowed {
                    AppState.shared.notificationsAuthorized = allowed
                }
            }
        }
    }

    // MARK: presenting

    /// The Notification Center identifier carries the phone: two phones can post notifications
    /// with the same key (`0|com.whatsapp|1|null|10234`), and a reply must go back to the one
    /// that posted it.
    private static func identifier(_ id: String, peer: String) -> String { "\(peer)/\(id)" }

    /// `image` is the message's `img`, already validated and re-encoded off the main thread
    /// (Server); nil when there was none, or when the phone sent none because it already did.
    func show(_ msg: [String: Any], image: NotificationImage.Clean?, from peer: String, mode: String?) {
        // Incoming fields are untrusted: we do not assume the sender clipped them (PROTOCOL,
        // incoming data limits). A notification with an empty `id` cannot be correlated, so the
        // message is dropped.
        let id = clip(msg["id"], 256)
        guard !id.isEmpty else { return }
        let app = clip(msg["app"], 256)
        let pkg = clip(msg["pkg"], 256)
        let title = NotificationText.tidy(clip(msg["title"], 2048))
        let text = NotificationText.tidy(clip(msg["text"], 2048))
        let update = msg["silent"] as? Bool == true
        let call = msg["call"] as? Bool == true
        // The TITLE_ONLY tier: the content never left the phone, and we do not invent it here either.
        let redacted = msg["redacted"] as? Bool ?? false

        // Every reconnect (and so every wake of the Mac) replays the phone's current
        // notifications, silently. One this Mac already shows, unchanged, is skipped before the
        // icon copy, the Notification Center request and the history rewrite.
        // A replay that brings a picture is new, however: the phone sends one only when it changed.
        let history = NotificationHistory.shared
        let historyID = Self.identifier(id, peer: peer)
        let actions = redacted ? [] : NotificationAction.named(in: text, first: NotificationAction.parse(msg["actions"]))
        let earlier = redacted ? nil : NotificationHistoryEntry.earlier(msg["earlier"])
        history.prune()
        history.markActive(historyID)
        if update, image == nil, history.contains(id: historyID, title: title, text: text, actions: actions, earlier: earlier) { return }
        if update, history.wasCleared(id: historyID, title: title, text: text) { return }
        // In place of one that still waits for its app's icon, it is the first the user hears of it.
        let silent = update && arriving[historyID] == nil

        // The Mac's own per-app switches (Apps page): a banner and a history entry are separate,
        // so an app muted here still lands in the history.
        let banner = mode != "history" && AppModes.shared.showsBanner(pkg)
        // A call that was missed leaves a notification of its own.
        let keep = !call && AppModes.shared.keepsHistory(pkg)

        // Every package without an icon on disk is asked for once per session, whatever this
        // notification attaches: the panel and the lists draw the icon too.
        let iconURL = pkg.isEmpty ? nil : IconCache.shared.cachedURLOrRequest(pkg, from: peer)
        guard banner || keep else { return }

        // The picture: a new one, else the one this notification already had (a text-only update
        // brings none). Never on a redacted notification, and a stale one is deleted with the entry.
        // Saved only for the history; a banner alone takes the picture straight from the message.
        let imageName = redacted || !keep ? nil : (image.flatMap(history.saveImage) ?? history.image(forID: historyID) ?? history.image(forID: id))

        if keep {
            history.add(
                .init(id: id, app: app, pkg: pkg, title: title, text: text, date: Date(), image: imageName, peer: peer, actions: actions, earlier: earlier),
                silent: silent
            )
        }

        guard banner else { return }
        if !keep { history.shownOnly(id: historyID, title: title, text: text) }
        // Shown as a call already, with Answer and Decline.
        if call, !redacted, BluetoothCalls.shared.named(title, by: pkg, on: peer) { return }
        // Muted or delivered quietly on this Mac: into the list, no banner, no sound.
        let summary = redacted ? "" : title + "\n" + text
        let code = redacted ? nil : VerificationCode.find(title: title, text: text)
        if NotificationDelivery.leftToMacApp(
            enabled: UserDefaults.standard.bool(forKey: "macAppsFirst"), pkg: pkg, call: call, hasCode: code != nil,
            isRunning: { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }
        ) { return }
        let quiet = Snooze.active || AppModes.shared.isQuiet(pkg) || DoNotDisturb.shared.isQuiet(peer) || NotificationDelivery.quietWhileInUse(
            enabled: Store.shared.quietWhileInUse,
            phoneInUse: msg["phoneInUse"] as? Bool,
            call: call, hasCode: code != nil
        )

        let content = UNMutableNotificationContent()
        let privateBanner = UserDefaults.standard.bool(forKey: "appNameOnly")
        (content.title, content.subtitle, content.body) =
            Self.words(app: app, title: title, text: text, redacted: redacted, nameOnly: privateBanner)
        // Stacked per phone app in Notification Center, as the panel stacks them, not all under AndroMac.
        content.threadIdentifier = "\(peer)/\(pkg.isEmpty ? app : pkg)"
        content.sound = (mode == "silent" || silent || quiet || !Store.shared.notificationSound) ? nil
            // With Bluetooth the call rings there (BluetoothCalls); two at once would overlap. Another phone's does not.
            : call && !(BluetoothCalls.shared.connected && BluetoothCalls.shared.isPhone(peer)) ? AlertSound.ring(for: pkg) : AlertSound.chosen(for: pkg)
        // `silent` is needed at presentation time too: willPresent is the only place that suppresses the banner.
        content.userInfo = ["id": id, "pkg": pkg, "silent": silent || quiet, "peer": peer, "hasActions": !actions.isEmpty]
        if silent || quiet { content.interruptionLevel = .passive }
        // A web address in the text gets an Open link button; never on a redacted notification.
        let link = privateBanner || redacted ? nil : WebLink.find(in: summary)
        if let link { content.userInfo["link"] = link.absoluteString }
        // A one-time code gets Copy code, the same code the panel row offers.
        if let code, !privateBanner { content.userInfo["code"] = code }

        // As a click on an iPhone's notification opens its app in iPhone Mirroring.
#if APPSTORE
        let window = false
#else
        let window = !pkg.isEmpty && AppState.shared.devices.contains { $0.id == peer && $0.caps.contains("apps") }
#endif
        content.userInfo["app"] = app
        if call { content.userInfo["call"] = true }

        let buttons = Self.buttons(
            for: privateBanner ? [] : actions, link: link != nil, code: !privateBanner && code != nil, window: window,
            // A call shows all of its buttons: the first alone is Decline.
            direct: !Store.shared.bannerMenu && !call
        )
        // A category is ALWAYS registered: even with no actions we still offer "Mute".
        content.categoryIdentifier = registerCategory(buttons)
        content.userInfo["category"] = content.categoryIdentifier

        let pictureData = privateBanner || redacted ? nil : image?.data ?? history.imageData(named: imageName)
        let pictureExtension = image?.fileExtension ?? imageName.map { ($0 as NSString).pathExtension }
        func picture() -> URL? {
            pictureData.flatMap { data in pictureExtension.flatMap { Self.temporaryFile(data, extension: $0) } }
        }

        func deliver(_ iconURL: URL?) {
            // Under the app's own name where the user chose that and macOS lets it.
            if !call, iconURL != nil, Store.shared.ownNames, AppBanners.shared.available, let key = Store.shared.historyKey,
               let info = content.userInfo as? [String: Any],
               let ticket = BannerTicket.seal(info, buttons: buttons, key: key) {
                let banner = AppBanner(
                    id: historyID, title: content.title, body: content.body, thread: peer,
                    sound: content.sound == nil ? nil : AlertSound.name(for: pkg), quiet: silent || quiet, picture: picture()?.path,
                    category: content.categoryIdentifier, buttons: buttons, send: String(localized: "Send"), ticket: ticket)
                if AppBanners.shared.show(banner, pkg: pkg, label: app, otherwise: { [self] in present(content, id: historyID, pkg: pkg, iconURL: iconURL, picture: picture()) }) { return }
                if let unused = banner.picture { try? FileManager.default.removeItem(atPath: unused) }
            }
            present(content, id: historyID, pkg: pkg, iconURL: iconURL, picture: picture())
        }
        arriving.removeValue(forKey: historyID)?.cancel()
        guard iconURL == nil, !pkg.isEmpty, !silent else { return deliver(iconURL) }
        // The first one from an app came with AndroMac's icon: the app's own was still on its way.
        arriving[historyID] = Task {
            let icon = await IconCache.shared.icon(for: pkg, within: .seconds(1))
            guard !Task.isCancelled else { return }
            arriving[historyID] = nil
            deliver(icon)
        }
    }

    /// Banners that wait for their app's icon.
    private var arriving: [String: Task<Void, Never>] = [:]

    /// Shows it under AndroMac's name.
    private func present(_ content: UNMutableNotificationContent, id: String, pkg: String, iconURL: URL?, picture: URL?) {
        // Where macOS lets this build put the phone app's icon in place of AndroMac's, the picture
        // has the right side for itself; elsewhere the icon goes there when there is no picture.
        let sender = Self.showsSender ? iconURL.flatMap { try? Data(contentsOf: $0) } : nil
        // Attach the picture or avatar if there is one, the app icon otherwise. The temporary copy
        // is handed to UserNotifications and deleted after `add` completes (or right away if the
        // attachment cannot be built) — otherwise every notification would leave a file in /tmp.
        // The picture is decrypted into that temporary file only; UserNotifications needs a file.
        var temporaryFile: URL?
        let icon = picture != nil || sender != nil ? nil : iconURL.flatMap(Self.temporaryCopy(of:))
        if let copy = picture ?? icon {
            if let attachment = try? UNNotificationAttachment(identifier: "image", url: copy) {
                content.attachments = [attachment]
                temporaryFile = copy
            } else {
                try? FileManager.default.removeItem(at: copy)
            }
        }

        let iconToRemove = temporaryFile
        let shown = sender.flatMap { Self.content(content, sentBy: pkg, icon: $0) } ?? content
        center.add(UNNotificationRequest(identifier: id, content: shown, trigger: nil)) { error in
            if let error { Journal.note("could not present the notification — \(Journal.why(error))") }
            if let iconToRemove { try? FileManager.default.removeItem(at: iconToRemove) }
        }
    }

    /// Communication notifications need an entitlement that only a build with a provisioning
    /// profile carries (build.sh).
    static let showsSender: Bool = {
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        return SecTaskCopyValueForEntitlement(
            task, "com.apple.developer.usernotifications.communication" as CFString, nil) as? Bool == true
    }()

    /// The same notification as a message from the phone's app: its icon large, AndroMac's small in
    /// the corner. The intent is not donated, and it does not carry the text: Siri's suggestions
    /// have no business with what arrives on the phone.
    private static func content(_ content: UNNotificationContent, sentBy pkg: String, icon: Data) -> UNNotificationContent? {
        let sender = INPerson(
            personHandle: INPersonHandle(value: pkg, type: .unknown), nameComponents: nil,
            displayName: content.title, image: INImage(imageData: icon), contactIdentifier: nil, customIdentifier: pkg)
        let intent = INSendMessageIntent(
            recipients: nil, outgoingMessageType: .outgoingMessageText, content: nil, speakableGroupName: nil,
            conversationIdentifier: content.threadIdentifier, serviceName: nil, sender: sender, attachments: nil)
        return try? content.updating(from: intent)
    }

    /// A single warning so the phone's battery does not die while it is out of reach.
    ///
    func showFullBattery(phone: String, peer: String) {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Phone fully charged")
        content.body = phone
        content.sound = .default
        center.add(.init(identifier: "andromac.full.\(peer)", content: content, trigger: nil)) { error in
            if let error { Journal.note("notification: \(Journal.why(error))") }
        }
    }

    /// The identifier carries the device, so successive warnings from ONE phone replace each other
    /// while two phones can each have their own — a shared identifier would let the second phone's
    /// warning quietly overwrite the first one's.
    func showLowBattery(level: Int, phone: String, peer: String) {
        let content = UNMutableNotificationContent()
        content.title = AppState.displayName(phone).map { String(localized: "\($0)’s battery is low") }
            ?? String(localized: "Your phone’s battery is low")
        content.body = String(localized: "\(level)% — plug in the charger")
        content.sound = .default
        center.add(
            UNNotificationRequest(
                identifier: "andromac.lowbattery.\(peer)", content: content, trigger: nil
            )
        ) { error in
            if let error { Journal.note("could not present the battery warning — \(Journal.why(error))") }
        }
    }

    /// What a banner says. The app's name once: as the title when there is none of its own, else as
    /// the subtitle (e-Devlet's title is "e-Devlet", and it showed twice).
    static func words(app: String, title: String, text: String, redacted: Bool, nameOnly: Bool) -> (title: String, subtitle: String, body: String) {
        let heading = nameOnly || redacted || title.isEmpty ? app : title
        return (heading, heading.caseInsensitiveCompare(app) == .orderedSame ? "" : app,
                nameOnly ? "" : redacted ? String(localized: "Content hidden") : text)
    }

    /// Dismissed on the phone — remove it on the Mac too.
    func remove(_ id: String, from peer: String) {
        let identifier = Self.identifier(id, peer: peer)
        arriving.removeValue(forKey: identifier)?.cancel()
        AppBanners.shared.remove(identifier, pkg: NotificationHistory.shared.package(forID: identifier))
        NotificationHistory.shared.markInactive(identifier)
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
    }

    /// UserNotifications MOVES the attachment file into its own store, so it gets a fresh copy
    /// each time; the extension stays, since that is how it tells a JPEG from a PNG.
    private static func temporaryFile(_ data: Data, extension ext: String) -> URL? {
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("andromac-\(UUID().uuidString).\(ext)")
        return FileManager.default.createFile(atPath: destination.path, contents: data,
                                              attributes: [.posixPermissions: 0o600]) ? destination : nil
    }

    private static func temporaryCopy(of source: URL) -> URL? {
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("andromac-\(UUID().uuidString).\(source.pathExtension)")
        return (try? FileManager.default.copyItem(at: source, to: destination)) == nil ? nil : destination
    }

    private func clip(_ value: Any?, _ limit: Int) -> String {
        (value as? String ?? "").limited(to: limit)
    }

    // MARK: categories

    /// macOS shows a single action as a button under the pointer and gathers several under Options.
    /// With `direct` the banner gets the one it is most likely wanted for, as Messages has Reply:
    /// the code, the answer, or the first that deletes nothing. A click on the banner opens the
    /// notification with all of them.
    private static func buttons(for actions: [NotificationAction], link: Bool, code: Bool, window: Bool, direct: Bool) -> [AppBanner.Button] {
        var buttons: [AppBanner.Button] = code
            ? [.init(id: fillIdentifier, title: String(localized: "Fill code")), .init(id: codeIdentifier, title: String(localized: "Copy code"))]
            : []
        buttons += actions.map { .init(id: "a\($0.index)", title: $0.title, kind: $0.reply ? .reply : $0.deletes ? .delete : .plain) }
        if link { buttons.append(.init(id: linkIdentifier, title: String(localized: "Open link"))) }
        if window { buttons.append(.init(id: windowIdentifier, title: String(localized: "Open in a Window"))) }
        // Muting straight from the notification, as Notification Center offers it.
        buttons.append(.init(id: muteHourIdentifier, title: String(localized: "Mute for 1 Hour")))
        buttons.append(.init(id: muteIdentifier, title: String(localized: "Turn Off Notifications"), kind: .delete))
        // Sorted for this: the code's own button, else the phone's first.
        return direct && (code || NotificationAction.oneClick(actions) != nil) ? Array(buttons.prefix(1)) : buttons
    }

    /// A UNNotificationCategory has to be registered in advance. Since the action list differs per
    /// app, we use an identifier derived from its buttons and register it on demand.
    private func registerCategory(_ buttons: [AppBanner.Button]) -> String {
        // The language and the build too: a category outlives the launch that registered it.
        let signature = ([Bundle.main.preferredLocalizations.first ?? "", String(UpdateCheck.currentBuild)]
            + buttons.map { "\($0.kind.rawValue):\($0.id):\($0.title)" }).joined(separator: "|")
        let id = "am." + SHA256.hash(data: Data(signature.utf8))
            .prefix(8).lowercaseHex
        if categories[id] != nil { return id }
        // One category per distinct action list, so the set is bounded: past 64 it starts over.
        // A notification still on screen with a dropped category loses only its buttons.
        if categories.count >= 64 { categories.removeAll() }

        // None brings AndroMac forward: a field being filled with a code keeps the keyboard.
        let actions = buttons.map { button in
            button.kind == .reply
                ? UNTextInputNotificationAction(
                    identifier: button.id, title: button.title, options: [],
                    textInputButtonTitle: String(localized: "Send"), textInputPlaceholder: "")
                : UNNotificationAction(identifier: button.id, title: button.title, options: button.kind == .delete ? [.destructive] : [])
        }
        categories[id] = UNNotificationCategory(identifier: id, actions: actions, intentIdentifiers: [], options: [])
        center.setNotificationCategories(Set(categories.values).union([BluetoothCalls.notificationCategory]))
        return id
    }

    // MARK: delegate

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        // PROTOCOL §6.9 — the existing notifications delivered on connect are marked `silent`;
        // showing banners would mean a shower of pop-ups on every connect. They only land in the list.
        let info = notification.request.content.userInfo
        if info["silent"] as? Bool == true || Snooze.active { return [.list] }
        // The island has the ringing call already, with its buttons. The ring is this one's, so that a Focus keeps it quiet.
        if info["callToken"] != nil || info["call"] as? Bool == true, await LiveActivities.shared.ringsOnIsland(from: info["peer"] as? String) { return [.list, .sound] }
        return [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let request = response.notification.request
        await answer(response.actionIdentifier, typed: (response as? UNTextInputNotificationResponse)?.userText,
                     userInfo: request.content.userInfo, id: request.identifier, shown: request.content)
    }

    /// macOS's own button for this, in System Settings and in a notification's menu.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, openSettingsFor notification: UNNotification?) {
        Task { @MainActor in AppState.shared.showMainWindow(.setting(.notifications)) }
    }

    /// The answer to a notification shown under the phone app's own name (AppBanners). Any program can
    /// open such a link, so only a ticket this Mac has sealed counts.
    func answered(_ url: URL, attempts: Int = 120) {
        let parts = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let typed = parts.first { $0.name == "reply" }?.value
        // The answer has started AndroMac, and the key is not there yet: a reply must not be lost.
        guard let key = Store.shared.historyKey else {
            guard attempts > 0 else { return }
            Task {
                try? await Task.sleep(for: .milliseconds(500))
                answered(url, attempts: attempts - 1)
            }
            return
        }
        guard let ticket = parts.first(where: { $0.name == "ticket" })?.value,
              let action = parts.first(where: { $0.name == "action" })?.value,
              let info = BannerTicket.open(ticket, action: action, typed: typed != nil, key: key),
              let sealed = Data(base64Encoded: ticket), usedTickets.insert(sealed).inserted else { return }
        let content = UNMutableNotificationContent()
        content.title = info["app"] as? String ?? ""
        content.categoryIdentifier = info["category"] as? String ?? ""
        content.userInfo = info
        let id = Self.identifier(info["id"] as? String ?? "", peer: info["peer"] as? String ?? "")
        Task { await answer(action == BannerTicket.open ? UNNotificationDefaultActionIdentifier : action, typed: typed, userInfo: info, id: id, shown: content) }
    }

    nonisolated(nonsending) private func answer(_ action: String, typed: String?, userInfo: [AnyHashable: Any], id requestID: String, shown: UNNotificationContent) async {
        await MainActor.run { Self.lastClick = Date() }
        let id = userInfo["id"] as? String ?? ""
        let pkg = userInfo["pkg"] as? String ?? ""
        let peer = userInfo["peer"] as? String ?? ""

        if let token = userInfo["callToken"] as? String {
            await BluetoothCalls.shared.notificationAction(action, token: token)
            return
        }

#if !APPSTORE
        // "AndroMac was updated" (UpdateCheck): a click shows what is new in it.
        if userInfo["updated"] as? Bool == true {
            if action == UNNotificationDefaultActionIdentifier {
                await MainActor.run {
                    if WhatsNewWindow.isDue { WhatsNewWindow.show() }
                    else if let news = UpdateCheck.news { UpdateWindow.show(news, installed: true) }
                    else { AppState.shared.showMainWindow(.setting(.updates)) }
                }
            }
            return
        }

        // "AndroMac … is available" (UpdateCheck): a click opens the update window.
        if userInfo["updateAvailable"] as? Bool == true {
            if action == UNNotificationDefaultActionIdentifier {
                await MainActor.run {
                    if let release = UpdateCheck.shared.available { UpdateWindow.show(release) }
                    else { AppState.shared.showMainWindow(.setting(.updates)) }
                }
            }
            return
        }
#endif

        // "File received" (FileTransfer): a click reveals the file in Finder, it is never opened.
        // "file" is a banner posted before files were batched.
        if let paths = userInfo["files"] as? [String] ?? (userInfo["file"] as? String).map({ [$0] }) {
            if action == UNNotificationDefaultActionIdentifier {
                await MainActor.run {
                    NSWorkspace.shared.activateFileViewerSelecting(paths.map { URL(fileURLWithPath: $0) })
                }
            }
            return
        }

        switch action {
        case Self.codeIdentifier:
            // Onto the Mac clipboard only: restore keeps it from going back to the phone and out of
            // the clipboard history.
            guard let code = userInfo["code"] as? String, !code.isEmpty else { return }
            await ClipboardWatcher.shared.restore(code)

        case Self.fillIdentifier:
            guard let code = userInfo["code"] as? String, !code.isEmpty else { return }
            // Not awaited: the banner leaves only once this method has returned.
#if !APPSTORE
            Task { @MainActor in await CodeTyper.fill(code) }
#endif

        case Self.linkIdentifier:
            // Checked again here: userInfo comes back from the system, and only the web is opened.
            guard let string = userInfo["link"] as? String, let url = URL(string: string), WebLink.isWeb(url) else { return }
            await MainActor.run { _ = NSWorkspace.shared.open(url) }

        case Self.windowIdentifier:
            let label = userInfo["app"] as? String ?? pkg
            await MainActor.run {
                guard let app = PhoneApp(pkg: pkg, label: label),
                      let phone = AppState.shared.devices.first(where: { $0.id == peer }) else { return }
#if !APPSTORE
                PhoneApps.open(app, on: phone, fromMenu: true)
#endif
            }

        case Self.muteIdentifier:
            // Banners off on this Mac; the notifications still reach the history.
            await AppModes.shared.setBanner(false, for: pkg)

        case Self.muteHourIdentifier:
            await AppModes.shared.mute(pkg, until: Date().addingTimeInterval(3600))

        case UNNotificationDefaultActionIdentifier:
            // A call is not in the history: the island has its buttons, or the phone's page.
            if userInfo["call"] as? Bool == true {
                await MainActor.run { if !LiveActivities.shared.openIsland() { AppState.shared.showMainWindow(.phone) } }
                return
            }
            guard !id.isEmpty, !peer.isEmpty else { return }
            await MainActor.run {
                NotificationHistory.shared.reveal = .init(id: id, peer: peer)
                AppState.shared.showMainWindow(.notifications)
            }

        case let identifier where identifier.hasPrefix("a"):
            guard let index = Int(identifier.dropFirst()) else { return }
            await LiveActivities.shared.pressed(index, of: id, from: peer)
            var msg: [String: Any] = ["t": "notification_action", "id": id, "action": index]
            if let typed { msg["reply"] = typed }
            // Cleared on the phone since: it would take the answer and do nothing with it.
            let gone = await MainActor.run {
                NotificationHistory.shared.isGone(requestID) && AppState.shared.devices.contains { $0.id == peer }
            }
            if !gone { guard await !Server.shared.send(msg, to: peer) else { return } }
            // The banner comes back with what was typed, and with the phone back in reach its Reply works again.
            let again = shown.mutableCopy() as! UNMutableNotificationContent
            again.subtitle = gone
                ? String(localized: "This notification is no longer available on the connected phone.")
                : String(localized: "Could not send the action. Reconnect your phone and try again.")
            if let typed { again.body = again.body.isEmpty ? "“\(typed)”" : "“\(typed)”\n" + again.body }
            again.attachments = []
            again.userInfo["silent"] = false
            do { try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: requestID, content: again, trigger: nil)) }
            catch { Journal.note("notification: \(Journal.why(error))") }

        default:
            break
        }
    }
}

/// The sounds macOS offers for alerts, with the user's own from ~/Library/Sounds.
@MainActor
enum AlertSound {
    /// Read from the folders each time: one may just have been added.
    static var files: [URL] {
        let folders = [URL.libraryDirectory.appending(path: "Sounds"), URL(filePath: "/Library/Sounds"), URL(filePath: "/System/Library/Sounds")]
        let found = folders.flatMap { (try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? [] }
            .filter { ["aiff", "aif", "wav", "caf"].contains($0.pathExtension.lowercased()) }
        return found.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    /// Stored for an app that is to make no sound; no file has a slash in its name.
    static let none = "/"

    /// The file an app's notifications play, empty for the system's own sound, nil for none at all.
    static func name(for pkg: String) -> String? {
        let own = AppModes.shared.sounds[pkg]
        return own == none ? nil : own ?? Store.shared.alertSound
    }

    static func chosen(for pkg: String) -> UNNotificationSound? {
        name(for: pkg).map { $0.isEmpty ? .default : UNNotificationSound(named: .init($0)) }
    }

    /// A call rings on, unless the user chose another sound. The phone takes the notification back when the
    /// call is answered, declined or over, and the sound goes with it. [pkg]: nil when only Bluetooth tells of it.
    /// The file comes from Resources/make-ring.swift.
    static func ring(for pkg: String?) -> UNNotificationSound? {
        (pkg.map(name) ?? Store.shared.alertSound).map { UNNotificationSound(named: .init($0.isEmpty ? "AndroMac Ring.caf" : $0)) }
    }

    private static var playing: NSSound?

    static func preview(_ name: String) {
        playing?.stop()
        playing = files.first { $0.lastPathComponent == name }.flatMap { NSSound(contentsOf: $0, byReference: true) }
        if let playing { playing.play() } else { NSSound.beep() }
    }
}
