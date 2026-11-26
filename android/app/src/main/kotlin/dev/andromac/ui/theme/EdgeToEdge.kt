package dev.andromac.ui.theme

import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.Composable

/** Every screen's entry: edge-to-edge bars and the AndroMac theme around [content]. */
fun ComponentActivity.setAndroMacContent(content: @Composable () -> Unit) {
    enableEdgeToEdge()
    setContent { AndroMacTheme(content) }
}
