// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import CryptoKit
import Foundation
import Network

/// An encrypted session over an established connection. macOS is always the responder (role B).
public actor Session {

    private let wire: Wire
    private let sendKey: SymmetricKey
    private let recvKey: SymmetricKey
    private var sendCounter: UInt64 = 1      // 0 was spent on the verification round
    private var recvCounter: UInt64 = 1

    public nonisolated let peerStaticPub: Data
    public nonisolated let sas: String
    public nonisolated let suite: Crypto.Suite
    /// The phone has shown that it knows `Crypto.pairSecret`.
    public nonisolated let knowsSecret: Bool

    private init(wire: Wire, sendKey: SymmetricKey, recvKey: SymmetricKey, peerStaticPub: Data, sas: String,
                 suite: Crypto.Suite, knowsSecret: Bool) {
        self.wire = wire
        self.sendKey = sendKey
        self.recvKey = recvKey
        self.peerStaticPub = peerStaticPub
        self.sas = sas
        self.suite = suite
        self.knowsSecret = knowsSecret
    }

    /// Returns the plaintext size in bytes (for the traffic counters; the content is never logged).
    @discardableResult
    public func send(_ message: [String: Any]) async throws -> Int {
        try await send(json: JSONSerialization.data(
            withJSONObject: message, options: [.withoutEscapingSlashes]
        ))
    }

    /// Send a body that is already JSON.
    ///
    /// This is what lets the Mac broadcast to several phones: the message is encoded once and then
    /// sealed once per session, because each session has its own key and its own counter. Handing
    /// the same `[String: Any]` to N sessions instead would be both wasteful and, since `Any` can
    /// hold a reference, something the compiler is right to refuse.
    public func send(json: Data) async throws -> Int {
        let ct = try Crypto.seal(sendKey, sendCounter, json)
        sendCounter &+= 1
        // Sealed and queued without a suspension in between: an `await` here would let another
        // send seal the next counter and reach the socket first, and the phone closes the link
        // on a frame out of order (PROTOCOL §4).
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            wire.enqueueFrame(ct) { error in
                if let error { c.resume(throwing: error) } else { c.resume() }
            }
        }
        return json.count
    }

    public func receive() async throws -> sending [String: Any] {
        try await receiveCounted().message
    }

    /// Like `receive()`, plus the plaintext size in bytes.
    public func receiveCounted() async throws -> sending (message: [String: Any], bytes: Int) {
        let ct = try await wire.readFrame()
        let pt = try Crypto.open(recvKey, recvCounter, ct)
        recvCounter &+= 1
        guard let obj = try JSONSerialization.jsonObject(with: pt) as? [String: Any] else {
            throw WireError.protocolError("expected a JSON object")
        }
        return (obj, pt.count)
    }

    public func close() async { await wire.close() }

    // MARK: handshake (role B)

    /// A phone this Mac trusts. `proven`: it has shown that it knows the shared secret, so from then on its
    /// key alone is not enough.
    public struct Pin: Sendable {
        let key: Data, proven: Bool
        public init(key: Data, proven: Bool) { self.key = key; self.proven = proven }
    }

    /// docs/PROTOCOL.md §2. If the peer's static key is not among `pins`, throws
    /// `WireError.untrusted` and the connection is closed — the caller can then show the SAS to the
    /// user and pin it.
    ///
    /// The Mac trusts a *set* of phones, so this is a membership test rather than one comparison.
    /// Note what that changes: there is no longer such a thing as "the pinned key has changed".
    /// A key we do not know is simply a device we have not met, whether it is a new phone or a
    /// phone that was wiped and reinstalled — and either way the only safe answer is the same, a
    /// fresh SAS comparison. What protects the user is the approval, never the label on it.
    ///
    /// `asking` are the phones whose pairing window is open here.
    public static func accept(
        connection: NWConnection,
        queue: DispatchQueue,
        staticKey: P256.KeyAgreement.PrivateKey,
        secret: Data,
        peerName: String,
        pins: [Pin],
        asking: [Data] = []
    ) async throws -> Session {
        let wire = Wire(connection)

        do {
            // A connection that never reaches .ready must be closed too: when start() sat
            // OUTSIDE the do block, an error left the NWConnection open.
            try await wire.start(on: queue)

            // 1. A -> B — the phone's ephemeral key only; its static key arrives in message 3,
            //    encrypted so that only the holder of our static private key can read it.
            let head = try await wire.receive(exactly: 1 + Crypto.pubLen)
            guard let suite = Crypto.Suite(rawValue: head[head.startIndex]), suite.rawValue <= Crypto.Suite.best.rawValue else {
                throw WireError.protocolError("unsupported protocol version: \(head[head.startIndex])")
            }
            let ePubA = Data(head.suffix(Crypto.pubLen))
            let peerEph = try Crypto.decodePublic(ePubA)
            var offerA = ePubA, kemSecret = Data(), ctK = Data()
            if suite == .hybrid, #available(macOS 26, *) {
                let kemKey = try await wire.receive(exactly: Crypto.kemLen)
                offerA += kemKey
                (kemSecret, ctK) = try Crypto.encapsulate(to: kemKey)
            }

            // 2. B -> A — e_B in the clear; s_B and the commitment c_B under the ephemeral-
            //    ephemeral secret. Commit to n_B before A reveals n_A, so neither side can
            //    steer the SAS.
            let sPubBData = Crypto.encodePublic(staticKey.publicKey)
            let eph = Crypto.generateKeyPair()
            let ePubBData = Crypto.encodePublic(eph.publicKey)
            let nB = Crypto.randomBytes(Crypto.nonceLen)
            let cB = Crypto.commit(nB)
            let offerB = ePubBData + ctK
            let h1 = suite.digest(offerA, offerB)
            // CAUTION: the DH names are written from the initiator's (A) point of view; on B the
            // peer roles are reversed.
            //   dh1 = ECDH(e_A, e_B)  ->  here ECDH(e_B, e_A)
            //   dh2 = ECDH(s_A, e_B)  ->  here ECDH(e_B, s_A)
            //   dh3 = ECDH(e_A, s_B)  ->  here ECDH(s_B, e_A)
            // Forward secrecy: P-256, and ML-KEM's secret behind it. Both have to fall to read the rest.
            let dh1 = try Crypto.ecdh(eph, peerEph) + kemSecret
            let dh3 = try Crypto.ecdh(staticKey, peerEph)        // B's identity
            let ctB = try Crypto.seal(suite.hkdf(salt: h1, ikm: dh1, info: "\(suite.label) ee"), 0, sPubBData + cB)
            try await wire.send(Data([suite.rawValue]) + offerB + ctB)

            // 3. A -> B — s_A, readable only with dh3. A phone that pinned a different key
            //    hangs up instead of sending this.
            let ctA = try await wire.receive(exactly: Crypto.pubLen + Crypto.tagLen)
            let sPubA: Data
            do {
                sPubA = try Crypto.open(suite.hkdf(salt: h1, ikm: dh1 + dh3, info: "\(suite.label) es"), 0, ctA)
            } catch {
                throw WireError.protocolError("message 3 failed to open — no key agreement, or a MITM")
            }
            let peerStatic = try Crypto.decodePublic(sPubA)

            let transcript = suite.digest(offerA, offerB, ctB, ctA)
            let ikm = dh1
                + (try Crypto.ecdh(eph, peerStatic))             // dh2: A's identity
                + dh3

            func directionKeys(_ shared: Data) -> (a2b: SymmetricKey, b2a: SymmetricKey) {
                (suite.hkdf(salt: transcript, ikm: ikm + shared, info: "AndroMac a2b"),
                 suite.hkdf(salt: transcript, ikm: ikm + shared, info: "AndroMac b2a"))
            }

            // 3b. A -> B verification (transcript || n_A), 4. B -> A verification (transcript || n_B).
            // Whether the phone mixed in the shared secret shows only in which keys open its message.
            let message = try await wire.readFrame()
            var keys = directionKeys(suite == .hybrid ? Crypto.pairSecret(secret, phone: sPubA) : Data())
            var opened = try? Crypto.open(keys.a2b, 0, message)
            let knowsSecret = suite == .hybrid && opened != nil
            if opened == nil, suite == .hybrid {
                keys = directionKeys(Data())
                opened = try? Crypto.open(keys.a2b, 0, message)
            }
            guard let theirs = opened else {
                throw WireError.protocolError("verification round failed — no key agreement, or a MITM")
            }
            guard theirs.count == transcript.count + Crypto.nonceLen,
                  Crypto.constantTimeEquals(theirs.prefix(transcript.count), transcript) else {
                throw WireError.protocolError("transcript mismatch — MITM suspected")
            }
            let nA = Data(theirs.suffix(Crypto.nonceLen))
            try await wire.writeFrame(try Crypto.seal(keys.b2a, 0, transcript + nB))

            // From here on the peer has proven that it holds the s_A private key.
            let sas = Crypto.sas(transcript: transcript, nA: nA, nB: nB)
            // No early exit: every pinned key is compared, so the loop takes the same time whether
            // the match is the first entry or the last. The keys are public, so this is hygiene
            // rather than a defence, and it is cheap enough to keep.
            var trusted = false
            // A phone that has proven the secret before and now comes without it has forgotten this Mac,
            // or is somebody who worked out its key: either way the code decides again.
            for pin in pins where Crypto.constantTimeEquals(pin.key, sPubA) { trusted = knowsSecret || !pin.proven }
            guard trusted else {
                // An unpaired phone hangs up now and shows this attempt's code. One that has the Mac
                // paired goes on and says hello; it shows no code.
                let at = Date()
                let limit = Task { try await Task.sleep(for: .seconds(1)); await wire.close() }
                let hello = try? await wire.readFrame()
                limit.cancel()
                let tooLate = (try? await limit.value) != nil
                if hello != nil, !asking.contains(where: { Crypto.constantTimeEquals($0, sPubA) }) {
                    let session = Session(wire: wire, sendKey: keys.b2a, recvKey: keys.a2b, peerStaticPub: sPubA,
                                          sas: sas, suite: suite, knowsSecret: knowsSecret)
                    _ = try? await session.send(["t": "unpaired"])
                }
                throw WireError.untrusted(
                    peerKey: sPubA, peerName: peerName, sas: sas, isFirstDevice: pins.isEmpty,
                    showing: hello != nil ? (knowsSecret ? .paired : .nothing) : tooLate ? .unknown : .code, at: at
                )
            }

            return Session(wire: wire, sendKey: keys.b2a, recvKey: keys.a2b, peerStaticPub: sPubA, sas: sas,
                           suite: suite, knowsSecret: knowsSecret)
        } catch {
            await wire.close()
            throw error
        }
    }
}
