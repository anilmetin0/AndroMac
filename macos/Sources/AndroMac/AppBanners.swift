// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import CryptoKit
import Foundation
import UserNotifications

/// Notifications under the phone app's own name and icon, each app in a group of its own (`AppBanner`).
///
/// A phone app's helper is made the first time it notifies: a copy of BannerHelper with the app's name
/// and icon, signed on this Mac. It runs for the moment a notification takes and never in between.
@MainActor
final class AppBanners {
    static let shared = AppBanners()

    private struct Job {
        let command: AppBanner.Command
        let helper: Helper
        /// AndroMac shows it itself when macOS does not let the helper.
        let otherwise: @MainActor () -> Void

        /// macOS keeps a picture it could use; the rest go.
        func discardPicture() {
            if case .show(let banner) = command, let left = banner.picture { try? FileManager.default.removeItem(atPath: left) }
        }
    }

    private let folder = URL.applicationSupportDirectory.appending(path: "AndroMac/Banners", directoryHint: .isDirectory)
    private let program = Bundle.main.url(forAuxiliaryExecutable: "AndroMacBanner")
    /// What came for an app while its helper was running goes with the next run, in order.
    private var waiting: [String: [Job]] = [:]
    private var running = Set<String>()
    /// The helpers are being taken away, and nothing new goes to one.
    private var clearing = false
    private var forgetting = false
    /// Which app a notification went out under. The history knows too, but not for an app kept out of it.
    private var shown: [String: String] = [:]
    /// The helpers put together since AndroMac started, by app: what is on disk from before is not trusted.
    private var made: [String: Helper.Made] = [:]
    /// macOS asks about an app once; it is not brought up again until the next launch.
    private var asked = Set<String>()

    /// A source build has the helper too; a demo writes nothing.
    var available: Bool { program != nil && !DemoMode.isOn }

    /// False when this app can have no helper, and nothing was done.
    func show(_ banner: AppBanner, pkg: String, label: String, otherwise: @escaping @MainActor () -> Void) -> Bool {
        guard available, !clearing, Store.shared.ownNames, let id = AppBanner.bundleID(for: pkg), let name = AppBanner.fileName(for: label),
              let icon = IconCache.shared.macIcon(for: pkg) else { return false }
        if shown.count >= 500 { shown = [:] }
        shown[banner.id] = pkg
        let helper = Helper(id: id, name: name, icon: icon, home: folder.appending(path: id, directoryHint: .isDirectory))
        waiting[pkg, default: []].append(Job(command: .show(banner), helper: helper, otherwise: otherwise))
        run(pkg)
        return true
    }

    /// Dismissed on the phone.
    func remove(_ id: String, pkg: String?) {
        guard available, !clearing, let pkg = shown.removeValue(forKey: id) ?? pkg, let bundle = AppBanner.bundleID(for: pkg) else { return }
        let home = folder.appending(path: bundle, directoryHint: .isDirectory)
        // One that is being put together is not there yet, and its notification is on the way.
        guard running.contains(pkg) || FileManager.default.fileExists(atPath: home.path) else { return }
        waiting[pkg, default: []].append(Job(command: .remove(id), helper: Helper(id: bundle, name: nil, icon: nil, home: home), otherwise: {}))
        run(pkg)
    }

    /// Switched off, or the phones were forgotten: the notifications leave with the helpers. Those still
    /// to be shown come from AndroMac, unless they are `forgotten` too.
    func clear(forgotten: Bool = true) async {
        guard available else { return }
        // Whoever deletes the folder next has to find the first one finished.
        while clearing { try? await Task.sleep(for: .milliseconds(50)) }
        clearing = true
        forgetting = forgotten
        defer { clearing = false; forgetting = false }
        let dropped = waiting.values.joined()
        waiting = [:]
        shown = [:]
        for job in dropped {
            job.discardPicture()
            if !forgotten { job.otherwise() }
        }
        asked = []
        // One that is being put together would bring the folder back.
        while !running.isEmpty { try? await Task.sleep(for: .milliseconds(50)) }
        made = [:]
        await Task.detached { [folder] in
            await withDiscardingTaskGroup { group in
                for home in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
                    guard let app = Helper.app(in: home) else { continue }
                    group.addTask { _ = await Helper.send([.removeAll], to: app, signed: nil) }
                }
            }
            try? FileManager.default.removeItem(at: folder)
        }.value
    }

    private func run(_ pkg: String) {
        guard let program, !running.contains(pkg) else { return }
        running.insert(pkg)
        Task {
            while let jobs = waiting.removeValue(forKey: pkg), let last = jobs.last {
                // The one a notification needs, checked before it is told anything, over the one a removal is content with.
                let helper = jobs.last { $0.helper.name != nil }?.helper ?? last.helper
                let commands = jobs.map(\.command)
                let before = made[pkg]
                let (ready, outcome) = await Task.detached { () -> (Helper.Made?, AppBanner.Outcome?) in
                    if let ready = helper.name == nil ? before : helper.ready(from: program, before: before) {
                        return (ready, await Helper.send(commands, to: ready.app, signed: ready.hash))
                    }
                    // From before AndroMac started, and only told which notification is gone.
                    guard helper.name == nil, let app = Helper.app(in: helper.home) else { return (nil, nil) }
                    return (nil, await Helper.send(commands, to: app, signed: nil))
                }.value
                // Not the one that was made, or it would not start: made anew the next time.
                made[pkg] = outcome == nil ? nil : ready
                jobs.forEach { $0.discardPicture() }
                let gone = Set((jobs + waiting[pkg, default: []]).compactMap { if case .remove(let id) = $0.command { id } else { nil } })
                var ids: [String] = []
                for job in jobs {
                    // Dismissed on the phone in the meantime, or the phone was forgotten.
                    guard case .show(let banner) = job.command, !gone.contains(banner.id), !forgetting else { continue }
                    if outcome == .done { ids.append(banner.id) } else { job.otherwise() }
                }
                // An earlier text of the same notification may have come from AndroMac.
                if !ids.isEmpty { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids) }
                if outcome == .notAsked, let ready, asked.insert(pkg).inserted {
                    // Lives until the user answers, so it does not hold up the next notification.
                    Task.detached { _ = await Helper.send([.ask], to: ready.app, signed: ready.hash, limit: .seconds(600)) }
                }
            }
            running.remove(pkg)
        }
    }

    /// One phone app's helper on disk.
    private struct Helper: Sendable {
        let id: String
        /// nil only to reach the one that is there.
        let name: String?
        let icon: Data?
        let home: URL

        struct Made: Sendable {
            let app: URL
            let stamp: String
            /// The code directory hash of the helper as it was signed.
            let hash: Data
        }

        static func app(in home: URL) -> URL? {
            (try? FileManager.default.contentsOfDirectory(at: home, includingPropertiesForKeys: nil))?.first { $0.pathExtension == "app" }
        }

        /// The helper, made anew when AndroMac was started again or the app's name or icon has changed.
        func ready(from program: URL, before: Made?) -> Made? {
            guard let name, let icon else { return nil }
            let app = home.appending(path: name + ".app", directoryHint: .isDirectory)
            let stamp = name + SHA256.hash(data: icon).lowercaseHex
            if let before, before.stamp == stamp, FileManager.default.fileExists(atPath: app.path) { return before }
            guard let host = Self.requirement else { return nil }

            let files = FileManager.default
            // shortcut: another program of this user could change the draft while it is being signed. It could as well
            // replace the finished helper, which macOS itself starts for a click; only a folder that is AndroMac's alone ends both.
            // Put together aside and moved into place, so a half-made one never runs.
            let draft = home.deletingLastPathComponent().appending(path: ".\(UUID().uuidString)", directoryHint: .isDirectory)
            defer { try? files.removeItem(at: draft) }
            do {
                let contents = draft.appending(path: name + ".app/Contents", directoryHint: .isDirectory)
                for part in ["MacOS", "Resources"] {
                    try files.createDirectory(at: contents.appending(path: part), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
                }
                let binary = contents.appending(path: "MacOS/AndroMacBanner")
                // Its bytes, not a copy of the file: a copy keeps the mark macOS puts on downloads.
                try Data(contentsOf: program).write(to: binary)
                try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: binary.path)
                try icon.write(to: contents.appending(path: "Resources/AppIcon.icns"))
                let values: [String: Any] = [
                    "CFBundleIdentifier": id, "CFBundleName": name, "CFBundleDisplayName": name, "CFBundleExecutable": "AndroMacBanner",
                    "CFBundleIconFile": "AppIcon", "CFBundlePackageType": "APPL", "CFBundleShortVersionString": "1", "CFBundleVersion": "1",
                    "LSMinimumSystemVersion": "14.0", "LSUIElement": true, "AndroMacRequirement": host,
                    "AndroMacHost": Bundle.main.bundleIdentifier ?? "dev.andromac",
                ]
                try PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0).write(to: contents.appending(path: "Info.plist"))
                let sign = Process()
                sign.executableURL = URL(filePath: "/usr/bin/codesign")
                sign.arguments = ["--force", "--sign", "-", "--options", "runtime", contents.deletingLastPathComponent().path]
                sign.standardError = FileHandle.nullDevice
                try sign.run()
                sign.waitUntilExit()
                guard sign.terminationStatus == 0, let hash = Self.hash(of: contents.deletingLastPathComponent()) else { return nil }
                try? files.removeItem(at: home)
                try files.moveItem(at: draft, to: home)
                LSRegisterURL(app as CFURL, true)
                return Made(app: app, stamp: stamp, hash: hash)
            } catch {
                NSLog("AndroMac: could not make a notification helper — %@", error.localizedDescription)
                return nil
            }
        }

        private static func hash(of app: URL) -> Data? {
            var code: SecStaticCode?, info: CFDictionary?
            guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
                  SecCodeCopySigningInformation(code, [], &info) == errSecSuccess else { return nil }
            return (info as? [CFString: Any])?[kSecCodeInfoUnique] as? Data
        }

        /// What tells this AndroMac from another program with its identifier: the helper hands an answer to no other.
        private static let requirement: String? = {
            var me: SecCode?, onDisk: SecStaticCode?, requirement: SecRequirement?, text: CFString?
            guard SecCodeCopySelf([], &me) == errSecSuccess, let me, SecCodeCopyStaticCode(me, [], &onDisk) == errSecSuccess, let onDisk,
                  SecCodeCopyDesignatedRequirement(onDisk, [], &requirement) == errSecSuccess, let requirement,
                  SecRequirementCopyString(requirement, [], &text) == errSecSuccess else { return nil }
            return text as String?
        }()

        /// Started directly rather than opened, so what it shows goes through a pipe nobody else can read.
        /// nil when it could not be started or did not end by itself.
        static func send(_ commands: [AppBanner.Command], to app: URL, signed: Data?, limit: Duration = .seconds(5)) async -> AppBanner.Outcome? {
            guard let input = try? JSONEncoder().encode(commands),
                  let child = Child(app.appending(path: "Contents/MacOS/AndroMacBanner"), signed: signed) else { return nil }
            let timeout = Task {
                try await Task.sleep(for: limit)
                kill(child.pid, SIGKILL)
            }
            child.write(input)
            let status = await child.ended()
            timeout.cancel()
            return status.flatMap(AppBanner.Outcome.init)
        }
    }

    /// A helper that is running. Any program of this user can write to the folder the helpers are in, so
    /// the one that starts is checked before its first instruction, and it never counts as part of
    /// AndroMac: what the user has allowed AndroMac, such as typing a code, is not its to use.
    private struct Child: Sendable {
        let pid: pid_t
        private let input: Int32

        /// `signed` is the hash of the code it has to be; nil for a run that is told nothing private.
        init?(_ program: URL, signed: Data?) {
            typealias Disclaim = @convention(c) (UnsafeMutablePointer<posix_spawnattr_t?>, Int32) -> Int32
            guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_spawnattrs_setdisclaim") else { return nil }
            var ends: [Int32] = [0, 0], attributes: posix_spawnattr_t?, files: posix_spawn_file_actions_t?
            guard pipe(&ends) == 0 else { return nil }
            defer { close(ends[0]) }
            posix_spawnattr_init(&attributes)
            posix_spawn_file_actions_init(&files)
            defer {
                posix_spawnattr_destroy(&attributes)
                posix_spawn_file_actions_destroy(&files)
            }
            posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_START_SUSPENDED | POSIX_SPAWN_CLOEXEC_DEFAULT))
            posix_spawn_file_actions_adddup2(&files, ends[0], 0)
            for output: Int32 in [1, 2] { posix_spawn_file_actions_addopen(&files, output, "/dev/null", O_WRONLY, 0) }
            var pid: pid_t = 0
            let arguments = [strdup(program.path), strdup("--commands"), nil]
            defer { arguments.forEach { free($0) } }
            guard unsafeBitCast(symbol, to: Disclaim.self)(&attributes, 1) == 0,
                  posix_spawn(&pid, program.path, &files, &attributes, arguments, environ) == 0 else {
                close(ends[1])
                return nil
            }
            if let signed, !Self.is(pid, signed) {
                kill(pid, SIGKILL)
                waitpid(pid, nil, 0)
                close(ends[1])
                return nil
            }
            // A helper that ends early must not take AndroMac with it.
            _ = fcntl(ends[1], F_SETNOSIGPIPE, 1)
            kill(pid, SIGCONT)
            self.pid = pid
            input = ends[1]
        }

        private static func `is`(_ pid: pid_t, _ hash: Data) -> Bool {
            var code: SecCode?, requirement: SecRequirement?
            guard SecCodeCopyGuestWithAttributes(nil, [kSecGuestAttributePid: pid] as CFDictionary, [], &code) == errSecSuccess, let code,
                  SecRequirementCreateWithString("cdhash H\"\(hash.lowercaseHex)\"" as CFString, [], &requirement) == errSecSuccess
            else { return false }
            return SecCodeCheckValidity(code, [], requirement) == errSecSuccess
        }

        func write(_ data: Data) {
            try? FileHandle(fileDescriptor: input, closeOnDealloc: true).write(contentsOf: data)
        }

        /// The exit status; nil when it was killed.
        func ended() async -> Int32? {
            await withCheckedContinuation { done in
                DispatchQueue.global(qos: .utility).async {
                    var status: Int32 = 0
                    while waitpid(pid, &status, 0) == -1 && errno == EINTR {}
                    done.resume(returning: status & 0x7f == 0 ? (status >> 8) & 0xff : nil)
                }
            }
        }
    }
}
