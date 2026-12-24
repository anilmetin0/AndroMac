// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

struct PairedDeviceTests {

    private let keyA = Data(repeating: 0xA1, count: 65)
    private let keyB = Data(repeating: 0xB2, count: 65)

    // MARK: identity

    @Test func fingerprintFollowsTheKeyAndNothingElse() {
        let one = PairedDevice(key: keyA, name: "Pixel 9")
        let renamed = PairedDevice(key: keyA, name: "Something else")
        let other = PairedDevice(key: keyB, name: "Pixel 9")

        #expect(one.id == renamed.id)      // the name is decoration, the key is the identity
        #expect(one.id != other.id)
        #expect(one.id.count == 64)        // the full hash: a 32-bit id could be ground
        let short = PairedDevice.fingerprint(of: keyA)
        #expect(short == String(one.id.prefix(8)))
        #expect(one.shortFingerprint == "\(short.prefix(4)) \(short.suffix(4))")
    }

    @Test func identityIsAlwaysDerivedFromTheKey() throws {
        var phone = PairedDevice(key: keyA, name: "Phone", pairedAt: Date(timeIntervalSince1970: 1000))
        let expected = "1731f8cfafa5d37cd660d1a9e44a8a3e9b30e7104eca234ea20d8c69d13576b7"
        #expect(phone.id == expected)
        phone.name = "Renamed"
        phone.paused = true
        phone.receivesClipboard = false
        phone.autoConnectChanged = Date(timeIntervalSince1970: 1234)
        let data = try JSONEncoder().encode(phone)
        var stored = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(stored["id"] == nil)
        stored["id"] = PairedDevice.id(of: keyB)
        let altered = try JSONSerialization.data(withJSONObject: stored)
        let decoded = try JSONDecoder().decode(PairedDevice.self, from: altered)
        #expect(decoded.id == expected)
        #expect(decoded == phone)
    }

    @Test func readsWhatThePhoneSaysAboutItself() throws {
        let hello: [String: Any] = ["app": "2.0.0", "device": ["model": "Google Pixel 9", "os": "17", "patch": "2026-12-05"]]
        let about = try #require(PairedDevice.About(hello: hello))
        let colored = PairedDevice.About(hello: ["device": ["model": "x", "colors": ["#0A2B3C", "red", "#FFFFFF", "#000000"]]])
        #expect(colored?.colors == [0x0A2B3C, 0xFFFFFF] && about.colors == nil)
        #expect(about.model == "Google Pixel 9" && about.os == "17" && about.app == "2.0.0")
        #expect(about.patch?.formatted(.iso8601.year().month().day()) == "2026-12-05")
        #expect(PairedDevice.About(hello: ["app": "1.12.0"]) == nil)
        #expect(PairedDevice.About(hello: ["device": ["model": "X", "patch": "soon"]])?.patch == nil)
    }

    @Test func survivesAJSONRoundTrip() throws {
        var device = PairedDevice(key: keyA, name: "Pixel 9", lastSeen: Date(timeIntervalSince1970: 1_750_000_000), paused: true,
                                  lastAddress: "192.168.1.42")
        device.about = .init(model: "Google Pixel 9", os: "17", app: "2.0.0")
        let back = try JSONDecoder().decode([PairedDevice].self, from: JSONEncoder().encode([device]))
        #expect(back == [device])
    }

    // MARK: auto-connect, one switch on both sides

    @Test func theNewerAutoConnectChangeWins() {
        let t1 = Date(timeIntervalSince1970: 1_750_000_000), t2 = t1.addingTimeInterval(60)
        var mac = PairedDevice(key: keyA, name: "Pixel 9", paused: true)
        mac.autoConnectChanged = t1
        #expect(mac.syncAutoConnect(phoneOn: true, changed: t2) == .adopt)    // turned on there later
        #expect(mac.syncAutoConnect(phoneOn: true, changed: t1.addingTimeInterval(-60)) == .tell)
        #expect(mac.syncAutoConnect(phoneOn: true, changed: nil) == .tell)    // never touched there
        #expect(mac.syncAutoConnect(phoneOn: false, changed: t2) == .keep)    // already agree
    }

    @Test func withNeitherChangeNewerOffWins() {
        // A phone's switch turned off before it was dated, against a Mac never touched: the two
        // must settle on one value rather than stay apart for good.
        let mac = PairedDevice(key: keyA, name: "Pixel 9")
        #expect(mac.syncAutoConnect(phoneOn: false, changed: nil) == .adopt)
        let paused = PairedDevice(key: keyA, name: "Pixel 9", paused: true)
        #expect(paused.syncAutoConnect(phoneOn: true, changed: nil) == .tell)
    }

    @Test func turnedOnHereWhileThePhoneWasAwayTheHintPointsAtThePhone() {
        let seen = Date(timeIntervalSince1970: 1_750_000_000)
        var mac = PairedDevice(key: keyA, name: "Pixel 9", lastSeen: seen)
        #expect(!mac.awaitsConnectOnPhone)                                   // never changed
        mac.autoConnectChanged = seen.addingTimeInterval(60)
        #expect(mac.awaitsConnectOnPhone)
        mac.lastSeen = seen.addingTimeInterval(120)                          // it has been here since
        #expect(!mac.awaitsConnectOnPhone)
        mac.paused = true
        mac.autoConnectChanged = seen.addingTimeInterval(180)
        #expect(!mac.awaitsConnectOnPhone)                                   // off: nothing to wait for
    }

    @Test func theHelloIsLetInByTheSwitchThatWins() {
        let t1 = Date(timeIntervalSince1970: 1_750_000_000), t2 = t1.addingTimeInterval(60)
        var mac = PairedDevice(key: keyA, name: "Pixel 9")
        mac.autoConnectChanged = t2
        // Turned on here while the phone sat parked: the knocked phone comes in and is told.
        #expect(mac.admits(phoneOn: false, changed: t1, connect: false))
        // Turned off on the phone after that: it stays out, unless someone tapped Connect there.
        #expect(!mac.admits(phoneOn: false, changed: t2.addingTimeInterval(60), connect: false))
        #expect(mac.admits(phoneOn: false, changed: t2.addingTimeInterval(60), connect: true))
        #expect(mac.admits(phoneOn: nil, changed: nil, connect: false))       // a hello without a switch
        mac.paused = true
        #expect(!mac.admits(phoneOn: false, changed: t1, connect: false))
        #expect(!mac.admits(phoneOn: true, changed: t1, connect: false))      // on there, but earlier
        #expect(mac.admits(phoneOn: true, changed: t2.addingTimeInterval(60), connect: false))
        #expect(!mac.admits(phoneOn: nil, changed: nil, connect: false))
    }

    // MARK: the migration that can lose a pairing

    @Test func firstRunWithNothingStoredHasNoDevices() {
        let (devices, migrated) = PairedDevice.load(stored: nil, legacyKey: nil, legacyName: "")
        #expect(devices.isEmpty)
        #expect(!migrated)
    }

    @Test func upgradingFromASinglePairingKeepsIt() throws {
        let (devices, migrated) = PairedDevice.load(stored: nil, legacyKey: keyA, legacyName: "Pixel 9")
        #expect(migrated)
        #expect(devices.count == 1)
        #expect(devices[0].key == keyA)
        #expect(devices[0].name == "Pixel 9")
        #expect(devices[0].pairedAt == .distantPast)
        #expect(!devices[0].paused)
    }

    @Test func storedListWinsOverALeftoverLegacyKey() throws {
        // An interrupted migration can leave both behind. Trusting the legacy key here would bring
        // back a phone the user had already removed.
        let stored = try JSONEncoder().encode([PairedDevice(key: keyB, name: "Pixel 8")])
        let (devices, migrated) = PairedDevice.load(stored: stored, legacyKey: keyA, legacyName: "Pixel 9")
        #expect(!migrated)
        #expect(devices.map(\.key) == [keyB])
    }

    @Test func anEmptyStoredListIsNotMistakenForAMissingOne() throws {
        // The user unpaired everything. That is a real answer, not an absent one — re-migrating
        // would silently re-pair the old phone.
        let stored = try JSONEncoder().encode([PairedDevice]())
        let (devices, migrated) = PairedDevice.load(stored: stored, legacyKey: keyA, legacyName: "Pixel 9")
        #expect(devices.isEmpty)
        #expect(!migrated)
    }

    /// The bug this prevents: Swift's synthesized decoder treats every stored property as required,
    /// so adding one per-device flag would make every previously saved device undecodable, `load`
    /// would take its "corrupt" branch, and the user would lose their pairings on upgrade.
    @Test func aDeviceSavedBeforeTheNewerFlagsExistedStillLoads() throws {
        let old = """
        [{"key":"\(keyA.base64EncodedString())","name":"Pixel 9","pairedAt":0}]
        """
        let devices = try JSONDecoder().decode([PairedDevice].self, from: Data(old.utf8))
        #expect(devices.count == 1)
        #expect(devices[0].name == "Pixel 9")
        #expect(!devices[0].paused)                 // absent flags fall back to their defaults
        #expect(devices[0].receivesClipboard)       // and clipboard sync defaults to on
        #expect(devices[0].lastSeen == nil)
    }

    @Test func aDeviceSavedBeforeLastAddressStillLoads() throws {
        let old = """
        [{"key":"\(keyA.base64EncodedString())","name":"Pixel 9","pairedAt":0,"lastSeen":10,"paused":true}]
        """
        let devices = try JSONDecoder().decode([PairedDevice].self, from: Data(old.utf8))
        #expect(devices.count == 1)
        #expect(devices[0].lastAddress == nil)
        #expect(devices[0].lastSeen == Date(timeIntervalSinceReferenceDate: 10))
        #expect(devices[0].paused)
    }

    @Test func corruptStoredDataFallsBackToTheLegacyPairing() {
        let (devices, migrated) = PairedDevice.load(
            stored: Data("not json".utf8), legacyKey: keyA, legacyName: "Pixel 9"
        )
        #expect(migrated)
        #expect(devices.map(\.key) == [keyA])
    }

    // MARK: remote access

    /// Losing this on the way to disk would let the phone's key alone in again.
    @Test func provenSurvivesTheDisk() throws {
        var device = PairedDevice(key: Data(repeating: 4, count: 65), name: "Pixel")
        #expect(!device.proven)
        device.proven = true
        #expect(try JSONDecoder().decode(PairedDevice.self, from: JSONEncoder().encode(device)).proven)
    }

    @Test func remoteIDIsExactly64HexDigits() {
        #expect(PairedDevice.remoteID(hex: String(repeating: "0a", count: 32)) == Data(repeating: 0x0A, count: 32))
        for bad in ["", String(repeating: "0a", count: 31), String(repeating: "0a", count: 33),
                    String(repeating: "+1", count: 32), String(repeating: "zz", count: 32)] {
            #expect(PairedDevice.remoteID(hex: bad) == nil)
        }
    }

    @Test func remoteIDIsKeptAndABrokenOneCostsNoPairing() throws {
        var phone = PairedDevice(key: keyA, name: "Phone")
        phone.remoteID = Data(repeating: 7, count: 32)
        let data = try JSONEncoder().encode(phone)
        #expect(try JSONDecoder().decode(PairedDevice.self, from: data).remoteID == phone.remoteID)
        var stored = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        stored["remoteID"] = 5
        let broken = try JSONDecoder().decode(PairedDevice.self, from: JSONSerialization.data(withJSONObject: stored))
        #expect(broken.key == keyA)
        #expect(broken.remoteID == nil)
    }
}
