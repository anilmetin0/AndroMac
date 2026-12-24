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
    /// The panel is kept while it is closed; its clocks rest then.
    @State private var onScreen = true
    @AppStorage("muteEnd") private var muteEnd = 0.0
    /// The notifications being cleared (see `leave`).
    @State private var leaving: Set<String> = []
    /// Settings › General › Menu bar panel: the notifications beside the phone instead of under it.
    @AppStorage(PanelLayoutPicker.key) private var wide = false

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
    /// Beside the phone there is room for a list; the rest comes with its chevron, as below it.
    private static let wideCount = 12
    private static let wideClips = 5
    @State private var visibleHeight = NSScreen.main?.visibleFrame.height ?? 800
    @State private var deviceHeight: CGFloat = 0
    /// What stands above the columns: a call, an update, a warning.
    @State private var aboveHeight: CGFloat = 0
    private static let chromeBleed: CGFloat = 28
    private static let clipPoolSize = 20
    /// How far a row's highlight reaches past the text column (`hoverHighlight`).
    private static let highlightBleed = Theme.highlightBleed
    /// Quick and smooth, close to the system's own disclosure.
    /// Notification Center's own motion: a spring that settles without a visible bounce.
    fileprivate static let unfold = Theme.Motion.unfold

    private var isPaired: Bool { Store.shared.isPaired }

    private var deviceNeedsDivider: Bool { state.focusedDevice?.controls.bare ?? true }

    private static let column = Theme.panelWidth - 2 * Theme.panelInset
    /// Two columns only with a phone to put beside the notifications.
    static func width(wide: Bool) -> CGFloat {
        wide && Store.shared.isPaired ? 2 * column + 4 * Theme.panelInset + 1 : Theme.panelWidth
    }

    var body: some View {
        // One surface: sections are set apart by space and a hairline, never by plates, and every
        // row starts at the same inset from the panel's edge.
        // Whole points: the window follows this height, and a fractional one sent AppKit into a
        // constraint loop that aborts the app.
        let stacks = isPaired ? history.menuStacks : []
        let shown = shownStacks(stacks)
        let pool = clipPool(beside: shown)
        let layout = pool.rows.first { $0.id == openClip }.map { ClipRow.Layout($0.text, room: space.clipText) }
        let share = share(clipCount: pool.rows.count, open: layout, shown: shown)
        WholePoints(maxHeight: isPaired ? share.height : visibleHeight * 0.9) {
        // Still, unless Sound, a player and a call together are more than a small screen holds.
        ScrollView {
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
            else if isPaired, muteEnd > Date().timeIntervalSince1970, let status = Snooze.status { muted(status) }
            if calls.busy {
                CallCard()
                if let error = calls.error { Text(error).font(Theme.Font.label).foregroundStyle(.red) }
                Divider()
            }

            if isPaired {
                let arrangement = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: Theme.panelInset))
                    : AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.small))
                arrangement {
                    VStack(alignment: .leading, spacing: Theme.Space.small) {
                        DeviceList()
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { deviceHeight = $0 }
                        // A card above sets the section apart by itself.
                        if deviceNeedsDivider { Divider() }
                        clipboard(pool.rows, count: pool.count, layout: layout, height: share.clips)
                    }
                    // Its own height, which leaves the list what `share` gave it: a stack in a stack
                    // handed the clipboard its least and left the rest empty.
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: Self.column)
                    Divider()
                    notifications(stacks, shown: shown, height: share.notes).layoutPriority(-1)
                        .frame(width: Self.column)
                }
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("panel")).minY - Theme.panelInset } action: { aboveHeight = $0 }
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
        .coordinateSpace(.named("panel"))
        .environment(\.onScreen, onScreen)
        // Pinned to the top: the window takes its new height at once when a section opens, and
        // centred content jumped down before it animated. Pinned, it unfolds downwards.
        .frame(width: Self.width(wide: wide))
        }
        .scrollDisabled(isPaired && !share.overflows)
        .scrollIndicators(isPaired && !share.overflows ? .never : .automatic)
        .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        // A click that opens a window closes the panel, as a click outside it does; left up, it
        // covered the window it had just opened.
        .background(alignment: .topLeading) {
            PanelAnchor(box: panelAnchor).frame(width: 0, height: 0)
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
            guard let window = panelAnchor.view?.window, note.object as? NSWindow === window else { return }
            onScreen = window.isVisible
            if !onScreen { resetPanel() }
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
            onScreen = true
            guard !DemoMode.isOn else { return }
            // Nothing redraws a closed panel when a timed mute ends.
            if muteEnd > 0, !Snooze.active { muteEnd = 0 }
            NotificationMirror.shared.refreshAuthorization()
            updates.checkIfDue()
            // Android cannot push a copy on its own, so opening the panel is when the Mac asks.
            Task { await ClipboardWatcher.shared.requestFromPhones() }
            if !state.devices.isEmpty { BluetoothCalls.shared.phoneArrived() }
        }
        // Dropping files onto the panel is the second way to send (PROTOCOL §5, sender rules).
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            !DragOut.underway && FileSending.receive(providers)
        }
    }

    // MARK: files

    /// A transfer in flight, under the clipboard row it was started from.
    struct TransferRow: View {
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
    private func muted(_ status: String) -> some View {
        HStack(spacing: Theme.Space.small) {
            Image(systemName: "bell.slash").font(Theme.Font.label).foregroundStyle(.secondary)
            Text(status).font(Theme.Font.label).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 4)
            Button(Snooze.off.label) { withAnimation(reduceMotion ? nil : Self.unfold) { Snooze.off.select() } }.controlSize(.small)
        }
    }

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
        let header = sectionHeader("Clipboard", count: count == 0 ? nil : count, hidden: count - rows.count, grown: clipsGrown(of: count),
                                   clearAll: count == 0 ? nil : { Self.confirmClearClipboard() }) {
            state.showMainWindow(.clipboard)
        }
        return VStack(alignment: .leading, spacing: Theme.Space.tight) {
            // One list, empty or not: a second one in its place had a title of its own, and both showed
            // while the last row left.
            Group {
                grownList(height, header: header, grown: allClips, focus: openClip.map { Self.above + $0 }, anchor: .top) {
                    if rows.isEmpty { nothing("Nothing copied yet") }
                    ForEach(rows, id: \.id) { clip in
                        ClipRow(text: clip.text, direction: clip.direction, date: clip.date,
                                layout: openClip == clip.id ? layout : nil,
                                copied: copiedClip == clip.id,
                                onToggle: { toggle($openClip, clip.id) },
                                onCopy: { copy(clip) },
                                onOpenHistory: { state.showMainWindow(.clipboard) },
                                onRemove: { leave([clip.id]) { remove(clip) } })
                            .modifier(Leaving(on: leaving.contains(clip.id), delay: 0))
                            // The list's own height uncovers a row and covers it again.
                            .transition(.opacity)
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
            Button("Copy") { clipPool(beside: []).rows.first { $0.id == openClip ?? "last" }.map(copy) }
                .keyboardShortcut("c")
                .disabled(state.lastClipboard.isEmpty && openClip == nil)
                .opacity(0)
                .accessibilityHidden(true)
        }
    }

    private static let above = "above "
    private typealias Clip = (id: String, text: String, direction: ClipboardHistory.Direction, date: Date?)

    /// The phone's last clipboard, then the copies before it from the history.
    private func clipPool(beside shown: [ShownStack]) -> (rows: [Clip], count: Int) {
        let last = state.lastClipboard
        let lastDate = last.isEmpty ? nil : clips.entries.first { $0.text == last }?.date
        var rows: [Clip] = last.isEmpty ? [] : [("last", last, .received, lastDate)]
        // Beside a grown list or an opened card the clipboard fills its column down to the same line.
        var visible = allClips ? Self.clipPoolSize : wide ? Self.wideClips : recentCount
        if wide, !shown.isEmpty {
            let height = share(clipCount: min(clips.entries.count, Self.wideClips), open: nil, shown: shown).notes
            visible = max(visible, Int((height - deviceHeight - space.gap) / ClipRow.foldedHeight))
        }
        // The header counts collapsed rows, but only visible rows need UUID strings.
        var count = rows.count
        for entry in clips.entries where entry.text != last {
            // The one being read stays when the column gets shorter.
            if count < visible || entry.id.uuidString == openClip {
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

    /// Side by side the two lists share one height, so they grow and fold together, and a card opened
    /// to be read grows both as well. Folding takes along what is open in the list.
    private func clipsGrown(of count: Int) -> Binding<Bool> {
        Binding { (allClips || wide && !openRows.isEmpty) && count > (wide ? Self.wideClips : recentCount) }
            set: { grow(clips: $0, notifications: wide ? $0 : allNotifications) }
    }

    private func notificationsGrown(of count: Int) -> Binding<Bool> {
        Binding { (allNotifications || wide && !openRows.isEmpty) && count > (wide ? Self.wideCount : recentCount) }
            set: { grow(clips: wide ? $0 : allClips, notifications: $0) }
    }

    private func grow(clips: Bool, notifications: Bool) {
        if !clips, wide || allClips { openClip = nil }
        if !notifications, wide || allNotifications {
            openRows.removeAll()
            openStacks.removeAll()
            lastOpened = nil
        }
        allClips = clips
        allNotifications = notifications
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
                SectionChevron(open: grown.wrappedValue, lit: hovered)
            }
            // Only its buttons light up, as over a group in Notification Center.
            .contentShape(Rectangle())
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
                    // As far from the chevron's plate as Show Less is from the × on a stack.
                    .padding(.trailing, SectionChevron.glyph + Theme.Space.medium - ClearCorner.reach)
                    .transition(.opacity)
            }
        }
        }
    }

    /// Keep an explicit ideal height even on subsequent menu openings.
    private func grownList(_ height: CGFloat, header: some View, grown: Bool, focus: String?, anchor: UnitPoint? = nil, @ViewBuilder rows: () -> some View) -> some View {
        GrownList(height: height, header: header, rows: rows(), grown: grown, focus: focus, anchor: anchor)
    }

    // MARK: notifications

    private typealias Stack = NotificationHistory.Stack

    /// A card opened on its own opens its stack as well, so a newer one from the same app comes in above
    /// it instead of covering it, and the reply being typed in it. One card is no stack yet.
    private func isOpen(_ stack: Stack) -> Bool { stack.entries.count > 1 && openStacks.contains(stack.id) }

    /// The rows a stack shows: all of them once opened, else its newest.
    private func rows(of stack: Stack) -> [NotificationHistory.Entry] {
        isOpen(stack) ? stack.entries : [stack.top]
    }

    /// An opened stack's title, as far over its first card as the cards are from each other.
    private static let stackLineHeight = Theme.Size.capsule + NotificationRow.cardGap

    /// More room around an opened stack than between its cards, so it reads as one group with its title.
    private func stackGap(before place: Int, _ shown: [ShownStack]) -> CGFloat {
        shown[max(place - 1, 0)...place].contains { isOpen($0.stack) } ? Theme.Space.medium : 0
    }

    /// How many cards a closed stack holds under the one it shows.
    private func stacked(_ stack: Stack, _ entry: NotificationHistory.Entry) -> Int {
        isOpen(stack) || entry.id != stack.top.id ? 0 : stack.entries.count - 1
    }

    private func setStack(_ id: String, open: Bool) {
        withAnimation(reduceMotion ? nil : Self.unfold) {
            if open { openStacks.insert(id) } else { openStacks.remove(id) }
            // Opening a stack opens the section too, as its header's chevron does.
            if open { grow(clips: wide || allClips, notifications: true) }
        }
    }

    private typealias ShownStack = (stack: Stack, layouts: [NotificationRow.Layout])

    private func shownStacks(_ all: [Stack]) -> [ShownStack] {
        // An opened card stays, however many newer ones come in above it.
        let opened = all.lastIndex { $0.entries.contains { openRows.contains($0.id) } } ?? -1
        return all.prefix(allNotifications ? all.count : max(wide ? Self.wideCount : recentCount, opened + 1)).map { stack in
            (stack: stack, layouts: rows(of: stack).map {
                NotificationRow.Layout($0, open: openRows.contains($0.id), stacked: stacked(stack, $0), room: space.cardText)
            })
        }
    }

    /// The screen's height and who gets what of it (`PanelSpace`).
    private var space: PanelSpace {
        PanelSpace(visible: visibleHeight, above: aboveHeight, device: deviceHeight,
                   gap: Theme.Space.small + (deviceNeedsDivider ? Theme.Space.small + 1 : 0), wide: wide,
                   clipsGrown: allClips, notesGrown: allNotifications, cardOpen: !openRows.isEmpty, clipOpen: openClip != nil)
    }

    private func share(clipCount: Int, open: ClipRow.Layout?, shown: [ShownStack]) -> PanelSpace.Share {
        let clips = clipCount == 0 ? ClipRow.foldedHeight : CGFloat(clipCount - 1) * ClipRow.foldedHeight + (open?.height ?? ClipRow.foldedHeight)
        let notes = shown.isEmpty ? ClipRow.foldedHeight : shown.enumerated().reduce(CGFloat(0)) { sum, item in
            let group = item.element
            return sum + stackGap(before: item.offset, shown) + group.layouts.reduce(CGFloat(0)) { $0 + $1.height }
                + (isOpen(group.stack) ? Self.stackLineHeight : 0)
        }
        return space.share(clips: clips, openClip: open?.height, notes: notes)
    }

    /// An empty section's one line, which comes in once the last row has left.
    private func nothing(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(Theme.Font.label)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: ClipRow.foldedHeight, maxHeight: ClipRow.foldedHeight, alignment: .leading)
            .transition(.asymmetric(insertion: .opacity.animation(Theme.Motion.hover.delay(0.25)), removal: .identity))
    }

    /// Rows cleared by hand slide away, one after another, and then the list closes the gap. Not a
    /// transition: SwiftUI keeps the one a row came with, and most rows that go were only covered by
    /// a newer one or folded away.
    private func leave(_ ids: Set<String>, rows: Int = 1, _ change: @escaping () -> Void) {
        guard !reduceMotion else { return change() }
        leaving.formUnion(ids)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16 + Self.leaveStep * Double(min(rows - 1, 8))) {
            withAnimation(Self.unfold) { change() } completion: { leaving.subtract(ids) }
        }
    }

    private static let leaveStep = 0.04

    private struct Leaving: ViewModifier {
        let on: Bool
        let delay: Double

        func body(content: Content) -> some View {
            content
                .offset(x: on ? 110 : 0)
                .opacity(on ? 0 : 1)
                .animation(on ? .easeIn(duration: 0.22).delay(delay) : nil, value: on)
        }
    }

    private func notifications(_ all: [Stack], shown: [ShownStack], height: CGFloat) -> some View {
        // Clear All takes what the panel shows; older notifications stay in the window.
        let header = sectionHeader("Notifications", count: history.entries.isEmpty ? nil : history.entries.count, hidden: all.count - shown.count, grown: notificationsGrown(of: all.count),
                                   clearAll: all.isEmpty ? nil : { clearAll(all) }) {
            state.showMainWindow(.notifications)
        }
        return VStack(alignment: .leading, spacing: Theme.Space.tight) {
            Group {
                grownList(height, header: header, grown: allNotifications, focus: lastOpened) {
                    if shown.isEmpty { nothing(history.entries.isEmpty ? "No notifications yet" : "No new notifications") }
                    ForEach(Array(shown.enumerated()), id: \.element.stack.id) { place, group in
                        let stack = group.stack
                        if isOpen(stack) {
                            stackLine(stack).padding(.top, stackGap(before: place, shown)).transition(.opacity)
                        }
                        ForEach(Array(group.layouts.enumerated()), id: \.element.entry.id) { index, layout in
                            let entry = layout.entry
                            NotificationRow(layout: layout,
                                            onToggle: {
                                                withAnimation(reduceMotion ? nil : Self.unfold) {
                                                    if openRows.remove(entry.id) == nil {
                                                        openRows.insert(entry.id)
                                                        openStacks.insert(stack.id)
                                                        lastOpened = entry.id
                                                        // Its room goes to the card just opened.
                                                        openClip = nil
                                                    } else {
                                                        lastOpened = nil
                                                        if stack.entries.count == 1 { openStacks.remove(stack.id) }
                                                    }
                                                }
                                            },
                                            // Animated here too, or the panel's height jumped while the rows slid.
                                            onRemove: { leave([entry.id]) {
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
                            .padding(.top, index == 0 && !isOpen(stack) ? stackGap(before: place, shown) : 0)
                            // Each card slides out from under the one above it, and back in, as a
                            // Notification Center stack opens: one card's travel, not the whole
                            // stack's, so they never pass behind the stacks below. A cleared card
                            // leaves sideways instead, and Clear All takes them one after another.
                            .zIndex(-Double(index))
                            .modifier(Leaving(on: leaving.contains(entry.id), delay: leaving.count > 1 ? Double(min(place + index, 8)) * Self.leaveStep : 0))
                            .transition(index == 0 ? .top(new: entry.date.timeIntervalSinceNow > -3)
                                : .asymmetric(insertion: .opacity.animation(Self.unfold.delay(0.1)), removal: .opacity.animation(.easeOut(duration: 0.15)))
                                    .combined(with: .offset(y: -layout.transitionHeight))
                                    .combined(with: .scale(scale: 0.94, anchor: .top)))
                        }
                    }
                }
                .animation(reduceMotion ? nil : Self.unfold, value: shown.map(\.stack.top.id))
                .animation(reduceMotion ? nil : Self.unfold, value: openStacks)
                // Folded into its stack or cleared on the phone: a card no longer here holds no room.
                .onChange(of: shown.flatMap { $0.layouts.map(\.entry.id) }) { _, ids in
                    if !openRows.isSubset(of: ids) { openRows.formIntersection(ids) }
                }
            }
        }
    }

    /// Everything the panel lists. When that is the whole history it asks first, as the menu does.
    private func clearAll(_ all: [Stack]) {
        let ids = Set(all.flatMap { $0.entries.map(\.id) })
        if ids.count == history.entries.count { Self.confirmClearHistory() } else {
            leave(ids, rows: all.count) { history.remove(ids: ids) }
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
            leave(Set(stack.entries.map(\.id)), rows: isOpen(stack) ? stack.entries.count : 1) {
                openStacks.remove(stack.id)
                history.remove(ids: Set(stack.entries.map(\.id)))
            }
        }
        .frame(height: Self.stackLineHeight, alignment: .top)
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
                .action(String(localized: "Open calls"), symbol: "phone") { state.showCalls(for: id) },
                .action(String(localized: "Send files…"), symbol: "folder", enabled: live.caps.contains("file")) { FileSending.choose(for: id) },
                .action(mirroring ? String(localized: "Stop mirroring") : String(localized: "Mirror this phone's screen"),
                        symbol: mirroring ? "stop.circle" : "rectangle.on.rectangle", enabled: !busy) {
                    mirror.toggle(deviceID: id, host: live.host, title: live.name, fromMenu: true)
                },
                .action(sound ? String(localized: "Stop the phone’s sound") : String(localized: "Play the phone’s sound here"),
                        symbol: sound ? "speaker.slash" : "hifispeaker", enabled: !busy && (sound || !mirroring)) {
                    mirror.toggleSound(of: id, host: live.host, title: live.name, fromMenu: true)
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
            items.append(.submenu(Snooze.status ?? String(localized: "Mute all notifications"), symbol: "bell.slash", Snooze.options.map { option in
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

    var body: some View {
        HStack(spacing: Theme.Space.small) {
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
            FoldAndClear(open: true, clearLabel: String(localized: "Clear all from \(app)"), onFold: onFold, onClear: onClear)
        }
        // It comes in where the stack's top card was, its Clear All under a pointer still clicking.
        .modifier(RestingClicks(open: true, arriving: true, toggle: onFold))
    }
}

/// A section's rows under its title, scrolling when the window cannot grow further.
private struct GrownList<Header: View, Rows: View>: View {
    let height: CGFloat
    let header: Header
    let rows: Rows
    let grown: Bool
    /// The row just opened: brought into view, clear of the faded edges.
    let focus: String?
    let anchor: UnitPoint?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Whether rows lie past the top and the bottom edge, each faded there.
    @State private var edges = ScrollEdges.Hidden()

    private static var bleed: CGFloat { Theme.highlightBleed }
    private static var start: String { "start" }

    var body: some View {
        // Room at the sides inside the scroll view for the rows' highlight, which reaches past the
        // text column: the scroll view clips, and it squared the highlight's corners off.
        VStack(alignment: .leading, spacing: 0) {
            header
            ScrollViewReader { list in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { rows }
                        .padding(.horizontal, Self.bleed)
                        // The gap under the title, inside, so the first card's × is not cut off.
                        .padding(.top, Theme.Space.tight)
                        .id(Self.start)
                }
                // Folded, the list is back at its newest.
                .onChange(of: grown) { _, grown in
                    if !grown { withAnimation(reduceMotion ? nil : MenuPanel.unfold) { list.scrollTo(Self.start, anchor: .top) } }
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
            // The faded edges say there is more; a bar flashed at every growing card. A Mac with a
            // mouse still gets one.
            .scrollIndicators(.hidden)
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

/// Finds the panel's window, and opens it to the right of its icon as a menu does. Where the panel
/// does not fit there, macOS lines up its right edge with the icon's and leaves the screen beside it
/// empty; here it moves left only as far as the screen's edge makes it.
private struct PanelAnchor: NSViewRepresentable {
    let box: MenuAnchor.Box

    func makeNSView(context: Context) -> NSView {
        let view = Place()
        box.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { box.view = view }

    private final class Place: NSView {
        private static let margin: CGFloat = 8

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let center = NotificationCenter.default
            center.removeObserver(self)
            guard let window, !window.styleMask.contains(.titled) else { return }
            for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
                center.addObserver(self, selector: #selector(place), name: name, object: window)
            }
            place()
        }

        @objc private func place() {
            guard let window, let screen = window.screen,
                  let icon = AppDelegate.statusButton?.window, let home = icon.screen else { return }
            // The same place on every display's menu bar, counted from the right.
            let left = screen.frame.maxX - (home.frame.maxX - icon.frame.minX)
            let x = min(left, screen.visibleFrame.maxX - Self.margin - window.frame.width)
            if abs(window.frame.minX - x) > 0.5 { window.setFrameOrigin(NSPoint(x: x, y: window.frame.minY)) }
        }
    }
}
