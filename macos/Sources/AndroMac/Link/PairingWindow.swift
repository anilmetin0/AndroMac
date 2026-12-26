// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

/// Pairing confirmation (PROTOCOL §3). Its own window rather than an NSAlert: comparing the code is
/// the most critical moment in the app, and it was unreadable in the narrow box of a system alert.
///
/// The window has NO close button: if it closed without a decision, the caller would think the
/// alert was open forever. The two buttons are the only way out.
@MainActor
enum PairingWindow {

    /// The code of the phone's latest attempt, when it has started over since the window opened.
    final class Code: ObservableObject { @Published var newer: String? }
    static let code = Code()

    private static var window: NSWindow?
    /// Whose window is open.
    private(set) static var key: Data?

    static func show(code: String, of key: Data) {
        guard self.key == key else { return }
        self.code.newer = code
    }

    static func show(_ request: AppState.PairingRequest,
                     decide: @MainActor @escaping (Bool) -> Void) {
        close()
        code.newer = nil
        key = request.peerKey
        let window = PromptWindow(
            contentRect: .zero, styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.reject = {
            close()
            decide(false)
        }
        window.title = "AndroMac"
        // Drawn as the system draws its own questions: no bar, the content from edge to edge.
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.level = .floating
        window.isReleasedWhenClosed = false
        let content = NSHostingController(
            rootView: PairingView(request: request) { approved in
                close()
                decide(approved)
            }
            .themed()
        )
        // The hidden bar would still count as 32 points of height.
        content.safeAreaRegions = []
        window.contentViewController = content
        window.setContentSize(content.view.fittingSize)
        window.center()
        self.window = window
        AppState.bringForward(window)
    }

    static func close() {
        window?.close()
        window = nil
        key = nil
    }
}

/// A question that comes up by itself, over whatever is being typed in another app: for its first
/// second Return and Escape are not answers to it.
final class PromptWindow: NSWindow {
    /// Escape, also while no SwiftUI control has the focus.
    var reject: (() -> Void)?
    private let opened = Date()

    override func sendEvent(_ event: NSEvent) {
        let isEscape = event.keyCodeIfDown == 53
        if isEscape || event.keyCodeIfDown == 36 || event.keyCodeIfDown == 76 {
            guard Date().timeIntervalSince(opened) > 1 else { return }
            if isEscape, let reject { return reject() }
        }
        super.sendEvent(event)
    }
}

private extension NSEvent {
    var keyCodeIfDown: UInt16? { type == .keyDown ? keyCode : nil }
}

struct PairingView: View {

    let request: AppState.PairingRequest
    let decide: @MainActor (Bool) -> Void
    @ObservedObject private var code = PairingWindow.code
    /// A queued request opens under the pointer that just answered the one before it, and the
    /// second half of a double click must not approve it.
    @State private var ready = false
    /// Touch ID is being asked for.
    @State private var asking = false

    var body: some View {
        VStack(spacing: Theme.Space.large) {
            devices
            VStack(spacing: Theme.Space.small) {
                title
                    .font(Theme.Font.pageTitle)
                    .accessibilityAddTraits(.isHeader)
                Text(request.isFirstDevice
                     ? "Pair only if the phone shows the same code."
                     : "Pair only if you are adding a phone and the code matches. A reinstalled app arrives as a new phone.")
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)

            digits

            // The fingerprint is the name this device will carry in Settings. Showing it here is
            // what lets the user connect the prompt they approved to the entry they see later.
            // The address tells two phones on the same Wi-Fi apart; the phone shows its own in Settings.
            Group {
                if let address = request.address {
                    Text("Device \(request.fingerprint) · \(address)")
                } else {
                    Text("Device \(request.fingerprint)")
                }
            }
            .font(Theme.Font.label.monospacedDigit())
            .foregroundStyle(.secondary)

            HStack(spacing: Theme.Space.small) {
                // Return always rejects. The window comes up on its own, from a network
                // event, and anyone on the Wi-Fi can cause one with a fresh key every time, even
                // before the first phone is paired. A Return typed into another app must never pin
                // a stranger, so pairing is always a deliberate click, even though Pair is the
                // primary, glass-prominent action.
                Button { decide(false) } label: { Text("Reject").frame(maxWidth: .infinity) }
                    .secondaryAction()
                    .keyboardShortcut(.defaultAction)
                Button { pair() } label: { Text("Pair").frame(maxWidth: .infinity) }
                    .prominentAction()
                    .disabled(!ready || asking)
            }
            .controlSize(.large)
        }
        .font(Theme.Font.body)
        .multilineTextAlignment(.center)
        .padding(Theme.Space.xxlarge)
        .frame(width: Theme.promptWidth)
        // Again when the code changes under a pointer on its way to Pair.
        .task(id: code.newer) {
            ready = false
            guard (try? await Task.sleep(for: .seconds(1))) != nil else { return }
            ready = true
        }
    }

    /// Whoever finds this Mac unlocked could add a phone of their own, and read along from then on.
    private func pair() {
        asking = true
        let approved = sas
        Task {
            let isOwner = await ScreenMirror.authenticated(
                String(localized: "pair a phone with this Mac", comment: "Touch ID prompt: “AndroMac” is trying to …"))
            asking = false
            // The phone may have started over, or gone, while the question was up.
            if isOwner, sas == approved, PairingWindow.key == request.peerKey { decide(true) }
        }
    }

    /// Both branches are literals: Text takes them as LocalizedStringKey, so they are translated.
    private var title: Text {
        guard let name = AppState.displayName(request.peerName) else {
            return Text(request.isFirstDevice ? "Pair with this phone?" : "Another phone wants to pair")
        }
        return request.isFirstDevice ? Text("Pair with \(name)?") : Text("\(name) wants to pair too")
    }

    /// The phone, the line and the Mac, as the phone's own pairing screen draws them.
    private var devices: some View {
        HStack(spacing: Theme.Space.medium) {
            AppIconSquare(systemImage: "smartphone", tint: request.isFirstDevice ? .accentColor : .orange, size: 48)
            HStack(spacing: Theme.Space.tight) {
                ForEach(0..<4, id: \.self) { _ in Circle().fill(.tertiary).frame(width: 4, height: 4) }
            }
            .accessibilityHidden(true)
            AppIconSquare(systemImage: MacShape.current.symbol, tint: .accentColor, size: 48)
        }
    }

    /// The six digits are read as three plus three, on two plates as on the phone: this grouping
    /// speeds up comparing them by eye.
    private var digits: some View {
        HStack(spacing: Theme.Space.small) {
            ForEach(groups, id: \.offset) { group in
                Text(group.element)
                    .font(.system(size: 34, weight: .semibold, design: .rounded).monospacedDigit())
                    .tracking(2)
                    .padding(.vertical, Theme.Space.medium)
                    .frame(width: 112)
                    .contentSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: sas.map(String.init).joined(separator: " ")))
    }

    private var sas: String { code.newer ?? request.sas }

    private var groups: [(offset: Int, element: String)] {
        Array([String(sas.prefix(3)), String(sas.dropFirst(3))].enumerated())
    }
}
