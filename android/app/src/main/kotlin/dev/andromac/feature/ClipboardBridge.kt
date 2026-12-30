// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.PersistableBundle
import android.provider.Settings
import dev.andromac.core.Journal
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Protocol
import dev.andromac.core.Store
import dev.andromac.net.LinkService
import dev.andromac.ui.ClipHelperActivity

/**
 * The clipboard bridge.
 *
 * PLATFORM CONSTRAINT — on Android 10 (API 29) and above an app CANNOT READ the clipboard
 * unless it is focused or is the default keyboard (`getPrimaryClip()` returns null and
 * logcat shows "Denying clipboard access"). This is not a bug but a deliberate privacy
 * decision, and there is no supported way around it.
 *
 * Hence:
 *  - Phone -> Mac  : the Quick Settings tile, the share sheet, or a request from the Mac.
 *    The tile opens a transparent activity that takes focus ([ClipHelperActivity]); the
 *    share sheet sends the text directly without touching the clipboard at all (the
 *    cleanest path); the Mac's request goes through the same activity, see
 *    [macAskedForClipboard].
 *  - Mac -> Phone  : `setPrimaryClip` is attempted, and a silent notification carrying a
 *    "Paste" action is posted as well; that action writes through the focused activity.
 *    Both routes are kept because the write restriction varies by manufacturer.
 */
class ClipboardBridge(private val context: Context, private val store: Store) {

    private val cm = context.getSystemService(ClipboardManager::class.java)

    /** Clipboard content arriving from the Mac; [sensitive] when a password manager made the copy there. Called from the service thread. */
    fun receiveFromMac(raw: String, sensitive: Boolean) {
        // PROTOCOL §5 (limits on incoming data) forbids assuming the sender truncated. Unclamped, a frame up to the
        // 1 MiB limit would cross Binder into system_server and throw, dropping the session.
        val text = raw.take(Protocol.MAX_CLIPBOARD)
        if (text.isEmpty() || !store.syncClipboard) return
        Link.moved(Link.Moved.Kind.CLIPBOARD, toMac = false)
        lastFromMac = text
        lastFromMacAt = android.os.SystemClock.elapsedRealtime()
        if (!sensitive) ClipHistory.add(text, fromMac = true)

        val written = store.clipboardAutoPaste &&
            runCatching { cm.setPrimaryClip(clipFromMac(text, sensitive)) }
                .onFailure { Journal.i("direct clipboard write denied: ${it.message}") }
                .isSuccess
        // Copying the earlier text again must send it again; not while it is still this clipboard's.
        if (written) lastSent = null
        // The notification is opt-in; it still comes when the text did not reach the clipboard,
        // since then it is the only way to paste it.
        if (store.clipboardNotify || !written) {
            notifyPastable(text, sensitive)
        }
    }

    /**
     * The Mac asked for this phone's clipboard (`clipboard_request`).
     *
     * [CopyWatcher] reads it when the user has turned that on. The service cannot read the clipboard
     * itself, so otherwise the invisible [ClipHelperActivity] does, which takes focus for a moment. Starting an activity from the
     * background is itself restricted (Android 10+), and the one exemption an ordinary app can
     * hold is "Display over other apps" — so with that permission the copy simply appears on the
     * Mac, and without it the user gets a notification with one button that does the same thing.
     * Nothing is read here without one of those two: a phone cannot be made to hand over its
     * clipboard silently, by us or by anyone.
     */
    fun macAskedForClipboard() {
        if (!store.syncClipboard) return
        // Nobody copied anything on a phone whose screen is off, and answering would mean an
        // activity launch or a notification, plus a reply, for every time the panel opens.
        if (!context.getSystemService(android.os.PowerManager::class.java).isInteractive) return
        if (CopyWatcher.readForMac()) return
        if (Settings.canDrawOverlays(context)) {
            // Nobody tapped anything on the phone, so no toast ("Nothing new to send") either.
            runCatching { context.startActivity(ClipHelperActivity.getIntent(context, quiet = true)) }
                .onFailure { Journal.i("clipboard request could not take focus: ${it.message}") }
            return
        }
        // Somebody who never answers it is not asked each time the Mac's panel opens.
        if (store.clipAsks >= MAX_ASKS) return
        store.clipAsks++
        val send = PendingIntent.getActivity(
            context, 4, ClipHelperActivity.getIntent(context),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val n = Notification.Builder(context, LinkService.CHANNEL_CLIP)
            .setSmallIcon(R.drawable.ic_clipboard)
            .setContentTitle(context.getString(R.string.clip_request_title))
            .setContentText(context.getString(R.string.clip_request_body))
            .setContentIntent(send)
            .addAction(
                Notification.Action.Builder(
                    null as android.graphics.drawable.Icon?,
                    context.getString(R.string.clip_request_action), send,
                ).build()
            )
            .setAutoCancel(true)
            .setTimeoutAfter(REQUEST_TIMEOUT_MS)
            .build()
        context.getSystemService(NotificationManager::class.java).notify(CLIP_REQUEST_ID, n)
    }

    /**
     * Called from a focused activity — reads the clipboard and sends it to the Mac. Returns the
     * message to show, so a code held back as sensitive does not read as "Mac not connected".
     */
    fun sendCurrentClip(): Int {
        if (!Link.isConnected) return R.string.clip_offline
        if (!store.syncClipboard) return R.string.clip_off
        val clip = cm.primaryClip?.takeIf { it.itemCount > 0 } ?: return R.string.clip_nothing_to_send
        if (sensitiveBlocked(clip.description)) return R.string.clip_sensitive_blocked
        val text = clip.text()
        if (text.isEmpty() || text == lastFromMac) return R.string.clip_nothing_to_send   // echo breaker
        val result = sendText(text, clip.description)
        if (result != R.string.clip_sent) return result
        store.clipAsks = 0
        clipSent(text)
        return R.string.clip_sent_from_clipboard
    }

    /**
     * The app itself came to the front, which is the one moment Android lets it read the
     * clipboard unasked. Sends what is there unless the Mac already has it; no toast, no
     * notification, because nothing was tapped. False when there was nothing new.
     * One put there before [since], in wall-clock milliseconds, is not new either.
     */
    fun sendCurrentClipIfNew(since: Long = 0): Boolean {
        if (!Link.isConnected || !store.syncClipboard) return false
        // Put there by this app, from the Mac or from the history. [lastFromMac] does not survive a restart of the app.
        if (cm.primaryClipDescription?.label == LABEL) return false
        // Asked first, on its own: the clip can be large, and taking it may show Android's paste toast.
        if (since > 0 && (cm.primaryClipDescription?.timestamp ?: 0) in 1..<since) return false
        val clip = cm.primaryClip?.takeIf { it.itemCount > 0 } ?: return false
        if (sensitiveBlocked(clip.description)) return false
        val text = clip.text()
        if (text.isEmpty() || text == lastFromMac || text == lastSent) return false
        if (sendText(text, clip.description) == R.string.clip_sent) clipSent(text)
        return true
    }

    /** A copied picture has no text, and asking for it opens its app's provider on this thread. */
    private fun ClipData.text(): String {
        val item = getItemAt(0)
        if (item.text == null && item.uri?.scheme == "content" && !description.hasMimeType("text/*")) return ""
        return item.coerceToText(context)?.toString().orEmpty()
    }

    /** This phone's own clipboard is what the Mac holds now, so what the Mac sent before is not. */
    private fun clipSent(text: String) {
        lastSent = text
        lastFromMac = null
    }

    /** Puts an entry of the history back on this phone's clipboard. */
    fun copyHere(text: String) {
        // Marked as sent, so returning to the app does not send it by itself; a tap on Send still does.
        clipSent(text)
        cm.setPrimaryClip(ClipData.newPlainText(LABEL, text))
        // Android 13+ confirms a copy itself; a toast on top would say it twice.
        if (android.os.Build.VERSION.SDK_INT < 33) android.widget.Toast.makeText(context, R.string.clip_pasted, android.widget.Toast.LENGTH_SHORT).show()
    }

    /**
     * Text arriving from the share sheet — without touching the clipboard at all. The share
     * intent carries the originating [ClipDescription] when there is one, so a password
     * manager's "share" reaches the same sensitivity check as a copy. Returns the message to show.
     */
    fun sendText(text: String, description: ClipDescription? = null, shared: Boolean = false): Int {
        if (text.isEmpty()) return R.string.clip_nothing_to_send
        if (!store.syncClipboard) return R.string.clip_off
        if (sensitiveBlocked(description)) return R.string.clip_sensitive_blocked
        val queued = Link.sendConfirmed(Protocol.Clipboard(text, isSensitive(description), shared))
        // Sent anyway with the protection off, but a password never lands in the history.
        if (queued && !isSensitive(description)) ClipHistory.add(text, fromMac = false)
        if (queued) Link.moved(Link.Moved.Kind.CLIPBOARD, toMac = true)
        return if (queued) R.string.clip_sent else R.string.clip_offline
    }

    /**
     * Password managers and OTP fields set `android.content.extra.IS_SENSITIVE` when copying.
     * The constant arrived in API 33, but the extra itself is a plain string key that apps set on
     * older versions too (Android's guidance says to), so it is read on every version. Both
     * outbound paths run through here so the exported share-sheet target cannot bypass the toggle.
     */
    private fun sensitiveBlocked(description: ClipDescription?): Boolean {
        if (!store.clipboardSkipSensitive) return false
        val sensitive = isSensitive(description)
        if (sensitive) Journal.i("sensitive clipboard content not sent")
        return sensitive
    }

    private fun notifyPastable(text: String, sensitive: Boolean) {
        val paste = PendingIntent.getActivity(
            context, 2,
            ClipHelperActivity.putIntent(context, text, sensitive),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val title = context.getString(R.string.clip_incoming_title)
        // The content is NOT SHOWN on the lock screen: the incoming text may be a password or
        // an OTP. The public version carries only the title; the full text appears once unlocked.
        val public = Notification.Builder(context, LinkService.CHANNEL_CLIP)
            .setSmallIcon(R.drawable.ic_clipboard)
            .setContentTitle(title)
            .build()
        val n = Notification.Builder(context, LinkService.CHANNEL_CLIP)
            .setSmallIcon(R.drawable.ic_clipboard)
            .setContentTitle(title)
            .apply {
                if (sensitive) return@apply
                setContentText(text.take(120).lineSequence().first())
                setStyle(Notification.BigTextStyle().bigText(text.take(400)))
            }
            .setContentIntent(paste)
            .addAction(
                Notification.Action.Builder(
                    null as android.graphics.drawable.Icon?,
                    context.getString(R.string.clip_paste_action), paste,
                ).build()
            )
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(public)
            .setAutoCancel(true)
            .build()
        context.getSystemService(NotificationManager::class.java).notify(CLIP_NOTIF_ID, n)
    }

    companion object {
        private const val LABEL = "AndroMac"

        /** `ClipDescription.EXTRA_IS_SENSITIVE`, spelled out so it can be read below API 33. */
        private const val EXTRA_IS_SENSITIVE = "android.content.extra.IS_SENSITIVE"

        /** The Mac's text as a clip; with the mark, Android's own preview of a copy hides the text. */
        fun clipFromMac(text: String, sensitive: Boolean): ClipData = ClipData.newPlainText(LABEL, text).apply {
            if (sensitive) description.extras = PersistableBundle().apply { putBoolean(EXTRA_IS_SENSITIVE, true) }
        }

        /** The clip is marked as a password or a code; the share confirmation hides its text. */
        fun isSensitive(description: ClipDescription?): Boolean =
            description?.extras?.getBoolean(EXTRA_IS_SENSITIVE) == true

        private const val CLIP_NOTIF_ID = 2
        private const val CLIP_REQUEST_ID = 6
        /** The Mac is waiting for an answer now; an hour later the button means nothing. */
        private const val REQUEST_TIMEOUT_MS = 60_000L

        /** Echo breaker: never send text that came from the Mac back to the Mac. */
        @Volatile
        var lastFromMac: String? = null

        /** When the Mac's text was written here; the phone's own "Copied" toast for it is not a copy. */
        @Volatile
        var lastFromMacAt = 0L

        /** The last clipboard this phone sent, so opening the app twice does not send it twice. */
        @Volatile
        private var lastSent: String? = null
        private const val MAX_ASKS = 3

        /** The last copy went into a dead link, too long ago to be sent again by itself: it is news to the Mac. */
        internal fun notArrived() { lastSent = null }
    }
}
