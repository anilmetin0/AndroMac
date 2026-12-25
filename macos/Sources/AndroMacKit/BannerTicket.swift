// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// The answer to a helper's notification comes back as a link, which any program can open. The ticket
/// in it is sealed with this Mac's own key, so only an answer to a notification AndroMac has shown counts.
public enum BannerTicket {
    /// The buttons the notification had, by id and kind. The histories are sealed with the same key and have no such list.
    private static let buttonsKey = "buttons"
    /// A click on the notification itself.
    public static let open = "open"

    public static func seal(_ info: [String: Any], buttons: [AppBanner.Button], key: HistoryKey) -> String? {
        var ticket = info
        ticket[buttonsKey] = Dictionary(buttons.map { ($0.id, $0.kind.rawValue) }, uniquingKeysWith: { first, _ in first })
        guard JSONSerialization.isValidJSONObject(ticket), let plain = try? JSONSerialization.data(withJSONObject: ticket) else { return nil }
        return SealedFile.seal(plain, key: key)?.base64EncodedString()
    }

    /// nil too for a button the notification did not have, or a text from one that takes none.
    public static func open(_ ticket: String, action: String, typed: Bool, key: HistoryKey) -> [String: Any]? {
        guard let data = Data(base64Encoded: ticket), let plain = SealedFile.openSealed(data, key: key),
              let info = try? JSONSerialization.jsonObject(with: plain) as? [String: Any],
              let buttons = info[buttonsKey] as? [String: String],
              action == open ? !typed : buttons[action].map({ !typed || $0 == AppBanner.Button.Kind.reply.rawValue }) == true
        else { return nil }
        return info
    }
}
