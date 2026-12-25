// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import CryptoKit
import Foundation
import IrohLib
import Network

/// The way in from another network without a VPN (docs/PROTOCOL.md §7). Off until asked for.
///
/// iroh finds a direct path between the two devices, or passes the bytes through a relay. It only
/// carries them: each connection ends at this Mac's own listener, where the same pinned handshake runs
/// as on the local network, so neither iroh nor a relay can read a message or stand in for a phone.
@available(macOS 14.5, *)
actor RemoteAccess {
    static let shared = RemoteAccess()
    private static let alpn = Data("andromac/1".utf8)

    private var endpoint: Endpoint?
    private var starting = false

    /// The switch moved, the listener came up, or the Mac woke.
    func apply() async {
        let on = Store.shared.remoteAccess && !DemoMode.isOn
        if let endpoint {
            if on { await endpoint.networkChange(); return }
            self.endpoint = nil
            try? await endpoint.close()
        } else if on, !starting {
            starting = true
            defer { starting = false }
            // The key follows from this Mac's identity, so there is no second secret to keep.
            let secret = Crypto.hkdf(salt: Data(), ikm: Store.shared.identity().rawRepresentation, info: "AndroMac iroh", count: 32)
            do {
                let new = try await Endpoint.bind(options: EndpointOptions(
                    preset: presetN0(), secretKey: secret.withUnsafeBytes { Data($0) }, alpns: [Self.alpn]
                ))
                endpoint = new
                Task { await self.accept(on: new) }
                // The relay is known once it is online; without internet the phones hear of it later.
                Task {
                    await new.online()
                    await Server.shared.announceRemote()
                    await Self.leaveSpareRelays(new)
                }
            } catch {
                NSLog("AndroMac: remote access could not start — %@", error.localizedDescription)
            }
        }
        // Moved again while this one was starting or closing.
        if Store.shared.remoteAccess != (endpoint != nil), !starting, !DemoMode.isOn, on != Store.shared.remoteAccess { await apply() }
    }

    /// iroh asks all four of its relays about the network again and again, some 200 MB a day at rest. The one
    /// it settled on and a second, in case that one goes away, are enough.
    private static func leaveSpareRelays(_ endpoint: Endpoint) async {
        try? await Task.sleep(for: .seconds(60))        // by then it has compared them
        guard let home = endpoint.addr().relayUrl() else { return }
        let all = ["euc1-1", "use1-1", "usw1-1", "aps1-1"].map { "https://\($0).relay.n0.iroh.link./" }
        for url in all.filter({ $0 != home }).dropFirst() { _ = try? await endpoint.removeRelay(url: url) }
    }

    /// Where a phone finds this Mac, or nil while off.
    var address: (id: Data, relay: String?)? {
        endpoint.map { ($0.id().toBytes(), $0.addr().relayUrl()) }
    }

    private func accept(on endpoint: Endpoint) async {
        while let incoming = await endpoint.acceptNext() {
            Task {
                guard let connection = try? await incoming.accept().connect() else { return }
                let peer = connection.remoteId().toBytes()
                guard Store.shared.pairedDevices.contains(where: { $0.remoteID == peer }),
                      let port = await Server.shared.port else {
                    try? connection.close(errorCode: 1, reason: Data())
                    return
                }
                await Self.carry(connection, to: port)
            }
        }
    }

    /// Bytes both ways between the phone's stream and this Mac's listener, until either side ends.
    private static func carry(_ connection: Connection, to port: NWEndpoint.Port) async {
        defer { try? connection.close(errorCode: 0, reason: Data()) }
        guard let stream = try? await connection.acceptBi() else { return }
        let parameters = NWParameters.tcp
        (parameters.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options)?.noDelay = true
        let local = NWConnection(host: .ipv4(.loopback), port: port, using: parameters)
        local.start(queue: DispatchQueue(label: "dev.andromac.remote"))
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                while let data = try? await stream.recv().read(sizeLimit: 65536), !data.isEmpty,
                      await local.write(data) {}
            }
            group.addTask {
                while let data = await local.readSome(),
                      (try? await stream.send().writeAll(buf: data)) != nil {}
            }
            await group.next()
            // Ends the other direction's wait too.
            local.cancel()
            try? connection.close(errorCode: 0, reason: Data())
        }
    }
}

private extension NWConnection {
    func write(_ data: Data) async -> Bool {
        await withCheckedContinuation { done in
            send(content: data, completion: .contentProcessed { done.resume(returning: $0 == nil) })
        }
    }

    /// The next bytes, or nil once the connection has ended.
    func readSome() async -> Data? {
        await withCheckedContinuation { done in
            receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, _ in done.resume(returning: data) }
        }
    }
}
