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
    @Namespace private var morph
    @EnvironmentObject private var state: AppState
    @ObservedObject private var history = NotificationHistory.shared

    @ObservedObject private var updates = UpdateCheck.shared
    @ObservedObject private var updater = Updater.shared
    @ObservedObject private var transfer = FileTransfer.shared
    @ObservedObject private var calls = BluetoothCalls.shared
    @ObservedObject private var clips = ClipboardHistory.shared
    /// The clipboard row that was just copied, for its check mark.
    @State private var copiedClip: String?
    /// The clipboard row unfolded to its whole text; one at a time.
    /// ANDROMAC_DEMO_PANEL=open starts a demo with the newest copy unfolded and the
    /// notifications grown, for the screenshots of both.
    @State private var openClip: String? = DemoMode.panelOpen ? "last" : nil
    /// Sections grown in place to their whole list, scrolling past `listMax`.
    @State private var allClips = false
    @State private var allNotifications = DemoMode.panelOpen
    /// The notification row unfolded to its whole text; one at a time.
    @State private var openRow: String?
    /// Notification stacks the user opened, by their newest entry.
    @State private var openStacks: Set<String> = []

    private let recentCount = 3
    /// The tallest a grown section gets before it scrolls, so the panel stays on screen.
    private static let listMax: CGFloat = 300
    private static let chromeBleed: CGFloat = 28
    private static let clipPoolSize = 20
    /// How far a row's highlight reaches past the text column (`hoverHighlight`).
    private static let highlightBleed = Theme.highlightBleed
    /// The most a grown notifications section lists; the window has the rest.
    private static let notificationsMax = 50
    /// Quick and smooth, close to the system's own disclosure.
    private static let unfold = Animation.smooth(duration: 0.3)
    /// A stack opening: a little give at the end, as the cards settle on macOS.
    private static let stackSpring = Animation.spring(duration: 0.42, bounce: 0.12)

    private var isPaired: Bool { Store.shared.isPaired }

    var body: some View {
        // One surface: sections are set apart by space and a hairline, never by plates, and every
        // row starts at the same inset from the panel's edge.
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
            if calls.connected {
                BluetoothCallControls()
                if let error = calls.error { Text(error).font(Theme.Font.label).foregroundStyle(.red) }
                Divider()
            }

            if isPaired {
                DeviceList()
                Divider()
                clipboard
                Divider()
                notifications
            } else {
                onboarding
            }
            // Paired, the phone's header carries the gear; a second Settings at the foot repeated it.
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
        // `.menuBarExtraStyle(.window)` gives the panel a chrome band above and below the content
        // that our view does not reach — verified by filling the content with a flat colour and
        // measuring where it stopped. The band renders the window's own translucency, so against a
        // dark desktop it reads as a lighter, "transparent" strip at the top and bottom edges.
        // Shrinking our padding cannot close it, because the band is outside our view. Painting the
        // background past our own bounds can: the negative inset lets the same material cover the
        // strip, so the panel is one uniform surface from edge to edge.
        .background {
            panelSurface
                .padding(-Self.chromeBleed)
                .allowsHitTesting(false)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: state.headline)
        // The next glance starts folded: a list grown last time made the panel run off the screen.
        .onDisappear {
            guard !DemoMode.panelOpen else { return }
            allClips = false
            allNotifications = false
            openClip = nil
            openRow = nil
        }
        // Opening the panel is the Mac-side "app opened" moment; the check itself is opt-in and daily.
        .onAppear {
            // ANDROMAC_DEMO_PANEL=animate unfolds a notification two seconds in, so the
            // motion can be recorded without a click.
            if DemoMode.isOn, ProcessInfo.processInfo.environment["ANDROMAC_DEMO_PANEL"] == "animate" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    // The one with action buttons, the tallest kind of open row.
                    if let entry = history.entries.first(where: { !$0.buttons.isEmpty }) ?? history.entries.first {
                        toggle($openRow, entry.id)
                    }
                }
            }
            // ANDROMAC_DEMO_PANEL=grow opens the notification list two seconds in, then folds it
            // two seconds later, so the window's resize can be measured.
            if DemoMode.isOn, ProcessInfo.processInfo.environment["ANDROMAC_DEMO_PANEL"] == "stack" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    if let stack = stacks.first(where: { $0.entries.count > 1 }) { setStack(stack.id, open: true) }
                }
            }
            if DemoMode.isOn, ProcessInfo.processInfo.environment["ANDROMAC_DEMO_PANEL"] == "grow" {
                for delay in [2.0, 4.0] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                        withAnimation(Self.unfold) { allNotifications.toggle() }
                    }
                }
            }
            NotificationMirror.shared.refreshAuthorization()
            updates.checkIfDue()
            // Android cannot push a copy on its own, so opening the panel is when the Mac asks.
            Task { await ClipboardWatcher.shared.requestFromPhones() }
        }
        // Dropping files onto the panel is the second way to send (PROTOCOL §5, sender rules).
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            // The focused phone, and only if it advertises the capability (PROTOCOL §5).
            guard let peer = FileSending.destination else { return false }
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url, url.isFileURL else { return }
                    Task { @MainActor in FileTransfer.shared.send(urls: [url], to: peer) }
                }
            }
            return true
        }
    }

    /// Liquid Glass on 26+, so the desktop shows through the panel the way it does through
    /// Control Center; the regular material before.
    @ViewBuilder
    private var panelSurface: some View {
        if #available(macOS 26.0, *) {
            Rectangle().fill(.clear).glassEffect(.regular, in: Rectangle())
        } else {
            Rectangle().fill(.regularMaterial)
        }
    }

    // MARK: files

    /// A transfer in flight, under the clipboard row it was started from.
    private func files(_ p: FileTransfer.Progress) -> some View {
        HStack(spacing: Theme.Space.small) {
            Image(systemName: p.outgoing ? "arrow.up.doc" : "arrow.down.doc")
                .font(Theme.Font.label)
                .foregroundStyle(.secondary)
            Text(p.name)
                .font(Theme.Font.label)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: Theme.Space.tight)
            Text(p.waiting ? String(localized: "Waiting for phone") : "\(p.percent)%")
                .font(Theme.Font.label.monospacedDigit())
                .foregroundStyle(.secondary)
            QuietButton(String(localized: "Cancel")) { transfer.cancel() }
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
        Button {
            if release.macImage == nil {
                NSWorkspace.shared.open(release.url)
            } else {
                // The changelog first; the window's own button installs.
                UpdateWindow.show(release)
            }
        } label: {
            HStack(spacing: Theme.Space.small) {
                Image(systemName: updater.phase.busy ? "arrow.down.circle.fill" : "arrow.down.circle")
                    .font(Theme.Font.label)
                    .foregroundStyle(.secondary)
                Text(updateLine(release))
                    .font(Theme.Font.label)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if !updater.phase.busy {
                    Image(systemName: "chevron.right")
                        .font(Theme.Font.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(updater.phase.busy)
        .help(release.macImage == nil ? "Open the release page" : "Install this update and restart")
    }

    private func updateLine(_ release: Release) -> String {
        switch updater.phase {
        case .downloading(let p): return String(localized: "Downloading AndroMac \(release.label)… \(p)%")
        case .verifying: return String(localized: "Checking the download…")
        case .installing: return String(localized: "Installing and restarting…")
        case .failed(let reason): return reason
        case .idle: return String(localized: "AndroMac \(release.label) is available")
        }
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
                    .foregroundStyle(.tertiary)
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
                        .lineLimit(1)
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
            PairSteps()
        }
    }

    // MARK: clipboard

    /// The last three copies, the phone's newest first, either direction; the chevron grows the
    /// section in place to the last twenty. A click on a row unfolds its whole text, selectable,
    /// with Copy and Open link under it; the copy button on the row copies at once, and so does ⌘C
    /// for the newest. Sending goes by itself, so no row carries a Send button.
    private var clipboard: some View {
        let rows = allClips ? clipPool : Array(clipPool.prefix(3))
        let header = sectionHeader("Clipboard", count: clipPool.isEmpty ? nil : clipPool.count, hidden: clipPool.count - rows.count, grown: $allClips) {
            state.showMainWindow(.clipboard)
        }
        .openSectionBar(allClips)
        return VStack(alignment: .leading, spacing: Theme.Space.tight) {
            if rows.isEmpty {
                header
                Text("Nothing copied yet")
                    .font(Theme.Font.label)
                    .foregroundStyle(.secondary)
                    .frame(height: ClipRow.foldedHeight)
            } else {
                grownList(rows.map { ClipRow.height($0.text, open: openClip == $0.id) }.reduce(0, +),
                          header: header) {
                    ForEach(rows, id: \.id) { clip in
                        ClipRow(text: clip.text, direction: clip.direction, date: clip.date, open: openClip == clip.id,
                                copied: copiedClip == clip.id,
                                onToggle: { toggle($openClip, clip.id) },
                                onCopy: { copy(clip) },
                                onOpenHistory: { state.showMainWindow(.clipboard) },
                                onRemove: { remove(clip) })
                            .transition(.opacity)
                    }
                }
            }
            if let progress = transfer.progress { files(progress) }
        }
        .background {
            // ⌘C while the panel is open copies the phone's last clipboard; not while a row is
            // open, where ⌘C copies what is selected in it.
            Button("Copy") { clipPool.first { $0.id == "last" }.map(copy) }
                .keyboardShortcut("c")
                .disabled(state.lastClipboard.isEmpty || openClip != nil)
                .opacity(0)
                .accessibilityHidden(true)
        }
    }

    private typealias Clip = (id: String, text: String, direction: ClipboardHistory.Direction, date: Date?)

    /// The phone's last clipboard, then the copies before it from the history.
    private var clipPool: [Clip] {
        let last = state.lastClipboard
        let lastDate = clips.entries.first { $0.text == last }?.date
        var rows: [Clip] = last.isEmpty ? [] : [("last", last, .received, lastDate)]
        rows += clips.entries.filter { $0.text != last }.prefix(Self.clipPoolSize - rows.count)
            .map { ($0.id.uuidString, $0.text, $0.direction, $0.date) }
        return rows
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
                               grown: Binding<Bool>, openWindow: @escaping () -> Void) -> some View {
        let grows = hidden > 0 || grown.wrappedValue
        return Button {
            if grows { withAnimation(reduceMotion ? nil : Self.unfold) { grown.wrappedValue.toggle() } }
            else { openWindow() }
        } label: {
            HStack(spacing: Theme.Space.small) {
                SectionTitle(title, count: count)
                Image(systemName: "chevron.right")
                    .font(Theme.Font.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(grown.wrappedValue ? 90 : 0))
                    .frame(width: Theme.Size.capsule, height: Theme.Size.capsule)
            }
            .contentShape(Rectangle())
            .hoverHighlight()
        }
        .buttonStyle(.plain)
        .contextMenu { Button("Open in window", action: openWindow) }
        .accessibilityLabel(Text(title))
        .accessibilityHint(grows ? (grown.wrappedValue ? Text("Show less") : Text("Show more")) : Text("Open in window"))
    }

    /// A list at its own height, scrolling once grown past `listMax`. Fixed height: inside
    /// `.menuBarExtraStyle(.window)` a list with a flexible height collapses the second time the
    /// panel is opened.
    private func grownList(_ height: CGFloat, header: some View, @ViewBuilder rows: () -> some View) -> some View {
        GrownList(height: height, max: Self.listMax, header: header, rows: rows())
    }

    // MARK: notifications

    /// Every notification from one app in one stack, newest app first, as Notification Center
    /// groups them.
    private struct Stack: Identifiable {
        let entries: [NotificationHistory.Entry]
        var id: String { entries[0].id }
    }

    private var stacks: [Stack] {
        var out: [[NotificationHistory.Entry]] = []
        var index: [String: Int] = [:]
        for entry in history.entries.prefix(Self.notificationsMax) {
            let key = entry.pkg.isEmpty ? entry.app : entry.pkg
            if let i = index[key] {
                out[i].append(entry)
            } else {
                index[key] = out.count
                out.append([entry])
            }
        }
        return out.map(Stack.init)
    }

    private var shownStacks: [Stack] {
        Array(stacks.prefix(allNotifications ? Self.notificationsMax : recentCount))
    }

    /// The rows a stack shows: all of them once opened, else its newest.
    private func rows(of stack: Stack) -> [NotificationHistory.Entry] {
        openStacks.contains(stack.id) ? stack.entries : [stack.entries[0]]
    }

    private static let stackLineHeight: CGFloat = 28

    /// How many cards a closed stack holds under the one it shows.
    private func stacked(_ stack: Stack, _ entry: NotificationHistory.Entry) -> Int {
        openStacks.contains(stack.id) || entry.id != stack.id ? 0 : stack.entries.count - 1
    }

    private func setStack(_ id: String, open: Bool) {
        withAnimation(reduceMotion ? nil : Self.stackSpring) {
            if open { openStacks.insert(id) } else { openStacks.remove(id) }
        }
    }

    private var notifications: some View {
        let all = stacks
        let shown = shownStacks
        let height = shown.reduce(CGFloat(0)) { sum, stack in
            sum + rows(of: stack).map {
                NotificationRow.height($0, open: openRow == $0.id, stacked: stacked(stack, $0))
            }.reduce(0, +)
                + (openStacks.contains(stack.id) ? Self.stackLineHeight : 0)
        }
        let header = sectionHeader("Notifications", count: history.entries.isEmpty ? nil : history.entries.count, hidden: all.count - shown.count, grown: $allNotifications) {
            state.showMainWindow(.notifications)
        }
        .openSectionBar(allNotifications)
        return VStack(alignment: .leading, spacing: Theme.Space.tight) {
            if shown.isEmpty {
                header
                Text("No notifications yet")
                    .font(Theme.Font.label)
                    .foregroundStyle(.secondary)
                    .frame(height: ClipRow.foldedHeight)
            } else {
                grownList(height, header: header) {
                    ForEach(shown) { stack in
                        if openStacks.contains(stack.id) {
                            stackLine(stack).transition(.opacity)
                        }
                        ForEach(Array(rows(of: stack).enumerated()), id: \.element.id) { index, entry in
                            NotificationRow(entry: entry, open: openRow == entry.id,
                                            stacked: stacked(stack, entry),
                                            onToggle: { toggle($openRow, entry.id) },
                                            onRemove: {
                                                if openRow == entry.id { openRow = nil }
                                                // A folded stack goes whole, as Clear on one does in
                                                // Notification Center.
                                                if stacked(stack, entry) > 0 {
                                                    for e in stack.entries { history.remove(id: e.id) }
                                                } else {
                                                    history.remove(id: entry.id)
                                                }
                                            },
                                            onOpenStack: { setStack(stack.id, open: true) })
                            // Each card slides out from under the one above it, and back in, as a
                            // Notification Center stack opens: one card's travel, not the whole
                            // stack's, so they never pass behind the stacks below.
                            .zIndex(-Double(index))
                            .transition(index == 0 ? .opacity : .asymmetric(
                                insertion: .offset(y: -NotificationRow.height(entry))
                                    .combined(with: .scale(scale: 0.94, anchor: .top))
                                    .combined(with: .opacity),
                                removal: .offset(y: -NotificationRow.height(entry))
                                    .combined(with: .scale(scale: 0.94, anchor: .top))
                                    .combined(with: .opacity)))
                        }
                    }
                }
                // A new notification slides in at the top while the oldest leaves at the bottom,
                // so the list keeps its height and the menu bar window never resizes.
                .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: shown.map(\.id))
                .animation(reduceMotion ? nil : Self.stackSpring, value: openStacks)
            }
        }
    }

    /// Under a stack: how many more it holds, and the switch that opens or closes it.
    private func stackLine(_ stack: Stack) -> some View {
        // As Notification Center heads an opened stack: the app's name large, then Show Less and
        // a round Clear for the whole stack.
        HStack(spacing: Theme.Space.small) {
            // The name and the room after it fold the stack too, as on macOS.
            HStack(spacing: 0) {
                Text(stack.entries[0].app)
                    .font(Theme.Font.heading)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture { setStack(stack.id, open: false) }
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(Text("Show less"))
            Button {
                setStack(stack.id, open: false)
            } label: {
                Text("Show less")
                    .font(Theme.Font.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, Theme.Space.small + 2)
                    .frame(height: Self.stackLineHeight - 6)
                    .background(Capsule().fill(.primary.opacity(0.08)))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            Button {
                withAnimation(reduceMotion ? nil : Self.stackSpring) {
                    openStacks.remove(stack.id)
                    for entry in stack.entries { history.remove(id: entry.id) }
                }
            } label: {
                Image(systemName: "xmark")
                    .font(Theme.Font.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: Self.stackLineHeight - 6, height: Self.stackLineHeight - 6)
                    .background(Circle().fill(.primary.opacity(0.08)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(String(localized: "Clear all from \(stack.entries[0].app)"))
            .accessibilityLabel(String(localized: "Clear all from \(stack.entries[0].app)"))
        }
        .frame(height: Self.stackLineHeight)
    }

    /// `settings: false` where a gear beside the menu already opens Settings.
    static func appMenuItems(_ state: AppState, settings: Bool = true) -> [PanelMenu.Item] {
        var items: [PanelMenu.Item] = [
            .action(String(localized: "Open window"), symbol: "macwindow") {
                state.showMainWindow(state.requestedTab)
            },
        ]
        if settings {
            items.append(.action(String(localized: "Settings…"), symbol: "gearshape") { state.showSettings() })
        }
        let history = NotificationHistory.shared
        if Store.shared.isPaired, !history.entries.isEmpty {
            items.append(.action(String(localized: "Clear notification history"), symbol: "trash", destructive: true) {
                history.clear()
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

private extension View {
    /// An opened section's title on a faint bar, as Other Networks sits in the Wi-Fi menu.
    func openSectionBar(_ open: Bool) -> some View {
        // The same reach as a row's highlight, so the bar and the rows under it share both edges.
        padding(.horizontal, Theme.highlightBleed)
            .background(.primary.opacity(open ? 0.06 : 0),
                        in: RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
            .padding(.horizontal, -Theme.highlightBleed)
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
        content.frame(height: height.rounded(), alignment: .top)
            .mask { Rectangle().padding(.horizontal, -Theme.highlightBleed - 8) }
    }
}

/// A section's rows under its title, scrolling past `max`.
private struct GrownList<Header: View, Rows: View>: View {
    let height: CGFloat
    let max: CGFloat
    let header: Header
    let rows: Rows
    private func edgeBlur(_ edge: VerticalEdge) -> some View {
        Rectangle()
            .fill(.ultraThinMaterial)
            .mask(LinearGradient(stops: [.init(color: .black.opacity(0.9), location: 0),
                                         .init(color: .black.opacity(0.35), location: 0.45),
                                         .init(color: .clear, location: 1)],
                                 startPoint: edge == .top ? .top : .bottom,
                                 endPoint: edge == .top ? .bottom : .top))
            .frame(height: 28)
            .padding(.horizontal, -Self.bleed)
            .allowsHitTesting(false)
    }

    /// Whether rows lie past the top and the bottom edge, each faded there.
    @State private var edges = ScrollEdges.Hidden()

    private static var bleed: CGFloat { Theme.highlightBleed }

    var body: some View {
        // Room at the sides inside the scroll view for the rows' highlight, which reaches past the
        // text column: the scroll view clips, and it squared the highlight's corners off.
        VStack(alignment: .leading, spacing: Theme.Space.tight) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { rows }
                    .padding(.horizontal, Self.bleed)
            }
            .padding(.horizontal, -Self.bleed)
            // Rows leaving under the title fade out instead of being cut, as the system's soft
            // scroll edge does (`scrollEdgeEffectStyle` draws nothing in a menu bar extra).
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(edges.top ? 0 : 1), .black],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 28)
                    Color.black
                    LinearGradient(colors: [.black, .black.opacity(edges.bottom ? 0 : 1)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 32)
                }
                // The view's own frame is the text column; the rows' cards reach past it.
                .padding(.horizontal, -Self.bleed)
            }
            // Over the faded rows, material that blurs them as the system's scroll edge effect
            // does; eased to nothing over its whole height, so it never reads as a band.
            .overlay(alignment: .top) { edgeBlur(.top).opacity(edges.top ? 1 : 0) }
            .overlay(alignment: .bottom) { edgeBlur(.bottom).opacity(edges.bottom ? 1 : 0) }
            .modifier(ScrollEdges(value: $edges))
            // Scrolls whenever the rows pass the cap: an unfolded row can push them past it unasked.
            .scrollDisabled(height <= max)
            .scrollIndicators(.automatic)
            .swipeContainer()
            // ANDROMAC_DEMO_MANY=1 starts the lists scrolled to the end, rows under their titles.
            .defaultScrollAnchor(ProcessInfo.processInfo.environment["ANDROMAC_DEMO_MANY"] == "1" && ProcessInfo.processInfo.environment["ANDROMAC_DEMO_PANEL"] != "stack" ? .center : nil)
        }
        .modifier(AnimatedHeight(height: Theme.Size.sectionTitle + Theme.Space.tight + min(height, max)))
    }
}

/// Which edges have rows past them. macOS 14 has no scroll geometry; there the edges stay sharp.
private struct ScrollEdges: ViewModifier {
    struct Hidden: Equatable { var top = false; var bottom = false }
    @Binding var value: Hidden
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.onScrollGeometryChange(for: Hidden.self) { g in
                Hidden(top: g.contentOffset.y + g.contentInsets.top > 1,
                       bottom: g.contentOffset.y + g.containerSize.height < g.contentSize.height - 1)
            } action: { _, edges in
                withAnimation(.easeOut(duration: 0.15)) { value = edges }
            }
        } else {
            content
        }
    }
}
