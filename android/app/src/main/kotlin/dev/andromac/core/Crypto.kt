// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

import org.bouncycastle.crypto.generators.MLKEMKeyPairGenerator
import org.bouncycastle.crypto.kems.MLKEMExtractor
import org.bouncycastle.crypto.params.MLKEMKeyGenerationParameters
import org.bouncycastle.crypto.params.MLKEMParameters
import org.bouncycastle.crypto.params.MLKEMPrivateKeyParameters
import org.bouncycastle.crypto.params.MLKEMPublicKeyParameters
import java.security.AlgorithmParameters
import java.security.KeyFactory
import java.security.KeyPair
import java.security.KeyPairGenerator
import java.security.MessageDigest
import java.security.PrivateKey
import java.security.PublicKey
import java.security.SecureRandom
import java.security.interfaces.ECPublicKey
import java.security.spec.ECGenParameterSpec
import java.security.spec.ECParameterSpec
import java.security.spec.ECPoint
import java.security.spec.ECPublicKeySpec
import java.security.spec.PKCS8EncodedKeySpec
import javax.crypto.Cipher
import javax.crypto.KeyAgreement
import javax.crypto.Mac
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

/**
 * P-256 ECDH, ML-KEM-1024, HKDF and AES-256-GCM. The counterpart of docs/PROTOCOL.md §2 and §4.
 * All from the platform JCE but ML-KEM, which it has only on the newest Android: that is Bouncy Castle's.
 */
object Crypto {

    /** The two handshakes of docs/PROTOCOL.md §2. [HYBRID] stays closed to a quantum computer that gets a recording later. */
    enum class Suite(val version: Byte, val hash: String, val mac: String) {
        CLASSIC(3, "SHA-256", "HmacSHA256"),
        HYBRID(4, "SHA-384", "HmacSHA384");

        val label = "AndroMac/v$version"
        fun digest(vararg parts: ByteArray): ByteArray =
            MessageDigest.getInstance(hash).apply { update(label.toByteArray()); parts.forEach(::update) }.digest()
    }

    const val KEM_LEN = 1568        // ML-KEM-1024: the public key and the ciphertext are the same size

    /** One connection's ML-KEM-1024 key pair. The Mac answers [public] with a secret only [open] gets at. */
    class Kem {
        private val pair = MLKEMKeyPairGenerator()
            .apply { init(MLKEMKeyGenerationParameters(SecureRandom(), MLKEMParameters.ml_kem_1024)) }.generateKeyPair()
        val public: ByteArray = (pair.public as MLKEMPublicKeyParameters).encoded
        fun open(ciphertext: ByteArray): ByteArray = MLKEMExtractor(pair.private as MLKEMPrivateKeyParameters).extractSecret(ciphertext)
    }

    const val PUB_LEN = 65          // X9.62 uncompressed: 0x04 || X(32) || Y(32)
    private const val CURVE = "secp256r1"

    private val params: ECParameterSpec by lazy {
        AlgorithmParameters.getInstance("EC").run {
            init(ECGenParameterSpec(CURVE))
            getParameterSpec(ECParameterSpec::class.java)
        }
    }

    fun generateKeyPair(): KeyPair =
        KeyPairGenerator.getInstance("EC").apply { initialize(ECGenParameterSpec(CURVE), SecureRandom()) }
            .generateKeyPair()

    /** Public key -> 65-byte X9.62 uncompressed form. */
    fun encodePublic(key: PublicKey): ByteArray {
        val w = (key as ECPublicKey).w
        val out = ByteArray(PUB_LEN)
        out[0] = 0x04
        fixedWidth(w.affineX.toByteArray()).copyInto(out, 1)
        fixedWidth(w.affineY.toByteArray()).copyInto(out, 33)
        return out
    }

    /** 65-byte X9.62 -> PublicKey. Points that are not on the curve are rejected here. */
    fun decodePublic(bytes: ByteArray): PublicKey {
        require(bytes.size == PUB_LEN && bytes[0] == 0x04.toByte()) { "invalid P-256 public key" }
        val x = java.math.BigInteger(1, bytes.copyOfRange(1, 33))
        val y = java.math.BigInteger(1, bytes.copyOfRange(33, 65))
        // KeyFactory verifies that the point lies on the curve; an off-curve point throws InvalidKeySpecException.
        return KeyFactory.getInstance("EC").generatePublic(ECPublicKeySpec(ECPoint(x, y), params))
    }

    fun encodePrivate(key: PrivateKey): ByteArray = key.encoded            // PKCS#8
    fun decodePrivate(bytes: ByteArray): PrivateKey =
        KeyFactory.getInstance("EC").generatePrivate(PKCS8EncodedKeySpec(bytes))

    fun ecdh(own: PrivateKey, peer: PublicKey): ByteArray =
        KeyAgreement.getInstance("ECDH").run { init(own); doPhase(peer, true); generateSecret() }

    fun sha256(vararg parts: ByteArray): ByteArray =
        MessageDigest.getInstance("SHA-256").apply { parts.forEach(::update) }.digest()

    fun hkdf(salt: ByteArray, ikm: ByteArray, info: String, len: Int, hmac: String = "HmacSHA256"): ByteArray {
        val mac = Mac.getInstance(hmac)
        mac.init(SecretKeySpec(salt, hmac))
        val prk = mac.doFinal(ikm)                                          // Extract

        mac.init(SecretKeySpec(prk, hmac))                                  // Expand
        val infoBytes = info.toByteArray(Charsets.UTF_8)
        val out = ByteArray(len)
        var t = ByteArray(0)
        var pos = 0
        var counter = 1
        while (pos < len) {
            mac.update(t); mac.update(infoBytes); mac.update(counter.toByte())
            t = mac.doFinal()
            val n = minOf(t.size, len - pos)
            t.copyInto(out, pos, 0, n)
            pos += n; counter++
        }
        return out
    }

    /** PROTOCOL §1: the call that ends a Disconnect, which only the paired Mac can make. [secret] is the pair's. */
    fun connectCall(secret: ByteArray, time: Long): ByteArray {
        val at = ByteArray(8) { (time ushr (56 - 8 * it)).toByte() }
        return CONNECT_CALL + at + hkdf(at, secret, "AndroMac connect", 32)
    }

    /** When [call] was made, if it is [secret]'s, made within ten minutes of [now] and later than [last]. */
    fun connectCallTime(call: ByteArray, secret: ByteArray, now: Long, last: Long): Long? {
        if (call.size != CONNECT_CALL.size + 40) return null
        val time = (0 until 8).fold(0L) { t, i -> (t shl 8) or (call[CONNECT_CALL.size + i].toLong() and 0xff) }
        return time.takeIf { it > last && it in now - 600_000..now + 600_000 && constantTimeEquals(call, connectCall(secret, it)) }
    }

    private val CONNECT_CALL = "andromac-connect".toByteArray(Charsets.UTF_8)

    fun nonce(counter: Long): ByteArray {
        val n = ByteArray(12)
        for (i in 0 until 8) n[11 - i] = (counter ushr (8 * i)).toByte()    // 4 zero bytes + BE64 counter
        return n
    }

    fun seal(key: ByteArray, counter: Long, plaintext: ByteArray): ByteArray =
        Cipher.getInstance("AES/GCM/NoPadding").run {
            init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"), GCMParameterSpec(128, nonce(counter)))
            doFinal(plaintext)
        }

    fun open(key: ByteArray, counter: Long, ciphertext: ByteArray): ByteArray =
        Cipher.getInstance("AES/GCM/NoPadding").run {
            init(Cipher.DECRYPT_MODE, SecretKeySpec(key, "AES"), GCMParameterSpec(128, nonce(counter)))
            doFinal(ciphertext)
        }

    const val NONCE_LEN = 32        // n_A / n_B and the commitment c_B, PROTOCOL §2
    const val TAG_LEN = 16          // AES-GCM tag, appended to every ciphertext

    fun randomBytes(n: Int): ByteArray = ByteArray(n).also(SecureRandom()::nextBytes)

    /** docs/PROTOCOL.md §2 — c_B = SHA256("AndroMac/commit" || n_B). */
    fun commit(nonce: ByteArray): ByteArray = sha256("AndroMac/commit".toByteArray(Charsets.UTF_8), nonce)

    /**
     * docs/PROTOCOL.md §3 — the 6 digits compared across the two screens. Bound to the
     * session transcript and both fresh nonces, so a MITM cannot grind the code offline.
     */
    fun sas(transcript: ByteArray, nA: ByteArray, nB: ByteArray): String {
        val h = sha256("AndroMac/SAS/v3".toByteArray(Charsets.UTF_8), transcript, nA, nB)
        var v = 0L
        for (i in 0 until 4) v = (v shl 8) or (h[i].toLong() and 0xff)
        return (v % 1_000_000L).toString().padStart(6, '0')
    }

    fun constantTimeEquals(a: ByteArray, b: ByteArray): Boolean = MessageDigest.isEqual(a, b)

    /** BigInteger.toByteArray() may prepend a sign byte or come back short; pin it to 32 bytes. */
    private fun fixedWidth(raw: ByteArray): ByteArray = when {
        raw.size == 32 -> raw
        raw.size > 32 -> raw.copyOfRange(raw.size - 32, raw.size)
        else -> ByteArray(32).also { raw.copyInto(it, 32 - raw.size) }
    }
}
