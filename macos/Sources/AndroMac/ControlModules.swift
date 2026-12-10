import AppKit
import SwiftUI

// The phone's controls, plain as the system's own menu bar menus: rows on the panel's material,
// a fill only on round buttons, a highlight only under the pointer.

/// A one-tap action: a round button with its name under it, as Control Center labels a module.
/// A quiet fill at rest, the accent while on (mirroring).
struct ActionCircle: View {
    let symbol: String
    let title: String
    var subtitle: String = ""
    let help: String
    var active = false
    let action: () -> Void

    /// Control Center's wide tile: a round glyph plate, then the name and its state.
    static let height = Theme.Module.height
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var colorScheme

    private var plate: Color { colorScheme == .dark ? .white.opacity(0.28) : .black.opacity(0.08) }

    var body: some View {
        Button(action: action) { label }
            .modifier(TileStyle())
            .opacity(enabled ? 1 : 0.45)
            .help(help)
            .accessibilityLabel(help)
    }

    private var label: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                // On, the plate turns white and the glyph takes the accent, as Wi-Fi's does.
                .foregroundStyle(active ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary))
                .frame(width: Theme.Module.circle, height: Theme.Module.circle)
                // Off, a plain light plate: the vibrant .primary fill washed out to near the tile's own.
                .background(Circle().fill(active ? AnyShapeStyle(.white) : AnyShapeStyle(plate)))
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.leading, Theme.Module.inset)
        .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height)
        .contentShape(Capsule())
    }
}

/// The tile's own Liquid Glass on 26+: it bends the panel behind it and answers the pointer and
/// the press. The system's glass button padded the label and pinched a tall capsule's ends.
private struct TileStyle: ViewModifier {
    private let shape = RoundedRectangle(cornerRadius: Theme.Radius.module, style: .continuous)
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            // Plain, so the glass gives the press its own response (it brightens and stretches
            // toward the pointer, as Control Center's tiles do); a shrink on top fought it.
            content
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: shape)
        } else {
            content
                .buttonStyle(PressDown())
                .background { Color.clear.glassSurface(in: shape) }
        }
    }
}

/// What the phone plays, laid out as the system's Now Playing menu: the app and the track on one
/// line, the three controls centred under it. No progress bar: PROTOCOL §6.10.
struct NowPlaying: View {
    let media: AppState.Media
    let deviceID: String

    @Environment(\.colorScheme) private var colorScheme

    /// Decoded once per cover: the body runs on every play and pause.
    private var cover: NSImage? { media.art.flatMap(Self.decoded) }

    private static let cache = NSCache<NSData, NSImage>()
    private static func decoded(_ data: Data) -> NSImage? {
        if let image = cache.object(forKey: data as NSData) { return image }
        guard let image = NSImage(data: data) else { return nil }
        cache.setObject(image, forKey: data as NSData)
        return image
    }

    var body: some View {
        if let cover {
            // As Music's Now Playing: the cover, and behind everything the same cover blurred and
            // saturated into a colour field, darkened so white text and controls read on any art.
            content(cover)
                .padding(Theme.Space.small + 2)
                .frame(maxWidth: .infinity, minHeight: Theme.Module.tall, maxHeight: Theme.Module.tall)
                .environment(\.colorScheme, .dark)
                .background {
                    // Filled into the card's own frame: a bare scaledToFill image grows past it.
                    // Drawn into a canvas of the card's own size: a filled Image is laid out past
                    // its frame, and there it took the clicks of every button above the card.
                    Canvas { context, size in
                        let side = max(size.width / cover.size.width, size.height / cover.size.height)
                        let w = cover.size.width * side, h = cover.size.height * side
                        context.draw(Image(nsImage: cover),
                                     in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2,
                                                width: w, height: h))
                    }
                    .blur(radius: 36, opaque: true)
                    .saturation(1.6)
                    .id(media.art)
                    .transition(.opacity)
                        .overlay(LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0.4)],
                                                startPoint: .top, endPoint: .bottom))
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.module, style: .continuous))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .animation(.easeInOut(duration: 0.5), value: media.art)
        } else {
            content(nil)
                .frame(maxWidth: .infinity, minHeight: Theme.Module.tall, maxHeight: Theme.Module.tall)
        }
    }

    private static let artSize: CGFloat = 64

    private func content(_ cover: NSImage?) -> some View {
        // As Control Center's Now Playing: the cover and the track on top, the controls under
        // them across the card, centred, with the player's own buttons at either end.
        VStack(spacing: Theme.Space.small) {
            HStack(spacing: Theme.Space.medium) {
                Group {
                    if let cover {
                        Image(nsImage: cover)
                            .resizable()
                            .scaledToFill()
                            .id(media.art)
                            .transition(.opacity)
                    } else {
                        AppIcon(pkg: media.pkg, fallback: media.app, size: Self.artSize * 0.6)
                            .frame(width: Self.artSize, height: Self.artSize)
                            .background(.primary.opacity(0.06))
                    }
                }
                .frame(width: Self.artSize, height: Self.artSize)
                // Concentric with the card: its radius less the inset the cover sits at.
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.module - 10, style: .continuous))
                .allowsHitTesting(false)
                .shadow(color: .black.opacity(cover == nil ? 0 : 0.3), radius: 6, y: 2)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(media.title)
                        .font(Theme.Font.heading)
                        .lineLimit(1)
                    Text(byline)
                        .font(Theme.Font.label)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 0) {
                customSlot(media.actions.first)
                Spacer(minLength: 0)
                HStack(spacing: Theme.Space.large) {
                    control("backward.fill", String(localized: "Previous"), "previous", size: 17)
                    control(media.playing ? "pause.fill" : "play.fill",
                            media.playing ? String(localized: "Pause") : String(localized: "Play"),
                            media.playing ? "pause" : "play", size: 24)
                    control("forward.fill", String(localized: "Next"), "next", size: 17)
                }
                Spacer(minLength: 0)
                customSlot(media.actions.dropFirst().first)
            }
        }
    }

    /// One of the player's buttons, or the same room left empty so play stays in the middle.
    @ViewBuilder
    private func customSlot(_ action: AppState.Media.Action?) -> some View {
        if let action {
            Button {
                let deviceID = deviceID
                Task { await Server.shared.send(["t": "media_control", "cmd": "custom", "action": action.id], to: deviceID) }
            } label: {
                Group {
                    if let image = action.icon.flatMap(Self.template) {
                        Image(nsImage: image).resizable().scaledToFit().frame(width: 18, height: 18)
                    } else {
                        Image(systemName: "ellipsis").font(.system(size: 15, weight: .medium))
                    }
                }
                .foregroundStyle(.secondary)
                .frame(width: Self.controlSize, height: Self.controlSize)
                .contentShape(Circle())
                .hoverCircle()
                .id(action.icon)
                .transition(.opacity)
            }
            .buttonStyle(PressDown())
            .help(action.name)
            .accessibilityLabel(action.name)
        } else {
            Color.clear.frame(width: Self.controlSize, height: Self.controlSize)
        }
    }

    private static let controlSize: CGFloat = 34

    /// The player's PNG as a template, so it takes the card's colour as the system glyphs do.
    private static func template(_ data: Data) -> NSImage? {
        guard let image = decoded(data) else { return nil }
        image.isTemplate = true
        return image
    }

    /// Players pad the artist field ("SELIN • Recommended for you"); the part before the first
    /// bullet is the artist, the app when there is none.
    private var byline: String {
        let artist = (media.artist.components(separatedBy: " • ").first ?? "")
            .trimmingCharacters(in: .whitespaces)
        return artist.isEmpty ? media.app : artist
    }

    private func control(_ symbol: String, _ label: String, _ cmd: String, size: CGFloat) -> some View {
        Button {
            let deviceID = deviceID
            Task { await Server.shared.send(["t": "media_control", "cmd": cmd], to: deviceID) }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: Self.controlSize, height: Self.controlSize)
                .contentShape(Circle())
                .hoverCircle()
        }
        .buttonStyle(PressDown())
        .help(label)
        .accessibilityLabel(label)
    }
}

/// The phone's volume and, at the trailing end, its ringer: one row, as the Sound menu's slider.
struct SoundRow: View {
    let deviceID: String
    let system: AppState.PhoneSystem

    var body: some View {
        HStack(spacing: Theme.Space.small) {
            PhoneControls(deviceID: deviceID, system: system)
            GlassMenuButton(symbol: ringerSymbol, label: String(localized: "Ringer")) {
                PhoneControls.ringerItems(deviceID: deviceID, system: system)
            }
        }
    }

    private var ringerSymbol: String {
        switch system.ringer {
        case "vibrate": return "iphone.radiowaves.left.and.right"
        case "silent": return "bell.slash"
        default: return "bell"
        }
    }
}

/// Control Center's Sound module: titled, on a glass module of its own. The chevron opens the
/// phone's other volumes under the media slider, as Android's own Sound settings list them.
struct SoundModule: View {
    let deviceID: String
    let system: AppState.PhoneSystem
    @EnvironmentObject private var state: AppState
    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var others: [String] { ["ring", "notification", "alarm"].filter { system.streams[$0] != nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button(action: toggle) {
                HStack {
                    Text("Sound").font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Sound")
            .accessibilityValue(expanded ? String(localized: "Expanded") : String(localized: "Collapsed"))
            PhoneControls(deviceID: deviceID, system: system)
            if expanded { page.transition(.opacity.combined(with: .move(edge: .top))) }
        }
        .padding(.horizontal, Theme.Module.inset)
        .padding(.vertical, expanded ? 12 : 0)
        .frame(maxWidth: .infinity, minHeight: Theme.Module.height, maxHeight: expanded ? nil : Theme.Module.height)
        // Its own height, not the one the panel proposes: the panel's window is still the closed
        // height when the module opens, and the sliders were cut off inside it.
        .fixedSize(horizontal: false, vertical: true)
        .glassSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.wideModule, style: .continuous))
    }

    /// Laid out as Control Center's own opened Sound and Display modules: sections parted by
    /// hairlines, the modes as round toggles with their state under the name, Settings at the foot.
    private var page: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !others.isEmpty {
                Divider()
                ForEach(others, id: \.self) { stream in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: PhoneControls.title(stream))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                        PhoneControls(deviceID: deviceID, system: system, stream: stream)
                    }
                }
            }
            Divider()
            HStack(alignment: .top) {
                ForEach(PhoneControls.modes, id: \.mode) { option in
                    RingerToggle(symbol: option.symbol, title: String(localized: option.label),
                                 on: system.ringer == option.mode) {
                        PhoneControls.send("ringer", mode: option.mode, to: deviceID)
                    }
                    .frame(maxWidth: .infinity)
                    // Android refuses a silent ringer without Do Not Disturb access.
                    .disabled(option.mode == "silent" && !system.canSilence && system.ringer != "silent")
                }
            }
            Divider()
            Button { state.showMainWindow(.phone) } label: {
                Text("Sound Settings…")
                    .font(Theme.Font.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 6)
    }

    private func toggle() {
        withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.1)) { expanded.toggle() }
    }
}

/// One of Display's round toggles (Dark Mode, Night Shift): white plate when on, the name under
/// it and its state under that.
private struct RingerToggle: View {
    let symbol: String
    let title: String
    let on: Bool
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(on ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary))
                    .frame(width: Theme.Module.circle, height: Theme.Module.circle)
                    .background(Circle().fill(on ? AnyShapeStyle(.white)
                                              : AnyShapeStyle(colorScheme == .dark ? .white.opacity(0.28) : .black.opacity(0.08))))
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(on ? String(localized: "On") : String(localized: "Off"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressDown())
        .opacity(enabled ? 1 : 0.45)
        .accessibilityLabel(title)
        .accessibilityValue(on ? String(localized: "On") : String(localized: "Off"))
    }
}

/// Reports its content's size rounded up to whole points. The panel's window follows its content's
/// height, and a fractional one sent AppKit into a constraint loop that aborts the app.
struct WholePoints: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(proposal) ?? .zero
        return CGSize(width: size.width.rounded(.up), height: size.height.rounded(.up))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

/// The bare glyph buttons of the track card: they sink a little while pressed, as the system's
/// Now Playing controls do, and spring back.
struct PressDown: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(reduceMotion ? nil : .spring(duration: 0.25, bounce: 0.3), value: configuration.isPressed)
    }
}
