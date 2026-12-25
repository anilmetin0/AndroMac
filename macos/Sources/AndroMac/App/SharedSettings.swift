// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import SwiftUI

/// The switches this Mac shares with its phone: moved on one, they move on the other (PROTOCOL §5 `settings`).
@MainActor @Observable
final class SharedSettings {

    static let shared = SharedSettings()

    private var states = Store.shared.sharedSettings

    subscript(setting: SharedSetting) -> Bool { states[setting]?.on ?? setting.byDefault }

    func binding(_ setting: SharedSetting) -> Binding<Bool> {
        Binding(get: { self[setting] }, set: { self.move(setting, to: $0) })
    }

    private func move(_ setting: SharedSetting, to on: Bool) {
        guard let old = states[setting], old.on != on else { return }
        adopt(setting, old.moved(to: on, now: Int64(Date().timeIntervalSince1970 * 1000)))
        Task { await Server.shared.announceSettings() }
    }

    /// What the phone has. Not answered: it applies the same rule to what this Mac sent.
    func merge(_ theirs: [SharedSetting: SettingState]) {
        guard Store.shared.sharesSettings else { return }
        for (setting, state) in theirs {
            guard let mine = states[setting] else { continue }
            let merged = mine.merged(with: state)
            if merged != mine { adopt(setting, merged) }
        }
    }

    private func adopt(_ setting: SharedSetting, _ state: SettingState) {
        let moved = states[setting]?.on != state.on
        states[setting] = state
        Store.shared.set(state, for: setting)
        guard moved else { return }
        switch setting {
        case .notifications, .files, .autoConnect: break  // read at every notification, offer and, on the phone, dial
        case .remote: Task { await Server.shared.applyRemoteAccess() }
        case .clipboard: Task { await ClipboardWatcher.shared.refresh() }
        case .live: LiveActivities.shared.switched()
        // Nothing arrives to replace the last reading, which would stay in the menu bar and the panel.
        case .battery: if !state.on { clear { $0.battery = nil } }
        case .media: if !state.on { clear { $0.controls.media = nil } }
        }
    }

    private func clear(_ change: (inout AppState.DeviceState) -> Void) {
        let app = AppState.shared
        for device in app.devices { app.update(deviceID: device.id, name: device.name, change) }
    }
}
