// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import QuickLook
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

/// The files between the Mac and its phones: dropped here they go to the phone, and what came can be
/// opened, shown in Finder, dragged out or put in the Trash.
struct FileList: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject private var history = FileHistory.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The window's search field, which belongs to the window rather than to the page.
    let query: String
    @State private var preview: URL?
    @State private var selected = DemoMode.selectedFile
    /// The page has the keyboard: after a click on it or a Tab, never while the search field is typed in.
    @FocusState private var focused: Bool

    /// What the question on screen is about.
    @State private var clearing: [FileHistory.Entry]?

    private var matches: [FileHistory.Entry] {
        let key = HistorySearch.key(query.trimmingCharacters(in: .whitespaces))
        guard !key.isEmpty else { return history.entries }
        let search = HistorySearch(key)
        return history.entries.filter { search.matches(HistorySearch.key($0.name)) }
    }

    var body: some View {
        let matches = matches
        let days = historyDays(matches, date: \.date)
        ScrollViewReader { proxy in
        CardColumn {
            VStack(spacing: Theme.Space.small) {
                SendCard()
                MenuPanel.TransferRow()
            }
            .padding(EdgeInsets(top: Theme.Space.medium, leading: Theme.pageInset, bottom: 0, trailing: Theme.pageInset))
            ForEach(days, id: \.day) { group in
                DayHeading(day: group.day, asks: { clearing = group.entries }) { }
                ForEach(group.entries) { entry in
                    FileRow(entry: entry, url: history.found[entry.id], selected: selected == entry.id,
                            focused: focused || DemoMode.selectedFile != nil) {
                        selected = entry.id
                        focused = true
                        if $0 { open(entry) } else { preview = history.found[entry.id] }
                    } onRemove: {
                        if history.canTrash(entry) { clearing = [entry] } else { remove([entry]) }
                    }
                        .swipeToRemove(pointer: false) { remove([entry]) }
                        .padding(EdgeInsets(top: Theme.Space.small, leading: Theme.pageInset, bottom: 0, trailing: Theme.pageInset))
                        .transition(.row())
                }
            }
        }
        .softScrollEdges()
        .focusable(interactions: .edit)
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(keys: [.upArrow, .downArrow]) { press in
            guard let next = listStep(days.flatMap { $0.entries.map(\.id) }, from: selected, by: press.key == .upArrow ? -1 : 1)
            else { return .ignored }
            selected = next
            // Quick Look left open shows the new one, as in Finder.
            if preview != nil, let url = history.found[next] { preview = url }
            proxy.scrollTo(next)
            return .handled
        }
        .onKeyPress(.space) {
            guard let url = selected.flatMap({ history.found[$0] }) else { return .ignored }
            preview = preview == nil ? url : nil
            return .handled
        }
        .onKeyPress(.return) {
            guard let entry = matches.first(where: { $0.id == selected }), history.found[entry.id] != nil else { return .ignored }
            open(entry)
            return .handled
        }
        // Quick Look's own arrows move the selection too.
        .onChange(of: preview) { _, url in
            if let url, let entry = matches.first(where: { history.found[$0.id] == url }),
               selected.flatMap({ history.found[$0] }) != url { selected = entry.id }
        }
        }
        .overlay {
            if matches.isEmpty, !query.isEmpty { EmptyState(symbol: "magnifyingglass", message: String(localized: "No files match your search.")) }
        }
        .fileRemoval($clearing)
        .quickLookPreview($preview, in: matches.compactMap { history.found[$0.id] })
        .task(id: history.entries.count) { await history.locate() }
        // A file may have been moved or deleted in Finder.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in Task { await history.locate() } }
        .navigationSubtitle(query.isEmpty ? Text(verbatim: "") : Text("\(matches.count) / \(history.entries.count)"))
    }

    private func open(_ entry: FileHistory.Entry) {
        if let url = history.found[entry.id] { NSWorkspace.shared.open(url) }
    }

    private func remove(_ entries: [FileHistory.Entry]) {
        withAnimation(reduceMotion ? nil : Theme.Motion.unfold) { history.remove(Set(entries.map(\.id))) }
    }
}

extension View {
    /// Asks what goes: the lines in the list, or the files from the phone too.
    func fileRemoval(_ entries: Binding<[FileHistory.Entry]?>) -> some View { modifier(FileRemoval(entries: entries)) }
}

private struct FileRemoval: ViewModifier {
    @Binding var entries: [FileHistory.Entry]?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let one = entries.flatMap { $0.count == 1 ? $0[0].name : nil }
        content.confirmationDialog(
            one.map { "Remove “\($0)”?" } ?? "Clear the list of files?",
            isPresented: Binding(get: { entries != nil }, set: { if !$0 { entries = nil } }), presenting: entries
        ) { entries in
            let files = entries.filter(FileHistory.shared.canTrash)
            Button(one == nil ? "Clear List" : "Remove from List") { remove(entries) }
            if !files.isEmpty {
                Button(one == nil ? "Clear and Move Files to Trash" : "Move to Trash", role: .destructive) {
                    FileHistory.shared.trash(files)
                    remove(entries.filter { !files.contains($0) })
                }
            }
        } message: { entries in
            if entries.contains(where: FileHistory.shared.canTrash) {
                Text(one == nil ? "The files can stay where they are. The Trash takes only the ones that came from the phone."
                     : "The file can stay where it is, or go to the Trash.")
            } else { Text("The files stay where they are.") }
        }
    }

    private func remove(_ entries: [FileHistory.Entry]) {
        withAnimation(reduceMotion ? nil : Theme.Motion.unfold) { FileHistory.shared.remove(Set(entries.map(\.id))) }
    }
}

/// Where files are dropped for the phone, with the two folders' worth of buttons beside it.
private struct SendCard: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        let peer = FileSending.destination
        let name = peer.flatMap { id in Store.shared.device(id: id)?.name }.flatMap(AppState.displayName) ?? String(localized: "Phone")
        let words = HStack(spacing: Theme.Space.medium) {
            Image(systemName: "arrow.up.doc")
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(.tint)
                .frame(width: Theme.Size.rowPicture)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Theme.Space.hair) {
                Text("Drop files here to send them to \(name)").font(.headline)
                Text(state.focusedDevice == nil ? LocalizedStringKey("They go out when the phone connects.") : "Up to 50 files, 4 GB each.")
                    .font(Theme.Font.label).foregroundStyle(Theme.detail)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        let buttons = HStack(spacing: Theme.Space.medium) {
            Button("Choose Files…") { if let peer { FileSending.choose(for: peer) } }
                .disabled(peer == nil)
            Button("Received Files") { NSWorkspace.shared.open(FileTransfer.shared.folder) }
                .help("Opens the folder files from the phone are saved to")
        }
        .fixedSize()
        // The buttons go under the words where the settings leave the page less room.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Space.medium) {
                words.fixedSize()
                Spacer(minLength: Theme.Space.small)
                buttons
            }
            VStack(alignment: .leading, spacing: Theme.Space.medium) {
                words
                buttons.padding(.leading, Theme.Size.rowPicture + Theme.Space.medium)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .controlSize(.large)
        .padding(Theme.Space.large)
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous)
                .strokeBorder(.tertiary, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
        }
    }
}

/// The file's own picture, its name, which way it went, and what can be done with it.
private struct FileRow: View {
    let entry: FileHistory.Entry
    /// Nil once the file is gone from where it was.
    let url: URL?
    let selected: Bool
    let focused: Bool
    /// A click on the card; true for a double one.
    let onClick: (_ twice: Bool) -> Void
    let onRemove: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var active
    @Environment(\.colorScheme) private var colorScheme
    @State private var hovered = false

    /// The system's selection colour, which is grey while the keyboard is somewhere else.
    private var strong: Bool { selected && focused && active }
    private var fill: Color {
        strong ? Color(nsColor: .selectedContentBackgroundColor)
            : selected ? Color(nsColor: .unemphasizedSelectedContentBackgroundColor) : Color(nsColor: .quaternarySystemFill)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous)
        HStack(spacing: Theme.Space.medium) {
            FileThumbnail(name: entry.name, url: url)
            VStack(alignment: .leading, spacing: Theme.Space.hair) {
                Text(entry.name).font(.body).foregroundStyle(strong ? .white : .primary).lineLimit(1).truncationMode(.middle)
                HStack(spacing: Theme.Space.tight) {
                    Text(entry.sent ? "Sent to \(entry.phone)" : "From \(entry.phone)").lineLimit(1)
                    Text(verbatim: "·")
                    Text(url == nil ? String(localized: "Moved or deleted") : ByteCountFormatter.string(fromByteCount: entry.size, countStyle: .file)).fixedSize()
                    Text(verbatim: "·")
                    RelativeTime(date: entry.date).fixedSize()
                }
                .font(Theme.Font.caption).foregroundStyle(strong ? .white : Theme.detail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let url {
                IconButton(symbol: "magnifyingglass", label: String(localized: "Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                if !entry.sent { IconButton(symbol: "trash", label: String(localized: "Remove…"), action: onRemove) }
            }
        }
        // White buttons on the selection colour, in light mode too.
        .environment(\.colorScheme, strong ? .dark : colorScheme)
        .padding(.horizontal, Theme.Space.large)
        .padding(.vertical, Theme.Space.medium)
        .background(ContentSurface(shape: shape, fill: fill))
        .contentShape(Rectangle())
        .opacity(url == nil ? 0.6 : 1)
        // A look first, as the space bar in Finder; two clicks open it.
        .onTapGesture(count: 2) { onClick(true) }
        .onTapGesture { onClick(false) }
        .modifier(DragOut(url: url))
        .overlay(alignment: .topLeading) {
            // A file the phone sent has the trash can, which asks what to do with the file.
            if hovered, entry.sent || url == nil { ClearCorner(all: false, action: onRemove).transition(ClearCorner.pop).offset(ClearCorner.corner) }
        }
        .onHover { hovered = $0 }
        .animation(reduceMotion ? nil : Theme.Motion.hover, value: hovered)
        .contextMenu {
            if let url {
                Button("Open", systemImage: "arrow.up.forward.app") { NSWorkspace.shared.open(url) }
                Button("Show in Finder", systemImage: "magnifyingglass") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                Button("Copy", systemImage: "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.writeObjects([url as NSURL])
                }
                Button("Send to phone", systemImage: "paperplane") { FileSending.send([url]) }
                Divider()
            }
            Button("Remove from List", systemImage: "xmark") {
                withAnimation(reduceMotion ? nil : Theme.Motion.unfold) { FileHistory.shared.remove([entry.id]) }
            }
            if url != nil, !entry.sent {
                Button("Move to Trash", systemImage: "trash", role: .destructive) { FileHistory.shared.trash([entry]) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityAction(named: Text("Open")) { if let url { NSWorkspace.shared.open(url) } }
    }
}

/// What Quick Look draws for the file, or its Finder icon.
private struct FileThumbnail: View {
    let name: String
    let url: URL?
    @Environment(\.displayScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picture: CGImage?

    var body: some View {
        let side = Theme.Size.rowPicture
        ZStack {
            if let picture {
                Image(decorative: picture, scale: scale).resizable().scaledToFill()
                    .frame(width: side, height: side)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
                    .transition(.opacity)
            } else {
                Image(nsImage: NSWorkspace.shared.icon(for: UTType(filenameExtension: (name as NSString).pathExtension) ?? .data))
                    .resizable().scaledToFit()
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
        .task(id: url) {
            guard let url else { picture = nil; return }
            let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side), scale: scale, representationTypes: .thumbnail)
            let made = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
            withAnimation(reduceMotion ? nil : Theme.Motion.hover) { picture = made?.cgImage }
        }
    }
}

// MARK: - Dragging

/// Out of the window as the file itself. Marked, so that a file let go over AndroMac again is not
/// taken for one to send.
struct DragOut: ViewModifier {
    private static let own = "dev.andromac.own-drag"
    /// The files being dragged are AndroMac's own: let go over the app again, they stay here. Asked of
    /// the pasteboard, because a drop shows SwiftUI only the types it registered for.
    static var underway: Bool { NSPasteboard(name: .drag).types?.contains(.init(own)) == true }
    let url: URL?

    func body(content: Content) -> some View {
        if let url { content.onDrag { Self.provider(url) } } else { content }
    }

    static func provider(_ url: URL) -> NSItemProvider {
        let provider = NSItemProvider(contentsOf: url) ?? NSItemProvider()
        provider.suggestedName = url.lastPathComponent
        provider.registerDataRepresentation(forTypeIdentifier: own, visibility: .all) { $0(Data(), nil); return nil }
        return provider
    }
}

/// A notification's opened picture: dragged out as a file, or copied.
struct PictureHandle: ViewModifier {
    let entry: NotificationHistory.Entry

    func body(content: Content) -> some View {
        content.overlay {
            Color.clear.contentShape(Rectangle())
                .onDrag { Self.file(entry).map(DragOut.provider) ?? NSItemProvider() }
                .contextMenu {
                    Button("Copy Picture", systemImage: "doc.on.doc") {
                        guard let data = NotificationHistory.shared.imageData(named: entry.image), let image = NSImage(data: data) else { return }
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.writeObjects([image])
                    }
                }
                .help("Drag the picture to a folder or an app")
        }
    }

    /// History is sealed on disk, so a drag needs a plain file. One at a time, gone at quit.
    private static let folder = FileManager.default.temporaryDirectory.appendingPathComponent("AndroMac pictures")
    static func discard() { try? FileManager.default.removeItem(at: folder) }

    private static func file(_ entry: NotificationHistory.Entry) -> URL? {
        guard let data = NotificationHistory.shared.imageData(named: entry.image),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = (CGImageSourceGetType(source) as String?).flatMap(UTType.init) else { return nil }
        discard()
        let name = FileNames.sanitize((entry.title.isEmpty ? entry.app : entry.title) + "." + (type.preferredFilenameExtension ?? "png"))
        let url = folder.appendingPathComponent(name)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try data.write(to: url)
            return url
        } catch { return nil }
    }
}

/// Files dropped anywhere on the window go to the phone.
struct DropToSend: ViewModifier {
    @State private var over = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .onDrop(of: FileSending.dropTypes, delegate: FileDrop(over: $over))
            .overlay {
                if over {
                    VStack(spacing: Theme.Space.small) {
                        Image(systemName: "arrow.up.doc.fill").font(.system(size: 34)).foregroundStyle(.tint)
                        Text("Drop to send to the phone").font(.title3.weight(.semibold))
                    }
                    .padding(.horizontal, 34).padding(.vertical, 21)
                    .glassSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.tint.opacity(0.10))
                    .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.tint, lineWidth: 3).padding(3) }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : Theme.Motion.hover, value: over)
    }
}

/// A drop of files on the window or the panel. `over` is true while they are held there.
struct FileDrop: DropDelegate {
    @Binding var over: Bool
    /// The panel shows it only for a connected phone; what is dropped for another still waits for it.
    var shows: () -> Bool = { true }

    func validateDrop(info: DropInfo) -> Bool {
        FileSending.destination != nil && !DragOut.underway
    }
    func dropEntered(info: DropInfo) { over = shows() }
    func dropExited(info: DropInfo) { over = false }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .copy) }
    func performDrop(info: DropInfo) -> Bool {
        over = false
        return FileSending.receive(info.itemProviders(for: FileSending.dropTypes))
    }
}
