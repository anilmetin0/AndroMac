// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

/// Dragging files onto the menu bar icon unfolds the paired phones under it; dropping the files
/// on one sends them there. A phone that is away gets them when it connects (`FileTransfer`).
/// The shelf lives for one drag: it goes away once the mouse button is up.
@MainActor
enum DropShelf {

    final class Model: ObservableObject {
        struct Phone: Identifiable, Equatable {
            let id: String
            let name: String
            let connected: Bool
        }
        @Published var phones: [Phone] = []
        @Published var target: String?
    }

    static let rowHeight = Theme.Size.notificationRow
    static let padding: CGFloat = Theme.Space.tight
    static let width: CGFloat = 240

    private static var panel: NSPanel?
    private static var watch: Timer?
    private static var ticksAway = 0
    private static let model = Model()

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

    /// The phone files dropped on the icon itself go to, while they are held over it.
    static func aim(at id: String?) { if model.target != id { model.target = id } }

    static func show(below button: NSView) {
        guard panel == nil, let window = button.window else { return }
        let phones = phones()
        guard !phones.isEmpty else { return }
        model.phones = phones
        model.target = nil

        let height = CGFloat(phones.count) * rowHeight + padding * 2
        let icon = window.convertToScreen(button.convert(button.bounds, to: nil))
        var frame = NSRect(x: icon.midX - width / 2, y: icon.minY - Theme.Space.small - height, width: width, height: height)
        if let screen = window.screen?.visibleFrame {
            // Under the menu bar, not the icon: beside a camera housing the bar is taller than its icons.
            frame.origin.y = min(frame.minY, screen.maxY - Theme.Space.small - height)
            frame.origin.x = min(max(frame.minX, screen.minX + Theme.Space.tight), screen.maxX - width - Theme.Space.tight)
        }

        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.contentView = ShelfDropView(rootView: ShelfView(model: model))
        panel.orderFrontRegardless()
        self.panel = panel

        // The drag has no end event for a view it never entered: the button state tells when it is over.
        // One that only crossed the icon on its way elsewhere is not covered for longer than two ticks.
        let near = frame.union(icon).insetBy(dx: -40, dy: -40)
        ticksAway = 0
        watch = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { _ in
            MainActor.assumeIsolated {
                ticksAway = near.contains(NSEvent.mouseLocation) ? 0 : ticksAway + 1
                if NSEvent.pressedMouseButtons & 1 == 0 || ticksAway > 2 { hide() }
            }
        }
    }

    static func hide() {
        watch?.invalidate()
        watch = nil
        guard let panel else { return }
        self.panel = nil
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.orderOut(nil)
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.15
            panel.animator().alphaValue = 0
        }, completionHandler: {
            Task { @MainActor in panel.orderOut(nil) }
        })
    }

    /// The row under a point in the shelf's own, top-down coordinates.
    static func phone(atTop y: CGFloat) -> Model.Phone? {
        let index = Int(((y - padding) / rowHeight).rounded(.down))
        return model.phones.indices.contains(index) ? model.phones[index] : nil
    }

    /// One drop target for the whole shelf: a SwiftUI `onDrop` per row would need the item
    /// providers' asynchronous loading, while the pasteboard is read here at once.
    final class ShelfDropView: NSHostingView<ShelfView> {
        required init(rootView: ShelfView) {
            super.init(rootView: rootView)
            registerForDraggedTypes(FileSending.dragTypes)
        }

        @MainActor required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        private func phone(for sender: any NSDraggingInfo) -> Model.Phone? {
            let point = convert(sender.draggingLocation, from: nil)
            return DropShelf.phone(atTop: isFlipped ? point.y : bounds.height - point.y)
        }

        override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

        override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
            let phone = phone(for: sender)
            if model.target != phone?.id { model.target = phone?.id }
            return phone == nil ? [] : .copy
        }

        override func draggingExited(_ sender: (any NSDraggingInfo)?) { model.target = nil }

        override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
            defer { DropShelf.hide() }
            guard let phone = phone(for: sender) else { return false }
            return FileSending.receive(sender.draggingPasteboard, for: phone.id)
        }
    }
}

struct ShelfView: View {
    @ObservedObject var model: DropShelf.Model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(model.phones.enumerated()), id: \.element.id) { index, phone in
                row(phone)
                    .opacity(shown ? 1 : 0)
                    .offset(y: shown || reduceMotion ? 0 : -10)
                    .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.75)
                        .delay(Double(index) * 0.05), value: shown)
            }
        }
        .padding(DropShelf.padding)
        .frame(width: DropShelf.width)
        .glassSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous))
        .scaleEffect(shown || reduceMotion ? 1 : 0.92, anchor: .top)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8), value: shown)
        .onAppear { shown = true }
        .themed()
    }

    private func row(_ phone: DropShelf.Model.Phone) -> some View {
        let targeted = model.target == phone.id
        return PhoneChoice(phone: phone, on: targeted, dropping: true)
            .animation(reduceMotion ? nil : Theme.Motion.hover, value: targeted)
    }
}
