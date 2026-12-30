// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

/// Search, long lists, app management and the settings, so the menu bar panel stays glanceable.
/// Inside `.menuBarExtraStyle(.window)` text field focus is not reliable.
///
/// One system sidebar for everything: Messages, the three lists, then the settings sections. On
/// macOS 26 `NavigationSplitView` gives the sidebar its Liquid Glass look by itself; nothing here
/// restyles it.
struct MainWindow: View {

    enum Tab: Hashable {
        /// The phone on top of the sidebar: the panel's card at window size.
        case phone
        case calls, messages, notifications, clipboard, files, apps
        /// Each app's notification rules, reached from the settings beside Notifications.
        case appNotifications
        /// One app's own page behind it.
        case appNotification(String)
        case setting(SettingsSection)

        /// "Open Settings" from the panel, the status menu and ⌘,.
        static let settings = Tab.setting(.general)
#if APPSTORE
        static let pages: [Tab] = [.calls, .messages, .notifications, .clipboard, .files]
#else
        static let pages: [Tab] = [.calls, .messages, .notifications, .clipboard, .files, .apps]
#endif

        /// The settings shown beside the page, in an inspector, instead of a page of their own.
        var settings: SettingsSection? {
            switch self {
            case .calls: return .calls
            case .notifications: return .notifications
            case .clipboard: return .clipboard
            case .files: return .files
            default: return nil
            }
        }

        /// A settings section that lives beside its list opens that list.
        var page: Tab {
            switch self {
            case .setting(.calls): return .calls
            case .setting(.notifications): return .notifications
            case .setting(.clipboard): return .clipboard
            case .setting(.files): return .files
            default: return self
            }
        }

        /// The sidebar's row for it.
        var row: Tab {
            switch self {
            case .appNotifications, .appNotification: return .notifications
            default: return self
            }
        }

        var title: LocalizedStringKey {
            switch self {
            case .phone: return "Phone"
            case .calls: return "Calls"
            case .messages: return "Messages"
            case .notifications: return "Notifications"
            case .clipboard: return "Clipboard"
            case .files: return "Files"
            case .apps: return "Apps"
            case .appNotifications, .appNotification: return "App notifications"
            case .setting(let section): return section.title
            }
        }

        /// The prompt of the window's search field on this page; nil for a page without one.
        var searchPrompt: LocalizedStringKey? {
            switch self {
            case .calls: return "Search name or number"
            case .messages: return "Search messages"
            case .notifications: return "Search app, title or text"
            case .clipboard: return "Search clipboard history"
            case .files: return "Search files"
            case .apps, .appNotifications: return "Search apps"
            default: return nil
            }
        }

        var symbol: String {
            switch self {
            case .phone: return "smartphone"
            case .calls: return "phone"
            case .messages: return "message"
            case .notifications: return "bell"
            case .clipboard: return "doc.on.clipboard"
            case .files: return "folder"
            case .apps: return "square.grid.2x2"
            case .appNotifications, .appNotification: return "app.badge"
            case .setting(let section): return section.symbol
            }
        }

        /// A glyph that reads at tile size: some outline symbols turned into blobs once filled.
        var tileSymbol: String {
            switch self {
            case .phone: return "smartphone"
            case .calls, .setting(.calls): return "phone.fill"
            case .messages: return "message.fill"
            case .notifications, .setting(.notifications): return "bell.fill"
            case .clipboard, .setting(.clipboard): return "list.clipboard.fill"
            case .files, .setting(.files): return "folder.fill"
            case .apps: return "square.grid.2x2.fill"
            case .appNotifications, .appNotification: return "app.badge.fill"
            case .setting(.general): return "gearshape.fill"
            case .setting(.devices): return "smartphone"
            case .setting(.control): return "rectangle.on.rectangle"
            case .setting(.live): return "timer"
            case .setting(.updates): return "arrow.down.circle.fill"
            case .setting(.privacy): return "hand.raised.fill"
            case .setting(.advanced): return "slider.horizontal.3"
            }
        }

        var tint: Color {
            switch self {
            case .calls, .setting(.calls), .messages: return .green
            case .phone: return .teal
            case .notifications, .setting(.notifications), .appNotifications, .appNotification: return .red
            case .clipboard, .setting(.clipboard): return .blue
            case .files, .setting(.files): return .cyan
            case .apps: return .indigo
            case .setting(.devices): return .teal
            case .setting(.live): return .orange
            case .setting(.control): return .mint
            case .setting(.updates): return .purple
            case .setting(.privacy): return .blue
            case .setting: return .gray
            }
        }
    }

    @EnvironmentObject private var state: AppState
    @AppStorage("colorIcons") private var colorIcons = true
    /// Covered or minimised, a playing track's clock stands still.
    @State private var seen = true
    @ObservedObject private var notifications = NotificationHistory.shared
    @ObservedObject private var clipboard = ClipboardHistory.shared
    @ObservedObject private var files = FileHistory.shared
    @ObservedObject private var updates = UpdateCheck.shared
    @State private var query = ""
    /// The app the Notifications page is narrowed to.
    @State private var historyApp: String?
    /// The list whose Clear was pressed; the dialog acts on it even if the page changes meanwhile.
    @State private var clearTarget: Tab?
    @State private var clearedFiles: [FileHistory.Entry]?

    /// The sidebar selection is `state.requestedTab` itself, one source of truth instead of a copy
    /// kept in sync both ways, and no animation wrapped around the whole split view.
    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { state.requestedTab.row },
                                    set: { state.requestedTab = $0 })) {
                phoneCard
                // What came from the phone, each page with its own settings beside it, then the
                // settings that belong to no list.
                Section {
                    ForEach(Tab.pages, id: \.self) { row($0) }
                }
                Section("Settings") { settingsRows(0) }
                Section { settingsRows(1) }
            }
            .navigationSplitViewColumnWidth(min: Self.sidebarMin, ideal: Self.sidebarIdeal, max: Self.sidebarMax)
            .background(SidebarMotion())
        } detail: {
            Group {
                if state.requestedTab == .messages {
                    // Names its own title: the open conversation, with the number or phone under it.
                    MessagesView(query: query).modifier(PageSwipe(state: state))
                } else {
                    Filling { content }
                        .modifier(PageArrival())
                        .id(state.requestedTab)
                        .modifier(PageSwipe(state: state))
                        // The page's name in the system toolbar, where a Mac app puts it.
                        .navigationTitle(pageTitle)
                }
            }
            .modifier(PageSettings(state: state))
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification)) { note in
                guard let window = note.object as? NSWindow, window.identifier?.rawValue.contains("main") == true else { return }
                seen = window.occlusionState.contains(.visible)
            }
            // Search, Clear and the settings beside a list are the window's, outside the page that
            // is rebuilt on every selection. Declared per page, the next page's search field (or
            // inspector) went into the toolbar while the last one's was still there, and AppKit
            // threw "already contains an item" and ended the app: Notifications to Clipboard.
            .modifier(PageSearch(prompt: state.requestedTab.searchPrompt, text: $query))
            .toolbar {
                ToolbarItemGroup(placement: .navigation) {
                    Button("Back", systemImage: "chevron.backward", action: state.goBack)
                        .help("Back")
                        .keyboardShortcut("[", modifiers: .command)
                        .disabled(!state.canGoBack)
                    Button("Forward", systemImage: "chevron.forward", action: state.goForward)
                        .help("Forward")
                        .keyboardShortcut("]", modifiers: .command)
                        .disabled(state.visitedAfter.isEmpty)
                }
                if [.notifications, .clipboard, .files].contains(state.requestedTab) {
                    ToolbarItem(placement: .primaryAction) {
                        // Glass fits a word so closely that a short one ends up in a circle.
                        Button { if state.requestedTab == .files { clearedFiles = files.entries } else { clearTarget = state.requestedTab } } label: { Text("Clear").padding(.horizontal, 4) }
                            // It clears the whole list, so not while only a part of it is shown.
                            .disabled(nothingToClear || !query.isEmpty || historyApp != nil)
                    }
                }
            }
            .confirmationDialog(
                clearTarget == .clipboard
                    ? LocalizedStringKey("Clear the clipboard history?")
                    : LocalizedStringKey("Clear the notification history?"),
                isPresented: Binding(get: { clearTarget != nil }, set: { if !$0 { clearTarget = nil } }),
                presenting: clearTarget
            ) { target in
                Button("Clear", role: .destructive) {
                    withAnimation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : Theme.Motion.unfold) {
                        switch target {
                        case .clipboard: state.clearClipboard()
                        default: notifications.clear()
                        }
                    }
                }
            }
            .fileRemoval($clearedFiles)
            .onChange(of: state.requestedTab) { query = ""; historyApp = nil }
        }
        .environment(\.onScreen, seen)
        .modifier(DropToSend())
        // With a page's settings open the window may not get narrower than its three columns:
        // at the old 760 the split view clipped the sidebar and the inspector, and pushed the
        // sidebar off the leading edge and back while it laid out.
        .frame(minWidth: settingsOpen ? Self.widthWithSettings : Self.minWidth, idealWidth: 900,
               minHeight: MainWindow.minHeight, idealHeight: 640)
    }

    /// The page's width as last laid out, read when the window starts to grow or shrink.
    @MainActor static var listWidth: CGFloat = 0
    /// The settings column with the hairline before it.
    static let columnWidth = inspectorWidth + 1

    /// Opens or closes a page's settings the way Xcode's inspector does: the window grows by the
    /// column's width and the column is uncovered as it grows, while the list holds its width.
    /// The system inspector could not do this: inside the old width it slid the whole content,
    /// sidebar included, and snapped it back; with the window growing at the same time the list
    /// went wider and back; growing it in one step looked like the window jumped.
    @MainActor static func toggleSettings(_ state: AppState, animate: Bool) {
        // One at a time: a second click mid-animation read the old state and resized twice.
        guard state.frozenListWidth == nil else { return }
        let opening = !state.pageSettingsShown
        guard let window = NSApp.windows.first(where: { $0.identifier?.rawValue.contains(AndroMacApp.mainWindowID) == true })
        else { state.pageSettingsShown = opening; return }
        var frame = window.frame
        frame.size.width = max(frame.width + (opening ? columnWidth : -columnWidth), minWidth)
        if let screen = window.screen?.visibleFrame {
            frame.size.width = min(frame.width, screen.width)
            frame.origin.x = max(screen.minX, min(frame.minX, screen.maxX - frame.width))
        }
        // No room to grow, or none to give back in full screen: the column comes in inside the window.
        if window.styleMask.contains(.fullScreen) || opening && frame.width - window.frame.width < columnWidth {
            return withAnimation(animate ? Theme.Motion.unfold : nil) { state.pageSettingsShown = opening }
        }
        var quiet = Transaction()
        quiet.disablesAnimations = true
        withTransaction(quiet) {
            state.frozenListWidth = listWidth
            if opening { state.pageSettingsShown = true }
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = animate ? 0.25 : 0
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            window.animator().setFrame(frame, display: true)
        }, completionHandler: {
            MainActor.assumeIsolated {
                var quiet = Transaction()
                quiet.disablesAnimations = true
                withTransaction(quiet) {
                    if !opening { state.pageSettingsShown = false }
                    state.frozenListWidth = nil
                }
            }
        })
    }

    /// Not while the window is growing or shrinking around the settings: the minimum would stop it.
    private var settingsOpen: Bool {
        state.pageSettingsShown && state.requestedTab.settings != nil && state.frozenListWidth == nil
    }

    /// The sidebar, then Messages' conversation list and a conversation that still reads.
    static let minWidth: CGFloat = 760

    private static let sidebarMin: CGFloat = 210
    private static let sidebarIdeal: CGFloat = 220
    static let sidebarMax: CGFloat = 240
    /// A page's settings beside its list: the inspector's ideal width, and what the list keeps.
    static let inspectorWidth: CGFloat = 320
    /// The Calls page keeps its keypad at this width.
    static let listMinWidth: CGFloat = 500
    @MainActor static var widthWithSettings: CGFloat {
        min(sidebarMax + listMinWidth + inspectorWidth, NSScreen.main?.visibleFrame.width ?? .infinity)
    }

    /// The whole sidebar fits at the default sidebar icon size, so it never needs to scroll; a
    /// sidebar that scrolls moves its rows under the title bar when a click scrolls one into view.
    /// The minimum also overrides a shorter frame the window may have saved before.
    // Known limit: sized for the medium sidebar icon size; on "Large" the sidebar can still scroll.
    @MainActor static var minHeight: CGFloat { min(640, NSScreen.main?.visibleFrame.height ?? 640) }

    private var nothingToClear: Bool {
        switch state.requestedTab {
        case .clipboard: clipboard.entries.isEmpty
        case .files: files.entries.isEmpty
        default: notifications.entries.isEmpty
        }
    }

    /// The phone the panel has open, on top of the sidebar: its name, whether it is here and the
    /// battery. A click opens the phone's own page.
    @ViewBuilder
    private var phoneCard: some View {
        let live = state.focusedDevice
        let paired = Store.shared.pairedDevices.first { $0.id == (live?.id ?? state.focusedDeviceID) }
            ?? Store.shared.pairedDevices.first
        if let name = AppState.displayName(live?.name ?? paired?.name ?? "") {
            TimelineView(.everyMinute) { context in
                HStack(spacing: Theme.Space.medium) {
                    PhoneBadge(id: live?.id ?? paired?.id, connected: live != nil)
                    VStack(alignment: .leading, spacing: Theme.Space.hair) {
                        // Two lines before it is cut: Android's own names are long ("Ada adlı kişiye ait A55").
                        Text(name).font(Theme.Font.heading).lineLimit(2)
                        // The battery goes first when the narrow sidebar has no room for it.
                        ViewThatFits(in: .horizontal) {
                            Text(cardStatus(live, paired, now: context.date)).fixedSize()
                            if live == nil, let battery = paired.flatMap({ AppState.Battery.shown($0, nil) }) {
                                Text(verbatim: "\(String(localized: "Offline")) · \(String(localized: "\(battery.level)%"))").fixedSize()
                            }
                            Text(live == nil ? String(localized: "Offline") : String(localized: "Connected"))
                        }
                        .font(Theme.Font.label).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, Theme.Space.tight)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(name), \(cardStatus(live, paired, now: context.date))"))
            }
            // A row like the others: the system selects and highlights it.
            .tag(Tab.phone)
            .help("Open this phone")
        }
    }

    private func cardStatus(_ live: AppState.DeviceState?, _ paired: PairedDevice?, now: Date) -> String {
        guard let live else {
            guard let paired, let lastSeen = paired.lastSeen else { return String(localized: "Offline") }
            let seen = String(localized: "Last seen \(RelativeTime.string(lastSeen, now: now))")
            return AppState.Battery.shown(paired, nil).map { "\(seen) · \(String(localized: "\($0.level)%"))" } ?? seen
        }
        let connected = String(localized: "Connected")
        guard let battery = live.battery, Store.shared.syncBattery else { return connected }
        return "\(connected) · \(String(localized: "\(battery.level)%"))"
    }

    private func settingsRows(_ group: Int) -> some View {
        ForEach(SettingsSection.sidebar[group]) { section in
            row(.setting(section))
        }
    }

    private func row(_ tab: Tab) -> some View {
        // Colour: tinted tiles as System Settings has, in the menu bar panel's section colours.
        // Plain: the system's own sidebar symbols, as Mail and Music have.
        Label {
            HStack(spacing: Theme.Space.tight) {
                Text(tab.title)
                Spacer(minLength: 0)
                SidebarCount(count: count(tab), selected: state.requestedTab == tab)
            }
        } icon: {
            if colorIcons {
                AppIconSquare(systemImage: tab.tileSymbol, tint: tab.tint)
            } else {
                Image(systemName: tab.symbol)
            }
        }
        .tag(tab)
    }

    /// New notifications, and, as System Settings marks General, an update that waits.
    private func count(_ tab: Tab) -> Int {
        switch tab {
        case .notifications: notifications.unseen
#if !APPSTORE
        case .setting(.updates): updates.available != nil ? 1 : 0
#else
        case .setting(.updates): 0
#endif
        default: 0
        }
    }

    private var pageTitle: Text {
        if case .appNotification(let pkg) = state.requestedTab, let app = AppModes.shared.apps.first(where: { $0.pkg == pkg }) {
            return Text(verbatim: app.label)
        }
        return Text(state.requestedTab.title)
    }

    @ViewBuilder
    private var content: some View {
        switch state.requestedTab {
        case .phone: PhonePage()
        case .calls: CallsPage(query: query)
        case .messages: MessagesView(query: query)
        case .notifications: HistoryList(query: $query, app: $historyApp)
        case .clipboard: ClipboardList(query: query)
        case .files: FileList(query: query)
#if !APPSTORE
        case .apps: AppLauncher(query: query)
#else
        case .apps: EmptyView()
#endif
        case .appNotifications: AppsList(query: query)
        case .appNotification(let pkg): AppNotificationPage(pkg: pkg)
        case .setting(let section): SettingsList(section: section)
        }
    }
}

/// How many are new, at the trailing edge of a sidebar row. It grows in, its digits roll, and it
/// shrinks away once they are seen. `.badge` draws a number too, but swaps it without any motion.
private struct SidebarCount: View {
    let count: Int
    let selected: Bool
    @AppStorage(AppTheme.accentKey) private var accent = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.onScreen) private var onScreen

    var body: some View {
        ZStack {
            if count > 0 {
                Text(verbatim: count > 99 ? "99+" : "\(count)")
                    .font(Theme.Font.label.weight(.semibold).monospacedDigit())
                    .contentTransition(onScreen ? .numericText(value: Double(count)) : .identity)
                    .foregroundStyle(selected ? .white : AppTheme.onAccent(accent))
                    .padding(.horizontal, 5)
                    .frame(minWidth: 18, minHeight: 18)
                    .background(selected ? AnyShapeStyle(.white.opacity(0.25)) : AnyShapeStyle(.tint), in: Capsule())
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                    .accessibilityLabel(Text("\(count) new"))
            }
        }
        .animation(reduceMotion ? nil : .bouncy(duration: 0.35), value: count)
    }
}

/// As large as it is offered, without asking the page. The split view asks for the smallest, the ideal
/// and the current size of a new page, and a page answers by laying out all of its rows each time.
private struct Filling: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 600, height: 500))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

/// A page fades in where the last one stood. Only the new page moves: two at once would put two
/// toolbars' worth of items into the window (see `PageSettings`).
private struct PageArrival: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = DemoMode.isOn

    func body(content: Content) -> some View {
        content
            .opacity(arrived || reduceMotion ? 1 : 0)
            .onAppear { withAnimation(Theme.Motion.hover) { arrived = true } }
    }
}

/// Two fingers sideways go Back and Forward, and the page follows them, as in Safari. Off where
/// "Swipe between pages" is off in System Settings.
private struct PageSwipe: ViewModifier {
    let state: AppState
    /// How far the page has moved, in points: right is Back, left is Forward.
    @State private var moved: CGFloat = 0
    /// How far it would coast if let go now, so a short flick is enough.
    @State private var coast: CGFloat = 0
    @State private var phase = Phase.idle
    @State private var width: CGFloat = 1
    @State private var monitor: Any?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var shown = Glide.Shown()
    /// Counts the times the page was let go: an animation that was interrupted ends too.
    @State private var turn = 0

    /// `starting`: the fingers are down and have not moved yet. `leaving`: let go, the page is on its
    /// way out. `returning`: on its way back, and fingers set down again take it up. `settings`: the
    /// settings beside the page are what Back closes.
    private enum Phase { case idle, starting, swiping, leaving, returning, settings }

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = max(1, $0) }
            .modifier(Glide(x: reduceMotion ? 0 : moved, shown: shown))
            .opacity(1 - min(1, abs(moved) / width) * 0.7)
            // The trackpad's tick where letting go starts to change the page.
            .sensoryFeedback(.alignment, trigger: passed) { _, _ in phase == .swiping }
            .onAppear {
                guard monitor == nil else { return }
                monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { handle($0) ? nil : $0 }
            }
            .onDisappear {
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
            }
    }

    private var passed: Bool { abs(moved + coast) > width * 0.35 }

    /// True when the event moved the page and is not passed on.
    private func handle(_ event: NSEvent) -> Bool {
        // The coasting after the fingers lift: not a scroll of the page that has just come.
        if event.momentumPhase != [] { return phase == .leaving }
        let x = event.scrollingDeltaX, y = event.scrollingDeltaY
        switch event.phase {
        case .began, .changed:
            // Only as the fingers set off: a list being scrolled never turns into a swipe half way.
            if event.phase == .began {
                if phase == .leaving { return false }
                if phase == .returning, !reduceMotion, abs(shown.x) > 1 {
                    withAnimation(Glide.halt) { moved = shown.x }
                    phase = .swiping
                } else {
                    phase = .starting
                }
            }
            if phase == .starting, x != 0 || y != 0 {
                phase = !starts(event) ? .idle : x > 0 && state.pageSettingsShown && state.requestedTab.settings != nil ? .settings : .swiping
                coast = 0
            }
            if phase == .settings {
                // Nothing to drag along: the column closes with the window, once the swipe is meant.
                coast += x
                if coast > 40 { phase = .idle; coast = 0; state.goBack() }
                return true
            }
            guard phase == .swiping else { return false }
            // The other way there is nothing to go to.
            moved = min(state.visitedBefore.isEmpty ? 0 : width, max(state.visitedAfter.isEmpty ? 0 : -width, moved + x))
            coast = x * 6
            return true
        case .ended, .cancelled:
            guard phase == .swiping else {
                if phase == .starting || phase == .settings { phase = .idle; coast = 0 }
                return false
            }
            finish(going: event.phase == .ended && passed)
            return true
        default:
            return false
        }
    }

    private func starts(_ event: NSEvent) -> Bool {
        let x = event.scrollingDeltaX, back = x > 0
        // The way the content goes, as in Safari whichever way the user scrolls; a row goes by the fingers.
        let fingersRight = back == event.isDirectionInvertedFromDevice
        return abs(x) > abs(event.scrollingDeltaY) * 1.5 && NSEvent.isSwipeTrackingFromScrollEventsEnabled
            && event.window?.identifier?.rawValue.contains(AndroMacApp.mainWindowID) == true
            && (back ? state.canGoBack : !state.visitedAfter.isEmpty)
            && !WheelControl.over
            && (SwipeRow.under == nil || (fingersRight && SwipeRow.open != SwipeRow.under))
            && !scrollsSideways(at: event)
    }

    private func finish(going: Bool) {
        let back = moved > 0
        phase = going ? .leaving : .returning
        turn += 1
        let turn = turn
        withAnimation(reduceMotion ? nil : going ? Theme.Motion.hover : Theme.Motion.unfold) {
            moved = going ? (back ? width : -width) : 0
            coast = 0
        } completion: {
            guard turn == self.turn, phase == .leaving || phase == .returning else { return }
            phase = .idle
            guard going else { return }
            if back { state.goBack() } else { state.goForward() }
            // The next page fades in at its own place (`PageArrival`).
            moved = 0
        }
    }

    /// The filter chips and other strips keep their own sideways scroll.
    private func scrollsSideways(at event: NSEvent) -> Bool {
        var view = event.window?.contentView?.hitTest(event.locationInWindow)
        while let up = view {
            if let scroll = up as? NSScrollView, (scroll.documentView?.frame.width ?? 0) > scroll.contentView.bounds.width + 1 { return true }
            view = up.superview
        }
        return false
    }
}

/// The window's one search field, on the pages that have a list to search. Going from one list to
/// another keeps the same field; only a page without a list takes it away.
private struct PageSearch: ViewModifier {
    let prompt: LocalizedStringKey?
    @Binding var text: String

    @ViewBuilder
    func body(content: Content) -> some View {
        if let prompt {
            content.searchable(text: $text, prompt: Text(prompt))
                .modifier(FindShortcut())
        } else {
            content
        }
    }
}

/// ⌘F goes to the search field.
private struct FindShortcut: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) { content.modifier(Focus()) } else { content }
    }

    @available(macOS 15.0, *)
    private struct Focus: ViewModifier {
        @FocusState private var searching: Bool
        func body(content: Content) -> some View {
            content
                .searchFocused($searching)
                .background {
                    Button("Search") { searching = true }
                        .keyboardShortcut("f", modifiers: .command)
                        .opacity(0)
                        .accessibilityHidden(true)
                }
        }
    }
}

/// A page's own settings in a column beside it, opened from the toolbar: the switches sit next
/// to the list they change rather than on a second page of the same name.
///
/// One inspector for the window, whatever the page. It used to be attached per page, inside the
/// view that is rebuilt on every selection: going from one list with settings to the other tore
/// down one inspector while the next was put up, and AppKit threw on the toolbar item they both
/// add ("NSToolbar already contains an item"), which ended the app.
private struct PageSettings: ViewModifier {
    @ObservedObject var state: AppState

    private var tab: MainWindow.Tab { state.requestedTab }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func toggleSettings() { MainWindow.toggleSettings(state, animate: !reduceMotion) }

    func body(content: Content) -> some View {
        HStack(spacing: 0) {
            content
                .frame(width: state.frozenListWidth)
                .background {
                    GeometryReader { geometry in
                        Color.clear
                            .onAppear { MainWindow.listWidth = geometry.size.width }
                            .onChange(of: geometry.size.width) { MainWindow.listWidth = geometry.size.width }
                    }
                }
            if state.pageSettingsShown, let section = tab.settings {
                HStack(spacing: 0) {
                    Divider()
                    SettingsList(section: section)
                        .id(section)
                        .frame(width: MainWindow.inspectorWidth)
                }
                // Uncovered from the leading edge while the window grows; its full width otherwise.
                .frame(minWidth: state.frozenListWidth == nil ? MainWindow.columnWidth : 0,
                       maxWidth: MainWindow.columnWidth, alignment: .leading)
                .clipped()
                .transition(.move(edge: .trailing))
            }
        }
        // A page without settings, chosen while they were open: it stays at its edge as the window shrinks.
        .frame(maxWidth: .infinity, alignment: .leading)
            .toolbar {
                if tab.settings != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button(action: toggleSettings) {
                            Label("Settings", systemImage: "slider.horizontal.3")
                        }
                        .help("Settings")
                        .keyboardShortcut("i", modifiers: [.command, .option])
                    }
                }
            }
    }
}

/// The page follows the sidebar both ways. By default macOS lays the page out only once the opening
/// sidebar has come to rest, so its width dropped by the whole sidebar in a single frame.
private struct SidebarMotion: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Probe() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class Probe: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            var view: NSView? = superview
            while let up = view, !((up as? NSSplitView)?.delegate is NSSplitViewController) { view = up.superview }
            ((view as? NSSplitView)?.delegate as? NSSplitViewController)?.splitViewItems.first?.collapseBehavior = .useConstraints
            // The pages fade out under the toolbar (`softScrollEdges`); its own background would cut them.
            if #available(macOS 26.0, *) { window?.titlebarAppearsTransparent = true }
        }
    }
}
