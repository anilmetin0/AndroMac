// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import SwiftUI

/// The same phone actions in history and the expanded menu bar card.
struct NotificationActions: View {
    let entry: NotificationHistory.Entry
    /// Side by side, for the history window's width; the panel's narrow card stacks them.
    var inline = false
    /// Each button's width when a row shares the card's width out evenly; nil sizes to the title.
    var buttonWidth: CGFloat? = nil
    /// One full-width line each under a hairline, as the panel's opened card lists its actions.
    var rows = false
    /// Only the first actions: the quick action a hovered card shows.
    var limit: Int?
    @ObservedObject private var history = NotificationHistory.shared
    @ObservedObject private var state = AppState.shared
    @State private var replying: NotificationAction?
    @State private var reply = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sending = false
    @State private var sentIndex: Int?
    @State private var failed = false
    @FocusState private var replyFocused: Bool

    /// One action line under an opened card, hairline included.
    static let rowHeight = Theme.Size.cardAction

    static func height(_ entry: NotificationHistory.Entry, inline: Bool) -> CGFloat {
        let rows = inline ? 1 : CGFloat(entry.buttons.count)
        return rows * Theme.Size.actionRow + (rows - 1) * Theme.Space.tight
    }

    /// Whether the buttons fit side by side in `width`: each title at the button font plus the
    /// capsule's padding, the reply arrow and the gap after it.
    static func fitsInline(_ entry: NotificationHistory.Entry, width: CGFloat) -> Bool {
        let font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        let total = entry.buttons.reduce(CGFloat(0)) { sum, action in
            let title = (action.title as NSString).size(withAttributes: [.font: font]).width
            return sum + ceil(title) + 24 + (action.reply ? 18 : 0) + Theme.Space.tight
        }
        return total <= width
    }

    private var available: Bool {
        guard let peer = entry.peer else { return false }
        return history.activeIDs.contains(entry.id) && state.devices.contains { $0.id == peer }
    }

    var body: some View {
        let layout = rows ? AnyLayout(HStackLayout(spacing: Theme.Space.tight))
            : inline ? AnyLayout(HStackLayout(spacing: Theme.Space.tight))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.tight))
        return layout {
            ForEach(entry.buttons.prefix(limit ?? entry.buttons.count), id: \.index) { action in
                Button {
                    if action.reply {
                        reply = ""
                        replying = action
                    } else {
                        send(action)
                    }
                } label: {
                    // The icon leads, as on every Mac button; once sent it turns into a check.
                    HStack(spacing: Theme.Space.tight) {
                        if sentIndex == action.index {
                            Image(systemName: "checkmark").transition(.scale.combined(with: .opacity))
                        } else if action.reply {
                            Image(systemName: "arrowshape.turn.up.left").transition(.scale.combined(with: .opacity))
                        }
                        Text(verbatim: action.title).lineLimit(1)
                    }
                    // In a row, the buttons share the card's width, as Notification Center's do.
                    .frame(width: rows ? nil : buttonWidth, height: Theme.Size.actionLabel)
                }
                .modifier(ActionStyle(rows: rows))
                .disabled(!available || sending)
                .help(available ? action.title : String(localized: "This notification is no longer available on the connected phone."))
                .popover(isPresented: Binding(
                    get: { replying?.index == action.index },
                    set: { if !$0 { replying = nil } }
                )) {
                    VStack(alignment: .leading, spacing: Theme.Space.small) {
                        Text(verbatim: action.title).font(Theme.Font.heading)
                        TextField("Reply", text: $reply, axis: .vertical)
                            .lineLimit(2...5)
                            .textFieldStyle(.roundedBorder)
                            .focused($replyFocused)
                        HStack {
                            Button("Cancel") { replying = nil }
                            Spacer()
                            Button("Send") { send(action, text: reply) }
                                .keyboardShortcut(.defaultAction)
                                .disabled(!available || sending || reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    .padding(Theme.Space.medium)
                    .frame(width: 280)
                    .onAppear { replyFocused = true }
                }
            }
        }
        .font(Theme.Font.label)
        .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: sentIndex)
        .frame(height: rows ? Self.rowHeight : Self.height(entry, inline: inline),
               alignment: .leading)
        .alert("Could not send the action. Reconnect your phone and try again.", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        }
    }

    private func send(_ action: NotificationAction, text: String? = nil) {
        guard available, !sending, let peer = entry.peer else { return }
        sending = true
        Task {
            var message: [String: Any] = ["t": "notification_action", "id": entry.phoneID, "action": action.index]
            if let text { message["reply"] = text }
            let sent = await Server.shared.send(message, to: peer)
            sending = false
            if sent {
                replying = nil
                sentIndex = action.index
                try? await Task.sleep(for: .milliseconds(1200))
                sentIndex = nil
            } else {
                failed = true
            }
        }
    }
}

private struct ActionStyle: ViewModifier {
    let rows: Bool
    func body(content: Content) -> some View {
        if rows { content.cardAction() } else { content.rowAction() }
    }
}
