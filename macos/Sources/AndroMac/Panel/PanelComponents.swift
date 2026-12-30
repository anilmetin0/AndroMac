// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

// The small building blocks of the menu bar panel.

extension View {
    /// The row's one action for the keyboard and VoiceOver; the mouse has the whole row for it.
    fileprivate func rowActivation(_ action: @escaping () -> Void) -> some View {
        focusable(interactions: .activate)
            .onKeyPress(keys: [.space, .return]) { _ in
                action()
                return .handled
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
    }

    /// The menu-item highlight macOS draws under the pointer, bled past the row's edges so the
    /// text column does not move.
    /// Tiles that stand side by side keep it to themselves, with no `bleed`.
    func hoverHighlight(bleed: CGFloat = Theme.highlightBleed) -> some View { modifier(HoverHighlight(bleed: bleed)) }
}

extension View {
    /// The round highlight a bare glyph button gets under the pointer.
    func hoverCircle() -> some View { modifier(HoverCircle()) }
}

private struct HoverCircle: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false
    func body(content: Content) -> some View {
        content
            .background(Circle().fill(hovered ? Theme.hover : .clear))
            .onHover { hovered = $0 }
            .animation(reduceMotion ? nil : Theme.Motion.hover, value: hovered)
    }
}

/// Builds its content again when the pointer comes and goes, for controls that show only under it.
struct HoverReveal<Content: View>: View {
    @ViewBuilder let content: (Bool) -> Content
    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        content(hovered)
            .onHover { hovered = $0 }
            .animation(reduceMotion ? nil : Theme.Motion.hover, value: hovered)
    }
}

private struct HoverHighlight: ViewModifier {
    let bleed: CGFloat
    @State private var hovered = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous)
                    .fill(hovered && enabled ? Theme.hover : .clear)
                    .padding(.horizontal, -bleed)
            }
            .onHover { hovered = $0 }
            .animation(reduceMotion ? nil : Theme.Motion.hover, value: hovered)
    }
}

extension View {
    /// Notification Center's swipe: swiped left, with two fingers or dragged with the pointer, the
    /// row uncovers a Clear button and stays there; Clear removes it, a swipe back or a click on
    /// the row covers it again. Only a swipe across most of the row removes it at once.
    @ViewBuilder
    /// `pointer: false` where text can be selected: dragging across it to select removed the row.
    /// `room` is what the row keeps free around its card: Clear is as tall as the card, and the card
    /// leaves under the pane's edge, `room.leading` away, instead of fading out in mid-air.
    func swipeToRemove(pointer: Bool = true, room: EdgeInsets = EdgeInsets(top: 0, leading: Theme.panelInset, bottom: 0, trailing: 0),
                       _ onRemove: @escaping () -> Void) -> some View {
        // Our own even on 27: the system's swipe outside a List draws a small red pill, where
        // Notification Center uncovers a full-height Clear.
        modifier(SwipeToRemove(pointer: pointer, room: room, onRemove: onRemove))
    }
}

extension Notification.Name {
    static let resetPanelSwipe = Notification.Name("andromac.resetPanelSwipe")
}

/// The row under the pointer, for the window's own sideways swipe (`PageSwipe`): a row takes a swipe
/// to the left, and either way while it stands open.
@MainActor enum SwipeRow {
    static var under: UUID?
    static var open: UUID?
}

/// How far something moves sideways, with where it is on the screen right now: while it animates, the
/// state already holds the end. Fingers set down on a moving row or page take it up from there.
struct Glide: ViewModifier, Animatable {
    @MainActor final class Shown { var x: CGFloat = 0 }
    /// Ends the spring under way at the value set with it. Set without an animation, the value would
    /// come on top of what the spring still had to go, and the thing jumped. Only a spring takes over
    /// from another one.
    static let halt = Animation.spring(duration: 0.01)

    var x: CGFloat
    let shown: Shown
    /// For a row: how far left of itself it may still be seen, where it fades out.
    var edge: CGFloat?
    nonisolated var animatableData: CGFloat {
        get { x }
        set { x = newValue }
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        let _ = shown.x = x
        if let edge {
            row(content, edge)
        } else {
            // Without a mask: under one, Messages' split view slid beneath the sidebar.
            content.offset(x: x)
        }
    }

    private func row(_ content: Content, _ edge: CGFloat) -> some View {
        let swiped = x < 0
        return content
            // The row's own trailing controls give way to Clear while it is swiped.
            .environment(\.swiping, swiped)
            .offset(x: x)
            // The part sliding off fades out at the pane's edge instead of being cut there.
            .mask {
                if swiped {
                    HStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                            .frame(width: Theme.Space.small)
                        Color.black
                    }
                    .padding(.leading, -edge)
                    // Room below for a stack's edges, which hang under the card.
                    .padding(.bottom, -16)
                } else {
                    Rectangle().padding(-40)
                }
            }
    }
}

private struct SwipeToRemove: ViewModifier {
    let pointer: Bool
    let room: EdgeInsets
    let onRemove: () -> Void
    /// Where the row rests: 0, or `-reveal` with Clear showing.
    @State private var rest: CGFloat = DemoMode.swiped ? -Self.reveal : 0
    /// The live swipe on top of it.
    @State private var delta: CGFloat = 0
    /// Has moved once: Clear stays behind it from then on, so it also leaves with the row's way back.
    @State private var swiped = DemoMode.swiped
    @State private var monitor: Any?
    @State private var removing = false
    @State private var shown = Glide.Shown()
    /// Whether the two-finger gesture under way moves this row, once it has shown where it is going.
    /// One that began elsewhere never does: the pointer left that row half way.
    @State private var gesture = Gesture.other
    @GestureState private var dragging = false
    private enum Gesture { case starting, swipe, other }
    /// How far the row would coast if let go now, so a short flick opens or closes it.
    @State private var coast: CGFloat = 0
    /// The window's rows are wider than the panel's.
    @State private var width: CGFloat = Theme.panelWidth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var offset: CGFloat { min(0, rest + delta) }
    /// Letting go now clears the row.
    private var past: Bool { -offset >= Self.full }
    /// The Clear button's width plus its margin.
    private static let reveal: CGFloat = 76
    /// Let go past this and the row goes without Clear being clicked, as a full swipe does.
    private static let full: CGFloat = Theme.panelWidth * 0.6

    /// Which row is swiped open: opening one closes the others, as in Notification Center.
    private static let opened = Notification.Name("andromac.swipeOpened")
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .modifier(Glide(x: offset, shown: shown, edge: room.leading))
            .onReceive(NotificationCenter.default.publisher(for: Self.opened)) { note in
                if note.object as? UUID != id, rest != 0 { close() }
            }
            // While open, a click on the row closes it instead of acting on it.
            .overlay {
                if rest != 0 {
                    Color.clear.contentShape(Rectangle())
                        .offset(x: offset)
                        .onTapGesture { close() }
                }
            }
            .background(alignment: .trailing) {
                // Built with the first swipe: at rest every row of the list carried a button nobody saw.
                if swiped { Button(action: remove) {
                    Text("Clear")
                        .font(Theme.Font.label.weight(.semibold))
                        .foregroundStyle(.primary)
                        // One line always: a narrow gap mid-swipe broke the word in two.
                        .lineLimit(1)
                        .fixedSize()
                        .scaleEffect(past ? 1.15 : 1)
                        .animation(reduceMotion ? nil : Theme.Motion.move, value: past)
                        // Only as wide as the gap the row has uncovered: a row has no fill of its
                        // own, and a wider button showed through its text.
                        .frame(width: max(0, -offset - Theme.Space.small))
                        .frame(maxHeight: .infinity)
                        .clipped()
                        // The card's own corners, as Notification Center's Clear matches its card.
                        .background(Color(nsColor: .secondarySystemFill),
                                    in: RoundedRectangle(cornerRadius: NotificationRow.cardRadius, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.top, room.top)
                .padding(.bottom, room.bottom)
                .opacity(min(1, -offset / Self.reveal))
                .accessibilityHidden(rest == 0) }
            }
            // The pointer: a drag that starts sideways. A vertical one is left to the list's scroll.
            .simultaneousGesture(
                DragGesture(minimumDistance: 10)
                    .updating($dragging) { _, dragging, _ in dragging = true }
                    .onChanged { value in
                        guard !removing, abs(value.translation.width) > abs(value.translation.height) else { return }
                        if delta == 0 { grab() }
                        delta = value.translation.width
                        coast = value.predictedEndTranslation.width - value.translation.width
                    }
                    .onEnded { _ in settle() },
                including: pointer ? .all : .subviews
            )
            // A drag the system takes away ends without `onEnded`.
            .onChange(of: dragging) { if !dragging, delta != 0, !removing { settle() } }
            // Two fingers on the trackpad send scroll events, not a drag: only while the pointer is
            // over this row, and only mostly sideways ones, so the list still scrolls.
            .onHover { inside in
                if inside { SwipeRow.under = id } else if SwipeRow.under == id { SwipeRow.under = nil }
                if inside, monitor == nil {
                    monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
                        scrolled(event) ? nil : event
                    }
                } else if !inside, let m = monitor {
                    NSEvent.removeMonitor(m)
                    monitor = nil
                    gesture = .other
                    if delta != 0 && !removing { settle() }
                }
            }
            .onChange(of: rest) { if rest != 0 { SwipeRow.open = id } else if SwipeRow.open == id { SwipeRow.open = nil } }
            .onDisappear {
                reset()
                if SwipeRow.under == id { SwipeRow.under = nil }
                if SwipeRow.open == id { SwipeRow.open = nil }
            }
            .onReceive(NotificationCenter.default.publisher(for: .resetPanelSwipe)) { _ in reset() }
            .accessibilityAction(named: Text("Clear")) { onRemove() }
            // The trackpad's tick where letting go starts to leave the row open, and a second where it
            // clears it; again on the way back. Only under the fingers: once lifted, nobody feels it.
            .sensoryFeedback(.alignment, trigger: -offset >= Self.reveal / 2) { _, _ in delta != 0 }
            .sensoryFeedback(.levelChange, trigger: past) { _, _ in delta != 0 }
    }

    private func reset() {
        if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
        gesture = .other
        delta = 0
        coast = 0
        rest = 0
    }

    /// True when the event moved the row and is not passed on.
    private func scrolled(_ event: NSEvent) -> Bool {
        guard event.hasPreciseScrollingDeltas, !removing else { return false }
        // Momentum after the fingers lift is the scroll coasting, not the user.
        if event.momentumPhase != [] { return false }
        let x = event.scrollingDeltaX, y = event.scrollingDeltaY
        // The fingers' own direction: natural scrolling (inverted) reports it as is.
        let step = event.isDirectionInvertedFromDevice ? x : -x
        switch event.phase {
        case .ended, .cancelled:
            defer { gesture = .other }
            guard gesture == .swipe else { return false }
            settle()
            return true
        case .began: gesture = .starting
        case .changed: break
        default: return false
        }
        if gesture == .starting, x != 0 || y != 0 {
            // Nothing to uncover on the other side: that way is the window's Back.
            gesture = abs(x) > abs(y) * 1.5 && (step < 0 || rest != 0 || shown.x < 0) ? .swipe : .other
            if gesture == .swipe { grab() }
        }
        guard gesture == .swipe else { return false }
        delta += step
        coast = step * 6
        return true
    }

    /// Takes the row up where it is on the screen, also half way through an animation.
    private func grab() {
        swiped = true
        if abs(shown.x - rest) > 0.5 { withAnimation(Glide.halt) { rest = shown.x } }
    }

    private func settle() {
        guard !removing else { return }
        let end = offset
        let open = -(end + coast) >= Self.reveal / 2
        delta = 0
        coast = 0
        rest = end
        // A flick alone never clears: the row itself has to be past the point.
        if -end >= Self.full { remove(); return }
        if open { NotificationCenter.default.post(name: Self.opened, object: id) }
        withAnimation(reduceMotion ? nil : Theme.Motion.unfold) {
            rest = open ? -Self.reveal : 0
        }
    }

    private func close() {
        guard !removing else { return }
        withAnimation(reduceMotion ? nil : Theme.Motion.unfold) { rest = 0 }
    }

    private func remove() {
        guard !removing else { return }
        removing = true
        withAnimation(reduceMotion ? nil : Theme.Motion.leave) { rest = -width - room.leading }
        DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0 : 0.22)) {
            withAnimation(reduceMotion ? nil : Theme.Motion.unfold) { onRemove() }
        }
    }
}

/// Quick clicks on one spot all do the same thing. What a card brings under a pointer that has not
/// moved, a Copy or Open link where its text was, takes no click until the pointer moves or a double
/// click's time has passed.
struct RestingClicks: ViewModifier {
    let open: Bool
    let toggle: () -> Void
    @State private var resting: Bool
    @State private var spot: CGPoint?

    /// `arriving`: the view itself has just come under the pointer.
    init(open: Bool, arriving: Bool = false, toggle: @escaping () -> Void) {
        self.open = open
        self.toggle = toggle
        _resting = State(initialValue: arriving)
    }

    func body(content: Content) -> some View {
        content
            .overlay {
                if resting {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture(perform: toggle)
                        .onContinuousHover(coordinateSpace: .global) { phase in
                            guard case .active(let now) = phase else { return }
                            guard let spot else { return spot = now }
                            if hypot(now.x - spot.x, now.y - spot.y) > 4 { resting = false }
                        }
                        .task(id: open) {
                            spot = nil
                            try? await Task.sleep(for: .seconds(NSEvent.doubleClickInterval))
                            if !Task.isCancelled { resting = false }
                        }
                }
            }
            .onChange(of: open) { resting = true }
    }
}

/// An icon button with its tooltip and VoiceOver label: a circle under the pointer, as the
/// controls inside Control Center's modules.
struct IconButton: View {
    static let side: CGFloat = 28
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let symbol: String
    let label: String
    var active = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            glyph
                .frame(width: Self.side, height: Self.side)
                .contentShape(Circle())
                .hoverCircle()
        }
        .buttonStyle(PressDown())
        .help(label)
        .accessibilityLabel(label)
    }

    private var glyph: some View {
        Image(systemName: symbol)
            .font(Theme.Font.body.weight(.medium))
            .foregroundStyle(active ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
    }
}

/// The battery beside the phone's state, in that line's font: the percentage, then the level glyph;
/// a bolt while it charges.
struct BatteryBadge: View {
    let percent: Int
    let charging: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.onScreen) private var onScreen

    var body: some View {
        HStack(spacing: Theme.Space.tight) {
            Text("\(percent)%")
                .monospacedDigit()
                .contentTransition(onScreen ? .numericText(value: Double(percent)) : .identity)
                .animation(reduceMotion ? nil : Theme.Motion.move, value: percent)
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
        }
        .fixedSize()
    }

    private var symbol: String {
        // The glyph macOS shows for its own battery on power: the bolt inside the battery.
        if charging { return "battery.100percent.bolt" }
        switch percent {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    private var tint: Color {
        if charging { return .green }
        switch percent {
        case ..<15: return .red
        case ..<30: return .orange
        default: return .secondary
        }
    }
}

/// The one-time code on a compact capsule: readable without opening anything, one click
/// saves retyping it. Fixed at its own size, so the text column beside it is what gives way.
struct CodeCopyPill: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let code: String
    var copied = false
    /// Says "Copy code 123456" instead of just the code; for rows with room, as in the window.
    var wide = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Space.tight) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                if wide { Text("Copy code \(code)").monospacedDigit() } else { Text(verbatim: code).monospacedDigit() }
            }
            .font(Theme.Font.label.weight(.semibold))
        }
        .cardAction()
        .fixedSize()
        .help("Copy this code to the Mac clipboard")
        .accessibilityLabel("Copy code \(code)")
    }
}

/// A round glass button that opens a native menu, dropped down under the button as a pull-down
/// menu is. SwiftUI's `Menu` does not take the glass button style (it drew a flat disc), and glass
/// laid over it swallowed its clicks; this is the same `IconButton` as every other panel action,
/// with an `NSMenu` behind the click.
struct GlassMenuButton: View {
    let symbol: String
    let label: String
    let items: () -> [PanelMenu.Item]
    @State private var anchor = MenuAnchor.Box()

    var body: some View {
        IconButton(symbol: symbol, label: label) { PanelMenu.show(items(), under: anchor.view) }
            .background(MenuAnchor(box: anchor))
    }
}

/// An empty AppKit view in the button's place, so the menu can be put under the button.
struct MenuAnchor: NSViewRepresentable {
    final class Box { weak var view: NSView? }
    let box: Box

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        box.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { box.view = view }
}

extension NSMenuItem {
    func showSymbol(_ name: String) {
        image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        #if compiler(>=6.4)
        if #available(macOS 27, *) { preferredImageVisibility = .visible }
        #endif
    }
}

extension NSMenu {
    /// Its top-left corner just under the view's bottom-left one, and always clear of the menu bar:
    /// a menu whose frame starts inside it is cut short, and lost its first row or the room under its last.
    @MainActor func drop(under view: NSView) {
        guard let window = view.window else { return }
        let box = window.convertToScreen(view.convert(view.bounds, to: nil))
        let top = min(box.minY - 6, (window.screen?.visibleFrame.maxY ?? .infinity) - 6)
        popUp(positioning: nil, at: NSPoint(x: box.minX, y: top), in: nil)
    }
}

/// The native menu behind `GlassMenuButton`.
@MainActor
final class PanelMenu: NSObject {
    enum Item {
        case action(String, symbol: String, checked: Bool = false, enabled: Bool = true,
                    destructive: Bool = false, run: () -> Void)
        case separator
        case submenu(String, symbol: String, [Item])
        /// A section's name, as the system's menus head their groups.
        case header(String)
        /// A line of explanation, not clickable.
        case note(String)
    }

    /// Kept until the next menu: the items' target must outlive the menu's tracking.
    private static var current: PanelMenu?
    private static var dock: PanelMenu?
    private var actions: [() -> Void] = []
    private var selection: Int?
    /// The Dock tracks its menu by itself, so there is no end of tracking here to wait for.
    private var immediate = false

    static func forDock(_ items: [Item]) -> NSMenu {
        let target = PanelMenu()
        target.immediate = true
        dock = target
        return target.build(items)
    }

    static func show(_ items: [Item], under anchor: NSView? = nil) {
        let target = PanelMenu()
        current = target
        let menu = target.build(items)
        if let anchor {
            menu.drop(under: anchor)
        } else {
            menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        }
        // Opening a window during NSMenu tracking leaves MenuBarExtra unable to dismiss.
        if let selection = target.selection { target.actions[selection]() }
    }

    private func build(_ items: [Item]) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for item in items {
            switch item {
            case .separator:
                menu.addItem(.separator())
            case .header(let title):
                menu.addItem(.sectionHeader(title: title))
            case let .submenu(title, symbol, items):
                let row = NSMenuItem(title: title, action: nil, keyEquivalent: "")
                row.showSymbol(symbol)
                row.submenu = build(items)
                menu.addItem(row)
            case .note(let text):
                let row = NSMenuItem(title: text, action: nil, keyEquivalent: "")
                row.isEnabled = false
                menu.addItem(row)
            case let .action(title, symbol, checked, enabled, destructive, run):
                let row = NSMenuItem(title: title, action: #selector(run(_:)), keyEquivalent: "")
                row.target = self
                row.tag = actions.count
                actions.append(run)
                row.state = checked ? .on : .off
                row.isEnabled = enabled
                row.showSymbol(symbol)
                if destructive {
                    row.image = row.image?.withSymbolConfiguration(.init(paletteColors: [.systemRed]))
                    row.attributedTitle = NSAttributedString(string: title, attributes: [.foregroundColor: NSColor.systemRed])
                }
                menu.addItem(row)
            }
        }
        return menu
    }

    @objc private func run(_ sender: NSMenuItem) {
        if immediate { actions[sender.tag]() } else { selection = sender.tag }
    }
}

/// The code that puts AndroMac on the phone, over the steps in the panel while nothing is paired.
struct PhoneAppCode: View {
    var body: some View {
        HStack(spacing: Theme.Space.medium) {
            QRCode(Release.phoneAppURL, maxSize: 96)
            VStack(alignment: .leading, spacing: Theme.Space.hair) {
                Text("Get the app on the phone").font(Theme.Font.body.weight(.medium))
                Text("Scan with the phone’s camera to download it")
                    .font(Theme.Font.label)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

/// The three things pairing needs, ticked off live. The panel shows them while nothing is paired,
/// and the welcome window shows them on its pairing page.
struct PairSteps: View {
    @EnvironmentObject private var state: AppState

    /// Nothing while it failed: the reason stands beside these steps.
    private var detail: String? {
        if state.unseen { return String(localized: "The phone cannot find this Mac yet. Allow AndroMac under Local Network. If it is on there, turn it off and on again.") }
        return switch state.status {
        case .listening, .connected: String(localized: "This Mac is visible on the network")
        case .stopped: String(localized: "Getting ready…")
        case .failed: nil
        }
    }

    var body: some View {
        // Read once per redraw: it walks the interfaces.
        let address = NetworkInfo.localIPv4()
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            OnboardingStep(
                number: 1,
                title: String(localized: "Install AndroMac on the phone and open it"),
                detail: nil,
                done: false
            )
            OnboardingStep(
                number: 2,
                title: String(localized: "Put both devices on the same Wi-Fi network"),
                detail: address.map { String(localized: "This Mac: \($0)") }
                    ?? String(localized: "This Mac has no local network"),
                done: address != nil
            )
            OnboardingStep(
                number: 3,
                title: String(localized: "Tap Pair on the phone"),
                detail: detail,
                // Once it is done the phone itself takes the place of these steps.
                done: false
            )
            if state.unseen {
                QuietButton(String(localized: "Open Local Network settings")) { SystemPermissions.openSettings(.localNetwork) }
            }
        }
        // Pairing needs the network, whatever the welcome window has not asked yet.
        .onAppear { if SystemPermissions.shared.held { SystemPermissions.shared.goOnAir() } }
    }
}

/// A numbered setup step; completed ones turn into a check mark.
struct OnboardingStep: View {
    let number: Int
    let title: String
    let detail: String?
    let done: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Group {
                if done {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    Text("\(number)")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 15, height: 15)
                        .background(Circle().stroke(Color.secondary.opacity(0.4), lineWidth: 1))
                }
            }
            .font(Theme.Font.heading)
            .frame(width: 16, height: 16)

            VStack(alignment: .leading, spacing: 1) {
                // With a hyphen that does not break, or a line can end in "Wi-".
                Text(title.replacingOccurrences(of: "Wi-Fi", with: "Wi\u{2011}Fi"))
                    .font(Theme.Font.body)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail {
                    Text(detail)
                        .font(Theme.Font.label)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

/// A borderless, secondary action button — to keep box noise out of the panel.
struct QuietButton: View {
    private let title: String
    private let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title).frame(minHeight: Theme.Size.actionRow).contentShape(Rectangle())
        }
            .buttonStyle(.plain)
            .font(Theme.Font.label)
            .foregroundStyle(.secondary)
    }
}

/// One notification in the panel. Folded, it is one line of text with the code to copy, a link or
/// the picture beside it. A click unfolds it as iOS does: the whole text, selectable, the picture
/// grown to the card's width and the phone's actions. One row is open at a time (MenuPanel).
struct NotificationRow: View {
    /// One measurement per visible row, shared by the list, card and stack transition.
    @MainActor
    struct Layout {
        let entry: NotificationHistory.Entry
        let open: Bool
        let stacked: Int
        let code: String?
        let link: URL?
        let cardHeight: CGFloat
        let titleHeight: CGFloat
        let bodyHeight: CGFloat
        /// Where the picture sits on the card: a thumbnail at the trailing edge, or, opened, the
        /// whole of it under the text. An avatar stays a thumbnail.
        let picture: CGRect?
        /// The phone's actions on the opened card, one array per line.
        let actions: [[NotificationAction]]
        /// Opened with none of those, it still has Copy text and Open link to show.
        var ownActions: Bool { open && actions.isEmpty }

        /// `room`: how tall the opened card may be, so its title and buttons show with its text.
        init(_ entry: NotificationHistory.Entry, open: Bool, stacked: Int, room: CGFloat) {
            self.entry = entry
            self.open = open
            self.stacked = stacked
            let words = Words.of(entry)
            code = words.code
            link = open || code == nil ? words.link : nil
            // Only while the phone still has it: a button that can do nothing is just grey.
            actions = open && NotificationActions.available(entry)
                ? NotificationActions.lines(entry, width: textIndent + textWidth - Theme.Size.capsule - Theme.Space.tight) : []
            if open {
                // The phone's actions at the trailing edge; copying and links wait in the ⋯ menu.
                let large = entry.image == nil ? nil : NotificationPicture.largeSize(entry, fitting: largePicture)
                let beside = entry.image != nil && large == nil
                titleHeight = NotificationRow.titleHeight(entry, beside: beside)
                let buttons = Theme.Space.small + (actions.isEmpty ? NotificationActions.rowHeight : NotificationActions.height(actions))
                bodyHeight = textHeight(entry, beside: beside, room: max(80, room - 2 * openPadV - titleHeight - 2 - buttons))
                var height = openPadV + max(titleHeight + 2 + bodyHeight, iconSize)
                if let large {
                    height += Theme.Space.small
                    picture = CGRect(x: (cardWidth - large.width) / 2, y: height, width: large.width, height: large.height)
                    height += large.height
                } else {
                    picture = beside ? Self.thumbnail(centre: openPadV + iconSize / 2) : nil
                }
                height += buttons
                cardHeight = height + openPadV
            } else {
                titleHeight = 0
                bodyHeight = 0
                cardHeight = foldedHeight(words)
                picture = entry.image == nil ? nil : Self.thumbnail(centre: cardHeight / 2)
            }
        }

        private static func thumbnail(centre: CGFloat) -> CGRect {
            CGRect(x: cardWidth - cardPadH - pictureSize, y: centre - pictureSize / 2, width: pictureSize, height: pictureSize)
        }

        var height: CGFloat { cardHeight + StackEdges.height(stacked) + cardGap }

        var transitionHeight: CGFloat {
            (open ? foldedHeight(.of(entry)) : cardHeight) + cardGap
        }
    }

    /// What only the text decides, kept: the panel lays its cards out again at every step of a height
    /// animation, and finding and measuring this each time was a seventh of Sound's opening.
    @MainActor
    struct Words {
        let code: String?
        let link: URL?
        /// The folded text takes a second line.
        let wraps: Bool

        private struct Key: Hashable { let title, text: String, image: Bool, chat: Bool }
        private static var known: [Key: Words] = [:]
        /// A cleared notification leaves nothing behind, its code least of all.
        static func forget() { known = [:] }

        static func of(_ entry: NotificationHistory.Entry) -> Words {
            let key = Key(title: entry.title, text: entry.text, image: entry.image != nil, chat: entry.earlier != nil)
            if let words = known[key] { return words }
            if known.count > 200 { known.removeAll() }
            let code = NotificationRow.code(entry)
            let words = Words(code: code, link: NotificationHistory.link(entry), wraps: foldedWraps(entry, hasButton: code != nil))
            known[key] = words
            return words
        }
    }

    private static func foldedHeight(_ words: Words) -> CGFloat {
        Theme.Size.notificationRow + (words.wraps ? bodyLine : 0) + 2 * cardPadV
    }

    /// One line of the folded text, in the font it is drawn in.
    private static let bodyLine: CGFloat = {
        let font = NSFont.preferredFont(forTextStyle: .body)
        return ceil(NSLayoutManager().defaultLineHeight(for: font))
    }()

    /// Whether the folded text takes a second line, as Notification Center shows up to two.
    private static func foldedWraps(_ entry: NotificationHistory.Entry, hasButton: Bool) -> Bool {
        if entry.earlier != nil { return true }
        let text = foldedText(entry)
        guard !text.isEmpty else { return false }
        // The text column, less the code button and the picture beside it.
        var width = textWidth
        if hasButton { width -= 100 }
        if entry.image != nil { width -= pictureSize + Theme.Space.small }
        // Give AppKit room for whole lines beyond the cutoff without laying out the entire scrollback.
        let bounds = (text as NSString).boundingRect(
            with: CGSize(width: width, height: bodyLine * 4),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: NSFont.preferredFont(forTextStyle: .body)]
        )
        return bounds.height > bodyLine * 1.5
    }

    /// Notification Center's card: its own rounded surface, a little room inside it, a gap after.
    /// The card sits on the panel's text column, as the phone box and the tiles above it do, and
    /// its content keeps the same inset from the card's edge as theirs.
    private static let cardPadH = Theme.cardInset
    private static let cardPadV: CGFloat = 7
    /// Where a folded one-line card centres its icon, so opening a card does not move it.
    private static let openPadV = cardPadV + (Theme.Size.notificationRow - iconSize) / 2
    static let cardGap: CGFloat = 8
    /// The radius of every card in the app.
    static let cardRadius = Theme.Radius.large

    /// Fits the folded row's height: a bigger picture made rows with one taller than the rest.
    static let pictureSize: CGFloat = 32
    /// Notification Center's own size: the app reads at a glance before its text.
    private static let iconSize: CGFloat = 32
    /// Notification Center leaves this much between the icon and the text.
    private static let iconGap = Theme.Space.medium
    /// None: the text lines up under the section title; the highlight bleeds past it instead.
    private static let sideInset: CGFloat = 0
    private static let cardWidth = Theme.panelWidth - 2 * Theme.panelInset
    /// The room for an opened picture: the card's width, and not so tall that the list is only it.
    private static let largePicture = CGSize(width: cardWidth - 2 * cardPadH, height: 300)
    /// The open text starts under the app name: the icon and the gap after it.
    private static let textIndent = iconSize + iconGap
    /// The panel, less its inset on both sides, less the row's inset and the indent.
    private static let textWidth = Theme.panelWidth - 2 * Theme.panelInset - 2 * sideInset - 2 * cardPadH - textIndent

    /// Measured with the font the text is drawn in, so the row is as tall as the text needs.
    private static func textHeight(_ entry: NotificationHistory.Entry, beside: Bool, room: CGFloat) -> CGFloat {
        let font = NSFont.preferredFont(forTextStyle: .body)
        let text = bodyText(entry)
        if text.isEmpty { return 0 }
        // An avatar sits beside the text and narrows it.
        let width = textWidth - (beside ? pictureSize + Theme.Space.small : 0)
        let bounds = (text as NSString).boundingRect(
            with: CGSize(width: width, height: room * 2),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font]
        )
        return min(ceil(bounds.height) + 2, room)
    }

    /// The open card's first line, title and time, or two when the title needs them.
    private static let headerHeight: CGFloat = ceil(NSLayoutManager().defaultLineHeight(for: .preferredFont(forTextStyle: .headline))) + 1
    private static func titleHeight(_ entry: NotificationHistory.Entry, beside: Bool) -> CGFloat {
        let font = NSFont.preferredFont(forTextStyle: .headline)
        let line = ceil(NSLayoutManager().defaultLineHeight(for: font))
        let time = (RelativeTime.string(entry.date) as NSString).size(withAttributes: [.font: NSFont.preferredFont(forTextStyle: .caption1)])
        let room = textWidth - (beside ? pictureSize + Theme.Space.small : 0) - ceil(time.width) - Theme.Space.small
        let title = (entry.title as NSString).size(withAttributes: [.font: font])
        return title.width > room ? headerHeight + line : headerHeight
    }

    /// The text under the open card's title: the whole of it, blank lines folded away.
    private static func bodyText(_ entry: NotificationHistory.Entry) -> String {
        NotificationText.tidy(entry.allText.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Title and text as one, for Copy text.
    private static func fullText(_ entry: NotificationHistory.Entry) -> String {
        [entry.title, entry.allText]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map(NotificationText.tidy)
            .joined(separator: "\n")
    }

    let layout: Layout
    private var entry: NotificationHistory.Entry { layout.entry }
    private var open: Bool { layout.open }
    private var stacked: Int { layout.stacked }
    var onToggle: () -> Void = {}
    var onRemove: () -> Void = {}
    var onOpenStack: () -> Void = {}

    private static func summary(_ entry: NotificationHistory.Entry) -> String {
        [entry.title, entry.text]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
            .replacingOccurrences(of: "\n", with: " ")
    }

    private var summary: String { Self.summary(entry) }

    /// The one-time code in a notification, when there is one worth offering.
    static func code(_ entry: NotificationHistory.Entry) -> String? { VerificationCode.find(title: entry.title, text: entry.text) }

    private var code: String? { layout.code }

    @State private var copied: String?
    @State private var hovered = DemoMode.pointed
    @State private var visited = DemoMode.pointed
    /// The × sits half outside the card: under the pointer it keeps itself shown, or moving onto
    /// it left the card and took it away.
    @State private var cornerHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        content
        .padding(.horizontal, Self.sideInset + Self.cardPadH)
        .padding(.vertical, open ? Self.openPadV : Self.cardPadV)
        .frame(height: layout.cardHeight, alignment: .top)
        // The opened text is there from the first frame and the growing card uncovers it.
        .clipShape(RoundedRectangle(cornerRadius: Self.cardRadius, style: .continuous))
        // Notification Center's card, a shade lighter under the pointer.
        .background {
            card(Color(nsColor: hovered ? .tertiarySystemFill : .quaternarySystemFill))
        }
        // The whole card is one button, folded or open, as in Notification Center: its text, its edges
        // and the picture's column too. The open text can be selected and passes on a plain click.
        .contentShape(Rectangle())
        .gesture(TapGesture().onEnded(tapped))
        .onHover { hovered = $0; if $0 { visited = true } }
        .animation(reduceMotion ? nil : Theme.Motion.hover, value: hovered)
        // One view folded and opened, so the thumbnail itself grows into the picture.
        .overlay(alignment: .topLeading) {
            if let frame = layout.picture {
                NotificationPicture(entry: entry, size: max(frame.width, frame.height), box: frame.size)
                    // Opened large it can be dragged out; a click on it still folds the card.
                    .overlay { if open, frame.width > Self.pictureSize { Color.clear.modifier(PictureHandle(entry: entry)).onTapGesture(perform: tapped) } }
                    .offset(x: frame.minX, y: frame.minY)
            }
        }
        .modifier(RestingClicks(open: open, toggle: tapped))
        // The close button on the top-left corner, where Notification Center puts it.
        .overlay(alignment: .topLeading) {
            if hovered || cornerHovered {
                ClearCorner(all: stacked > 0 && !open, action: onRemove) { cornerHovered = $0 }
                    .transition(ClearCorner.pop)
                    .offset(ClearCorner.corner)
            }
        }
        .contextMenu {
            if let code {
#if !APPSTORE
                Button("Fill code", systemImage: "character.cursor.ibeam") { CodeTyper.fillFromPanel(code) }
#endif
                Button(String(localized: "Copy code \(code)"), systemImage: "doc.on.doc") { put(code) }
            }
            if !summary.isEmpty {
                Button("Copy notification text", systemImage: "doc.on.doc") { put(Self.fullText(entry)) }
            }
            Divider()
            NotificationAppMenu(entry: entry, onClear: onRemove)
        }
        // The rest of a closed stack: the edges of the cards under this one, narrower each time.
        // A click on them opens the stack, as on macOS.
        .background(alignment: .bottom) {
            if stacked > 0 && !open {
                StackEdges(count: stacked, radius: Self.cardRadius)
                .onTapGesture(perform: onOpenStack)
                .transition(.opacity)
            }
        }
        // After the stack's edges, so a swipe takes them along with the card on top.
        .swipeToRemove(pointer: !open, onRemove)
        .padding(.bottom, StackEdges.height(open ? 0 : stacked) + Self.cardGap)
        .accessibilityActions { if stacked > 0 { Button("Show all from \(entry.app)", action: onOpenStack) } }
    }

    /// A flat system fill, not glass: the card is content on the panel's own glass, and glass on
    /// glass read as a glossy white pill in light mode. A shade stronger under the pointer.
    private func card(_ fill: Color) -> some View {
        ContentSurface(shape: RoundedRectangle(cornerRadius: Self.cardRadius, style: .continuous), fill: fill)
    }

    /// One click unfolds the row and the next folds it, however quick: copying has its own button.
    private func tapped() {
        // The top card of a folded stack opens the stack; a card on its own opens in place.
        if stacked > 0 { onOpenStack(); return }
        onToggle()
    }

    /// App and time on the first line, the text under it, and a trailing slot of its own for the code
    /// to copy or the picture. Opened, the same icon and title stay where they are, as in Notification
    /// Center: the text goes on under its first lines and the buttons come in below.
    private var content: some View {
        let large = (layout.picture?.width ?? 0) > Self.pictureSize
        return VStack(alignment: .leading, spacing: Theme.Space.small) {
            HStack(alignment: open ? .top : .center, spacing: Theme.Space.small) {
                HStack(alignment: open ? .top : .center, spacing: Self.iconGap) {
                    AppIcon(pkg: entry.pkg, fallback: entry.app, size: Self.iconSize)
                    VStack(alignment: .leading, spacing: open ? 2 : 1) {
                        header(lines: open ? 2 : 1).frame(height: open ? layout.titleHeight : nil, alignment: .top)
                        ZStack(alignment: .topLeading) {
                            if !open {
                                // In the label's own colour, as a Notification Center banner's text.
                                // The code beside the text only: the title and the time keep their whole line.
                                HStack(spacing: Theme.Space.small) {
                                    // A chat's last two messages, a line each.
                                    VStack(alignment: .leading, spacing: 0) {
                                        if let before = entry.earlier?.last { Text(NotificationText.oneLine(before)).lineLimit(1) }
                                        Text(Self.foldedText(entry)).lineLimit(entry.earlier == nil ? 2 : 1)
                                    }
                                        .font(Theme.Font.body)
                                        .truncationMode(.tail)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    if let code { copyCode(code) }
                                }
                                    // The two texts are never read through each other.
                                    .transition(.asymmetric(insertion: .opacity.animation(.smooth(duration: 0.2).delay(0.04)), removal: .identity))
                            } else if !Self.bodyText(entry).isEmpty {
                                FadedText(text: Self.bodyText(entry), height: layout.bodyHeight, onClick: tapped)
                                    .transition(.asymmetric(insertion: .identity, removal: .opacity.animation(.smooth(duration: 0.12))))
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .rowActivation { if stacked > 0 { onOpenStack() } else { onToggle() } }
                .accessibilityHint(open ? Text("Folds the notification") : Text("Shows the whole notification"))
                if entry.image != nil, !(open && large) { Color.clear.frame(width: Self.pictureSize, height: Self.pictureSize) }
            }
            if open {
                if large, let picture = layout.picture { Color.clear.frame(height: picture.height) }
                // The phone's actions as capsules at the trailing edge, what is done with the text itself
                // in the ⋯ before them. With no actions left on the phone, Copy text and Open link take
                // their place, so opening a short one shows something.
                HStack(alignment: .top, spacing: Theme.Space.tight) {
                    optionsMenu
                    if layout.ownActions { ownActions } else { NotificationActions(entry: entry, lines: layout.actions) }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .transition(.opacity)
            }
        }
        .frame(maxHeight: .infinity, alignment: open ? .top : .center)
        // The text fades out before the quick action instead of showing through it. Only a row the
        // pointer has been on needs it.
        .mask {
            if visited {
                Color.black.padding(-Self.cardPadH)
                    .overlay(alignment: .bottomTrailing) {
                        // The button's own size, so the fade is in place from its first frame.
                        quick(quickButton.hidden().background {
                            HStack(spacing: 0) {
                                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: Self.quickFade)
                                Color.black
                            }
                            .padding(.leading, -Self.quickFade)
                            .padding(.trailing, -Self.cardPadH)
                        })
                        .opacity(quickShown ? 1 : 0)
                        .blendMode(.destinationOut)
                    }
                    .compositingGroup()
            } else {
                Rectangle().padding(-Self.cardPadH)
            }
        }
        // Notification Center's quick action under the pointer: the first action, or the link, as far
        // from the card's right edge as from its bottom. The title, the time and the lines above it
        // stay readable.
        .overlay(alignment: .bottomTrailing) {
            if quickShown { quick(quickButton).transition(.opacity) }
        }
    }

    /// The width the text takes to fade, measured on Notification Center.
    private static let quickFade: CGFloat = 18

    /// Room for "Okundu olarak işaretle"; a longer name is cut.
    private func quick(_ button: some View) -> some View {
        button.frame(maxWidth: 150, alignment: .trailing).padding(.trailing, quickInset)
    }

    private var quickButton: some View {
        Group {
            if let quickAction {
                NotificationActions(entry: entry, lines: [[quickAction]])
            } else if let link = layout.link {
                OpenLinkButton(url: link)
            } else {
                // The phone no longer has it, so nothing can be done there any more.
                copyText
            }
        }
        .controlSize(.small)
        .frame(height: Theme.Size.quickAction)
    }

    private var quickAction: NotificationAction? {
        NotificationActions.available(entry) ? NotificationAction.oneClick(entry.buttons) : nil
    }
    private var quickShown: Bool { hovered && !open && stacked == 0 && code == nil && !Self.fullText(entry).isEmpty }
    /// Beside the picture, never over it.
    private var quickInset: CGFloat { entry.image == nil ? Self.cardPadV - Self.cardPadH : Self.pictureSize + Theme.Space.small }

    private var copyText: some View {
        Button { put(Self.fullText(entry)) } label: {
            HStack(spacing: Theme.Space.tight) {
                if copied == Self.fullText(entry) { Image(systemName: "checkmark") }
                Text(copied == Self.fullText(entry) ? "Copied" : "Copy text")
            }
        }
        .cardAction()
    }

    private var ownActions: some View {
        HStack(spacing: Theme.Space.tight) {
            copyText
            if let link = layout.link { OpenLinkButton(url: link) } else { OpenAppButton(entry: entry) }
        }
        .frame(height: NotificationActions.rowHeight)
    }

    /// Notification Center's ⋯ on an opened card: what is done with the text itself.
    private var optionsMenu: some View {
        Menu {
            if let code {
#if !APPSTORE
                Button("Fill code", systemImage: "character.cursor.ibeam") { CodeTyper.fillFromPanel(code) }
#endif
                Button(String(localized: "Copy code \(code)"), systemImage: "doc.on.doc") { put(code) }
            }
            Button(String(localized: "Copy text"), systemImage: "doc.on.doc") { put(Self.fullText(entry)) }
            if let link = layout.link {
                Button("Open link", systemImage: "arrow.up.right.square") { NSWorkspace.shared.open(link) }
            }
            Divider()
            NotificationAppMenu(entry: entry, onClear: onRemove)
        } label: {
            Image(systemName: "ellipsis")
                .font(Theme.Font.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                // As tall as the buttons it stands beside.
                .frame(width: Theme.Size.cardAction, height: Theme.Size.cardAction)
                .contentShape(Rectangle())
                .hoverCircle()
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Options")
        .accessibilityLabel("Options")
    }

    /// As Notification Center's card: the title in bold, the time at the far end. The app shows
    /// by its icon, and by name over an opened stack.
    private func header(lines: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.small) {
            Text(entry.title.isEmpty ? entry.app : entry.title)
                .font(Theme.Font.heading)
                .lineLimit(lines)
            Spacer(minLength: 0)
            RelativeTime(date: entry.date)
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.detail)
                .fixedSize()
        }
    }

    /// The text under the header: the whole body on one line, or the title's place taken by what
    /// the notification does say.
    private static func foldedText(_ entry: NotificationHistory.Entry) -> String {
        let text = NotificationText.oneLine(entry.text)
        return text.isEmpty ? (entry.title.isEmpty ? String(localized: "Content hidden") : "") : text
    }

    /// The code itself on a small button: readable without opening anything, one click
    /// saves retyping it. Fixed at its own size, so the text column is what gives way.
    private func copyCode(_ code: String) -> some View {
        CodeCopyPill(code: code, copied: copied == code) { put(code) }.controlSize(.small)
    }

    /// Put it on the Mac clipboard WITHOUT sending it back to the phone.
    ///
    /// `restore` arms the echo breaker, which matters twice here: the text came from the phone in
    /// the first place, so returning it is pointless traffic, and a one-time code is exactly the
    /// kind of value that should not travel further than it has to. It also stays out of the
    /// clipboard history for the same reason.
    private func put(_ text: String) {
        Task {
            await ClipboardWatcher.shared.restore(text)
            copied = text
            try? await Task.sleep(for: .milliseconds(1200))
            if copied == text { copied = nil }
        }
    }
}

/// One copy in the panel. Folded, it is one line with a copy button under the pointer; a click
/// unfolds the whole text, selectable, with Copy and Open link under it. One row is open at a
/// time (MenuPanel), and the list's height is the sum of `height`.
struct ClipRow: View {
    @Environment(\.swiping) private var swiping
    static let foldedHeight: CGFloat = Theme.Size.panelRow
    /// The open text starts under the folded text: the device glyph's column and the gap after it.
    private static let glyph: CGFloat = 16
    private static let indent: CGFloat = glyph + Theme.Space.small
    private static let textWidth = Theme.panelWidth - 2 * Theme.panelInset - indent

    @MainActor
    struct Layout {
        let trimmed: String
        let bodyHeight: CGFloat
        let height: CGFloat

        /// `room`: how tall the text may be before it scrolls.
        init(_ text: String, room: CGFloat) {
            trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let rawHeight = textHeight(text, room)
            // The outer row includes edge whitespace, while its scroll view displays trimmed text.
            bodyHeight = trimmed.utf8.count == text.utf8.count ? rawHeight : textHeight(trimmed, room)
            height = foldedHeight + Theme.Space.tight + rawHeight + Theme.Space.small
        }
    }

    /// Measured with the font the text is drawn in, so the row is as tall as the text needs.
    private static func textHeight(_ text: String, _ room: CGFloat) -> CGFloat {
        let bounds = (text as NSString).boundingRect(
            with: CGSize(width: textWidth, height: room * 2),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: NSFont.preferredFont(forTextStyle: .body)]
        )
        return min(ceil(bounds.height) + 2, room)
    }

    let text: String
    let direction: ClipboardHistory.Direction
    let date: Date?
    let layout: Layout?
    private var open: Bool { layout != nil }
    var copied = false
    let onToggle: () -> Void
    let onCopy: () -> Void
    let onOpenHistory: () -> Void
    let onRemove: () -> Void

    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Which device the copy was made on, as a glyph: words in a column of their own read as data.
    private var sourceSymbol: String { direction == .sent ? "laptopcomputer" : "smartphone" }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.tight) {
            HStack(spacing: Theme.Space.small) {
                HStack(spacing: Theme.Space.small) {
                    Image(systemName: sourceSymbol)
                        .font(Theme.Font.label)
                        .foregroundStyle(.secondary)
                        .frame(width: Self.glyph)
                        .help(direction.label)
                    if open {
                        // Beside its buttons the longer label may not fit; the glyph says it too.
                        ViewThatFits(in: .horizontal) {
                            Text(direction.label).fixedSize()
                            if let date { Text(RelativeTime.string(date, now: Date())).fixedSize() }
                            Color.clear.frame(width: 0, height: 0)
                        }
                        .font(Theme.Font.label)
                        .foregroundStyle(Theme.detail)
                    } else {
                        Text(ClipboardPreview.oneLine(String(trimmed.prefix(2000)))).font(Theme.Font.body).lineLimit(1).truncationMode(.tail)
                    }
                    Spacer(minLength: 0)
                    if !open && !hovered && !copied {
                        TimelineView(.everyMinute) { context in
                            if let date { Text(RelativeTime.string(date, now: context.date)) }
                        }
                        .font(Theme.Font.caption)
                        .foregroundStyle(Theme.detail)
                        .fixedSize()
                    }
                }
                .frame(maxHeight: .infinity)
                .rowActivation(onToggle)
                .accessibilityAction(named: Text("Copy to the Mac clipboard")) { onCopy() }
                .accessibilityHint(open ? Text("Show less") : Text("Shows the whole text"))
                if open {
                    // Above the text, so a long one never hides them.
                    actions.transition(.opacity)
                    Image(systemName: "chevron.up")
                        .font(Theme.Font.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .transition(.opacity)
                } else if (hovered || copied) && !swiping {
                    // Each target is the row's height and meets the other, so a near miss does not open the row.
                    HStack(spacing: 0) {
                        Button(action: onCopy) {
                            Image(systemName: copied ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(copied ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                                .clearPill()
                                .padding(.horizontal, Theme.Space.hair).padding(.vertical, 3).contentShape(Rectangle())
                        }
                        .help(String(localized: "Copy to the Mac clipboard"))
                        .accessibilityLabel(String(localized: "Copy to the Mac clipboard"))
                        if hovered {
                            Button(action: onRemove) {
                                Image(systemName: "xmark").font(.system(size: 9, weight: .semibold)).clearPill()
                                    .padding(.horizontal, Theme.Space.hair).padding(.vertical, 3).contentShape(Rectangle())
                            }
                            .help(String(localized: "Clear"))
                            .accessibilityLabel(String(localized: "Clear"))
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, -Theme.Space.hair)
                    .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .trailing)))
                }
            }
            .frame(height: Self.foldedHeight)

            if let layout {
                openBody(layout)
                    .transition(.opacity.combined(with: .offset(y: -6)))
            }
        }
        .frame(height: layout?.height ?? Self.foldedHeight, alignment: .top)
        .clipped()
        // Anywhere on the row but its buttons, folded or open: the chevron and the open text too.
        .contentShape(Rectangle())
        .gesture(TapGesture().onEnded(onToggle))
        .modifier(RestingClicks(open: open, toggle: onToggle))
        .background {
            RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous)
                .fill(hovered || open ? Theme.hover : .clear)
                .padding(.horizontal, -Theme.highlightBleed)
        }
        .onHover { hovered = $0 }
        .animation(reduceMotion ? nil : Theme.Motion.hover, value: hovered)
        .help(open ? "" : String(text.prefix(600)))
        .contextMenu {
            Button("Copy", systemImage: "doc.on.doc", action: onCopy)
            Button("Open clipboard history", systemImage: "clock.arrow.circlepath", action: onOpenHistory)
            Divider()
            Button("Clear", systemImage: "trash", role: .destructive, action: onRemove)
        }
        .swipeToRemove(pointer: !open, onRemove)
    }

    private func openBody(_ layout: Layout) -> some View {
        FadedText(text: layout.trimmed, height: layout.bodyHeight, onClick: onToggle).padding(.leading, Self.indent)
    }

    /// Copy, and Open link when the text holds one.
    private var actions: some View {
        HStack(spacing: Theme.Space.tight) {
            Button(action: onCopy) {
                HStack(spacing: Theme.Space.tight) {
                    if copied { Image(systemName: "checkmark") }
                    Text(copied ? String(localized: "Copied") : String(localized: "Copy"))
                }
            }
            if let link = WebLink.find(in: trimmed) {
                Button("Open link") { NSWorkspace.shared.open(link) }.help(link.absoluteString)
            }
        }
        .cardAction()
        .fixedSize()
    }
}

extension AppState.Battery {
    /// "Full in 47 min" while it charges, "9 hr left" otherwise; nil while the phone has no estimate.
    var timeLeft: String? {
        guard let minutesLeft else { return nil }
        // Minutes stop meaning anything once there are many hours.
        let units: Set<Duration.UnitsFormatStyle.Unit> = minutesLeft < 600 ? [.hours, .minutes] : [.days, .hours]
        let time = Duration.seconds(minutesLeft * 60).formatted(.units(allowed: units, width: .abbreviated))
        return charging ? String(localized: "Full in \(time)") : String(localized: "\(time) left")
    }
}

/// One phone's battery, compact enough for the phone's header line: the level glyph, the
/// percentage and a bolt while charging. The state and temperature are in the tooltip. The only
/// place the panel prints this phone's percentage.
struct BatteryLine: View {

    let battery: AppState.Battery

    var body: some View {
        // The time goes first when a long line has no room for it; the tooltip still has it.
        ViewThatFits(in: .horizontal) {
            if let timeLeft = battery.timeLeft {
                HStack(spacing: Theme.Space.tight) {
                    badge
                    Text(verbatim: "·")
                    Text(timeLeft)
                }
                .fixedSize()
            }
            badge
        }
            .help(detail)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "Battery \(battery.level)%, \(detail)"))
    }

    private var badge: some View { BatteryBadge(percent: battery.level, charging: battery.charging) }

    private var detail: String {
        var parts = [Self.label(battery.status)]
        if let timeLeft = battery.timeLeft { parts.append(timeLeft) }
        if let t = battery.temperature { parts.append(String(format: "%.0f°C", t)) }
        return parts.joined(separator: " · ")
    }

    static func label(_ status: String) -> String {
        switch status {
        case "charging": return String(localized: "charging")
        case "full": return String(localized: "full")
        case "discharging": return String(localized: "in use")
        case "not_charging": return String(localized: "not charging")
        default: return String(localized: "unknown")
        }
    }
}

/// Notification Center's menu for a notification: mute its app for a while, deliver it quietly or
/// turn its banners off on this Mac, then Clear and the per-app settings.
struct NotificationAppMenu: View {
    let entry: NotificationHistory.Entry
    let onClear: () -> Void
    @ObservedObject private var modes = AppModes.shared

    var body: some View {
        if !entry.pkg.isEmpty {
            let pkg = entry.pkg
#if !APPSTORE
            if let app = PhoneApp(pkg: pkg, label: entry.app),
               let phone = AppState.shared.devices.first(where: { $0.id == entry.peer }) {
                Button("Open in a Window", systemImage: "macwindow") { PhoneApps.open(app, on: phone, fromMenu: true) }
            }
#endif
            Section(String(localized: "\(entry.app) Notifications")) {
                if modes.isMuted(pkg) {
                    Button("Unmute", systemImage: "bell") { modes.mute(pkg, until: nil) }
                } else {
                    Button("Mute for 1 Hour", systemImage: "clock") { modes.mute(pkg, until: Date().addingTimeInterval(3600)) }
                    Button("Mute for Today", systemImage: "calendar") { modes.mute(pkg, until: AppModes.endOfToday) }
                }
                Toggle("Deliver Quietly", systemImage: "speaker.slash", isOn: Binding(
                    get: { modes.alert(of: pkg) == .quiet }, set: { modes.setAlert($0 ? .quiet : .banner, for: pkg) }
                ))
                if modes.showsBanner(pkg) {
                    Button("Turn Off", systemImage: "bell.slash") { modes.setBanner(false, for: pkg) }
                } else {
                    Button("Turn On", systemImage: "bell") { modes.setBanner(true, for: pkg) }
                }
            }
        }
        Divider()
        Button("Clear", systemImage: "trash", role: .destructive, action: onClear)
        Divider()
        Button("Notification Settings…", systemImage: "gearshape") {
            AppState.shared.focusedDeviceID = entry.peer       // its page is about one phone
            AppState.shared.refocus()
            AppState.shared.showMainWindow(entry.pkg.isEmpty ? .appNotifications : .appNotification(entry.pkg))
        }
    }
}

/// A plain Android phone, drawn, on the phone's page: System Settings shows the device itself
/// there. The screen lights up in the accent colour while the phone is connected.
struct PhonePicture: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let connected: Bool
    var battery: AppState.Battery? = nil
    /// Its home screen's own picture (`PhoneWallpaper`), or the colours of it, behind the time as on
    /// a lock screen. With neither, the screen fills to the battery's level, as the menu bar icon does.
    var picture: NSImage? = nil
    var colors: [Int]? = nil

    private var wallpaper: [Color]? {
        connected ? colors?.map(Color.init(rgb:)) : nil
    }

    private var level: Double { connected ? Double(battery?.level ?? 100) / 100 : 0 }

    var body: some View {
        RoundedRectangle(cornerRadius: 19, style: .continuous)
            .fill(Color(white: 0.1))
            .strokeBorder(Color(white: 0.42), lineWidth: 1.5)
            .overlay {
                GeometryReader { screen in
                    if picture != nil || wallpaper != nil {
                        Group {
                            if let picture {
                                Image(nsImage: picture).resizable().scaledToFill().saturation(connected ? 1 : 0)
                            } else if let wallpaper {
                                LinearGradient(colors: wallpaper, startPoint: .topLeading, endPoint: .bottomTrailing)
                            }
                        }
                            .frame(width: screen.size.width, height: screen.size.height)
                            .overlay { if !connected { Color.black.opacity(0.45) } }
                            .overlay(alignment: .top) {
                                TimelineView(.everyMinute) { now in
                                    // Both in two digits: with minute() alone, Turkish regions show 18:7.
                                    Text(now.date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                                        .font(.system(size: 21, weight: .semibold, design: .rounded)).monospacedDigit()
                                        .foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 1.5)
                                }
                                .padding(.top, 28)
                            }
                    } else {
                        ZStack(alignment: .bottom) {
                            Color(white: 0.24)
                            Rectangle().fill(.tint).frame(height: screen.size.height * level)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14.5, style: .continuous))
                .overlay {
                    if connected, battery?.charging == true {
                        Image(systemName: "bolt.fill").font(.title).foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 1.5)
                    }
                }
                .padding(4.5)
            }
            .frame(width: 88, height: 186)
            .shadow(color: .black.opacity(0.2), radius: 6, y: 3)
            .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: level)
            .accessibilityHidden(true)
    }
}

/// The phone itself, small: its home screen's picture or colours while it is connected, grey while it
/// is not, as `PhonePicture` shows it large. The same badge in the panel and the window's sidebar.
struct PhoneBadge: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var wallpaper = PhoneWallpaper.shared
    let id: String?
    let connected: Bool

    private var colors: [Color]? {
        Store.shared.pairedDevices.first { $0.id == id }?.about?.colors?.map(Color.init(rgb:))
    }

    var body: some View {
        let screen = RoundedRectangle(cornerRadius: 3.5, style: .continuous)
        ZStack {
            if let picture = id.flatMap(wallpaper.image(for:)) {
                Image(nsImage: picture).resizable().scaledToFill().saturation(connected ? 1 : 0).opacity(connected ? 1 : 0.6)
            } else if connected {
                if let colors, !colors.isEmpty {
                    LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                } else {
                    Rectangle().fill(.tint)
                }
            } else {
                Color(white: 0.45)
            }
        }
        .frame(width: 15, height: 30)
        .clipShape(screen)
        .padding(1.75)
        .background(RoundedRectangle(cornerRadius: 5.25, style: .continuous).fill(Color(white: 0.08)))
        .overlay(RoundedRectangle(cornerRadius: 5.25, style: .continuous).strokeBorder(Color(white: 0.5), lineWidth: 0.75))
        .animation(reduceMotion ? nil : Theme.Motion.hover, value: connected)
        .accessibilityHidden(true)
        // Kept from last time, and asked of the phone once a run at most.
        .task(id: connected) { if let id { await wallpaper.refresh(id) } }
    }
}

extension Color {
    /// 0xRRGGBB, as the phone sends its wallpaper's colours.
    init(rgb: Int) {
        self.init(red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}

extension EnvironmentValues {
    /// A row is swiped open or being swiped: Clear owns its trailing edge.
    @Entry var swiping = false
    /// Whether the panel or window is open. A clock in it stands still while it is not, and digits do not
    /// roll: every frame of a roll leaves its glyphs in the system's font cache, up to 300 MB of them.
    @Entry var onScreen = true
    /// Files are held over the panel, and letting go sends them.
    @Entry var dropping = false
}

/// Notification Center's ×, the one way anything is cleared: on a card's corner, in the title of an
/// opened stack and in a section's title. Under the pointer it opens into "Clear", or "Clear All"
/// for a closed stack or a section, before it is clicked.
struct ClearCorner: View {
    /// Its place on a card: half off the rounded corner, clear of the app's icon, as in Notification Center.
    static let corner = CGSize(width: -10, height: -7)
    let all: Bool
    /// The side that stays put while the word opens towards the other.
    var pinned: HorizontalAlignment = .leading
    /// Keeps the room of the × alone in its row and opens out over what is before it. Given a wider place
    /// in a row that does not animate, it jumped there at once and the word opened from the wrong side.
    var opensOver = false
    let action: () -> Void
    var onHover: (Bool) -> Void = { _ in }
    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var title: String { all ? String(localized: "Clear All") : String(localized: "Clear") }

    var body: some View {
        Button(action: action) {
            // Both are always there, one of them faded out: swapped in and out they had places of
            // their own to come from, and the × slid across the row.
            ZStack(alignment: Alignment(horizontal: pinned, vertical: .center)) {
                Text(title).fixedSize().padding(.horizontal, 9).takingTurns(hovered)
                Image(systemName: "xmark").font(.system(size: 9, weight: .semibold))
                    .frame(width: 20, height: 20).takingTurns(!hovered)
            }
            .frame(width: hovered ? nil : 20, alignment: Alignment(horizontal: pinned, vertical: .center))
            .foregroundStyle(hovered ? .primary : .secondary)
            .clearPill()
            // A bigger target than the glyph.
            .padding(.horizontal, Self.reach)
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressDown())
        .onHover { hovered = $0; onHover($0) }
        .fixedSize()
        .frame(width: opensOver ? 20 + 2 * Self.reach : nil, alignment: Alignment(horizontal: pinned, vertical: .center))
        .animation(reduceMotion ? nil : Theme.Motion.pill, value: hovered)
        .help(title)
        .accessibilityLabel(title)
    }

    /// How far the target reaches past the pill on either side.
    static let reach: CGFloat = 4
    /// It comes out of the card's corner and goes back into it.
    static let pop = AnyTransition.scale(scale: 0.5).combined(with: .opacity)
}

/// The rest of a closed stack, set behind its top card: the edges of the cards under it, narrower
/// each time, as Notification Center draws them.
struct StackEdges: View {
    private static let peek: CGFloat = 6
    static func height(_ count: Int) -> CGFloat { CGFloat(min(count, 2)) * peek }
    let count: Int
    let radius: CGFloat

    var body: some View {
        ZStack(alignment: .bottom) {
            ForEach((1...min(count, 2)).reversed(), id: \.self) { depth in
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color(nsColor: .quaternarySystemFill).opacity(depth == 1 ? 1 : 0.6))
                    .padding(.horizontal, CGFloat(depth) * 12)
                    // Only the edge that shows below the card in front: the cards are translucent,
                    // and the whole of one showed through the other. A point short of it, or the
                    // stack read as one card with cut corners.
                    .mask(alignment: .bottom) { Rectangle().frame(height: Self.peek - 1) }
                    .offset(y: CGFloat(depth) * Self.peek)
            }
        }
    }
}

/// Rows cleared by hand slide away, one after another, and then the list closes the gap. Not a
/// transition: SwiftUI keeps the one a row came with, and most rows that go were only covered by
/// a newer one or folded away.
struct Leaving: ViewModifier {
    static let step = 0.04
    let on: Bool
    var delay = 0.0

    func body(content: Content) -> some View {
        content
            .offset(x: on ? 110 : 0)
            .opacity(on ? 0 : 1)
            .animation(on ? Theme.Motion.leave.delay(delay) : nil, value: on)
    }
}

extension Binding<Set<String>> {
    /// Marks the rows as `Leaving`, and makes the change once they are gone.
    @MainActor
    func leave(_ ids: Set<String>, rows: Int = 1, still: Bool, _ change: @escaping () -> Void) {
        guard !still else { return change() }
        wrappedValue.formUnion(ids)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18 + Leaving.step * Double(Swift.min(rows - 1, 8))) {
            withAnimation(Theme.Motion.unfold) { change() } completion: { wrappedValue.subtract(ids) }
        }
    }
}

/// An opened stack's title, as Notification Center heads one: the app's name, Show Less and ×. While ×
/// is open to Clear, Show Less makes room for it and folds to its chevron.
struct StackTitle: View {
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
            FoldAndClear(clearLabel: String(localized: "Clear all from \(app)"), onFold: onFold, onClear: onClear)
        }
        // It comes in where the stack's top card was, its Clear All under a pointer still clicking.
        .modifier(RestingClicks(open: true, arriving: true, toggle: onFold))
    }
}

/// The two buttons at the end of an opened stack's title, as in Notification Center: Show Less and
/// ×. While × is open to Clear, Show Less makes room for it and folds to its chevron.
struct FoldAndClear: View {
    let clearLabel: String
    let onFold: () -> Void
    let onClear: () -> Void
    @State private var clearing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let title = String(localized: "Show less")
        HStack(spacing: Theme.Space.small - ClearCorner.reach) {
            Button(action: onFold) {
                ZStack(alignment: .trailing) {
                    Text(title).fixedSize().padding(.horizontal, 9).takingTurns(!clearing)
                    Image(systemName: "chevron.up").font(.system(size: 9, weight: .semibold))
                        .frame(width: 20, height: 20).takingTurns(clearing)
                }
                .frame(width: clearing ? 20 : nil, alignment: .trailing)
                .clearPill()
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            ClearCorner(all: false, pinned: .trailing, action: onClear) { clearing = $0 }
                .accessibilityLabel(clearLabel)
                // The pill's own edge on the cards' edge below it.
                .padding(.trailing, -ClearCorner.reach)
        }
        .animation(reduceMotion ? nil : Theme.Motion.pill, value: clearing)
    }
}

/// A pill's glyph and its word in one place, changed as the system's blurReplace does: one goes out of
/// focus as the other comes into it. Not that transition itself, which takes the views out and lays them
/// out again on the way.
private struct TakingTurns: ViewModifier {
    let shown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.opacity(shown ? 1 : 0)
            .blur(radius: shown || reduceMotion ? 0 : 4)
            .scaleEffect(shown || reduceMotion ? 1 : 0.8)
            .animation(reduceMotion ? nil : shown ? .smooth(duration: 0.24).delay(0.05) : .smooth(duration: 0.14), value: shown)
    }
}

private extension View {
    func takingTurns(_ shown: Bool) -> some View { modifier(TakingTurns(shown: shown)) }
}

extension View {
    /// × and the Show Less beside it: one height, one material.
    func clearPill() -> some View {
        font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(minWidth: 20, minHeight: 20, maxHeight: 20)
            // The word shows as the pill opens, not beside it.
            .clipShape(Capsule())
            // Glass, as in Notification Center: it follows the transparency chosen in System Settings.
            .glassSurface(in: Capsule())
    }
}
