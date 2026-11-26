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

    /// One spacing scale, 4-point based. Control Center density: tight inside a group, one step
    /// more between groups.
    enum Space {
        static let hair: CGFloat = 2
        static let tight: CGFloat = 4
        static let small: CGFloat = 8
        static let medium: CGFloat = 12
        static let large: CGFloat = 16
        static let xlarge: CGFloat = 20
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
        static let panelIcon: CGFloat = 26
        static let headerIcon: CGFloat = 28
        static let statusDot: CGFloat = 8
        /// An action tile under the phone.
        static let tile: CGFloat = 44
        /// A capsule control: a chip, "Show more".
        static let capsule: CGFloat = 22
        /// The app icon in a window row, and the picture beside it.
        static let rowIcon: CGFloat = 30
        static let rowPicture: CGFloat = 40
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
        /// The menu bar panel's own corner before macOS 26.
        static let legacyPanel: CGFloat = 10
        /// The menu bar panel's window corner on macOS 26+, measured on a 2x capture of the real
        /// `MenuBarExtra` window on macOS 27 (32-33 px). The window does not hand its shape to
        /// SwiftUI, so without this `ConcentricRectangle` fell back to its 6 pt minimum.
        static let panel: CGFloat = 16
    }

    /// How far a row's hover highlight reaches past its text column.
    static let highlightBleed: CGFloat = Space.tight + 2
    /// The window content inset.
    static let inset: CGFloat = Space.medium
    /// The menu bar panel's inset: every row starts this far from the edge, on all four sides.
    static let panelInset: CGFloat = Space.medium
    /// The compact menu bar panel width.
    static let panelWidth: CGFloat = 350
    /// The width of a compact standalone confirmation window.
    static let promptWidth: CGFloat = 360
}

extension View {

    /// Let a scrolling list fade under the surface above it instead of stopping at a hard line.
    /// The pre-26 fallback is simply no effect.
    @ViewBuilder
    func softScrollEdges() -> some View {
        if #available(macOS 26.0, *) {
            self.scrollEdgeEffectStyle(.soft, for: .all)
        } else {
            self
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

    /// A round icon control in the panel's control layer: Liquid Glass on 26+, a bordered circle
    /// before it. Works on `Button` and on `Menu`.
    @ViewBuilder
    func glassIcon() -> some View {
        let shaped = self.buttonBorderShape(.circle).controlSize(.small)
        if #available(macOS 26.0, *) {
            shaped.buttonStyle(.glass)
        } else {
            shaped.buttonStyle(.bordered)
        }
    }

    /// Groups nearby glass shapes so they blend as one layer on 26+. A no-op before.
    @ViewBuilder
    func glassGroup(spacing: CGFloat = Theme.Space.small) -> some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { self }
        } else {
            self
        }
    }

    /// Names a glass surface so it morphs into and out of the others of its `GlassEffectContainer`
    /// when it appears or goes. `active` is false under Reduce Motion; nothing before 26.
    @ViewBuilder
    func glassMorph(_ id: some Hashable & Sendable, in namespace: Namespace.ID, active: Bool = true) -> some View {
        if #available(macOS 26.0, *), active {
            self.glassEffectID(id, in: namespace)
        } else {
            self
        }
    }

    /// A surface in Liquid Glass on 26+; a thin material with a hairline before it. `tint` colours
    /// the glass (an active tile), `interactive` makes it react to the pointer.
    @ViewBuilder
    func glassSurface<S: Shape>(in shape: S, interactive: Bool = false, tint: Color? = nil) -> some View {
        if #available(macOS 26.0, *) {
            let base: Glass = tint.map { Glass.regular.tint($0) } ?? .regular
            self.glassEffect(interactive ? base.interactive() : base, in: shape)
        } else {
            self
                .background(tint.map { AnyShapeStyle($0.opacity(0.25)) } ?? AnyShapeStyle(.thinMaterial), in: shape)
                .overlay(shape.stroke(Color.primary.opacity(0.08), lineWidth: 1))
        }
    }
}

// MARK: - glass components

/// A coloured rounded square with a white symbol, as the System Settings sidebar has. With the
/// plain icon style on it is the bare symbol instead.
struct AppIconSquare: View {
    let systemImage: String
    let tint: Color
    var size: CGFloat = Theme.Size.sectionIcon
    @AppStorage("colorIcons") private var colorIcons = false

    var body: some View {
        Group {
            if colorIcons {
                Image(systemName: systemImage)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: size, height: size)
                    .background(tint, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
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

/// A section's name with its square icon and an optional count.
struct SectionTitle: View {
    let title: LocalizedStringKey
    var systemImage: String?
    var tint: Color = .gray
    var count: Int?
    /// Makes the icon, name and count one button, to the section's page in the window.
    var action: (() -> Void)?

    init(_ title: LocalizedStringKey, systemImage: String? = nil, tint: Color = .gray, count: Int? = nil,
         action: (() -> Void)? = nil) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.count = count
        self.action = action
    }

    private var leading: some View {
        HStack(spacing: Theme.Space.small) {
            if let systemImage { AppIconSquare(systemImage: systemImage, tint: tint, size: Theme.Size.sectionIcon) }
            Text(title).font(Theme.Font.heading)
            if let count {
                Text(verbatim: "\(count)")
                    .font(Theme.Font.heading.weight(.medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
        }
        .contentShape(Rectangle())
    }

    var body: some View {
        HStack(spacing: Theme.Space.small) {
            if let action {
                Button(action: action) { leading }
                    .buttonStyle(.plain)
                    .help("Open in window")
            } else {
                leading
            }
            Spacer(minLength: Theme.Space.small)
        }
        .frame(height: Theme.Size.sectionTitle)
    }
}
