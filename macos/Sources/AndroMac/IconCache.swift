import AppKit
import Foundation
import Observation

/// Keeps the icons of the phone's apps on disk.
///
/// An icon is requested ONCE PER PACKAGE FOR ITS LIFETIME (`icon_request`), and read from disk
/// after that. Embedding it in every notification would mean ~10 KB of extra radio per
/// notification (PROTOCOL §6).
///
/// Observable because an icon usually lands a moment AFTER the first notification of a package
/// was drawn: without a change signal that row kept its letter placeholder.
@MainActor
final class IconCache: ObservableObject {

    static let shared = IconCache()

    private let directory: URL
    private let writes = DispatchQueue(label: "dev.andromac.icons", qos: .userInitiated)
    /// Packages asked for this session, and which phone was asked. An `app_icon` is only taken
    /// from that phone: with two phones, neither may learn the other's apps or repaint its icons.
    private var requested: [String: String] = [:]
    /// Packages whose file is known to be absent, so a list redraw does not stat the disk each time.
    private var missing = Set<String>()
    /// A row observes its own slot, including while it shows the letter placeholder.
    @Observable @MainActor fileprivate final class Slot {
        var image: NSImage?
        init(_ image: NSImage?) { self.image = image }
    }
    private var images: [String: Slot] = [:]

    private init() {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AndroMac/icons", isDirectory: true)
        directory = base
        // Application Support ignores HOME: a demo run reads the real icons but writes nothing.
        guard !DemoMode.isOn else { return }
        try? FileManager.default.createDirectory(
            at: base, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
        )
    }

    private func url(for pkg: String) -> URL {
        // Package names are safe for the file system (letters, digits, dots, underscores), but we
        // still strip the separator characters so that escaping the path is impossible.
        let safe = pkg.replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "..", with: "_")
        return directory.appendingPathComponent(safe + ".png")
    }

    private func cachedURL(for pkg: String) -> URL? {
        if missing.contains(pkg) { return nil }
        let candidate = url(for: pkg)
        guard FileManager.default.fileExists(atPath: candidate.path) else {
            missing.insert(pkg)
            return nil
        }
        return candidate
    }

    /// The icon used by the panel and the lists; served from memory after the first read.
    func image(for pkg: String) -> NSImage? {
        if let slot = images[pkg] { return slot.image }
        let url = cachedURL(for: pkg)
        let slot = Slot(url.flatMap { NSImage(contentsOf: $0) })
        // A file that failed to load should still be retried on the next lookup.
        if url == nil || slot.image != nil { images[pkg] = slot }
        return slot.image
    }

    /// Ask the phone that posted the notification for the icon, once per session.
    func cachedURLOrRequest(_ pkg: String, from peer: String) -> URL? {
        if let url = cachedURL(for: pkg) { return url }
        if requested[pkg] == nil {
            requested[pkg] = peer
            Task { await Server.shared.send(["t": "icon_request", "pkg": pkg], to: peer) }
        }
        return nil
    }

    /// An icon arrived. Only the phone that was asked for this package may supply it.
    func store(pkg: String, base64PNG: String, from peer: String) async {
        guard requested[pkg] == peer else { return }
        guard let data = Data(base64Encoded: base64PNG), data.count < 512 * 1024 else { return }
        // PNG signature: do not let fabricated data be written to disk.
        guard data.starts(with: [0x89, 0x50, 0x4E, 0x47]) else {
            NSLog("AndroMac: the icon received for %@ is not a PNG, skipped", pkg)
            return
        }
        // Decode for display while the file is written. The next frame waits for both.
        await withCheckedContinuation { done in
            if DemoMode.isOn {
                done.resume()
            } else {
                let destination = url(for: pkg)
                writes.async {
                    try? data.write(to: destination, options: .atomic)
                    done.resume()
                }
            }

            let image = NSImage(data: data)
            if let slot = images[pkg] { slot.image = image }
            else if let image { images[pkg] = Slot(image) }
            if image == nil { images[pkg] = nil }
        }
        missing.remove(pkg)
    }

    /// A session ended: a request that phone never answered may be asked again next session
    /// (PROTOCOL §5 `icon_request`), instead of never until the app restarts.
    func forgetRequests(from peer: String) {
        requested = requested.filter { $0.value != peer }
    }

    /// Forget all and Reset: the icons belong to the phone that sent them, and the next phone must not
    /// inherit them.
    func clear() {
        objectWillChange.send() // All rows must subscribe to fresh slots after reset.
        images.removeAll()
        requested.removeAll()
        missing.removeAll()
        guard !DemoMode.isOn else { return }
        // No queued write may recreate a file after Forget All or Reset.
        writes.sync {}
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "png" { try? FileManager.default.removeItem(at: file) }
    }
}
