// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// What `adb devices` and `adb mdns services` print, parsed. Screen mirroring (the app's
/// `ScreenMirror`) matches these against the address a phone's session came from.
public enum AdbOutput {

    public struct Device: Equatable, Sendable {
        public let serial: String
        public let state: String
    }

    public struct Service: Equatable, Sendable {
        public let name: String
        /// `_adb-tls-connect._tcp` or `_adb-tls-pairing._tcp`.
        public let type: String
        /// `ip:port`.
        public let address: String
        public var host: String { String(address.split(separator: ":").first ?? "") }
    }

    /// A header line, then `serial<TAB>state`. adb's own `* daemon started` chatter is skipped.
    public static func devices(_ output: String) -> [Device] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            let fields = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard fields.count >= 2, !line.hasPrefix("List of"), !line.hasPrefix("*") else { return nil }
            return Device(serial: fields[0], state: fields[1])
        }
    }

    /// A header line, then `instance<TAB>_adb-tls-….tcp<TAB>ip:port`.
    public static func services(_ output: String) -> [Service] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            let fields = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard fields.count >= 3, fields[1].hasPrefix("_adb"), fields[2].contains(":") else { return nil }
            return Service(name: fields[0], type: fields[1].trimmingCharacters(in: CharacterSet(charactersIn: ".")),
                           address: fields[2])
        }
    }

    /// What `adb version` says: the protocol between adb and its server (1.0.41), and the release (37.0.4).
    public struct Version: Equatable, Sendable {
        let speaks: String
        let release: AppVersion

        public func isNewer(than other: Version) -> Bool { speaks == other.speaks && release > other.release }
    }

    public static func version(_ out: String) -> Version? {
        guard let found = out.firstMatch(of: /version (\d+\.\d+\.\d+)\s+Version (\d+\.\d+\.\d+)/),
              let release = AppVersion.find(in: String(found.2)) else { return nil }
        return Version(speaks: String(found.1), release: release)
    }

    /// The ready device at this address: `ip:port`, or the mDNS instance name adb uses for a phone
    /// it connected to by itself after pairing.
    public static func ready(_ devices: [Device], at host: String, services: [Service]) -> String? {
        let names = services.filter { $0.host == host }.map(\.name)
        return devices.first { device in
            device.state == "device" && (
                device.serial.hasPrefix("\(host):")
                    || names.contains { !$0.isEmpty && device.serial.hasPrefix($0) }
            )
        }?.serial
    }

    /// The other end of adb's connection to `host`, from `lsof -Fn`: `n192.168.1.5:5678->192.168.1.7:38937`.
    public static func address(of host: String, lsof: String) -> String? {
        lsof.split(whereSeparator: \.isNewline).compactMap { $0.components(separatedBy: "->").last }
            .first { $0.hasPrefix("\(host):") && $0.dropFirst(host.count + 1).allSatisfy(\.isNumber) }
    }

    public static func isWireless(_ serial: String) -> Bool { serial.contains(":") || serial.contains("._adb") }

    /// What `takesPlain` and `letsStrangersIn` read.
    public static let askPlain = "echo adb-plain=[$(getprop service.adb.tcp.port)$(getprop persist.adb.tcp.port)]; "
        + "echo adb-patch=[$(getprop ro.build.version.sdk) $(getprop ro.build.version.security_patch)]"

    /// CVE-2026-0073: Android 14 to 16 before the patch of May 2026 takes anybody on the network for a computer
    /// it was paired with. A Google Play system update can have fixed it too, which nothing here shows.
    public static func letsStrangersIn(_ said: String) -> Bool {
        guard let found = said.firstMatch(of: /adb-patch=\[(\d+) (\d{4}-\d{2}-\d{2})\]/), let sdk = Int(found.1) else { return false }
        return (34...36).contains(sdk) && found.2 < "2026-05-01"
    }

    /// Whether this very connection is the open one: at the port the phone `said`, or at the usual one.
    /// An encrypted connection beside an open port is still encrypted.
    public static func isPlain(_ serial: String, _ said: String) -> Bool {
        guard isWireless(serial), !serial.contains("._adb-tls-connect._tcp") else { return false }
        guard let port = serial.split(separator: ":").last, serial.contains(":"), port != "5555" else { return true }
        guard let found = said.firstMatch(of: /adb-plain=\[(-?\d*)\]/) else { return true }
        return found.1.contains(port)
    }

    /// `adb tcpip`, which sends everything in the open. Its usual port alone says so: over such a connection
    /// somebody in between could change what the phone `said`.
    public static func takesPlain(_ said: String, serial: String = "") -> Bool {
        serial.hasSuffix(":5555") || serial.contains("._adb._tcp") || !["", "0", "-1", "00", "-1-1", "0-1", "-10"].contains { said.contains("adb-plain=[\($0)]") }
    }
}

/// What a phone reads from "Pair device with QR code": the name it then announces its pairing service
/// under, and the password for it. Android's own format, as Android Studio shows it. Made for one pairing.
public struct AdbInvitation: Equatable, Sendable {
    public let name: String
    public let password: String

    public init() {
        // The phone splits the text at `;`, so letters and digits only.
        let letters = Array("ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789")
        func random(_ count: Int) -> String { String((0..<count).map { _ in letters.randomElement()! }) }
        name = "andromac-" + random(10)
        password = random(16)
    }

    public var text: String { "WIFI:T:ADB;S:\(name);P:\(password);;" }

    /// Where the phone that read it waits. Nobody else on the network knows the name.
    public func service(in services: [AdbOutput.Service]) -> AdbOutput.Service? {
        services.first { $0.type == "_adb-tls-pairing._tcp" && $0.name == name }
    }
}
