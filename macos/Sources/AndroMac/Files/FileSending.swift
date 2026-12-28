// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// All Mac entry points use the same destination and file validation rules.
@MainActor
enum FileSending {
    /// The focused phone; with none connected, the paired phone seen last, whose files wait for it.
    static var destination: String? {
        let state = AppState.shared
        // A focused phone without file support must not silently redirect a drop to another phone.
        if let focused = state.focusedDevice { return focused.caps.contains("file") ? focused.id : nil }
        if let id = state.focusedDeviceID, Store.shared.device(id: id) != nil { return id }
        return Store.shared.pairedDevices.max { ($0.lastSeen ?? .distantPast) < ($1.lastSeen ?? .distantPast) }?.id
    }

    @discardableResult
    static func send(_ urls: [URL], to peer: String? = nil) -> Bool {
        let connected = { (id: String) in AppState.shared.devices.contains { $0.id == id && $0.caps.contains("file") } }
        guard let target = peer ?? destination,
              connected(target) || (AppState.shared.devices.allSatisfy { $0.id != target }
                                    && Store.shared.device(id: target) != nil) else {
            showError(String(localized: "Connect your phone to send files"))
            return false
        }
        guard !urls.isEmpty, urls.count <= 50,
              urls.allSatisfy({ url in
                  guard url.isFileURL,
                        let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                        values.isRegularFile == true, let size = values.fileSize else { return false }
                  return size >= 0 && Int64(size) <= 4 * 1_024 * 1_024 * 1_024
              }) else {
            showError(String(localized: "Choose up to 50 files, each no larger than 4 GB. Folders cannot be sent."))
            return false
        }
        guard FileTransfer.shared.canQueue(urls.count) else {
            showError(String(localized: "The send queue is full. Wait for the current files to finish, then try again."))
            return false
        }
        FileTransfer.shared.send(urls: urls, to: target)
        if !connected(target) { Task { await Server.shared.knock(target) } }
        return true
    }

    /// Files dropped on the panel or the window, together, so one refused file is said once and
    /// nothing is dropped in silence. The recipient is the one at the drop.
    static func receive(_ providers: [NSItemProvider]) -> Bool {
        guard let peer = destination else { return false }
        Task {
            var urls: [URL] = []
            for provider in providers {
                let url: URL? = await withCheckedContinuation { done in
                    if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                        _ = provider.loadObject(ofClass: URL.self) { url, _ in done.resume(returning: url) }
                    } else if let type = dropTypes.first(where: { provider.hasItemConformingToTypeIdentifier($0.identifier) }) {
                        _ = provider.loadFileRepresentation(for: type) { url, _, _ in
                            done.resume(returning: url.flatMap { file in
                                guard let copy = dropFolder()?.appending(path: file.lastPathComponent),
                                      (try? FileManager.default.copyItem(at: file, to: copy)) != nil else { return nil }
                                return copy
                            })
                        }
                    } else { done.resume(returning: nil) }
                }
                if let url { urls.append(url) }
            }
            if !urls.isEmpty { send(urls, to: peer) }
        }
        return true
    }

    /// Files, and what Photos, Mail or a browser drags without a file of its own.
    nonisolated static let dropTypes: [UTType] = [.fileURL, .image, .movie, .pdf]
    static let dragTypes = [NSPasteboard.PasteboardType.fileURL]
        + NSFilePromiseReceiver.readableDraggedTypes.map(NSPasteboard.PasteboardType.init(rawValue:))

    /// Where such a drag is written, so that a transfer can read it. macOS empties the place by itself.
    private nonisolated static func dropFolder() -> URL? {
        let folder = FileManager.default.temporaryDirectory.appending(path: "AndroMac-drop-\(UUID().uuidString)")
        return (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) == nil ? nil : folder
    }

    /// A drop on the menu bar icon or the shelf under it. Promised files are sent as each is written.
    static func receive(_ pasteboard: NSPasteboard, for peer: String) -> Bool {
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            return send(urls, to: peer)
        }
        guard let promises = pasteboard.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver],
              !promises.isEmpty, let folder = dropFolder() else { return false }
        for promise in promises {
            promise.receivePromisedFiles(atDestination: folder, operationQueue: .main) { url, error in
                MainActor.assumeIsolated {
                    if error == nil { _ = send([url], to: peer) } else { showError(url.lastPathComponent) }
                }
            }
        }
        return true
    }

    private static weak var picker: NSOpenPanel?
    private static var picking = ""

    /// The same send as a drop on the panel, from a file picker.
    static func choose(for peer: String) {
        NotificationCenter.default.post(name: AppState.closePanel, object: nil)
        if let open = picker, picking == peer {
            NSApp.activate(ignoringOtherApps: true)
            return open.makeKeyAndOrderFront(nil)
        }
        let picker = NSOpenPanel()
        self.picker = picker
        picking = peer
        picker.allowsMultipleSelection = true
        picker.canChooseDirectories = false
        NSApp.activate(ignoringOtherApps: true)
        picker.begin { response in
            if response == .OK { send(picker.urls, to: peer) }
        }
    }

    /// The share sheet always names the recipient before it sends, including with one phone.
    static func share(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        ShareFilesWindow.show(urls)
    }

    private static func showError(_ message: String) {
        AppState.outsideTask {
            let alert = NSAlert()
            alert.messageText = String(localized: "Could not send files")
            alert.informativeText = message
            alert.addButton(withTitle: String(localized: "OK"))
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }
}

#if !APPSTORE
/// Finder's Share menu lists an extension only once macOS has registered it and it is switched
/// on. Neither happens by itself for a copy the updater put in place or one opened from a
/// download, so each launch registers this copy's extension and switches it on. A switch the
/// user turned off under Login Items & Extensions stays off.
enum ShareExtension {
    static func enable() {
        guard let appex = Bundle.main.builtInPlugInsURL?.appendingPathComponent("AndroMacShare.appex"),
              let id = Bundle(url: appex)?.bundleIdentifier else { return }
        DispatchQueue.global(qos: .utility).async {
            pluginkit(["-a", appex.path])
            // One line per registered copy; it starts with "+" (on), "-" (turned off) or a space.
            let copies = pluginkit(["-m", "-A", "-D", "-i", id]).split(separator: "\n")
            guard !copies.contains(where: { $0.hasPrefix("-") }),
                  copies.contains(where: { !$0.hasPrefix("+") && $0.contains(id) }) else { return }
            pluginkit(["-e", "use", "-i", id])
        }
    }

    @discardableResult
    private static func pluginkit(_ arguments: [String]) -> String {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/pluginkit")
        task.arguments = arguments
        let output = Pipe()
        task.standardOutput = output
        task.standardError = FileHandle.nullDevice
        guard (try? task.run()) != nil else { return "" }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }
}
#endif

/// Retains each share until it is sent or cancelled. In particular a cold app launch must wait
/// for the phone's reconnect rather than lose Finder's files before the first hello arrives.
@MainActor
final class ShareFilesWindow: NSWindowController, NSWindowDelegate {
    private static var open: [UUID: ShareFilesWindow] = [:]
    private let id = UUID()

    static func show(_ urls: [URL]) {
        let controller = ShareFilesWindow(urls: urls)
        open[controller.id] = controller
        controller.showWindow(nil)
        if let window = controller.window { AppState.bringForward(window) }
    }

    private init(urls: [URL]) {
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = String(localized: "Send to Android")
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        // The window follows the content's height: a phone may connect while it is open.
        let host = NSHostingController(rootView: ShareFilesView(urls: urls) { [weak self] in self?.close() }
            .environmentObject(AppState.shared).themed())
        window.contentViewController = host
        window.setContentSize(host.view.fittingSize)
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func windowWillClose(_ notification: Notification) { Self.open[id] = nil }
}

struct ShareFilesView: View {
    let urls: [URL]
    let close: () -> Void
    @EnvironmentObject private var state: AppState
    @State private var selected = ""
    /// Those away too: what is sent to one waits for it, as from everywhere else.
    private var phones: [DropShelf.Model.Phone] { DropShelf.phones() }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.large) {
            FileCard(name: urls.count == 1 ? urls[0].lastPathComponent : String(localized: "\(urls.count) files"),
                     size: urls.reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) },
                     type: urls[0].lastPathComponent)
            // Every name is listed: the window can be opened by any app, so nothing goes unseen.
            if urls.count > 1 {
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(urls, id: \.self) { url in
                            Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(Theme.Font.label).foregroundStyle(.secondary)
                .frame(maxHeight: 96)
            }
            if !Store.shared.isPaired {
                Text("No phone is paired with this Mac yet.").font(Theme.Font.body)
                Button("Pair a phone…") {
                    close()
                    OnboardingWindow.show(at: .pair)
                }
            } else if phones.isEmpty {
                HStack(spacing: Theme.Space.small) {
                    ProgressView().controlSize(.small).accessibilityHidden(true)
                    Text("Waiting for phone").font(Theme.Font.body)
                }
                Text("Open AndroMac on the phone, on the same Wi‑Fi.")
                    .font(Theme.Font.label).foregroundStyle(.secondary)
            } else {
                VStack(spacing: Theme.Space.hair) {
                    ForEach(phones) { phone in
                        Button { selected = phone.id } label: { PhoneChoice(phone: phone, on: phones.count > 1 && phone.id == selected) }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(phone.id == selected ? .isSelected : [])
                    }
                }
            }
            HStack {
                Spacer()
                Button("Cancel", action: close).keyboardShortcut(.cancelAction)
                Button("Send") {
                    if FileSending.send(urls, to: selected) { close() }
                }
                // Not the default button: a stray Return must not send files the user did not pick.
                .disabled(!phones.contains { $0.id == selected })
            }
        }
        .padding(Theme.Space.large)
        .frame(width: Theme.promptWidth)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear(perform: selectPhone)
        .onChange(of: phones.map(\.id)) { _, _ in selectPhone() }
    }

    private func selectPhone() {
        if !phones.contains(where: { $0.id == selected }) {
            selected = phones.first(where: { $0.id == FileSending.destination })?.id ?? phones.first?.id ?? ""
        }
    }
}

/// A phone files can go to, in the share window and on the drop shelf.
struct PhoneChoice: View {
    let phone: DropShelf.Model.Phone
    let on: Bool

    var body: some View {
        HStack(spacing: Theme.Space.small) {
            PhoneBadge(id: phone.id, connected: phone.connected)
            VStack(alignment: .leading, spacing: Theme.Space.hair) {
                Text(phone.name).font(Theme.Font.body.weight(.medium)).lineLimit(1)
                Text(phone.connected ? String(localized: "Connected") : String(localized: "Sends when it connects"))
                    .font(Theme.Font.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.Space.small)
        .frame(height: Theme.Size.notificationRow)
        .contentShape(Rectangle())
        .background(on ? AnyShapeStyle(.tint.opacity(0.28)) : AnyShapeStyle(.clear),
                    in: RoundedRectangle(cornerRadius: Theme.Radius.panel - Theme.Space.tight, style: .continuous))
    }
}

/// The drop destination over the menu bar icon; unlike a SwiftUI label on MenuBarExtra it
/// receives Finder drags. A drag that reaches it unfolds the phones underneath (`DropShelf`);
/// files dropped on the icon itself go to the phone selected in the panel.
@MainActor
final class FileDropView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes(FileSending.dragTypes)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // Ordinary clicks still belong to the menu bar button beneath this view.
    override func mouseDown(with event: NSEvent) { superview?.mouseDown(with: event) }
    override func rightMouseDown(with event: NSEvent) { superview?.rightMouseDown(with: event) }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        DropShelf.show(below: self, count: sender.draggingPasteboard.pasteboardItems?.count ?? 1)
        return draggingUpdated(sender)
    }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        DropShelf.aim(at: FileSending.destination)
        return FileSending.destination == nil ? [] : .copy
    }

    override func draggingExited(_ sender: (any NSDraggingInfo)?) { DropShelf.aim(at: nil) }

    override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        FileSending.destination != nil
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        // The recipient is captured at the drop, before any asynchronous UI update.
        guard let peer = FileSending.destination else { DropShelf.hide(); return false }
        let sent = FileSending.receive(sender.draggingPasteboard, for: peer)
        DropShelf.dropped(on: peer, sent: sent)
        return sent
    }
}
