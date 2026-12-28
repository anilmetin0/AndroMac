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
#if !APPSTORE
    @ObservedObject private var updater = Updater.shared
#endif
    @ObservedObject private var calls = BluetoothCalls.shared
    @ObservedObject private var clips = ClipboardHistory.shared
    /// The phone was just told to update itself.
    @State private var updateAsked = false
    /// The clipboard row that was just copied, for its check mark.
    @State private var copiedClip: String?
    /// The clipboard row unfolded to its whole text; one at a time.
    /// ANDROMAC_DEMO_PANEL=open starts a demo with the newest copy unfolded and the
    /// notifications grown, for the screenshots of both.
    @State private var openClip: String?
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
    /// Files that the connected phone can take are held over the panel.
    @State private var dropping = false
    @AppStorage("muteEnd") private var muteEnd = 0.0
    /// The notifications being cleared (see `leave`).
    @State private var leaving: Set<String> = []
    /// Settings › General › Menu bar panel: the notifications beside the phone instead of under it.
    @AppStorage(PanelLayoutPicker.key) private var twoColumns = false
    @AppStorage(PanelPart.clipboard.key) private var hidesClipboard = false
    @AppStorage(PanelPart.notifications.key) private var hidesNotifications = false
    /// A part switched off with nothing left to show goes too.
    private var showsClipboard: Bool { !hidesClipboard && (SharedSettings.shared[.clipboard] || !clips.entries.isEmpty) }
    private var showsNotifications: Bool { !hidesNotifications && (SharedSettings.shared[.notifications] || !history.entries.isEmpty) }
    private var wide: Bool { twoColumns && showsNotifications }

    // Offscreen captures render once, so seed the requested state before layout.
    init() {
        guard DemoMode.isOn else { return }
        let history = NotificationHistory.shared
        let newest = ClipboardHistory.shared.entries.first { $0.text == AppState.shared.lastClipboard }?.id.uuidString
        if DemoMode.panelOpen { _openClip = State(initialValue: newest) }
        _dropping = State(initialValue: ProcessInfo.processInfo.environment["ANDROMAC_DEMO_DROP"] == "over")
        switch ProcessInfo.processInfo.environment["ANDROMAC_DEMO_PANEL"] {
        case "photo":
            _openRows = State(initialValue: Set([history.entries.first { $0.image != nil }?.id].compactMap { $0 }))
            _allNotifications = State(initialValue: true)
        case "detail", "animate":
            _openRows = State(initialValue: Set([(history.entries.first { !$0.buttons.isEmpty } ?? history.entries.first)?.id].compactMap { $0 }))
            if ProcessInfo.processInfo.environment["ANDROMAC_DEMO_PANEL"] == "detail" {
                _openClip = State(initialValue: newest)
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
#if !APPSTORE
            if let release = updates.available { update(release) }
#endif
            if !updateOffered, let device = state.focusedDevice, let phone = device.appVersion,
                    let side = Self.older(mac: UpdateCheck.current, phone: phone, fromPlay: device.fromPlay) {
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
                        if showsClipboard {
                            if deviceNeedsDivider { Divider() }
                            clipboard(pool.rows, count: pool.count, layout: layout, height: share.clips)
                        }
                    }
                    // Its own height, which leaves the list what `share` gave it: a stack in a stack
                    // handed the clipboard its least and left the rest empty.
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: Self.column)
                    if showsNotifications {
                        if showsClipboard || deviceNeedsDivider || wide { Divider() }
                        notifications(stacks, shown: shown, height: share.notes).layoutPriority(-1)
                            .frame(width: Self.column)
                    }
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
        .animation(reduceMotion ? nil : Self.unfold, value: calls.busy)
        .animation(reduceMotion ? nil : Self.unfold, value: updateOffered)
        .padding(Theme.panelInset)
        .coordinateSpace(.named("panel"))
        .environment(\.onScreen, onScreen)
        .environment(\.dropping, dropping)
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
            // A MenuBarExtra window is owned by AppKit, outside SwiftUI's dismiss presentation. Closed
            // by itself, its icon stayed pressed and the next click on it did nothing.
            if let window = panelAnchor.view?.window, !window.styleMask.contains(.titled) {
                if let button = AppDelegate.statusButton, button.state == .on { button.performClick(nil) } else { window.close() }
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
        .animation(reduceMotion ? nil : Theme.Motion.fade, value: state.headline)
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
            WhatsNewWindow.showIfDue()
            // Nothing redraws a closed panel when a timed mute ends.
            if muteEnd > 0, !Snooze.active { muteEnd = 0 }
            NotificationMirror.shared.refreshAuthorization()
#if !APPSTORE
            updates.checkIfDue()
#endif
            // Android cannot push a copy on its own, so opening the panel is when the Mac asks.
            Task { await ClipboardWatcher.shared.requestFromPhones() }
            if !state.devices.isEmpty { BluetoothCalls.shared.phoneArrived() }
        }
        // Dropping files onto the panel is the second way to send (PROTOCOL §5, sender rules).
        .onDrop(of: FileSending.dropTypes, delegate: FileDrop(over: $dropping) {
            state.focusedDevice?.caps.contains("file") == true
        })
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.panel - Theme.Space.hair, style: .continuous)
                .strokeBorder(.tint, lineWidth: 2).padding(Theme.Space.hair)
                .opacity(dropping ? 1 : 0)
                .allowsHitTesting(false)
        }
        .animation(reduceMotion ? nil : Theme.Motion.hover, value: dropping)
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
                    Text(p.waiting ? String(localized: "Waiting for phone")
                         : p.asking ? String(localized: "Waiting for the phone to accept") : String(localized: "\(p.percent)%"))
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
    /// speak the same protocol. A phone behind on Google Play is no news: a version gets there days after
    /// GitHub has it at times, and then by itself, so Update would find nothing.
    static func older(mac: AppVersion, phone: AppVersion, fromPlay: Bool) -> OlderSide? {
        let m = (mac.major, mac.minor, mac.patch), p = (phone.major, phone.minor, phone.patch)
        if m == p { return nil }
        if m < p { return .mac }
        return fromPlay ? nil : .phone
    }

    /// The App Store offers its own updates.
    private var updateOffered: Bool {
#if APPSTORE
        false
#else
        updates.available != nil
#endif
    }

    private var updateProblem: String? {
#if APPSTORE
        nil
#else
        updates.lastError.map { String(localized: "Could not reach GitHub · \($0)") }
#endif
    }

    private var updateChecking: Bool {
#if APPSTORE
        false
#else
        updates.checking
#endif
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
                 : updateProblem ?? String(localized: "This Mac runs an older AndroMac than the phone"))
                .font(Theme.Font.label)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Button(updateAsked ? "Sent" : "Update") {
                if side == .mac {
#if !APPSTORE
                    Task {
                        await UpdateCheck.shared.checkNow(manual: true)
                        // Nothing newer for this Mac: the page says so, where the click did nothing at all.
                        if updates.available == nil, updates.lastError == nil { state.showMainWindow(.setting(.updates)) }
                    }
#else
                    UpdateCheck.openAppStore()
#endif
                } else {
                    let id = device.id
                    updateAsked = true
                    Task {
                        await Server.shared.send(["t": "update_now"], to: id)
                        try? await Task.sleep(for: .seconds(10))
                        updateAsked = false
                    }
                }
            }
            .controlSize(.small)
            .disabled(updateAsked || (side == .mac && updateChecking))
        }
        .help(side == .phone ? "Update AndroMac on the phone" : "Update AndroMac on this Mac")
    }

#if !APPSTORE
    private func update(_ release: Release) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            Button {
                if Updater.canInstall(release) { UpdateWindow.show(release) } else { NSWorkspace.shared.open(release.url) }
            } label: {
                HStack(spacing: Theme.Space.small) {
                    OwnIcon(size: Theme.Size.headerIcon)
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
#endif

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
            SystemPermissions.openSettings(.notifications)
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
                .animation(reduceMotion ? nil : Self.unfold, value: rows.map(\.id))
            }
            TransferRow()
        }
        .background {
            // ⌘C while the panel is open copies the unfolded row, else the first one.
            Button("Copy") { { rows in rows.first { $0.id == openClip } ?? rows.first }(clipPool(beside: []).rows).map(copy) }
                .keyboardShortcut("c")
                .disabled(state.lastClipboard.isEmpty && clips.entries.isEmpty)
                .opacity(0)
                .accessibilityHidden(true)
        }
    }

    private static let above = "above "
    private typealias Clip = (id: String, text: String, direction: ClipboardHistory.Direction, date: Date?)

    /// The phone's last clipboard, then the copies before it from the history.
    private func clipPool(beside shown: [ShownStack]) -> (rows: [Clip], count: Int) {
        let last = state.lastClipboard
        let newest = last.isEmpty ? nil : clips.entries.first { $0.text == last }
        var rows: [Clip] = last.isEmpty ? [] : [(newest?.id.uuidString ?? "last", last, .received, newest?.date)]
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
        clips.remove(clips.entries.filter { $0.text == clip.text })
        if clip.text == state.lastClipboard, let id = state.focusedDevice?.id {
            state.update(deviceID: id, name: state.focusedDevice?.name ?? "") { $0.lastClipboard = "" }
        }
    }

    private func resetPanel() {
        guard !DemoMode.panelOpen else { return }
        dropping = false
        NotificationCenter.default.post(name: .resetPanelSwipe, object: nil)
        allClips = false
        allNotifications = false
        openClip = nil
        openRows.removeAll()
        lastOpened = nil
        openStacks.removeAll()
    }

    /// Each title folds its own list and what is open in it, never the other's: folding the clipboard
    /// closed the notification being read beside it, and the panel shrank. Side by side the shorter
    /// list still fills its column down to the other's end (`clipPool`, `PanelSpace`).
    private func clipsGrown(of count: Int) -> Binding<Bool> {
        Binding { allClips && count > (wide ? Self.wideClips : recentCount) } set: {
            if !$0 { openClip = nil }
            allClips = $0
        }
    }

    private func notificationsGrown(of count: Int) -> Binding<Bool> {
        Binding { (allNotifications || wide && !openRows.isEmpty) && count > (wide ? Self.wideCount : recentCount) }
            set: {
                if !$0 {
                    openRows.removeAll()
                    openStacks.removeAll()
                    lastOpened = nil
                }
                allNotifications = $0
            }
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
            Button("Open in a Window", systemImage: "macwindow", action: openWindow)
            if let clearAll {
                Divider()
                Button("Clear All", systemImage: "trash", role: .destructive, action: clearAll)
            }
        }
        .accessibilityLabel(Text(title))
        .accessibilityHint(grows ? (grown.wrappedValue ? Text("Show less") : Text("Show more")) : Text("Open in a Window"))
        .accessibilityActions { if let clearAll { Button("Clear All", action: clearAll) } }
        // Just before the chevron, over the row: nothing beside it moves when it opens. Only under
        // the pointer, as in Notification Center.
        .overlay(alignment: .trailing) {
            if let clearAll, hovered || DemoMode.swiped {
                ClearCorner(all: true, pinned: .trailing, opensOver: true, action: clearAll)
                    // As far from the chevron's plate as Show Less is from the × on a stack.
                    .padding(.trailing, SectionChevron.glyph + Theme.Space.medium - ClearCorner.reach)
                    .transition(ClearCorner.pop)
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
    private func isOpen(_ stack: Stack) -> Bool { stack.entries.count > 1 && stack.entries.contains { openStacks.contains($0.id) } }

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

    private func setStack(_ stack: Stack, open: Bool) {
        withAnimation(reduceMotion ? nil : Self.unfold) {
            if open {
                openStacks.formUnion(stack.ids)
                // Opening a stack opens the section too, as its header's chevron does.
                allNotifications = true
            } else {
                openStacks.subtract(stack.ids)
                // An unfolded card on top would look like one that stands alone.
                openRows.subtract(stack.ids)
                lastOpened = nil
            }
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

    private func leave(_ ids: Set<String>, rows: Int = 1, _ change: @escaping () -> Void) {
        $leaving.leave(ids, rows: rows, still: reduceMotion, change)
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
                    ForEach(NotificationHistory.StackRow.list(shown.map(\.stack), open: isOpen)) { row in
                        let stack = row.stack, place = row.place
                        if let index = row.index {
                            let layout = shown[place].layouts[index]
                            let entry = layout.entry
                            NotificationRow(layout: layout,
                                            onToggle: {
                                                withAnimation(reduceMotion ? nil : Self.unfold) {
                                                    if openRows.remove(entry.id) == nil {
                                                        openRows.insert(entry.id)
                                                        openStacks.formUnion(stack.ids)
                                                        lastOpened = entry.id
                                                        // In one column its room goes to the card just opened.
                                                        if !wide { openClip = nil }
                                                    } else {
                                                        lastOpened = nil
                                                        if stack.entries.count == 1 { openStacks.remove(entry.id) }
                                                    }
                                                }
                                            },
                                            // Animated here too, or the panel's height jumped while the rows slid.
                                            onRemove: { leave([entry.id]) {
                                                openRows.remove(entry.id)
                                                // A folded stack goes whole, as Clear on one does in
                                                // Notification Center.
                                                if stacked(stack, entry) > 0 {
                                                    history.remove(ids: stack.ids)
                                                } else {
                                                    // The rest stays open.
                                                    if isOpen(stack) { openStacks.formUnion(stack.ids) }
                                                    openStacks.remove(entry.id)
                                                    history.remove(ids: [entry.id])
                                                }
                                            } },
                                            onOpenStack: { setStack(stack, open: true) })
                            .padding(.top, index == 0 && !isOpen(stack) ? stackGap(before: place, shown) : 0)
                            // Each card slides out from under the one above it, and back in, as a
                            // Notification Center stack opens: one card's travel, not the whole
                            // stack's, so they never pass behind the stacks below. A cleared card
                            // leaves sideways instead, and Clear All takes them one after another.
                            .zIndex(-Double(index))
                            .modifier(Leaving(on: leaving.contains(entry.id), delay: leaving.count > 1 ? Double(min(place + index, 8)) * Leaving.step : 0))
                            .transition(index == 0 ? .top(new: entry.date.timeIntervalSinceNow > -3) : .stacked(from: layout.transitionHeight))
                        } else {
                            stackLine(stack).padding(.top, stackGap(before: place, shown)).transition(.opacity)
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
        StackTitle(app: stack.entries[0].app) { setStack(stack, open: false) } onClear: {
            leave(stack.ids, rows: isOpen(stack) ? stack.entries.count : 1) {
                openStacks.subtract(stack.ids)
                history.remove(ids: stack.ids)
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
            let id = live.id
            items = quickItems(live, state, calls: true)
#if !APPSTORE
            let mirror = ScreenMirror.shared, busy = mirror.phase(id).busy
            let mirroring = mirror.isMirroring(id), sound = mirror.isPlayingSound(of: id)
            items.append(
                .action(sound ? String(localized: "Stop the phone’s sound") : String(localized: "Play the phone’s sound here"),
                        symbol: sound ? "speaker.slash" : "hifispeaker", enabled: !busy && (sound || !mirroring)) {
                    mirror.toggleSound(of: id, host: live.host, title: live.name, fromMenu: true)
                })
#endif
            if let system = live.controls.system {
                items.append(.submenu(String(localized: "Ringer"), symbol: "speaker.wave.2", PhoneControls.ringerItems(deviceID: id, system: system)))
            }
            if live.caps.contains("disconnect") {
                items.append(.action(String(localized: "Disconnect"), symbol: "xmark.circle") { Task { await Server.shared.hangUp(id) } })
            }
        } else if let id = state.focusedDeviceID ?? Store.shared.pairedDevices.first?.id {
            items = [
                .header(Store.shared.pairedDevices.first { $0.id == id }?.name ?? String(localized: "Phone")),
                .action(state.connecting.contains(id) ? String(localized: "Connecting…") : String(localized: "Connect"), symbol: "arrow.clockwise",
                        enabled: !state.connecting.contains(id)) { state.connect(id) },
            ]
        }
        return items + [.header("AndroMac")] + appMenuItems(state)
    }

    /// What the menu bar icon's menu and the Dock's (without calls) both offer for a connected phone.
    static func quickItems(_ live: AppState.DeviceState, _ state: AppState, calls: Bool) -> [PanelMenu.Item] {
        let id = live.id
        var items: [PanelMenu.Item] = [
            .header([live.name, live.battery.map { String(localized: "\($0.level)%") }].compactMap { $0 }.joined(separator: " · ")),
            .action(state.ringing.contains(id) ? String(localized: "Stop ringing") : String(localized: "Ring this phone"),
                    symbol: state.ringing.contains(id) ? "stop.circle" : "bell.and.waves.left.and.right", enabled: live.caps.contains("find_phone")) { state.ring(id) },
            .action(String(localized: "Open messages"), symbol: "message", enabled: live.caps.contains("sms")) { state.showMessages(for: id) },
        ] + (calls ? [.action(String(localized: "Open calls"), symbol: "phone") { state.showCalls(for: id) }] : []) + [
            .action(String(localized: "Send files…"), symbol: "folder", enabled: live.caps.contains("file")) { FileSending.choose(for: id) },
        ]
#if !APPSTORE
        let mirror = ScreenMirror.shared, mirroring = mirror.isMirroring(id)
        items.append(
            .action(mirroring ? String(localized: "Stop mirroring") : String(localized: "Mirror this phone’s screen"),
                    symbol: mirroring ? "stop.circle" : "rectangle.on.rectangle", enabled: !mirror.phase(id).busy) {
                mirror.toggle(deviceID: id, host: live.host, title: live.name, fromMenu: true)
            })
#endif
        return items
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
struct AnimatedHeight: ViewModifier, Animatable {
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
                        try? await Task.sleep(for: .milliseconds(280))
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
            .defaultScrollAnchor(DemoMode.panelOpen && ProcessInfo.processInfo.environment["ANDROMAC_DEMO_MANY"] == "1" ? .center : nil)
        }
        .modifier(AnimatedHeight(height: Theme.Size.sectionTitle + Theme.Space.tight + height))
    }
}

/// An opened card's or clip's text. Longer than its room, it scrolls and fades at the edge with more
/// past it, instead of being cut through a line beside a scroll bar.
struct FadedText: View {
    let text: String
    let height: CGFloat
    /// A click that selects nothing.
    let onClick: () -> Void
    @State private var edges = ScrollEdges.Hidden()

    var body: some View {
        ScrollView {
            SelectableText(text: text, onClick: onClick)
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
        private var showing: NSKeyValueObservation?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let center = NotificationCenter.default
            center.removeObserver(self)
            showing = nil
            guard let window, !window.styleMask.contains(.titled) else { return }
            // macOS fades this window out in 0.14 s but shows it at once. It comes in the way it goes.
            showing = window.observe(\.isVisible, options: .new) { window, change in
                guard change.newValue == true else { return }
                MainActor.assumeIsolated {
                    guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
                    window.alphaValue = 0
                    NSAnimationContext.runAnimationGroup {
                        $0.duration = 0.14
                        window.animator().alphaValue = 1
                    }
                }
            }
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
