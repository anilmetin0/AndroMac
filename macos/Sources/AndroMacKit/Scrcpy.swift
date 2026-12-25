// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import CryptoKit
import Foundation

public enum Scrcpy {
    public enum Resolution: Int, Codable, CaseIterable, Sendable {
        case automatic = -1, native = 0, high = 1920, balanced = 1280, battery = 1024
    }

    public struct Capabilities: Equatable, Sendable {
        public let rates: [Int]
        public let codecs: [String]

        public init(display: String, encoders: String) {
            let line = display.split(separator: "\n").first { $0.contains("supportedModes") } ?? ""
            let candidates = line.matches(of: /(?:fps|refreshRate)[= ]+([0-9.]+)/).compactMap { Double($0.1) }
            let extra = line.firstMatch(of: /supportedRefreshRates[ =]+\[([0-9., ]+)\]/)?.1 ?? ""
            let rates = candidates + extra.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            let available = Set(rates.map { $0.rounded() })
            self.rates = [30, 60, 90, 120].filter { available.contains(Double($0)) }
            codecs = ["h264", "h265", "av1"].filter { encoders.contains("--video-codec=\($0) ") }
        }
    }

    public struct Quality: Codable, Equatable, Sendable {
        public var profile: Resolution?
        public var size: Int
        public var fps: Int
        public var mbps: Int
        public var codec = "h264"
        public var audio = true
        public var source = "output"
        public var screenOff = false
        public var awake = true
        public var onTop = false
        /// Typed as a keyboard plugged into the phone, by the phone's own layout. scrcpy's default
        /// can type no letter outside ASCII and a few accents: ş, ğ and ı never arrive. Optional,
        /// so that settings saved before it still decode.
        public var hardwareKeyboard: Bool?

        public init(profile: Resolution) {
            self.profile = profile
            size = profile.rawValue
            // 0 is no limit: every frame the phone's display draws.
            fps = profile == .battery ? 30 : profile == .balanced ? 60 : 0
            mbps = profile == .battery ? 2 : profile == .balanced ? 4 : profile == .native ? 32 : 16
            if profile != .battery, profile != .balanced { codec = "h265" }
        }

        public static func load(_ defaults: UserDefaults) -> Self {
            if let data = defaults.data(forKey: "mirrorQuality"),
               var saved = try? JSONDecoder().decode(Self.self, from: data) {
                // A preset means what it means today; numbers the owner chose stay.
                if let profile = saved.profile {
                    let today = Self(profile: profile)
                    (saved.size, saved.fps, saved.mbps, saved.codec) = (today.size, today.fps, today.mbps, today.codec)
                }
                return saved
            }
            var q = Self(profile: Resolution(rawValue: defaults.integer(forKey: "mirrorMaxSize")) ?? .native)
            q.audio = defaults.object(forKey: "mirrorAudio") as? Bool ?? true
            q.awake = defaults.object(forKey: "mirrorStayAwake") as? Bool ?? true
            q.screenOff = defaults.bool(forKey: "mirrorScreenOff")
            return q
        }

        /// A picture larger than the Wi-Fi carries piles up on its way and comes later and later. `link` is
        /// what it carried a moment ago, in megabits a second; part of that stays free, for it varies.
        /// Numbers the owner chose stay.
        public func fitted(to link: Double?, displayPixels: Int) -> Self {
            guard profile != nil, let link, link * 0.6 < Double(mbps) else { return self }
            var fitted = self
            fitted.mbps = max(4, Int(link * 0.6))
            guard fitted.mbps < 16 else { return fitted }
            // Too little for every pixel and frame of the phone: none that the window cannot show.
            if displayPixels > 0, size == 0 || size > displayPixels { fitted.size = displayPixels }
            if fps == 0 || fps > 60 { fitted.fps = 60 }
            return fitted
        }

        /// Sound alone: no window, no picture and no control. Nobody watches lips, so a longer buffer
        /// takes the crackle out of a busy Wi-Fi network.
        public var soundArguments: [String] {
            ["--no-window", "--audio-buffer=200", "--require-audio"] + (source == "output" ? [] : ["--audio-source=\(source)"])
        }

        /// `app` is an app's own window, never drawn sharper than this display can show.
        public func arguments(displayPixels: Int, capabilities: Capabilities, app: Bool = false) -> [String] {
            var args = [String]()
            let pixels = size == -1 || (app && (size == 0 || size > displayPixels)) ? displayPixels : size
            if pixels > 0 { args.append("--max-size=\(pixels)") }
            if mbps != 8 { args.append("--video-bit-rate=\(mbps)M") }
            if fps > 0, profile != nil || capabilities.rates.contains(fps) { args.append("--max-fps=\(fps)") }
            let selected = capabilities.codecs.contains(codec) ? codec : capabilities.codecs.first
            if let selected, selected != "h264" { args.append("--video-codec=\(selected)") }
            if !audio { args.append("--no-audio") }
            else if source != "output" { args.append("--audio-source=\(source)") }
            // An app window leaves the phone's own screen as it is (`darkArguments`).
            if screenOff && !app { args.append("--turn-screen-off") }
            if awake { args.append("--stay-awake") }
            if onTop { args.append("--always-on-top") }
            if hardwareKeyboard == true { args.append("--keyboard=uhid") }
            return args
        }
    }

    /// One app on a display of its own with the phone's size and density, in a window `height`
    /// pixels tall. Any other density breaks apps that also ask the phone's own screen: Instagram
    /// drew its stories at twice their size on a display that followed the window.
    /// The phone's keyboard stays hidden: the Mac's is the one in use. The phone is kept awake
    /// while the window is open, because a sleeping phone stops drawing the app.
    public static func appArguments(_ app: PhoneApp, height: Int) -> [String] {
        ["--new-display", "--window-height=\(height)",
         "--start-app=\(app.pkg)", "--no-vd-system-decorations", "--display-ime-policy=hide", "--keep-active"]
    }

    /// A session nobody sees, for a phone whose screen was off. A sleeping phone draws no app, so it
    /// wakes the phone and turns the panel off again at once. scrcpy does both only for the phone's
    /// own display, and that needs a picture: the smallest one, once a second, thrown away.
    public static let darkArguments = ["--no-window", "--no-audio", "--turn-screen-off", "--keep-active",
                                       "--record=/dev/null", "--record-format=mkv", "--max-size=128", "--max-fps=1"]

    /// What unlocks the phone, for the standard input of `adb shell`: a command line would show the PIN
    /// to every program on the Mac. Prints `open` or `locked` last. One try and never a second: a phone
    /// locks its owner out after a few wrong ones. Nothing is typed once the lock screen is gone, or
    /// the PIN would land in an app. Nil for what `input text` cannot type.
    public static func unlockScript(_ secret: String) -> String? {
        if secret.hasPrefix(patternMark) { return patternScript(secret.dropFirst(patternMark.count)) }
        guard (4...64).contains(secret.count), !secret.contains("%s"),
              secret.unicodeScalars.allSatisfy({ (0x20...0x7e).contains($0.value) }) else { return nil }
        let typed = secret.replacingOccurrences(of: " ", with: "%s").replacingOccurrences(of: "'", with: "'\\''")
        return """
        locked() { dumpsys window 2>/dev/null | grep -q isKeyguardShowing=true; }
        input keyevent KEYCODE_WAKEUP
        locked || { echo open; exit; }
        wm dismiss-keyguard
        sleep 1
        locked || { echo open; exit; }
        input text '\(typed)'
        sleep 0.5
        locked && input keyevent KEYCODE_ENTER
        for i in 1 2 3 4 5 6 7 8; do locked || { echo open; exit; }; sleep 0.3; done
        echo locked

        """
    }

    /// In front of the dots of a pattern, 1 to 9 row by row, where a PIN or a password would be. It
    /// cannot be typed, so no password starts with it.
    public static let patternMark = "\u{1F}"

    /// The dots after the finger reaches `dot`. A dot it passes over counts too, as on the phone.
    public static func extend(_ dots: [Int], to dot: Int) -> [Int] {
        guard !dots.contains(dot) else { return dots }
        guard let last = dots.last else { return [dot] }
        let (a, b) = (last - 1, dot - 1)
        let between = (a % 3 + b % 3) % 2 == 0 && (a / 3 + b / 3) % 2 == 0 ? (a + b) / 2 + 1 : nil
        return dots + [between].compactMap { $0 }.filter { !dots.contains($0) } + [dot]
    }

    /// `unlockScript` for a pattern. It draws only where the lock screen says its dots are: the finger
    /// comes close to each and then onto it, because one step alone is sometimes missed. Prints
    /// `nogrid` when there are none.
    private static func patternScript(_ digits: Substring) -> String? {
        let dots = digits.compactMap(\.wholeNumberValue)
        guard dots.count == digits.count, (4...9).contains(dots.count), Set(dots).count == dots.count,
              dots.allSatisfy((1...9).contains) else { return nil }
        return """
        locked() { dumpsys window 2>/dev/null | grep -q isKeyguardShowing=true; }
        input keyevent KEYCODE_WAKEUP
        locked || { echo open; exit; }
        wm dismiss-keyguard
        sleep 1
        locked || { echo open; exit; }
        f=/data/local/tmp/andromac-lock.xml
        uiautomator dump $f >/dev/null 2>&1
        b=$(grep -oE 'com\\.android\\.systemui:id/(bouncer_pattern_root|lockPatternView)"[^>]*bounds="[^"]*"' $f | head -n 1 | sed 's/.*bounds="//' | tr -c '0-9\\n' ' ')
        rm -f $f
        set -- $b
        [ $# = 4 ] || { echo nogrid; exit; }
        w=$(($3 - $1)); h=$(($4 - $2)); s=$((w < h ? w : h)); x0=$(($1 + (w - s) / 2)); y0=$(($2 + (h - s) / 2)); x=
        for d in \(dots.map { String($0 - 1) }.joined(separator: " ")); do
        u=$((x0 + s * (2 * (d % 3) + 1) / 6)); v=$((y0 + s * (2 * (d / 3) + 1) / 6))
        if [ -z "$x" ]; then input motionevent DOWN $u $v; input motionevent MOVE $((u + s / 40)) $v
        else input motionevent MOVE $(((x + 9 * u) / 10)) $(((y + 9 * v) / 10)); fi
        input motionevent MOVE $u $v; x=$u; y=$v
        done
        input motionevent UP $x $y
        for i in 1 2 3 4 5 6 7 8; do locked || { echo open; exit; }; sleep 0.3; done
        echo locked

        """
    }

    /// Whether `getevent -l` reports a finger on the screen or the power button.
    public static func isTouch(_ events: String) -> Bool {
        ["BTN_TOUCH", "ABS_MT_TRACKING_ID", "KEY_POWER"].contains(where: events.contains)
    }

    /// Where the left edge of an app window goes: the first in the middle of `area`, the next ones
    /// to its right and left while they fit, and after that each a little further along.
    public static func windowX(slot: Int, width: Double, in area: ClosedRange<Double>) -> Int {
        let gap = 12.0, middle = (area.lowerBound + area.upperBound - width) / 2
        let free = (0..<20).map { (n: Int) -> Double in
            let steps = Double((n + 1) / 2) * (width + gap)
            return n % 2 == 1 ? middle + steps : middle - steps
        }.filter { $0 >= area.lowerBound && $0 + width <= area.upperBound }
        guard !free.isEmpty else { return Int(max(middle, area.lowerBound)) }
        return Int(free[slot % free.count] + Double(slot / free.count) * 28)
    }

    /// When opening the phone's screen asks for Touch ID or the Mac's password first.
    public enum Check: String, CaseIterable, Sendable {
        case afterBreak, always, never

        /// The phone's screen opens here without the phone being unlocked, so somebody must have
        /// unlocked both lately. `phoneUnlocked` is nil from a phone that does not say: not lately.
        public func due(confirmed: Date?, macUnlocked: Date, phoneUnlocked: Date?, now: Date) -> Bool {
            func within(_ date: Date, _ seconds: TimeInterval) -> Bool { now.timeIntervalSince(date) < seconds }
            switch self {
            case .never: return false
            // A retry after pairing or a second window in a row is still the same request.
            case .always: return !(confirmed.map { within($0, 60) } ?? false)
            case .afterBreak:
                let long: TimeInterval = 4 * 3600
                if let confirmed, within(confirmed, long) { return false }
                return !within(macUnlocked, long) || !(phoneUnlocked.map { within($0, long) } ?? false)
            }
        }
    }

    public static func checkDue(last: Date, now: Date, interval: TimeInterval) -> Bool {
        let age = now.timeIntervalSince(last)
        return age < 0 || age >= interval
    }

    public enum Failure: Error { case invalid }

    public static func version(_ value: String) -> AppVersion? {
        guard value.wholeMatch(of: /[0-9]{1,6}\.[0-9]{1,6}(\.[0-9]{1,6})?/) != nil else { return nil }
        return AppVersion.find(in: value + ".0")
    }

    public static func newer(_ candidate: String, than current: String) -> Bool {
        guard let next = version(candidate), let base = version(current) else { return false }
        return next > base
    }

    static func digest(_ data: Data) -> String {
        "sha256:" + Data(SHA256.hash(data: data)).lowercaseHex
    }

    static let files: Set<String> = ["scrcpy", "scrcpy-server", "adb", "scrcpy.png", "LICENSE"]
    static let executables = ["scrcpy", "adb"]
    static let receipt = ".andromac.json"

    static func readArchive(_ input: FileHandle, limit: Int = 128 * 1024 * 1024) throws -> Data {
        var tar = Data()
        while let chunk = try input.read(upToCount: 65536), !chunk.isEmpty {
            guard chunk.count <= limit - tar.count else { throw Failure.invalid }
            tar.append(chunk)
        }
        return tar
    }

    // Only read the flat, short-name tar layout published by Genymobile. Never pass an
    // archive path to the filesystem. Reject links, PAX/GNU overrides and nested paths.
    static func unpack(_ tar: Data, folder: String) throws -> [String: Data] {
        var result = [String: Data]()
        var offset = 0
        while offset + 512 <= tar.count {
            let header = tar[offset..<(offset + 512)]
            if header.allSatisfy({ $0 == 0 }) {
                guard Set(result.keys) == files, tar[offset...].allSatisfy({ $0 == 0 }) else { throw Failure.invalid }
                return result
            }
            func field(_ range: Range<Int>) -> String {
                String(decoding: header[(offset + range.lowerBound)..<(offset + range.upperBound)].prefix { $0 != 0 }, as: UTF8.self)
            }
            let path = field(0..<100)
            let type = header[offset + 156]
            guard field(345..<500).isEmpty, field(157..<257).isEmpty,
                  let size = Int(field(124..<136), radix: 8), size >= 0, size <= tar.count - offset - 512
            else { throw Failure.invalid }
            offset += 512
            if type == 53, path == folder + "/", size == 0 { continue }
            let parts = path.components(separatedBy: "/")
            guard type == 48 || type == 0, parts.count == 2, parts[0] == folder,
                  !["", ".", ".."].contains(parts[1]), !parts[1].contains("\\") else { throw Failure.invalid }
            if let name = files.first(where: { $0 == parts[1] }) {
                guard result[name] == nil, size > 0 else { throw Failure.invalid }
                result[name] = tar.subdata(in: offset..<(offset + size))
            }
            offset += (size + 511) / 512 * 512
        }
        throw Failure.invalid
    }

    static func directory(_ url: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType) == .typeDirectory
    }

    static func hasReceipt(_ dir: URL) -> Bool {
        let path = dir.appendingPathComponent(receipt).path
        return directory(dir) &&
            (try? FileManager.default.attributesOfItem(atPath: path)[.type] as? FileAttributeType) == .typeRegular
    }

    static func hashes(_ dir: URL) throws -> [String: String] {
        var hashes = [String: String]()
        for name in files {
            let url = dir.appendingPathComponent(name)
            guard try FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType == .typeRegular,
                  !executables.contains(name) || FileManager.default.isExecutableFile(atPath: url.path)
            else { throw Failure.invalid }
            hashes[name] = digest(try Data(contentsOf: url, options: .mappedIfSafe))
        }
        return hashes
    }

    /// `trusted` is what `install` returned. The folder is one any program of this user can write to, so
    /// a receipt in it says nothing by itself.
    public static func installed(in root: URL, bundled: String, trusted: () -> String?) -> URL? {
        guard directory(root), let names = try? FileManager.default.contentsOfDirectory(atPath: root.path) else { return nil }
        let candidates = names.filter { newer($0, than: bundled) }
        guard !candidates.isEmpty, let trusted = trusted() else { return nil }
        for name in candidates.sorted(by: { newer($0, than: $1) }) {
            let dir = root.appendingPathComponent(name)
            guard hasReceipt(dir), let data = try? Data(contentsOf: dir.appendingPathComponent(receipt)),
                  digest(data) == trusted,
                  let expected = try? JSONDecoder().decode([String: String].self, from: data),
                  (try? hashes(dir)) == expected else { continue }
            return dir
        }
        return nil
    }

    /// Returns what tells this copy from any other, for `installed`.
    public static func install(_ data: Data, digest expected: String, folder: String, version: String,
                               in root: URL, verify: (URL) throws -> Void) throws -> String {
        guard digest(data) == expected, self.version(version) != nil else { throw Failure.invalid }
        let fm = FileManager.default
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        guard directory(root) else { throw Failure.invalid }
        let stage = root.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: stage, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: stage) }
        let archive = stage.appendingPathComponent("release.gz")
        try data.write(to: archive)
        let gzip = Process(), pipe = Pipe()
        gzip.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
        gzip.arguments = ["-dc", archive.path]
        gzip.standardOutput = pipe
        try gzip.run()
        let tar: Data
        do {
            tar = try readArchive(pipe.fileHandleForReading)
        } catch {
            if gzip.isRunning { gzip.terminate() }
            gzip.waitUntilExit()
            throw error
        }
        gzip.waitUntilExit()
        guard gzip.terminationStatus == 0 else { throw Failure.invalid }
        try fm.removeItem(at: archive)
        // Write verified bytes into new files. Never clear quarantine or alter system policy.
        let unpacked = try unpack(tar, folder: folder)
        for (name, bytes) in unpacked {
            let url = stage.appendingPathComponent(name)
            try bytes.write(to: url, options: .withoutOverwriting)
            try fm.setAttributes([.posixPermissions: executables.contains(name) ? 0o755 : 0o644], ofItemAtPath: url.path)
        }
        try verify(stage)
        // Of what was checked, not of what is on the disk by now.
        let checked = unpacked.mapValues(digest)
        guard try hashes(stage) == checked else { throw Failure.invalid }
        let hashes = try JSONEncoder().encode(checked)
        try hashes.write(to: stage.appendingPathComponent(receipt))
        let dest = root.appendingPathComponent(version)
        if fm.fileExists(atPath: dest.path) {
            guard hasReceipt(dest) else { throw Failure.invalid }
            _ = try fm.replaceItemAt(dest, withItemAt: stage)
        } else {
            try fm.moveItem(at: stage, to: dest)
        }
        for name in (try? fm.contentsOfDirectory(atPath: root.path)) ?? [] where newer(version, than: name) {
            let old = root.appendingPathComponent(name)
            if hasReceipt(old) {
                try? fm.removeItem(at: old)
            }
        }
        return digest(hashes)
    }
}
