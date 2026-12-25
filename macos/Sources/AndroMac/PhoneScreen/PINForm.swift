// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

/// Takes the phone's PIN, password or pattern and saves it: in Settings, and in a window of its own (`PINWindow`).
struct PINForm: View {
    let phone: String
    let name: String
    let cancel: LocalizedStringKey
    /// What the phone is locked with, where that is known.
    @State var pattern = false
    /// The PIN once it is saved, nil when the user does not want to.
    let done: (String?) -> Void
    @State private var secret = ""
    @State private var failed = false
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.medium) {
            Text("Screen lock of \(name)").font(.headline)
            Text("AndroMac enters it after Touch ID each time you open the phone’s screen here. It is kept in this Mac’s keychain and is sent only to this phone. Anyone who knows this Mac’s password can then open the phone from here.")
                .font(Theme.Font.label).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Picker("Screen lock", selection: $pattern) {
                Text("PIN or password").tag(false)
                Text("Pattern").tag(true)
            }
            .pickerStyle(.segmented).labelsHidden()
            .onChange(of: pattern) { _, _ in (secret, failed) = ("", false) }
            if pattern {
                PatternPad(secret: $secret).frame(maxWidth: .infinity)
            } else {
                SecureField("PIN or password", text: $secret).textFieldStyle(.roundedBorder).focused($typing).onSubmit(save)
            }
            if failed { Text("It could not be saved. A PIN has at least 4 digits, a pattern at least 4 dots, and this Mac needs a password of its own.").font(Theme.Font.label).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button(cancel, role: .cancel) { done(nil) }.keyboardShortcut(.cancelAction)
                Button("Save", action: save).keyboardShortcut(.defaultAction).disabled(secret.isEmpty)
            }
        }
        .padding(Theme.Space.large)
        .frame(width: 380)
        .onAppear { typing = !pattern }
    }

    private func save() {
        guard Scrcpy.unlockScript(secret) != nil, PhonePIN.save(secret, for: phone) else { failed = true; return }
        done(secret)
    }
}

/// The nine dots of Android's lock screen, to draw the pattern on.
private struct PatternPad: View {
    @Binding var secret: String
    @State private var dots: [Int] = []
    @State private var finger: CGPoint?
    private static let side: CGFloat = 180

    var body: some View {
        Canvas { context, _ in
            var line = Path()
            line.addLines(dots.map(Self.center) + [finger].compactMap { $0 })
            context.stroke(line, with: .color(.accentColor.opacity(0.5)), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            for dot in 1...9 {
                let on = dots.contains(dot), center = Self.center(dot), radius: CGFloat = on ? 9 : 6
                context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)),
                             with: on ? .color(.accentColor) : .color(.secondary))
            }
        }
        .frame(width: Self.side, height: Self.side)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { drag in
                if finger == nil { dots = [] }
                finger = drag.location
                if let dot = (1...9).first(where: { hypot(Self.center($0).x - drag.location.x, Self.center($0).y - drag.location.y) < Self.side / 9 }) {
                    dots = Scrcpy.extend(dots, to: dot)
                }
            }
            .onEnded { _ in
                finger = nil
                keep()
            })
        // Without a pointer the dots are pressed one after another.
        .accessibilityChildren {
            ForEach(1...9, id: \.self) { dot in
                Button("Dot \(dot)") {
                    dots = Scrcpy.extend(dots, to: dot)
                    keep()
                }
                .accessibilityAddTraits(dots.contains(dot) ? .isSelected : [])
            }
        }
    }

    private func keep() {
        secret = dots.count < 4 ? "" : Scrcpy.patternMark + dots.map(String.init).joined()
    }

    private static func center(_ dot: Int) -> CGPoint {
        CGPoint(x: side * CGFloat(2 * ((dot - 1) % 3) + 1) / 6, y: side * CGFloat(2 * ((dot - 1) / 3) + 1) / 6)
    }
}

/// Asks for the PIN or the pattern when the screen of a locked phone opens here for the first time: its lock screen
/// was all there was to see, and nothing told that AndroMac can open it.
@MainActor
final class PINWindow: NSWindowController, NSWindowDelegate {
    private var answer: CheckedContinuation<String?, Never>?

    static func ask(for phone: String, name: String, pattern: Bool) async -> String? {
        let controller = PINWindow()
        return await withCheckedContinuation { controller.show(phone, name, pattern, $0) }
    }

    private func show(_ phone: String, _ name: String, _ pattern: Bool, _ answer: CheckedContinuation<String?, Never>) {
        self.answer = answer
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = String(localized: "Unlock the phone from here")
        window.isReleasedWhenClosed = false
        window.delegate = self
        self.window = window
        // The form holds this controller until the window closes.
        let host = NSHostingController(rootView: PINForm(phone: phone, name: name, cancel: "Not Now", pattern: pattern) { self.finish($0) }.themed())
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
