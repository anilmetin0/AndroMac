// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import SwiftUI

/// The phone and the Mac, with what goes between them: it leaves the phone and turns up on the Mac's screen as
/// it does there, and something that goes both ways comes back. The phone's screen and the pointer are on both
/// at the same time. Once, then it stands still.
struct FeatureArt: View {
    enum Way { case toMac, both }
    /// What becomes of it on the Mac: something to paste or save, a notification, a Live Activity, a call, an
    /// app's window, the pointer.
    enum Scene { case thing, banner, live, call, window, pointer }

    let symbol: String
    let tint: Color
    var scene = Scene.thing
    var way = Way.toMac
    @State private var trip = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Picture(symbol: symbol, tint: tint, scene: scene, both: way == .both, trip: DemoMode.isOn || reduceMotion ? 1 : trip)
            .onAppear { withAnimation(.linear(duration: Self.duration(scene, way))) { trip = 1 } }
            .accessibilityHidden(true)
    }

    static func duration(_ scene: Scene, _ way: Way) -> Double {
        switch scene {
        case .window, .pointer, .live: 2.6
        default: way == .both ? 2 : 1.7
        }
    }

    private struct Picture: View, @MainActor Animatable {
        let symbol: String
        let tint: Color
        let scene: Scene
        let both: Bool
        var trip: Double

        var animatableData: Double {
            get { trip }
            set { trip = newValue }
        }

        private func span(_ from: Double, _ to: Double) -> Double { min(max((trip - from) / (to - from), 0), 1) }
        private func ease(_ part: Double) -> Double { part * part * (3 - 2 * part) }
        private func mix(_ from: Double, _ to: Double, _ part: Double) -> Double { from + (to - from) * part }

        var body: some View {
            // Smaller where there is less room: at a fixed width it pushed the settings beside a list out of their column.
            Canvas { context, size in
                var context = context
                context.scaleBy(x: size.width / 249.6, y: size.width / 249.6)
                draw(context)
            }
            .aspectRatio(312 / 105, contentMode: .fit)
            .frame(maxWidth: 312)
            .fixedSize(horizontal: false, vertical: true)
        }

        private func draw(_ context: GraphicsContext) {
            // The way there ends at .42 or .55; what comes back leaves a little later.
            let there = both ? 0.42 : 0.55
            let here = span(there, there + 0.16), then = ease(span(there + 0.16, there + 0.4))
            func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double, _ fill: some ShapeStyle, _ alpha: Double = 1) {
                var context = context
                context.opacity = alpha
                context.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r, style: .continuous), with: .style(fill))
            }
            func dot(_ x: Double, _ y: Double, _ r: Double, _ fill: some ShapeStyle, _ alpha: Double) { box(x - r, y - r, 2 * r, 2 * r, r, fill, alpha) }
            func icon(_ x: Double, _ y: Double, _ side: Double, _ fill: some ShapeStyle, _ alpha: Double = 1) {
                var context = context
                context.opacity = min(alpha, 1)
                var image = context.resolve(Image(systemName: symbol))
                image.shading = .style(fill)
                let scale = side / max(image.size.width, image.size.height)
                let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                context.draw(image, in: CGRect(x: x - size.width / 2, y: y - size.height / 2, width: size.width, height: size.height))
            }
            func device(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) {
                let shape = Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r, style: .continuous)
                context.fill(shape, with: .style(.quaternary))
                context.stroke(shape, with: .style(.secondary), lineWidth: 2)
            }
            device(5, 5, 40, 74, 10)
            device(140, 5, 98, 62, 8)
            box(131, 75, 116, 4, 2, .secondary)
            // The way between them, with a head where it leads.
            var line = Path()
            line.move(to: CGPoint(x: 59, y: 42)); line.addLine(to: CGPoint(x: 123, y: 42))
            for side in [-5.0, 5] {
                line.move(to: CGPoint(x: 123, y: 42)); line.addLine(to: CGPoint(x: 118, y: 42 + side))
                if both || scene == .window { line.move(to: CGPoint(x: 59, y: 42)); line.addLine(to: CGPoint(x: 64, y: 42 + side)) }
            }
            context.stroke(line, with: .style(.tertiary), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            // A timer runs on through the picture, the same on both.
            let left = "4:5\(9 - Int(trip * 2.99))"
            func words(_ text: String, _ x: Double, _ y: Double, _ size: Double, _ fill: Color, _ alpha: Double = 1) {
                var context = context
                context.opacity = alpha
                context.draw(Text(verbatim: text).font(.system(size: size, weight: .medium).monospacedDigit()).foregroundStyle(fill), at: CGPoint(x: x, y: y))
            }
            func arrow(_ x: Double, _ y: Double, _ alpha: Double) {
                var path = Path()
                path.move(to: CGPoint(x: x, y: y))
                for (dx, dy) in [(0.0, 15.0), (4, 11.5), (9.5, 11)] { path.addLine(to: CGPoint(x: x + dx, y: y + dy)) }
                path.closeSubpath()
                var context = context
                context.opacity = alpha
                context.fill(path, with: .color(.black))
                context.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: 1.2, lineJoin: .round))
            }
            /// A phone's screen, 40 by 74: its apps, and the middle one opened over them.
            func screen(_ x: Double, _ y: Double, _ s: Double, _ opened: Double, _ click: Double, _ alpha: Double) {
                func part(_ px: Double, _ py: Double, _ w: Double, _ h: Double, _ r: Double, _ fill: Color, _ a: Double) {
                    box(x + px * s, y + py * s, w * s, h * s, r * s, fill, a * alpha)
                }
                let apps: [Color] = [.green, .orange, .red, .purple, .blue, .pink, .yellow, .teal, .indigo]
                for (index, app) in apps.enumerated() { part(5.5 + 10 * Double(index % 3), 14 + 11 * Double(index / 3), 9, 9, 2.5, app, 1) }
                part(mix(15.5, 2, opened), mix(25, 2, opened), mix(9, 36, opened), mix(9, 70, opened), mix(2.5, 8, opened), .blue, opened > 0 ? 1 : 0)
                for (row, width) in [22.0, 26, 16].enumerated() { part(7, 16 + 7 * Double(row), width, 3, 1.5, .white, opened) }
                if click > 0, click < 1 {
                    let r = mix(3, 11, click)
                    part(20 - r, 29.5 - r, 2 * r, 2 * r, r, .white, 0.6 * (1 - click))
                }
            }
            switch scene {
            case .live: icon(25, 32, 18, tint); words(left, 25, 52, 10, .orange)
            case .window, .pointer: break
            default: icon(25, 42, 18, tint)
            }

            let island = Color(white: 0.11)
            switch scene {
            // It lands with a small overshoot.
            case .thing: icon(189, 36, 24 * (0.6 + 0.4 * (here + 0.25 * sin(here * .pi))), tint, here)
            case .banner:
                let x = 16 * (1 - here)
                box(178 + x, 11, 54, 21, 6, Color(nsColor: .controlBackgroundColor), here)
                icon(188 + x, 21.5, 10, tint, here)
                box(198 + x, 16.5, 28, 3, 1.5, .primary, here)
                box(198 + x, 23, 20, 3, 1.5, .secondary, here)
            case .live:
                // First a capsule in the menu bar, then the card it opens to.
                let w = mix(33, 84, then), h = mix(9, 42, then)
                box(141, 6, 96, 10, 5, .tertiary)
                box(189 - w / 2, mix(6.5, 18, then), w, h, mix(4.5, 9, then), island, here)
                icon(mix(178, 157, then), mix(11, 29.5, then), mix(6, 12, then), tint, here)
                words(left, mix(191.5, 215, then), mix(11, 29.5, then), mix(6.5, 14, then), .orange, here)
                box(167, 25.5, 20, 3, 1.5, .white, then)
                box(167, 31.5, 13, 3, 1.5, .white, 0.5 * then)
                for x in [152.0, 190.5] { box(x, 43, 35.5, 11, 5.5, .white, 0.18 * then) }
            case .call:
                let y = -6 * (1 - here)
                box(149, 10 + y, 80, 24, 9, island, here)
                dot(161, 22 + y, 7, .green, here); icon(161, 22 + y, 8, .white, here)
                box(172, 17.5 + y, 22, 3, 1.5, .white, here); box(172, 24 + y, 14, 3, 1.5, .white, 0.5 * here)
                dot(205, 22 + y, 5.5, .red, then); dot(219, 22 + y, 5.5, .green, then)
            case .window:
                // The phone's own screen, in a window. A click there opens the app on both.
                let seen = ease(span(0.05, 0.25)), click = span(0.58, 0.72), app = ease(span(0.66, 0.86)), size = 0.74 * mix(0.7, 1, seen)
                screen(5, 5, 1, app, click, 1)
                box(189 - 21 * size, 36 - 38 * size, 42 * size, 76 * size, 10.5 * size, Color(nsColor: .controlBackgroundColor), seen)
                screen(189 - 20 * size, 36 - 37 * size, size, app, click, seen)
                let way = ease(span(0.25, 0.56))
                arrow(mix(226, 189, way), mix(54, 31, way), span(0.2, 0.3))
            case .pointer:
                // The finger on the phone and the pointer on the Mac make the same way.
                let along = ease(span(0.08, 0.9)), bend = sin(along * .pi)
                box(10, 14, 30, 50, 6, tint, 0.2)
                dot(mix(18, 32, along), mix(52, 27, along) - 5 * bend, 5, tint, 1)
                arrow(mix(160, 212, along), mix(48, 20, along) - 8 * bend, 1)
            }

            // The screen and the pointer are on both at once: nothing travels.
            guard scene != .window, scene != .pointer else { return }
            let back = both ? span(0.6, 0.97) : 0
            let part = back > 0 ? back : span(0.04, there)
            guard part > 0, part < 1 else { return }
            let along = back > 0 ? 1 - ease(part) : ease(part)
            let x = mix(25, 189, along), y = 42 - 6 * along - 16 * sin(part * .pi), seen = min(min(part, 1 - part) * 7, 1)
            box(x - 14, y - 14, 28, 28, 8, tint.gradient, seen)
            icon(x, y, 15, .white, seen)
        }
    }
}

/// One thing the app does, for `FeatureTour`.
struct Feature {
    let symbol: String
    let tint: Color
    let title: LocalizedStringKey
    let text: LocalizedStringKey
    var scene = FeatureArt.Scene.thing
    var way = FeatureArt.Way.toMac
}

/// What the app does, as the system's own welcome sheets list it, under a picture that plays each row once,
/// in turn, and again for the one that is clicked.
struct FeatureTour: View {
    let features: [Feature]
    @State private var at = 0
    /// Raised by a click, which ends the round and plays that row again.
    @State private var clicks = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Theme.Space.large) {
            FeatureArt(symbol: features[at].symbol, tint: features[at].tint, scene: features[at].scene, way: features[at].way).id("\(at) \(clicks)")
            VStack(spacing: Theme.Space.tight) {
                ForEach(features.indices, id: \.self) { index in row(index) }
            }
        }
        .task(id: clicks) {
            guard clicks == 0, !reduceMotion, !DemoMode.isOn else { return }
            while at < features.count - 1 {
                do { try await Task.sleep(for: .seconds(FeatureArt.duration(features[at].scene, features[at].way) + 0.8)) } catch { return }
                withAnimation(Theme.Motion.move) { at += 1 }
            }
        }
    }

    private func row(_ index: Int) -> some View {
        let feature = features[index]
        return Button {
            withAnimation(reduceMotion ? nil : Theme.Motion.move) { at = index; clicks += 1 }
        } label: {
            HStack(spacing: Theme.Space.medium) {
                AppIconSquare(systemImage: feature.symbol, tint: feature.tint, size: 36)
                VStack(alignment: .leading, spacing: Theme.Space.hair) {
                    Text(feature.title).font(Theme.Font.heading)
                    Text(feature.text).font(Theme.Font.body).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(Theme.Space.small)
            .background(.quaternary.opacity(index == at ? 0.6 : 0), in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}
