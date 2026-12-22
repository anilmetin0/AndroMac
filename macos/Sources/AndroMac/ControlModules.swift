// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AppKit
import Accelerate
import AndroMacKit
import SwiftUI

// The phone's controls, plain as the system's own menu bar menus: rows on the panel's material,
// a fill only on round buttons, a highlight only under the pointer.

struct ActionCircle: View {
    let symbol: String
    let help: String
    var active = false
    let action: () -> Void

    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(active ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .frame(width: Theme.Module.circle, height: Theme.Module.circle)
                .background(Circle().fill(active ? Color.white : Color.primary.opacity(0.09)))
                .contentShape(Circle())
                .hoverCircle()
        }
        .buttonStyle(PressDown())
        .opacity(enabled ? 1 : 0.45)
        .help(help)
        .accessibilityLabel(help)
        .accessibilityAddTraits(active ? .isSelected : [])
        .frame(maxWidth: .infinity)
    }
}

/// What the phone plays, laid out as the system's Now Playing menu: the app and the track on one
/// line, where the track is, the three controls centred under it. Behind them the cover's own
/// colours, as in Music.
struct NowPlaying: View {
    let media: AppState.Media
    let deviceID: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Decoded once per cover: the body runs on every play and pause.
    private var cover: NSImage? { media.art.flatMap(Self.decoded) }

    private static let cache: NSCache<NSData, NSImage> = {
        let cache = NSCache<NSData, NSImage>()
        cache.totalCostLimit = 8 * 1024 * 1024
        return cache
    }()
    private static func decoded(_ data: Data) -> NSImage? {
        if let image = cache.object(forKey: data as NSData) { return image }
        guard let image = NSImage(data: data) else { return nil }
        cache.setObject(image, forKey: data as NSData, cost: image.bitmapCost + data.count)
        return image
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous)
        if let cover, let art = media.art, let backdrop = CoverBackdrop.image(of: cover, key: art) {
            content(cover)
                .padding(Theme.Space.small)
                .background {
                    Image(nsImage: backdrop).resizable().interpolation(.high)
                        .id(art)
                        .transition(.opacity)
                        .accessibilityHidden(true)
                }
                .clipShape(shape)
                .foregroundStyle(.white)
                .environment(\.colorScheme, .dark)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: art)
        } else {
            content(cover)
                .padding(Theme.Space.small)
                .contentSurface(in: shape)
        }
    }

    private static let artSize: CGFloat = 40

    private func content(_ cover: NSImage?) -> some View {
        // As Control Center's Now Playing: the cover and the track on top, the controls under
        // them across the card, centred, with the player's own buttons at either end.
        VStack(spacing: Theme.Space.tight) {
            HStack(spacing: Theme.Space.small) {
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
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.large - Theme.Space.small, style: .continuous))
                // The cover steps back while the music is paused, as in Music.
                .scaleEffect(media.playing ? 1 : 0.86)
                .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.3), value: media.playing)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(media.title)
                        .font(Theme.Font.heading)
                        .lineLimit(1)
                    Text(byline)
                        .font(Theme.Font.label)
                        .foregroundStyle(Theme.detail)
                        .lineLimit(1)
                }
                .contentTransition(.opacity)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: media.title)
                Spacer(minLength: 0)
            }

            if let progress = media.progress {
                TrackProgress(progress: progress, playing: media.playing) { position in
                    let deviceID = deviceID
                    let ms = Int64(position * 1000)
                    Task { await Server.shared.send(["t": "media_control", "cmd": "seek", "position": ms], to: deviceID) }
                }
                .id(media.title + media.artist)
            }

            HStack(spacing: 0) {
                customSlot(media.actions.first)
                Spacer(minLength: 0)
                HStack(spacing: Theme.Space.large) {
                    control("backward.fill", String(localized: "Previous"), "previous", size: 15)
                    control(media.playing ? "pause.fill" : "play.fill",
                            media.playing ? String(localized: "Pause") : String(localized: "Play"),
                            media.playing ? "pause" : "play", size: 20)
                    control("forward.fill", String(localized: "Next"), "next", size: 15)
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
                .foregroundStyle(Theme.detail)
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

    private static let controlSize: CGFloat = 32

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
        TrackButton(symbol: symbol, label: label, size: size, side: Self.controlSize, bounces: size < 20) {
            let deviceID = deviceID
            Task { await Server.shared.send(["t": "media_control", "cmd": cmd], to: deviceID) }
        }
    }
}

/// Play turns into pause; the two skips bounce, since nothing else about them changes on a click.
private struct TrackButton: View {
    let symbol: String
    let label: String
    let size: CGFloat
    let side: CGFloat
    let bounces: Bool
    let action: () -> Void

    @State private var clicks = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            if bounces, !reduceMotion { clicks += 1 }
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                .symbolEffect(.bounce, options: .speed(1.5), value: clicks)
                .frame(width: side, height: side)
                .contentShape(Circle())
                .hoverCircle()
        }
        .buttonStyle(PressDown())
        .help(label)
        .accessibilityLabel(label)
    }
}

/// The line of a track with the time on either side; dragging it seeks where the player allows.
/// As in Music it swells under the pointer and again while held, gives a little past its ends,
/// and glides to where it was clicked.
private struct TrackProgress: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let progress: AppState.Media.Progress
    let playing: Bool
    let seek: (TimeInterval) -> Void

    /// Where the user put it: while held, and after that until the phone answers.
    @State private var dragged: TimeInterval?
    @State private var held = false
    @State private var hovered = false
    @State private var stretch: CGFloat = 0

    private var thickness: CGFloat { held ? 9 : hovered ? 6 : 4 }

    var body: some View {
        // Counts here, once a second, and only while it is on screen and playing.
        TimelineView(.animation(minimumInterval: 1, paused: !playing || dragged != nil)) { context in
            let position = dragged ?? progress.position(playing: playing, now: context.date)
            VStack(spacing: 3) {
                GeometryReader { box in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.primary.opacity(held ? 0.32 : 0.22))
                        Rectangle().fill(.primary.opacity(held ? 1 : 0.85))
                            .frame(width: box.size.width * position / progress.duration)
                    }
                    .clipShape(Capsule())
                    .frame(height: thickness)
                    .scaleEffect(x: held ? 1.02 : 1)
                    .scaleEffect(x: 1 + abs(stretch) / max(box.size.width, 1), y: 1 - abs(stretch) / 20,
                                 anchor: stretch < 0 ? .trailing : .leading)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onHover { hovered = $0 && progress.seekable }
                    .gesture(drag(width: box.size.width), including: progress.seekable ? .all : .none)
                }
                .frame(height: 12)
                HStack {
                    Text(Self.clock(position))
                    Spacer()
                    Text("-" + Self.clock(progress.duration.rounded(.down) - position.rounded(.down)))
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(held ? Color.primary : Theme.detail)
                .contentTransition(.identity)
            }
            // The click that starts a hold moves the line too, so it glides there; the drag after
            // it changes neither value and stays under the pointer.
            .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: held)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: hovered)
            .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: progress)
            .accessibilityElement()
            .accessibilityLabel("Track position")
            .accessibilityValue(Text(verbatim: "\(Self.clock(position)) / \(Self.clock(progress.duration))"))
            .accessibilityAdjustableAction { direction in
                guard progress.seekable else { return }
                seek(min(max(position + (direction == .increment ? 10 : -10), 0), progress.duration))
            }
        }
        .sensoryFeedback(.alignment, trigger: stretch != 0) { _, past in past }
        .onChange(of: progress) { if !held { dragged = nil } }
    }

    private func drag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged {
                let scrub = Scrub(x: $0.location.x, width: width)
                held = true
                dragged = scrub.fraction * progress.duration
                stretch = reduceMotion ? 0 : scrub.stretch
            }
            .onEnded { _ in
                held = false
                stretch = 0
                guard let target = dragged else { return }
                seek(target)
                // Stays where it was let go until the phone answers; a player that ignored it wins.
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    if dragged == target, !held { dragged = nil }
                }
            }
    }

    private static func clock(_ seconds: TimeInterval) -> String {
        let s = Int(seconds)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// The cover melted into a few soft patches of its colours. Drawn once per track, so it costs
/// nothing while it is shown, and dark enough that white text on it always reads.
@MainActor
private enum CoverBackdrop {
    private static var last: (key: Data, image: NSImage)?
    private static let patches = 5
    /// Relative luminance under which the card's grey text keeps 4.5:1.
    private static let brightest = 0.11

    static func image(of cover: NSImage, key: Data) -> NSImage? {
        if let last, last.key == key { return last.image }
        guard let source = cover.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let small = context(patches), let large = context(96) else { return nil }
        small.interpolationQuality = .high
        small.draw(source, in: CGRect(x: 0, y: 0, width: patches, height: patches))
        guard let pixels = small.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        for y in 0..<patches {
            for x in 0..<patches { darken(pixels + y * small.bytesPerRow + x * 4) }
        }
        guard let mosaic = small.makeImage() else { return nil }
        large.interpolationQuality = .high
        // Past the edges, so they do not fade towards black.
        large.draw(mosaic, in: CGRect(x: -8, y: -8, width: 112, height: 112))
        guard let result = blurred(large) else { return nil }
        let image = NSImage(cgImage: result, size: NSSize(width: 96, height: 96))
        last = (key, image)
        return image
    }

    private static func context(_ side: Int) -> CGContext? {
        CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    }

    /// Scaling alone leaves the patches' edges in; this melts them.
    private static func blurred(_ context: CGContext) -> CGImage? {
        guard let out = Self.context(context.width) else { return nil }
        var from = vImage_Buffer(data: context.data, height: 96, width: 96, rowBytes: context.bytesPerRow)
        var to = vImage_Buffer(data: out.data, height: 96, width: 96, rowBytes: out.bytesPerRow)
        guard vImageTentConvolve_ARGB8888(&from, &to, nil, 0, 0, 41, 41, nil, vImage_Flags(kvImageEdgeExtend)) == kvImageNoError
        else { return nil }
        return out.makeImage()
    }

    private static func darken(_ pixel: UnsafeMutablePointer<UInt8>) {
        let rgb = (0..<3).map { Double(pixel[$0]) / 255 }
        let linear = rgb.map { pow($0, 2.2) }
        let luminance = 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        guard luminance > brightest else { return }
        let factor = pow(brightest / luminance, 1 / 2.2)
        for i in 0..<3 { pixel[i] = UInt8(rgb[i] * factor * 255) }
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
        case "vibrate": return "bell.and.waves.left.and.right"
        case "silent": return "bell.slash"
        default: return "bell"
        }
    }
}

/// Control Center's Sound module: on the panel material. The chevron opens the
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
                    Text("Sound").font(Theme.Font.heading)
                    Spacer()
                    // The same chevron in the same column as the Clipboard and Notifications titles.
                    Image(systemName: "chevron.right")
                        .font(Theme.Font.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                        .frame(width: Theme.Size.capsule, height: Theme.Size.capsule)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Sound")
            .accessibilityValue(expanded ? String(localized: "Expanded") : String(localized: "Collapsed"))
            PhoneControls(deviceID: deviceID, system: system)
            if expanded { page.transition(.opacity) }
        }
        // Its own height, not the one the panel proposes: the panel's window is still the closed
        // height when the module opens, and the sliders were cut off inside it.
        .fixedSize(horizontal: false, vertical: true)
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
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { expanded.toggle() }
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
                    .foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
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
    let maxHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(.unspecified) ?? .zero
        return CGSize(width: size.width.rounded(.up), height: min(size.height.rounded(.up), maxHeight.rounded(.down)))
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
            // A macOS press darkens, it does not shrink.
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
    }
}
