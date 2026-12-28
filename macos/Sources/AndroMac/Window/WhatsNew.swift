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

    private static let features: [Feature] = {
        var features = [
            Feature(symbol: "timer", tint: .orange, title: "Live Activities", text: "Timers, routes, deliveries and music appear in the menu bar by themselves", scene: .live),
            Feature(symbol: "phone.fill", tint: .green, title: "Calls", text: "Answer or decline on the Mac over Wi-Fi, and start calls over Bluetooth", scene: .call),
            Feature(symbol: "globe", tint: .purple, title: "Away from home", text: "Reach your Mac from other networks. Off until you turn it on.", way: .both),
        ]
#if !APPSTORE
        features.insert(Feature(symbol: "macwindow.on.rectangle", tint: .indigo, title: "Phone apps on this Mac", text: "Use them with your mouse and keyboard, several side by side.", scene: .window), at: 0)
        features.insert(Feature(symbol: "cursorarrow.motionlines", tint: .blue, title: "The phone as a remote", text: "A trackpad and keyboard for your Mac, once you allow it", scene: .pointer), at: 3)
#endif
        return features
    }()

    var body: some View {
        VStack(spacing: Theme.Space.xxlarge) {
            VStack(spacing: Theme.Space.medium) {
                OwnIcon(size: 72)
                Text("What’s new in AndroMac \(WhatsNewWindow.version)").font(Theme.Font.pageTitle)
            }
            FeatureTour(features: Self.features)
            .frame(maxWidth: 396)
            Link(destination: Release.repositoryURL) {
                Label("Like AndroMac? Star it on GitHub", systemImage: "star")
            }
            .font(Theme.Font.body)
            HStack(spacing: Theme.Space.medium) {
                Button("See all changes") {
                    dismiss()
#if !APPSTORE
                    if let news = UpdateCheck.news { UpdateWindow.show(news, installed: true) } else { NSWorkspace.shared.open(Release.changelogURL(language: Bundle.main.preferredLocalizations.first ?? "en")) }
#else
                    NSWorkspace.shared.open(Release.changelogURL(language: Bundle.main.preferredLocalizations.first ?? "en"))
#endif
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
        .onEscape { dismiss() }
    }
}
