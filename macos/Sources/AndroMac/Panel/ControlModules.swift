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
    /// Under the button, as Contacts names its own.
    let name: String
    static let nameWidth: CGFloat = 72
    var active = false
    let action: () -> Void

    @Environment(\.isEnabled) private var enabled

    var body: some View {
        VStack(spacing: Theme.Space.tight) {
            RoundButton(symbol: symbol, on: active, action: action)
                .accessibilityLabel(help)
                .accessibilityAddTraits(active ? .isSelected : [])
            Text(name).font(Theme.Font.label).foregroundStyle(Theme.detail).lineLimit(1).minimumScaleFactor(0.85)
                .frame(width: Self.nameWidth)
                .contentShape(Rectangle())
                .onTapGesture { if enabled { action() } }
                .accessibilityHidden(true)
        }
        .opacity(enabled ? 1 : 0.45)
        .help(help)
    }
}

/// The panel's and the phone page's round button: the system's own Liquid Glass one on 26+, which
/// lights up under the press as Control Center's do. While it is on it is a plain plate, white in
/// the dark and the accent colour on white: prominent glass turns grey in a window behind others.
struct RoundButton: View {
    let symbol: String
    var on = false
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if #available(macOS 26.0, *), !on {
            // The style adds 4 points around its label.
            Button(action: action) { glyph(Theme.Module.circle - 8) }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
        } else {
            Button(action: action) {
                glyph(Theme.Module.circle)
                    .background(Circle().fill(!on ? Color.primary.opacity(0.09) : dark ? Color.white : Color.accentColor))
                    .contentShape(Circle())
                    .hoverCircle()
            }
            .buttonStyle(PressDown())
        }
    }

    private var dark: Bool { colorScheme == .dark }

    private func glyph(_ size: CGFloat) -> some View {
        Image(systemName: symbol)
            .font(.title3.weight(.semibold))
            .foregroundStyle(!on ? AnyShapeStyle(.primary) : AnyShapeStyle(dark ? Color.accentColor : .white))
            .frame(width: size, height: size)
    }
}

/// What the phone plays, laid out as the system's Now Playing menu: the app and the track on one
/// line, where the track is, the three controls centred under it. Behind them the cover's own
/// colours, as in Music.
struct NowPlaying: View {
    let media: AppState.Media
    let deviceID: String
    /// In the island the cover's colours are the whole lower part of it, not a card inside it.
    var island = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Decoded once per cover: the body runs on every play and pause.
    private var cover: NSImage? { media.art.flatMap(Self.decoded) }

    private static let cache: NSCache<NSData, NSImage> = {
        let cache = NSCache<NSData, NSImage>()
        cache.totalCostLimit = 8 * 1024 * 1024
        return cache
    }()
    static func decoded(_ data: Data) -> NSImage? {
        if let image = cache.object(forKey: data as NSData) { return image }
        guard let image = NSImage(data: data) else { return nil }
        cache.setObject(image, forKey: data as NSData, cost: image.bitmapCost + data.count)
        return image
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: island ? 0 : Theme.Radius.large, style: .continuous)
        let inset = island ? LiveCards.inset : Theme.cardInset
        if let cover, let art = media.art, let backdrop = CoverBackdrop.image(of: cover, key: art) {
            content(cover)
                .padding(inset)
                .background {
                    Image(nsImage: backdrop).resizable().interpolation(.high)
                        .id(art)
                        .transition(.opacity)
                        .accessibilityHidden(true)
                }
                .clipShape(shape)
                .foregroundStyle(.white)
                .environment(\.colorScheme, .dark)
                .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: art)
        } else if island {
            content(cover).padding(inset)
        } else {
            content(cover)
                .padding(inset)
                .contentSurface(in: shape)
        }
    }

    /// As tall as what stands beside it.
    private var artSize: CGFloat { media.progress == nil ? 70 : island ? 88 : 100 }

    private func content(_ cover: NSImage?) -> some View {
        // As the Mac's own Now Playing: the cover on the left, beside it the track, the controls and
        // the line. The player's own buttons stand at either end of the controls.
        HStack(spacing: Theme.Space.medium) {
            Group {
                if let cover {
                    Image(nsImage: cover)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .id(media.art)
                        .transition(.opacity)
                } else {
                    AppIcon(pkg: media.pkg, fallback: media.app, size: artSize * 0.6)
                        .frame(width: artSize, height: artSize)
                        .background(.primary.opacity(0.06))
                }
            }
            .frame(width: artSize, height: artSize)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
            // The cover steps back while the music is paused, as in Music.
            .scaleEffect(media.playing ? 1 : 0.9)
            .animation(reduceMotion ? nil : .bouncy(duration: 0.45), value: media.playing)
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            VStack(spacing: Theme.Space.tight) {
                VStack(alignment: .leading, spacing: Theme.Space.hair) {
                    Text(media.title)
                        .font(island ? Theme.Font.body : Theme.Font.heading)
                        .lineLimit(1)
                    Text(byline)
                        .font(Theme.Font.label)
                        .foregroundStyle(island ? LiveCards.detail : Theme.detail)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.opacity)
                .animation(reduceMotion ? nil : Theme.Motion.fade, value: media.title)

                HStack(spacing: 0) {
                    customSlot(media.actions.first).padding(.leading, -Self.glyphInset)
                    Spacer(minLength: 0)
                    control("backward.fill", String(localized: "Previous"), "previous", size: 15)
                    Spacer(minLength: 0)
                    control(media.playing ? "pause.fill" : "play.fill",
                            media.playing ? String(localized: "Pause") : String(localized: "Play"),
                            media.playing ? "pause" : "play", size: 20)
                    Spacer(minLength: 0)
                    control("forward.fill", String(localized: "Next"), "next", size: 15)
                    Spacer(minLength: 0)
                    customSlot(media.actions.dropFirst().first).padding(.trailing, -Self.glyphInset)
                }

                if let progress = media.progress {
                    TrackProgress(progress: progress, playing: media.playing) { position in
                        AppState.shared.seek(to: position, on: deviceID)
                    }
                    .id(media.title + media.artist)
                }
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
                        Image(nsImage: image).resizable().scaledToFit().frame(width: Self.glyph, height: Self.glyph)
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
    private static let glyph: CGFloat = 18
    /// The drawing, not the round button around it, lines up with the ends of the bar above.
    private static let glyphInset = (controlSize - glyph) / 2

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
            switch cmd {
            case "play", "pause": AppState.shared.setPlaying(cmd == "play", on: deviceID)
            default: AppState.shared.media(cmd, on: deviceID)
            }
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
private struct TrackProgress: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.onScreen) private var onScreen
    let progress: AppState.Media.Progress
    let playing: Bool
    let seek: (TimeInterval) -> Void

    /// Where the user put it: while held, and after that until the phone answers.
    @State private var dragged: TimeInterval?
    @State private var held = false

    var body: some View {
        // Its room is set by a text that stays the same: in the layout, the counting one had the whole
        // phone page measured again every second.
        VStack(spacing: Self.gap) {
            Color.clear.frame(height: GlideBar.height)
            Text(verbatim: "0:00").font(Self.font).hidden()
        }
        .overlay { line }
        .onChange(of: progress) { if !held { withAnimation(reduceMotion ? nil : Theme.Motion.move) { dragged = nil } } }
    }

    private static let gap: CGFloat = 3
    private static let font = Theme.Font.caption.monospacedDigit()

    private var line: some View {
        // Counts here, once a second, and only while it is on screen and playing.
        TimelineView(.animation(minimumInterval: 1, paused: !playing || dragged != nil || !onScreen)) { context in
            let position = dragged ?? progress.position(playing: playing, now: context.date)
            VStack(spacing: Self.gap) {
                GlideBar(fraction: position / progress.duration, enabled: progress.seekable, held: $held,
                         move: { dragged = $0 * progress.duration }, drop: drop)
                HStack {
                    Text(Self.clock(position))
                    Spacer()
                    Text("-" + Self.clock(progress.duration.rounded(.down) - position.rounded(.down)))
                }
                .font(Self.font)
                .foregroundStyle(held ? Color.primary : Theme.detail)
                .contentTransition(.identity)
            }
            // The click that starts a hold moves the line too, so it glides there; the drag after
            // it changes neither value and stays under the pointer.
            .animation(reduceMotion ? nil : Theme.Motion.move, value: held)
            .animation(reduceMotion ? nil : Theme.Motion.move, value: progress)
            .accessibilityElement()
            .accessibilityLabel("Track position")
            .accessibilityValue(Text(verbatim: "\(Self.clock(position)) / \(Self.clock(progress.duration))"))
            .accessibilityAdjustableAction { direction in
                guard progress.seekable else { return }
                seek(min(max(position + (direction == .increment ? 10 : -10), 0), progress.duration))
            }
        }
    }

    private func drop(_ fraction: Double) {
        let target = fraction * progress.duration
        dragged = target
        seek(target)
        // Stays where it was let go until the phone answers; a player that ignored it wins.
        Task {
            try? await Task.sleep(for: .seconds(2))
            if dragged == target, !held { withAnimation(reduceMotion ? nil : Theme.Motion.move) { dragged = nil } }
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

/// Control Center's Sound module, in the panel and on the phone's page: the media volume with the
/// ringer as its round button. The chevron opens the phone's other volumes under it, as Android's
/// own Sound settings list them.
struct SoundModule: View {
    let deviceID: String
    let system: AppState.PhoneSystem
    /// The phone's page is where "Sound Settings…" leads, so it has none.
    var inWindow = false
    @EnvironmentObject private var state: AppState
    /// ANDROMAC_DEMO_PANEL=sound starts it open, for the screenshots.
    @State private var expanded = DemoMode.isOn && ProcessInfo.processInfo.environment["ANDROMAC_DEMO_PANEL"] == "sound"
    @State private var pageHeight: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var others: [String] { ["ring", "notification", "alarm"].filter { system.streams[$0] != nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HoverReveal { hovered in
                Button(action: toggle) {
                    HStack(spacing: Theme.Space.small) {
                        SectionTitle("Sound")
                        // Centred over the round button below it; at the edge its plate stuck out past
                        // that button and touched it.
                        SectionChevron(open: expanded, lit: hovered)
                            .padding(.trailing, (IconButton.side - SectionChevron.glyph) / 2)
                    }
                    .frame(height: 20)
                    // Only the arrow lights up: a Control Center module's own title has no highlight.
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, Theme.Space.tight)
            .accessibilityLabel("Sound")
            .accessibilityValue(expanded ? String(localized: "Expanded") : String(localized: "Collapsed"))
            HStack(spacing: Theme.Space.small) {
                PhoneControls(deviceID: deviceID, system: system, inWindow: inWindow)
                GlassMenuButton(symbol: ringerSymbol, label: String(localized: "Ringer")) {
                    PhoneControls.ringerItems(deviceID: deviceID, system: system)
                }
                .glassSurface(in: Circle())
            }
            // Always there, uncovered as its height is stepped: the panel's window follows that, where
            // a page that comes and goes gave it the final height at once.
            page
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pageHeight = $0 }
                .modifier(AnimatedHeight(height: expanded ? pageHeight : 0))
                .opacity(expanded ? 1 : 0)
                .disabled(!expanded)
                .accessibilityHidden(!expanded)
        }
        // Its own height, not the one the panel proposes: the panel's window is still the closed
        // height when the module opens, and the sliders were cut off inside it.
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, Theme.cardInset)
        // The system's own Sound menu: the title's middle 20 points under the edge, the slider's 25
        // under that. The round button is taller than the slider, so its row needs no more below it.
        .padding(.top, Theme.Space.small)
        .padding(.bottom, Theme.Space.small)
        // Uncovered by the card as it grows, never drawn over the list that is still moving away.
        // Without its own geometry the growing clip blackened the slider's translucent track.
        .geometryGroup()
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
        .contentSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
        // Folded each time the panel opens, as its lists are.
        .onReceive(NotificationCenter.default.publisher(for: .resetPanelSwipe)) { _ in
            if !inWindow, !DemoMode.isOn { expanded = false }
        }
    }

    private var ringerSymbol: String {
        PhoneControls.modes.first { $0.mode == system.ringer }?.symbol ?? "bell.fill"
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
                            .font(Theme.Font.label)
                            .foregroundStyle(Theme.detail)
                        PhoneControls(deviceID: deviceID, system: system, stream: stream, inWindow: inWindow)
                    }
                }
            }
            Divider()
            HStack(alignment: .top) {
                ForEach(PhoneControls.modes, id: \.mode) { option in
                    RingerToggle(symbol: option.symbol, title: String(localized: option.label),
                                 on: system.ringer == option.mode) {
                        state.setRinger(option.mode, on: deviceID)
                    }
                    .frame(maxWidth: .infinity)
                    // Android refuses a silent ringer without Do Not Disturb access.
                    .disabled(option.mode == "silent" && !system.canSilence && system.ringer != "silent")
                    .help(option.mode == "silent" && !system.canSilence ? Text("Allow Do Not Disturb access on the phone to silence it") : Text(verbatim: ""))
                }
            }
            if !inWindow {
                Divider()
                Button { state.showMainWindow(.phone) } label: {
                    Text("Sound Settings…")
                        .font(Theme.Font.body)
                        .frame(maxWidth: .infinity, minHeight: Theme.Size.panelRow, alignment: .leading)
                        .contentShape(Rectangle())
                        .hoverHighlight()
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 6)
    }

    private func toggle() {
        withAnimation(reduceMotion ? nil : Theme.Motion.unfold) { expanded.toggle() }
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

    var body: some View {
        VStack(spacing: 4) {
            RoundButton(symbol: symbol, on: on, action: action)
                .accessibilityLabel(title)
                .accessibilityValue(on ? String(localized: "On") : String(localized: "Off"))
            VStack(spacing: 4) {
                Text(title).font(Theme.Font.label.weight(.semibold))
                Text(on ? String(localized: "On") : String(localized: "Off"))
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.detail)
            }
            .contentShape(Rectangle())
            .onTapGesture { if enabled { action() } }
            .accessibilityHidden(true)
        }
        .opacity(enabled ? 1 : 0.45)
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
            .animation(reduceMotion ? nil : Theme.Motion.hover, value: configuration.isPressed)
    }
}
