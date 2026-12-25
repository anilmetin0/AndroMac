// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AppKit
import SwiftUI

/// The way through System Settings to "Control this Mac", in a small window that stays beside it.
///
/// macOS 27.3 has no switch and no prompt for this access any more: the app is added from a menu under
/// the list, and its own guide is the only thing that says so. It closes itself once access is there.
@MainActor
enum AccessGuide {

    private static var panel: NSPanel?
    static let width: CGFloat = 320

    static func show() {
        panel?.close()
        let panel = NSPanel(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.title = String(localized: "Allow control of this Mac")
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let host = NSHostingController(rootView: AccessGuideView { close() }.themed())
        panel.contentViewController = host
        panel.setContentSize(host.view.fittingSize)
        self.panel = panel
        Task {
            // System Settings may still be starting. Without its window the guide stands in the corner.
            var settings: CGRect?
            for _ in 0..<15 where settings == nil {
                try? await Task.sleep(for: .milliseconds(200))
                settings = settingsFrame()
            }
            guard self.panel === panel else { return }
            place(panel, beside: settings)
            panel.orderFrontRegardless()
        }
    }

    static func close() {
        panel?.close()
        panel = nil
    }

    /// Bounds need no permission; only names and pictures of other apps' windows do.
    private static func settingsFrame() -> CGRect? {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        return list.lazy
            .filter { $0[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier && $0[kCGWindowLayer as String] as? Int == 0 }
            .compactMap { ($0[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } }
            .first { $0.width > 300 && $0.height > 300 }
    }

    /// Right of System Settings, else left of it, else in the screen's corner.
    private static func place(_ panel: NSPanel, beside settings: CGRect?) {
        let size = panel.frame.size, gap = Theme.Space.medium
        guard let first = NSScreen.screens.first else { return }
        // Window lists count from the top of the first screen, AppKit from its bottom.
        let settings = settings.map { CGRect(x: $0.minX, y: first.frame.maxY - $0.maxY, width: $0.width, height: $0.height) }
        let screen = (settings.flatMap { s in NSScreen.screens.first { $0.frame.contains(CGPoint(x: s.midX, y: s.midY)) } }
                      ?? NSScreen.main ?? first).visibleFrame
        var x = screen.maxX - size.width - gap
        if let settings {
            if settings.maxX + gap + size.width <= screen.maxX { x = settings.maxX + gap }
            else if settings.minX - gap - size.width >= screen.minX { x = settings.minX - gap - size.width }
        }
        let y = min(settings?.maxY ?? screen.maxY - gap, screen.maxY) - size.height
        panel.setFrameOrigin(NSPoint(x: x.rounded(), y: max(y, screen.minY).rounded()))
    }
}

struct AccessGuideView: View {

    let close: @MainActor () -> Void
    /// Whether macOS has the list to add apps to. The demo shows either.
    var adds: Bool = { if #available(macOS 27.3, *) { true } else { false } }()
    @ObservedObject private var control = MacControl.shared

    private var appName: some View {
        HStack(spacing: Theme.Space.small) {
            OwnIcon(size: 20)
            Text(verbatim: "AndroMac")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.large) {
            VStack(alignment: .leading, spacing: Theme.Space.hair) {
                Text("Allow control of this Mac").font(Theme.Font.heading)
                Text("For the phone’s trackpad and keyboard, and for Fill code")
                    .font(Theme.Font.label).foregroundStyle(.secondary)
            }
            if control.trusted {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else if adds {
                step(1, String(localized: "Click + under the list and choose AndroMac under Recently Requested")) {
                    HStack(spacing: Theme.Space.medium) {
                        Image(systemName: "plus")
                        Divider().frame(height: 14)
                        appName
                    }
                }
                step(2, String(localized: "Choose Override System Protections and confirm each line")) {
                    Text("Override System Protections")
                }
                step(3, String(localized: "Click Allow System & App Protection Override and enter your password")) {
                    Label("Your password or Touch ID", systemImage: "touchid")
                }
                Divider()
                drag
            } else {
                step(1, String(localized: "Turn AndroMac on in the list that opens")) {
                    HStack {
                        appName
                        Spacer()
                        Toggle(isOn: .constant(true)) { EmptyView() }.toggleStyle(.switch).controlSize(.mini).labelsHidden()
                    }
                }
            }
        }
        .padding([.horizontal, .bottom], Theme.Space.large)
        .padding(.top, Theme.Space.xxlarge)
        .frame(width: AccessGuide.width, alignment: .leading)
        // The user is in System Settings meanwhile, and macOS does not always say when the answer changes.
        .task {
            while !control.trusted, !DemoMode.isOn, (try? await Task.sleep(for: .seconds(1))) != nil { control.refresh() }
        }
        .task(id: control.trusted) {
            guard control.trusted, !DemoMode.isOn, (try? await Task.sleep(for: .seconds(2))) != nil else { return }
            close()
        }
    }

    /// macOS forgets who asked after a few minutes; its file window then takes the app by drag and drop.
    private var drag: some View {
        HStack(spacing: Theme.Space.medium) {
            OwnIcon(size: 44)
                .onDrag { NSItemProvider(object: Bundle.main.bundleURL as NSURL) }
            Text("Not in the list? Click Choose App… there and drag this icon into the window that opens.")
                .font(Theme.Font.label).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// What to do, and under it what it looks like in System Settings.
    private func step(_ number: Int, _ text: String, @ViewBuilder sketch: () -> some View) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.small) {
            Image(systemName: "\(number).circle.fill").foregroundStyle(.tint).accessibilityLabel(Text(verbatim: "\(number)"))
            VStack(alignment: .leading, spacing: Theme.Space.small) {
                Text(text).fixedSize(horizontal: false, vertical: true)
                sketch()
                    .font(Theme.Font.label)
                    .padding(.horizontal, Theme.Space.medium)
                    .frame(minHeight: 30)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}
