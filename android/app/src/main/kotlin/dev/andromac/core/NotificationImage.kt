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
    const val MAX_BYTES = 512 * 1024
    /** What a Mac before 2.0 takes. */
    const val OLD_MAX_BYTES = 96 * 1024
    const val MAX_BASE64 = (MAX_BYTES + 2) / 3 * 4
    const val PICTURE_EDGE = 1024
    const val AVATAR_EDGE = 192
    /** The first one that fits is sent. */
    val QUALITIES = intArrayOf(95, 90, 80, 65, 45)

    /** PNG only to keep transparency, and only this small; everything else goes as JPEG. */
    const val SMALL_PNG = 96 * 1024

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
     * A small transparent image as PNG; otherwise JPEG at the best of [QUALITIES] that stays under [limit],
     * and nothing when none does.
     */
    fun encode(
        hasAlpha: Boolean,
        limit: Int = MAX_BYTES,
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
        for (quality in QUALITIES) {
            jpeg(quality, out)
            if (out.size() <= limit) return out.toByteArray()
            out.reset()
        }
        return null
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
