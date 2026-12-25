// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import Combine
import Foundation
import WidgetKit

/// Keeps the desktop widget's data current. Nothing here runs on a timer: it follows the phones'
/// own changes, and only one the widget shows reaches the disk.
@MainActor
enum PhoneWidget {
    private static var watching: AnyCancellable?
    private static var last: PhoneSnapshot?

    static func start() {
        // Only the notarized app carries the widget; a self-signed copy has no app group to share.
        let widget = Bundle.main.builtInPlugInsURL?.appending(path: "AndroMacWidget.appex")
        guard !DemoMode.isOn, let widget, FileManager.default.fileExists(atPath: widget.path) else { return }
        endOldWidget()
        let state = AppState.shared
        watching = state.$devices.map { _ in }.merge(with: state.$pairedDevicesChanged.map { _ in })
            .merge(with: NotificationHistory.shared.$entries.map { _ in }, NotificationHistory.shared.$seen.map { _ in })
            // Published before the change lands, and a connecting phone sends several at once.
            .debounce(for: .seconds(1), scheduler: DispatchQueue.main)
            .sink { MainActor.assumeIsolated { update() } }
    }

    /// After an update macOS keeps the old version's widget process, whose drawings it then refuses
    /// ("Bundle version did not match"): the widget stayed at "Offline" for hours. macOS starts the
    /// new one for the next reload.
    private static func endOldWidget() {
        let end = Process()
        end.executableURL = URL(filePath: "/usr/bin/pkill")
        end.arguments = ["-x", "-U", String(getuid()), "AndroMacWidget"]
        try? end.run()
    }

    /// The widget outlives the app; no phone is connected to one that is not running.
    static func quit() {
        guard watching != nil, var now = last else { return }
        for index in now.phones.indices where now.phones[index].connected {
            now.phones[index].connected = false
            now.phones[index].lastSeen = Date()
            now.phones[index].fullAt = nil
            now.phones[index].level = nil
            now.phones[index].charging = false
        }
        try? now.write()
        WidgetCenter.shared.reloadTimelines(ofKind: PhoneSnapshot.widgetKind)
    }

    private static func update() {
        let live = AppState.shared.devices
        let now = PhoneSnapshot(phones: Store.shared.pairedDevices.map { device in
            let phone = live.first { $0.id == device.id }
            let charging = phone?.battery?.charging ?? false
            let fullAt = charging ? phone?.battery?.minutesLeft.map { minutes in
                PhoneSnapshot.fullAt(minutesLeft: minutes, last: last?.phones.first { $0.id == device.id }?.fullAt)
            } : nil
            return .init(id: device.id, name: DeviceCard.name(device, phone), level: phone?.battery?.level, charging: charging,
                         connected: phone != nil, fullAt: fullAt, lastSeen: phone == nil ? device.lastSeen : nil)
        }, news: NotificationHistory.shared.unseen > 0)
        guard now != last else { return }
        do { try now.write() } catch { return NSLog("AndroMac: the widget's data could not be written: %@", error.localizedDescription) }
        last = now
        WidgetCenter.shared.reloadTimelines(ofKind: PhoneSnapshot.widgetKind)
    }
}
