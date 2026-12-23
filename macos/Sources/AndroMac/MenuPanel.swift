// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The menu bar panel: made for a glance. What each phone is doing right now, the controls that
/// belong to a phone in the next room, and the last few notifications. Search, long lists and the
/// settings — including which of battery, clipboard, notifications and media sync at all — live in
/// a separate window ([MainWindow]): what syncs is decided once, not at every glance.
struct MenuPanel: View {
    /// Closes the menu bar panel the way a click outside does, so the icon is ready for the next click.
    @Environment(\.dismiss) private var dismiss
    @State private var panelAnchor = MenuAnchor.Box()

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var state: AppState
    @ObservedObject private var history = NotificationHistory.shared

    @ObservedObject private var updates = UpdateCheck.shared
    @ObservedObject private var updater = Updater.shared
    @ObservedObject private var calls = BluetoothCalls.shared
    @ObservedObject private var clips = ClipboardHistory.shared
    /// The clipboard row that was just copied, for its check mark.
    @State private var copiedClip: String?
    /// The clipboard row unfolded to its whole text; one at a time.
    /// ANDROMAC_DEMO_PANEL=open starts a demo with the newest copy unfolded and the
    /// notifications grown, for the screenshots of both.
    @State private var openClip: String? = DemoMode.panelOpen ? "last" : nil
    /// Sections grown in place to their whole list, scrolling at the screen edge.
    @State private var allClips = false
    @State private var allNotifications = DemoMode.panelOpen
    /// The notifications unfolded to their whole text; each stays open until it is folded.
    @State private var openRows: Set<String> = []
    @State private var lastOpened: String?
    /// Notification stacks the user opened, by their newest entry.
    @State private var openStacks: Set<String> = []

    // Offscreen captures render once, so seed the requested state before layout.
    init() {
        guard DemoMode.isOn else { return }
        let history = NotificationHistory.shared
        switch ProcessInfo.processInfo.environment["ANDROMAC_DEMO_PANEL"] {
        case "photo":
            _openRows = State(initialValue: Set([history.entries.first { $0.image != nil }?.id].compactMap { $0 }))
            _allNotifications = State(initialValue: true)
        case "detail", "animate":
            _openRows = State(initialValue: Set([(history.entries.first { !$0.buttons.isEmpty } ?? history.entries.first)?.id].compactMap { $0 }))
            if ProcessInfo.processInfo.environment["ANDROMAC_DEMO_PANEL"] == "detail" {
                _openClip = State(initialValue: "last")
            }
        case "stack":
            if let stack = history.menuStacks.first(where: { $0.entries.count > 1 }) {
                _openStacks = State(initialValue: [stack.id])
            }
        case "grow": _allNotifications = State(initialValue: true)
        case "growboth":
            _allNotifications = State(initialValue: true)
            _allClips = State(initialValue: true)
        default: break
        }
    }

    private let recentCount = 3
    /// How tall the panel may grow: well short of the screen's bottom, as Control Center's menus
    /// stop, and the lists scroll inside it from there.
    @State private var visibleHeight = NSScreen.main?.visibleFrame.height ?? .infinity
    /// Three quarters of the screen while both lists are folded; a grown list takes the panel
    /// further down, still short of the screen's bottom. At 0.75 a grown list had no room left.
    /// The same when a tall phone section (Sound opened, a player, a switcher) leaves the two lists
    /// too little: the last one was cut off at the panel's foot.
    private var screenHeight: CGFloat {
        // Something opened to be read gets almost all of it; the panel grows down, so nothing moves.
        if openClip != nil || !openRows.isEmpty { return visibleHeight * 0.97 }
        let tall = allClips || allNotifications || visibleHeight * 0.75 - deviceHeight < 320
        return visibleHeight * (tall ? 0.9 : 0.75)
    }
    @State private var deviceHeight: CGFloat = 0
    private static let chromeBleed: CGFloat = 28
    private static let clipPoolSize = 20
    /// How far a row's highlight reaches past the text column (`hoverHighlight`).
    private static let highlightBleed = Theme.highlightBleed
    /// Quick and smooth, close to the system's own disclosure.
    /// Notification Center's own motion: a spring that settles without a visible bounce.
    fileprivate static let unfold = Theme.Motion.unfold

    private var isPaired: Bool { Store.shared.isPaired }

    var body: some View {
        // One surface: sections are set apart by space and a hairline, never by plates, and every
        // row starts at the same inset from the panel's edge.
        // Whole points: the window follows this height, and a fractional one sent AppKit into a
        // constraint loop that aborts the app.
        WholePoints(maxHeight: screenHeight) {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            // Only when it says something the device list cannot: the app is not paired yet, or the
            // listener itself is down. Otherwise every phone reports its own state one row below,
            // and repeating it here was the same sentence twice.
            if !isPaired || !state.status.isLive { status }
            if let release = updates.available { update(release) }
            else if let device = state.focusedDevice, let phone = device.appVersion,
                    let side = Self.older(mac: UpdateCheck.current, phone: phone) {
                versionMismatch(side, device: device, phone: phone)
            }
            // Mirroring into a Notification Center that refuses us is the quietest failure the app
            // has, so it is said here, once, with the switch one click away.
            if state.notificationsAuthorized == false { notificationsOff }
            if calls.busy {
                CallCard()
                if let error = calls.error { Text(error).font(Theme.Font.label).foregroundStyle(.red) }
                Divider()
            }

            if isPaired {
                DeviceList()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { deviceHeight = $0 }
                Divider()
                let pool = clipPool
                let layout = pool.rows.first { $0.id == openClip }.map { ClipRow.Layout($0.text, room: clipRoom) }
                let stacks = history.menuStacks
                let shown = shownStacks(stacks)
                let heights = listHeights(clipCount: pool.rows.count, open: layout, shown: shown)
                clipboard(pool.rows, count: pool.count, layout: layout, height: heights.clips).layoutPriority(-1)
                Divider()
                notifications(stacks, shown: shown, height: heights.notifications).layoutPriority(-1)
            } else {
                onboarding
            }
            // Paired, the phone's menu includes Settings; a second Settings at the foot repeated it.
            if !isPaired {
                Divider()
                Button { state.showMainWindow(.setting(.general)) } label: {
                    Text("AndroMac Settings…")
                        .font(Theme.Font.body)
                        .frame(maxWidth: .infinity, minHeight: Theme.Size.panelRow, alignment: .leading)
                        .contentShape(Rectangle())
                        .hoverHighlight()
                }
                .buttonStyle(.plain)
            }
        }
        .padding(Theme.panelInset)
        // Pinned to the top: the window takes its new height at once when a section opens, and
        // centred content jumped down before it animated. Pinned, it unfolds downwards.
        .frame(width: Theme.panelWidth)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        // A click that opens a window closes the panel, as a click outside it does; left up, it
        // covered the window it had just opened.
        .background(alignment: .topLeading) {
            MenuAnchor(box: panelAnchor).frame(width: 0, height: 0)
        }
        .onReceive(NotificationCenter.default.publisher(for: AppState.closePanel)) { _ in
            // A MenuBarExtra window is owned by AppKit, outside SwiftUI's dismiss presentation.
            if let window = panelAnchor.view?.window, !window.styleMask.contains(.titled) {
                window.close()
            } else {
                dismiss()
            }
        }
        // On 26+ MenuBarExtra supplies the glass, including the window edges. A second
        // material over it mutes the desktop colours and the reflections on the controls.
        .background {
            if #unavailable(macOS 26) {
                Rectangle().fill(.regularMaterial)
                    .padding(-Self.chromeBleed)
                    .allowsHitTesting(false)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: state.headline)
        // The next glance starts folded: a list grown last time made the panel run off the screen.
        .onDisappear(perform: resetPanel)
        // MenuBarExtra may order out the window without dismantling its SwiftUI tree.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification)) { note in
            guard let window = panelAnchor.view?.window, note.object as? NSWindow === window,
                  !window.isVisible else { return }
            resetPanel()
        }
        // Opening the panel is the Mac-side "app opened" moment; the check itself is opt-in and daily.
        // The panel lists what is new, so what arrived up to its closing has been seen.
        .onDisappear { history.markSeen() }
        .onAppear {
            history.markSeen()
            NotificationCenter.default.post(name: .resetPanelSwipe, object: nil)
            if let screen = panelAnchor.view?.window?.screen {
                visibleHeight = screen.visibleFrame.height
            }
            guard !DemoMode.isOn else { return }
            NotificationMirror.shared.refreshAuthorization()
            updates.checkIfDue()
            // Android cannot push a copy on its own, so opening the panel is when the Mac asks.
            Task { await ClipboardWatcher.shared.requestFromPhones() }
            if !state.devices.isEmpty { BluetoothCalls.shared.phoneArrived() }
        }
        // Dropping files onto the panel is the second way to send (PROTOCOL §5, sender rules).
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            // The focused phone, and only if it advertises the capability (PROTOCOL §5).
            guard let peer = FileSending.destination else { return false }
            Task {
                var urls: [URL] = []
                for provider in providers {
                    let url: URL? = await withCheckedContinuation { done in
                        _ = provider.loadObject(ofClass: URL.self) { url, _ in done.resume(returning: url) }
                    }
                    if let url { urls.append(url) }
                }
                // Together, so one refused file is said once and nothing is dropped in silence.
                if !urls.isEmpty { FileSending.send(urls, to: peer) }
            }
            return true
        }
    }

    // MARK: files

    /// A transfer in flight, under the clipboard row it was started from.
    private struct TransferRow: View {
        @ObservedObject private var transfer = FileTransfer.shared

        var body: some View {
            if let p = transfer.progress {
                HStack(spacing: Theme.Space.small) {
                    Image(systemName: p.outgoing ? "arrow.up.doc" : "arrow.down.doc")
                        .font(Theme.Font.label)
                        .foregroundStyle(.secondary)
                    Text(p.name)
                        .font(Theme.Font.label)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: Theme.Space.tight)
                    Text(p.waiting ? String(localized: "Waiting for phone") : String(localized: "\(p.percent)%"))
                        .font(Theme.Font.label.monospacedDigit())
                        .foregroundStyle(.secondary)
                    QuietButton(String(localized: "Cancel")) { transfer.cancel() }
                }
            }
        }
    }

    // MARK: update

    /// Only while a newer release is known. Clicking installs it — download, checksum, swap and
    /// restart — or opens the release page when this release publishes no macOS build.
    enum OlderSide { case mac, phone }

    /// Which side runs the older AndroMac, by release number alone: two builds of one release
    /// speak the same protocol.
    static func older(mac: AppVersion, phone: AppVersion) -> OlderSide? {
        let m = (mac.major, mac.minor, mac.patch), p = (phone.major, phone.minor, phone.patch)
        if m == p { return nil }
        return m < p ? .mac : .phone
    }

    /// The two apps ship together; one left behind may lack what the other sends. One click
    /// updates whichever is behind: here, or on the phone through its own updater.
    private func versionMismatch(_ side: OlderSide, device: AppState.DeviceState, phone: AppVersion) -> some View {
        HStack(spacing: Theme.Space.small) {
            Image(systemName: "exclamationmark.arrow.circlepath")
                .font(Theme.Font.label)
                .foregroundStyle(.orange)
            Text(side == .phone
                 ? String(localized: "The phone runs AndroMac \(phone.description)")
                 : String(localized: "This Mac runs an older AndroMac than the phone"))
                .font(Theme.Font.label)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Button("Update") {
                if side == .mac {
                    Task { await UpdateCheck.shared.checkNow(manual: true) }
                } else {
                    let id = device.id
                    Task { await Server.shared.send(["t": "update_now"], to: id) }
                }
            }
            .controlSize(.small)
        }
        .help(side == .phone ? "Update AndroMac on the phone" : "Update AndroMac on this Mac")
    }

    private func update(_ release: Release) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            Button {
                if Updater.canInstall(release) { UpdateWindow.show(release) } else { NSWorkspace.shared.open(release.url) }
            } label: {
                HStack(spacing: Theme.Space.small) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable().frame(width: Theme.Size.headerIcon, height: Theme.Size.headerIcon)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("AndroMac \(release.displayName) is available")
                            .font(Theme.Font.heading)
                            .lineLimit(1)
                        Text(updater.phase.line ?? String(localized: "See what’s new and install"))
                            .font(Theme.Font.label)
                            .foregroundStyle(updater.phase.failed ? AnyShapeStyle(.red) : AnyShapeStyle(Theme.detail))
                            .monospacedDigit()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    SectionChevron()
                }
                .padding(.vertical, Theme.highlightBleed)
                .contentShape(Rectangle())
                .hoverHighlight()
            }
            .buttonStyle(.plain)
            .padding(.vertical, -Theme.highlightBleed)
            if case .downloading(let percent) = updater.phase {
                ProgressView(value: Double(percent), total: 100).controlSize(.small).accessibilityHidden(true)
            }
            Divider()
        }
        .padding(.top, Theme.Space.tight)
    }

    /// Shown while macOS has notifications turned off for AndroMac. Click opens the pane.
    private var notificationsOff: some View {
        Button {
            if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
        } label: {
            HStack(spacing: Theme.Space.small) {
                Image(systemName: "bell.slash")
                    .font(Theme.Font.label)
                    .foregroundStyle(.orange)
                Text("Notifications are off for AndroMac")
                    .font(Theme.Font.label)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(Theme.Font.caption.weight(.semibold))
                    .foregroundStyle(Theme.detail)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Open Notification settings")
    }


    // MARK: status

    private var status: some View {
        HStack(spacing: Theme.Space.small) {
            // A still dot. It used to pulse forever while looking for the phone, which put permanent
            // motion in the corner of the screen for a state that is usually not the user's problem
            // to solve — and the headline right next to it already says "Waiting for phone". Colour
            // carries the state; nothing here moves.
            Circle()
                .fill(state.indicatorColor)
                .frame(width: Theme.Size.statusDot, height: Theme.Size.statusDot)
            VStack(alignment: .leading, spacing: 1) {
                Text(state.headline)
                    .font(Theme.Font.heading)
                    .lineLimit(1)
                if let sub = state.subheadline {
                    Text(sub)
                        .font(Theme.Font.label)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: connection guide

    /// While unpaired the panel turns into a setup surface. Toggles and lists are meaningless at
    /// this stage; the user's only job is to connect.
    private var onboarding: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            HStack(spacing: Theme.Space.small) {
                Text("Connect a phone").font(Theme.Font.heading)
                Spacer(minLength: 0)
                GlassMenuButton(symbol: "ellipsis", label: String(localized: "More")) {
                    Self.appMenuItems(state)
                }
            }
            PhoneAppCode().padding(.bottom, Theme.Space.tight)
            PairSteps()
        }
    }

    // MARK: clipboard

    /// The last three copies, the phone's newest first, either direction; the chevron grows the
    /// section in place to the last twenty. A click on a row unfolds its whole text,
    /// with Copy and Open link above it; the copy button on the row copies at once, and so does ⌘C
    /// for the newest. Sending goes by itself, so no row carries a Send button.
    private func clipboard(_ rows: [Clip], count: Int, layout: ClipRow.Layout?, height: CGFloat) -> some View {
        let header = sectionHeader("Clipboard", count: count == 0 ? nil : count, hidden: count - rows.count, grown: $allClips,
                                   clearAll: count == 0 ? nil : { Self.confirmClearClipboard() }) {
            state.showMainWindow(.clipboard)
        }
        return VStack(alignment: .leading, spacing: Theme.Space.tight) {
            if rows.isEmpty {
                header
                Text("Nothing copied yet")
                    .font(Theme.Font.label)
                    .foregroundStyle(.secondary)
                    .frame(height: ClipRow.foldedHeight)
            } else {
                grownList(height, header: header, focus: openClip.map { Self.above + $0 }, anchor: .top) {
                    ForEach(rows, id: \.id) { clip in
                        ClipRow(text: clip.text, direction: clip.direction, date: clip.date,
                                layout: openClip == clip.id ? layout : nil,
                                copied: copiedClip == clip.id,
                                onToggle: {
                                    toggle($openClip, clip.id)
                                    if openClip != nil { withAnimation(reduceMotion ? nil : Self.unfold) { allClips = true } }
                                },
                                onCopy: { copy(clip) },
                                onOpenHistory: { state.showMainWindow(.clipboard) },
                                onRemove: { withAnimation(reduceMotion ? nil : Self.unfold) { remove(clip) } })
                            .transition(.opacity.combined(with: .scale(scale: 0.96)))
                            // Half a row above it, for the list's faded edge: what an opened one scrolls to.
                            .background(alignment: .top) {
                                Color.clear.frame(height: ClipRow.foldedHeight / 2)
                                    .id(Self.above + clip.id)
                                    .alignmentGuide(.top) { $0[.bottom] }
                            }
                    }
                }
            }
            TransferRow()
        }
        .background {
            // ⌘C while the panel is open copies the unfolded row, else the phone's last clipboard.
            Button("Copy") { clipPool.rows.first { $0.id == openClip ?? "last" }.map(copy) }
                .keyboardShortcut("c")
                .disabled(state.lastClipboard.isEmpty && openClip == nil)
                .opacity(0)
                .accessibilityHidden(true)
        }
    }

    private static let above = "above "
    private typealias Clip = (id: String, text: String, direction: ClipboardHistory.Direction, date: Date?)

    /// The phone's last clipboard, then the copies before it from the history.
    private var clipPool: (rows: [Clip], count: Int) {
        let last = state.lastClipboard
        let lastDate = last.isEmpty ? nil : clips.entries.first { $0.text == last }?.date
        var rows: [Clip] = last.isEmpty ? [] : [("last", last, .received, lastDate)]
        let visible = allClips ? Self.clipPoolSize : recentCount
        // The header counts collapsed rows, but only visible rows need UUID strings.
        var count = rows.count
        for entry in clips.entries where entry.text != last {
            if count < visible {
                rows.append((entry.id.uuidString, entry.text, entry.direction, entry.date))
            }
            count += 1
            if count == Self.clipPoolSize { break }
        }
        return (rows, count)
    }

    /// Back onto the Mac clipboard WITHOUT sending it to the phone again (see `restore`).
    private func copy(_ clip: Clip) {
        Task {
            await ClipboardWatcher.shared.restore(clip.text)
            copiedClip = clip.id
            try? await Task.sleep(for: .milliseconds(1200))
            if copiedClip == clip.id { copiedClip = nil }
        }
    }

    /// Out of the panel and the history; the phone keeps its own clipboard.
    private func remove(_ clip: Clip) {
        if openClip == clip.id { openClip = nil }
        for entry in clips.entries where entry.text == clip.text { clips.remove(entry) }
        if clip.id == "last", let id = state.focusedDevice?.id {
            state.update(deviceID: id, name: state.focusedDevice?.name ?? "") { $0.lastClipboard = "" }
        }
    }

    private func resetPanel() {
        guard !DemoMode.panelOpen else { return }
        NotificationCenter.default.post(name: .resetPanelSwipe, object: nil)
        allClips = false
        allNotifications = false
        openClip = nil
        openRows.removeAll()
        lastOpened = nil
        openStacks.removeAll()
    }

    /// A binding, not `inout`: an inout argument is written back after the function returns,
    /// outside `withAnimation`, and the row then opened without any animation.
    private func toggle(_ open: Binding<String?>, _ id: String) {
        withAnimation(reduceMotion ? nil : Self.unfold) {
            open.wrappedValue = open.wrappedValue == id ? nil : id
        }
    }


    /// As the Wi-Fi menu's Other Networks: the whole title row grows the list in place and folds
    /// it again, its chevron turning down. A section with nothing more to show opens its page in
    /// the window instead; either way the window is in the row's context menu.
    private func sectionHeader(_ title: LocalizedStringKey, count: Int? = nil, hidden: Int,
                               grown: Binding<Bool>, clearAll: (() -> Void)? = nil,
                               openWindow: @escaping () -> Void) -> some View {
        let grows = hidden > 0 || grown.wrappedValue
        return HoverReveal { hovered in Button {
            if grows { withAnimation(reduceMotion ? nil : Self.unfold) { grown.wrappedValue.toggle() } }
            else { openWindow() }
        } label: {
            HStack(spacing: Theme.Space.small) {
                SectionTitle(title, count: count)
                SectionChevron(open: grown.wrappedValue)
            }
            .contentShape(Rectangle())
            .hoverHighlight()
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Open in window", systemImage: "macwindow", action: openWindow)
            if let clearAll {
                Divider()
                Button("Clear All", systemImage: "trash", role: .destructive, action: clearAll)
            }
        }
        .accessibilityLabel(Text(title))
        .accessibilityHint(grows ? (grown.wrappedValue ? Text("Show less") : Text("Show more")) : Text("Open in window"))
        .accessibilityAction(named: Text("Clear All")) { clearAll?() }
        // Just before the chevron, over the row: nothing beside it moves when it opens. Only under
        // the pointer, as in Notification Center.
        .overlay(alignment: .trailing) {
            if let clearAll, hovered || DemoMode.swiped {
                ClearCorner(all: true, pinned: .trailing, action: clearAll)
                    .padding(.trailing, Theme.Size.capsule + Theme.Space.tight)
                    .transition(.opacity)
            }
        }
        }
    }

    /// Keep an explicit ideal height even on subsequent menu openings.
    private func grownList(_ height: CGFloat, header: some View, focus: String?, anchor: UnitPoint? = nil, @ViewBuilder rows: () -> some View) -> some View {
        GrownList(height: min(height, screenHeight), header: header, rows: rows(), focus: focus, anchor: anchor)
    }

    // MARK: notifications

    private typealias Stack = NotificationHistory.Stack

    /// The rows a stack shows: all of them once opened, else its newest.
    private func rows(of stack: Stack) -> [NotificationHistory.Entry] {
        openStacks.contains(stack.id) ? stack.entries : [stack.top]
    }

    private static let stackLineHeight: CGFloat = 28

    /// How many cards a closed stack holds under the one it shows.
    private func stacked(_ stack: Stack, _ entry: NotificationHistory.Entry) -> Int {
        openStacks.contains(stack.id) || entry.id != stack.top.id ? 0 : stack.entries.count - 1
    }

    private func setStack(_ id: String, open: Bool) {
        withAnimation(reduceMotion ? nil : Self.unfold) {
            if open { openStacks.insert(id) } else { openStacks.remove(id) }
            // Opening a stack opens the section too, as its header's chevron does.
            if open { allNotifications = true }
        }
    }

    private typealias ShownStack = (stack: Stack, layouts: [NotificationRow.Layout])

    private func shownStacks(_ all: [Stack]) -> [ShownStack] {
        return all.prefix(allNotifications ? all.count : recentCount).map { stack in
            (stack: stack, layouts: rows(of: stack).map {
                NotificationRow.Layout($0, open: openRows.contains($0.id), stacked: stacked(stack, $0), room: cardRoom)
            })
        }
    }

    /// What the two lists share. Everything else in the panel: the phone, two dividers, the two section titles.
    private var listRoom: CGFloat {
        screenHeight - 2 * Theme.panelInset - deviceHeight
            - 4 * Theme.Space.small - 2 - 2 * (Theme.Size.sectionTitle + Theme.Space.tight)
    }

    /// An opened clip's text takes what the screen has left beside one notification.
    private var clipRoom: CGFloat { min(max(listRoom - 2 * ClipRow.foldedHeight - 80, 120), 320) }

    /// An opened notification fits its list whole, title to buttons, beside the clipboard's three
    /// rows and clear of the list's faded edges. Longer text scrolls inside the card.
    private var cardRoom: CGFloat { min(listRoom - 3 * ClipRow.foldedHeight - ClipRow.foldedHeight, 420) }

    /// What each list needs, then shared out within the panel's height.
    private func listHeights(clipCount: Int, open: ClipRow.Layout?, shown: [ShownStack]) -> (clips: CGFloat, notifications: CGFloat) {
        let clips = clipCount == 0 ? 0 : CGFloat(clipCount - 1) * ClipRow.foldedHeight + (open?.height ?? ClipRow.foldedHeight)
        let notifications = shown.reduce(CGFloat(0)) { sum, group in
            sum + group.layouts.reduce(CGFloat(0)) { $0 + $1.height }
                + (openStacks.contains(group.stack.id) ? Self.stackLineHeight : 0)
        }
        let budget = listRoom
        guard clips + notifications > budget, budget > 0 else { return (clips, notifications) }
        // Notification cards are three times a clipboard row's height and carry more, so the
        // clipboard keeps a quarter of the room (four rows or so) and the notifications the rest;
        // either takes what the other leaves. Not grown, its three rows are shown whole.
        // An opened clip keeps its whole height and a row more, for the list's faded edges.
        let clipShare = min(clips, max(allClips ? budget / 4 : min(clips, budget / 2), open.map { $0.height + ClipRow.foldedHeight } ?? 0, budget - notifications))
        return (clipShare, budget - clipShare)
    }

    private func notifications(_ all: [Stack], shown: [ShownStack], height: CGFloat) -> some View {
        // Clear All takes what the panel shows; older notifications stay in the window.
        let header = sectionHeader("Notifications", count: history.entries.isEmpty ? nil : history.entries.count, hidden: all.count - shown.count, grown: $allNotifications,
                                   clearAll: all.isEmpty ? nil : { clearAll(all) }) {
            state.showMainWindow(.notifications)
        }
        return VStack(alignment: .leading, spacing: Theme.Space.tight) {
            if shown.isEmpty {
                header
                Text(history.entries.isEmpty ? LocalizedStringKey("No notifications yet") : "No new notifications")
                    .font(Theme.Font.label)
                    .foregroundStyle(.secondary)
                    .frame(height: ClipRow.foldedHeight)
            } else {
                grownList(height, header: header, focus: lastOpened) {
                    ForEach(shown, id: \.stack.id) { group in
                        let stack = group.stack
                        if openStacks.contains(stack.id) {
                            stackLine(stack).transition(.opacity)
                        }
                        ForEach(Array(group.layouts.enumerated()), id: \.element.entry.id) { index, layout in
                            let entry = layout.entry
                            NotificationRow(layout: layout,
                                            onToggle: {
                                                withAnimation(reduceMotion ? nil : Self.unfold) {
                                                    if openRows.remove(entry.id) == nil {
                                                        openRows.insert(entry.id)
                                                        lastOpened = entry.id
                                                        allNotifications = true
                                                        // Its room goes to the card just opened.
                                                        openClip = nil
                                                    } else {
                                                        lastOpened = nil
                                                    }
                                                }
                                            },
                                            // Animated here too, or the panel's height jumped while the rows slid.
                                            onRemove: { withAnimation(reduceMotion ? nil : Self.unfold) {
                                                openRows.remove(entry.id)
                                                // A folded stack goes whole, as Clear on one does in
                                                // Notification Center.
                                                if stacked(stack, entry) > 0 {
                                                    history.remove(ids: Set(stack.entries.map(\.id)))
                                                } else {
                                                    // The stack goes by its oldest entry; without
                                                    // that one it stays open under the next.
                                                    if entry.id == stack.id, stack.entries.count > 1, openStacks.remove(stack.id) != nil {
                                                        openStacks.insert(stack.entries[stack.entries.count - 2].id)
                                                    }
                                                    history.remove(ids: [entry.id])
                                                }
                                            } },
                                            onOpenStack: { setStack(stack.id, open: true) })
                            // Each card slides out from under the one above it, and back in, as a
                            // Notification Center stack opens: one card's travel, not the whole
                            // stack's, so they never pass behind the stacks below.
                            .zIndex(-Double(index))
                            .transition(index == 0 ? .opacity.combined(with: .scale(scale: 0.96)) : .asymmetric(
                                insertion: .offset(y: -layout.transitionHeight)
                                    .combined(with: .scale(scale: 0.94, anchor: .top))
                                    .combined(with: .opacity),
                                removal: .offset(y: -layout.transitionHeight)
                                    .combined(with: .scale(scale: 0.94, anchor: .top))
                                    .combined(with: .opacity)))
                        }
                    }
                }
                .animation(reduceMotion ? nil : Self.unfold, value: shown.map(\.stack.top.id))
                .animation(reduceMotion ? nil : Self.unfold, value: openStacks)
            }
        }
    }

    /// Everything the panel lists. When that is the whole history it asks first, as the menu does.
    private func clearAll(_ all: [Stack]) {
        let ids = Set(all.flatMap { $0.entries.map(\.id) })
        if ids.count == history.entries.count { Self.confirmClearHistory() } else {
            withAnimation(reduceMotion ? nil : Self.unfold) { history.remove(ids: ids) }
        }
    }

    private static func confirmClearHistory() {
        confirmClear(String(localized: "Clear the notification history?")) { NotificationHistory.shared.clear() }
    }

    private static func confirmClearClipboard() {
        confirmClear(String(localized: "Clear the clipboard history?")) { AppState.shared.clearClipboard() }
    }

    private static func confirmClear(_ question: String, _ clear: () -> Void) {
        let alert = NSAlert()
        alert.messageText = question
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.addButton(withTitle: String(localized: "Clear")).hasDestructiveAction = true
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        withAnimation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : unfold, clear)
    }

    private func stackLine(_ stack: Stack) -> some View {
        StackTitle(app: stack.entries[0].app) { setStack(stack.id, open: false) } onClear: {
            withAnimation(reduceMotion ? nil : Self.unfold) {
                openStacks.remove(stack.id)
                history.remove(ids: Set(stack.entries.map(\.id)))
            }
        }
        .frame(height: Self.stackLineHeight)
    }

    /// `settings: false` inside the main window.
    /// The menu bar icon's right click: the phone's quick actions without opening the panel, then the app's.
    static func statusMenuItems(_ state: AppState) -> [PanelMenu.Item] {
        guard Store.shared.isPaired else { return appMenuItems(state) }
        var items: [PanelMenu.Item] = []
        if let live = state.focusedDevice {
            let mirror = ScreenMirror.shared, id = live.id, busy = mirror.phase(live.id).busy
            let mirroring = mirror.isMirroring(id), sound = mirror.isPlayingSound(of: id)
            items = [
                .header([live.name, live.battery.map { String(localized: "\($0.level)%") }].compactMap { $0 }.joined(separator: " · ")),
                .action(String(localized: "Ring this phone"), symbol: "bell.and.waves.left.and.right", enabled: live.caps.contains("find_phone")) {
                    Task { await Server.shared.send(["t": "find_phone"], to: id) }
                },
                .action(String(localized: "Open messages"), symbol: "message", enabled: live.caps.contains("sms")) { state.showMessages(for: id) },
                .action(String(localized: "Send files…"), symbol: "folder", enabled: live.caps.contains("file")) { FileSending.choose(for: id) },
                .action(mirroring ? String(localized: "Stop mirroring") : String(localized: "Mirror this phone's screen"),
                        symbol: mirroring ? "stop.circle" : "rectangle.on.rectangle", enabled: !busy) {
                    mirror.toggle(deviceID: id, host: live.host, title: live.name)
                },
                .action(sound ? String(localized: "Stop the phone’s sound") : String(localized: "Play the phone’s sound here"),
                        symbol: sound ? "speaker.slash" : "hifispeaker", enabled: !busy && (sound || !mirroring)) {
                    mirror.toggleSound(of: id, host: live.host, title: live.name)
                },
            ]
            if let system = live.controls.system {
                items.append(.submenu(String(localized: "Ringer"), symbol: "speaker.wave.2", PhoneControls.ringerItems(deviceID: id, system: system)))
            }
            if live.caps.contains("disconnect") {
                items.append(.action(String(localized: "Disconnect"), symbol: "xmark.circle") { Task { await Server.shared.hangUp(id) } })
            }
        } else if let id = state.focusedDeviceID ?? Store.shared.pairedDevices.first?.id {
            items = [
                .header(Store.shared.pairedDevices.first { $0.id == id }?.name ?? String(localized: "Phone")),
                .action(String(localized: "Connect"), symbol: "arrow.clockwise") { Task { await Server.shared.setAutoConnect(true, for: id) } },
            ]
        }
        return items + [.header("AndroMac")] + appMenuItems(state)
    }

    static func appMenuItems(_ state: AppState, settings: Bool = true) -> [PanelMenu.Item] {
        var items: [PanelMenu.Item] = [
            .action(String(localized: "Open window"), symbol: "macwindow") {
                state.showMainWindow(state.requestedTab)
            },
        ]
        if settings {
            items.append(.action(String(localized: "Settings…"), symbol: "gearshape") { state.showSettings() })
        }
        if Store.shared.isPaired {
            items.append(.submenu(String(localized: "Mute all notifications"), symbol: "bell.slash", Snooze.options.map { option in
                .action(option.label, symbol: option == .off ? "bell" : "bell.slash") { option.select() }
            }))
        }
        let history = NotificationHistory.shared
        if Store.shared.isPaired, !history.entries.isEmpty {
            items.append(.action(String(localized: "Clear notification history"), symbol: "trash", destructive: true) {
                confirmClearHistory()
            })
        }
        return items + [
            .separator,
            .action(String(localized: "Quit AndroMac"), symbol: "power") {
                NSApplication.shared.terminate(nil)
            },
        ]
    }
}

/// A height that animates in layout, not just on screen: `frame(height:)` hands the window its
/// final size at once, so the menu bar window jumped while the rows were still sliding. A layout's
/// animatable data is stepped every frame, and the window follows it down and up.
private struct AnimatedHeight: ViewModifier, Animatable {
    var height: CGFloat
    nonisolated var animatableData: CGFloat {
        get { height }
        set { height = newValue }
    }

    func body(content: Content) -> some View {
        // Whole points: a fractional height kept AppKit re-solving the window's constraints until
        // it gave up and aborted (the 70.5 pt crash).
        // Clipped to the height only: the rows' highlight and cards reach past the sides.
        let ideal = height.rounded()
        content.frame(minHeight: min(ideal, Theme.Size.sectionTitle + Theme.Space.tight + ClipRow.foldedHeight),
                      idealHeight: ideal, maxHeight: ideal, alignment: .top)
            .mask { Rectangle().padding(.horizontal, -Theme.highlightBleed - 8) }
    }
}

/// An opened stack's title, as Notification Center heads one: the app's name, Show Less and ×. While ×
/// is open to Clear, Show Less makes room for it and folds to its chevron.
private struct StackTitle: View {
    let app: String
    let onFold: () -> Void
    let onClear: () -> Void
    @State private var clearing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: Theme.Space.small - ClearCorner.reach) {
            // The name and the room after it fold the stack too, as on macOS.
            HStack(spacing: 0) {
                Text(app)
                    .font(Theme.Font.heading)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onFold)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(Text("Show less"))
            Button(action: onFold) {
                ZStack(alignment: .trailing) {
                    Text("Show less").fixedSize().padding(.horizontal, 9).opacity(clearing ? 0 : 1)
                    Image(systemName: "chevron.up").font(.system(size: 9, weight: .semibold))
                        .frame(width: 20, height: 20).opacity(clearing ? 1 : 0)
                }
                .frame(width: clearing ? 20 : nil, alignment: .trailing)
                .clearPill()
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Show less"))
            ClearCorner(all: false, pinned: .trailing, action: onClear) { clearing = $0 }
                .accessibilityLabel(String(localized: "Clear all from \(app)"))
                // The pill's own edge on the cards' edge below it.
                .padding(.trailing, -ClearCorner.reach)
        }
        .animation(reduceMotion ? nil : Theme.Motion.move, value: clearing)
    }
}

/// A section's rows under its title, scrolling when the window cannot grow further.
private struct GrownList<Header: View, Rows: View>: View {
    let height: CGFloat
    let header: Header
    let rows: Rows
    /// The row just opened: brought into view, clear of the faded edges.
    let focus: String?
    let anchor: UnitPoint?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Whether rows lie past the top and the bottom edge, each faded there.
    @State private var edges = ScrollEdges.Hidden()

    private static var bleed: CGFloat { Theme.highlightBleed }

    var body: some View {
        // Room at the sides inside the scroll view for the rows' highlight, which reaches past the
        // text column: the scroll view clips, and it squared the highlight's corners off.
        VStack(alignment: .leading, spacing: Theme.Space.tight) {
            header
            ScrollViewReader { list in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { rows }
                        .padding(.horizontal, Self.bleed)
                }
                .onChange(of: focus) { _, row in
                    guard let row else { return }
                    withAnimation(reduceMotion ? nil : MenuPanel.unfold) { list.scrollTo(row, anchor: anchor) }
                    // Once more when the list itself has grown: until then it had less room to show it in.
                    Task {
                        try? await Task.sleep(for: .milliseconds(450))
                        if focus == row { withAnimation(reduceMotion ? nil : Theme.Motion.hover) { list.scrollTo(row, anchor: anchor) } }
                    }
                }
            }
            .clipped()
            .padding(.horizontal, -Self.bleed)
            // Rows leaving under the title fade out instead of being cut, as the system's soft
            // scroll edge does (`scrollEdgeEffectStyle` draws nothing in a menu bar extra).
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(edges.top ? 0 : 1), .black],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: focus == nil ? 28 : ClipRow.foldedHeight / 2)
                    Color.black
                    LinearGradient(colors: [.black, .black.opacity(edges.bottom ? 0 : 1)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: focus == nil ? 32 : ClipRow.foldedHeight / 2)
                }
                // The view's own frame is the text column; the rows' cards reach past it.
                .padding(.horizontal, -Self.bleed)
            }
            .modifier(ScrollEdges(value: $edges))
            .scrollIndicators(.automatic)
            // Only the scroll-edge fixture starts away from the top.
            .defaultScrollAnchor(ProcessInfo.processInfo.environment["ANDROMAC_DEMO_MANY"] == "1" && DemoMode.panelOpen ? .center : nil)
        }
        .modifier(AnimatedHeight(height: Theme.Size.sectionTitle + Theme.Space.tight + height))
    }
}

/// An opened card's or clip's text. Longer than its room, it scrolls and fades at the edge with more
/// past it, instead of being cut through a line beside a scroll bar.
struct FadedText: View {
    let text: String
    let height: CGFloat
    @State private var edges = ScrollEdges.Hidden()

    var body: some View {
        ScrollView {
            Text(text)
                .font(Theme.Font.body)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        // Text that fits leaves the scroll to the list around it.
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.never)
        .modifier(ScrollEdges(value: $edges))
        .mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(edges.top ? 0 : 1), .black], startPoint: .top, endPoint: .bottom).frame(height: 24)
                Color.black
                LinearGradient(colors: [.black, .black.opacity(edges.bottom ? 0 : 1)], startPoint: .top, endPoint: .bottom).frame(height: 24)
            }
        }
        .frame(height: height)
    }
}

/// Which edges have rows past them. macOS 14 has no scroll geometry; there the edges stay sharp.
private struct ScrollEdges: ViewModifier {
    struct Hidden: Equatable { var top = false; var bottom = false }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var value: Hidden
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.onScrollGeometryChange(for: Hidden.self) { g in
                Hidden(top: g.contentOffset.y + g.contentInsets.top > 1,
                       bottom: g.contentOffset.y + g.containerSize.height < g.contentSize.height - 1)
            } action: { _, edges in
                withAnimation(reduceMotion ? nil : Theme.Motion.hover) { value = edges }
            }
        } else {
            content
        }
    }
}
