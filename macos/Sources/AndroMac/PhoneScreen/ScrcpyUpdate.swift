// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import SwiftUI

private final class GitHubRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        let allowed = ["github.com", "release-assets.githubusercontent.com", "objects.githubusercontent.com"]
        completionHandler(request.url?.scheme == "https" && allowed.contains(request.url?.host ?? "") ? request : nil)
    }
}

@MainActor
final class ScrcpyUpdate: ObservableObject {
    static let shared = ScrcpyUpdate()
    nonisolated static let root = URL.applicationSupportDirectory.appending(path: "AndroMac/scrcpy")
    nonisolated static let bundled = Bundle.main.url(forResource: "scrcpy-version", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines) }

    struct Offer: Codable, Sendable {
        let version: String
        let notes: String
        let digest: String
        var folder: String {
            #if arch(arm64)
            "scrcpy-macos-aarch64-v" + version
            #else
            "scrcpy-macos-x86_64-v" + version
            #endif
        }
    }

    @Published private(set) var current = bundled
    @Published private(set) var offer: Offer? = UserDefaults.standard.data(forKey: "scrcpyOffer")
        .flatMap { try? JSONDecoder().decode(Offer.self, from: $0) }
    @Published private(set) var installation: Task<Void, Never>?
    @Published private(set) var checking = false
    @Published private(set) var checkFailed = false
    @Published private(set) var failed = false

    nonisolated static func downloaded() async -> URL? {
        guard !DemoMode.isOn, let bundled else { return nil }
        return await Task.detached { Scrcpy.installed(in: root, bundled: bundled) { Store.scrcpyReceipt } }.value
    }

    func refresh() async {
        let dir = await Self.downloaded()
        if installation == nil { current = dir?.lastPathComponent ?? Self.bundled }
    }

    private nonisolated static func fetch(_ path: String) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(from: URL(string: path)!, delegate: GitHubRedirects())
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Scrcpy.Failure.invalid }
        return data
    }

    private nonisolated static func latest() async throws -> Offer {
        struct Release: Decodable {
            struct Asset: Decodable { let name: String; let digest: String? }
            let tag_name: String
            let body: String?
            let assets: [Asset]
        }
        guard let data = try await UpdateCheck.api("Genymobile/scrcpy/releases/latest") else { throw Scrcpy.Failure.invalid }
        let release = try JSONDecoder().decode(Release.self, from: data)
        let version = String(release.tag_name.dropFirst())
        guard release.tag_name.hasPrefix("v"), Scrcpy.version(version) != nil else { throw Scrcpy.Failure.invalid }
        let folder = Offer(version: version, notes: "", digest: "").folder
        guard let digest = release.assets.first(where: { $0.name == folder + ".tar.gz" })?.digest,
              digest.wholeMatch(of: #/sha256:[0-9a-f]{64}/#) != nil else { throw Scrcpy.Failure.invalid }
        return Offer(version: version, notes: release.body ?? "", digest: digest)
    }

    func check(manual: Bool = false) async {
        guard !DemoMode.isOn, Self.bundled != nil, !checking else { return }
        let key = "scrcpyLastCheck"
        if !manual {
            guard Store.shared.updateCheck else { return }
            if let last = UserDefaults.standard.object(forKey: key) as? Date,
               !Scrcpy.checkDue(last: last, now: Date(), interval: UpdateCheck.interval) { return }
        }
        checking = true
        defer { checking = false }
        do {
            let release = try await Self.latest()
            offer = release
            checkFailed = false
            UserDefaults.standard.set(Date(), forKey: key)
            UserDefaults.standard.set(try? JSONEncoder().encode(release), forKey: "scrcpyOffer")
        } catch {
            if !Task.isCancelled { checkFailed = true }
        }
    }

    func install(_ release: Offer) {
        guard installation == nil, !ScreenMirror.shared.inUse, !DemoMode.isOn else { return }
        failed = false
        installation = Task {
            defer { installation = nil }
            do {
                // Re-read the authoritative digest; the cached offer is only for display.
                let fresh = try await Self.latest()
                guard fresh.version == release.version, fresh.digest == release.digest,
                      let current, Scrcpy.newer(fresh.version, than: current) else { throw Scrcpy.Failure.invalid }
                let path = "https://github.com/Genymobile/scrcpy/releases/download/v" + fresh.version + "/" + fresh.folder + ".tar.gz"
                let data = try await Self.fetch(path)
                Store.scrcpyReceipt = try await Task.detached {
                    try Scrcpy.install(data, digest: fresh.digest, folder: fresh.folder, version: fresh.version, in: Self.root) { dir in
                        for name in ["scrcpy", "adb"] {
                            let process = Process()
                            process.executableURL = dir.appendingPathComponent(name)
                            process.arguments = ["--version"]
                            process.standardOutput = FileHandle.nullDevice
                            process.standardError = FileHandle.nullDevice
                            try process.run()
                            process.waitUntilExit()
                            guard process.terminationStatus == 0 else { throw Scrcpy.Failure.invalid }
                        }
                    }
                }.value
                self.current = fresh.version
            } catch { failed = true }
        }
    }
}

struct ScrcpySettings: View {
    @ObservedObject private var update = ScrcpyUpdate.shared
    @ObservedObject private var mirror = ScreenMirror.shared

    var body: some View {
        if let current = update.current {
            LabeledContent {
                Text(verbatim: current)
                if update.checking {
                    ProgressView().controlSize(.small)
                } else if update.checkFailed || (!Store.shared.updateCheck && !DemoMode.isOn) {
                    Button {
                        Task { await update.check(manual: true) }
                    } label: {
                        if update.checkFailed { Text("Retry") } else { Text("Check now") }
                    }
                }
            } label: {
                SettingLabel(symbol: "rectangle.on.rectangle", title: "scrcpy", detail: update.checkFailed ? String(localized: "Update check failed") : nil)
            }
            .task {
                await update.refresh()
                await update.check()
            }
            if let offer = update.offer, Scrcpy.newer(offer.version, than: current) {
                LabeledContent {
                    Button("Install") { update.install(offer) }
                        .disabled(mirror.inUse || update.installation != nil)
                } label: {
                    SettingLabel(symbol: "arrow.down.circle", title: String(localized: "Screen mirroring update: scrcpy \(offer.version)"),
                                 detail: update.installation != nil ? String(localized: "Installing…")
                                     : mirror.inUse ? String(localized: "Stop mirroring to install.")
                                     : update.failed ? String(localized: "Installation failed. Check for updates and try again.") : nil)
                }
                if !offer.notes.isEmpty {
                    TitleDisclosure("Release notes") {
                        Text(verbatim: offer.notes).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            TitleDisclosure("Licenses") {
                Text(verbatim: "scrcpy · Apache-2.0\nadb (Android SDK Platform-Tools) · Apache-2.0\nFFmpeg, libusb · LGPL-2.1\ndav1d · BSD-2-Clause\nSDL · zlib")
                    .textSelection(.enabled)
                Button("Show license files") {
                    if let resources = Bundle.main.resourceURL {
                        NSWorkspace.shared.open(resources.appendingPathComponent("Licenses"))
                    }
                }
            }
        } else {
            LabeledContent {
                Text(verbatim: ScreenMirror.Tools.find()?.scrcpy.path ?? String(localized: "Not installed"))
            } label: {
                SettingLabel(symbol: "rectangle.on.rectangle", title: "scrcpy")
            }
        }
    }
}
