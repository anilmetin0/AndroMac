// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Testing
@testable import AndroMacKit

struct AdbOutputTests {

    @Test func theNewerAdbIsTakenUnlessItSpeaksAnotherProtocol() throws {
        func adb(_ speaks: String, _ release: String) throws -> AdbOutput.Version {
            try #require(AdbOutput.version("Android Debug Bridge version \(speaks)\nVersion \(release)-17106620\nInstalled as /x/adb\n"))
        }
        #expect(try adb("1.0.41", "37.0.4").isNewer(than: adb("1.0.41", "37.0.3")))
        #expect(try adb("1.0.41", "37.0.10").isNewer(than: adb("1.0.41", "37.0.9")))
        #expect(try !adb("1.0.41", "37.0.3").isNewer(than: adb("1.0.41", "37.0.3")))
        #expect(try !adb("1.0.42", "38.0.0").isNewer(than: adb("1.0.41", "37.0.3")))
        #expect(AdbOutput.version("adb: error") == nil)
    }

    @Test func parsesDevicesAndSkipsTheChatter() {
        let out = """
        * daemon not running; starting now at tcp:5037
        * daemon started successfully
        List of devices attached
        emulator-5554\tdevice
        192.168.1.42:37831\tdevice
        R58N12ABCDE\tunauthorized

        """
        #expect(AdbOutput.devices(out) == [
            .init(serial: "emulator-5554", state: "device"),
            .init(serial: "192.168.1.42:37831", state: "device"),
            .init(serial: "R58N12ABCDE", state: "unauthorized"),
        ])
    }

    @Test func parsesMdnsServices() {
        let out = """
        List of discovered mdns services
        adb-26011FDH2003ZX-tI8x5W\t_adb-tls-connect._tcp\t192.168.1.42:37831
        adb-26011FDH2003ZX-tI8x5W\t_adb-tls-pairing._tcp.\t192.168.1.42:41005
        """
        let services = AdbOutput.services(out)
        #expect(services.map(\.type) == ["_adb-tls-connect._tcp", "_adb-tls-pairing._tcp"])
        #expect(services.allSatisfy { $0.host == "192.168.1.42" })
    }

    @Test func findsThePhoneByAddressOrByItsMdnsName() {
        let services = AdbOutput.services("adb-ABC-1\t_adb-tls-connect._tcp\t192.168.1.42:37831")
        let byName = [AdbOutput.Device(serial: "adb-ABC-1._adb-tls-connect._tcp", state: "device")]
        #expect(AdbOutput.ready(byName, at: "192.168.1.42", services: services) == "adb-ABC-1._adb-tls-connect._tcp")

        let byAddress = [AdbOutput.Device(serial: "192.168.1.42:5555", state: "device")]
        #expect(AdbOutput.ready(byAddress, at: "192.168.1.42", services: []) == "192.168.1.42:5555")
        // 192.168.1.4 is a prefix of 192.168.1.42 as text, not as an address.
        #expect(AdbOutput.ready(byAddress, at: "192.168.1.4", services: []) == nil)
        #expect(AdbOutput.ready([.init(serial: "192.168.1.42:5555", state: "offline")], at: "192.168.1.42", services: []) == nil)
    }

    @Test func anInvitationIsReadByAndroidAndFoundByItsName() {
        let one = AdbInvitation(), other = AdbInvitation()
        #expect(one != other)
        #expect(one.text.wholeMatch(of: /WIFI:T:ADB;S:andromac-[A-Za-z0-9]{10};P:[A-Za-z0-9]{16};;/) != nil)
        let services = AdbOutput.services("""
        \(other.name)\t_adb-tls-pairing._tcp\t192.168.1.41:41005
        \(one.name)\t_adb-tls-connect._tcp\t192.168.1.42:37831
        \(one.name)\t_adb-tls-pairing._tcp\t192.168.1.42:41006
        """)
        #expect(one.service(in: services)?.address == "192.168.1.42:41006")
        #expect(AdbInvitation().service(in: services) == nil)
    }

    /// A call goes over this connection only when it is encrypted.
    @Test func plainConnection() {
        #expect(!AdbOutput.isPlain("ABC123DEF", ""))                                            // a cable
        #expect(!AdbOutput.isPlain("adb-ABC-xyz._adb-tls-connect._tcp", "adb-plain=[5555]"))
        #expect(!AdbOutput.isPlain("192.168.1.5:35335", "adb-plain=[5555]"))
        #expect(!AdbOutput.isPlain("192.168.1.5:35335", "adb-plain=[]"))
        #expect(AdbOutput.isPlain("192.168.1.5:5555", "adb-plain=[]"))
        #expect(AdbOutput.isPlain("192.168.1.5:4444", "adb-plain=[4444]"))
        #expect(AdbOutput.isPlain("adb-ABC._adb._tcp", ""))
        #expect(AdbOutput.isPlain("192.168.1.5:35335", ""))                                       // no answer
    }
}
