// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

/// The update offer: what changed in the release, then Install now, Later or Skip this version.
/// It stays up while the update downloads. After the restart the same window shows what is new.
/// Its own window rather than an alert, because the notes need room to be read.
@MainActor
enum UpdateWindow {

    private static var window: NSWindow?

    /// The red button and ⌘W mean Later.
    private final class Closing: NSObject, NSWindowDelegate {
        func windowShouldClose(_ sender: NSWindow) -> Bool { Updater.shared.postpone(); return true }
    }
    private static let closing = Closing()

    @discardableResult
    static func show(_ release: Release, installed: Bool = false) -> NSWindow {
        NotificationCenter.default.post(name: AppState.closePanel, object: nil)
        close()
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        // The title names the window in Mission Control and the Window menu; the view shows it.
        window.title = "AndroMac " + release.displayName
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        if !installed { window.delegate = closing }
        let host = NSHostingController(rootView: UpdateView(release: release, installed: installed) { close() }.themed())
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
        - Pictures in notifications, sealed on disk like the histories.

        ### Fixed

        - The phone's name shows while it connects.
        - Clearing a history no longer closes the window.

        <details><summary>Türkçe</summary>

        ### Yeni

        - **Ayarlar** kendi penceresinde, bütün bölümler kenar çubuğunda.
        - Pano geçmişi son 20 öğeyi tutuyor, tek tıkla yeniden kopyalanıyor.
        - Bildirimlerdeki görseller geçmiş gibi diskte şifreli duruyor.

        ### Düzeltilen

        - Bağlanırken telefonun adı görünüyor.
        - Geçmişi temizlemek pencereyi kapatmıyor.

        </details>

        **Install:** see the README. <!-- Build 900 · commit fd7d47a · version 2.1.0 -->
        """
        let base = "https://github.com/\(Release.repo)/releases/download/v2.1.0/"
        let assets = ["AndroMac-2.1.0-macOS.dmg", "SHA256SUMS.txt"].map {
            Release.Asset(name: $0, url: URL(string: base + $0)!, size: 0)
        }
        return Release(version: AppVersion(2, 1, 0), commit: "fd7d47a", url: Release.latestURL,
                       assets: assets, build: 900, body: body)
    }
}

struct UpdateView: View {

    let release: Release
    /// This release is the one running: its notes, and nothing left to install.
    let installed: Bool
    let dismiss: @MainActor () -> Void
    @ObservedObject private var updater = Updater.shared
    @State private var asked = false
    private let notes: String

    init(release: Release, installed: Bool = false, dismiss: @escaping @MainActor () -> Void) {
        self.release = release
        self.installed = installed
        self.dismiss = dismiss
        notes = release.notes(language: Bundle.main.preferredLocalizations.first ?? "en")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.large) {
            HStack(spacing: Theme.Space.medium) {
                OwnIcon(size: 64)
                VStack(alignment: .leading, spacing: Theme.Space.tight) {
                    Text(installed ? "What’s new in AndroMac" : "A new version of AndroMac is available")
                        .font(Theme.Font.pageTitle)
                    let current = release.prerelease && UpdateCheck.currentBuild > 0
                        ? String(UpdateCheck.currentBuild) : UpdateCheck.current.description
                    Text(installed ? release.displayName : String(localized: "\(release.displayName) · Currently \(current)"))
                        .foregroundStyle(.secondary)
                }
            }

            if !notes.isEmpty {
                ScrollView {
                    ReleaseNotes(markdown: notes)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Theme.Space.medium)
                }
                .frame(height: 360)
                // Clipped too: scrolled notes would otherwise run past the rounded corners.
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
                .contentSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
            }

            HStack(spacing: Theme.Space.medium) {
                if installed {
                    Spacer(minLength: 0)
                    Button("Done") { dismiss() }
                        .prominentAction()
                        .keyboardShortcut(.defaultAction)
                        .onEscape { dismiss() }
                } else {
                    progress
                    Spacer(minLength: 0)
                    buttons
                }
            }
            .controlSize(.regular)
        }
        .padding(Theme.Space.xxlarge)
        .frame(width: 508)
    }

    /// In the place of Skip, so the window keeps its size: how far the update is, or why it stopped.
    @ViewBuilder
    private var progress: some View {
        if let line = updater.phase.line {
            VStack(alignment: .leading, spacing: Theme.Space.tight) {
                Text(line)
                    .font(Theme.Font.label)
                    .monospacedDigit()
                    .foregroundStyle(updater.phase.failed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                    .fixedSize(horizontal: false, vertical: true)
                if case .downloading(let percent) = updater.phase {
                    ProgressView(value: Double(percent), total: 100).controlSize(.small).accessibilityHidden(true)
                } else if updater.phase.busy {
                    ProgressView().progressViewStyle(.linear).controlSize(.small).accessibilityHidden(true)
                }
            }
            .accessibilityElement(children: .combine)
        } else {
            QuietButton(String(localized: "Skip this version")) {
                Store.shared.updateSkipped = release.label
                Updater.shared.cancelWaiting()
                dismiss()
            }
        }
    }

    @ViewBuilder
    private var buttons: some View {
        Button("Later") {
            Updater.shared.postpone()
            dismiss()
        }
            .secondaryAction()
            .keyboardShortcut(.cancelAction)
        if Updater.canInstall(release) {
            Button(updater.phase.failed ? "Try again" : "Install now") {
                asked = true
                Task { await Updater.shared.install(release) }
            }
            .prominentAction()
            .keyboardShortcut(.defaultAction)
            // An automatic download may already be under way: one press makes it install at once.
            .disabled(updater.phase.busy && (asked || updater.phase == .installing))
        } else {
            Button("Open the release page") {
                dismiss()
                NSWorkspace.shared.open(release.url)
            }
            .prominentAction()
            .keyboardShortcut(.defaultAction)
        }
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
            let title = trimmed.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces)
            HStack(spacing: Theme.Space.small) {
                if let symbol = Self.symbols.first(where: { $0.value.contains(title) })?.key {
                    Image(systemName: symbol).foregroundStyle(.tint).accessibilityHidden(true)
                }
                Text(Self.inline(title))
            }
            .font(Theme.Font.heading)
            .padding(.top, first ? 0 : Theme.Space.small)
        } else if let picture = trimmed.wholeMatch(of: #/!\[([^\]]*)\]\(\S*/([\w-]+)\.webp\)/#) {
            // From the copy in the app: nothing is fetched, so a release that is not installed yet shows none.
            if let image = Bundle.main.url(forResource: String(picture.2), withExtension: "webp", subdirectory: "Changes").flatMap(NSImage.init(contentsOf:)) {
                Image(nsImage: image).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous))
                    .accessibilityLabel(Text(verbatim: String(picture.1)))
            }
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

    /// The headings every release uses.
    private static let symbols = [
        "star": ["Highlights", "Öne çıkanlar"],
        "laptopcomputer": ["On the Mac", "Mac'te"],
        "smartphone": ["On the phone", "Telefonda"],
        "macbook.and.iphone": ["Both", "İkisinde de"],
        "gauge.with.dots.needle.67percent": ["Faster", "Daha hızlı"],
        "arrow.left.arrow.right": ["Changed", "Değişenler"],
        "lock.shield": ["Security", "Güvenlik"],
        "checkmark.circle": ["Fixed", "Düzeltilenler"],
        "arrow.down.circle": ["After the update", "Güncellemeden sonra"],
    ]

    private static func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}
