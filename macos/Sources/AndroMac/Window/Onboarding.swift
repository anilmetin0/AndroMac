// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

/// The welcome window: what the app is, the phone app, the macOS grants, pairing, calls. Shown once on the first
/// launch with nothing paired, and again from Settings → General.
///
/// Every page can be passed over. It counts as done the moment it first appears, so finishing,
/// skipping, closing it or quitting with it open all keep it from coming back on its own.
@MainActor
enum OnboardingWindow {

    static let windowID = "andromac-welcome"
    private static var window: NSWindow?
    private static let delegate = Delegate()

    /// The first launch: once, ever. Settings → General calls `show` directly.
    static var isDue: Bool { !Store.shared.onboardingDone && !Store.shared.isPaired && !DemoMode.isOn }

    static func showOnFirstLaunch() {
        guard !Store.shared.onboardingDone else { return }
        Store.shared.onboardingDone = true
        // Someone updating with a phone already paired has set the app up without it.
        guard !Store.shared.isPaired else { return }
        show()
    }

    static func show(at step: OnboardingView.Step = .welcome) {
        if let window {
            AppState.bringForward(window)
            window.orderFrontRegardless()
            return
        }
        let window = NSWindow(
            contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.title = String(localized: "Welcome to AndroMac")
        window.identifier = NSUserInterfaceItemIdentifier(Self.windowID)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.delegate = delegate
        window.contentViewController = NSHostingController(
            rootView: OnboardingView(step: step) { close() }.environmentObject(AppState.shared).themed()
        )
        self.window = window
        // A menu bar app has no Dock icon; without one a window behind others is hard to find again.
        centre(window)
        AppState.bringForward(window)
        // In front even if macOS declines to activate an app launched in the background.
        window.orderFrontRegardless()
    }

    /// The exact middle of the main screen. `NSWindow.center()` puts a window a third of the way
    /// down instead, and it ran before the hosted view had given the window its size.
    private static func centre(_ window: NSWindow) {
        // The hosted view adds the title bar's height as a safe area on its first layout, after
        // this runs; size the window for it now, or it grows downwards once it was placed.
        if let view = window.contentViewController?.view {
            let titleBar = window.frame.height - window.contentLayoutRect.height
            let fitting = view.fittingSize
            window.setContentSize(NSSize(width: fitting.width, height: fitting.height + titleBar))
        }
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { window.center(); return }
        let area = screen.visibleFrame
        let size = window.frame.size
        window.setFrameOrigin(NSPoint(x: (area.midX - size.width / 2).rounded(),
                                      y: (area.midY - size.height / 2).rounded()))
    }

    static func close() { window?.close() }

    fileprivate static func closed(_ closing: NSWindow?) {
        Store.shared.onboardingDone = true
        window = nil
        SystemPermissions.shared.goOnAir()
    }

    private final class Delegate: NSObject, NSWindowDelegate {
        func windowWillClose(_ notification: Notification) {
            let closing = notification.object as? NSWindow
            MainActor.assumeIsolated { OnboardingWindow.closed(closing) }
        }
    }
}

struct OnboardingView: View {

    enum Step: String, CaseIterable {
        case welcome, install, permissions, choices, pair, calls, done
    }

    @State var step: Step
    let finish: () -> Void

    @EnvironmentObject private var state: AppState
    @ObservedObject private var calls = BluetoothCalls.shared
    @ObservedObject private var permissions = SystemPermissions.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Which way the last page turn went, so Back slides the other way.
    @State private var forward = true

    private static let width: CGFloat = 480
    private static let height: CGFloat = 540
    private static let welcomeIcon: CGFloat = 72

    var body: some View {
        VStack(spacing: 0) {
            page
                .id(step)
                .transition(transition)
                .frame(maxWidth: .infinity, maxHeight: .infinity,
                       alignment: step == .welcome ? .center : .top)
            footer
        }
        .frame(width: Self.width, height: Self.height)
        .clipped()
    }

    // MARK: pages

    @ViewBuilder
    private var page: some View {
        VStack(spacing: Theme.Space.large) {
            header
            switch step {
            case .welcome: features
            case .install: install
            case .permissions: form { Section { PermissionList(showsKeychain: false) } }
            case .choices: form { SetupChoices() }
            case .pair: pair
            case .calls: form { BluetoothCallSettings(showsCall: true) }
            case .done: form { summary }
            }
        }
        .padding(.top, step == .welcome ? 0 : Theme.Space.xxlarge)
        .padding(.horizontal, Theme.Space.large)
    }

#if APPSTORE
    private static let calls = Feature(symbol: "phone.fill", tint: .green, title: "Calls", text: "Answer or decline on the Mac over Wi-Fi, and start calls over Bluetooth", scene: .call)
#else
    private static let calls = Feature(symbol: "phone.fill", tint: .green, title: "Calls and apps", text: "Answer calls, and use the phone’s apps with your mouse and keyboard", scene: .call)
#endif

    /// What it does, as the system's own welcome sheets list it.
    private var features: some View {
        FeatureTour(features: [
            Feature(symbol: "bell.badge.fill", tint: .red, title: "Notifications", text: "Read and answer them here, and copy codes with a click", scene: .banner),
            Feature(symbol: "doc.on.clipboard.fill", tint: .blue, title: "Clipboard and files", text: "Copy on one and paste on the other, or drag files to the menu bar", way: .both),
            Self.calls,
        ])
        .frame(maxWidth: 376)
    }

    private var header: some View {
        VStack(spacing: Theme.Space.small) {
            hero.padding(.bottom, Theme.Space.tight)
            Text(title)
                .font(Theme.Font.pageTitle)
            Text(subtitle)
                .font(Theme.Font.body)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: Self.width - Theme.Space.large * 2)
    }

    @ViewBuilder
    private var hero: some View {
        if step == .welcome {
            OwnIcon(size: Self.welcomeIcon)
        } else {
            Image(systemName: symbol)
                .font(.title2)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(step == .done && hasPhone ? AnyShapeStyle(.green) : AnyShapeStyle(.tint))
                .frame(height: Theme.Size.headerIcon)
                .accessibilityHidden(true)
        }
    }

    private var symbol: String {
        switch step {
        case .welcome: return ""
        case .install: return "arrow.down.app"
        case .permissions: return "checkmark.shield"
        case .choices: return "slider.horizontal.3"
        case .pair: return "smartphone"
        case .calls: return "phone"
        case .done: return hasPhone ? "checkmark.circle.fill" : "menubar.arrow.up.rectangle"
        }
    }

    private var title: LocalizedStringKey {
        switch step {
        case .welcome: return "Welcome to AndroMac"
        case .install: return "Get the app on the phone"
        case .permissions: return "Allow access"
        case .choices: return "Your choices"
        case .pair: return "Connect your phone"
        case .calls: return "Calls on your Mac"
        case .done: return hasPhone ? "You’re all set" : "Almost done"
        }
    }

    private var subtitle: LocalizedStringKey {
        switch step {
#if APPSTORE
        case .welcome: return "Notifications, files and calls from your phone, on your Mac"
#else
        case .welcome: return "Notifications, files, calls and apps from your phone, on your Mac"
#endif
        case .install: return "Scan with the phone’s camera, then open the downloaded file"
        case .permissions: return "Turn on what you plan to use"
        case .choices: return "You can change them later in Settings"
        case .pair: return "Pair once on Wi-Fi. The phone then reconnects by itself."
        case .calls: return "Answer the phone’s calls and start new ones on the Mac"
        case .done: return hasPhone ? "AndroMac is in the menu bar" : "Pair your phone from the menu bar when you’re ready"
        }
    }

    /// A grouped form on the window's own background, as in Settings.
    private func form(@ViewBuilder _ content: () -> some View) -> some View {
        Form { content() }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .padding(.horizontal, -Theme.Space.small)
    }

    /// The app has to reach the phone first, and it downloads while the next page is filled in.
    private var install: some View {
        VStack(spacing: Theme.Space.medium) {
            QRCode(Release.phoneAppURL, maxSize: 190)
            // For a camera that does not read codes, and for VoiceOver.
            Text(verbatim: "andromac.dev/apk")
                .font(Theme.Font.label)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
            Text("If a Samsung refuses the file, turn off Auto Blocker in its Settings → Security and privacy, install, then turn it on again.")
                .font(Theme.Font.label)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The panel's steps until a phone is on the line, then the phone itself.
    @ViewBuilder
    private var pair: some View {
        if let phone = state.devices.first {
            Label {
                Text("\(AppState.displayName(phone.name) ?? phone.name) is connected")
                    .font(Theme.Font.heading)
            } icon: {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            }
            .padding(Theme.Space.medium)
            .frame(maxWidth: .infinity)
            .contentSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
            .padding(.horizontal, Theme.Space.medium)
        } else {
            VStack(alignment: .leading, spacing: Theme.Space.medium) {
                PairSteps()
                if case .failed(let reason) = state.status {
                    Text(reason).font(Theme.Font.label).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.Space.large)
            .contentSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
            // The same side margins as the grouped forms on the other pages.
            .padding(.horizontal, Theme.Space.medium)
        }
    }

    /// What is set up and what is left, each one a click away in Settings later.
    private var summary: some View {
        Section {
            LabeledContent("Phone", value: phoneSummary)
            LabeledContent("Calls", value: calls.connected
                           ? String(localized: "Ready") : String(localized: "Not set up"))
            LabeledContent("Permissions", value: String(
                localized: "\(allowedCount) of \(SystemPermissions.Kind.allCases.count) allowed"))
        }
    }

    /// Every page can be passed over, pairing too.
    /// A phone approved here first has no name until it is approved there too.
    private var hasPhone: Bool { !state.devices.isEmpty || Store.shared.pairedDevices.contains { !$0.name.isEmpty } }

    private var phoneSummary: String {
        if let phone = state.devices.first { return AppState.displayName(phone.name) ?? phone.name }
        if Store.shared.isPaired { return String(localized: "Paired") }
        return String(localized: "Not paired")
    }

    private var allowedCount: Int {
        SystemPermissions.Kind.allCases.filter { permissions.grant($0) == .allowed }.count
    }

    // MARK: footer

    private var footer: some View {
        ZStack {
            dots
            HStack(spacing: Theme.Space.small) {
                if step != .done {
                    Button(action: finish) {
                        Text("Skip").frame(minHeight: Theme.Size.actionRow).contentShape(Rectangle())
                    }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .keyboardShortcut(.cancelAction)
                }
                Spacer(minLength: 0)
                if step != .welcome {
                    Button("Back") { go(-1) }
                        .secondaryAction()
                }
                Button(step == .done ? "Done" : asks ? "Allow" : "Continue") {
                    if step == .done { finish() } else if asks { permissions.askAll() } else { go(1) }
                }
                .prominentAction()
                .keyboardShortcut(.defaultAction)
            }
            if step == .done { Color.clear.frame(width: 0, height: 0).onEscape(finish) }
        }
        .controlSize(.regular)
        .padding(Theme.Space.large)
    }

    private var dots: some View {
        HStack(spacing: Theme.Space.small) {
            ForEach(Step.allCases, id: \.self) { item in
                Circle()
                    .fill(item == step ? Color.primary : Color.secondary.opacity(0.35))
                    .frame(width: Theme.Radius.small, height: Theme.Radius.small)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Step \(index + 1) of \(Step.allCases.count)"))
    }

    /// The permissions page first asks for what macOS has not asked yet, one after another.
    private var asks: Bool { step == .permissions && permissions.canAsk }

    private var index: Int { Step.allCases.firstIndex(of: step) ?? 0 }

    private func go(_ delta: Int) {
        let steps = Step.allCases
        let next = steps[min(max(index + delta, 0), steps.count - 1)]
        let turn: @MainActor @Sendable () -> Void = { withAnimation(reduceMotion ? Theme.Motion.fade : .snappy(duration: 0.3)) { step = next } }
        guard forward != (delta > 0) else { return turn() }
        // The page that leaves goes the way it was last drawn with, so it hears of the turn first.
        forward = delta > 0
        DispatchQueue.main.async(execute: turn)
    }

    /// A page turn, or only a cross-fade with Reduce Motion on.
    private var transition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)
        )
    }
}

/// What people have to decide for themselves; everything else has a default that suits most.
private struct SetupChoices: View {
#if !APPSTORE
    @State private var updates = Store.shared.updateAutoInstall
#endif

    var body: some View {
        Section {
            if #available(macOS 14.5, *) { RemoteAccessToggle() }
            LaunchAtLoginToggle()
#if !APPSTORE
            Toggle(isOn: $updates) {
                SettingLabel(symbol: "square.and.arrow.down", title: String(localized: "Install updates automatically"))
            }
            .onChange(of: updates) { _, on in Store.shared.updateAutoInstall = on }
#endif
        }
    }
}
