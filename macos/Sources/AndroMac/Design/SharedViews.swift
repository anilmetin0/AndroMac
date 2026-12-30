// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import CoreImage.CIFilterBuiltins
import ImageIO
import SwiftUI

// MARK: - shared

/// A QR code, drawn from CoreImage — no dependency, nothing fetched.
///
/// Always dark-on-light, even in dark mode, and on its own light plate: an inverted QR is out of
/// spec and some phone cameras refuse it. `.interpolation(.none)` keeps the modules as hard squares
/// instead of blurring them, which is what makes a small code scannable at all.
struct QRCode: View {
    private let image: CGImage?
    private let size: CGFloat
    /// Drawn once per text and size: the page around it is built again for every report of the phone.
    @MainActor private static var drawn: [String: CGImage] = [:]

    /// `maxSize` is a ceiling, not a target. The code is drawn at the largest whole number of
    /// pixels per module that fits and then shown at exactly that size, so one module is always the
    /// same number of pixels as every other. Stretching to fill the ceiling instead would leave
    /// some modules a pixel wider than their neighbours, which is what makes a small QR fail to
    /// scan on a phone held at an angle.
    init(_ url: URL, maxSize: CGFloat = 116) { self.init(url.absoluteString, maxSize: maxSize) }

    init(_ text: String, maxSize: CGFloat = 116) {
        let key = "\(text)@\(maxSize)"
        if let hit = Self.drawn[key] {
            image = hit
            size = CGFloat(hit.width)
            return
        }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"          // 15% recovery: enough for a screen, keeps modules big
        if let output = filter.outputImage {
            let scale = max((maxSize / output.extent.width).rounded(.down), 1)
            let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            let rendered = CIContext().createCGImage(scaled, from: scaled.extent)
            Self.drawn[key] = rendered
            image = rendered
            size = rendered.map { CGFloat($0.width) } ?? maxSize
        } else {
            image = nil
            size = maxSize
        }
    }

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.none)
                    .frame(width: size, height: size)
            } else {
                // CoreImage does not fail here in practice; if it ever does, do not draw a hole.
                RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous)
                    .fill(Color.secondary.opacity(0.2))
                    .frame(width: size, height: size)
            }
        }
        .padding(Theme.Space.small)
        .background(.white, in: RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
    }
}

/// Empty state: it says what to do, not what is missing.
///
/// Laid over the list, which stays in place even when empty. A detail page with no scroll view
/// changes how the window lays out its toolbar on macOS 26+ (the sidebar moved by 28 pt whenever an
/// empty list opened), and swapping the list for another view while a confirmation sheet closes
/// threw AppKit's "too many Update Constraints passes" exception: the crash on Clear.
struct EmptyState: View {
    let symbol: String
    let message: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.tertiary)
            Text(message)
                .foregroundStyle(Theme.detail)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 320)
        }
        .allowsHitTesting(false)
    }
}

extension View {
    func emptyState(_ isEmpty: Bool, symbol: String, message: @autoclosure () -> String) -> some View {
        overlay { if isEmpty { EmptyState(symbol: symbol, message: message()) } }
    }
}

/// Text to select from inside a card that is itself one button: dragging selects, and a plain click goes
/// on to the card. SwiftUI's own selectable text keeps every click.
extension View {
    /// Escape, where no Cancel button carries it.
    func onEscape(_ action: @escaping () -> Void) -> some View {
        background { Button("", action: action).keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true) }
    }
}

struct SelectableText: NSViewRepresentable {
    let text: String
    let onClick: () -> Void

    func makeNSView(context: Context) -> Field {
        let view = Field(usingTextLayoutManager: false)
        view.isEditable = false
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = false
        view.linkTextAttributes = [.foregroundColor: NSColor.linkColor, .cursor: NSCursor.pointingHand]
        return view
    }

    func updateNSView(_ view: Field, context: Context) {
        view.onClick = onClick
        guard view.string != text else { return }
        let words = NSMutableAttributedString(string: text, attributes: [
            .font: NSFont.preferredFont(forTextStyle: .body), .foregroundColor: NSColor.labelColor])
        let linked = WebLink.linked(text)
        for run in linked.runs { if let url = run.link { words.addAttribute(.link, value: url, range: NSRange(run.range, in: linked)) } }
        view.textStorage?.setAttributedString(words)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView view: Field, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0, let box = view.textContainer, let layout = view.layoutManager else { return nil }
        box.size = CGSize(width: width, height: .greatestFiniteMagnitude)
        layout.ensureLayout(for: box)
        return CGSize(width: width, height: ceil(layout.usedRect(for: box).height))
    }

    final class Field: NSTextView {
        var onClick: () -> Void = {}
        private var opened = false

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            let selected = selectedRange().length > 0
            opened = false
            super.mouseDown(with: event)    // returns once the button is up
            if !selected, !opened, event.clickCount == 1, selectedRange().length == 0 { onClick() }
        }

        override func clicked(onLink link: Any, at charIndex: Int) {
            opened = true
            super.clicked(onLink: link, at: charIndex)
        }

        /// The card's menu, but for a link and for words that are selected.
        override func rightMouseDown(with event: NSEvent) {
            if selectedRange().length > 0 || link(under: event) != nil { super.rightMouseDown(with: event) } else { nextResponder?.rightMouseDown(with: event) }
        }

        override func menu(for event: NSEvent) -> NSMenu? {
            let menu = NSMenu()
            menu.autoenablesItems = false
            if let url = link(under: event) {
                for (title, symbol, action) in [(String(localized: "Open Link"), "arrow.up.right.square", #selector(openLink)),
                                                (String(localized: "Copy Link"), "link", #selector(copyLink))] {
                    let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
                    item.target = self
                    item.representedObject = url
                    item.showSymbol(symbol)
                }
            }
            if selectedRange().length > 0 {
                let item = menu.addItem(withTitle: String(localized: "Copy"), action: #selector(copy(_:)), keyEquivalent: "")
                item.target = self
                item.showSymbol("doc.on.doc")
            }
            return menu
        }

        private func link(under event: NSEvent) -> URL? {
            guard let layoutManager, let textContainer, let textStorage, textStorage.length > 0 else { return nil }
            let point = convert(event.locationInWindow, from: nil)
            let glyph = layoutManager.glyphIndex(for: point, in: textContainer)
            guard layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: textContainer).contains(point) else { return nil }
            return textStorage.attribute(.link, at: layoutManager.characterIndexForGlyph(at: glyph), effectiveRange: nil) as? URL
        }

        @objc private func openLink(_ item: NSMenuItem) { if let url = item.representedObject as? URL { NSWorkspace.shared.open(url) } }
        @objc private func copyLink(_ item: NSMenuItem) { if let url = item.representedObject as? URL { Task { await ClipboardWatcher.shared.restore(url.absoluteString) } } }

        /// The panel has no Edit menu of its own while another app is in front.
        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            guard window?.firstResponder === self, event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command else { return super.performKeyEquivalent(with: event) }
            switch event.charactersIgnoringModifiers {
            case "c": copy(nil)
            case "a": selectAll(nil)
            default: return super.performKeyEquivalent(with: event)
            }
            return true
        }
    }
}

/// Opens the web address a notification carries, in the default browser: one of the card's actions,
/// drawn as they are. The address is in the tooltip, so what opens is visible before the click.
/// A text whose web addresses open with a click. SwiftUI leaves the arrow or the text cursor over them, so
/// each gets the pointing hand and an underline under the pointer, as in Mail.
struct LinkedText: View {
    let text: String
    var linked = true

    var body: some View {
        if linked, #available(macOS 15, *) { HandedText(text: text) }
        else { Text(linked ? WebLink.linked(text) : AttributedString(text)) }
    }
}

@available(macOS 15, *)
private struct HandedText: View {
    let text: String
    @State private var hovered: URL?

    private struct Address: TextAttribute { let url: URL }

    var body: some View {
        let words = WebLink.linked(text)
        words.runs.reduce(Text(verbatim: "")) { out, run in
            let part = Text(AttributedString(words[run.range]))
            guard let url = run.link else { return Text("\(out)\(part)") }
            return Text("\(out)\(part.underline(hovered == url).customAttribute(Address(url: url)))")
        }
        .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
            GeometryReader { space in
                ForEach(Array(places(layouts, in: space).enumerated()), id: \.offset) { _, place in
                    Color.clear.contentShape(Rectangle())
                        .frame(width: place.frame.width, height: place.frame.height)
                        .pointerStyle(.link)
                        .onHover { hovered = $0 ? place.url : nil }
                        .onTapGesture { NSWorkspace.shared.open(place.url) }
                        .help(place.url.absoluteString)
                        .contextMenu { LinkItems(url: place.url) }
                        .offset(x: place.frame.minX, y: place.frame.minY)
                }
            }
            .accessibilityHidden(true)          // the text's own links are what VoiceOver opens
        }
    }

    private func places(_ layouts: Text.LayoutKey.Value, in space: GeometryProxy) -> [(url: URL, frame: CGRect)] {
        layouts.flatMap { layout in
            let origin = space[layout.origin]
            return layout.layout.flatMap { line in
                line.compactMap { run in
                    run[Address.self].map { ($0.url, run.typographicBounds.rect.offsetBy(dx: origin.x, dy: origin.y)) }
                }
            }
        }
    }
}

/// The notification's app in its own window, while the phone is on this network.
struct OpenAppButton: View {
    let entry: NotificationHistory.Entry
    @ObservedObject private var state = AppState.shared

    var body: some View {
#if !APPSTORE
        if let app = PhoneApp(pkg: entry.pkg, label: entry.app),
           let phone = state.devices.first(where: { $0.id == entry.peer }), !phone.remote {
            Button("Open in a Window") { PhoneApps.open(app, on: phone, fromMenu: true) }
                .cardAction()
                .help("Open \(entry.app) in a window")
        }
#endif
    }
}

/// What a right click offers for one web address. A copy stays on the Mac.
struct LinkItems: View {
    let url: URL

    var body: some View {
        Button("Open Link", systemImage: "arrow.up.right.square") { NSWorkspace.shared.open(url) }
        Button("Copy Link", systemImage: "link") { Task { await ClipboardWatcher.shared.restore(url.absoluteString) } }
    }
}

/// The same for every address in a text: with more than one, each under its own name.
struct TextLinks: View {
    let text: String

    var body: some View {
        let links = WebLink.all(in: text)
        if links.count == 1 { LinkItems(url: links[0]) } else {
            ForEach(links.prefix(8), id: \.self) { url in
                Menu { LinkItems(url: url) } label: { Label(Self.name(url), systemImage: "link") }
            }
        }
    }

    private static func name(_ url: URL) -> String {
        let name = url.absoluteString.replacing(#/^https?://(www\.)?/#, with: "")
        return name.count > 48 ? name.prefix(47) + "…" : name
    }
}

struct OpenLinkButton: View {
    let url: URL

    var body: some View {
        Button("Open link") { NSWorkspace.shared.open(url) }
            .cardAction()
            .help(url.absoluteString)
    }
}

/// "7 min. ago", redrawn once a minute, with the full date and time on hover.
///
/// `Text(date, style: .relative)` ticks every second ("7 min, 3 sec") and kept redrawing the panel;
/// a minute is as fine as this needs to be.
struct RelativeTime: View {
    let date: Date

    var body: some View {
        TimelineView(.everyMinute) { context in
            Text(Self.string(date, now: context.date))
        }
        .help(date.formatted(date: .abbreviated, time: .shortened))
    }

    private static let formatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.dateTimeStyle = .named
        f.unitsStyle = .short
        return f
    }()

    /// Under a minute reads "now": the view redraws once a minute, so "20 sec. ago" would stand still.
    static func string(_ date: Date, now: Date = Date()) -> String {
        formatter.localizedString(for: now.timeIntervalSince(date) < 60 ? now : date, relativeTo: now)
    }
}

/// The phone's own app icon, cut like a Mac app icon; an initial-letter badge when there is none.
struct AppIcon: View {
    let pkg: String
    let fallback: String
    var size: CGFloat = 20
    /// Redraws when the phone's icon arrives, instead of at the next unrelated change.
    @ObservedObject private var icons = IconCache.shared

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
    }

    var body: some View {
        if let image = DemoMode.icon(for: pkg) ?? icons.image(for: pkg) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
                .clipShape(shape)
        } else {
            shape
                .fill(Color.secondary.opacity(0.2))
                .frame(width: size, height: size)
                .overlay(
                    Text(fallback.prefix(1).uppercased())
                        .font(.system(size: size * 0.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                )
        }
    }
}

/// The picture a notification carried (a photo in a chat, a big picture), as a thumbnail.
///
/// The frame is fixed before anything loads, so the row never moves when the picture arrives. The
/// file is decoded off the main thread straight to the size it is drawn at, and kept in memory:
/// the panel redraws often and must not decode a photo each time.
struct NotificationPicture: View {
    let entry: NotificationHistory.Entry
    let size: CGFloat
    /// The whole picture at its own shape, up to `size` on its long side, instead of a filled square.
    var fit = false
    /// Filled into this shape instead of a square.
    var box: CGSize?

    @Environment(\.displayScale) private var scale
    @State private var image: CGImage?

    /// The picture alone, no plate behind it: an avatar the phone already cut round stays round,
    /// instead of sitting on a grey square.
    var body: some View {
        ZStack {
            // From memory in the first frame: the panel is rebuilt each time it opens.
            if let image = Self.cached(entry, pixels: size * scale) ?? image {
                if fit {
                    Image(decorative: image, scale: scale)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: size, maxHeight: size)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    Image(decorative: image, scale: scale)
                        .resizable()
                        .scaledToFill()
                }
            }
        }
        // The larger copy takes over at once. Dissolving, the small one stayed behind at its own size,
        // a second picture in the corner of the first.
        .contentTransition(.identity)
        .frame(width: fit ? nil : box?.width ?? size, height: fit ? nil : box?.height ?? size)
        .clipShape(RoundedRectangle(cornerRadius: fit ? 10 : min(size * 0.18, 12), style: .continuous))
        // A filled image reaches past its frame, and clipping does not shrink where it takes clicks.
        .allowsHitTesting(false)
        // A silent update can replace the picture without changing the notification ID.
        .task(id: "\(entry.image ?? "")@\(size)") {
            let loaded = await Self.load(entry, pixels: size * scale)
            if !Task.isCancelled { image = loaded }
        }
        .accessibilityHidden(true)
    }

    @MainActor private static let cache: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 8 * 1024 * 1024
        return cache
    }()

    /// How large the picture is drawn when opened, or nil for an avatar: too small to be worth it.
    /// Read from the file's header once per picture.
    @MainActor
    static func largeSize(_ entry: NotificationHistory.Entry, fitting room: CGSize) -> CGSize? {
        guard let name = entry.image else { return nil }
        let pixels: CGSize
        if let known = sizes[name] { pixels = known } else {
            if DemoMode.isOn {
                pixels = DemoMode.picture(named: name).map { CGSize(width: $0.width, height: $0.height) } ?? .zero
            } else {
                let source = NotificationHistory.shared.imageData(named: name).flatMap { CGImageSourceCreateWithData($0 as CFData, nil) }
                let info = source.flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) } as? [CFString: Any]
                pixels = CGSize(width: info?[kCGImagePropertyPixelWidth] as? Int ?? 0, height: info?[kCGImagePropertyPixelHeight] as? Int ?? 0)
            }
            if sizes.count > 500 { sizes.removeAll() }
            sizes[name] = pixels
        }
        guard max(pixels.width, pixels.height) > 200 else { return nil }
        let scale = min(room.width / pixels.width, room.height / pixels.height)
        return CGSize(width: (pixels.width * scale).rounded(), height: (pixels.height * scale).rounded())
    }
    @MainActor private static var sizes: [String: CGSize] = [:]

    private static func key(_ name: String, _ pixels: CGFloat) -> NSString { "\(name)@\(Int(pixels))" as NSString }

    @MainActor
    private static func cached(_ entry: NotificationHistory.Entry, pixels: CGFloat) -> CGImage? {
        entry.image.flatMap { cache.object(forKey: key($0, pixels)) }
    }

    /// Reads the newest thumbnails before the panel or the window is opened.
    @MainActor
    static func warm(_ entries: some Collection<NotificationHistory.Entry>) {
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        for entry in entries.prefix(12) where entry.image != nil {
            for size in [NotificationRow.pictureSize, Theme.Size.rowPicture] { Task { _ = await load(entry, pixels: size * scale) } }
        }
    }

    @MainActor
    private static func load(_ entry: NotificationHistory.Entry, pixels: CGFloat) async -> CGImage? {
        guard let name = entry.image else { return nil }
        let key = key(name, pixels)
        if let hit = cache.object(forKey: key) { return hit }
        let image: CGImage?
        if DemoMode.isOn {
            image = DemoMode.picture(named: name)
        } else {
            image = await Task.detached { [history = NotificationHistory.shared] in
                // Twice the edge: a fill crops to the shorter side.
                history.imageData(named: name).flatMap { thumbnail($0, maxPixels: pixels * 2) }
            }.value
        }
        if let image { cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height) }
        return image
    }

    private nonisolated static func thumbnail(_ data: Data, maxPixels: CGFloat) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
