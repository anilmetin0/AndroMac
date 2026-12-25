// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

/// The highlights of a big release. Somebody who updates sees them once, the first time they open AndroMac
/// afterwards; Settings → General brings them back. A new installation has the welcome window instead.
@MainActor
enum WhatsNewWindow {

    /// The release the highlights below are about. Raise it together with them.
    static let version = "2.0"
    private static var window: NSWindow?

    /// At launch, before the welcome window decides about itself.
    static func skipOnNewInstallation() {
        if !Store.shared.onboardingDone, !Store.shared.isPaired { Store.shared.whatsNewSeen = version }
    }

    static var isDue: Bool { Store.shared.whatsNewSeen != version && !DemoMode.isOn }

    /// From the panel or the window as it opens, which first has to finish doing so.
    static func showIfDue() {
        if isDue { DispatchQueue.main.async { if isDue { show() } } }
    }

    static func show() {
        Store.shared.whatsNewSeen = version
        NotificationCenter.default.post(name: AppState.closePanel, object: nil)
        window?.close()
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = String(localized: "What’s new in AndroMac")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        let host = NSHostingController(rootView: WhatsNewView { close() }.themed())
        window.contentViewController = host
        window.setContentSize(host.view.fittingSize)
        window.center()
        self.window = window
        AppState.bringForward(window)
    }

    private static func close() {
        window?.close()
        window = nil
    }
}

struct WhatsNewView: View {

    let dismiss: @MainActor () -> Void

    var body: some View {
        VStack(spacing: Theme.Space.xxlarge) {
            VStack(spacing: Theme.Space.medium) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 72, height: 72).accessibilityHidden(true)
                Text("What’s new in AndroMac \(WhatsNewWindow.version)").font(Theme.Font.pageTitle)
            }
            VStack(alignment: .leading, spacing: Theme.Space.large) {
                FeatureRow("macwindow.on.rectangle", .indigo, "Phone apps in windows", "Open several side by side. The phone's own screen stays free.")
                FeatureRow("timer", .orange, "Live Activities", "Timers, routes, deliveries and music appear in the menu bar by themselves")
                FeatureRow("phone.fill", .green, "Calls", "Answer or decline on the Mac over Wi-Fi, and talk through it over Bluetooth")
                FeatureRow("cursorarrow.motionlines", .blue, "The phone as a remote", "A trackpad and keyboard for your Mac, once you allow it")
                FeatureRow("globe", .purple, "Away from home", "Reach your Mac from other networks. Off until you turn it on.")
            }
            .frame(maxWidth: 380)
            Link(destination: Release.repositoryURL) {
                Label("Like AndroMac? Star it on GitHub", systemImage: "star")
            }
            .font(Theme.Font.body)
            HStack(spacing: Theme.Space.medium) {
                Button("See all changes") {
                    dismiss()
                    if let news = UpdateCheck.news { UpdateWindow.show(news, installed: true) } else { NSWorkspace.shared.open(Release.changelogURL(language: Bundle.main.preferredLocalizations.first ?? "en")) }
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Button("Continue") { dismiss() }
                    .prominentAction()
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.regular)
        }
        .padding([.horizontal, .bottom], Theme.Space.large)
        .padding(.top, Theme.Space.xxlarge)
        .frame(width: 480)
    }
}

/// One line of what the app does, as the system's own welcome sheets list it.
struct FeatureRow: View {

    private let symbol: String
    private let tint: Color
    private let title: LocalizedStringKey
    private let text: LocalizedStringKey

    init(_ symbol: String, _ tint: Color, _ title: LocalizedStringKey, _ text: LocalizedStringKey) {
        (self.symbol, self.tint, self.title, self.text) = (symbol, tint, title, text)
    }

    var body: some View {
        HStack(spacing: Theme.Space.medium) {
            AppIconSquare(systemImage: symbol, tint: tint, size: 36)
            VStack(alignment: .leading, spacing: Theme.Space.hair) {
                Text(title).font(Theme.Font.heading)
                Text(text).font(Theme.Font.body).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
