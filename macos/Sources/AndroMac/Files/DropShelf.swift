// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

/// Dragging files onto the menu bar icon unfolds the paired phones under it, as the live island does;
/// dropping the files on one sends them there. A phone that is away gets them when it connects
/// (`FileTransfer`). The shelf lives for one drag, and after a drop until it has shown what came of it.
@MainActor
enum DropShelf {

    final class Model: ObservableObject {
        struct Phone: Identifiable, Equatable {
            let id: String
            let name: String
            let connected: Bool
        }
        enum Drop: Equatable { case waiting, sending(Int), done }

        @Published var phones: [Phone] = []
        @Published var target: String?
        @Published var open = false
        /// Where the files are held along the row, once they are over the shelf itself.
        @Published var pointer: CGFloat?
        /// How many files are held.
        @Published var count = 1
        /// Set once they were let go over [target].
        @Published var drop: Drop?
    }

    static let rowHeight: CGFloat = 60
    static let padding: CGFloat = 6
    static let width: CGFloat = 288
    /// Room in the window for the glass's shadow and for the spring to swing.
    static let margin: CGFloat = 28

    private static var panel: NSPanel?
    private static var watch: Timer?
    private static var following: Task<Void, Never>?
    private static var ticksAway = 0
    private static var model = Model()
    private static var still: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Phones a file can go to now or later: connected ones that take files, and paired ones away.
    static func phones() -> [Model.Phone] {
        let live = AppState.shared.devices
        return Store.shared.pairedDevices.compactMap { device in
            if let session = live.first(where: { $0.id == device.id }) {
                return session.caps.contains("file")
                    ? .init(id: device.id, name: AppState.displayName(session.name) ?? String(localized: "Phone"), connected: true) : nil
            }
            return .init(id: device.id, name: AppState.displayName(device.name) ?? String(localized: "Phone"), connected: false)
        }
    }

    static func height(_ phones: Int) -> CGFloat { CGFloat(phones) * rowHeight + padding * 2 }

    /// The phone the files would go to; felt in the trackpad as it changes.
    static func aim(at id: String?) {
        guard model.drop == nil, model.target != id else { return }
        model.target = id
        if id != nil { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
    }

    static func show(below button: NSView, count: Int) {
        if let panel {
            // Files dragged in while the last drop still shows its result start over.
            guard model.drop != nil else { return }
            following?.cancel()
            panel.orderOut(nil)
            self.panel = nil
        }
        guard let window = button.window else { return }
        let phones = phones()
        guard !phones.isEmpty else { return }
        model = Model()
        model.phones = phones
        model.count = max(count, 1)

        let height = height(phones.count)
        let icon = window.convertToScreen(button.convert(button.bounds, to: nil))
        var frame = NSRect(x: icon.midX - width / 2, y: icon.minY - Theme.Space.small - height, width: width, height: height)
        if let screen = window.screen?.visibleFrame {
            // Under the menu bar, not the icon: beside a camera housing the bar is taller than its icons.
            frame.origin.y = min(frame.minY, screen.maxY - Theme.Space.small - height)
            frame.origin.x = min(max(frame.minX, screen.minX + Theme.Space.tight), screen.maxX - width - Theme.Space.tight)
        }

        let panel = NSPanel(contentRect: frame.insetBy(dx: -margin, dy: -margin), styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false         // the glass has its own; the window's was a frame behind it
        panel.animationBehavior = .none
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        let view = ShelfDropView(rootView: ShelfView(model: model))
        view.sizingOptions = []
        view.safeAreaRegions = []
        panel.contentView = view
        view.layoutSubtreeIfNeeded()
        panel.orderFrontRegardless()
        self.panel = panel
        Task { [model] in
            // Drawn once closed: the first layout and the first step of the motion were one frame.
            try? await Task.sleep(for: .milliseconds(16))
            withAnimation(still ? nil : .snappy(duration: 0.34)) { model.open = true }
        }

        // The drag has no end event for a view it never entered: the button state tells when it is over.
        // One that only crossed the icon on its way elsewhere is not covered for longer than two ticks,
        // and one let go here has as long to arrive as a drop.
        let near = frame.union(icon).insetBy(dx: -40, dy: -40)
        ticksAway = 0
        watch = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { _ in
            MainActor.assumeIsolated {
                let held = NSEvent.pressedMouseButtons & 1 != 0
                ticksAway = held && near.contains(NSEvent.mouseLocation) ? 0 : ticksAway + 1
                if ticksAway > 2 { hide() }
            }
        }
    }

    static func hide() {
        watch?.invalidate()
        watch = nil
        following?.cancel()
        guard let panel else { return }
        self.panel = nil
        withAnimation(still ? nil : .smooth(duration: 0.24)) { model.open = false }
        Task {
            try? await Task.sleep(for: .milliseconds(still ? 0 : 280))
            panel.orderOut(nil)
        }
    }

    /// The files were let go over a phone: its row says what becomes of them, then the shelf folds away.
    static func dropped(on peer: String, sent: Bool) {
        guard panel != nil, sent, let phone = model.phones.first(where: { $0.id == peer }) else { return hide() }
        watch?.invalidate()
        watch = nil
        model.target = peer
        let before = FileTransfer.shared.delivered
        model.drop = phone.connected ? .sending(0) : .waiting
        following?.cancel()
        following = Task { [model] in
            var begun = false
            // A long one goes on in the panel; the shelf does not stay in the way for it.
            for _ in 0..<40 where phone.connected {
                try? await Task.sleep(for: .milliseconds(100))
                if Task.isCancelled { return }
                if let now = FileTransfer.shared.progress, now.outgoing, !now.waiting {
                    begun = true
                    if model.drop != .sending(now.percent) { model.drop = .sending(now.percent) }
                } else if begun || FileTransfer.shared.delivered > before {
                    guard FileTransfer.shared.delivered > before else { return hide() }
                    model.drop = .done
                    break
                }
            }
            try? await Task.sleep(for: .milliseconds(phone.connected && model.drop != .done ? 0 : 1300))
            if !Task.isCancelled { hide() }
        }
    }

    /// One drop target for the whole shelf: a SwiftUI `onDrop` per row would need the item
    /// providers' asynchronous loading, while the pasteboard is read here at once.
    final class ShelfDropView: NSHostingView<ShelfView> {
        required init(rootView: ShelfView) {
            super.init(rootView: rootView)
            registerForDraggedTypes(FileSending.dragTypes)
        }

        @MainActor required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        /// The nearest row: the shelf's own edge is no gap to miss.
        private func row(for sender: any NSDraggingInfo) -> Int? {
            let point = convert(sender.draggingLocation, from: nil), count = model.phones.count
            guard count > 0, model.drop == nil, bounds.insetBy(dx: margin / 2, dy: margin / 2).contains(point) else { return nil }
            let top = (isFlipped ? point.y : bounds.height - point.y) - margin - padding
            return min(max(Int((top / rowHeight).rounded(.down)), 0), count - 1)
        }

        override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

        override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
            let row = row(for: sender)
            DropShelf.aim(at: row.map { model.phones[$0].id })
            let x = (convert(sender.draggingLocation, from: nil).x - margin - padding).rounded()
            if row != nil, model.pointer != x { model.pointer = x }
            return row == nil ? [] : .copy
        }

        override func draggingExited(_ sender: (any NSDraggingInfo)?) { DropShelf.aim(at: nil) }

        /// What was held flies into the phone's picture instead of vanishing under the pointer.
        override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool {
            guard let row = row(for: sender) else { return false }
            let side: CGFloat = 22
            let top = margin + padding + (CGFloat(row) + 0.5) * rowHeight - side / 2
            let place = NSRect(x: margin + padding + ShelfView.inset + 9 - side / 2, y: isFlipped ? top : bounds.height - top - side, width: side, height: side)
            sender.animatesToDestination = !still
            sender.enumerateDraggingItems(options: [], for: self, classes: [NSPasteboardItem.self], searchOptions: [:]) { item, _, _ in
                item.draggingFrame = place
            }
            return true
        }

        override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
            guard let row = row(for: sender) else { hide(); return false }
            let peer = model.phones[row].id
            let sent = FileSending.receive(sender.draggingPasteboard, for: peer)
            DropShelf.dropped(on: peer, sent: sent)
            return sent
        }
    }
}

struct ShelfView: View {
    static let inset: CGFloat = 12
    /// About the menu bar icon's width, which it unfolds from.
    private static let closed: CGFloat = 56
    @ObservedObject var model: DropShelf.Model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var height: CGFloat { DropShelf.height(model.phones.count) }
    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: model.open ? Theme.Radius.panel : 11, style: .continuous)
    }
    private var aimed: Int? { model.phones.firstIndex { $0.id == model.target } }

    var body: some View {
        rows
            .blur(radius: model.open ? 0 : 8)
            .opacity(model.open ? 1 : 0)
            // As wide as the shape around it at every moment, so nothing is cut off while it grows.
            .scaleEffect(model.open ? 1 : Self.closed / DropShelf.width, anchor: .top)
            .frame(width: model.open ? DropShelf.width : Self.closed, height: model.open ? height : 22, alignment: .top)
            .clipShape(shape)
            // It opens over whatever window is there: the text behind must not read through the names.
            .background(shape.fill(Color(nsColor: .windowBackgroundColor).opacity(0.5)))
            .glassSurface(in: shape)
            .animation(model.open ? .easeOut(duration: 0.08) : .easeIn(duration: 0.1).delay(0.14)) {
                $0.opacity(model.open ? 1 : 0)
            }
            .padding(DropShelf.margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .themed()
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(model.phones) { phone in
                ShelfRow(phone: phone, count: model.count, aimed: model.target == phone.id, drop: model.target == phone.id ? model.drop : nil)
                    .opacity(model.drop == nil || model.target == phone.id ? 1 : 0.4)
            }
        }
        // One plate that follows the pointer from phone to phone. Concentric with the shelf.
        .background(alignment: .top) {
            RoundedRectangle(cornerRadius: Theme.Radius.panel - DropShelf.padding, style: .continuous)
                .fill(.tint.opacity(0.26))
                .overlay(alignment: .leading) {
                    if let x = model.pointer, model.drop == nil {
                        // Light under the pointer, as the system's glass has under a touch.
                        RadialGradient(colors: [.white.opacity(0.16), .clear], center: .center, startRadius: 0, endRadius: 90)
                            .frame(width: 180, height: 180).offset(x: x - 90)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.panel - DropShelf.padding, style: .continuous))
                .frame(height: DropShelf.rowHeight)
                .offset(y: CGFloat(aimed ?? 0) * DropShelf.rowHeight)
                .opacity(aimed == nil ? 0 : 1)
        }
        .padding(DropShelf.padding)
        .frame(width: DropShelf.width, height: height)
        .animation(reduceMotion ? nil : Theme.Motion.move, value: aimed)
        .animation(reduceMotion ? nil : .smooth(duration: 0.24), value: model.drop)
    }
}

/// A phone on the shelf: its picture leans towards what is held over it, and the circle at the end
/// goes from an arrow to the transfer's ring to a check mark.
private struct ShelfRow: View {
    let phone: DropShelf.Model.Phone
    let count: Int
    let aimed: Bool
    let drop: DropShelf.Model.Drop?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How often it was aimed at: the arrow hops then, not when the files move on.
    @State private var aims = 0

    private var detail: String {
        switch drop {
        case .waiting: String(localized: "Sends when it connects")
        case .sending: String(localized: "Sending…")
        case .done: String(localized: "Sent")
        case nil where !phone.connected: String(localized: "Sends when it connects")
        case nil where aimed: count > 1 ? String(localized: "Drop to send \(count) files") : String(localized: "Drop to send")
        case nil: String(localized: "Connected")
        }
    }
    private var symbol: String {
        switch drop {
        case .done: "checkmark"
        case .waiting: "clock"
        default: phone.connected ? "arrow.up" : "clock"
        }
    }
    private var percent: Double {
        if case .sending(let done) = drop { return max(Double(done) / 100, 0.06) }
        return drop == .done ? 1 : 0
    }

    var body: some View {
        HStack(spacing: Theme.Space.medium) {
            PhoneBadge(id: phone.id, connected: phone.connected)
                .scaleEffect(aimed && !reduceMotion ? 1.14 : 1)
            VStack(alignment: .leading, spacing: Theme.Space.hair) {
                Text(phone.name).font(Theme.Font.body.weight(.medium)).lineLimit(1)
                Text(detail).font(Theme.Font.caption).foregroundStyle(.primary.opacity(aimed ? 0.8 : 0.65)).lineLimit(1)
                    .id(detail).transition(.blurReplace)
            }
            Spacer(minLength: 0)
            ZStack {
                Circle().fill(aimed ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.1)))
                Circle().inset(by: -3).trim(from: 0, to: percent).rotation(.degrees(-90))
                    .stroke(.tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(aimed ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                    .contentTransition(.symbolEffect(.replace, options: .speed(2)))
                    .symbolEffect(.bounce, options: .speed(1.4), value: aims)
            }
            .frame(width: 26, height: 26)
            .scaleEffect(aimed || reduceMotion ? 1 : 0.86)
        }
        .padding(.horizontal, ShelfView.inset)
        .frame(height: DropShelf.rowHeight)
        .onChange(of: aimed) { if aimed { aims += 1 } }
        .accessibilityElement(children: .combine)
    }
}
