// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import UserNotifications

/// Types a one-time code from a notification into the field the user is in. Whatever stops it, the
/// code is on the clipboard instead, so the click is never lost.
@MainActor
enum CodeTyper {
    /// The app the user was last in, AndroMac aside: with AndroMac's own window in front, the field
    /// waiting for the code is there.
    private static var lastApp: NSRunningApplication?

    static func followApps() {
        NSLog("AndroMac: typing is %@", MacControl.allowed ? "allowed" : "not allowed")
        remember()
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { _ in MainActor.assumeIsolated { remember() } }
    }

    private static func remember() {
        guard let app = NSWorkspace.shared.frontmostApplication, app != .current,
              app.bundleIdentifier != "com.apple.notificationcenterui" else { return }
        lastApp = app
    }

    /// The panel closes first: until then the keyboard belongs to it.
    static func fillFromPanel(_ code: String) {
        NotificationCenter.default.post(name: AppState.closePanel, object: nil)
        Task { await fill(code) }
    }

    static func fill(_ code: String) async {
        guard VerificationCode.canType(code) else { return await copy(code, because: "it is not one to type") }
        guard MacControl.allowed else {
            await copy(code, because: "typing is not allowed", tell: false)
            return AppState.outsideTask { explainAccess() }
        }
        guard let app = lastApp, !app.isTerminated else { return await copy(code, because: "no app was in use") }
        // The click arrives while the banner or the panel is still up, and keys sent then get lost.
        try? await Task.sleep(for: .milliseconds(400))
        if NSWorkspace.shared.frontmostApplication == .current {
            NSApp.yieldActivation(to: app)
            app.activate(from: .current)
            for _ in 0..<20 where NSWorkspace.shared.frontmostApplication != app { try? await Task.sleep(for: .milliseconds(50)) }
            // Its window takes the keyboard a moment after the app comes forward.
            try? await Task.sleep(for: .milliseconds(150))
        }
        // Its own source and no flags: a ⌘ still held on the keyboard would make shortcuts of the keys.
        let source = CGEventSource(stateID: .privateState)
        // All of it as one key press. Only pages with a box for each digit get one after another: they move
        // on to the next box between two keys and lose what comes sooner.
        let presses = takesWholeCode(app) ? [code] : code.map(String.init)
        for press in presses {
            guard NSWorkspace.shared.frontmostApplication == app else { return await copy(code, because: "another app came forward") }
            let units = Array(press.utf16)
            for down in [true, false] {
                // Pages also tell a digit by its key, not only by its text.
                let key = CGEvent(keyboardEventSource: source, virtualKey: press.first.flatMap { digitKeys[$0] } ?? 0, keyDown: down)
                key?.flags = []
                key?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
                key?.postToPid(app.processIdentifier)
            }
            if presses.count > 1 { try? await Task.sleep(for: .milliseconds(40)) }
        }
    }

    /// Whether the field in use is wider than a box for one digit. One that cannot be told counts as a box.
    private static func takesWholeCode(_ app: NSRunningApplication) -> Bool {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.3)
        func value(_ name: String, of element: AXUIElement) -> CFTypeRef? {
            var found: CFTypeRef?
            return AXUIElementCopyAttributeValue(element, name as CFString, &found) == .success ? found : nil
        }
        guard let focused = value(kAXFocusedUIElementAttribute, of: element), CFGetTypeID(focused) == AXUIElementGetTypeID() else { return false }
        let field = focused as! AXUIElement
        guard let role = value(kAXRoleAttribute, of: field) as? String, [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role),
              let measured = value(kAXSizeAttribute, of: field), CFGetTypeID(measured) == AXValueGetTypeID() else { return false }
        var size = CGSize.zero
        guard AXValueGetValue(measured as! AXValue, .cgSize, &size) else { return false }
        return size.width > max(100, size.height * 1.8)
    }

    /// The reason, never the code, goes to the log.
    private static func copy(_ code: String, because reason: String, tell: Bool = true) async {
        NSLog("AndroMac: Fill code copied the code instead: %@", reason)
        await ClipboardWatcher.shared.restore(code)
        guard tell else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "The code is on the clipboard")
        content.body = String(localized: "Press ⌘V to paste it")
        try? await UNUserNotificationCenter.current().add(.init(identifier: "andromac.code-copied", content: content, trigger: nil))
    }

    /// macOS shows its own prompt once at most, and since 27.3 none that leads to the switch.
    private static func explainAccess() {
        let alert = NSAlert()
        alert.messageText = String(localized: "AndroMac is not allowed to type yet")
        alert.informativeText = String(localized: "The code is on the clipboard: press ⌘V to paste it. To have codes typed for you, allow AndroMac to control this Mac.")
        alert.addButton(withTitle: String(localized: "Allow…"))
        alert.addButton(withTitle: String(localized: "Not Now")).keyEquivalent = "\u{1b}"       // AppKit gives Escape to Cancel alone
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        MacControl.shared.allow()
    }

    /// The digit row's key codes, the same on every Mac keyboard.
    private static let digitKeys: [Character: CGKeyCode] = [
        "1": 18, "2": 19, "3": 20, "4": 21, "5": 23, "6": 22, "7": 26, "8": 28, "9": 25, "0": 29,
    ]
}
