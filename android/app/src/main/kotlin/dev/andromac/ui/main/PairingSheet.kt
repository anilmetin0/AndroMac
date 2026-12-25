// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.main

import android.content.res.Configuration
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import dev.andromac.R
import dev.andromac.ui.setup.GuardApproval
import dev.andromac.ui.theme.AndroMacSize
import dev.andromac.ui.theme.AndroMacSpacing

/** What the pairing screen shows. [sas] is empty for a changed key: the attempt stops before a code exists. */
data class PairingUi(
    val title: String,
    val isWarning: Boolean,
    val peer: String,
    val others: String?,
    val sas: String,
    val note: String,
    val confirm: String,
    val dismiss: String,
    /** The pairing code can only be answered, never dismissed with Back. */
    val cancelable: Boolean,
)

/**
 * Compare the code, then pair or reject: full screen, like the design. Used for a new pairing and
 * for the warning that a Mac's key changed (which has no code).
 */
@Composable
fun PairingSheet(ui: PairingUi, onConfirm: () -> Unit, onDismiss: () -> Unit, onBack: () -> Unit) {
    Dialog(
        onDismissRequest = { if (ui.cancelable) onBack() },
        properties = DialogProperties(
            dismissOnBackPress = ui.cancelable, dismissOnClickOutside = false, usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
        ),
    ) {
        GuardApproval()
        val landscape = LocalConfiguration.current.orientation == Configuration.ORIENTATION_LANDSCAPE
        Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.surface) {
            Column(Modifier.safeDrawingPadding().padding(AndroMacSpacing.l), verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.s)) {
                Column(
                    Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.l, Alignment.CenterVertically),
                ) {
                    // On its side the phone has room for the title and the code, which must be seen without scrolling.
                    if (!landscape) DevicesPair(ui.isWarning)
                    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.s)) {
                        Text(
                            ui.title,
                            style = MaterialTheme.typography.headlineSmall,
                            color = if (ui.isWarning) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurface,
                            textAlign = TextAlign.Center,
                        )
                        if (ui.isWarning) Text(ui.peer, style = MaterialTheme.typography.titleMedium, textAlign = TextAlign.Center)
                        if (ui.sas.isNotEmpty()) CodeBoxes(ui.sas, Modifier.padding(vertical = AndroMacSpacing.s))
                        ui.others?.let {
                            Text(it, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
                        }
                        Text(
                            ui.note, style = MaterialTheme.typography.bodyLarge,
                            color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center,
                        )
                    }
                    if (!ui.isWarning) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.xs)) {
                        Icon(painterResource(R.drawable.ic_lock), null, Modifier.size(16.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
                        Text(stringResource(R.string.pairing_secure), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                val confirm = @Composable { modifier: Modifier ->
                    Button(shapes = ButtonDefaults.shapes(), onClick = onConfirm, modifier = modifier.heightIn(min = AndroMacSize.bottomAction)) {
                        Text(ui.confirm)
                    }
                }
                val dismiss = @Composable { modifier: Modifier -> TextButton(onClick = onDismiss, modifier = modifier) { Text(ui.dismiss) } }
                if (landscape) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.s)) {
                    dismiss(Modifier.weight(1f))
                    confirm(Modifier.weight(1f))
                } else Column(verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.s)) {
                    confirm(Modifier.fillMaxWidth())
                    dismiss(Modifier.fillMaxWidth())
                }
            }
        }
    }
}

@Composable
private fun DevicesPair(warning: Boolean) {
    val colors = MaterialTheme.colorScheme
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.m)) {
        for (icon in listOf(R.drawable.ic_phone, null, R.drawable.ic_laptop)) {
            if (icon == null) {
                Row(horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.xs)) {
                    repeat(4) { Box(Modifier.size(AndroMacSpacing.xs).clip(CircleShape).background(if (warning) colors.error else colors.outline)) }
                }
            } else {
                Box(Modifier.size(AndroMacSize.bottomAction).clip(MaterialTheme.shapes.large).background(colors.primaryContainer), contentAlignment = Alignment.Center) {
                    Icon(painterResource(icon), null, Modifier.size(AndroMacSize.icon), tint = colors.onPrimaryContainer)
                }
            }
        }
    }
}

/** "482915" as two boxes of three: the eye compares three digits at a time. */
@Composable
private fun CodeBoxes(sas: String, modifier: Modifier) {
    FlowRow(
        // Digit by digit, as the Mac reads it.
        modifier.clearAndSetSemantics { contentDescription = sas.toList().joinToString(" ") },
        horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.m, Alignment.CenterHorizontally),
        verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.s),
    ) {
        for (group in sas.chunked(3)) {
            Box(
                Modifier.widthIn(min = AndroMacSize.bottomAction).clip(MaterialTheme.shapes.medium)
                    .background(MaterialTheme.colorScheme.surfaceContainerHigh).padding(horizontal = AndroMacSpacing.l, vertical = AndroMacSpacing.m),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    group, style = MaterialTheme.typography.displaySmall.copy(fontFeatureSettings = "tnum"), maxLines = 1,
                )
            }
        }
    }
}
