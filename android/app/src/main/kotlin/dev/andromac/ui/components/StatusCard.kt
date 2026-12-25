// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

@file:OptIn(ExperimentalMaterial3ExpressiveApi::class)

package dev.andromac.ui.components

import androidx.annotation.DrawableRes
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.Icon
import androidx.compose.material3.LoadingIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import dev.andromac.R
import dev.andromac.ui.theme.AndroMacSize
import dev.andromac.ui.theme.AndroMacSpacing

/**
 * What the connection card shows. [dot] is the state colour; [detail] a second line (the Mac's
 * name, or the code to compare). The button is optional: only what there is to do is shown.
 * A card that opens something ends in a chevron.
 */
data class CardState(
    val title: String,
    val status: String,
    val dot: Color,
    val detail: String? = null,
    val primaryLabel: String? = null,
    val connected: Boolean = false,
    /** Looking for the Mac or signing in: the dot becomes a moving indicator. */
    val busy: Boolean = false,
)

/** A button on the card, for what can be done while connected. [main] is the one to reach for, the rest stay quiet. */
class CardButton(val label: String, @param:DrawableRes val icon: Int, val main: Boolean = false, val onClick: () -> Unit)

@Composable
fun ConnectionCard(
    state: CardState,
    onPrimary: () -> Unit,
    modifier: Modifier = Modifier,
    buttons: List<CardButton> = emptyList(),
    onClick: (() -> Unit)? = null,
) {
    val colors = MaterialTheme.colorScheme
    // Read while drawing: the card is not composed again for every frame of the colour.
    val dot = animateColorAsState(state.dot, MaterialTheme.motionScheme.defaultEffectsSpec(), label = "dot")
    val body: @Composable () -> Unit = {
        Column(
            Modifier.animateContentSize(MaterialTheme.motionScheme.defaultSpatialSpec()).padding(
                start = AndroMacSpacing.inCard, end = AndroMacSpacing.inCard, top = AndroMacSpacing.inCard,
                // A button's touch area reaches 4 dp past its edge, which already belongs to the margin.
                bottom = if (buttons.isEmpty() && state.primaryLabel == null) AndroMacSpacing.inCard else AndroMacSpacing.m,
            ),
            verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.s),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.m)) {
                Box(
                    Modifier.size(AndroMacSize.cardIcon).clip(MaterialTheme.shapes.medium).background(colors.surfaceContainerLowest),
                    contentAlignment = Alignment.Center,
                ) { DeviceMark(state.connected, colors.primary) }
                Column(Modifier.weight(1f)) {
                    Text(state.title, style = MaterialTheme.typography.titleLarge, color = colors.onSecondaryContainer)
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.xs)) {
                        // The dot is colour only; the text beside it says the same to TalkBack.
                        if (state.busy) LoadingIndicator(Modifier.size(20.dp).clearAndSetSemantics {}, color = colors.primary)
                        else Box(Modifier.size(AndroMacSpacing.s).drawBehind { drawCircle(dot.value) })
                        Text(state.status, style = MaterialTheme.typography.bodyMedium, color = colors.onSecondaryContainer)
                    }
                    state.detail?.let {
                        Text(it, style = MaterialTheme.typography.bodyMedium, color = colors.onSecondaryContainer.copy(alpha = 0.8f))
                    }
                }
                if (onClick != null && !compactTextLayout()) Icon(painterResource(R.drawable.ic_chevron), null, tint = colors.onSecondaryContainer)
            }
            // A full-width action under the status, only while there is something to do.
            state.primaryLabel?.let {
                Button(onClick = onPrimary, shapes = ButtonDefaults.shapes(), modifier = Modifier.fillMaxWidth()) { Text(it) }
            }
            if (buttons.isNotEmpty()) FlowRow(
                maxItemsInEachRow = if (compactTextLayout()) 1 else 2,
                horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.s),
            ) {
                for (button in buttons) Button(
                    onClick = button.onClick,
                    shapes = ButtonDefaults.shapes(),
                    modifier = Modifier.weight(1f),
                    colors = if (button.main) ButtonDefaults.buttonColors()
                    else ButtonDefaults.buttonColors(colors.onSecondaryContainer.copy(alpha = 0.12f), colors.onSecondaryContainer),
                    contentPadding = PaddingValues(horizontal = AndroMacSpacing.s),
                ) {
                    Icon(painterResource(button.icon), null, Modifier.size(ButtonDefaults.IconSize))
                    Spacer(Modifier.width(ButtonDefaults.IconSpacing))
                    Text(button.label, textAlign = TextAlign.Center)
                }
            }
        }
    }
    if (onClick != null) {
        Surface(onClick = onClick, color = colors.secondaryContainer, shape = MaterialTheme.shapes.extraLarge,
            modifier = modifier.fillMaxWidth().semantics { role = Role.Button }, content = body)
    } else {
        Surface(color = colors.secondaryContainer, shape = MaterialTheme.shapes.extraLarge, modifier = modifier.fillMaxWidth(), content = body)
    }
}
