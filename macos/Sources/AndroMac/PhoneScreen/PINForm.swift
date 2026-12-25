// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

/// Takes the phone's PIN and saves it: in Settings, and in a window of its own (`PINWindow`).
struct PINForm: View {
    let phone: String
    let name: String
    let cancel: LocalizedStringKey
    /// The PIN once it is saved, nil when the user does not want to.
    let done: (String?) -> Void
    @State private var secret = ""
    @State private var failed = false
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.medium) {
            Text("PIN or password of \(name)").font(.headline)
            Text("AndroMac enters it after Touch ID each time you open the phone’s screen here. It is kept in this Mac’s keychain and is sent only to this phone. Anyone who knows this Mac’s password can then open the phone from here.")
                .font(Theme.Font.label).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            SecureField("PIN or password", text: $secret).textFieldStyle(.roundedBorder).focused($typing).onSubmit(save)
            if failed { Text("It could not be saved. A PIN has at least 4 digits, and this Mac needs a password of its own.").font(Theme.Font.label).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button(cancel, role: .cancel) { done(nil) }.keyboardShortcut(.cancelAction)
                Button("Save", action: save).keyboardShortcut(.defaultAction).disabled(secret.isEmpty)
            }
        }
        .padding(Theme.Space.large)
        .frame(width: 380)
        .onAppear { typing = true }
    }

    private func save() {
        guard Scrcpy.unlockScript(secret) != nil, PhonePIN.save(secret, for: phone) else { failed = true; return }
        done(secret)
    }
}

/// Asks for the PIN when the screen of a locked phone opens here for the first time: its lock screen
/// was all there was to see, and nothing told that AndroMac can open it.
@MainActor
final class PINWindow: NSWindowController, NSWindowDelegate {
    private var answer: CheckedContinuation<String?, Never>?

    static func ask(for phone: String, name: String) async -> String? {
        let controller = PINWindow()
        return await withCheckedContinuation { controller.show(phone, name, $0) }
    }

    private func show(_ phone: String, _ name: String, _ answer: CheckedContinuation<String?, Never>) {
        self.answer = answer
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = String(localized: "Unlock the phone from here")
        window.isReleasedWhenClosed = false
        window.delegate = self
        self.window = window
        // The form holds this controller until the window closes.
        let host = NSHostingController(rootView: PINForm(phone: phone, name: name, cancel: "Not Now") { self.finish($0) }.themed())
        window.contentViewController = host
        window.setContentSize(host.view.fittingSize)
        window.center()
        AppState.bringForward(window)
    }

    private func finish(_ secret: String?) {
        answer?.resume(returning: secret)
        answer = nil
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        answer?.resume(returning: nil)
        answer = nil
        window?.contentViewController = nil
        window = nil      // and with it the form, which has the typed PIN
    }
}
