// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import SwiftUI

/// The phone and the Mac, with what goes between them: it leaves the phone and turns up on the Mac's screen as
/// it does there, and something that goes both ways comes back. Once, then it stands still.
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
            .onAppear { withAnimation(.linear(duration: Self.duration(way))) { trip = 1 } }
            .accessibilityHidden(true)
    }

    static func duration(_ way: Way) -> Double { way == .both ? 2 : 1.7 }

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
            Canvas { context, _ in draw(context) }.frame(width: 250, height: 84)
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
                if both { line.move(to: CGPoint(x: 59, y: 42)); line.addLine(to: CGPoint(x: 64, y: 42 + side)) }
            }
            context.stroke(line, with: .style(.tertiary), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            icon(25, 42, 18, tint)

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
                let w = mix(26, 80, then), h = mix(9, 32, then)
                box(189 - w / 2, 9, w, h, mix(4.5, 9, then), island, here)
                icon(mix(182, 161, then), mix(13.5, 21, then), mix(7, 12, then), tint, here)
                box(mix(187, 172, then), mix(12, 17, then), mix(11, 24, then), 3, 1.5, .white, here)
                box(172, 23, 16, 3, 1.5, .white, 0.5 * then)
                box(154, 33, 70, 3, 1.5, .white, 0.25 * then)
                box(154, 33, mix(3, 44, then), 3, 1.5, .white, then)
            case .call:
                let y = -6 * (1 - here)
                box(149, 10 + y, 80, 24, 9, island, here)
                dot(161, 22 + y, 7, .green, here); icon(161, 22 + y, 8, .white, here)
                box(172, 17.5 + y, 22, 3, 1.5, .white, here); box(172, 24 + y, 14, 3, 1.5, .white, 0.5 * here)
                dot(205, 22 + y, 5.5, .red, then); dot(219, 22 + y, 5.5, .green, then)
            case .window:
                let s = mix(0.6, 1, here)
                func at(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double, _ fill: some ShapeStyle, _ alpha: Double) {
                    box(189 + (x - 189) * s, 64 + (y - 64) * s, w * s, h * s, r * s, fill, alpha)
                }
                at(173, 13, 32, 48, 5, Color(nsColor: .controlBackgroundColor), here)
                icon(189, 64 - 36 * s, 13 * s, tint, here)
                for y in [41.0, 47, 53] { at(179, y, y == 53 ? 13 : 20, 3, 1.5, .secondary, here * 0.8) }
            case .pointer:
                let x = mix(161, 207, then), y = 44 - 20 * sin(then * .pi * 0.6)
                var arrow = Path()
                arrow.move(to: CGPoint(x: x, y: y))
                for (dx, dy) in [(0.0, 15.0), (4, 11.5), (9.5, 11)] { arrow.addLine(to: CGPoint(x: x + dx, y: y + dy)) }
                arrow.closeSubpath()
                var context = context
                context.opacity = here
                context.fill(arrow, with: .color(.black))
                context.stroke(arrow, with: .color(.white), style: StrokeStyle(lineWidth: 1.2, lineJoin: .round))
            }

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
                do { try await Task.sleep(for: .seconds(FeatureArt.duration(features[at].way) + 0.8)) } catch { return }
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
