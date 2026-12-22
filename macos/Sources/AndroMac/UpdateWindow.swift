// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

/// The update offer: what changed in the release, then Install now, Later or Skip this version.
/// Its own window rather than an alert, because the notes need room to be read.
@MainActor
enum UpdateWindow {

    private static var window: NSWindow?

    @discardableResult
    static func show(_ release: Release) -> NSWindow {
        NotificationCenter.default.post(name: AppState.closePanel, object: nil)
        close()
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        // The title names the window in Mission Control and the Window menu; the view shows it.
        window.title = "AndroMac " + release.displayName
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        let host = NSHostingController(rootView: UpdateView(release: release) { close() }.themed())
        window.contentViewController = host
        // Sized from the view now: left to the hosting controller, the window sometimes came up
        // zero points wide.
        window.setContentSize(host.view.fittingSize)
        window.center()
        self.window = window
        AppState.bringForward(window)
        return window
    }

    static func close() {
        window?.close()
        window = nil
    }

    static var demoRelease: Release {
        let body = """
        ### New

        - **Settings** has its own window, with every section in the sidebar.
        - The clipboard history keeps the last 20 items, and one click copies an item back.
        - The phone's name shows while it connects.
        - Pictures in notifications, sealed on disk like the histories.
        - Updates show what changed and install themselves.

        - **Mac:** Reset AndroMac in Settings → General (0fd351c)
        - **Android:** Material 3 look with wallpaper colours (a67af19)

        ### Fixed

        - **Mac:** Run one copy at a time (1e8edd0)
        - **Mac:** Clearing a history no longer crashes (5c0ffee)

        **Install:** see the README. <!-- Build 354 · commit fd7d47a · version 1.12.0 -->
        """
        let base = "https://github.com/\(Release.repo)/releases/download/nightly/"
        let assets = ["AndroMac-nightly-macOS-arm64.dmg", "SHA256SUMS.txt"].map {
            Release.Asset(name: $0, url: URL(string: base + $0)!, size: 0)
        }
        return Release(version: AppVersion(1, 12, 0), commit: "fd7d47a", url: Release.latestURL,
                       assets: assets, build: 354, prerelease: true, body: body)
    }
}

struct UpdateView: View {

    let release: Release
    let dismiss: @MainActor () -> Void
    @ObservedObject private var updater = Updater.shared
    private let notes: String

    init(release: Release, dismiss: @escaping @MainActor () -> Void) {
        self.release = release
        self.dismiss = dismiss
        notes = release.notes(turkish: Bundle.main.preferredLocalizations.first == "tr")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.large) {
            HStack(spacing: Theme.Space.medium) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 64, height: 64).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Theme.Space.tight) {
                    Text("A new version of AndroMac is available")
                        .font(Theme.Font.pageTitle)
                    let current = release.prerelease && UpdateCheck.currentBuild > 0
                        ? String(UpdateCheck.currentBuild) : UpdateCheck.current.description
                    Text("\(release.displayName) · Currently \(current)")
                        .foregroundStyle(.secondary)
                }
            }

            if !notes.isEmpty {
                ScrollView {
                    ReleaseNotes(markdown: notes)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Theme.Space.medium)
                }
                .frame(height: 252)
                // Clipped too: scrolled notes would otherwise run past the rounded corners.
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
                .contentSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
            }

            // The automatic download may already be under way; Install now then waits for it.
            if case .downloading(let percent) = updater.phase {
                ProgressView(value: Double(percent), total: 100)
                    .accessibilityLabel(Text("Update"))
            }

            if case .failed(let reason) = updater.phase {
                Text(reason)
                    .font(Theme.Font.label)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: Theme.Space.small) {
                QuietButton(String(localized: "Skip this version")) {
                    Store.shared.updateSkipped = release.label
                    Updater.shared.cancelWaiting()
                    dismiss()
                }
                Spacer(minLength: 0)
                Button("Later") { dismiss() }
                    .secondaryAction()
                    .keyboardShortcut(.cancelAction)
                if Updater.canInstall(release) {
                    Button("Install now") {
                        dismiss()
                        Task { await Updater.shared.install(release) }
                    }
                    .prominentAction()
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button("Open the release page") {
                        dismiss()
                        NSWorkspace.shared.open(release.url)
                    }
                    .prominentAction()
                    .keyboardShortcut(.defaultAction)
                }
            }
            .controlSize(.regular)
        }
        .padding(Theme.Space.xxlarge)
        .frame(width: 508)
    }
}

/// The release notes, drawn the way the release page draws them, near enough: headings, bullets,
/// and inline Markdown (bold, code, links) in each line.
struct ReleaseNotes: View {

    let markdown: String

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            ForEach(Array(markdown.split(separator: "\n").enumerated()), id: \.offset) { index, line in
                row(String(line), first: index == 0)
            }
        }
        .font(Theme.Font.body)
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func row(_ line: String, first: Bool) -> some View {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("#") {
            Text(Self.inline(String(trimmed.drop { $0 == "#" }).trimmingCharacters(in: .whitespaces)))
                .font(Theme.Font.heading)
                .padding(.top, first ? 0 : Theme.Space.small)
        } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.small) {
                Text(verbatim: "•").foregroundStyle(.secondary)
                Text(Self.inline(String(trimmed.dropFirst(2))))
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text(Self.inline(trimmed)).fixedSize(horizontal: false, vertical: true)
        }
    }

    private static func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}
