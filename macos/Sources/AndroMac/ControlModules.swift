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
    @State private var hovered = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            VStack(spacing: Theme.Space.tight + 1) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(active ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: Self.size, height: Self.size)
                    .background(Circle().fill(fill))
                Text(title)
                    .font(Theme.Font.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.12), value: hovered)
        .help(help)
        .accessibilityLabel(help)
    }

    private var fill: AnyShapeStyle {
        if active { return AnyShapeStyle(Color.accentColor) }
        return AnyShapeStyle(.primary.opacity(hovered && enabled ? 0.12 : 0.08))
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
            // With a cover, as Now Playing shows it: the art, and behind everything the same art
            // blurred into a backdrop, dimmed so the title and the controls stay legible.
            content(cover)
                .padding(Theme.Space.small + 2)
                .background {
                    // Filled into the card's own frame: a bare scaledToFill image grows past it.
                    Color.clear
                        .overlay {
                            Image(nsImage: cover)
                                .resizable()
                                .scaledToFill()
                                .blur(radius: 28, opaque: true)
                                .saturation(1.3)
                        }
                        .overlay(colorScheme == .dark ? Color.black.opacity(0.35) : Color.white.opacity(0.35))
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous))
                        .animation(.easeInOut(duration: 0.4), value: media.art)
                }
                .transition(.opacity)
        } else {
            content(nil)
        }
    }

    private func content(_ cover: NSImage?) -> some View {
        VStack(spacing: Theme.Space.small) {
            HStack(spacing: Theme.Space.small + 2) {
                if let cover {
                    Image(nsImage: cover)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                        // The player's icon on the cover's corner, as macOS badges a document.
                        .overlay(alignment: .bottomTrailing) {
                            AppIcon(pkg: media.pkg, fallback: media.app, size: 16).offset(x: 4, y: 4)
                        }
                        .accessibilityHidden(true)
                } else {
                    AppIcon(pkg: media.pkg, fallback: media.app, size: 36)
                }
                VStack(alignment: .leading, spacing: 1) {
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
            HStack(spacing: Theme.Space.xxlarge) {
                control("backward.fill", String(localized: "Previous"), "previous", size: 15)
                control(media.playing ? "pause.fill" : "play.fill",
                        media.playing ? String(localized: "Pause") : String(localized: "Play"),
                        media.playing ? "pause" : "play", size: 20)
                control("forward.fill", String(localized: "Next"), "next", size: 15)
            }
        }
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
                .frame(width: 34, height: 34)
                .contentShape(Circle())
                .hoverCircle()
        }
        .buttonStyle(.plain)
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
