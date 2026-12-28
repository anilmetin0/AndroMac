// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import SwiftUI

/// The few numbers the interface is built from, in one place.
///
/// This is not a design framework and should not become one. It exists because the same handful of
/// sizes and gaps were written out by hand in a dozen files, so they drifted. Naming them is what
/// makes the app look like one app.
enum Theme {

    /// Type scale. Every size in the UI is one of these; if a new one seems necessary, the layout
    /// is usually what needs fixing.
    enum Font {
        static let pageTitle: SwiftUI.Font = .title2.weight(.semibold)
        static let heading: SwiftUI.Font = .headline
        static let body: SwiftUI.Font = .body
        static let label: SwiftUI.Font = .subheadline
        static let caption: SwiftUI.Font = .caption
    }

    enum Module {
        static let circle: CGFloat = 40
    }

    static let detail = Color.primary.opacity(0.8)

    /// The app's three motions, so that everything under the pointer answers alike.
    enum Motion {
        // Springs only, as Apple's own interface moves: they set off and stop without a jolt, and a second
        // click turns one round from where it is, at the speed it has.
        /// Highlights and controls that come and go with the pointer.
        static let hover = Animation.smooth(duration: 0.18)
        /// What appears or goes in its own place.
        static let fade = Animation.smooth(duration: 0.24)
        /// What slides off the list or the page.
        static let leave = Animation.smooth(duration: 0.3)
        /// A control that changes size or place.
        static let move = Animation.snappy(duration: 0.24)
        /// × opening into its word: glass that gives a little at the end.
        static let pill = Animation.spring(duration: 0.32, bounce: 0.22)
        /// Rows and sections that open, close or leave.
        static let unfold = Animation.spring(duration: 0.28, bounce: 0.05)
    }

    /// One spacing scale, 4-point based. Control Center density: tight inside a group, one step
    /// more between groups.
    enum Space {
        static let hair: CGFloat = 2
        static let tight: CGFloat = 4
        static let small: CGFloat = 8
        static let medium: CGFloat = 12
        static let large: CGFloat = 16
        static let xxlarge: CGFloat = 24
    }

    /// Row and control heights that repeat across the panel and the window.
    enum Size {
        /// A folded clipboard row in the panel.
        static let panelRow: CGFloat = 26
        /// A folded notification row in the panel: an icon and two lines.
        static let notificationRow: CGFloat = 42
        /// A section title line, with its icon square.
        static let sectionTitle: CGFloat = 24
        /// The icon square beside a section title or a sidebar label.
        static let sectionIcon: CGFloat = 20
        static let headerIcon: CGFloat = 34
        static let statusDot: CGFloat = 8
        /// A capsule control: a chip, "Show more".
        static let capsule: CGFloat = 22
        static let actionRow: CGFloat = 24
        /// One action under an opened notification card, as Notification Center lists them:
        /// a full-width line of text under a hairline.
        static let cardAction: CGFloat = 26
        /// The one on a folded card: a line of its text, so it covers no other.
        static let quickAction: CGFloat = 22
        /// The app icon in a window row, and the picture beside it.
        static let rowIcon: CGFloat = 30
        static let rowPicture: CGFloat = 40
        /// An app on the Apps page.
        static let launcherIcon: CGFloat = 52
    }

    /// Smaller radii for inset highlights, larger ones for standalone surfaces.
    enum Radius {
        static let small: CGFloat = 6
        /// A row's hover and open highlight on the panel: round enough to read as the system's
        /// own menu highlight rather than a box.
        static let row: CGFloat = 10
        static let medium: CGFloat = 12
        static let large: CGFloat = 16
        /// Glass tiles and featured rows in the panel.
        static let tile: CGFloat = 14
        /// The menu bar panel's window corner on macOS 26+, measured on a 2x capture of the real
        /// `MenuBarExtra` window on macOS 27 (32-33 px). The window does not hand its shape to
        /// SwiftUI, so without this `ConcentricRectangle` fell back to its 6 pt minimum.
        static let panel: CGFloat = 16
    }

    /// How far a row's hover highlight reaches past its text column.
    /// What an inset List keeps free on each side of its rows.
    static let listInset: CGFloat = 10
    /// The left and right edge of a page of cards.
    static let pageInset = Space.large
    static let highlightBleed: CGFloat = Space.tight + 2
    /// The room inside every card on the panel, so their icons and texts share one column.
    static let cardInset: CGFloat = Space.medium
    /// A section title on the phone's card, whose parts stand a step further apart than the panel's:
    /// every title is then as far under its hairline.
    static let titleLift: CGFloat = Space.small - Space.medium
    /// A row under the pointer: the system fill, which lifts the dark panel by 20 levels as the
    /// Battery menu's highlight does. A vibrant `.primary.opacity(0.1)` was washed out to 4.
    static let hover = Color(nsColor: .systemFill)
    /// A key of the keypad or of a call where it is not glass.
    static let key = Color(nsColor: .tertiarySystemFill)
    /// The window content inset.
    static let inset: CGFloat = Space.medium
    /// The menu bar panel's inset: every row starts this far from the edge, on all four sides.
    static let panelInset: CGFloat = Space.medium
    /// The compact menu bar panel width.
    static let panelWidth: CGFloat = 330
    /// The width of a compact standalone confirmation window.
    static let promptWidth: CGFloat = 360
}

extension View {

    /// Rows leaving at the top fade away over a few points instead of stopping at a line. The system's
    /// own soft edge is not used: macOS 27 draws the hard one for a list, whatever it is asked for.
    @ViewBuilder
    func softScrollEdges() -> some View {
        if #available(macOS 26.0, *) { modifier(SoftTopEdge()) } else { self }
    }

    /// What stays above a page's list: filters, column titles. After `softScrollEdges`, so that it
    /// does not fade with the rows.
    @ViewBuilder
    func pageBar(@ViewBuilder _ bar: () -> some View) -> some View {
        if #available(macOS 26.0, *) {
            VStack(spacing: 0) {
                bar()
                self
            }
        } else {
            safeAreaInset(edge: .top, spacing: 0) { bar().frame(maxWidth: .infinity).background(.bar) }
        }
    }

    /// Segments that switch what is shown below them. Values in Settings stay `.segmented`.
    @ViewBuilder
    func tabs() -> some View {
        if #available(macOS 27.0, *) {
            pickerStyle(.tabs).buttonBorderShape(.capsule)
        } else {
            pickerStyle(.segmented)
        }
    }

    /// A control that reads as a real, pressable surface on 26+, and as a bordered button before it.
    @ViewBuilder
    func prominentAction() -> some View {
        if #available(macOS 26.0, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder
    func secondaryAction() -> some View {
        if #available(macOS 26.0, *) {
            self.buttonStyle(.glass)
        } else {
            self.buttonStyle(.bordered)
        }
    }

    /// The capsule of every action on a notification, in the panel and the window. Plain fills: a
    /// system button's own material turned black under the mask of a swiped row.
    func cardAction() -> some View {
        buttonStyle(CardActionStyle())
    }

    /// A card in the content layer: the system's fill, not glass. Liquid Glass belongs to the
    /// controls that float over content (Apple, "Applying Liquid Glass to custom views").
    ///
    /// The plain colour, not `.fill.quaternary`: that one blends with the window's material, and
    /// under a mask, as while a row is swiped, it has none behind it and turned black.
    func contentSurface<S: Shape>(in shape: S) -> some View {
        background(ContentSurface(shape: shape))
    }

    /// A surface in Liquid Glass on 26+; a thin material with a hairline before it. `tint` colours
    /// the glass (an active tile). The glass is drawn behind the view and never interactive:
    /// interactive glass on a button's label, in the menu bar panel, took the button's clicks.
    @ViewBuilder
    func glassSurface<S: Shape>(in shape: S, tint: Color? = nil) -> some View {
        if #available(macOS 26.0, *) {
            let base: Glass = tint.map { Glass.regular.tint($0) } ?? .regular
            self.background { shape.fill(.clear).glassEffect(base, in: shape) }
        } else {
            self
                .background(tint.map { AnyShapeStyle($0.opacity(0.25)) } ?? AnyShapeStyle(.thinMaterial), in: shape)
                .overlay(shape.stroke(Color.primary.opacity(0.08), lineWidth: 1))
        }
    }
}

/// A key of the keypad or of a call: the system's glass button on 26+, which lights up and swells
/// under the press. `flat` where glass would lie on glass (the island).
struct GlassKey<Label: View>: View {
    let shape: ButtonBorderShape
    var flat = false
    let action: () -> Void
    @ViewBuilder let label: Label

    var body: some View {
        if #available(macOS 26.0, *), !flat {
            // The style adds 4 points around its label.
            Button(action: action) { label.padding(-4) }
                .buttonStyle(.glass)
                .buttonBorderShape(shape)
        } else {
            Button(action: action) {
                label.background(shape.fill(Theme.key)).contentShape(shape)
            }
            .buttonStyle(PressDown())
        }
    }
}

extension View {
    /// Several pieces of glass drawn together, as Apple asks for them; none melts into its neighbour.
    @ViewBuilder
    func glassGroup() -> some View {
        if #available(macOS 26.0, *) { GlassEffectContainer(spacing: 0) { self } } else { self }
    }
}

/// Edged when Increase Contrast is on, as the system then edges its glass.
struct ContentSurface<S: Shape>: View {
    let shape: S
    var fill = Color(nsColor: .quaternarySystemFill)
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        shape.fill(fill)
        if contrast == .increased { shape.stroke(.primary.opacity(0.5), lineWidth: 1) }
    }
}

// MARK: - glass components

/// A coloured rounded square with a white symbol, as the System Settings sidebar has. With the
/// plain icon style on it is the bare symbol instead.
struct AppIconSquare: View {
    let systemImage: String
    let tint: Color
    var size: CGFloat = Theme.Size.sectionIcon
    @AppStorage("colorIcons") private var colorIcons = true

    var body: some View {
        Group {
            if colorIcons {
                Image(systemName: systemImage)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: size, height: size)
                    .background(tint.gradient, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            } else {
                Image(systemName: systemImage)
                    .font(.system(size: size * 0.55, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A section's name as a macOS menu heads a group ("Energy Mode" in the Battery menu): bold,
/// secondary, no icon; the count after it quieter still.
struct SectionTitle: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.onScreen) private var onScreen
    let title: LocalizedStringKey
    var count: Int?
    /// Makes the name and count one button, to the section's page in the window.
    var action: (() -> Void)?

    init(_ title: LocalizedStringKey, count: Int? = nil, action: (() -> Void)? = nil) {
        self.title = title
        self.count = count
        self.action = action
    }

    private var leading: some View {
        HStack(spacing: Theme.Space.tight) {
            Text(title)
            if let count {
                Text(verbatim: "\(count)")
                    .monospacedDigit()
                    .foregroundStyle(Theme.detail)
                    .contentTransition(reduceMotion || !onScreen ? .identity : .numericText())
                    // Gone at once: fading, it stayed where the title had been.
                    .transition(.identity)
            }
        }
        .font(Theme.Font.heading)
        .foregroundStyle(.primary)
        .contentShape(Rectangle())
    }

    var body: some View {
        HStack(spacing: Theme.Space.small) {
            if let action {
                Button(action: action) { leading }
                    .buttonStyle(.plain)
                    .help("Open in a Window")
            } else {
                leading
            }
            Spacer(minLength: Theme.Space.small)
        }
        .frame(height: Theme.Size.sectionTitle)
    }
}

/// The chevron of every section title, its tip on the panel's own trailing edge.
struct SectionChevron: View {
    static let glyph: CGFloat = 10
    var open = false
    /// Under the pointer the arrow has the round plate of the panel's other glyph buttons.
    var lit = false

    var body: some View {
        Image(systemName: "chevron.right")
            .font(Theme.Font.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .rotationEffect(.degrees(open ? 90 : 0))
            // Square around the glyph, so turning keeps it on the edge.
            .frame(width: Self.glyph, height: Self.glyph)
            .background { Circle().fill(lit ? Theme.hover : .clear).frame(width: 20, height: 20) }
            .frame(width: Theme.Size.capsule, height: Theme.Size.capsule, alignment: .trailing)
    }
}

/// The line behind the track's position. As in Music it swells under the pointer
/// and again while held, gives a little past its ends, and glides to where it was clicked.
struct GlideBar: View {
    static let height: CGFloat = 12
    let fraction: Double
    var enabled = true
    @Binding var held: Bool
    /// While the pointer moves, then once more where it was let go.
    let move: (Double) -> Void
    let drop: (Double) -> Void

    @State private var hovered = false
    @State private var stretch: CGFloat = 0
    /// Where two fingers on the trackpad have moved it to.
    @State private var slid: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.colorScheme) private var colorScheme
    /// Plain white or black, as Control Center's sliders: the panel's material mixed itself into
    /// `.primary` and left the bar grey.
    private var ink: Color { colorScheme == .dark ? .white : .black }
    private var thickness: CGFloat { held ? 9 : hovered ? 6 : 4 }

    var body: some View {
        GeometryReader { box in
            ZStack(alignment: .leading) {
                Capsule().fill(ink.opacity(held ? 0.32 : 0.22))
                Rectangle().fill(ink.opacity(held ? 1 : 0.9))
                    .frame(width: box.size.width * min(max(fraction, 0), 1))
            }
            .clipShape(Capsule())
            .frame(height: thickness)
            .scaleEffect(x: held ? 1.02 : 1)
            .scaleEffect(x: 1 + abs(stretch) / max(box.size.width, 1), y: 1 - abs(stretch) / 20,
                         anchor: stretch < 0 ? .trailing : .leading)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .onHover { hovered = $0 && enabled }
            .gesture(drag(width: box.size.width), including: enabled ? .all : .none)
            .modifier(WheelControl(enabled: enabled, vertical: false) { slide(by: $0, width: box.size.width) } ended: {
                held = false
                if let slid { drop(slid) }
                slid = nil
            })
        }
        .frame(height: Self.height)
        .animation(reduceMotion ? nil : Theme.Motion.hover, value: hovered)
        .sensoryFeedback(.alignment, trigger: stretch != 0) { _, past in past }
    }

    private func slide(by step: CGFloat, width: CGFloat) {
        held = true
        slid = min(max((slid ?? fraction) + step / max(width, 1), 0), 1)
        move(slid ?? fraction)
    }

    private func drag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged {
                let scrub = Scrub(x: $0.location.x, width: width)
                held = true
                move(scrub.fraction)
                stretch = reduceMotion ? 0 : scrub.stretch
            }
            .onEnded {
                held = false
                stretch = 0
                drop(Scrub(x: $0.location.x, width: width).fraction)
            }
    }
}

/// Two fingers on the trackpad, or a mouse wheel, move the control under the pointer, as they move
/// the volume in the Mac's own menu bar.
struct WheelControl: ViewModifier {
    var enabled = true
    /// Whether up and down move it too: not on a page, which they scroll.
    let vertical: Bool
    /// The way the fingers went, in points: right and up are more.
    let moved: (CGFloat) -> Void
    let ended: () -> Void

    /// The pointer is over one, so a sideways scroll is not the window's Back.
    @MainActor static private(set) var over = false

    /// The monitor outlives the view values it was made with, so it calls the latest ones.
    @MainActor private final class Hand {
        var moved: (CGFloat) -> Void = { _ in }, ended: () -> Void = {}
        var monitor: Any?, mine: Bool?, pause: Task<Void, Never>?
    }
    @State private var hand = Hand()

    func body(content: Content) -> some View {
        let _ = (hand.moved = moved, hand.ended = ended)
        content
            .onHover { inside in
                if inside, enabled, hand.monitor == nil {
                    Self.over = true
                    hand.monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [hand, vertical] in
                        Self.took($0, hand, vertical) ? nil : $0
                    }
                } else if !inside { leave() }
            }
            .onDisappear(perform: leave)
    }

    private func leave() {
        guard let monitor = hand.monitor else { return }
        NSEvent.removeMonitor(monitor)
        hand.monitor = nil
        Self.over = false
        // The pointer may slip off while the fingers still move.
        if hand.mine == true { hand.ended() }
        hand.mine = nil
    }

    /// True when the event moved the control and is not passed on.
    @MainActor private static func took(_ event: NSEvent, _ hand: Hand, _ vertical: Bool) -> Bool {
        // The coasting of its own scroll moves nothing, not even the list behind.
        if event.momentumPhase != [] { return hand.mine != nil }
        let x = event.scrollingDeltaX, y = event.scrollingDeltaY, natural = event.isDirectionInvertedFromDevice
        let sideways = abs(x) > abs(y)
        guard event.phase != [] else {
            // A mouse wheel: no beginning and no end, only clicks of it.
            guard sideways || vertical, x != 0 || y != 0 else { return false }
            hand.moved((sideways ? (natural ? x : -x) : (natural ? -y : y)) * (event.hasPreciseScrollingDeltas ? 1 : 6))
            hand.pause?.cancel()
            hand.pause = Task {
                try? await Task.sleep(for: .milliseconds(250))
                if !Task.isCancelled { hand.ended() }
            }
            return true
        }
        switch event.phase {
        case .began, .changed:
            if event.phase == .began { hand.mine = nil }
            if hand.mine == nil, x != 0 || y != 0 { hand.mine = sideways || vertical }
            guard hand.mine == true else { return false }
            hand.moved(sideways || !vertical ? (natural ? x : -x) : (natural ? -y : y))
            return true
        case .ended, .cancelled:
            guard hand.mine == true else { return false }
            hand.mine = false
            hand.ended()
            return true
        default: return false
        }
    }
}

/// The app's own appearance and accent, as System Settings › Appearance offers them for the Mac.
/// "" follows the system.
enum AppTheme {
    static let appearanceKey = "appearance"
    static let accentKey = "accent"

    @MainActor static func apply(_ mode: String) {
        // A demo sets its own appearance for screenshots.
        guard !DemoMode.isOn else { return }
        switch mode {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: NSApp.appearance = nil
        }
    }

    static let accents: [(name: String, title: LocalizedStringResource, color: Color)] = [
        ("blue", "Blue", .blue), ("purple", "Purple", .purple), ("pink", "Pink", .pink), ("red", "Red", .red),
        ("orange", "Orange", .orange), ("yellow", "Yellow", .yellow), ("green", "Green", .green), ("graphite", "Graphite", .gray),
    ]

    static func accent(_ name: String) -> Color? { accents.first { $0.name == name }?.color }
    /// Text and symbols on a filled accent: white cannot be read on the three light ones.
    static func onAccent(_ name: String) -> Color { ["orange", "yellow", "green"].contains(name) ? .black : .white }
}

private struct Themed: ViewModifier {
    @AppStorage(AppTheme.accentKey) private var accent = ""
    func body(content: Content) -> some View {
        if let color = AppTheme.accent(accent) { content.tint(color) } else { content }
    }
}

extension View {
    /// The accent chosen in General, or the system's.
    func themed() -> some View { modifier(Themed()) }
}

extension AnyTransition {
    /// A card between other sections: they make room first and close up last, so nothing is drawn
    /// over anything while it moves.
    static var section: AnyTransition {
        .asymmetric(insertion: .opacity.animation(.smooth(duration: 0.24).delay(0.12)),
                    removal: .opacity.animation(.smooth(duration: 0.14)))
    }

    /// The card on top of a stack: a new one comes down onto it and the last one goes under; when it
    /// is cleared the next one rises.
    static func top(new: Bool) -> AnyTransition {
        .asymmetric(
            insertion: new ? .offset(y: -28).combined(with: .scale(scale: 0.94, anchor: .top)).combined(with: .opacity)
                : .scale(scale: 0.94).combined(with: .opacity),
            removal: .opacity.animation(.smooth(duration: 0.16)).combined(with: .offset(y: 8)).combined(with: .scale(scale: 0.92, anchor: .bottom)))
    }

    /// A card of a stack under its top one: out from under the card above it, and back in.
    static func stacked(from height: CGFloat) -> AnyTransition {
        .asymmetric(insertion: .opacity.animation(Theme.Motion.unfold.delay(0.1)), removal: .opacity.animation(.smooth(duration: 0.2)))
            .combined(with: .offset(y: -height))
            .combined(with: .scale(scale: 0.94, anchor: .top))
    }

    /// A card or a clip: a new one comes down from the top, a cleared one leaves sideways, as in
    /// Notification Center, while the rows below close the gap.
    static func row(delay: Double = 0) -> AnyTransition {
        .asymmetric(
            insertion: .offset(y: -28).combined(with: .scale(scale: 0.94, anchor: .top)).combined(with: .opacity),
            removal: .offset(x: 90).combined(with: .scale(scale: 0.96)).combined(with: .opacity)
                .animation(Theme.Motion.unfold.delay(delay)))
    }
}

/// Light, dark or automatic, each as a little window, as System Settings draws them.
struct AppearancePicker: View {
    @AppStorage(AppTheme.appearanceKey) private var mode = ""

    var body: some View {
        LabeledContent {
            HStack(spacing: 14) {
                tile("light", title: String(localized: "Light")) { WindowSketch(dark: false) }
                tile("dark", title: String(localized: "Dark")) { WindowSketch(dark: true) }
                tile("", title: String(localized: "Auto")) {
                    ZStack {
                        WindowSketch(dark: false)
                        WindowSketch(dark: true).mask(alignment: .trailing) {
                            Rectangle().frame(width: 34)
                        }
                    }
                }
            }
        } label: {
            SettingLabel(symbol: "circle.lefthalf.filled", title: String(localized: "Appearance"))
        }
        .onChange(of: mode) { _, new in AppTheme.apply(new) }
    }

    private func tile(_ value: String, title: String, @ViewBuilder sketch: @escaping () -> some View) -> some View {
        PickerTile(title: title, on: mode == value) { mode = value } sketch: { sketch() }
    }
}

/// The panel's parts that can be left out. The phone itself always shows.
enum PanelPart: String, CaseIterable {
    case apps, sound, clipboard, notifications

    var key: String { "panelHides." + rawValue }

    var symbol: String {
        switch self {
        case .apps: "square.grid.2x2"
        case .sound: "speaker.wave.2"
        case .clipboard: "list.clipboard"
        case .notifications: "bell"
        }
    }

    var title: String {
        switch self {
        case .apps: String(localized: "Recent apps")
        case .sound: String(localized: "The phone’s sound")
        case .clipboard: String(localized: "Clipboard")
        case .notifications: String(localized: "Notifications")
        }
    }
}

/// Whether the panel shows one of its parts.
struct PanelPartToggle: View {
    let part: PanelPart
    @AppStorage private var hidden: Bool

    init(part: PanelPart) {
        self.part = part
        _hidden = AppStorage(wrappedValue: false, part.key)
    }

    var body: some View {
        Toggle(isOn: Binding(get: { !hidden }, set: { hidden = !$0 })) { SettingLabel(symbol: part.symbol, title: part.title) }
    }
}

/// The menu bar panel in one column or two, each drawn small.
struct PanelLayoutPicker: View {
    static let key = "panelWide"
    @AppStorage(key) private var wide = false

    var body: some View {
        LabeledContent {
            HStack(spacing: 14) {
                PickerTile(title: String(localized: "One column"), on: !wide) { wide = false } sketch: { PanelSketch(wide: false) }
                PickerTile(title: String(localized: "Two columns"), on: wide) { wide = true } sketch: { PanelSketch(wide: true) }
            }
        } label: {
            SettingLabel(symbol: "rectangle.split.2x1", title: String(localized: "Layout"),
                         detail: String(localized: "Two columns put the notifications beside the phone."))
        }
    }
}

private struct PanelSketch: View {
    let wide: Bool
    var body: some View {
        ZStack(alignment: .top) {
            Desktop.colors(dark: false)
            Rectangle().fill(.white.opacity(0.55)).frame(height: 4)
            HStack(alignment: .top, spacing: 3) {
                VStack(alignment: .leading, spacing: 3) {
                    Capsule().fill(.tint).frame(width: 14, height: 3)
                    bars(wide ? 3 : 2, width: 18)
                    if !wide { cards(2) }
                }
                if wide { VStack(spacing: 3) { cards(3) } }
            }
            .padding(4)
            .frame(width: wide ? 48 : 26, height: 38, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(.white))
            .offset(y: 6)
        }
    }

    private func bars(_ count: Int, width: CGFloat) -> some View {
        ForEach(0..<count, id: \.self) { _ in Capsule().fill(Color(white: 0.82)).frame(width: width, height: 3) }
    }
    private func cards(_ count: Int) -> some View {
        ForEach(0..<count, id: \.self) { _ in
            RoundedRectangle(cornerRadius: 2, style: .continuous).fill(Color(white: 0.86)).frame(width: 18, height: 7)
        }
    }
}

/// A choice drawn as a small picture, ringed when it is the one in use.
private struct PickerTile<Sketch: View>: View {
    let title: String
    let on: Bool
    let action: () -> Void
    @ViewBuilder let sketch: () -> Sketch

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                sketch()
                    .frame(width: 68, height: 46)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .padding(3)
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 2.5))
                Text(title)
                    .font(Theme.Font.label.weight(on ? .semibold : .regular))
                    .foregroundStyle(on ? .primary : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The desktop behind the little pictures in the settings.
enum Desktop {
    static func colors(dark: Bool) -> LinearGradient {
        LinearGradient(colors: dark ? [Color(red: 0.16, green: 0.2, blue: 0.45), Color(red: 0.08, green: 0.1, blue: 0.25)]
                                    : [Color(red: 0.55, green: 0.75, blue: 0.98), Color(red: 0.35, green: 0.55, blue: 0.9)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// A desktop with a small window on it, the window light or dark.
private struct WindowSketch: View {
    let dark: Bool
    var body: some View {
        ZStack(alignment: .topLeading) {
            Desktop.colors(dark: dark)
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(dark ? Color(white: 0.17) : .white)
                .overlay(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 2) {
                            ForEach([Color.red, .yellow, .green], id: \.self) { Circle().fill($0).frame(width: 4, height: 4) }
                        }
                        Capsule().fill(.tint).frame(width: 28, height: 4)
                        Capsule().fill(dark ? Color(white: 0.35) : Color(white: 0.85)).frame(width: 20, height: 4)
                    }
                    .padding(5)
                }
                .frame(width: 52, height: 32)
                .offset(x: 10, y: 9)
        }
    }
}

/// The icon in the Dock and in the app's own windows while it runs. Finder and notifications read
/// the bundle's: changing that one would break the app's signature.
enum DockIcon {
    static let key = "appIcon"
    static let all: [(name: String, title: LocalizedStringResource)] = [
        ("", "Navy"), ("teal", "Teal"), ("forest", "Forest"), ("sunset", "Sunset"), ("graphite", "Graphite"), ("light", "Light"),
    ]

    static func image(_ name: String) -> NSImage? { Bundle.main.image(forResource: "Icon-\(name.isEmpty ? "navy" : name)") }

    /// AppKit forgets it when the Dock icon goes away with the last window, so every return sets it.
    @MainActor static func apply() {
        guard !DemoMode.isOn else { return }
        let name = UserDefaults.standard.string(forKey: key) ?? ""
        NSApp.applicationIconImage = name.isEmpty ? nil : image(name)
    }

    /// The Dock takes seconds to draw the app's own icon again, so its picture stands there until then.
    @MainActor static func change() {
        guard !DemoMode.isOn else { return }
        let name = UserDefaults.standard.string(forKey: key) ?? ""
        NSApp.applicationIconImage = image(name)
        guard name.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { apply() }
    }
}

/// AndroMac's own icon in its windows. Drawn small from a large picture, it has jagged edges without `.high`.
struct OwnIcon: View {
    var image: NSImage = NSApp.applicationIconImage
    let size: CGFloat

    var body: some View {
        Image(nsImage: image).resizable().interpolation(.high).frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct DockIconPicker: View {
    @AppStorage(DockIcon.key) private var icon = ""

    var body: some View {
        LabeledContent {
            HStack(spacing: 14) {
                ForEach(DockIcon.all, id: \.name) { item in
                    let on = icon == item.name
                    Button { icon = item.name } label: {
                        VStack(spacing: 5) {
                            OwnIcon(image: DockIcon.image(item.name) ?? NSApp.applicationIconImage, size: 52)
                                .frame(width: 68)
                                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .strokeBorder(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 2.5)
                                    .frame(width: 52, height: 52))
                            Text(item.title)
                                .font(Theme.Font.label.weight(on ? .semibold : .regular))
                                .foregroundStyle(on ? .primary : .secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(item.title))
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        } label: {
            SettingLabel(symbol: "app.badge.checkmark", title: String(localized: "App icon"),
                         detail: String(localized: "Navy follows the icon style chosen in macOS."))
        }
        // The ring moves first: setting the icon takes longer than a frame.
        .onChange(of: icon) { Task { DockIcon.change() } }
    }
}

/// The accent dots, the first one the system's own.
struct AccentPicker: View {
    @AppStorage(AppTheme.accentKey) private var accent = ""

    var body: some View {
        LabeledContent {
            HStack(spacing: 4) {
                dot("", fill: AnyShapeStyle(AngularGradient(colors: [.red, .orange, .yellow, .green, .blue, .purple, .pink, .red], center: .center)),
                    title: String(localized: "Multicolor"))
                ForEach(AppTheme.accents, id: \.name) { item in
                    dot(item.name, fill: AnyShapeStyle(item.color), title: String(localized: item.title))
                }
            }
        } label: {
            SettingLabel(symbol: "paintbrush", title: String(localized: "Color"))
        }
    }

    private func dot(_ value: String, fill: AnyShapeStyle, title: String) -> some View {
        let on = accent == value
        return Button { accent = value } label: {
            Circle().fill(fill)
                .frame(width: 16, height: 16)
                .overlay(Circle().fill(.white).frame(width: 6, height: 6).opacity(on ? 1 : 0))
                .padding(2)
                .overlay(Circle().strokeBorder(.primary.opacity(on ? 0.35 : 0), lineWidth: 1.5))
                .padding(2)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct CardActionStyle: ButtonStyle {
    static let padding: CGFloat = 12
    @Environment(\.isEnabled) private var enabled
    @Environment(\.controlSize) private var size

    func makeBody(configuration: Configuration) -> some View {
        // macOS 26 Notification Center: a capsule per action, trailing on the opened card.
        Hover { hovered in
            configuration.label
                .font(Theme.Font.label.weight(.medium))
                .lineLimit(1)
                .padding(.horizontal, size == .small ? 10 : Self.padding)
                .frame(height: size == .small ? Theme.Size.quickAction : Theme.Size.cardAction)
                .foregroundStyle(enabled ? .primary : .tertiary)
                .background(Capsule().fill(configuration.isPressed ? Color(nsColor: .systemFill)
                    : hovered && enabled ? Color(nsColor: .secondarySystemFill) : Color(nsColor: .tertiarySystemFill)))
                .contentShape(Capsule())
        }
    }

    /// The pointer's state for a button style, which has no `@State` of its own.
    private struct Hover<Content: View>: View {
        @ViewBuilder let content: (Bool) -> Content
        @State private var hovered = false
        var body: some View { content(hovered).onHover { hovered = $0 } }
    }
}

@available(macOS 26.0, *)
private struct SoftTopEdge: ViewModifier {
    @State private var scrolled = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            // Keeps the list from reaching under the toolbar, which is where the hard edge comes from.
            Color.clear.frame(height: 1)
            content
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 1 } action: { _, now in
                    withAnimation(reduceMotion ? nil : Theme.Motion.hover) { scrolled = now }
                }
                .mask {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.black.opacity(scrolled ? 0 : 1), .black], startPoint: .top, endPoint: .bottom)
                            .frame(height: 28)
                        Color.black
                    }
                }
        }
    }
}
