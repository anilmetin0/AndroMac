// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui

import android.app.Activity
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import dev.andromac.R
import dev.andromac.core.Store
import dev.andromac.feature.ClipboardBridge
import dev.andromac.feature.CopyWatcher

// The share-sheet target used to live here as ClipActivity; it is now ShareActivity, which
// handles both text (→ clipboard) and files (→ FileTransfer). The clipboard read/write modes
// stay in ClipHelperActivity with exported=false: an exported activity can be invoked by an
// explicit intent, so any installed app could make it ship the clipboard to the Mac or overwrite it.

/**
 * An invisible helper activity that takes focus.
 *
 * Android 10+ exposes the clipboard only to the focused app. The service and the QS tile are
 * never focused, so reads and writes go through here: the work happens the moment window
 * focus arrives and the activity finishes. The user sees nothing (transparent theme, no
 * animation).
 *
 *  - MODE_GET : read the clipboard and send it to the Mac (QS tile, ongoing notification,
 *               clipboard settings)
 *  - MODE_PUT : write the given text into the clipboard  (the "Paste" notification action)
 */
class ClipHelperActivity : Activity() {

    private lateinit var bridge: ClipboardBridge
    private var done = false

    @Suppress("DEPRECATION")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        overridePendingTransition(0, 0)
        bridge = ClipboardBridge(this, Store(this))
    }

    /**
     * singleTask: a second tap does not spawn a new instance. Without this the live instance
     * would reuse the stale intent with `done=true` and do nothing at all.
     */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        done = false
        if (hasWindowFocus()) act()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) act()
    }

    private fun act() {
        if (done) return
        when (intent?.getStringExtra(EXTRA_MODE)) {
            MODE_GET -> {
                done = true
                if (intent.getBooleanExtra(EXTRA_QUIET, false)) {
                    // Nothing was tapped, so nothing is shown, and a copy the Mac already has is not sent again.
                    if (!bridge.sendCurrentClipIfNew()) CopyWatcher.foundNothing()
                    finishWithoutToast()
                } else {
                    finishQuietly(bridge.sendCurrentClip())
                }
            }
            MODE_PUT -> {
                done = true
                val text = intent.getStringExtra(EXTRA_TEXT).orEmpty()
                val ok = runCatching {
                    getSystemService(ClipboardManager::class.java)
                        .setPrimaryClip(ClipboardBridge.clipFromMac(text, intent.getBooleanExtra(EXTRA_SENSITIVE, false)))
                }.isSuccess
                ClipboardBridge.lastFromMac = text
                finishQuietly(if (ok) R.string.clip_pasted else R.string.clip_offline)
            }
            else -> finish()
        }
    }

    companion object {
        private fun base(ctx: Context) = Intent(ctx, ClipHelperActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)

        fun getIntent(ctx: Context, quiet: Boolean = false): Intent =
            base(ctx).putExtra(EXTRA_MODE, MODE_GET).putExtra(EXTRA_QUIET, quiet)

        fun putIntent(ctx: Context, text: String, sensitive: Boolean): Intent =
            base(ctx).putExtra(EXTRA_MODE, MODE_PUT).putExtra(EXTRA_TEXT, text).putExtra(EXTRA_SENSITIVE, sensitive)
    }
}

private const val EXTRA_MODE = "mode"
private const val EXTRA_TEXT = "text"
private const val EXTRA_SENSITIVE = "sensitive"
private const val EXTRA_QUIET = "quiet"
private const val MODE_GET = "get"
private const val MODE_PUT = "put"

@Suppress("DEPRECATION")
private fun Activity.finishQuietly(message: Int) {
    Toast.makeText(this, message, Toast.LENGTH_SHORT).show()
    finishWithoutToast()
}

@Suppress("DEPRECATION")
private fun Activity.finishWithoutToast() {
    finish()
    overridePendingTransition(0, 0)
}
