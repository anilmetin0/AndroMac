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
            if try await !center.requestAuthorization(options: [.alert, .sound, .badge]) {
                NSLog("AndroMac: notification permission was not granted")
            }
        } catch { NSLog("AndroMac: notification permission error — %@", error.localizedDescription) }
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
        let silent = msg["silent"] as? Bool == true
        let call = msg["call"] as? Bool == true
        // The TITLE_ONLY tier: the content never left the phone, and we do not invent it here either.
        let redacted = msg["redacted"] as? Bool ?? false

        // Every reconnect (and so every wake of the Mac) replays the phone's current
        // notifications, silently. One this Mac already shows, unchanged, is skipped before the
        // icon copy, the Notification Center request and the history rewrite.
        // A replay that brings a picture is new, however: the phone sends one only when it changed.
        let history = NotificationHistory.shared
        let historyID = Self.identifier(id, peer: peer)
        let actions = redacted ? [] : NotificationAction.parse(msg["actions"])
        history.prune()
        history.markActive(historyID)
        if silent, image == nil, history.contains(id: historyID, title: title, text: text, actions: actions) { return }
        if silent, history.wasCleared(id: historyID, title: title, text: text) { return }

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
                .init(id: id, app: app, pkg: pkg, title: title, text: text, date: Date(), image: imageName, peer: peer, actions: actions),
                silent: silent
            )
        }

        guard banner else { return }
        // Shown as a call already, with Answer and Decline.
        if call, !redacted, BluetoothCalls.shared.named(title, by: pkg, on: peer) { return }
        // Muted or delivered quietly on this Mac: into the list, no banner, no sound.
        let summary = redacted ? "" : title + "\n" + text
        let code = redacted ? nil : VerificationCode.find(title: title, text: text)
        let quiet = Snooze.active || AppModes.shared.isQuiet(pkg) || DoNotDisturb.shared.isQuiet(peer) || NotificationDelivery.quietWhileInUse(
            enabled: Store.shared.quietWhileInUse,
            phoneInUse: msg["phoneInUse"] as? Bool,
            call: call, hasCode: code != nil
        )

        let content = UNMutableNotificationContent()
        let privateBanner = UserDefaults.standard.bool(forKey: "appNameOnly")
        // The app's name once: as the title when there is none of its own, else as the subtitle
        // (e-Devlet's title is "e-Devlet", and it showed twice).
        content.title = privateBanner || redacted || title.isEmpty ? app : title
        content.subtitle = content.title.caseInsensitiveCompare(app) == .orderedSame ? "" : app
        // Stacked per phone app in Notification Center, as the panel stacks them, not all under AndroMac.
        content.threadIdentifier = "\(peer)/\(pkg.isEmpty ? app : pkg)"
        content.body = privateBanner ? "" : redacted ? String(localized: "Content hidden") : text
        content.sound = (mode == "silent" || silent || quiet || !Store.shared.notificationSound) ? nil : AlertSound.chosen
        // `silent` is needed at presentation time too: willPresent is the only place that suppresses the banner.
        content.userInfo = ["id": id, "pkg": pkg, "silent": silent || quiet, "peer": peer, "hasActions": !actions.isEmpty]
        if silent || quiet { content.interruptionLevel = .passive }
        // A web address in the text gets an Open link button; never on a redacted notification.
        let link = privateBanner || redacted ? nil : WebLink.find(in: summary)
        if let link { content.userInfo["link"] = link.absoluteString }
        // A one-time code gets Copy code, the same code the panel row offers.
        if let code, !privateBanner { content.userInfo["code"] = code }

        // As a click on an iPhone's notification opens its app in iPhone Mirroring.
        let window = !pkg.isEmpty && AppState.shared.devices.contains { $0.id == peer && $0.caps.contains("apps") }
        content.userInfo["app"] = app
        if call { content.userInfo["call"] = true }

        // A category is ALWAYS registered: even with no actions we still offer "Mute".
        content.categoryIdentifier = registerCategory(
            for: privateBanner ? [] : actions, link: link != nil, code: !privateBanner && code != nil, window: window,
            // A call shows all of its buttons: the first alone is Decline.
            direct: !Store.shared.bannerMenu && !call
        )

        // Where macOS lets this build put the phone app's icon in place of AndroMac's, the picture
        // has the right side for itself; elsewhere the icon goes there when there is no picture.
        let sender = Self.showsSender ? iconURL.flatMap { try? Data(contentsOf: $0) } : nil
        // Attach the picture or avatar if there is one, the app icon otherwise. The temporary copy
        // is handed to UserNotifications and deleted after `add` completes (or right away if the
        // attachment cannot be built) — otherwise every notification would leave a file in /tmp.
        // The picture is decrypted into that temporary file only; UserNotifications needs a file.
        var temporaryFile: URL?
        let pictureData = privateBanner || redacted ? nil : image?.data ?? history.imageData(named: imageName)
        let pictureExtension = image?.fileExtension ?? imageName.map { ($0 as NSString).pathExtension }
        let picture = pictureData.flatMap { data in
            pictureExtension.flatMap { Self.temporaryFile(data, extension: $0) }
        }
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
        center.add(UNNotificationRequest(identifier: historyID, content: shown, trigger: nil)) { error in
            if let error { NSLog("AndroMac: could not present the notification — %@", error.localizedDescription) }
            if let iconToRemove { try? FileManager.default.removeItem(at: iconToRemove) }
        }
    }

    /// Communication notifications need an entitlement that only a build with a provisioning
    /// profile carries (build.sh).
    private static let showsSender: Bool = {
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
            if let error { NSLog("AndroMac: %@", error.localizedDescription) }
        }
    }

    /// The identifier carries the device, so successive warnings from ONE phone replace each other
    /// while two phones can each have their own — a shared identifier would let the second phone's
    /// warning quietly overwrite the first one's.
    func showLowBattery(level: Int, phone: String, peer: String) {
        let content = UNMutableNotificationContent()
        content.title = AppState.displayName(phone).map { String(localized: "\($0)'s battery is low") }
            ?? String(localized: "Your phone's battery is low")
        content.body = String(localized: "\(level)% — plug in the charger")
        content.sound = .default
        center.add(
            UNNotificationRequest(
                identifier: "andromac.lowbattery.\(peer)", content: content, trigger: nil
            )
        ) { error in
            if let error { NSLog("AndroMac: could not present the battery warning — %@", error.localizedDescription) }
        }
    }

    /// Dismissed on the phone — remove it on the Mac too.
    func remove(_ id: String, from peer: String) {
        let identifier = Self.identifier(id, peer: peer)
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

    /// A UNNotificationCategory has to be registered in advance. Since the action list differs per
    /// app, we use an identifier derived from its signature and register it on demand.
    ///
    /// macOS shows a single action as a button under the pointer and gathers several under Options.
    /// With `direct` the banner gets the one it is most likely wanted for, as Messages has Reply:
    /// the code, the answer, or the first that deletes nothing. A click on the banner opens the
    /// notification with all of them.
    private func registerCategory(for actions: [NotificationAction], link: Bool, code: Bool, window: Bool, direct: Bool) -> String {
        let single = direct && (code || NotificationAction.oneClick(actions) != nil)
        // The language and the build too: a category outlives the launch that registered it.
        let signature = ([Bundle.main.preferredLocalizations.first ?? "", String(UpdateCheck.currentBuild)] + (single ? ["one"] : [])
            + actions.map { ($0.reply ? "r" : $0.deletes ? "d" : "n") + "\($0.index):" + $0.title }
            + (code ? ["code"] : []) + (link ? ["link"] : []) + (window ? ["window"] : []) + ["mute", "mute.hour"])
            .joined(separator: "|")
        let id = "am." + SHA256.hash(data: Data(signature.utf8))
            .prefix(8).lowercaseHex
        if categories[id] != nil { return id }
        // One category per distinct action list, so the set is bounded: past 64 it starts over.
        // A notification still on screen with a dropped category loses only its buttons.
        if categories.count >= 64 { categories.removeAll() }

        var unActions: [UNNotificationAction] = code
            // Neither brings AndroMac forward: the field being filled keeps the keyboard.
            ? [UNNotificationAction(identifier: Self.fillIdentifier, title: String(localized: "Fill code"), options: []),
               UNNotificationAction(identifier: Self.codeIdentifier, title: String(localized: "Copy code"), options: [])]
            : []
        unActions += actions.map { a in
            a.reply
                ? UNTextInputNotificationAction(
                    identifier: "a\(a.index)", title: a.title, options: [],
                    textInputButtonTitle: String(localized: "Send"), textInputPlaceholder: "")
                : UNNotificationAction(identifier: "a\(a.index)", title: a.title, options: a.deletes ? [.destructive] : [])
        }
        if link {
            unActions.append(UNNotificationAction(identifier: Self.linkIdentifier,
                                                  title: String(localized: "Open link"), options: []))
        }
        if window {
            unActions.append(UNNotificationAction(identifier: Self.windowIdentifier,
                                                  title: String(localized: "Open in a Window"), options: []))
        }
        // Muting straight from the notification, as Notification Center offers it.
        unActions.append(
            UNNotificationAction(identifier: Self.muteHourIdentifier,
                                 title: String(localized: "Mute for 1 Hour"), options: [])
        )
        unActions.append(
            UNNotificationAction(identifier: Self.muteIdentifier,
                                 title: String(localized: "Turn Off Notifications"),
                                 options: [.destructive])
        )
        categories[id] = UNNotificationCategory(
            // Sorted for this: the code's own button, else the phone's first.
            identifier: id, actions: single ? Array(unActions.prefix(1)) : unActions, intentIdentifiers: [],
            options: []
        )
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
        let silent = notification.request.content.userInfo["silent"] as? Bool == true
        return silent || Snooze.active ? [.list] : [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        await MainActor.run { Self.lastClick = Date() }
        let id = userInfo["id"] as? String ?? ""
        let pkg = userInfo["pkg"] as? String ?? ""
        let peer = userInfo["peer"] as? String ?? ""

        if let token = userInfo["callToken"] as? String {
            await BluetoothCalls.shared.notificationAction(response.actionIdentifier, token: token)
            return
        }

        // "AndroMac was updated" (UpdateCheck): a click shows what is new in it.
        if userInfo["updated"] as? Bool == true {
            if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
                await MainActor.run {
                    if let news = UpdateCheck.news { UpdateWindow.show(news, installed: true) }
                    else { AppState.shared.showMainWindow(.setting(.updates)) }
                }
            }
            return
        }

        // "AndroMac … is available" (UpdateCheck): a click opens the update window.
        if userInfo["updateAvailable"] as? Bool == true {
            if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
                await MainActor.run {
                    if let release = UpdateCheck.shared.available { UpdateWindow.show(release) }
                    else { AppState.shared.showMainWindow(.setting(.updates)) }
                }
            }
            return
        }

        // "File received" (FileTransfer): a click reveals the file in Finder, it is never opened.
        // "file" is a banner posted before files were batched.
        if let paths = userInfo["files"] as? [String] ?? (userInfo["file"] as? String).map({ [$0] }) {
            if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
                await MainActor.run {
                    NSWorkspace.shared.activateFileViewerSelecting(paths.map { URL(fileURLWithPath: $0) })
                }
            }
            return
        }

        switch response.actionIdentifier {
        case Self.codeIdentifier:
            // Onto the Mac clipboard only: restore keeps it from going back to the phone and out of
            // the clipboard history.
            guard let code = userInfo["code"] as? String, !code.isEmpty else { return }
            await ClipboardWatcher.shared.restore(code)

        case Self.fillIdentifier:
            guard let code = userInfo["code"] as? String, !code.isEmpty else { return }
            // Not awaited: the banner leaves only once this method has returned.
            Task { @MainActor in await CodeTyper.fill(code) }

        case Self.linkIdentifier:
            // Checked again here: userInfo comes back from the system, and only the web is opened.
            guard let string = userInfo["link"] as? String, let url = URL(string: string), WebLink.isWeb(url) else { return }
            await MainActor.run { _ = NSWorkspace.shared.open(url) }

        case Self.windowIdentifier:
            let label = userInfo["app"] as? String ?? pkg
            await MainActor.run {
                guard let app = PhoneApp(pkg: pkg, label: label),
                      let phone = AppState.shared.devices.first(where: { $0.id == peer }) else { return }
                PhoneApps.open(app, on: phone)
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
            var msg: [String: Any] = ["t": "notification_action", "id": id, "action": index]
            let typed = (response as? UNTextInputNotificationResponse)?.userText
            if let typed { msg["reply"] = typed }
            guard await !Server.shared.send(msg, to: peer) else { return }
            // The phone is away: the banner comes back with what was typed, and its Reply works again.
            let request = response.notification.request
            let again = request.content.mutableCopy() as! UNMutableNotificationContent
            again.subtitle = String(localized: "Could not send the action. Reconnect your phone and try again.")
            if let typed { again.body = "“\(typed)”\n" + again.body }
            again.attachments = []
            again.userInfo["silent"] = false
            do { try await center.add(UNNotificationRequest(identifier: request.identifier, content: again, trigger: nil)) }
            catch { NSLog("AndroMac: %@", error.localizedDescription) }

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

    static var chosen: UNNotificationSound {
        let name = Store.shared.alertSound
        return name.isEmpty ? .default : UNNotificationSound(named: .init(name))
    }

    private static var playing: NSSound?

    static func preview(_ name: String) {
        playing?.stop()
        playing = files.first { $0.lastPathComponent == name }.flatMap { NSSound(contentsOf: $0, byReference: true) }
        if let playing { playing.play() } else { NSSound.beep() }
    }
}
