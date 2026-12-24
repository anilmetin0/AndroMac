// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

import java.io.ByteArrayOutputStream
import java.security.MessageDigest
import kotlin.math.roundToInt

/**
 * The picture a mirrored notification may carry (PROTOCOL §5 `notification.img`, ENERGY rule 26).
 * Android-free, so the size, format and "did it change" rules run on a plain JVM (:vectors).
 */
object NotificationImage {
    const val PICTURE = "picture"
    const val AVATAR = "avatar"

    /** Encoded size cap. The Mac drops anything larger, so it is never put on the radio. */
    const val MAX_BYTES = 96 * 1024
    const val MAX_BASE64 = (MAX_BYTES + 2) / 3 * 4
    const val PICTURE_EDGE = 512
    const val AVATAR_EDGE = 128
    const val QUALITY = 70
    const val RETRY_QUALITY = 40

    /** PNG only to keep transparency, and only this small; everything else goes as JPEG. */
    const val SMALL_PNG = 32 * 1024

    /** [width]×[height] shrunk to [edge] on the long side, aspect kept; never enlarged, never 0. */
    fun fit(width: Int, height: Int, edge: Int): Pair<Int, Int> {
        val w = width.coerceAtLeast(1)
        val h = height.coerceAtLeast(1)
        val long = maxOf(w, h)
        if (long <= edge) return w to h
        val scale = edge.toDouble() / long
        return (w * scale).roundToInt().coerceAtLeast(1) to (h * scale).roundToInt().coerceAtLeast(1)
    }

    /**
     * A small transparent image as PNG; otherwise JPEG at [QUALITY], once more at [RETRY_QUALITY]
     * when that is over [MAX_BYTES], and nothing when the retry is still over.
     */
    fun encode(
        hasAlpha: Boolean,
        png: (ByteArrayOutputStream) -> Unit,
        jpeg: (quality: Int, out: ByteArrayOutputStream) -> Unit,
    ): ByteArray? {
        // Reuse the encoder buffer across attempts. Only copy the image that will be sent.
        val out = ByteArrayOutputStream()
        if (hasAlpha) {
            png(out)
            if (out.size() <= SMALL_PNG) return out.toByteArray()
            out.reset()
        }
        jpeg(QUALITY, out)
        if (out.size() > MAX_BYTES) {
            out.reset()
            jpeg(RETRY_QUALITY, out)
        }
        return if (out.size() <= MAX_BYTES) out.toByteArray() else null
    }

    /** Tells a new picture from the same one posted again: a digest of the scaled pixels. */
    fun fingerprint(kind: String, width: Int, pixels: ByteArray): String {
        val digest = MessageDigest.getInstance("SHA-256")
        digest.update("$kind:$width:".toByteArray())
        return digest.digest(pixels).toHexString()
    }

    /**
     * Per notification key, the picture the Mac already has. A text-only update or an identical
     * re-post finds the same fingerprint and sends no picture. Not thread-safe: the relay thread owns it.
     */
    class Sent {
        private val last = HashMap<String, String>()
        private var mac: ByteArray? = null

        /** True when the link is to another Mac than before, which has none of these pictures. */
        fun changedMac(key: ByteArray): Boolean {
            if (key.contentEquals(mac)) return false
            last.clear()
            mac = key
            return true
        }

        /** True when [fingerprint] differs from what [key] last sent; records it either way. */
        fun isNew(key: String, fingerprint: String): Boolean = last.put(key, fingerprint) != fingerprint

        fun forget(key: String) {
            last.remove(key)
        }
    }
}
