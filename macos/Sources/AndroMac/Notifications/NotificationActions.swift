// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import SwiftUI

/// The same phone actions in history and the expanded menu bar card.
struct NotificationActions: View {
    let entry: NotificationHistory.Entry
    /// The panel card's lines of capsules, from `lines(_:width:)`; nil is the history window's one row.
    var lines: [[NotificationAction]]?
    @ObservedObject private var history = NotificationHistory.shared
    @ObservedObject private var state = AppState.shared
    @State private var replying: NotificationAction?
    @State private var reply = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sending = false
    @State private var sentIndex: Int?
    @State private var failed = false
    @FocusState private var replyFocused: Bool

    /// One action line under an opened card.
    static let rowHeight = Theme.Size.cardAction

    /// The actions split into as many lines as `width` needs, so a long title such as "Mark as
    /// read" in Turkish moves to the next line instead of being cut.
    static func lines(_ entry: NotificationHistory.Entry, width: CGFloat) -> [[NotificationAction]] {
        let size = NSFont.preferredFont(forTextStyle: .subheadline).pointSize
        let font = NSFont.systemFont(ofSize: size, weight: .medium)
        let widths = entry.buttons.map { action -> Double in
            // The title, the capsule's padding, then the reply arrow and the gap after it.
            ceil((action.title as NSString).size(withAttributes: [.font: font]).width)
                + 2 * CardActionStyle.padding + (action.reply ? 20 : 0)
        }
        return ButtonLines.split(widths, room: width, gap: Theme.Space.tight).map { Array(entry.buttons[$0]) }
    }

    static func height(_ lines: [[NotificationAction]]) -> CGFloat {
        CGFloat(lines.count) * rowHeight + CGFloat(max(0, lines.count - 1)) * Theme.Space.tight
    }

    private var available: Bool { Self.available(entry) }

    /// The phone is here and still shows the notification.
    static func available(_ entry: NotificationHistory.Entry) -> Bool {
        guard let peer = entry.peer else { return false }
        return NotificationHistory.shared.activeIDs.contains(entry.id) && AppState.shared.devices.contains { $0.id == peer }
    }

    /// In the window they go once the phone no longer has the notification, as in the panel: a button
    /// that cannot work is only grey. Not while one is in use. What can still be done is to open its app.
    var body: some View {
        if lines != nil || available || sending || sentIndex != nil || replying != nil || failed {
            buttons.padding(.top, lines == nil ? Theme.Space.tight : 0)
        } else {
            OpenAppButton(entry: entry).padding(.top, Theme.Space.tight)
        }
    }

    private var buttons: some View {
        VStack(alignment: .trailing, spacing: Theme.Space.tight) {
            ForEach(lines ?? [entry.buttons], id: \.first?.index) { line in
                HStack(spacing: Theme.Space.tight) {
                    ForEach(line, id: \.index) { button($0) }
                }
            }
        }
        .font(Theme.Font.label)
        .animation(reduceMotion ? nil : Theme.Motion.move, value: sentIndex)
        .frame(height: lines.map(Self.height) ?? Self.rowHeight)
        .alert("Could not send the action. Reconnect your phone and try again.", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        }
    }

    private func button(_ action: NotificationAction) -> some View {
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
        }
        .cardAction()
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
