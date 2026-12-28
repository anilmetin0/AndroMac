// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import CryptoKit

/// Each phone's home screen picture, for its page. Read over Wireless debugging, once per run and
/// again when the phone reports another one; kept sealed, as the notification pictures are.
@MainActor
final class PhoneWallpaper: ObservableObject {

    static let shared = PhoneWallpaper()

    @Published private var images: [String: NSImage] = [:]
    /// When each picture was asked for; one that came is not asked for again.
    private var asked: [String: Date] = [:]

    private static let folder = Store.folder.appendingPathComponent("wallpapers", isDirectory: true)

    private static func file(_ id: String) -> URL {
        folder.appendingPathComponent(SHA256.hash(data: Data(id.utf8)).map { String(format: "%02x", $0) }.joined())
    }

    func image(for id: String) -> NSImage? {
        if DemoMode.isOn { return DemoMode.picture(named: "demo-sunset").map { NSImage(cgImage: $0, size: .zero) } }
        return images[id]
    }

    /// `reached` once adb has: from a later Android 17 the phone cannot say that its debugging is on.
    func refresh(_ id: String, reached: Bool = false) async {
        guard !DemoMode.isOn, let key = Store.shared.historyKey else { return }
        if images[id] == nil, let sealed = try? Data(contentsOf: Self.file(id)) {
            images[id] = SealedFile.openSealed(sealed, key: key).flatMap(NSImage.init(data:))
        }
        let colors = Store.shared.pairedDevices.first { $0.id == id }?.about?.colors ?? []
        guard let phone = AppState.shared.devices.first(where: { $0.id == id }), !phone.remote,
              reached || phone.controls.system?.wirelessDebugging == true else { return }
        // A phone before 2.1 has no number for it and is asked once a day.
        let number = phone.controls.system?.wallpaper ?? -Int(Date().timeIntervalSince1970 / 86400)
        let picture = "\(id) \(number) \(colors)"
        // adb did not reach it, or the wallpaper moves and has no picture: again after a while.
        guard asked[picture].map({ $0.timeIntervalSinceNow < -600 }) ?? true else { return }
        asked[picture] = Date()
        guard let data = await ScreenMirror.shared.wallpaper(host: phone.host).flatMap(NotificationImage.wallpaper),
              let image = NSImage(data: data),
              // Forgotten while adb was asking.
              Store.shared.pairedDevices.contains(where: { $0.id == id }) else { return }
        asked[picture] = .distantFuture
        images[id] = image
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? SealedFile.seal(data, key: key)?.write(to: Self.file(id), options: .atomic)
    }

    func forget(_ id: String) {
        images[id] = nil
        asked = asked.filter { !$0.key.hasPrefix(id) }
        try? FileManager.default.removeItem(at: Self.file(id))
    }
}
