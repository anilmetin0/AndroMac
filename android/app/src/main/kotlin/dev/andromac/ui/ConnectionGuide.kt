// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui

import android.content.Context
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.NetworkInfo
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.NavRow
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.StepRow
import dev.andromac.ui.theme.AndroMacSpacing

/**
 * The connection guide, on the main screen while unpaired and as the last step of the setup
 * flow. Every step shows its LIVE state: which step is stuck, rather than "cannot connect".
 */
data class GuideState(
    val macSeen: Boolean,
    val macText: String,
    val wifiOk: Boolean,
    val wifiText: String,
    val ready: Boolean,
    val readyText: String,
)

fun Context.guideState(): GuideState {
    val macSeen = Link.macSeenOnNetwork
    val ip = NetworkInfo.localIpv4()
    val ready = macSeen && ip != null
    return GuideState(
        macSeen = macSeen,
        macText = getString(if (macSeen) R.string.onboarding_step1_found else R.string.onboarding_step1_missing),
        wifiOk = ip != null,
        wifiText = if (ip != null) getString(R.string.onboarding_step2_ok, ip) else getString(R.string.onboarding_step2_none),
        ready = false,
        readyText = getString(if (ready) R.string.onboarding_step3_ready else R.string.onboarding_step3_waiting),
    )
}

@Composable
fun ConnectionGuide(state: GuideState, onHelp: () -> Unit, showHeader: Boolean = true) {
    Column(verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.s)) {
        if (showHeader) SectionHeader(stringResource(R.string.onboarding_title))
        GroupCard {
            item { StepRow(state.macSeen, stringResource(R.string.onboarding_step1), state.macText) }
            item { StepRow(state.wifiOk, stringResource(R.string.onboarding_step2), state.wifiText) }
            item { StepRow(state.ready, stringResource(R.string.onboarding_step3), state.readyText) }
            item { NavRow(stringResource(R.string.onboarding_help), icon = R.drawable.ic_help, onClick = onHelp) }
        }
    }
}
