import AppKit
import SwiftUI

// The phone's controls, plain as the system's own menu bar menus: rows on the panel's material,
// a fill only on round buttons, a highlight only under the pointer.

/// A one-tap action: a round button with its name under it, as Control Center labels a module.
/// A quiet fill at rest, the accent while on (mirroring).
struct ActionCircle: View {
    let symbol: String
    let title: String
    let help: String
    var active = false
    let action: () -> Void

    static let size: CGFloat = 40
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        VStack(spacing: Theme.Space.tight + 1) {
            circle
            Text(title)
                .font(Theme.Font.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                // The label is part of the control, as under Control Center's round buttons.
                .contentShape(Rectangle())
                .onTapGesture { if enabled { action() } }
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .opacity(enabled ? 1 : 0.4)
        .help(help)
    }

    private var glyph: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .medium))
            .contentTransition(.symbolEffect(.replace))
            .frame(width: Self.size - 12, height: Self.size - 12)
    }

    /// The system's own glass button: it bends and lights the panel behind it, and glows and
    /// swells under the pointer and the press, which a glass background under a plain button
    /// never did. Active, it is the prominent glass in the accent colour.
    @ViewBuilder private var circle: some View {
        if #available(macOS 26, *) {
            Group {
                if active {
                    Button(action: action) { glyph }.buttonStyle(.glassProminent)
                } else {
                    Button(action: action) { glyph.foregroundStyle(.primary) }.buttonStyle(.glass)
                }
            }
            .buttonBorderShape(.circle)
            .controlSize(.large)
            .accessibilityLabel(help)
        } else {
            Button(action: action) {
                glyph
                    .foregroundStyle(active ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                    .frame(width: Self.size, height: Self.size)
                    .glassSurface(in: Circle(), tint: active ? .accentColor : nil)
            }
            .buttonStyle(PressDown())
            .accessibilityLabel(help)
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
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .animation(.easeInOut(duration: 0.5), value: media.art)
        } else {
            content(nil)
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
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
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
