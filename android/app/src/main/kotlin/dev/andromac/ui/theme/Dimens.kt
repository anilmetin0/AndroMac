package dev.andromac.ui.theme

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.unit.dp

/** One spacing scale for every screen: 4, 8, 12, 16, 24 dp. */
object AndroMacSpacing {
    val xs = 4.dp
    val s = 8.dp
    val m = 12.dp
    val l = 16.dp
    val xl = 24.dp

    /** Left and right edge of every screen, and the gap between its cards. */
    val screen = l
    /** Horizontal padding of text that sits inside a card, as list rows have it. */
    val inCard = l
}

object AndroMacShapes {
    val box = RoundedCornerShape(12.dp)
    val tileOff = 16.dp
    val cardRadius = 24.dp
    val card = RoundedCornerShape(cardRadius)
    private val seam = 4.dp

    fun listRow(first: Boolean, last: Boolean) = RoundedCornerShape(
        topStart = if (first) cardRadius else seam,
        topEnd = if (first) cardRadius else seam,
        bottomStart = if (last) cardRadius else seam,
        bottomEnd = if (last) cardRadius else seam,
    )
}

object AndroMacSize {
    val icon = 24.dp
    val rowIcon = 40.dp
    val cardIcon = 48.dp
    val bottomAction = 56.dp
    val toggleTile = 72.dp
}
