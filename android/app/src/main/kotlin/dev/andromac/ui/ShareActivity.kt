// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui

import android.app.NotificationManager
import android.content.ClipDescription
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import android.text.format.Formatter
import android.util.Size
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Store
import dev.andromac.feature.ClipboardBridge
import dev.andromac.feature.FileTransfer
import dev.andromac.feature.SharePreview
import dev.andromac.net.LinkService
import dev.andromac.ui.components.AppDialog
import dev.andromac.ui.setup.GuardApproval
import dev.andromac.ui.theme.AndroMacSize
import dev.andromac.ui.theme.AndroMacSpacing
import dev.andromac.ui.theme.AndroMacTheme
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/**
 * The share-sheet target ("Send to Mac"). Text without a stream goes out as a `clipboard` message
 * (PROTOCOL §5); streams are queued in [FileTransfer], which opens them while this activity,
 * and with it the sheet's temporary read grant, is still there. Nothing is persisted.
 *
 * This is an EXPORTED activity, so it only ever reads what the intent carries — it never
 * touches the clipboard itself (see [ClipHelperActivity]) and accepts `content://` Uris only.
 * Any app can start it with an explicit intent, and the system chooser starts it with the
 * sharing app's identity, so the two look the same here. What is shared therefore waits for one tap
 * on "Send to Mac": otherwise any app could overwrite the Mac's clipboard, or put files into its
 * Downloads under this phone's name, without the user knowing. Files picked in AndroMac go at once ([picked]).
 */
class ShareActivity : ComponentActivity() {

    @Suppress("DEPRECATION")        // overridePendingTransition / getParcelableExtra: the replacements are above minSdk
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.clearFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND)     // only for the dialogs
        overridePendingTransition(0, 0)
        // Any app can start this one, also with extras of a class that is not here: reading those throws.
        val streams: List<Uri> = try { when (intent?.action) {
            Intent.ACTION_SEND -> listOfNotNull(
                if (Build.VERSION.SDK_INT >= 33) intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                else intent.getParcelableExtra(Intent.EXTRA_STREAM)
            )
            Intent.ACTION_SEND_MULTIPLE -> (
                if (Build.VERSION.SDK_INT >= 33) intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
                else intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)
            ).orEmpty()
            else -> { finish(); return }
        } } catch (e: RuntimeException) { finish(); return }
        val chosenHere = streams == picked
        picked = null
        val store = Store(this)
        val mac = store.pairedName.ifEmpty { "Mac" }
        val message = when {
            !Link.isConnected && !store.isPaired -> getString(R.string.fgs_no_pair)
            // Files wait in the queue for the Mac; text has nowhere to wait, but the next try finds the link up.
            !Link.isConnected && streams.isEmpty() -> {
                LinkService.start(this, LinkService.ACTION_CONNECT)
                getString(R.string.file_not_connected, mac)
            }
            streams.isEmpty() -> {
                val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString().orEmpty()     // may be styled
                val description = intent.clipData?.description
                if (text.isNotBlank()) { confirmText(store, text, description); return }
                getString(R.string.clip_nothing_to_send)
            }
            !store.fileTransfer -> getString(R.string.file_disabled)
            chosenHere -> { queueFiles(streams, null, mac); return }
            else -> { confirmFiles(streams, mac); return }
        }
        done(message)
    }

    /** As [confirmText], with the names the files will have on the Mac. */
    private fun confirmFiles(streams: List<Uri>, mac: String) {
        var names by mutableStateOf<List<String>?>(null)
        Thread {
            val found = streams.map { FileTransfer.nameOf(this, it) }
            runOnUiThread { names = found }
        }.start()
        setContent {
            AndroMacTheme {
                AppDialog(
                    onDismissRequest = { done(null) },
                    title = { Text(pluralStringResource(R.plurals.share_files_title, streams.size, streams.size)) },
                    text = {
                        LazyColumn(verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.m)) {
                            itemsIndexed(streams) { index, uri -> SharedFile(uri, names?.get(index).orEmpty()) }
                        }
                    },
                    confirmButton = {
                        GuardApproval()
                        Button(enabled = names != null, onClick = { queueFiles(streams, names, mac) }) {
                            Text(stringResource(R.string.share_target))
                        }
                    },
                    dismissButton = {
                        TextButton(onClick = { done(null) }) { Text(stringResource(R.string.file_cancel)) }
                    },
                )
            }
        }
    }

    /** What the app it comes from tells about a file. Asked only for the rows on the screen. */
    private class Look(val size: Long, val icon: Int, val picture: ImageBitmap?)

    @Composable
    private fun SharedFile(uri: Uri, name: String) {
        val context = LocalContext.current
        val look by produceState<Look?>(null, uri) {
            value = withContext(Dispatchers.IO) {
                val type = runCatching { contentResolver.getType(uri) }.getOrNull().orEmpty()
                Look(
                    FileTransfer.sizeOf(context, uri), if (type.startsWith("audio/")) R.drawable.ic_music else R.drawable.ic_file,
                    runCatching { contentResolver.loadThumbnail(uri, Size(THUMBNAIL, THUMBNAIL), null).asImageBitmap() }.getOrNull(),
                )
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.m)) {
            Box(
                Modifier.size(AndroMacSize.mark).clip(MaterialTheme.shapes.medium).background(MaterialTheme.colorScheme.surfaceContainerHighest),
                contentAlignment = Alignment.Center,
            ) {
                look?.let {
                    if (it.picture != null) Image(it.picture, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
                    else Icon(painterResource(it.icon), null, Modifier.size(AndroMacSize.icon))
                }
            }
            Column(Modifier.weight(1f)) {
                Text(
                    name, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurface,
                    maxLines = 3, overflow = TextOverflow.Ellipsis,
                )
                Text(look?.size?.takeIf { it >= 0 }?.let { Formatter.formatShortFileSize(context, it) }.orEmpty(), style = MaterialTheme.typography.bodyMedium)
            }
        }
    }

    /** Files are being opened, and what became of them was not said yet. */
    @Volatile private var opening = false

    /** Off the main thread: opening a file of a cloud provider can download it first. [names] as shown, if they were. */
    private fun queueFiles(streams: List<Uri>, names: List<String>?, mac: String) {
        opening = true
        // One dial now, also with auto-connect off: the user is waiting on this link.
        if (!Link.isConnected) LinkService.start(this, LinkService.ACTION_CONNECT)
        setContent {
            // A file on the phone opens at once; one that comes from a cloud says so and can be stopped.
            var slow by remember { mutableStateOf(false) }
            LaunchedEffect(Unit) { delay(400); slow = true }
            if (slow) AndroMacTheme {
                AppDialog(
                    onDismissRequest = { done(null) },
                    dismissOnClickOutside = false,
                    title = { Text(stringResource(R.string.file_opening)) },
                    text = { LinearProgressIndicator(Modifier.fillMaxWidth()) },
                    confirmButton = {
                        TextButton(onClick = { done(null) }) { Text(stringResource(R.string.file_cancel)) }
                    },
                )
            }
        }
        Thread {
            val files = streams.zip(names ?: streams.map { FileTransfer.nameOf(this, it) })
            var left = false
            val (noRoom, unusable) = FileTransfer.enqueue(this, files) { (isFinishing || isDestroyed).also { left = it } }
            if (!left) opening = false
            val queued = files.size - noRoom - unusable
            // Picked in AndroMac, which is still in front: the notification says it, and the toast would cover the bar.
            val said = names == null && getSystemService(NotificationManager::class.java).areNotificationsEnabled()
            runOnUiThread {
                if (isFinishing) return@runOnUiThread
                done(
                    listOfNotNull(
                        if (queued == 0) null
                        else if (Link.isConnected) if (said) null else resources.getQuantityString(R.plurals.file_queued, queued, queued)
                        else resources.getQuantityString(R.plurals.file_waiting, queued, queued, mac),
                        if (noRoom > 0) getString(R.string.file_dropped, noRoom) else null,
                        if (unusable > 0) getString(R.string.file_unusable, unusable) else null,
                    ).joinToString("\n").ifEmpty { null },
                    if (queued < files.size) Toast.LENGTH_LONG else Toast.LENGTH_SHORT,
                )
            }
        }.start()
    }

    /** One tap sends; Cancel, Back or tapping outside sends nothing. */
    private fun confirmText(store: Store, text: String, description: ClipDescription?) {
        // A password manager's share keeps its text off the screen.
        val preview = if (ClipboardBridge.isSensitive(description)) null else SharePreview.of(text)
        setContent {
            AndroMacTheme {
                AppDialog(
                    onDismissRequest = { done(null) },
                    title = { Text(stringResource(R.string.share_text_title)) },
                    text = preview?.let { { Text(it, Modifier.verticalScroll(rememberScrollState())) } },
                    confirmButton = {
                        GuardApproval()
                        Button(onClick = {
                            // The Mac opens a link in it, so the whole text must have been on this screen.
                            val seen = preview == text.trim()
                            done(getString(ClipboardBridge(this, store).sendText(text, description, shared = seen)))
                        }) { Text(stringResource(R.string.share_target)) }
                    },
                    dismissButton = {
                        TextButton(onClick = { done(null) }) { Text(stringResource(R.string.file_cancel)) }
                    },
                )
            }
        }
    }

    /** Another app came up, which ends this screen (noHistory), and with it what was being opened. */
    override fun onDestroy() {
        super.onDestroy()
        if (opening) Toast.makeText(applicationContext, R.string.file_not_sent, Toast.LENGTH_SHORT).show()
    }

    @Suppress("DEPRECATION")        // overridePendingTransition: the replacement is above minSdk
    private fun done(message: String?, length: Int = Toast.LENGTH_SHORT) {
        opening = false
        if (message != null) Toast.makeText(this, message, length).show()
        if (isFinishing) return
        finish()
        overridePendingTransition(0, 0)
    }

    companion object {
        private const val THUMBNAIL = 192

        /** What the user just picked on the main screen. Kept here: a mark in the intent any app could set. */
        internal var picked: List<Uri>? = null
    }
}
