import AndroMacKit
import SwiftUI

/// Every paired phone, connected or not, one at a time.
///
/// With one phone the card is that phone. With several, a switcher across the top names them and
/// the card below is the selected one: the same layout whether there is one phone or five.
///
/// Switching never moves anything. The switcher has a fixed height, the card keeps the height of
/// the tallest phone's, and nothing is animated: the opacity transition this used to run kept the
/// old and the new card in the stack at the same time, the panel grew for the length of the
/// animation, and the menu bar window resizing under it is what left a gap above the switcher.
///
/// The list joins the two halves of the model: `Store.pairedDevices` is trust, written to disk and
/// outliving any connection; `AppState.devices` is reachability, which exists only while a session
/// does. A phone in the first list and not the second is offline, and saying so is more useful
/// than omitting it.
struct DeviceList: View {

    @EnvironmentObject private var state: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    /// Re-read on each redraw: pairing and unpairing both change it, and it is a handful of items.
    /// `state.pairedDevicesChanged` is what makes that redraw happen after a write (see `Store`).
    private var paired: [PairedDevice] {
        _ = state.pairedDevicesChanged
        return Store.shared.pairedDevices
    }

    /// The phone that is open. It follows the focused device, so switching also decides which
    /// phone the clipboard and file buttons under the card talk to.
    private var selected: PairedDevice? {
        paired.first { $0.id == state.focusedDeviceID } ?? paired.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            // Navigation, so it sits on the panel above the card, not inside it.
            if paired.count > 1 { switcher }
            // Only the open phone's card: one without a track has no player, and keeping every
            // card laid out held the tallest one's height as an empty gap under the actions.
            if let selected {
                DeviceCard(device: selected, live: live(selected))
                    .id(selected.id)
                    .transition(.opacity)
            }
        }
    }

    private func select(_ id: String) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { state.focusedDeviceID = id }
        state.refocus()
    }

    private func live(_ device: PairedDevice) -> AppState.DeviceState? {
        state.devices.first { $0.id == device.id }
    }

    /// Up to three phones: segments under a glass thumb that can be held and dragged across them,
    /// as the system's own on macOS 26. More would not fit a readable name, so they become a menu.
    @ViewBuilder
    private var switcher: some View {
        if #available(macOS 26, *), paired.count <= 3 {
            // The system's segmented control: on macOS 26 its thumb is the Liquid Glass lens that
            // bends what it passes over, as Activity Monitor's tabs; a drawn thumb could not.
            Picker("Phone", selection: Binding(get: { selected?.id ?? "" }, set: { select($0) })) {
                ForEach(paired) { device in
                    Text(DeviceCard.name(device, live(device))).tag(device.id)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .controlSize(.large)
            // No accent: the selected segment stays a neutral lens, as Activity Monitor's tabs. Its
            // label is white either way, so in light mode the lens is grey: clear, it was white on white.
            .tint(colorScheme == .dark ? .clear : .black.opacity(0.45))
            .frame(maxWidth: .infinity)
        } else if paired.count > 3 {
            Picker("Phone", selection: Binding(get: { selected?.id ?? "" }, set: { select($0) })) {
                ForEach(paired) { device in
                    Text(DeviceCard.name(device, live(device))).tag(device.id)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        } else {
            PhoneSwitcher(phones: paired.map { ($0.id, DeviceCard.name($0, live($0))) },
                          selected: selected?.id ?? "", select: select)
        }
    }
}

/// The phone segments. The thumb follows the pointer while it is held, then settles on the phone
/// under it; a click on a name moves it there. Only the release changes the phone below, so a
/// drag across does not flash every card on the way.
private struct PhoneSwitcher: View {
    let phones: [(id: String, name: String)]
    let selected: String
    let select: (String) -> Void

    /// The pointer's x while the thumb is held.
    @State private var dragX: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let height: CGFloat = 28
    private static let inset: CGFloat = 2
    /// How far the held thumb grows on each side.
    private static let grow: CGFloat = 4

    private var held: Bool { dragX != nil }

    var body: some View {
        GeometryReader { geo in
            let width = (geo.size.width - 2 * Self.inset) / CGFloat(phones.count)
            let index = phones.firstIndex { $0.id == selected } ?? 0
            let x = dragX.map { min(max($0 - width / 2, 0), geo.size.width - 2 * Self.inset - width) }
                ?? CGFloat(index) * width
            ZStack(alignment: .leading) {
                // Placed by layout, not `offset`: glass is drawn where the view is laid out, and
                // an offset thumb stayed under the first phone.
                // Held, it grows a little past the track and lifts, as the system's thumb does;
                // by its frame, since a scale effect is not applied to glass either.
                thumb
                    .frame(width: width + (held ? Self.grow * 2 : 0),
                           height: geo.size.height - 2 * Self.inset + (held ? Self.grow * 2 : 0))
                    .padding(.leading, x - (held ? Self.grow : 0))
                HStack(spacing: 0) {
                    ForEach(Array(phones.enumerated()), id: \.element.id) { i, phone in
                        Text(phone.name)
                            .font(Theme.Font.label.weight(i == index ? .semibold : .regular))
                            .foregroundStyle(i == index ? .primary : .secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .padding(.horizontal, Theme.Space.small)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .accessibilityAddTraits(i == index ? [.isButton, .isSelected] : .isButton)
                            .accessibilityAction { select(phone.id) }
                    }
                }
            }
            .padding(Self.inset)
            // Centred in the track: a GeometryReader pins its content to the top, and the held
            // thumb grew downwards only. Centred, it grows from its middle, as the system's does.
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { dragX = $0.location.x - Self.inset }
                    .onEnded { value in
                        let i = min(max(Int((value.location.x - Self.inset) / width), 0), phones.count - 1)
                        withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.78)) {
                            dragX = nil
                            select(phones[i].id)
                        }
                    }
            )
            .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.8), value: dragX == nil)
        }
        .frame(height: Self.height)
        // The track is Liquid Glass too, as the system's segmented controls are on 26.
        .background { Color.clear.glassSurface(in: Capsule()) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Phone")
    }

    /// Liquid Glass on 26+, which lights up under the pointer while held; a raised fill before.
    @ViewBuilder
    private var thumb: some View {
        if #available(macOS 26.0, *) {
            Capsule().fill(.clear)
                .glassEffect((held ? Glass.clear : Glass.regular).tint(.white.opacity(0.12)).interactive(), in: Capsule())
                .shadow(color: .black.opacity(held ? 0.18 : 0), radius: 6, y: 2)
        } else {
            Capsule().fill(Color.primary.opacity(0.14))
                .shadow(color: .black.opacity(held ? 0.25 : 0.15), radius: held ? 5 : 2, y: 1)
        }
    }
}

/// The selected phone, top to bottom: who, state and battery on one line, the track and volume,
/// then one row of actions. Everything secondary is one click further, in the More menu.
struct DeviceCard: View {

    let device: PairedDevice
    let live: AppState.DeviceState?
    /// On the phone's page in the window, where Settings is already in the sidebar.
    var inWindow = false
    @EnvironmentObject private var state: AppState
    @ObservedObject private var mirror = ScreenMirror.shared
    /// While the phone rings: a second `find_phone` stops it, so the tile turns into Stop.
    // shortcut: the phone does not report a ring it stopped itself (Found it, 30 s); the tile
    // drops back after the same 30 s, so a tap within them can start a new ring.
    @State private var ringing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var connected: Bool { live != nil }

    static func name(_ device: PairedDevice, _ live: AppState.DeviceState?) -> String {
        AppState.displayName(live?.name ?? device.name) ?? String(localized: "Phone")
    }

    private var title: String { Self.name(device, live) }

    var body: some View {
        content.padding(.vertical, Theme.Space.tight)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: inWindow ? Theme.Space.medium : Theme.Module.gap) {
            // In the panel the phone heads it on a tile of its own, as Weather heads its menu.
            if inWindow {
                header
            } else {
                header
                    .padding(.horizontal, Theme.Module.inset)
                    .frame(height: ActionCircle.height)
                    .glassSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.wideModule, style: .continuous))
            }
            if connected {
                actions
                let playback = live?.controls.media
                let media = Store.shared.syncMedia ? playback : nil
                if media != nil || live?.controls.system != nil {
                    Divider()
                }
                if let media {
                    NowPlaying(media: media, deviceID: device.id)
                }
                if let system = live?.controls.system {
                    if inWindow {
                        SoundRow(deviceID: device.id, system: system)
                    } else {
                        SoundModule(deviceID: device.id, system: system)
                    }
                }
                MirrorStatus(deviceID: device.id, name: title,
                             canOpenOnPhone: live?.caps.contains("debugging") == true)
            } else {
                offline
            }
        }
    }

    /// Paired but not here: almost every connection problem is one of these two things. The Mac
    /// only listens (PROTOCOL §1); Connect turns the switch back on and knocks.
    private var offline: some View {
        HStack(spacing: Theme.Space.small) {
            VStack(alignment: .leading, spacing: 2) {
                if let lastSeen = device.lastSeen {
                    TimelineView(.everyMinute) { context in
                        Text("Last seen \(RelativeTime.string(lastSeen, now: context.date))")
                    }
                }
                Group {
                    if device.paused {
                        Text("To use it again, click Connect.")
                    } else if device.awaitsConnectOnPhone {
                        Text("If it does not connect, tap Connect on the phone.")
                    } else {
                        Text("Open AndroMac on the phone, on the same Wi‑Fi.")
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .font(Theme.Font.label)
            .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            if device.paused {
                Button("Connect", action: connect)
                    .prominentAction()
                    .controlSize(.small)
                    .fixedSize()
            }
        }
        .padding(.horizontal, Theme.Space.tight)
    }

    /// Who, what state and the battery on one line. Clicking the name opens this phone's entry
    /// in Settings.
    private var header: some View {
        HStack(spacing: Theme.Space.small) {
            Button {
                // In the window this is the phone's page already.
                if !inWindow { state.showMainWindow(.phone) }
            } label: {
              HStack(spacing: Theme.Space.small + 2) {
                // As Control Center's device modules: the device in a circle, filled in the
                // accent colour while it is connected.
                PhoneBadge(connected: connected)
                // As the Battery menu heads itself: the name in bold, the state under it in grey,
                // a dot before it in the state's colour.
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(Theme.Font.heading)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    // The circle before the name says the state in colour; no dot again here.
                    Text(statusLine)
                        .lineLimit(1)
                        .font(Theme.Font.label)
                    .foregroundStyle(.secondary)
                }
              }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // The address only on hover: it tells two phones apart without crowding the line.
            .help(address.map { Text("Open this phone") + Text(verbatim: " · \($0)") } ?? Text("Open this phone"))
            .accessibilityLabel("\(title), \(statusLine)")
            Spacer(minLength: Theme.Space.tight)
            // The battery belongs to the device, not to the panel: with two phones, one line at
            // the bottom could only ever describe one of them.
            if let battery = live?.battery, Store.shared.syncBattery {
                BatteryLine(battery: battery)
            }
            // Settings one click away, as Control Center's modules end with theirs.
            if !inWindow {
                IconButton(symbol: "gearshape", label: String(localized: "Settings"), onGlass: true) { state.showSettings() }
            }
            more
        }
    }

    private var address: String? { live?.host ?? device.lastAddress }

    /// Three states worth telling apart: a phone kept away is not broken, and an offline one is
    /// not rejected. With auto-connect off the link can still be up (Connect on the phone, or the
    /// switch turned off mid-session), so being connected is said first.
    private var statusLine: String {
        if connected { return String(localized: "Connected") }
        return String(localized: "Offline")
    }

    static func dotColor(device: PairedDevice, connected: Bool) -> Color {
        if connected { return .green }
        return .orange
    }

    /// The four shortcuts, always in the same place; one the phone cannot do is dimmed rather
    /// than removed, so the row does not reflow between phones.
    private var actions: some View {
        // Two by two, as Control Center lays out its wide tiles.
        Grid(horizontalSpacing: Theme.Module.gap, verticalSpacing: Theme.Module.gap) {
            GridRow {
            ActionCircle(symbol: ringing ? "stop.fill" : "bell.and.waves.left.and.right.fill",
                         title: String(localized: "Ring"),
                         subtitle: ringing ? String(localized: "Stop") : String(localized: "Find"),
                         help: ringing ? String(localized: "Stop ringing") : String(localized: "Ring this phone"),
                         active: ringing) {
                Task { await Server.shared.send(["t": "find_phone"], to: device.id) }
                ringing.toggle()
                if ringing {
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(30))
                        ringing = false
                    }
                }
            }
            .disabled(live?.caps.contains("find_phone") != true)
            mirrorButton
            }
            GridRow {
            ActionCircle(symbol: "message.fill", title: String(localized: "Messages"),
                         subtitle: String(localized: "SMS"),
                         help: String(localized: "Open messages")) {
                state.showMessages(for: device.id)
            }
            .disabled(live?.caps.contains("sms") != true)
            .contextMenu {
                Button(String(localized: "Open messages")) { state.showMessages(for: device.id) }
            }
            ActionCircle(symbol: "folder.fill", title: String(localized: "Files"),
                         subtitle: String(localized: "Send"),
                         help: String(localized: "Send files to this phone")) {
                chooseFiles()
            }
            .disabled(live?.caps.contains("file") != true)
            .contextMenu {
                Button(String(localized: "Send files to this phone")) { chooseFiles() }
                Divider()
                Button(String(localized: "Sharing Settings…")) { state.showMainWindow(.setting(.sharing)) }
            }
            }
        }
        // One container renders the four together; its spacing is under their gap, so they stay apart.
        .glassGroup(spacing: 4)
    }

    /// The same send as a drop on the panel or the share sheet (`FileSending`), from a file picker.
    private func chooseFiles() {
        NotificationCenter.default.post(name: AppState.closePanel, object: nil)
        let picker = NSOpenPanel()
        picker.allowsMultipleSelection = true
        picker.canChooseDirectories = false
        NSApp.activate(ignoringOtherApps: true)
        let id = device.id
        picker.begin { response in
            guard response == .OK else { return }
            FileSending.send(picker.urls, to: id)
        }
    }

    private var mirrorButton: some View {
        let running = mirror.phase(device.id) == .running
        let label = running ? String(localized: "Stop mirroring") : String(localized: "Mirror this phone's screen")
        return ActionCircle(symbol: running ? "rectangle.on.rectangle.slash" : "rectangle.on.rectangle",
                            title: String(localized: "Screen"),
                            subtitle: running ? String(localized: "On") : String(localized: "Mirror"),
                            help: label, active: running) {
            mirror.toggle(deviceID: device.id, host: live?.host, title: title)
        }
        .disabled(mirror.phase(device.id).busy)
        // A right click reaches the module's settings, as Control Center's tiles do.
        .contextMenu {
            Button(running ? String(localized: "Stop mirroring") : String(localized: "Mirror this phone's screen")) {
                mirror.toggle(deviceID: device.id, host: live?.host, title: title)
            }
            Divider()
            Button(String(localized: "Screen Mirroring Settings…")) { state.showMainWindow(.setting(.calls)) }
        }
    }

    private var more: some View {
        GlassMenuButton(symbol: "ellipsis", label: String(localized: "More"), onGlass: !inWindow) { moreItems }
    }

    private var moreItems: [PanelMenu.Item] {
        var items: [PanelMenu.Item] = [
            .header(String(localized: "Phone")),
            .action(String(localized: "Send my clipboard here"), symbol: "doc.on.clipboard",
                    checked: device.receivesClipboard) {
                Store.shared.updateDevice(id: device.id) { $0.receivesClipboard.toggle() }
            },
        ]
        if connected {
            if live?.caps.contains("system") == true {
                items.append(.action(String(localized: "Send a test notification from this phone"), symbol: "app.badge") {
                    Task { await Server.shared.send(["t": "system_control", "cmd": "test_notification"], to: device.id) }
                })
            }
        }
        items.append(.action(String(localized: "Forget…"), symbol: "trash", destructive: true, run: confirmForget))
        if let system = live?.controls.system {
            items += [.separator, .header(String(localized: "Ringer"))]
            items += PhoneControls.ringerItems(deviceID: device.id, system: system)
        }
        return items + [.separator, .header("AndroMac")] + MenuPanel.appMenuItems(state, settings: false)
    }

    private func confirmForget() {
        let alert = NSAlert()
        alert.messageText = String(localized: "Forget \(title)?")
        alert.informativeText = String(localized: "To use it with this Mac again, pair it again.")
        alert.addButton(withTitle: String(localized: "Forget")).hasDestructiveAction = true
        alert.addButton(withTitle: String(localized: "Cancel"))
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        Store.shared.unpair(id: device.id)
        Task { await Server.shared.disconnect(device.id) }
    }

    /// The Mac only listens (PROTOCOL §1): this turns auto-connect back on here and knocks. The
    /// phone, parked with its own switch off, dials in once and takes the newer switch.
    private func connect() {
        Task { await Server.shared.setAutoConnect(true, for: device.id) }
    }
}

// MARK: - screen mirroring

/// What screen mirroring needs from the user, one line and at most one field. Hidden while idle
/// or running: the button already says which.
private struct MirrorStatus: View {

    let deviceID: String
    let name: String
    let canOpenOnPhone: Bool
    @ObservedObject private var mirror = ScreenMirror.shared
    @State private var code = ""

    var body: some View {
        let phase = mirror.phase(deviceID)
        if let message = message(phase) {
            VStack(alignment: .leading, spacing: Theme.Space.tight) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Space.tight) {
                    if phase.busy { ProgressView().controlSize(.mini) }
                    Text(message)
                        .font(Theme.Font.label)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if !phase.busy {
                        Button { mirror.dismiss(deviceID) } label: {
                            Image(systemName: "xmark").font(Theme.Font.caption)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.tertiary)
                        .accessibilityLabel("Dismiss")
                    }
                }
                actions(phase)
            }
        }
    }

    private func message(_ phase: ScreenMirror.Phase) -> String? {
        switch phase {
        case .idle, .running: return nil
        case .starting: return String(localized: "Connecting to \(name)…")
        case .needsDebugging:
            return String(localized: "Turn on Wireless debugging on the phone, or connect it with a USB cable.")
        case .needsPairing:
            return String(localized: "On the phone, open Wireless debugging → Pair device with pairing code, and enter the code here.")
        case .needsApproval: return String(localized: "Allow USB debugging on the phone.")
        case .notInstalled: return String(localized: "Screen mirroring needs scrcpy: brew install scrcpy")
        case .failed(let reason): return reason
        }
    }

    @ViewBuilder
    private func actions(_ phase: ScreenMirror.Phase) -> some View {
        switch phase {
        case .needsPairing:
            HStack(spacing: Theme.Space.small) {
                TextField("Pairing code", text: $code)
                    .textFieldStyle(.roundedBorder)
                    .font(Theme.Font.body.monospacedDigit())
                    .frame(width: 96)
                    .onSubmit(pair)
                Button("Pair", action: pair)
                    .controlSize(.small)
                    .disabled(code.filter(\.isNumber).count != 6)
            }
        case .needsDebugging:
            HStack(spacing: Theme.Space.medium) {
                if canOpenOnPhone {
                    QuietButton(String(localized: "Open on phone")) {
                        Task {
                            await Server.shared.send(["t": "system_control", "cmd": "open_debugging"], to: deviceID)
                        }
                    }
                }
                QuietButton(String(localized: "Try again")) { mirror.retry(deviceID) }
            }
        case .needsApproval, .failed:
            QuietButton(String(localized: "Try again")) { mirror.retry(deviceID) }
        case .idle, .starting, .running, .notInstalled:
            EmptyView()
        }
    }

    private func pair() {
        guard code.filter(\.isNumber).count == 6 else { return }
        mirror.pair(deviceID: deviceID, code: code)
        code = ""
    }
}

// MARK: - phone controls

/// Ringer and volume, the two things people reach for the phone to change while it is in the next
/// room. Both are one message to the phone (`system_control`); the phone reports the result back
/// with `system`, so what is on screen is always the phone's own state rather than our guess.
struct PhoneControls: View {

    let deviceID: String
    let system: AppState.PhoneSystem
    /// "music" is the media volume; "ring", "notification" and "alarm" come from `system.streams`.
    var stream = "music"

    /// The slider's live value while dragging. Committed on release: sending on every frame would
    /// put a hundred messages on the wire for one gesture.
    @State private var dragging: Double?
    /// The level sent on release, shown until the phone reports it back: without it the knob went
    /// back to the old level for the round trip, then jumped to the new one.
    @State private var sent: Int?

    /// The volume, while something plays.
    var body: some View {
        HStack(spacing: Theme.Space.small) {
            Image(systemName: "speaker.fill")
                .font(Theme.Font.caption)
                .foregroundStyle(.secondary)
            // No `step`: a stepped macOS slider draws a tick mark per step. The value is rounded
            // when it is sent instead.
            Slider(
                value: Binding(get: { dragging ?? Double(sent ?? current) },
                               set: { dragging = $0 }),
                in: 0...Double(max(maximum, 1)),
                onEditingChanged: { editing in
                    guard !editing, let value = dragging else { return }
                    let level = Int(value.rounded())
                    sent = level
                    dragging = nil
                    Self.send("volume", level: level, stream: stream, to: deviceID)
                    // A phone that clamps the level, or never answers, still lets the knob go.
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(2))
                        if sent == level { sent = nil }
                    }
                }
            )
            .controlSize(.small)
            // In a grouped Form an unlabeled slider still takes the label column and starts mid-row.
            .labelsHidden()
            .onChange(of: current) { _, volume in if volume == sent { sent = nil } }
            .accessibilityLabel(Self.title(stream))
            .accessibilityValue("\(percent)%")
            Image(systemName: "speaker.wave.3.fill")
                .font(Theme.Font.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var current: Int { stream == "music" ? system.volume : system.streams[stream]?.value ?? 0 }
    private var maximum: Int { stream == "music" ? system.volumeMax : system.streams[stream]?.max ?? 0 }

    private var level: Int { Int((dragging ?? Double(sent ?? current)).rounded()) }

    private var percent: Int {
        maximum > 0 ? level * 100 / maximum : 0
    }

    /// The name of a volume, as Android's own Sound settings list them.
    static func title(_ stream: String) -> String {
        switch stream {
        case "ring": return String(localized: "Ringtone")
        case "notification": return String(localized: "Notifications")
        case "alarm": return String(localized: "Alarms")
        default: return String(localized: "Phone volume")
        }
    }

    static let modes: [(mode: String, symbol: String, label: String.LocalizationValue)] = [
        ("normal", "bell", "Ring"),
        ("vibrate", "iphone.radiowaves.left.and.right", "Vibrate"),
        ("silent", "bell.slash", "Silent"),
    ]

    /// The ringer modes as menu items, the current one checked.
    static func ringerItems(deviceID: String, system: AppState.PhoneSystem) -> [PanelMenu.Item] {
        var items: [PanelMenu.Item] = modes.map { option in
            // Silencing is the one mode that needs the extra grant; the other two always work.
            .action(String(localized: option.label), symbol: option.symbol,
                    checked: system.ringer == option.mode,
                    enabled: option.mode != "silent" || system.canSilence) {
                send("ringer", mode: option.mode, to: deviceID)
            }
        }
        if !system.canSilence {
            // Android refuses a silent ringer to an app without Do Not Disturb access, so say
            // where the switch is instead of letting the item fail quietly.
            items += [.note(String(localized: "Allow Do Not Disturb access on the phone to silence it"))]
        }
        return items
    }

    /// The message is built inside the task: a dictionary of `Any` cannot cross an actor boundary,
    /// and the two values it carries are plain.
    static func send(_ cmd: String, mode: String? = nil, level: Int? = nil, stream: String = "music",
                             to deviceID: String) {
        Task {
            var msg: [String: Any] = ["t": "system_control", "cmd": cmd]
            if let mode { msg["mode"] = mode }
            if let level { msg["level"] = level }
            if stream != "music" { msg["stream"] = stream }
            await Server.shared.send(msg, to: deviceID)
        }
    }
}

/// The phone's own page in the window: the panel's card with room around it, then the way to its
/// settings. The window's sidebar card opens it, and so does the phone's name in the panel.
struct PhonePage: View {
    @EnvironmentObject private var state: AppState

    /// The phone, then its calls, in the grouped form every settings page uses, so edges and
    /// widths line up with the rest of the window.
    var body: some View {
        _ = state.pairedDevicesChanged
        let paired = Store.shared.pairedDevices
        let device = paired.first { $0.id == state.focusedDeviceID } ?? paired.first
        return Group {
            if let device {
                Form {
                    Section {
                        DeviceCard(device: device, live: state.devices.first { $0.id == device.id }, inWindow: true)
                    } footer: {
                        HStack {
                            Spacer()
                            Button("Phone settings…") { state.requestedTab = .setting(.devices) }
                                .buttonStyle(.link)
                        }
                    }
                    BluetoothCallSettings()
                }
                .formStyle(.grouped)
                .softScrollEdges()
            } else {
                EmptyState(symbol: "smartphone", message: String(localized: "No phone paired"))
            }
        }
    }
}
