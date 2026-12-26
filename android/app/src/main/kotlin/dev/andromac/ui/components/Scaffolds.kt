// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

@file:OptIn(ExperimentalMaterial3Api::class)

package dev.andromac.ui.components

import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.calculateEndPadding
import androidx.compose.foundation.layout.calculateStartPadding
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LargeFlexibleTopAppBar
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.andromac.R
import dev.andromac.ui.theme.AndroMacSpacing

/**
 * The shell of every screen: a Material top bar, large and folding away on a page with a way back,
 * and a lazy list with 16 dp side margins. [content] adds the items.
 */
@Composable
fun AndroMacScaffold(
    title: String,
    onBack: (() -> Unit)?,
    modifier: Modifier = Modifier,
    actions: @Composable RowScope.() -> Unit = {},
    spacing: Dp = AndroMacSpacing.s,
    state: LazyListState = rememberLazyListState(),
    /** Stands where [title] would, which is then only read aloud. */
    logo: (@Composable (Modifier) -> Unit)? = null,
    content: LazyListScope.() -> Unit,
) {
    val stacked = compactTextLayout()
    val large = onBack != null && !stacked
    val scroll = if (large) TopAppBarDefaults.exitUntilCollapsedScrollBehavior() else null
    Scaffold(
        modifier = if (scroll != null) modifier.nestedScroll(scroll.nestedScrollConnection) else modifier,
        contentWindowInsets = WindowInsets.safeDrawing,
        containerColor = MaterialTheme.colorScheme.surface,
        topBar = {
            val name = @Composable { if (logo != null) logo(Modifier.semantics { heading() }) else if (!stacked) Text(title, Modifier.semantics { heading() }) }
            val back = @Composable {
                if (onBack != null) IconButton(onClick = onBack) {
                    Icon(painterResource(R.drawable.ic_back), stringResource(R.string.back))
                }
            }
            if (large) LargeFlexibleTopAppBar(title = name, navigationIcon = back, actions = actions, scrollBehavior = scroll)
            else TopAppBar(title = name, navigationIcon = back, actions = actions)
        },
    ) { inner ->
        // The list runs on under the navigation bar; only its last row stops above it.
        val direction = LocalLayoutDirection.current
        val room = LocalTabBarRoom.current
        val edges = PaddingValues(start = inner.calculateStartPadding(direction) + room.calculateStartPadding(direction), end = inner.calculateEndPadding(direction), top = inner.calculateTopPadding())
        Box(Modifier.padding(edges).consumeWindowInsets(inner).fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
            LazyColumn(
                modifier = Modifier.widthIn(max = 640.dp).fillMaxWidth(),
                state = state,
                contentPadding = PaddingValues(
                    start = AndroMacSpacing.screen,
                    end = AndroMacSpacing.screen,
                    top = AndroMacSpacing.s,
                    bottom = inner.calculateBottomPadding() + room.calculateBottomPadding() + AndroMacSpacing.xl,
                ),
                verticalArrangement = Arrangement.spacedBy(spacing),
            ) {
                if (stacked && logo == null) item(key = "screen-title", contentType = "heading") {
                    // Lists of joined rows sit closer together than a title may to them.
                    Text(title, Modifier.padding(bottom = (AndroMacSpacing.s - spacing).coerceAtLeast(0.dp)).semantics { heading() }, style = MaterialTheme.typography.headlineSmall)
                }
                content()
            }
        }
    }
}

@Composable
internal fun compactTextLayout(): Boolean =
    with(LocalDensity.current) { LocalWindowInfo.current.containerSize.width.toDp() < 360.dp || fontScale >= 1.3f }

/** The logo with the name, as on the website. */
@Composable
fun Logo(modifier: Modifier = Modifier, height: Dp = 26.dp) =
    Image(painterResource(R.drawable.logo), stringResource(R.string.app_name), modifier.height(height))
