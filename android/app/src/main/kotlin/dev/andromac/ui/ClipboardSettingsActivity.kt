package dev.andromac.ui

import android.content.Intent
import android.os.Bundle
import android.provider.Settings
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Store
import dev.andromac.feature.CopyWatcher
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.NavRow
import dev.andromac.ui.components.NoteText
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.SwitchRow
import dev.andromac.ui.theme.setAndroMacContent

/** Clipboard detail settings. Split out so the main screen stays uncluttered. */
class ClipboardSettingsActivity : ComponentActivity() {

    private lateinit var store: Store
    private var autoPaste by mutableStateOf(false)
    private var notify by mutableStateOf(false)
    private var sensitive by mutableStateOf(false)
    /** Bumped on return: the auto-send state and the link state live outside this screen. */
    private var tick by mutableIntStateOf(0)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = Store(this)
        autoPaste = store.clipboardAutoPaste
        notify = store.clipboardNotify
        sensitive = store.clipboardSkipSensitive
        setAndroMacContent {
            val state = tick.let { autoSendSummary() to Link.isConnected }
            AndroMacScaffold(stringResource(R.string.clip_title), onBack = ::finish) {
                item { SectionHeader(stringResource(R.string.clip_section_incoming)) }
                item {
                    GroupCard {
                        SwitchRow(stringResource(R.string.clip_auto_paste), autoPaste, { autoPaste = it; store.clipboardAutoPaste = it }, subtitle = stringResource(R.string.clip_auto_paste_note))
                        // With auto-paste off, the notification is the only way in: it must not be turned off.
                        SwitchRow(stringResource(R.string.clip_notify), notify, { notify = it; store.clipboardNotify = it }, subtitle = stringResource(R.string.clip_notify_note), enabled = autoPaste)
                    }
                }
                item { SectionHeader(stringResource(R.string.clip_section_outgoing)) }
                item {
                    GroupCard {
                        NavRow(stringResource(R.string.clip_auto_send), subtitle = stringResource(state.first)) {
                            startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                        }
                        SwitchRow(stringResource(R.string.clip_sensitive), sensitive, { sensitive = it; store.clipboardSkipSensitive = it }, subtitle = stringResource(R.string.clip_sensitive_note))
                    }
                }
                item { SectionHeader(stringResource(R.string.clip_section_send)) }
                item {
                    GroupCard {
                        NavRow(
                            stringResource(R.string.clip_send_now),
                            subtitle = stringResource(if (state.second) R.string.clip_send_ready else R.string.clip_send_offline),
                        ) {
                            if (!Link.isConnected) {
                                Toast.makeText(this@ClipboardSettingsActivity, R.string.clip_send_offline, Toast.LENGTH_SHORT).show()
                            } else {
                                startActivity(ClipHelperActivity.getIntent(this@ClipboardSettingsActivity))
                            }
                        }
                    }
                }
                item { NoteText(stringResource(R.string.clip_limitation)) }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        autoPaste = store.clipboardAutoPaste
        tick++
    }

    private fun autoSendSummary() = when {
        CopyWatcher.running -> R.string.clip_auto_send_on
        CopyWatcher.isStuck(this) -> R.string.copy_watcher_stuck_body
        else -> R.string.clip_auto_send_off
    }
}
