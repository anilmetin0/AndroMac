// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import LocalAuthentication

/// The PIN or password of a phone's lock screen, for opening its screen here without walking over to
/// it. Only when the user has entered it. macOS keeps it in the data protection keychain and gives it
/// out only after Touch ID or the Mac's password, each time; it never leaves this Mac but for the phone.
enum PhonePIN {
    private static let service = "dev.andromac.phone-pin"

    private static func query(_ deviceID: String?) -> [String: Any] {
        var query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecUseDataProtectionKeychain as String: true]
        if let deviceID { query[kSecAttrAccount as String] = deviceID }
        return query
    }

    /// Nil where this build may not use that keychain (`Store.protectedQuery`): there is no lesser place for it.
    static func isSaved(for deviceID: String) -> Bool? {
        guard !DemoMode.isOn else { return false }
        // Its attributes only: asking for the PIN itself would bring up Touch ID.
        switch SecItemCopyMatching(query(deviceID).merging([kSecReturnAttributes as String: true]) { $1 } as CFDictionary, nil) {
        case errSecSuccess, errSecInteractionNotAllowed: return true
        case errSecMissingEntitlement: return nil
        default: return false
        }
    }

    static func save(_ secret: String, for deviceID: String) -> Bool {
        forget(deviceID)
        // Gone with the Mac's password, and in no backup or other Mac.
        guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .userPresence, nil)
        else { return false }
        let item: [String: Any] = [kSecValueData as String: Data(secret.utf8), kSecAttrAccessControl as String: access]
        return SecItemAdd(query(deviceID).merging(item) { $1 } as CFDictionary, nil) == errSecSuccess
    }

    /// Asks for Touch ID or the Mac's password, unless `context` has just had it. Nil when refused.
    @MainActor static func read(for deviceID: String, context: LAContext) async -> String? {
        nonisolated(unsafe) let context = context   // handed over; the caller waits
        return await Task.detached {
            var out: CFTypeRef?
            let ask: [String: Any] = [kSecReturnData as String: true, kSecUseAuthenticationContext as String: context]
            guard SecItemCopyMatching(query(deviceID).merging(ask) { $1 } as CFDictionary, &out) == errSecSuccess else { return nil }
            return (out as? Data).map { String(decoding: $0, as: UTF8.self) }
        }.value
    }

    /// Nil forgets every phone's.
    static func forget(_ deviceID: String?) {
        guard !DemoMode.isOn else { return }
        SecItemDelete(query(deviceID) as CFDictionary)
    }
}
