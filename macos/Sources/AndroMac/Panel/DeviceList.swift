// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import SwiftUI

/// Every paired phone, connected or not, one at a time.
///
/// With one phone the card is that phone. With several, a switcher across the top names them and
/// the card below is the selected one: the same layout whether there is one phone or five.
///
/// The list joins the two halves of the model: `Store.pairedDevices` is trust, written to disk and
/// outliving any connection; `AppState.devices` is reachability, which exists only while a session
/// does. A phone in the first list and not the second is offline, and saying so is more useful
/// than omitting it.
struct DeviceList: View {

    @EnvironmentObject private var state: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let _ = state.pairedDevicesChanged
        let paired = Store.shared.pairedDevices
        let selected = paired.first { $0.id == state.focusedDeviceID } ?? paired.first
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            // Navigation, so it sits on the panel above the card, not inside it.
            if paired.count > 1 { switcher(paired, selected: selected) }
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
        withAnimation(reduceMotion ? nil : Theme.Motion.move) { state.focusedDeviceID = id }
        state.refocus()
    }

    private func live(_ device: PairedDevice) -> AppState.DeviceState? {
        state.devices.first { $0.id == device.id }
    }

    /// Up to three phones: the system's tabs, whose glass can be held and dragged across them, as in
    /// Activity Monitor. More would not fit a readable name, so they become a menu.
    @ViewBuilder
    private func switcher(_ paired: [PairedDevice], selected: PairedDevice?) -> some View {
        let selection = Binding(get: { selected?.id ?? "" }, set: { select($0) })
        if paired.count > 3 {
            Picker("Phone", selection: selection) {
                ForEach(paired) { device in
                    Text(DeviceCard.name(device, live(device))).tag(device.id)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        } else if #available(macOS 27.0, *) {
            Picker("Phone", selection: selection) {
                ForEach(paired) { device in
                    Text(Self.fitted(DeviceCard.name(device, live(device)), phones: paired.count)).tag(device.id)
                }
            }
            .labelsHidden()
            .tabs()
            .controlSize(.large)
            .buttonSizing(.flexible)
        } else {
            PhoneSwitcher(phones: paired.map { ($0.id, DeviceCard.name($0, live($0))) },
                          selected: selected?.id ?? "", select: select)
        }
    }

    /// The system's tabs grow with their longest name, past the panel's edge, instead of shortening it.
    private static func fitted(_ name: String, phones: Int) -> String {
        let room = (Theme.panelWidth - 2 * Theme.panelInset) / CGFloat(phones) - 26
        func fits(_ text: String) -> Bool {
            (text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: NSFont.systemFontSize(for: .large))]).width <= room
        }
        guard !fits(name) else { return name }
        return (1..<name.count).lazy.map { cut in
            let kept = name.count - cut
            return name.prefix((kept + 1) / 2) + "…" + name.suffix(kept / 2)
        }.first(where: fits) ?? "…"
    }
}

/// The phone segments before macOS 27. The thumb follows the pointer while it is held, then settles on the phone
/// under it; a click on a name moves it there. Only the release changes the phone below, so a
/// drag across does not flash every card on the way.
private struct PhoneSwitcher: View {
    let phones: [(id: String, name: String)]
    let selected: String
    let select: (String) -> Void

    @GestureState private var drag: DragGesture.Value?
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let height: CGFloat = 28
    private static let inset: CGFloat = 2
    /// How far the held thumb grows on each side.
    private static let grow: CGFloat = 4

    private var held: Bool { drag != nil && !reduceMotion }
    private var index: Int { phones.firstIndex { $0.id == selected } ?? 0 }

    var body: some View {
        GeometryReader { geo in
            let width = (geo.size.width - 2 * Self.inset) / CGFloat(phones.count)
            let position: (DragGesture.Value) -> CGFloat = { value in
                let x = value.location.x
                return (direction == .rightToLeft ? geo.size.width - x : x) - Self.inset
            }
            let x = drag.map { min(max(position($0) - width / 2, 0), geo.size.width - 2 * Self.inset - width) }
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
                            .foregroundStyle(.primary.opacity(i == index ? 1 : 0.78))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .padding(.horizontal, Theme.Space.small)
                            .frame(width: width)
                            .frame(maxHeight: .infinity)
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
                    .updating($drag) { value, state, _ in state = value }
                    .onEnded { value in
                        let i = min(max(Int(position(value) / width), 0), phones.count - 1)
                        if i != index { select(phones[i].id) }
                    }
            )
            .animation(reduceMotion ? nil : Theme.Motion.move, value: held)
        }
        .frame(height: Self.height)
        // Only the moving lens is glass. A second glass layer here would sit directly under it.
        .background(.fill.tertiary, in: Capsule())
        .contentShape(.focusEffect, Capsule())
        .focusable(interactions: .activate)
        .onKeyPress(keys: [.leftArrow, .rightArrow]) { key in
            let forward = (key.key == .rightArrow) == (direction == .leftToRight)
            let next = index + (forward ? 1 : -1)
            guard phones.indices.contains(next) else { return .ignored }
            select(phones[next].id)
            return .handled
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Phone")
    }

    /// Liquid Glass on 26+, which lights up under the pointer while held; a raised fill before.
    @ViewBuilder
    private var thumb: some View {
        if reduceTransparency {
            Capsule().fill(Color(nsColor: .controlBackgroundColor))
        } else if #available(macOS 26.0, *) {
            Capsule().fill(.clear)
                .glassEffect(.regular.tint(.white.opacity(0.12)).interactive(!reduceMotion), in: Capsule())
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
    @ObservedObject private var wallpaper = PhoneWallpaper.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dropping) private var dropping
    @AppStorage(PanelPart.apps.key) private var hidesApps = false
    @AppStorage(PanelPart.sound.key) private var hidesSound = false

    private var connected: Bool { live != nil }
    private var ringing: Bool { state.ringing.contains(device.id) }

    static func name(_ device: PairedDevice, _ live: AppState.DeviceState?) -> String {
        AppState.displayName(live?.name ?? device.name) ?? String(localized: "Phone")
    }

    private var title: String { Self.name(device, live) }

    var body: some View {
        content.padding(.vertical, Theme.Space.tight)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Theme.Space.medium) {
            if inWindow { hero } else { header.frame(minHeight: Theme.Module.circle) }
            if connected {
                if !inWindow { actions }
#if !APPSTORE
                // Under the button that asked for it.
                MirrorStatus(deviceID: device.id, name: title,
                             canOpenOnPhone: live?.caps.contains("debugging") == true)
                if !inWindow, let live, !hidesApps { RecentApps(phone: live) }
#endif
                let playback = live?.controls.media
                let media = Store.shared.syncMedia ? playback : nil
                let activities = LiveActivities.shared.items.filter { $0.peer == device.id }
                ForEach(activities.prefix(3)) { item in
                    LiveCard(item: item, underPhone: true)
                        .padding(Theme.cardInset)
                        .contentSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
                        .transition(.section)
                }
                if let media {
                    NowPlaying(media: media, deviceID: device.id).transition(.section)
                }
                if let system = live?.controls.system, inWindow || !hidesSound {
                    SoundModule(deviceID: device.id, system: system, inWindow: inWindow)
                }
            } else if !inWindow {
                offline
            }
        }
        // What stands under a card makes room for it in the same movement.
        .animation(reduceMotion ? nil : Theme.Motion.unfold, value: cards)
    }

    /// The cards that come and go by themselves, and the player's line, which changes its height.
    private var cards: [String] {
        let media = Store.shared.syncMedia ? live?.controls.media : nil
        return LiveActivities.shared.items.filter { $0.peer == device.id }.prefix(3).map(\.id)
            + (media == nil ? [] : [media?.progress == nil ? "player" : "player with a line"])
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
                    if device.name.isEmpty {
                        Text("Now tap Pair on the phone.")
                    } else if device.paused {
                        Text("Disconnected until you click Connect or restart AndroMac.")
                    } else if device.awaitsConnectOnPhone {
                        Text("If it does not connect, tap Connect on the phone.")
                    } else {
                        Text("Open AndroMac on the phone, on the same Wi‑Fi. If it is with another Mac, choose this one there: Settings → Connection.")
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .font(Theme.Font.label)
            .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            if device.paused {
                Button("Connect") { state.connect(device.id) }
                    .disabled(state.connecting.contains(device.id))
                    .prominentAction()
                    .controlSize(.small)
                    .fixedSize()
            }
        }
    }

    /// Who, and under the name the state and the battery, so a long name has the line to itself.
    /// Clicking it opens this phone's entry in Settings.
    private var header: some View {
        HStack(spacing: Theme.Space.small) {
            Button { state.showMainWindow(.phone) } label: {
              HStack(spacing: Theme.Space.small) {
                PhoneBadge(id: device.id, connected: connected)
                // As the Battery menu heads itself: the name in bold, the state under it in grey,
                // a dot before it in the state's colour.
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(Theme.Font.heading)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    // The circle before the name says the state in colour; no dot again here.
                    HStack(spacing: Theme.Space.tight) {
                        Text(statusLine).lineLimit(1)
                        if let battery = AppState.Battery.shown(device, live) {
                            Text(verbatim: "·")
                            BatteryLine(battery: battery)
                        }
                    }
                    .font(Theme.Font.label)
                    .foregroundStyle(Theme.detail)
                }
                // The row runs up to the buttons, as every row of the panel runs to its edge.
                Spacer(minLength: 0)
              }
                // The same room on all four sides of the highlight, without moving what is in it.
                .padding(.vertical, Theme.highlightBleed)
                .contentShape(Rectangle())
                .hoverHighlight()
            }
            .buttonStyle(.plain)
            .padding(.vertical, -Theme.highlightBleed)
            // The address only on hover: it tells two phones apart without crowding the line.
            .help(address.map { Text(verbatim: "\(String(localized: "Open this phone")) · \($0)") } ?? Text("Open this phone"))
            .accessibilityElement(children: .combine)
            // Settings one click away, beside More, as the gear in a System Settings pane.
            HStack(spacing: 0) {
                IconButton(symbol: "gearshape", label: String(localized: "Settings")) { state.showSettings() }
                    .help("Settings")
                more
            }
            // The dots, not the round target around them, end on the panel's edge.
            .padding(.trailing, -Theme.highlightBleed)
        }
    }

    /// The window's page opens as a device does in System Settings: its picture, its name and its
    /// state in the middle.
    private var hero: some View {
        HStack(spacing: Theme.Space.large) {
            PhonePicture(connected: connected, battery: Store.shared.syncBattery ? live?.battery : nil, picture: wallpaper.image(for: device.id), colors: device.about?.colors)
            VStack(alignment: .leading, spacing: Theme.Space.large) {
                HStack(alignment: .top, spacing: Theme.Space.small) {
                    VStack(alignment: .leading, spacing: Theme.Space.tight) {
                        Text(title).font(.title.weight(.semibold)).lineLimit(2)
                        HStack(spacing: Theme.Space.tight) {
                            Text(statusLine)
                            if let battery = AppState.Battery.shown(device, live) {
                                Text(verbatim: "·")
                                BatteryLine(battery: battery)
                            }
                        }
                        .foregroundStyle(Theme.detail)
                        if let alarm = NextAlarm.shown(live?.controls.system?.nextAlarm) {
                            Text("Next alarm: \(alarm.formatted(date: .omitted, time: .shortened))")
                                .foregroundStyle(Theme.detail)
                        }
                    }
                    Spacer(minLength: 0)
                    // The link's own switch stands in the open, across from the state it changes, as tall
                    // as the circle beside it.
                    HStack(spacing: Theme.Space.small) {
                        if canDisconnect {
                            Button("Disconnect", action: disconnect).controlSize(.large).fixedSize()
                                .help("Stays off until you connect or restart AndroMac")
                        }
                        more
                    }
                }
                if connected {
                    // The first circle under the name: each stands in the middle of its wider label.
                    actions.padding(.leading, (Theme.Module.circle - ActionCircle.nameWidth) / 2)
                } else {
                    offline
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Theme.Space.small)
    }

    private var address: String? { live?.host ?? device.lastAddress }

    /// Three states worth telling apart: a phone kept away is not broken, and an offline one is
    /// not rejected. With auto-connect off the link can still be up (Connect on the phone, or the
    /// switch turned off mid-session), so being connected is said first.
    private var statusLine: String {
        if connected { return String(localized: "Connected") }
        return state.connecting.contains(device.id) ? String(localized: "Connecting…") : String(localized: "Offline")
    }

    /// The four shortcuts, always in the same place; one the phone cannot do is dimmed rather
    /// than removed, so the row does not reflow between phones.
    private var actions: some View {
        HStack(spacing: inWindow ? Theme.Space.small : 0) {
            ActionCircle(symbol: ringing ? "stop.fill" : "bell.and.waves.left.and.right.fill",
                         help: ringing ? String(localized: "Stop ringing") : String(localized: "Ring this phone"),
                         name: String(localized: "Ring Phone"),
                         active: ringing) { state.ring(device.id) }
            .disabled(live?.caps.contains("find_phone") != true)
            if !inWindow { Spacer(minLength: 0) }
#if !APPSTORE
            mirrorButton
            if !inWindow { Spacer(minLength: 0) }
#endif
            ActionCircle(symbol: "message.fill",
                         help: String(localized: "Open messages"), name: String(localized: "Messages")) {
                state.showMessages(for: device.id)
            }
            .disabled(live?.caps.contains("sms") != true)
            .contextMenu {
                Button(String(localized: "Open messages"), systemImage: "message") { state.showMessages(for: device.id) }
            }
            if !inWindow { Spacer(minLength: 0) }
            ActionCircle(symbol: "folder.fill",
                         help: String(localized: "Send files to this phone"),
                         name: dropping ? String(localized: "Drop to send") : String(localized: "Send files"),
                         active: dropping) {
                FileSending.choose(for: device.id)
            }
            .disabled(live?.caps.contains("file") != true)
            .contextMenu {
                Button(String(localized: "Send files to this phone"), systemImage: "folder") { FileSending.choose(for: device.id) }
                Divider()
                Button(String(localized: "File Settings…"), systemImage: "gearshape") { state.showMainWindow(.setting(.files)) }
            }
        }
    }

#if !APPSTORE
    private var mirrorButton: some View {
        let running = mirror.isMirroring(device.id)
        let label = running ? String(localized: "Stop mirroring") : String(localized: "Mirror this phone’s screen")
        return ActionCircle(symbol: running ? "rectangle.on.rectangle.slash" : "rectangle.on.rectangle",
                            help: label, name: String(localized: "Screen"), active: running) {
            mirror.toggle(deviceID: device.id, host: live?.host, title: title)
        }
        .disabled(mirror.phase(device.id).busy)
        // A right click reaches the module's settings, as Control Center's tiles do.
        .contextMenu {
            Button(running ? String(localized: "Stop mirroring") : String(localized: "Mirror this phone’s screen"),
                   systemImage: running ? "stop.circle" : "rectangle.on.rectangle") {
                mirror.toggle(deviceID: device.id, host: live?.host, title: title)
            }
            Button(String(localized: "Open an App…"), systemImage: "square.grid.2x2") { state.showMainWindow(.apps) }
                .disabled(live?.caps.contains("apps") != true)
            Divider()
            if running {
                MirrorOptions(device: device.id, compact: true)
                Divider()
            }
            Button(String(localized: "Screen Mirroring Settings…"), systemImage: "gearshape") { state.showMainWindow(.setting(.control)) }
        }
    }
#endif

    private var more: some View {
        GlassMenuButton(symbol: "ellipsis", label: String(localized: "More")) { moreItems }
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
#if !APPSTORE
            let sound = mirror.isPlayingSound(of: device.id)
            items.append(.action(sound ? String(localized: "Stop the phone’s sound") : String(localized: "Play the phone’s sound here"),
                                 symbol: sound ? "speaker.slash" : "hifispeaker",
                                 enabled: !mirror.phase(device.id).busy && (sound || !mirror.isMirroring(device.id))) {
                mirror.toggleSound(of: device.id, host: live?.host, title: title)
            })
#endif
        }
        if let system = live?.controls.system {
            items.append(.submenu(String(localized: "Ringer"), symbol: "speaker.wave.2", PhoneControls.ringerItems(deviceID: device.id, system: system)))
        }
        // What ends the link stands apart from what uses it.
        items.append(.separator)
        if Store.shared.sharesSettings {
            let auto = SharedSettings.shared.binding(.autoConnect)
            items.append(.action(String(localized: "Connect automatically"), symbol: "arrow.triangle.2.circlepath",
                                 checked: auto.wrappedValue) { auto.wrappedValue.toggle() })
        }
        if canDisconnect, !inWindow {
            items.append(.action(String(localized: "Disconnect"), symbol: "xmark.circle", run: disconnect))
        } else if !connected {
            items.append(.action(String(localized: "Connect"), symbol: "arrow.clockwise", enabled: !state.connecting.contains(device.id)) { state.connect(device.id) })
        }
        items.append(.action(String(localized: "Forget…"), symbol: "trash", destructive: true, run: { Self.confirmForget(device, title: title) }))
        return items + [.separator, .header("AndroMac")] + MenuPanel.appMenuItems(state, settings: !inWindow)
    }

    static func confirmForget(_ device: PairedDevice, title: String) {
        let alert = NSAlert()
        alert.messageText = String(localized: "Forget \(title)?")
        alert.informativeText = Store.shared.pairedDevices.count > 1
            ? String(localized: "Its notifications are removed from this Mac. To use it again, pair it again.")
            : String(localized: "The notification and clipboard histories on this Mac are cleared. To use it again, pair it again.")
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.addButton(withTitle: String(localized: "Forget")).hasDestructiveAction = true
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        AppState.forget(device.id)
    }

    /// Only a phone that understands it would stay away; an older one dials straight back.
    private var canDisconnect: Bool { live?.caps.contains("disconnect") == true }

    private func disconnect() {
        Task { await Server.shared.hangUp(device.id) }
    }
}

// MARK: - screen mirroring

#if !APPSTORE
/// What screen mirroring needs from the user, one line and at most one field. Hidden while idle
/// or running: the button already says which.
struct MirrorStatus: View {

    let deviceID: String
    let name: String
    let canOpenOnPhone: Bool
    @ObservedObject private var mirror = ScreenMirror.shared
    @State private var code = ""
    /// The phone cannot scan, so its six digits are typed here.
    @State private var typing = false

    var body: some View {
        let phase = mirror.phase(deviceID)
        if let message = message(phase) {
            VStack(alignment: .leading, spacing: Theme.Space.tight) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Space.tight) {
                    if phase.busy { ProgressView().controlSize(.mini).accessibilityHidden(true) }
                    Text(message)
                        .font(Theme.Font.label)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if phase != .starting {
                        Button { mirror.dismiss(deviceID) } label: {
                            Image(systemName: "xmark").font(Theme.Font.caption)
                                .frame(width: Theme.Size.actionRow, height: Theme.Size.actionRow)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.detail)
                        .accessibilityLabel("Dismiss")
                        .help("Dismiss")
                    }
                }
                actions(phase)
            }
        }
    }

    /// AndroMac on the phone may turn Wireless debugging on by itself.
    private var switches: Bool { AppState.shared.devices.first { $0.id == deviceID }?.controls.system?.debuggingSwitch == true }

    private func message(_ phase: ScreenMirror.Phase) -> String? {
        switch phase {
        case .idle: return nil
        case .starting: return String(localized: "Connecting to \(name)…")
        case .offersSwitch:
            return String(localized: "\(name) turns Wireless debugging off when it restarts. Let AndroMac turn it on again when you open the phone here?")
        case .needsDebugging where switches && !mirror.stuck.contains(deviceID):
            return String(localized: "Turning on Wireless debugging… If the phone asks, allow it there.")
        case .needsDebugging:
            return String(localized: "Turn on Wireless debugging on the phone, or connect it with a USB cable.")
        case .needsPairing:
            return typing ? String(localized: "On the phone, open Wireless debugging → Pair device with pairing code, and enter the code here.")
                : String(localized: "On the phone, open Wireless debugging → Pair device with QR code, and point it here.")
        case .needsApproval: return String(localized: "Allow USB debugging on the phone.")
        case .needsUnlock: return String(localized: "Unlock your phone. It opens here by itself.")
        case .notInstalled: return String(localized: "Screen mirroring needs scrcpy: brew install scrcpy")
        case .away: return String(localized: "Screen mirroring works when the phone is on this Mac’s network.")
        case .blockedByShizuku: return ScreenMirror.unencrypted(shizuku: true)
        case .failed(let reason), .warning(let reason), .note(let reason): return reason
        }
    }

    @ViewBuilder
    private func actions(_ phase: ScreenMirror.Phase) -> some View {
        switch phase {
        case .needsPairing:
            if typing {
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
            } else if let invitation = mirror.invitations[deviceID] {
                QRCode(invitation.text, maxSize: 132)
                    .accessibilityElement()
                    .accessibilityLabel("QR code to pair the phone")
            }
            HStack(spacing: Theme.Space.medium) {
                openOnPhone
                QuietButton(typing ? String(localized: "Use the QR code") : String(localized: "Use a code instead")) { typing.toggle() }
            }
        case .needsDebugging:
            HStack(spacing: Theme.Space.medium) {
                openOnPhone
                QuietButton(String(localized: "Try again")) { mirror.retry(deviceID, pressed: true) }
            }
        case .offersSwitch:
            QuietButton(String(localized: "Allow")) {
                guard let phone = AppState.shared.devices.first(where: { $0.id == deviceID }) else { return }
                Task { _ = await mirror.letTurnOnDebugging(true, on: phone) }
            }
        case .blockedByShizuku:
            QuietButton(String(localized: "Stop Shizuku and continue")) { mirror.retry(deviceID, pressed: true, stopsShizuku: true) }
        case .needsApproval, .away, .failed:
            QuietButton(String(localized: "Try again")) { mirror.retry(deviceID) }
        case .needsUnlock:
            QuietButton(String(localized: "Unlock it less often…")) {
                NSWorkspace.shared.open(Release.stayOpenURL(language: Bundle.main.preferredLocalizations.first ?? "en"))
            }
        case .idle, .starting, .notInstalled, .warning, .note:
            EmptyView()
        }
    }

    @ViewBuilder
    private var openOnPhone: some View {
        if canOpenOnPhone {
            QuietButton(String(localized: "Open on phone")) {
                Task { await ScreenMirror.openDebugging(on: deviceID) }
            }
        }
    }

    private func pair() {
        guard code.filter(\.isNumber).count == 6 else { return }
        mirror.pair(deviceID: deviceID, code: code)
        code = ""
    }
}
#endif

// MARK: - phone controls

/// Ringer and volume, the two things people reach for the phone to change while it is in the next
/// room. Both are one message to the phone (`system_control`); the phone reports the result back
/// with `system`, so what is on screen is always the phone's own state rather than our guess.
struct PhoneControls: View {

    let deviceID: String
    let system: AppState.PhoneSystem
    /// "music" is the media volume; "ring", "notification" and "alarm" come from `system.streams`.
    var stream = "music"
    var inWindow = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var held = false
    @State private var width: CGFloat = 200
    /// The bar's live value while dragging. Committed on release: sending on every frame would
    /// put a hundred messages on the wire for one gesture.
    @State private var dragging: Double?
    /// Where the knob was let go. It stays there while the phone's level is the one it stands for:
    /// a phone has 15 to 30 steps, and moving on to the nearest one showed as a jump.
    @State private var place: Double?
    /// The level sent on release and not reported back yet: until then the phone's old one is not shown.
    @State private var sent: Int?
    /// The level the speaker silenced, which it brings back.
    @State private var beforeMute: Int?

    /// The volume, while something plays.
    var body: some View {
        HStack(spacing: Theme.Space.small) {
            // The speaker silences this volume and brings it back.
            Button(action: mute) {
                speaker(level == 0 ? "speaker.slash.fill" : "speaker.fill")
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                    .frame(width: Theme.Size.capsule, height: Theme.Size.capsule)
                    .contentShape(Circle())
                    .hoverCircle()
            }
            .buttonStyle(PressDown())
            // Its glyph stays under the card's title; the plate reaches past it.
            .padding(.leading, -5)
            .padding(.trailing, -Theme.Space.tight)
            .help(level == 0 ? "Unmute" : "Mute")
            .accessibilityLabel(level == 0 ? Text("Unmute") : Text("Mute"))
            // The system's own slider: its knob turns to glass while it is held.
            Slider(value: Binding(get: { shown }, set: { move($0) }),
                   in: 0...Double(max(maximum, 1))) { editing in
                held = editing
                if !editing { letGo() }
            }
            .labelsHidden()
            .controlSize(.small)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = max($0, 1) }
            .modifier(WheelControl(vertical: !inWindow) { step in
                held = true
                dragging = min(max(shown + step / width * Double(max(maximum, 1)), 0), Double(max(maximum, 1)))
            } ended: {
                held = false
                letGo()
            })
            // The trackpad's tick at either end.
            .sensoryFeedback(.alignment, trigger: level == 0 || level == maximum) { _, end in end && held }
            .animation(reduceMotion || held ? nil : Theme.Motion.move, value: shown)
            .onChange(of: current) { _, volume in
                if volume == sent { sent = nil } else if sent == nil { place = nil }
            }
            .accessibilityLabel(Self.title(stream))
            .accessibilityValue("\(percent)%")
            speaker("speaker.wave.3.fill")
        }
    }

    private func speaker(_ symbol: String) -> some View {
        Image(systemName: symbol).font(Theme.Font.label).foregroundStyle(.secondary)
    }

    private func mute() {
        if level > 0 { beforeMute = level; set(0) } else { set(beforeMute ?? max(1, maximum / 3)) }
    }

    private var shown: Double { dragging ?? place ?? Double(current) }

    private func letGo() {
        guard let dragging else { return }
        set(Int(dragging.rounded()), at: dragging)
    }

    private var current: Int { stream == "music" ? system.volume : system.streams[stream]?.value ?? 0 }
    private var maximum: Int { stream == "music" ? system.volumeMax : system.streams[stream]?.max ?? 0 }

    /// The arrow keys move the knob without holding it, so each step is sent at once.
    private func move(_ value: Double) {
        if held { dragging = value } else { set(Int(value.rounded())) }
    }

    private func set(_ level: Int, at place: Double? = nil) {
        sent = level
        self.place = place ?? Double(level)
        dragging = nil
        Self.send("volume", level: level, stream: stream, to: deviceID)
        // A phone that clamps the level, or never answers, still lets the bar go.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            if sent == level { sent = nil; if current != level { self.place = nil } }
        }
    }

    private var level: Int { Int(shown.rounded()) }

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
        ("normal", "bell.fill", "Ring"),
        ("vibrate", "bell.and.waveform.fill", "Vibrate"),
        ("silent", "bell.slash.fill", "Silent"),
    ]

    /// The ringer modes as menu items, the current one checked.
    static func ringerItems(deviceID: String, system: AppState.PhoneSystem) -> [PanelMenu.Item] {
        var items: [PanelMenu.Item] = modes.map { option in
            // Silencing is the one mode that needs the extra grant; the other two always work.
            .action(String(localized: option.label), symbol: option.symbol,
                    checked: system.ringer == option.mode,
                    enabled: option.mode != "silent" || system.canSilence) {
                AppState.shared.setRinger(option.mode, on: deviceID)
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
                     temporary: Bool = false, to deviceID: String) {
        Task {
            var msg: [String: Any] = ["t": "system_control", "cmd": cmd]
            if let mode { msg["mode"] = mode }
            if let level { msg["level"] = level }
            if stream != "music" { msg["stream"] = stream }
            if temporary { msg["temporary"] = true }
            await Server.shared.send(msg, to: deviceID)
        }
    }
}

/// The phone's own page in the window: the panel's card with room around it, then the way to its
/// settings. The window's sidebar card opens it, and so does the phone's name in the panel.
/// What the phone tells about its battery, a line for each thing it knows.
private struct BatterySection: View {
    let battery: AppState.Battery
    /// When it was so, for a phone that is away.
    var seen: Date?

    var body: some View {
        Section("Battery") {
            if let seen { LabeledContent("Last seen") { RelativeTime(date: seen) } }
            LabeledContent("Level") { BatteryBadge(percent: battery.level, charging: battery.charging) }
            let state = BatteryLine.label(battery.status)
            LabeledContent("State", value: state.prefix(1).uppercased(with: .current) + state.dropFirst())
            if let left = battery.timeLeft { LabeledContent("Time remaining", value: left) }
            if let celsius = battery.temperature {
                LabeledContent("Temperature", value: Measurement(value: celsius, unit: UnitTemperature.celsius)
                    .formatted(.measurement(width: .abbreviated, numberFormatStyle: .number.precision(.fractionLength(0)))))
            }
            if let cycles = battery.cycles { LabeledContent("Charge cycles", value: cycles.formatted()) }
        }
    }
}

struct PhonePage: View {
    @EnvironmentObject private var state: AppState

    /// As System Settings lists a device's details: what it is, then where it is and whose key it has.
    @ViewBuilder
    private func about(_ device: PairedDevice, _ live: AppState.DeviceState?) -> some View {
        Section("About this phone") {
            if let about = device.about {
                LabeledContent("Model", value: about.model)
                LabeledContent("Version", value: "Android \(about.os)")
                if let patch = about.patch {
                    LabeledContent("Security update", value: patch.formatted(date: .long, time: .omitted))
                }
                if !about.app.isEmpty { LabeledContent("AndroMac", value: about.app) }
            }
            if let address = live?.host ?? device.lastAddress { LabeledContent("IP address", value: address) }
            if device.pairedAt > .distantPast {
                LabeledContent("Paired", value: device.pairedAt.formatted(date: .long, time: .omitted))
            }
            LabeledContent("Key fingerprint") { Text(device.shortFingerprint).monospaced() }
        }
        .textSelection(.enabled)
    }

    /// The phone, then what it is, in the grouped form every settings page uses, so edges and
    /// widths line up with the rest of the window.
    var body: some View {
        let _ = state.pairedDevicesChanged
        let paired = Store.shared.pairedDevices
        let device = paired.first { $0.id == state.focusedDeviceID } ?? paired.first
        return Group {
            if let device {
                Form {
                    Section {
                        Button { state.follow(.setting(.devices)) } label: {
                            // Not LabeledContent: it puts the chevron on the first line's baseline.
                            HStack {
                                SettingLabel(symbol: "gearshape", title: String(localized: "Phone settings"),
                                             detail: String(localized: "Pairing, battery and alerts"))
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(Theme.Font.label.weight(.semibold)).foregroundStyle(.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } header: {
                        // The phone stands on the page itself, as This Mac does in About. As a row the form
                        // put a plate behind it, and the track and the volume were cards on a card.
                        DeviceCard(device: device, live: state.devices.first { $0.id == device.id }, inWindow: true)
                            .id(device.id)      // another phone's card starts closed
                            .font(Theme.Font.body)
                            .foregroundStyle(.primary)
                            // Out to the edges of the form's own plates.
                            .padding(.horizontal, -Theme.listInset)
                            .task(id: "\(device.id) \(device.about?.colors ?? []) \(state.devices.first { $0.id == device.id }?.controls.system?.wirelessDebugging == true)") {
                                await PhoneWallpaper.shared.refresh(device.id)
                            }
                    }
                    let live = state.devices.first { $0.id == device.id }
                    if let battery = AppState.Battery.shown(device, live) {
                        BatterySection(battery: battery, seen: live == nil ? device.lastBattery?.date : nil)
                    }
                    about(device, state.devices.first { $0.id == device.id })
                }
                .formStyle(.grouped)
                .softScrollEdges()
            } else {
                EmptyState(symbol: "smartphone", message: String(localized: "No phone paired"))
            }
        }
    }
}
