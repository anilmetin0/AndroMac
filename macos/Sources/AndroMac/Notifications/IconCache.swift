// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AppKit
import Foundation
import Observation
import SwiftUI
import UniformTypeIdentifiers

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
    // A waiting row must keep observing its slot even under cache pressure.
    private var pending: [String: Slot] = [:]
    private let images = NSCache<NSString, Slot>()
    private let macIcons = NSCache<NSString, NSData>()

    private init() {
        images.totalCostLimit = 8 * 1024 * 1024
        macIcons.totalCostLimit = 1024 * 1024
        let base = Store.folder.appendingPathComponent("icons", isDirectory: true)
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
        if let slot = images.object(forKey: pkg as NSString) ?? pending[pkg] { return slot.image }
        guard let url = cachedURL(for: pkg) else {
            let slot = Slot(nil)
            pending[pkg] = slot
            return slot.image
        }
        guard let image = NSImage(contentsOf: url) else { return nil }
        images.setObject(Slot(image), forKey: pkg as NSString, cost: image.bitmapCost)
        return image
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

    /// One that was asked for (`cachedURLOrRequest`), once it is here.
    func icon(for pkg: String, within limit: Duration) async -> URL? {
        let end = ContinuousClock.now + limit
        while cachedURL(for: pkg) == nil, ContinuousClock.now < end {
            do { try await Task.sleep(for: .milliseconds(40)) } catch { break }
        }
        return cachedURL(for: pkg)
    }

    /// This app's icon in the shape and with the margin of a Mac app icon; nil while the phone has not sent one.
    private func macBitmap(for pkg: String) -> NSBitmapImageRep? {
        let side = 256, inset = 25.0
        guard let icon = image(for: pkg),
              let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        let rect = NSRect(x: 0, y: 0, width: side, height: side).insetBy(dx: inset, dy: inset)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSBezierPath(cgPath: RoundedRectangle(cornerRadius: rect.width * 0.225, style: .continuous).path(in: rect).cgPath).addClip()
        icon.draw(in: rect)
        NSGraphicsContext.restoreGraphicsState()
        return bitmap
    }

    /// The same as an .icns file, for a notification helper (AppBanners).
    func macIcon(for pkg: String) -> Data? {
        if let icon = macIcons.object(forKey: pkg as NSString) { return icon as Data }
        let file = NSMutableData()
        guard let image = macBitmap(for: pkg)?.cgImage,
              let icns = CGImageDestinationCreateWithData(file, UTType.icns.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(icns, image, nil)
        guard CGImageDestinationFinalize(icns) else { return nil }
        macIcons.setObject(file, forKey: pkg as NSString, cost: file.length)
        return file as Data
    }

    /// A folder with the icon under the name scrcpy looks for.
    func dockIconFolder(for pkg: String) -> URL? {
        guard let bitmap = macBitmap(for: pkg) else { return nil }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("andromac-dock/\(url(for: pkg).deletingPathExtension().lastPathComponent)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try bitmap.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("scrcpy.png"))
        } catch { return nil }
        return folder
    }

    /// An icon arrived. Only the phone that was asked for this package may supply it.
    func store(pkg: String, base64PNG: String, from peer: String) async {
        guard requested[pkg] == peer else { return }
        guard let data = Data(base64Encoded: base64PNG), data.count < 512 * 1024 else { return }
        // PNG signature: do not let fabricated data be written to disk.
        guard data.starts(with: [0x89, 0x50, 0x4E, 0x47]) else {
            NSLog("AndroMac: a received icon is not a PNG, skipped")   // which apps are installed stays out of the log
            return
        }
        // A few hundred bytes of PNG can claim a size that takes gigabytes to decode.
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let size = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = size[kCGImagePropertyPixelWidth] as? Int, width <= 1024,
              let height = size[kCGImagePropertyPixelHeight] as? Int, height <= 1024 else { return }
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

            if let image = NSImage(data: data) {
                let slot = pending.removeValue(forKey: pkg) ?? images.object(forKey: pkg as NSString) ?? Slot(nil)
                slot.image = image
                images.setObject(slot, forKey: pkg as NSString, cost: image.bitmapCost)
            }
        }
        missing.remove(pkg)
        macIcons.removeObject(forKey: pkg as NSString)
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
        images.removeAllObjects()
        macIcons.removeAllObjects()
        pending.removeAll()
        requested.removeAll()
        missing.removeAll()
        guard !DemoMode.isOn else { return }
        // No queued write may recreate a file after Forget All or Reset.
        writes.sync {}
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "png" { try? FileManager.default.removeItem(at: file) }
    }
}

extension NSImage {
    /// Approximate decoded RGBA storage without forcing a rasterization.
    var bitmapCost: Int {
        representations.reduce(0) { $0 + $1.pixelsWide * $1.pixelsHigh * 4 }
    }
}
