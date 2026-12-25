// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import CryptoKit
import Foundation
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

/// Both directions of the file transfer (docs/PROTOCOL.md §5 `file_*`, §6.12).
///
/// The main actor owns the transfer and file handles. Server encodes outgoing chunks and
/// sends them through the same session and traffic counters as other messages.
/// Chunk I/O, incoming Base64 decoding and both hashes run off the main actor.
@MainActor
final class FileTransfer: ObservableObject {

    static let shared = FileTransfer()

    struct Progress: Equatable {
        let name: String
        let outgoing: Bool
        let percent: Int
        /// Queued for a phone that is not connected yet; it goes out when the phone comes.
        var waiting = false
        /// Offered; the phone's owner has not answered yet.
        var asking = false
    }
    /// Files that have arrived, on either side, since the app started.
    @Published private(set) var delivered = 0

    /// The one row the panel shows; nil when nothing is running. Assigned only when it changes,
    /// so a 4 GB transfer redraws the panel a hundred times, not eight thousand.
    @Published private(set) var progress: Progress?
    /// The files of the current "received" banner, and the id it was posted under.
    private var batch: [(url: URL, at: Date)] = []
    private var batchID = ""

    private let maxQueue = 50
    @Published private(set) var folderPath = UserDefaults.standard.string(forKey: "receivePath") ?? ""

    private weak var folderPicker: NSOpenPanel?

    func chooseFolder() {
        if let folderPicker { return folderPicker.makeKeyAndOrderFront(nil) }
        let panel = NSOpenPanel()
        folderPicker = panel
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do { try self.setFolder(url) }
            catch { NSApp.presentError(error) }
        }
    }

    func setFolder(_ url: URL?) throws {
        let scoped = ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
        let bookmark = scoped ? try url?.bookmarkData(options: .withSecurityScope) : nil
        UserDefaults.standard.set(bookmark, forKey: "receiveBookmark")
        UserDefaults.standard.set(url?.path, forKey: "receivePath")
        folderPath = url?.path ?? ""
    }

    private final class Destination {
        let url: URL
        let scoped: Bool

        init(_ url: URL, scoped: Bool = false) {
            self.url = url
            self.scoped = scoped
        }

        deinit { if scoped { url.stopAccessingSecurityScopedResource() } }
    }

    /// Where received files go, for "Received Files".
    var folder: URL { destination().url }

    private static func phoneName(_ id: String) -> String {
        Store.shared.device(id: id).flatMap { AppState.displayName($0.name) } ?? String(localized: "Phone")
    }

    private func destination() -> Destination {
        let standard = Destination(FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0])
        guard !folderPath.isEmpty else { return standard }
        var folder = Destination(URL(fileURLWithPath: folderPath))
        if let data = UserDefaults.standard.data(forKey: "receiveBookmark") {
            var stale = false
            if let url = try? URL(resolvingBookmarkData: data, options: [.withSecurityScope, .withoutUI],
                                  bookmarkDataIsStale: &stale), url.startAccessingSecurityScopedResource() {
                folder = Destination(url, scoped: true)
                if stale || folderPath != url.path { try? setFolder(url) }
            } else {
                return revertFolder(standard)
            }
        }
        var directory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.url.path, isDirectory: &directory),
              directory.boolValue, FileManager.default.isWritableFile(atPath: folder.url.path)
        else { return revertFolder(standard) }
        return folder
    }

    /// For this file only: the chosen folder may be on a drive that is unplugged right now.
    private func revertFolder(_ standard: Destination) -> Destination {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Folder unavailable. Incoming files will go to Downloads.")
        UNUserNotificationCenter.current().add(.init(identifier: "receiveFolder", content: content, trigger: nil)) { _ in }
        return standard
    }

    // MARK: entry points (Server)

    /// Every transfer belongs to one phone. A `file_*` message from any other phone is dropped
    /// before its id is compared, so with two phones connected neither can see, feed or cancel
    /// the other's transfer.
    func handle(_ type: String, _ msg: [String: Any], from peer: String) async {
        guard let id = msg["id"] as? String, !id.isEmpty, id.count <= 64 else { return }
        if type == "file_offer" { await offered(id, msg, from: peer); return }
        let mine = { (owner: String?) in owner == peer }
        switch type {
        case "file_accept" where mine(outgoing?.peer): await accepted(id)
        case "file_reject" where mine(outgoing?.peer), "file_result" where mine(outgoing?.peer):
            finished(id, type: type, msg)
        case "file_ack" where mine(outgoing?.peer): await acked(id, msg)
        case "file_chunk" where mine(incoming?.peer): await chunk(id, msg)
        case "file_done" where mine(incoming?.peer): await done(id, msg)
        case "file_cancel": cancelled(id, from: peer)
        default: break
        }
    }

    /// A session dropped: a transfer under way is not resumed and temporary files go (§5 step 6).
    /// Only that phone's transfers; another phone's keep going. Files not started yet wait for the
    /// phone to come back, and one that was only offered goes back to the front of the queue.
    func sessionEnded(_ peer: String) {
        if let out = outgoing, out.peer == peer {
            // A forgotten phone's file is neither sent later nor worth a message.
            if Store.shared.device(id: peer) != nil {
                if out.phase == .offered { queue.insert((out.url, peer), at: 0) } else { reportFailure([out.url]) }
            }
            finishOutgoing()
            Task { await offerNext() }       // another phone's file may be waiting behind it
        }
        if incoming?.peer == peer { discardIncoming() }
        if approval?.peer == peer { approval = nil }
    }

    /// The phone was forgotten: nothing waits for it any more.
    func forget(_ peer: String) {
        queue.removeAll { $0.peer == peer }
        refreshProgress()
    }

    /// Says what did not arrive. The row in the panel goes away either way, as it does on success.
    private func reportFailure(_ urls: [URL]) {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Could not send files")
        content.body = urls.map(\.lastPathComponent).joined(separator: "\n")
        content.sound = .default
        UNUserNotificationCenter.current().add(.init(identifier: "andromac.sendfailed", content: content, trigger: nil)) { _ in }
    }

    /// The phone's hello arrived: whatever waited for it goes out now.
    func peerReady() {
        Task { await offerNext() }
    }

    // MARK: entry points (panel)

    func canQueue(_ count: Int) -> Bool { count > 0 && queue.count + count <= maxQueue }

    /// Files are queued and offered one at a time (§5 step 1). Directories and anything above
    /// 4 GiB are skipped silently.
    func send(urls: [URL], to peer: String) {
        for url in urls where queue.count < maxQueue {
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true,
                  let size = values.fileSize, Int64(size) <= FileTransferMath.maxFileSize
            else { continue }
            queue.append((url, peer))
        }
        Task { await offerNext() }
    }

    /// The panel's Cancel button: the direction the row shows, outgoing first, then the queue.
    func cancel() {
        Task {
            if let peer = outgoing?.peer {
                queue.removeAll { $0.peer == peer }        // another phone's files still go
                await cancelOutgoing(reason: "user")
            } else if incoming != nil {
                await cancelIncoming(reason: "user")
            } else {
                queue.removeAll()
                refreshProgress()
            }
        }
    }

    // MARK: sender

    private final class Outgoing {
        enum Phase { case offered, streaming, reading, done }
        let id: String
        let peer: String
        let url: URL
        let name: String
        let size: Int64
        let handle: FileHandle
        var hasher = SHA256()
        var phase = Phase.offered
        var nextSeq = 0
        /// The next sequence number an ack is expected for; `nextSeq - acked` is what is in flight.
        var acked = 0
        var sent: Int64 = 0

        init(id: String, peer: String, url: URL, size: Int64, handle: FileHandle) {
            self.id = id; self.peer = peer; self.url = url; self.name = url.lastPathComponent
            self.size = size; self.handle = handle
        }
    }

    private var queue: [(url: URL, peer: String)] = []

    /// The app quits: files still waiting for their phone go out after the next launch.
    // shortcut: plain paths, which a sandboxed build could not open again; it would need bookmarks.
    func flush() {
        let offered = outgoing.flatMap { $0.phase == .offered ? [($0.url, $0.peer)] : nil } ?? []
        UserDefaults.standard.set((offered + queue).map { [$0.0.path, $0.1] }, forKey: "waitingFiles")
    }

    func restore() {
        let waiting = UserDefaults.standard.array(forKey: "waitingFiles") as? [[String]] ?? []
        UserDefaults.standard.removeObject(forKey: "waitingFiles")
        let files = waiting.filter { $0.count == 2 && Store.shared.device(id: $0[1]) != nil }.map { (url: URL(filePath: $0[0]), peer: $0[1]) }
        let gone = files.filter { !FileManager.default.isReadableFile(atPath: $0.url.path) }
        if !gone.isEmpty { reportFailure(gone.map(\.url)) }
        for file in files where !gone.contains(where: { $0 == file }) { send(urls: [file.url], to: file.peer) }
    }

    private var outgoing: Outgoing?

    private func offerNext() async {
        // Files for a phone that is not connected stay queued; the next connected phone's go first.
        guard outgoing == nil, let index = queue.firstIndex(where: { item in
            AppState.shared.devices.contains { $0.id == item.peer && $0.caps.contains("file") }
        }) else { refreshProgress(); return }
        let (url, peer) = queue.remove(at: index)
        guard let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize,
              let handle = try? FileHandle(forReadingFrom: url)
        else { reportFailure([url]); await offerNext(); return }

        let out = Outgoing(id: Self.newID(), peer: peer, url: url, size: Int64(size), handle: handle)
        outgoing = out
        refreshProgress()
        var offer: [String: Any] = ["t": "file_offer", "id": out.id, "name": out.name, "size": out.size]
        if let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType { offer["mime"] = mime }
        // The phone went away between the click and here: the file waits for it to come back.
        guard await Server.shared.send(offer, to: peer) else {
            if outgoing === out {
                queue.insert((url, peer), at: 0)
                finishOutgoing()
            }
            return
        }
    }

    private func accepted(_ id: String) async {
        guard let out = outgoing, out.id == id, out.phase == .offered else { return }
        out.phase = .streaming
        refreshProgress()
        await pump()
    }

    /// Acks arrive in order and free one slot in the window each (§5 step 3).
    private func acked(_ id: String, _ msg: [String: Any]) async {
        guard let out = outgoing, out.id == id, out.phase != .offered else { return }
        guard msg["seq"] as? Int == out.acked else {
            reportFailure([out.url])
            await cancelOutgoing(reason: "protocol"); return
        }
        out.acked += 1
        refreshProgress()
        await pump()
    }

    /// Keep the window full: chunks go out until `FileTransferMath.window` of them are unacked
    /// (§5 step 3). The hash is computed while streaming so the file is read once (§6.12).
    private func pump() async {
        guard let out = outgoing, out.phase == .streaming else { return }
        while out.sent < out.size, out.nextSeq - out.acked < FileTransferMath.window {
            let want = Int(min(Int64(FileTransferMath.chunkSize), out.size - out.sent))
            out.phase = .reading
            let chunk = await FileTransferMath.readChunk(out.handle, count: want, hash: out.hasher)
            // Cancellation during a read leaves the handle here to close, even on a short read.
            guard outgoing === out else { try? out.handle.close(); return }
            out.phase = .streaming
            guard let chunk else {
                // The file shrank or vanished while we were sending it.
                reportFailure([out.url])
                await cancelOutgoing(reason: "read_error"); return
            }
            out.hasher = chunk.hash
            out.sent += Int64(chunk.data.count)
            let seq = out.nextSeq
            out.nextSeq += 1
            await Server.shared.sendFileChunk(id: out.id, seq: seq, data: chunk.data, to: out.peer)
            // A cancel or a dropped session while we were awaiting the write ends the loop.
            guard outgoing === out, out.phase == .streaming else { return }
        }
        // `file_done` follows the last chunk on the same connection, so it cannot overtake it.
        if out.sent >= out.size {
            out.phase = .done
            let hash = out.hasher.finalize().lowercaseHex
            await Server.shared.send(["t": "file_done", "id": out.id, "sha256": hash], to: out.peer)
        }
    }

    /// What a phone may say, for the log: anything else it writes stays out of a problem report.
    private static let reasons: Set<String> = ["declined", "busy", "disabled", "too_large", "no_space", "hash_mismatch", "write_error"]

    /// `file_reject` or `file_result`: this file is over either way. A rejection also drops the
    /// rest of the queue — the user on the phone said no, asking again for every file would nag.
    private func finished(_ id: String, type: String, _ msg: [String: Any]) {
        guard let out = outgoing, out.id == id else { return }
        if type == "file_reject" || msg["ok"] as? Bool != true {
            NSLog("AndroMac: file not delivered — %@", (msg["reason"] as? String).flatMap { Self.reasons.contains($0) ? $0 : nil } ?? type)
            let rest = queue.filter { $0.peer == out.peer }.map(\.url)
            queue.removeAll { $0.peer == out.peer }       // that phone said no, not the others
            // Declined on the phone is the user's own answer; anything else needs saying.
            if msg["reason"] as? String != "declined" { reportFailure([out.url] + rest) }
        } else {
            FileHistory.shared.record(out.url, sent: true, phone: Self.phoneName(out.peer))
            delivered += 1
        }
        finishOutgoing()
        Task { await offerNext() }
    }

    private func cancelOutgoing(reason: String) async {
        guard let out = outgoing else { return }
        finishOutgoing()
        await Server.shared.send(["t": "file_cancel", "id": out.id, "reason": reason], to: out.peer)
        await offerNext()
    }

    private func finishOutgoing() {
        if let out = outgoing, out.phase != .reading { try? out.handle.close() }
        outgoing = nil
        refreshProgress()
    }

    // MARK: receiver

    private final class Incoming {
        let id: String
        let peer: String
        let name: String            // sanitized
        let size: Int64
        let folder: Destination
        let part: URL
        /// Nil until the user accepted: nothing is written to disk before `file_accept` (§5 step 2).
        var handle: FileHandle?
        var writing = false
        var hasher = SHA256()
        var received: Int64 = 0
        var nextSeq = 0

        init(id: String, peer: String, name: String, size: Int64, part: URL, folder: Destination) {
            self.folder = folder
            self.id = id; self.peer = peer; self.name = name; self.size = size; self.part = part
        }
    }

    private var incoming: Incoming?
    /// Ends with a file that did not arrive whole.
    private var approval: ShareApproval?

    private func offered(_ id: String, _ msg: [String: Any], from peer: String) async {
        guard let size = (msg["size"] as? NSNumber)?.int64Value, size >= 0 else { return }
        if incoming != nil { await reject(id, "busy", to: peer); return }
        guard Store.shared.fileTransfer else { await reject(id, "disabled", to: peer); return }
        guard size <= FileTransferMath.maxFileSize else { await reject(id, "too_large", to: peer); return }
        let folder = destination()
        let downloads = folder.url
        // A Mac with a full disk stops working: something always stays free.
        guard size <= freeSpace(downloads) - (1 << 30) else { await reject(id, "no_space", to: peer); return }

        let name = FileNames.sanitize(msg["name"] as? String ?? "")
        // `partName` cuts the name so the temp component fits in 255 bytes.
        // A random suffix, and the file is created exclusively in `accept`: a sender-chosen name
        // must not be able to truncate and then delete a `.part` file that belongs to something else.
        let part = downloads.appendingPathComponent(FileNames.partName(name, tag: String(Self.newID().prefix(8))))
        let inc = Incoming(id: id, peer: peer, name: name, size: size, part: part, folder: folder)
        incoming = inc

        // Auto-accept applies only to paired phones: nothing else can reach this code.
        if Store.shared.fileAutoAccept || approval?.covers(fileFrom: peer) == true {
            await accept(inc)
        } else {
            approval = nil
            FileConsentWindow.show(phone: AppState.displayName(Store.shared.device(id: peer)?.name ?? ""), name: name, size: size) {
                [weak self] approved in
                Task { await self?.decide(inc, approved: approved) }
            }
        }
    }

    private func decide(_ inc: Incoming, approved: Bool) async {
        guard incoming === inc else { return }         // the session ended while the window was up
        approval = approved ? ShareApproval(peer: inc.peer) : nil
        if approved {
            await accept(inc)
        } else {
            incoming = nil
            await reject(inc.id, "declined", to: inc.peer)
        }
    }

    private func accept(_ inc: Incoming) async {
        let fd = open(inc.part.path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
        guard fd >= 0 else {
            incoming = nil
            approval = nil
            await reject(inc.id, "write_error", to: inc.peer)
            return
        }
        inc.handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        refreshProgress()
        await Server.shared.send(["t": "file_accept", "id": inc.id], to: inc.peer)
    }

    private func chunk(_ id: String, _ msg: [String: Any]) async {
        // An id that was not accepted is dropped before anything is decoded or allocated.
        guard let inc = incoming, inc.id == id, !inc.writing, let handle = inc.handle else { return }
        guard let seq = msg["seq"] as? Int, seq == inc.nextSeq, let raw = msg["data"] as? String
        else { await cancelIncoming(reason: "protocol"); return }
        let chunk = await FileTransferMath.decodeChunk(raw, remaining: inc.size - inc.received, hash: inc.hasher)
        // A disconnect can discard this file and start another while decoding.
        guard incoming === inc, !inc.writing, inc.nextSeq == seq else { return }
        guard let chunk else { await cancelIncoming(reason: "protocol"); return }
        inc.writing = true
        let written = await Self.writeChunk(chunk.data, to: handle)
        inc.writing = false
        // A cancelled transfer has already unlinked its part. Only close its own descriptor.
        guard incoming === inc else { try? handle.close(); return }
        guard written else { await cancelIncoming(reason: "write_error"); return }
        inc.hasher = chunk.hash
        inc.received += Int64(chunk.data.count)
        inc.nextSeq += 1
        refreshProgress()
        await Server.shared.send(["t": "file_ack", "id": id, "seq": inc.nextSeq - 1], to: inc.peer)
    }

    @concurrent
    private nonisolated static func writeChunk(_ data: Data, to handle: FileHandle) async -> Bool {
        (try? handle.write(contentsOf: data)) != nil
    }

    private func done(_ id: String, _ msg: [String: Any]) async {
        guard let inc = incoming, inc.id == id, !inc.writing, let handle = inc.handle else { return }
        try? handle.close()
        let claimed = (msg["sha256"] as? String ?? "").lowercased()
        guard inc.received == inc.size, inc.hasher.finalize().lowercaseHex == claimed else {
            discardIncoming()
            await Server.shared.send(["t": "file_result", "id": id, "ok": false, "reason": "hash_mismatch"], to: inc.peer)
            return
        }
        do {
            let final = try place(inc)
            delivered += 1
            incoming = nil
            if approval?.peer == inc.peer { approval?.arrived() }
            refreshProgress()
            notify(id: id, file: final)
            FileHistory.shared.record(final, sent: false, phone: Self.phoneName(inc.peer))
            await Server.shared.send(["t": "file_result", "id": id, "ok": true], to: inc.peer)
        } catch {
            NSLog("AndroMac: could not place the received file — %@", error.localizedDescription)
            discardIncoming()
            await Server.shared.send(["t": "file_result", "id": id, "ok": false, "reason": "write_error"], to: inc.peer)
        }
    }

    /// Quarantine first, then the final name: like a browser download, Gatekeeper sees the file
    /// before anything else can. The attribute travels with the rename.
    private func place(_ inc: Incoming) throws -> URL {
        let downloads = inc.folder.url
        var part = inc.part
        var values = URLResourceValues()
        values.quarantineProperties = [
            kLSQuarantineAgentNameKey as String: "AndroMac",
            kLSQuarantineTypeKey as String: kLSQuarantineTypeOtherDownload,
        ]
        try part.setResourceValues(values)
        let fm = FileManager.default
        let name = FileNames.unique(inc.name) { fm.fileExists(atPath: downloads.appendingPathComponent($0).path) }
        let dest = downloads.appendingPathComponent(name)
        try fm.moveItem(at: part, to: dest)
        return dest
    }

    private func cancelled(_ id: String, from peer: String) {
        if let out = outgoing, out.id == id, out.peer == peer {
            queue.removeAll { $0.peer == peer }
            finishOutgoing()
            Task { await offerNext() }
        }
        if let inc = incoming, inc.id == id, inc.peer == peer { discardIncoming() }
    }

    private func cancelIncoming(reason: String) async {
        guard let inc = incoming else { return }
        discardIncoming()
        await Server.shared.send(["t": "file_cancel", "id": inc.id, "reason": reason], to: inc.peer)
    }

    private func discardIncoming() {
        FileConsentWindow.close()
        approval = nil
        if let inc = incoming, inc.handle != nil {
            if !inc.writing { try? inc.handle?.close() }
            try? FileManager.default.removeItem(at: inc.part)
        }
        incoming = nil
        refreshProgress()
    }

    private func reject(_ id: String, _ reason: String, to peer: String) async {
        await Server.shared.send(["t": "file_reject", "id": id, "reason": reason], to: peer)
    }

    private func freeSpace(_ downloads: URL) -> Int64 {
        let values = try? downloads.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        // External drives that are not APFS answer 0 to the first key.
        if let space = values?.volumeAvailableCapacityForImportantUsage, space > 0 { return space }
        return Int64(values?.volumeAvailableCapacity ?? 0)
    }

    /// One notification per file; clicking it reveals the file in Finder (NotificationMirror).
    /// The file is never opened automatically.
    ///
    /// The banner carries a preview of what arrived — the photo itself, the first page of the PDF,
    /// whatever Quick Look would draw in Finder. "File received" plus a file name is the one thing
    /// the Mac already knew; the picture is the part that tells the user the right file came.
    ///
    /// Files that arrive within a minute of each other share one banner that names them all: two
    /// photos sent together are one event, and a second banner hid the first one's name.
    private func notify(id: String, file: URL) {
        if batch.last.map({ Date().timeIntervalSince($0.at) > 60 }) ?? true { batch = [] }
        batch.append((file, Date()))
        let files = batch.map(\.url)
        let batchID = batch.count == 1 ? id : self.batchID
        self.batchID = batchID
        Task {
            let preview = await Self.preview(of: file)
            let content = UNMutableNotificationContent()
            if files.count == 1 {
                content.title = String(localized: "File received")
                content.body = file.lastPathComponent
            } else {
                content.title = String(localized: "\(files.count) files received")
                content.body = files.map(\.lastPathComponent).joined(separator: "\n")
            }
            let bytes = files.reduce(Int64(0)) {
                $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
            }
            content.subtitle = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
            content.sound = files.count == 1 ? .default : nil
            content.userInfo = ["files": files.map(\.path)]
            if let preview, let attachment = try? UNNotificationAttachment(identifier: "preview", url: preview) {
                // UserNotifications moves the file into its own store, so the temporary copy is
                // gone from our directory either way.
                content.attachments = [attachment]
            } else if let preview {
                try? FileManager.default.removeItem(at: preview)
            }
            // The same identifier replaces the banner of the batch instead of stacking a new one.
            let request = UNNotificationRequest(identifier: "andromac.file." + batchID, content: content, trigger: nil)
            Task {
                do { try await UNUserNotificationCenter.current().add(request) } catch {
                    NSLog("AndroMac: could not present the file notification — %@", error.localizedDescription)
                }
            }
        }
    }

    /// A Quick Look thumbnail of the received file, as a PNG in a temporary directory, or nil when
    /// the type has no preview (an archive, a binary). The original file is only read, never moved.
    @concurrent private nonisolated static func preview(of file: URL) async -> URL? {
        let request = QLThumbnailGenerator.Request(
            fileAt: file, size: CGSize(width: 512, height: 512), scale: 2,
            representationTypes: .thumbnail
        )
        guard let representation = try? await QLThumbnailGenerator.shared
            .generateBestRepresentation(for: request) else { return nil }
        let bitmap = NSBitmapImageRep(cgImage: representation.cgImage)
        guard let png = bitmap.representation(using: .png, properties: [:]) else { return nil }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("andromac-preview-\(id(from: file)).png")
        do {
            try png.write(to: url)
            return url
        } catch {
            return nil
        }
    }

    /// A stable, path-free name for the temporary preview: the file name itself may contain
    /// anything, and it does not belong in a path we build.
    private nonisolated static func id(from file: URL) -> String {
        SHA256.hash(data: Data(file.path.utf8)).prefix(8).lowercaseHex
    }

    // MARK: helpers

    private func refreshProgress() {
        let next: Progress?
        if let out = outgoing {
            next = Progress(name: out.name, outgoing: true, percent: Self.percent(out.sent, of: out.size),
                            asking: out.phase == .offered)
        } else if let inc = incoming, inc.handle != nil {
            next = Progress(name: inc.name, outgoing: false, percent: Self.percent(inc.received, of: inc.size))
        } else if let first = queue.first {
            next = Progress(name: queue.count == 1 ? first.url.lastPathComponent : String(localized: "\(queue.count) files"),
                            outgoing: true, percent: 0, waiting: true)
        } else {
            next = nil
        }
        if next != progress { progress = next }
    }

    private static func percent(_ done: Int64, of size: Int64) -> Int {
        size == 0 ? 0 : Int(done * 100 / size)
    }

    private static func newID() -> String {
        (0..<16).map { _ in UInt8.random(in: .min ... .max) }.lowercaseHex
    }
}

// MARK: - consent window

/// "Accept this file?" — the same shape as PairingWindow: a floating window without a close
/// button, the two buttons are the only way out, so the transfer state never dangles.
@MainActor
enum FileConsentWindow {

    private static var window: NSWindow?

    static func show(phone: String?, name: String, size: Int64,
                     decide: @MainActor @escaping (Bool) -> Void) {
        close()
        let window = PromptWindow(
            contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false
        )
        window.title = "AndroMac"
        window.level = .floating
        window.isReleasedWhenClosed = false
        let host = NSHostingController(
            rootView: FileConsentView(phone: phone, name: name, size: size) { approved in
                close()
                decide(approved)
            }
            .themed()
        )
        window.contentViewController = host
        window.setContentSize(host.view.fittingSize)
        window.center()
        self.window = window
        AppState.bringForward(window)
    }

    static func close() {
        window?.close()
        window = nil
    }
}

/// A file that is on its way: its type's icon, its name and its size.
struct FileCard: View {
    let name: String
    let size: Int64
    /// Of the file whose icon stands for several.
    var type: String?

    var body: some View {
        HStack(spacing: Theme.Space.small) {
            // The type's own Finder icon, looked up by extension only: a file offered is not on disk yet.
            Image(nsImage: NSWorkspace.shared.icon(
                for: UTType(filenameExtension: ((type ?? name) as NSString).pathExtension) ?? .data))
                .resizable()
                .frame(width: Theme.Size.headerIcon, height: Theme.Size.headerIcon)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(Theme.Font.body.weight(.medium))
                    .lineLimit(2)
                    .truncationMode(.middle)
                Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                    .font(Theme.Font.label)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(Theme.Space.medium)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous)
            .fill(Color.secondary.opacity(0.10)))
    }
}

struct FileConsentView: View {

    let phone: String?
    let name: String
    let size: Int64
    let decide: @MainActor (Bool) -> Void

    var body: some View {
        // The pairing window's measurements, so the two prompts read as one family.
        VStack(alignment: .leading, spacing: Theme.Space.medium) {
            Text("Incoming file")
                .font(Theme.Font.heading)

            if let phone {
                Text("\(phone) wants to send you a file")
                    .font(Theme.Font.body)
                    .foregroundStyle(.secondary)
            }

            FileCard(name: name, size: size)

            Text("Files sent together with it come without another question.")
                .font(Theme.Font.label)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: Theme.Space.small) {
                Spacer(minLength: 0)
                Button("Decline") { decide(false) }
                    .secondaryAction()
                    .keyboardShortcut(.cancelAction)
                Button("Accept") { decide(true) }
                    .prominentAction()
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.regular)
        }
        .padding(Theme.Space.large)
        .frame(width: Theme.promptWidth)
    }
}
