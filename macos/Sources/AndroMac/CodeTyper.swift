// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit

/// Types a one-time code from a notification into the field the user is in. Whatever stops it, the
/// code is on the clipboard instead, so the click is never lost.
@MainActor
enum CodeTyper {
    /// The panel closes first: until then the keyboard belongs to it.
    static func fillFromPanel(_ code: String) {
        NotificationCenter.default.post(name: AppState.closePanel, object: nil)
        Task { await fill(code) }
    }

    static func fill(_ code: String) async {
        guard VerificationCode.canType(code), CGPreflightPostEventAccess() else {
            await ClipboardWatcher.shared.restore(code)
            MacControl.shared.askForAccess()
            return
        }
        // The click arrives while the banner or the panel is still up, and keys sent then get lost. Wait
        // for it to leave, then type into the app the user was in, and only if that has not changed.
        // From the panel that app may come to the front only now.
        let before = NSWorkspace.shared.frontmostApplication
        try? await Task.sleep(for: .milliseconds(400))
        guard let app = NSWorkspace.shared.frontmostApplication, before == .current || app == before,
              canTypeInto(app) else {
            await ClipboardWatcher.shared.restore(code)
            return
        }
        // Its own source and no flags: a ⌘ still held on the keyboard would make shortcuts of the keys.
        let source = CGEventSource(stateID: .privateState)
        for character in code {
            // Pages with a box for each digit move on to the next one between two keys, and lose what
            // comes sooner. They also tell a digit by its key, not only by its text.
            guard NSWorkspace.shared.frontmostApplication == app else {
                await ClipboardWatcher.shared.restore(code)
                return
            }
            let units = Array(String(character).utf16)
            for down in [true, false] {
                let key = CGEvent(keyboardEventSource: source, virtualKey: digitKeys[character] ?? 0, keyDown: down)
                key?.flags = []
                key?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
                key?.postToPid(app.processIdentifier)
            }
            try? await Task.sleep(for: .milliseconds(40))
        }
    }

    private static func canTypeInto(_ app: NSRunningApplication) -> Bool {
        app != .current && !app.isTerminated && app.bundleIdentifier != "com.apple.notificationcenterui"
    }

    /// The digit row's key codes, the same on every Mac keyboard.
    private static let digitKeys: [Character: CGKeyCode] = [
        "1": 18, "2": 19, "3": 20, "4": 21, "5": 23, "6": 22, "7": 26, "8": 28, "9": 25, "0": 29,
    ]
}
