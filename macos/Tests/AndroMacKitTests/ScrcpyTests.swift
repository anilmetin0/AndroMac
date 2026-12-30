// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

struct ScrcpyTests {
    @Test func resolutionPreferences() {
        typealias Size = Scrcpy.Resolution
        #expect([0, 1920, 1280, 1024].compactMap(Size.init(rawValue:)) == [.native, .high, .balanced, .battery])
    }

    @Test func qualityMigrationAndCapabilities() throws {
        let name = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let phone = Scrcpy.Capabilities(display: "supportedRefreshRates [120.00001, 30.0] supportedModes [{fps=60.0}]",
                                        codecs: Scrcpy.Capabilities.codecs("--video-codec=h264 a\n--video-codec=h265 b"))
        #expect(phone.rates == [30, 60, 120])
        #expect(phone.codecs == ["h264", "h265"])
        for profile in Scrcpy.Resolution.allCases {
            defaults.set(profile.rawValue, forKey: "mirrorMaxSize")
            let picture = switch profile {
            case .automatic: ["--max-size=1600", "--video-bit-rate=16M", "--video-codec=h265"]
            case .native: ["--video-bit-rate=32M", "--video-codec=h265"]      // every pixel and every frame
            case .high: ["--max-size=1920", "--video-bit-rate=16M", "--video-codec=h265"]
            case .balanced: ["--max-size=1280", "--video-bit-rate=4M", "--max-fps=60"]
            case .battery: ["--max-size=1024", "--video-bit-rate=2M", "--max-fps=30"]
            }
            #expect(Scrcpy.Quality.load(defaults).arguments(displayPixels: 1600, capabilities: phone) == picture + ["--audio-bit-rate=256K", "--stay-awake"])
        }
        // A phone without H.265 gets what it has.
        #expect(Scrcpy.Quality(profile: .native).arguments(displayPixels: 1600, capabilities: .init(display: "", codecs: Scrcpy.Capabilities.codecs("")))
            == ["--video-bit-rate=32M", "--audio-bit-rate=256K", "--stay-awake"])
        // A preset saved by an older version means what it means today.
        var older = Scrcpy.Quality(profile: .native)
        (older.mbps, older.codec, older.awake) = (8, "h264", false)
        defaults.set(try JSONEncoder().encode(older), forKey: "mirrorQuality")
        #expect(Scrcpy.Quality.load(defaults).arguments(displayPixels: 1600, capabilities: phone) == ["--video-bit-rate=32M", "--video-codec=h265", "--audio-bit-rate=256K"])
        defaults.removeObject(forKey: "mirrorQuality")
        defaults.set(false, forKey: "mirrorAudio")
        defaults.set(false, forKey: "mirrorStayAwake")
        defaults.set(true, forKey: "mirrorScreenOff")
        var q = Scrcpy.Quality.load(defaults)
        #expect(!q.audio && !q.awake && q.screenOff)
        q.profile = nil
        q.size = 1728
        q.codec = "av1"
        q.fps = 90
        defaults.set(try JSONEncoder().encode(q), forKey: "mirrorQuality")
        #expect(Scrcpy.Quality.load(defaults) == q)
        #expect(q.arguments(displayPixels: 1600, capabilities: phone) == ["--max-size=1728", "--video-bit-rate=2M", "--no-audio", "--turn-screen-off"])
        // Saved before the keyboard setting existed.
        #expect(!String(decoding: try JSONEncoder().encode(q), as: UTF8.self).contains("hardwareKeyboard"))
        q.hardwareKeyboard = true
        #expect(q.arguments(displayPixels: 1600, capabilities: phone).last == "--keyboard=uhid")
    }

    @Test func appWindow() throws {
        let app = try #require(PhoneApp(pkg: "com.android.settings", label: "Settings"))
        // The phone's own size and density: no numbers after --new-display.
        #expect(Scrcpy.appArguments(app, height: 760).starts(with:
            ["--new-display", "--window-height=760", "--start-app=com.android.settings"]))
        // Never sharper than this display shows; a lower limit of the user's stays.
        var q = Scrcpy.Quality.load(try #require(UserDefaults(suiteName: UUID().uuidString)))
        let phone = Scrcpy.Capabilities(display: "", codecs: Scrcpy.Capabilities.codecs(""))
        for (size, limit) in [(0, 1600), (-1, 1600), (3840, 1600), (1024, 1024)] {
            q.size = size
            #expect(q.arguments(displayPixels: 1600, capabilities: phone, app: true).contains("--max-size=\(limit)"))
        }
        // Turning the phone's screen off is for mirroring it, not for a window beside it.
        q.screenOff = true
        #expect(!q.arguments(displayPixels: 1600, capabilities: phone, app: true).contains("--turn-screen-off"))
        #expect(q.arguments(displayPixels: 1600, capabilities: phone).contains("--turn-screen-off"))
    }

    @Test func somebodyPicksUpThePhone() {
        #expect(Scrcpy.isTouch("/dev/input/event0: EV_KEY       KEY_POWER            DOWN\r\n"))
        #expect(Scrcpy.isTouch("/dev/input/event3: EV_ABS       ABS_MT_TRACKING_ID   00000000\r\n"))
        #expect(!Scrcpy.isTouch("add device 1: /dev/input/event7\r\n/dev/input/event7: EV_KEY       KEY_A                DOWN\r\n"))
    }

    @Test func appWindowsStandSideBySide() {
        // Middle, right, left, then the same three a little further along.
        let x = (0..<4).map { Scrcpy.windowX(slot: $0, width: 400, in: 0...1500) }
        #expect(x == [550, 962, 138, 578])
        // No room for a second one, and a window wider than the display starts at its edge.
        #expect(Scrcpy.windowX(slot: 1, width: 400, in: 100...600) == 178)
        #expect(Scrcpy.windowX(slot: 0, width: 900, in: 100...600) == 100)
    }

    @Test func checkBeforeTheScreenOpens() {
        let now = Date(), hour = 3600.0
        func ago(_ hours: Double) -> Date { now.addingTimeInterval(-hours * hour) }
        func due(_ check: Scrcpy.Check, _ confirmed: Date?, mac: Double, phone: Double?) -> Bool {
            check.due(confirmed: confirmed, macUnlocked: ago(mac), phoneUnlocked: phone.map(ago), now: now)
        }
        #expect(!due(.afterBreak, nil, mac: 1, phone: 3))
        #expect(due(.afterBreak, nil, mac: 5, phone: 1))
        #expect(!due(.afterBreak, nil, mac: 5, phone: 0))          // unlocked for this window
        #expect(due(.afterBreak, nil, mac: 1, phone: 5))
        #expect(due(.afterBreak, nil, mac: 1, phone: nil))         // a phone that does not say
        #expect(!due(.afterBreak, ago(3), mac: 9, phone: 9))       // confirmed since
        #expect(due(.afterBreak, ago(4), mac: 9, phone: 9))
        #expect(due(.always, nil, mac: 0, phone: 0))
        #expect(!due(.always, now.addingTimeInterval(-30), mac: 0, phone: 0))
        #expect(due(.always, ago(1), mac: 0, phone: 0))
        #expect(!due(.never, nil, mac: 99, phone: 99))
    }

    @Test func phoneApps() {
        // scrcpy reads `+` and `?` in front of a name as commands, and the name is part of a path.
        for bad in ["", "settings", "+com.a.b", "?firefox", "com..a", "com.a/../b", "com.a b", "com.1a", String(repeating: "a.b", count: 100)] {
            #expect(PhoneApp(pkg: bad, label: "x") == nil, "\(bad)")
        }
        let apps = PhoneApp.list([["pkg": "com.b", "label": "zebra"], ["pkg": "com.a", "label": "Apple"],
                                  ["pkg": "com.b", "label": "again"], ["pkg": "com.c"], ["label": "no name"], ["pkg": 3]])
        #expect(apps.map(\.pkg) == ["com.a", "com.c", "com.b"])
        #expect(apps[1].label == "com.c")
    }

    @Test func checkInterval() {
        let now = Date()
        #expect(!Scrcpy.checkDue(last: now.addingTimeInterval(-86399), now: now, interval: 86400))
        #expect(Scrcpy.checkDue(last: now.addingTimeInterval(-86400), now: now, interval: 86400))
        #expect(Scrcpy.checkDue(last: now.addingTimeInterval(1), now: now, interval: 86400))
        #expect(Scrcpy.newer("5.1", than: "5.0.1"))
    }

    @Test func versionsAndDigest() {
        #expect(Scrcpy.newer("5.10", than: "5.9.9"))
        #expect(!Scrcpy.newer("5.1", than: "5.1.0"))
        #expect(!Scrcpy.newer("../6.0", than: "5.1"))
        #expect(Scrcpy.installsItself("5.3", over: "5.2", bundled: "5.1"))
        #expect(!Scrcpy.installsItself("5.2", over: "5.2", bundled: "5.1"))
        #expect(!Scrcpy.installsItself("6.0", over: "5.2", bundled: "5.1"))
    }

    /// Reads the script itself: the app reads the same one from the repository.
    @Test func onlyTheDownloadTheRepositoryNamesGoesInByItself() throws {
        let script = try String(contentsOf: URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../scripts/fetch-scrcpy.sh"), encoding: .utf8)
        let version = String(try #require(script.firstMatch(of: /\nVERSION="([0-9.]+)"\n/)).1)
        let hash = String(try #require(script.firstMatch(of: /\nSHA256="([0-9a-f]{64})"\n/)).1)
        #expect(Scrcpy.vouched(version, digest: "sha256:" + hash, by: script))
        #expect(!Scrcpy.vouched("99.0", digest: "sha256:" + hash, by: script))
        #expect(!Scrcpy.vouched(version, digest: "sha256:" + String(repeating: "0", count: 64), by: script))
        #expect(!Scrcpy.vouched(version, digest: "sha256:" + hash, by: ""))
        #expect(Scrcpy.digest(Data("abc".utf8)) == "sha256:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(throws: Scrcpy.Failure.self) {
            try Scrcpy.install(Data(), digest: "sha256:abc", folder: "v", version: "5.1", in: .temporaryDirectory) { _ in }
        }
    }

    @Test func archiveLimitIncludesTheLastChunk() throws {
        func read(limit: Int) throws -> Data {
            let pipe = Pipe()
            try pipe.fileHandleForWriting.write(contentsOf: Data([1, 2, 3]))
            try pipe.fileHandleForWriting.close()
            return try Scrcpy.readArchive(pipe.fileHandleForReading, limit: limit)
        }
        #expect(try read(limit: 3) == Data([1, 2, 3]))
        #expect(throws: Scrcpy.Failure.self) { try read(limit: 2) }
    }

    @Test func pathsAndLinks() throws {
        func entry(_ path: String, type: UInt8 = 48) -> Data {
            var data = Data(count: 1024)
            data.replaceSubrange(0..<path.utf8.count, with: path.utf8)
            data[124] = 49
            data[156] = type
            return data
        }
        let valid = Scrcpy.files.reduce(Data()) { $0 + entry("v/" + $1) } + Data(count: 1024)
        #expect(try Scrcpy.unpack(valid, folder: "v").count == 5)
        for bad in [entry("/tmp/a"), entry("v/../a"), entry("../a"), entry("v/a", type: 50), entry("v/a", type: 49)] {
            #expect(throws: Scrcpy.Failure.self) { try Scrcpy.unpack(bad + valid, folder: "v") }
        }
    }

    @Test func fallback() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let dir = root.appendingPathComponent("5.1")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        for name in Scrcpy.files {
            try Data([1]).write(to: dir.appendingPathComponent(name))
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.appendingPathComponent(name).path)
        }
        try JSONEncoder().encode(Scrcpy.hashes(dir)).write(to: dir.appendingPathComponent(Scrcpy.receipt))
        let ours = Scrcpy.digest(try Data(contentsOf: dir.appendingPathComponent(Scrcpy.receipt)))
        #expect(Scrcpy.installed(in: root, bundled: "5.0") { ours }?.path == dir.path)
        #expect(Scrcpy.installed(in: root, bundled: "5.0") { nil } == nil)          // put there by somebody else
        #expect(Scrcpy.installed(in: root, bundled: "5.0") { "sha256:0" } == nil)
        #expect(Scrcpy.installed(in: root, bundled: "5.1") { ours } == nil)
        let receipt = dir.appendingPathComponent(Scrcpy.receipt)
        let saved = root.appendingPathComponent("saved")
        try fm.moveItem(at: receipt, to: saved)
        try fm.createSymbolicLink(at: receipt, withDestinationURL: saved)
        #expect(!Scrcpy.hasReceipt(dir))
        #expect(Scrcpy.installed(in: root, bundled: "5.0") { ours } == nil)
        try fm.removeItem(at: receipt)
        try fm.moveItem(at: saved, to: receipt)
        #expect(Scrcpy.hasReceipt(dir))
        try Data([2]).write(to: dir.appendingPathComponent("adb"))
        #expect(Scrcpy.installed(in: root, bundled: "5.0") { ours } == nil)
        try fm.removeItem(at: dir.appendingPathComponent("scrcpy"))
        #expect(Scrcpy.installed(in: root, bundled: "5.0") { ours } == nil)
    }

    @Test func unencryptedAdbIsNoticed() {
        for said in ["adb-plain=[]", "adb-plain=[0]", "adb-plain=[-1-1]"] { #expect(!AdbOutput.takesPlain(said)) }
        #expect(AdbOutput.takesPlain("adb-plain=[0]", serial: "10.0.0.5:5555"))
        #expect(!AdbOutput.takesPlain("adb-plain=[0]", serial: "10.0.0.5:38937"))
        for said in ["adb-plain=[5555]", "adb-plain=[05555]", ""] { #expect(AdbOutput.takesPlain(said)) }
        #expect(AdbOutput.isWireless("adb-X-1._adb-tls-connect._tcp") && AdbOutput.isWireless("10.0.0.5:41000") && !AdbOutput.isWireless("R5CY12"))
    }

    @Test func portFromAdbsOwnConnection() {
        let said = "p20854\nf13\nn10.0.0.2:58820->10.0.0.5:38937\nf14\nn10.0.0.2:58821->10.0.0.50:41111\n"
        #expect(AdbOutput.address(of: "10.0.0.5", lsof: said) == "10.0.0.5:38937")
        #expect(AdbOutput.address(of: "10.0.0.9", lsof: said) == nil && AdbOutput.address(of: "10.0.0.5", lsof: "") == nil)
    }

    @Test func androidThatLetsStrangersIn() {
        func about(_ os: String, _ patch: String) -> Bool? {
            PairedDevice.About(hello: ["device": ["model": "Pixel", "os": os, "patch": patch]])?.letsStrangersIn
        }
        for (os, patch) in [("14", "2026-04-05"), ("16", "2025-12-01"), ("16.1", "2026-04-30")] { #expect(about(os, patch) == true, "\(os) \(patch)") }
        for (os, patch) in [("16", "2026-05-01"), ("13", "2024-01-01"), ("17", "2026-04-01"), ("16", ""), ("", "2025-01-01")] { #expect(about(os, patch) == false, "\(os) \(patch)") }
    }

    @Test func speedOfWhatArrived() throws {
        // 14 Mb/s in pieces of 10 ms, after a burst that had piled up.
        let steady = [(at: 0.0, bytes: 300_000)] + (1...110).map { (at: Double($0) / 100, bytes: 17_500) }
        #expect(abs(try #require(Scrcpy.megabits(steady)) - 14) < 0.7)
        // A quarter of a second in which nothing came does not count for the rest.
        let paused = steady.filter { !(0.5..<0.75).contains($0.at) }
        #expect(abs(try #require(Scrcpy.megabits(paused)) - 14) < 0.7)
        #expect(abs(try #require(Scrcpy.megabits([(0, 1), (0.05, 1_000_000), (0.1, 1_000_000)])) - 160) < 1)
        #expect(Scrcpy.megabits([]) == nil && Scrcpy.megabits([(0, 50_000), (1, 100)]) == nil)
    }

    @Test func pictureFitsTheWiFi() {
        let full = Scrcpy.Quality(profile: .native)
        #expect(full.fitted(to: nil, displayPixels: 1900) == full)          // a cable
        #expect(full.fitted(to: 200, displayPixels: 1900) == full)
        let fair = full.fitted(to: 80, displayPixels: 1900)
        #expect((fair.mbps, fair.size, fair.fps) == (24, 0, 0))
        let slow = full.fitted(to: 45, displayPixels: 1900)
        #expect((slow.mbps, slow.size, slow.fps) == (13, 1900, 60))
        #expect(full.fitted(to: 0.5, displayPixels: 1900).mbps == 4)
        var own = full
        own.profile = nil
        #expect(own.fitted(to: 5, displayPixels: 1900) == own)
        #expect(Scrcpy.Quality(profile: .battery).fitted(to: 3, displayPixels: 1900).mbps == 2)
    }

    /// scrcpy copies the phone's clipboard to the Mac unless it is told not to, whatever the user's switches say.
    @Test func sessionsWithoutAWindowLeaveTheClipboardAlone() {
        for args in [Scrcpy.Quality(profile: .native).soundArguments, Scrcpy.darkArguments] { #expect(args.contains("--no-clipboard-autosync")) }
    }

    @Test func aSwitchKeepsThePreset() throws {
        let defaults = try #require(UserDefaults(suiteName: "andromac.test.quality"))
        defer { defaults.removePersistentDomain(forName: "andromac.test.quality") }
        var saved = Scrcpy.Quality(profile: .native)
        (saved.profile, saved.onTop) = (nil, true)
        defaults.set(try JSONEncoder().encode(saved), forKey: "mirrorQuality")
        #expect(Scrcpy.Quality.load(defaults).profile == .native && Scrcpy.Quality.load(defaults).onTop)
        saved.mbps = 9
        defaults.set(try JSONEncoder().encode(saved), forKey: "mirrorQuality")
        #expect(Scrcpy.Quality.load(defaults).profile == nil)
    }
}
