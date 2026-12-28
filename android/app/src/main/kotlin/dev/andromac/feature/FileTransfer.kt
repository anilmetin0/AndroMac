// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.StatFs
import android.os.SystemClock
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.text.format.Formatter
import android.util.Base64
import dev.andromac.core.Journal
import dev.andromac.R
import dev.andromac.core.FileNames
import dev.andromac.core.Link
import dev.andromac.core.Protocol
import dev.andromac.core.Store
import org.json.JSONObject
import java.io.InputStream
import java.io.OutputStream
import java.security.MessageDigest
import java.security.SecureRandom
import java.text.NumberFormat

/**
 * File transfer in both directions (PROTOCOL §5 `file_*`), one transfer at a time per direction.
 *
 * Everything runs on whichever thread calls in — the LinkService read thread for messages,
 * a worker for the share sheet and for the notification buttons, never the main thread — and
 * serializes on this object. There is no thread of its own and no timer (PROTOCOL §6.12):
 * the next chunk goes out when the ack arrives, progress is repainted at most once a second
 * by comparing timestamps at that moment, and a stalled transfer simply ends with the session.
 *
 * Nothing touches the disk before `file_accept`. Incoming files land in Downloads through
 * MediaStore with IS_PENDING=1 until the hash matches, so no storage permission is needed and
 * a half file is never visible. The file is opened only when the user taps the notification.
 */
object FileTransfer {

    // ---------------------------------------------------------------- sender

    private class Outgoing(
        val id: String, val name: String, val size: Long, val mime: String?, val input: InputStream,
        /** The Mac it was shared for ([Store.activeMacKey]); no other one is offered it. */
        val mac: String?,
    ) {
        val digest: MessageDigest = MessageDigest.getInstance("SHA-256")
        var seq = 0
        /** The next sequence number an ack is expected for; `seq - acked` is what is in flight. */
        var acked = 0
        var sent = 0L
        var done = false
        var lastUi = 0L
        /** Only the file being read holds one; fifty may wait. */
        val buf by lazy(LazyThreadSafetyMode.NONE) { ByteArray(Protocol.FILE_CHUNK) }
    }

    private val queue = ArrayDeque<Outgoing>()
    @Volatile private var out: Outgoing? = null
    /** How the files of this run ended, until the queue is empty: the name and the title of its result. */
    private val results = mutableListOf<Pair<String, Int>>()

    /** A file is moving or waits for the Mac: ending the process now would lose it. */
    val busy: Boolean get() = out != null || inc != null || queue.isNotEmpty()

    /**
     * From the share sheet, on a worker. The streams are opened HERE, while the share grant is
     * valid — the grant dies with the activity, an open descriptor does not, so a file shared while
     * the Mac is away waits in the queue and goes out once it connects. Opening can mean a download
     * from a cloud provider, so it happens outside the lock. Returns how many found
     * no room in the queue and how many are too large or could not be opened. Nothing is queued once [stopped] says so.
     * [files] carry the names the user was shown: their provider may give another one when asked again.
     */
    fun enqueue(ctx: Context, files: List<Pair<Uri, String>>, stopped: () -> Boolean): Pair<Int, Int> {
        val app = ctx.applicationContext
        val mac = Store(app).activeMacKey
        val room = synchronized(this) { MAX_QUEUE - queue.size }
        val opened = mutableListOf<Outgoing>()
        var tried = 0
        for ((uri, name) in files) {
            if (stopped() || opened.size >= room) break
            tried++
            open(app, uri, name, mac)?.let { opened += it }
        }
        synchronized(this) {
            if (stopped()) { opened.forEach(::close); return 0 to 0 }
            queue.addAll(opened)
            if (out == null) startNext(app)
        }
        return Pair(files.size - tried, tried - opened.size)
    }

    /** What a shared file will be called on the Mac. Asks the app it comes from, so not on the main thread. */
    fun nameOf(ctx: Context, uri: Uri): String {
        val name = runCatching {
            ctx.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst()) c.getString(0) else null
            }
        }.getOrNull()
        return FileNames.sanitize(name ?: uri.lastPathSegment.orEmpty())
    }

    /** What the app a file comes from says about its size, -1 when it does not. Not on the main thread. */
    fun sizeOf(ctx: Context, uri: Uri): Long = runCatching {
        ctx.contentResolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { c ->
            if (c.moveToFirst() && !c.isNull(0)) c.getLong(0) else null
        }
    }.getOrNull() ?: -1L

    /** The next file for the Mac that has proven this key; those shared for another one wait for that one. */
    private fun next(ctx: Context, link: ByteArray): Outgoing? {
        val mac = Store(ctx).keyOf(link)
        return queue.firstOrNull { it.mac == mac }
    }

    private fun close(o: Outgoing) { val _ = runCatching { o.input.close() } }

    /** Takes what waits for this Mac out of the queue, and returns it. */
    private fun dropQueued(mac: String?): List<Outgoing> =
        queue.filter { it.mac == mac }.onEach { close(it); queue.remove(it) }

    private fun open(ctx: Context, uri: Uri, name: String, mac: String?): Outgoing? {
        // Only content:// — a file:// pointing into our own data directory would let any app
        // ship our prefs to the Mac through the exported share target.
        if (uri.scheme != "content") return null
        val r = ctx.contentResolver
        var size = sizeOf(ctx, uri)
        if (size < 0) size = runCatching { r.openAssetFileDescriptor(uri, "r")?.use { it.length } }.getOrNull() ?: -1L
        if (size < 0 || size > Protocol.MAX_FILE_SIZE) {
            Journal.i("share: unknown or oversized file, skipped")
            return null
        }
        val input = runCatching { r.openInputStream(uri) }.getOrNull() ?: return null
        return Outgoing(
            id = ByteArray(16).also(SecureRandom()::nextBytes).toHexString(),
            name = name,
            size = size,
            mime = r.getType(uri),
            input = input,
            mac = mac,
        )
    }

    private fun startNext(ctx: Context) {
        if (out != null) return
        // A Mac that was forgotten is not coming back for its files.
        val saved = Store(ctx).savedMacs.map { it.key }
        queue.filter { it.mac !in saved }.forEach { close(it); queue.remove(it) }
        val link = Link.macKey ?: run { showWaiting(ctx); return }
        val next = next(ctx, link) ?: return
        queue.remove(next)
        if (!Link.sendTo(link, Protocol.fileOffer(next.id, next.name, next.size, next.mime))) {
            // The link dropped under us: nothing of this file was read, so it waits for the next one.
            queue.addFirst(next)
            showWaiting(ctx)
            return
        }
        out = next
        // A new run does not write over the result of the last one.
        if (results.isEmpty()) ctx.getSystemService(NotificationManager::class.java).cancel(NOTIF_OUT_DONE)
        next.lastUi = SystemClock.elapsedRealtime()
        Journal.i("file offer sent (${next.size} B)")
        showOutProgress(ctx, next)
    }

    private fun onAccept(ctx: Context, id: String) {
        val o = out?.takeIf { it.id == id } ?: return
        pump(ctx, o)
    }

    private fun onAck(ctx: Context, id: String, seq: Int) {
        val o = out?.takeIf { it.id == id } ?: return
        if (seq != o.acked) { cancelOut(ctx, "out_of_order"); return }
        o.acked++
        pump(ctx, o)
        val now = SystemClock.elapsedRealtime()
        if (out === o && now - o.lastUi >= UI_INTERVAL_MS) { o.lastUi = now; showOutProgress(ctx, o) }
    }

    /**
     * Keep the window full (PROTOCOL §5 step 3): chunks go out until [Protocol.FILE_WINDOW] of them
     * are unacked. With one chunk in flight every 512 KiB cost a full round trip, which on a home
     * network is what limited the transfer rather than the link itself.
     */
    private fun pump(ctx: Context, o: Outgoing) {
        while (o.sent < o.size && o.seq - o.acked < Protocol.FILE_WINDOW) {
            val want = minOf(Protocol.FILE_CHUNK.toLong(), o.size - o.sent).toInt()
            val n = readFully(o.input, o.buf, want)
            if (n != want) { cancelOut(ctx, "read_error"); return }   // the file shrank under us
            o.digest.update(o.buf, 0, n)
            o.sent += n
            if (!Link.sendFileChunk(Protocol.fileChunk(o.id, o.seq, o.buf, n))) {
                endOut(ctx, R.string.file_failed_send)
                return
            }
            o.seq++
        }
        // `file_done` goes out on the same connection right after the last chunk, so it arrives
        // after it; the Mac verifies the hash only once every chunk has been written.
        if (o.sent >= o.size && !o.done) { o.done = true; sendDone(o) }
    }

    private fun sendDone(o: Outgoing) {
        Link.send(Protocol.fileDone(o.id, o.digest.digest().toHexString()))
    }

    private fun onResult(ctx: Context, id: String, ok: Boolean) {
        if (out?.id != id) return
        if (ok) Link.moved(Link.Moved.Kind.FILE, toMac = true)
        endOut(ctx, if (ok) R.string.file_sent else R.string.file_failed_send)
    }

    private fun cancelOut(ctx: Context, reason: String) {
        val o = out ?: return
        Link.send(Protocol.fileCancel(o.id, reason))
        endOut(ctx, R.string.file_failed_send)
    }

    /** The current file is over, with [titleRes] for its result or none (cancelled here): on to the next. */
    private fun endOut(ctx: Context, titleRes: Int?) {
        closeOut(titleRes)
        startNext(ctx)
        if (out == null && Link.macKey?.let { next(ctx, it) } == null) showResults(ctx)
    }

    private fun closeOut(titleRes: Int?) {
        val o = out ?: return
        close(o)
        if (titleRes != null) results += o.name to titleRes
        out = null
    }

    /** Nothing more for this Mac: one notification for all of it, so thirty photos do not alert thirty times. */
    private fun showResults(ctx: Context) {
        Updater.transferEnded()
        // The result has a number of its own: Android drops updates of one notification that come too
        // fast, and the last of many small files left "Sending…" behind.
        ctx.getSystemService(NotificationManager::class.java).cancel(NOTIF_OUT)
        showWaiting(ctx)        // files for another Mac
        val all = results.toList()
        results.clear()
        if (all.size < 2) {
            all.firstOrNull()?.let { (name, titleRes) -> notify(ctx, NOTIF_OUT_DONE, titleRes, name) }
            return
        }
        val failed = all.filter { it.second != R.string.file_sent }
        val title = if (failed.isEmpty()) ctx.resources.getQuantityString(R.plurals.files_sent, all.size, all.size)
            else ctx.getString(R.string.files_sent_some, all.size - failed.size, all.size)
        val names = failed.ifEmpty { all }.joinToString(", ") { it.first }
        val text = if (failed.isEmpty()) names else ctx.getString(R.string.files_not_sent, names)
        ctx.getSystemService(NotificationManager::class.java).notify(
            NOTIF_OUT_DONE,
            builder(ctx).setContentTitle(title).setContentText(text)
                .setStyle(Notification.BigTextStyle().bigText(text)).setAutoCancel(true).build()
        )
    }

    // ---------------------------------------------------------------- receiver

    private class Incoming(val id: String, val name: String, val size: Long, val mime: String?) {
        val digest: MessageDigest = MessageDigest.getInstance("SHA-256")
        var item: Uri? = null
        var output: OutputStream? = null
        var received = 0L
        var seq = 0
        var lastUi = 0L
    }

    /** Offered and waiting for the user's Accept / Decline. Nothing on disk yet. */
    private var pending: Incoming? = null
    @Volatile private var inc: Incoming? = null

    private fun onOffer(ctx: Context, msg: JSONObject) {
        val id = msg.optString("id")
        if (id.isEmpty() || id.length > 64) return
        val store = Store(ctx)
        val size = msg.optLong("size", -1)
        val reason = when {
            !store.fileTransfer -> "disabled"
            pending != null || inc != null -> "busy"
            size < 0 || size > Protocol.MAX_FILE_SIZE -> "too_large"
            size > freeSpace(ctx) -> "no_space"
            else -> null
        }
        if (reason != null) { Link.send(Protocol.fileReject(id, reason)); return }

        // The MIME type is peer-supplied: it goes into MediaStore and the ACTION_VIEW intent, so
        // accept only a plain `type/subtype` token of sane length; anything else is treated as absent.
        val mime = msg.optString("mime").takeIf { it.length <= 128 && MIME_TOKEN.matches(it) }
        val offer = Incoming(id, FileNames.sanitize(msg.optString("name")), size, mime)
        if (store.fileAutoAccept) { accept(ctx, offer); return }
        val nm = ctx.getSystemService(NotificationManager::class.java)
        // The question has nowhere to appear: the Mac says so instead of waiting for ever.
        if (!nm.areNotificationsEnabled()) { Link.send(Protocol.fileReject(id, "disabled")); return }
        pending = offer
        nm.notify(
            NOTIF_IN,
            builder(ctx)
                .setContentTitle(ctx.getString(R.string.file_offer_title, store.pairedName))
                .setContentText("${offer.name} · ${Formatter.formatShortFileSize(ctx, offer.size)}")
                .setDeleteIntent(action(ctx, ACTION_DECLINE, id))
                .addAction(actionButton(ctx, R.string.file_accept, ACTION_ACCEPT, id))
                .addAction(actionButton(ctx, R.string.file_decline, ACTION_DECLINE, id))
                .build()
        )
    }

    private fun accept(ctx: Context, offer: Incoming) {
        val r = ctx.contentResolver
        val collection = MediaStore.Downloads.EXTERNAL_CONTENT_URI
        val name = FileNames.unique(offer.name) { candidate ->
            r.query(
                collection, arrayOf(MediaStore.MediaColumns._ID),
                "${MediaStore.MediaColumns.DISPLAY_NAME}=?", arrayOf(candidate), null,
            )?.use { it.count > 0 } ?: false
        }
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
            offer.mime?.let { put(MediaStore.MediaColumns.MIME_TYPE, it) }
        }
        val item = runCatching { r.insert(collection, values) }.getOrNull()
        val output = item?.let { runCatching { r.openOutputStream(it, "w") }.getOrNull() }
        if (item == null || output == null) {
            Journal.w("could not create the Downloads entry")
            item?.let { val _ = runCatching { r.delete(it, null, null) } }
            Link.send(Protocol.fileReject(offer.id, "write_error"))
            notify(ctx, NOTIF_IN, R.string.file_failed_receive, offer.name)
            return
        }
        offer.item = item
        offer.output = output
        inc = offer
        Link.send(Protocol.fileAccept(offer.id))
        offer.lastUi = SystemClock.elapsedRealtime()
        showInProgress(ctx, offer)
    }

    private fun onChunk(ctx: Context, msg: JSONObject) {
        val i = inc?.takeIf { it.id == msg.optString("id") } ?: return   // not accepted: ignored, nothing allocated
        if (msg.optInt("seq", -1) != i.seq) { cancelIn(ctx, "out_of_order"); return }
        val data = runCatching { Base64.decode(msg.optString("data"), Base64.DEFAULT) }.getOrNull()
        if (data == null || data.size > Protocol.FILE_CHUNK) { cancelIn(ctx, "bad_chunk"); return }
        if (i.received + data.size > i.size) { cancelIn(ctx, "overshoot"); return }
        try {
            i.output!!.write(data)
        } catch (e: Exception) {
            Journal.w("write failed: ${e.message}")
            cancelIn(ctx, "write_error")
            return
        }
        i.digest.update(data)
        i.received += data.size
        i.seq++
        Link.send(Protocol.fileAck(i.id, i.seq - 1))
        val now = SystemClock.elapsedRealtime()
        if (now - i.lastUi >= UI_INTERVAL_MS) { i.lastUi = now; showInProgress(ctx, i) }
    }

    private fun onDone(ctx: Context, msg: JSONObject) {
        val i = inc?.takeIf { it.id == msg.optString("id") } ?: return
        val r = ctx.contentResolver
        val closed = runCatching { i.output?.close() }.isSuccess
        val hash = i.digest.digest().toHexString()
        val ok = closed && i.received == i.size && hash == msg.optString("sha256").lowercase()
        if (!ok) {
            Journal.i("file rejected: size ${i.received}/${i.size}, hash ${if (closed) "mismatch" else "n/a"}")
            failIn(ctx, i, if (closed) "hash_mismatch" else "write_error")
            return
        }
        val published = runCatching {
            r.update(i.item!!, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null) > 0
        }.getOrDefault(false)
        if (!published) {
            failIn(ctx, i, "write_error")
            return
        }
        val item = i.item!!
        val nm = ctx.getSystemService(NotificationManager::class.java)
        inc = null
        nm.cancel(NOTIF_IN)
        Link.send(Protocol.fileResult(i.id, true))
        Link.moved(Link.Moved.Kind.FILE, toMac = false)
        Updater.transferEnded()
        Journal.i("file received")
        // Opened by what the visible name says, not by the sender's MIME type: a file shown as
        // IMG_2031.jpg must not open the package installer. An APK, or a name whose type is not
        // known, only opens Downloads: "*/*" would match the installer as well, and this app
        // holds the install permission for its own updater.
        val ext = i.name.substringAfterLast('.', "").lowercase()
        val type = android.webkit.MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)
        val open = if (type == null || type == APK_MIME) {
            Intent(android.app.DownloadManager.ACTION_VIEW_DOWNLOADS)
        } else {
            Intent(Intent.ACTION_VIEW).setDataAndType(item, type).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        val view = PendingIntent.getActivity(
            ctx, REQ_VIEW,
            open.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        // Files that arrive within a minute of each other share one notification naming them all;
        // a lone file keeps its own, so an earlier one is not overwritten before it was seen.
        val now = SystemClock.elapsedRealtime()
        if (now - batchAt > BATCH_MS) batch.clear()
        batchAt = now
        batch += i.name
        if (batch.size == 1) {
            batchNotif = NOTIF_RECEIVED_BASE + (ContentUris.parseId(item) % 1000).toInt()
            nm.notify(batchNotif, builder(ctx)
                .setContentTitle(ctx.getString(R.string.file_received))
                .setContentText(i.name)
                .setSubText(ctx.getString(R.string.file_received_tap))
                .setContentIntent(view)
                .setAutoCancel(true)
                .build())
            return
        }
        val downloads = PendingIntent.getActivity(
            ctx, REQ_VIEW,
            Intent(android.app.DownloadManager.ACTION_VIEW_DOWNLOADS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val title = ctx.resources.getQuantityString(R.plurals.files_received, batch.size, batch.size)
        nm.notify(batchNotif, builder(ctx)
            .setContentTitle(title)
            .setContentText(batch.joinToString(", "))
            .setStyle(Notification.InboxStyle().also { st -> batch.forEach { st.addLine(it) } })
            .setOnlyAlertOnce(true)
            .setContentIntent(downloads)
            .setAutoCancel(true)
            .build())
    }

    /** The names under the current "received" notification, when the last one came, and its id. */
    private val batch = mutableListOf<String>()
    private var batchAt = 0L
    private var batchNotif = 0

    private fun cancelIn(ctx: Context, reason: String) {
        val i = inc ?: return
        Link.send(Protocol.fileCancel(i.id, reason))
        discardIn(ctx)
        notify(ctx, NOTIF_IN, R.string.file_failed_receive, i.name)
    }

    /** All of it came, but it is not the file that was sent or could not be kept: both sides are told. */
    private fun failIn(ctx: Context, i: Incoming, reason: String) {
        discardIn(ctx)
        Link.send(Protocol.fileResult(i.id, false, reason))
        notify(ctx, NOTIF_IN, R.string.file_failed_receive, i.name)
    }

    /** Closes and deletes the pending Downloads entry; nothing of it was ever visible. */
    private fun discardIn(ctx: Context) {
        val i = inc ?: return
        inc = null
        val _ = runCatching { i.output?.close() }
        i.item?.let { val _ = runCatching { ctx.contentResolver.delete(it, null, null) } }
        ctx.getSystemService(NotificationManager::class.java).cancel(NOTIF_IN)
        Updater.transferEnded()
    }

    // ---------------------------------------------------------------- entry points

    /** Every `file_*` message from the Mac lands here, on the LinkService read thread. */
    @Synchronized
    fun handle(ctx: Context, msg: JSONObject) {
        val app = ctx.applicationContext
        val id = msg.optString("id")
        when (msg.optString("t")) {
            Protocol.T_FILE_OFFER -> onOffer(app, msg)
            Protocol.T_FILE_CHUNK -> onChunk(app, msg)
            Protocol.T_FILE_DONE -> onDone(app, msg)
            Protocol.T_FILE_ACCEPT -> onAccept(app, id)
            Protocol.T_FILE_ACK -> onAck(app, id, msg.optInt("seq", -1))
            Protocol.T_FILE_RESULT -> onResult(app, id, msg.optBoolean("ok", false))
            Protocol.T_FILE_REJECT -> if (out?.id == id) {
                Journal.i("file rejected by the Mac: ${msg.optString("reason")}")
                if (msg.optString("reason") == "declined") {
                    val mac = out?.mac
                    closeOut(R.string.file_declined)
                    // A No there is meant for all of them, not to be asked again for each.
                    results += dropQueued(mac).map { it.name to R.string.file_declined }
                    endOut(app, null)
                } else endOut(app, R.string.file_failed_send)
            }
            Protocol.T_FILE_CANCEL -> when (id) {
                out?.id -> endOut(app, R.string.file_failed_send)
                inc?.id -> {
                    val name = inc?.name.orEmpty()
                    discardIn(app)
                    notify(app, NOTIF_IN, R.string.file_failed_receive, name)
                }
                pending?.id -> { pending = null; app.getSystemService(NotificationManager::class.java).cancel(NOTIF_IN) }
            }
        }
    }

    /** Notifications that outlived their process: what they show is gone, and their buttons do nothing. */
    @Synchronized
    fun clearStale(ctx: Context) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (inc == null && pending == null) nm.cancel(NOTIF_IN)
        if (out == null && queue.isEmpty()) nm.cancel(NOTIF_OUT)
    }

    /** The notification buttons. */
    @Synchronized
    fun userAction(ctx: Context, action: String, id: String) {
        val app = ctx.applicationContext
        when (action) {
            ACTION_ACCEPT -> pending?.takeIf { it.id == id }?.let { pending = null; accept(app, it) }
            ACTION_DECLINE -> pending?.takeIf { it.id == id }?.let {
                pending = null
                app.getSystemService(NotificationManager::class.java).cancel(NOTIF_IN)
                Link.send(Protocol.fileReject(id, "declined"))
            }
            ACTION_CANCEL_IN -> if (inc?.id == id) {
                Link.send(Protocol.fileCancel(id, "user"))
                discardIn(app)
            }
            ACTION_CANCEL_QUEUE -> {
                // Beside a file on its way it stands for what goes to that Mac; the rest waits for its own.
                val now = out
                if (now != null) dropQueued(now.mac) else {
                    queue.forEach(::close)
                    queue.clear()
                }
                now?.let { Link.send(Protocol.fileCancel(it.id, "user")) }
                app.getSystemService(NotificationManager::class.java).cancel(NOTIF_OUT)
                endOut(app, null)
            }
            ACTION_CANCEL_OUT -> if (out?.id == id) {
                Link.send(Protocol.fileCancel(id, "user"))
                app.getSystemService(NotificationManager::class.java).cancel(NOTIF_OUT)
                endOut(app, null)
            }
        }
    }

    /**
     * From LinkService's `finally`: a transfer under way is not resumed and its temporary file goes
     * (PROTOCOL §5 step 6). Files not started yet stay queued for the next session; one that was
     * only offered goes back to the front, since nothing of it was read.
     */
    @Synchronized
    fun onSessionEnded(ctx: Context) {
        val app = ctx.applicationContext
        val nm = app.getSystemService(NotificationManager::class.java)
        if (inc != null || pending != null) { pending = null; discardIn(app); nm.cancel(NOTIF_IN) }
        val o = out
        if (o?.sent == 0L) {
            out = null
            queue.addFirst(o)
        } else {
            closeOut(R.string.file_failed_send)
        }
        // Not endOut: the ended session is still published here, and an offer to it would go nowhere.
        if (queue.isEmpty()) showResults(app) else showWaiting(app)
    }

    /** From LinkService once the hello is queued: whatever waited for the Mac goes out now. */
    @Synchronized
    fun onSessionStarted(ctx: Context) = startNext(ctx.applicationContext)

    // ---------------------------------------------------------------- helpers

    private fun freeSpace(ctx: Context): Long =
        runCatching { StatFs((ctx.getExternalFilesDir(null) ?: ctx.filesDir).path).availableBytes }
            .getOrDefault(Long.MAX_VALUE)   // unknown: let MediaStore's own write error decide

    private fun readFully(input: InputStream, buf: ByteArray, len: Int): Int {
        var off = 0
        while (off < len) {
            val n = try { input.read(buf, off, len - off) } catch (e: Exception) { return off }
            if (n < 0) break
            off += n
        }
        return off
    }

    // ---------------------------------------------------------------- notifications

    /** [quiet] for what only keeps the user posted (progress, waiting); offers and results may alert. */
    private fun builder(ctx: Context, quiet: Boolean = false): Notification.Builder {
        val channel = if (quiet) {
            NotificationChannel(CHANNEL_PROGRESS, ctx.getString(R.string.file_channel_progress), NotificationManager.IMPORTANCE_LOW)
        } else {
            NotificationChannel(CHANNEL, ctx.getString(R.string.file_channel), NotificationManager.IMPORTANCE_DEFAULT)
                .apply { description = ctx.getString(R.string.file_channel_desc) }
        }
        ctx.getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        return Notification.Builder(ctx, channel.id).setSmallIcon(R.drawable.ic_notification)
    }

    private fun action(ctx: Context, action: String, id: String): PendingIntent = PendingIntent.getBroadcast(
        ctx, 0,
        Intent(ctx, FileActionReceiver::class.java).setAction(action).putExtra(EXTRA_ID, id),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    private fun actionButton(ctx: Context, titleRes: Int, action: String, id: String) =
        Notification.Action.Builder(null as Icon?, ctx.getString(titleRes), action(ctx, action, id)).build()

    /** The queue is waiting for the Mac; it can be emptied from here. */
    private fun showWaiting(ctx: Context) {
        if (queue.isEmpty()) return
        val key = queue.first().mac
        val mac = Store(ctx).savedMacs.firstOrNull { it.key == key }?.name.orEmpty().ifEmpty { "Mac" }
        ctx.getSystemService(NotificationManager::class.java).notify(
            NOTIF_OUT,
            builder(ctx, quiet = true)
                .setContentTitle(ctx.resources.getQuantityString(R.plurals.file_waiting, queue.size, queue.size, mac))
                .setContentText(ctx.getString(R.string.file_waiting_note))
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .addAction(actionButton(ctx, R.string.file_cancel, ACTION_CANCEL_QUEUE, ""))
                .build()
        )
    }

    private fun showInProgress(ctx: Context, i: Incoming) =
        progress(ctx, NOTIF_IN, ctx.getString(R.string.file_receiving, i.name), i.received, i.size, ACTION_CANCEL_IN, i.id)

    private fun showOutProgress(ctx: Context, o: Outgoing) =
        progress(ctx, NOTIF_OUT, ctx.getString(R.string.file_sending, o.name), o.sent, o.size, ACTION_CANCEL_OUT, o.id, more = queue.any { it.mac == o.mac })

    private fun progress(ctx: Context, notifId: Int, title: String, done: Long, total: Long, cancel: String, id: String, more: Boolean = false) {
        val pct = if (total == 0L) 100 else (done * 100 / total).toInt()
        ctx.getSystemService(NotificationManager::class.java).notify(
            notifId,
            builder(ctx, quiet = true)
                .setContentTitle(title)
                .setContentText("${Formatter.formatShortFileSize(ctx, done)} / ${Formatter.formatShortFileSize(ctx, total)}")
                .setProgress(100, pct, false)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .asLiveUpdate(NumberFormat.getPercentInstance().format(pct / 100.0))
                .addAction(actionButton(ctx, R.string.file_cancel, cancel, id))
                .apply { if (more) addAction(actionButton(ctx, R.string.file_cancel_all, ACTION_CANCEL_QUEUE, "")) }
                .build()
        )
    }

    /** Android 16 and later: a chip in the status bar with [chip], and a place on the lock screen. */
    private fun Notification.Builder.asLiveUpdate(chip: String) = apply {
        if (Build.VERSION.SDK_INT < 36) return@apply
        setShortCriticalText(chip)
        // By key: the setter came with 36.1, the system reads the extra on 36.0 too.
        addExtras(Bundle().apply { putBoolean(Notification.EXTRA_REQUEST_PROMOTED_ONGOING, true) })
    }

    private fun notify(ctx: Context, notifId: Int, titleRes: Int, name: String) {
        ctx.getSystemService(NotificationManager::class.java).notify(
            notifId,
            builder(ctx).setContentTitle(ctx.getString(titleRes)).setContentText(name)
                .setAutoCancel(true).build()
        )
    }

    const val CHANNEL = "files"
    private const val CHANNEL_PROGRESS = "files_progress"
    private val MIME_TOKEN = Regex("[A-Za-z0-9!#$&^_.+-]+/[A-Za-z0-9!#$&^_.+-]+")
    const val ACTION_ACCEPT = "dev.andromac.FILE_ACCEPT"
    const val ACTION_DECLINE = "dev.andromac.FILE_DECLINE"
    const val ACTION_CANCEL_IN = "dev.andromac.FILE_CANCEL_IN"
    const val ACTION_CANCEL_OUT = "dev.andromac.FILE_CANCEL_OUT"
    const val ACTION_CANCEL_QUEUE = "dev.andromac.FILE_CANCEL_QUEUE"
    const val EXTRA_ID = "id"
    private const val NOTIF_IN = 10
    private const val NOTIF_OUT = 11
    private const val NOTIF_OUT_DONE = 13
    private const val NOTIF_RECEIVED_BASE = 1000
    private const val BATCH_MS = 60_000L
    private const val REQ_VIEW = 6
    private const val APK_MIME = "application/vnd.android.package-archive"
    private const val MAX_QUEUE = 50
    private const val UI_INTERVAL_MS = 1_000L
}

/** Accept / Decline / Cancel from the notifications. exported=false in the manifest. */
class FileActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        // Accept creates the Downloads entry, and a chunk on its way to the disk holds the lock.
        val result = goAsync()
        Thread {
            FileTransfer.userAction(context, action, intent.getStringExtra(FileTransfer.EXTRA_ID).orEmpty())
            result.finish()
        }.start()
    }
}
