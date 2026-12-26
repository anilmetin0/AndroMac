package dev.andromac.ui.components

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.res.colorResource
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.util.lerp
import dev.andromac.R
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * The logo with the name, as on the website. Touched, it closes and opens again from where it stands, as it does there
 * under the pointer. Only for the eye, so a screen reader is not told of a button.
 */
@Composable
fun Logo(modifier: Modifier = Modifier, height: Dp = 26.dp) {
    var playing by remember { mutableStateOf(false) }
    val seconds = remember { Animatable(0f) }
    val scope = rememberCoroutineScope()
    Box(modifier.height(height).pointerInput(Unit) {
        detectTapGestures {
            if (playing) return@detectTapGestures
            playing = true
            scope.launch {
                try {
                    seconds.snapTo(0f)
                    seconds.animateTo(LENGTH, tween((LENGTH * 1000).toInt(), easing = LinearEasing))
                } finally {
                    playing = false
                }
            }
        }
    }) {
        Image(painterResource(R.drawable.logo), stringResource(R.string.app_name), Modifier.height(height).drawWithContent {
            // While it plays, the picture keeps only the name.
            clipRect(left = if (playing) size.width * NAME_FROM / WIDTH else 0f) { this@drawWithContent.drawContent() }
        })
        if (playing) {
            val ink = colorResource(R.color.am_logo)
            val mark = remember { Mark() }
            Canvas(Modifier.matchParentSize().graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }) {
                val unit = size.width / WIDTH
                withTransform({ scale(unit, unit, Offset.Zero); translate(0f, 2f) }) { draw(mark, seconds.value, ink) }
            }
        }
    }
}

/** The shapes of docs/images/wordmark-dark.svg, with the lid and the base whole. */
private class Mark {
    private fun path(data: String, type: PathFillType = PathFillType.NonZero) =
        PathParser().parsePathString(data).toPath().apply { fillType = type }
    val lid = path(LID, PathFillType.EvenOdd)
    val pane = path(PANE)
    val cut = path(CUT)
    val ends = path(ENDS)
    val body = path(BODY, PathFillType.EvenOdd)
    val screen = path(SCREEN)
}

private fun DrawScope.draw(mark: Mark, t: Float, ink: Color) {
    val back = t - BACK
    // Down eased, up on Apple's spring with a slight bounce.
    val lid = if (back < 0) 1 - smooth((t - .4f) / 1f) else bounce(.8f, 1f, back)
    val phone = if (back < 0) 1 - smooth(t / .55f) else bounce(.8f, .6f, back - .55f)
    val room = if (back < 0) 1 - smooth((t - .15f) / .6f) else smooth((back - .18f) / .82f)
    val level = if (back < 0) 1f else smooth((back - .66f) / 1.1f)

    val end = lerp(64f, 49.5f, room)
    val round = CornerRadius(lerp(2.5f, 1.7f, room))
    drawPath(Path().apply {
        addRoundRect(RoundRect(Rect(0f, 41f, end, 46f), CornerRadius(2.5f), round, round, CornerRadius(2.5f)))
    }, ink)
    turned(mark, lid, ink)

    if (phone <= 0f) return
    translate(PHONE_WIDE * (1 - phone)) { drawPath(mark.ends, Color.Black, blendMode = BlendMode.Clear) }
    scale(phone, phone, Offset(60.1f, 46f)) {
        drawPath(mark.cut, Color.Black, blendMode = BlendMode.Clear)
        drawPath(mark.screen, Color(0xFF5FE8A0), alpha = .28f)
        clipRect(50f, 44f - 24.3f * level, 70f, 46f) { drawPath(mark.screen, GREEN) }
        drawPath(mark.body, ink)
    }
}

/** The lid at [open], 0 shut and 1 upright: a screen that turns on its lower edge, seen in perspective. */
private fun DrawScope.turned(mark: Mark, open: Float, ink: Color) {
    val angle = open * PI.toFloat() / 2
    val near = 243f / (243f - 38f * cos(angle))
    val shut = (1 - sin(angle).coerceAtMost(1f)).pow(4)     // nearly shut, its front edge is all there is to see
    val bottom = 38f + 2.1f * shut
    val top = minOf(38f - 38f * sin(angle) * near + 2.1f * shut, bottom - 2.5f)
    val wide = 27f * near
    val low = lerp(27f, wide, shut)
    val turn = android.graphics.Matrix().apply {
        setPolyToPoly(floatArrayOf(5f, 0f, 59f, 0f, 59f, 38f, 5f, 38f), 0,
            floatArrayOf(32 - wide, top, 32 + wide, top, 32 + low, bottom, 32 - low, bottom), 0, 4)
    }
    val canvas = drawContext.canvas.nativeCanvas
    canvas.save()
    canvas.concat(turn)
    drawPath(mark.pane, ink, alpha = lerp(.12f, 1f, shut))
    drawPath(mark.lid, ink)
    canvas.restore()
}

private fun smooth(t: Float) = t.coerceIn(0f, 1f).let { it * it * (3 - 2 * it) }

/** Apple's spring from 0 to 1, [t] seconds after it was let go. */
private fun bounce(damping: Float, response: Float, t: Float): Float {
    if (t <= 0) return 0f
    val speed = 2 * PI.toFloat() / response
    val swing = speed * sqrt(1 - damping * damping)
    return 1 - exp(-damping * speed * t) * (cos(swing * t) + damping * speed / swing * sin(swing * t))
}

private const val LENGTH = 3.4f
private const val BACK = 1.6f
private const val WIDTH = 296f
private const val NAME_FROM = 76f
private const val PHONE_WIDE = 10.6f
private val GREEN = Brush.verticalGradient(listOf(Color(0xFF5FE8A0), Color(0xFF34D07F)), 14.4f, 46f)

private const val LID =
    "M46.77,0 C50.29,0 52.19,0 53.95,0.6 C56.03,1.31 57.69,2.97 58.4,5.05 C59,6.81 59,8.71 59,12.23 L59,25.77 " +
        "C59,29.29 59,31.19 58.4,32.95 C57.69,35.03 56.03,36.69 53.95,37.4 C52.19,38 50.29,38 46.77,38 L17.23,38 " +
        "C13.71,38 11.81,38 10.05,37.4 C7.97,36.69 6.31,35.03 5.6,32.95 C5,31.19 5,29.29 5,25.77 L5,12.23 C5,8.71 " +
        "5,6.81 5.6,5.05 C6.31,2.97 7.97,1.31 10.05,0.6 C11.81,0 13.71,0 17.23,0 Z M49.41,5 C50.73,5 51.45,5 " +
        "52.11,5.22 C52.89,5.49 53.51,6.11 53.77,6.89 C54,7.55 54,8.27 54,9.59 L54,28.41 C54,29.73 54,30.45 " +
        "53.77,31.11 C53.51,31.89 52.89,32.51 52.11,32.77 C51.45,33 50.73,33 49.41,33 L14.59,33 C13.27,33 " +
        "12.55,33 11.89,32.77 C11.11,32.51 10.49,31.89 10.22,31.11 C10,30.45 10,29.73 10,28.41 L10,9.59 C10,8.27 " +
        "10,7.55 10.22,6.89 C10.49,6.11 11.11,5.49 11.89,5.22 C12.55,5 13.27,5 14.59,5 Z"
private const val PANE =
    "M49.41,5 C50.73,5 51.45,5 52.11,5.22 C52.89,5.49 53.51,6.11 53.77,6.89 C54,7.55 54,8.27 54,9.59 " +
        "L54,28.41 C54,29.73 54,30.45 53.77,31.11 C53.51,31.89 52.89,32.51 52.11,32.77 C51.45,33 50.73,33 " +
        "49.41,33 L14.59,33 C13.27,33 12.55,33 11.89,32.77 C11.11,32.51 10.49,31.89 10.22,31.11 C10,30.45 " +
        "10,29.73 10,28.41 L10,9.59 C10,8.27 10,7.55 10.22,6.89 C10.49,6.11 11.11,5.49 11.89,5.22 C12.55,5 " +
        "13.27,5 14.59,5 Z"
private const val CUT =
    "M60.1,13.033 H59 C59,14.087 58.354,14.752 57.300,14.752 C56.118,14.789 55.097,14.897 54.184,15.208 " +
        "C52.833,15.668 50.857,16.825 49.975,19.419 C49.53,20.723 49.5,22.249 49.5,24.153 V60 H200 V-200 H60.1 Z"
private const val ENDS =
    "M49.5,36.3 C49.5,37.354 48.854,38 47.8,38 V40.5 H80 V36.3 Z"
private const val BODY =
    "M58.92,17.733 H61.28 C63.128,17.733 64.124,17.733 65.048,18.048 C66.142,18.420 67.013,19.291 " +
        "67.385,20.385 C67.7,21.309 67.7,22.305 67.7,24.153 V39.580 C67.7,41.428 67.7,42.424 67.385,43.348 " +
        "C67.013,44.442 66.142,45.313 65.048,45.685 C64.124,46.000 63.128,46.000 61.28,46.000 H58.92 " +
        "C57.072,46.000 56.076,46.000 55.152,45.685 C54.058,45.313 53.187,44.442 52.815,43.348 C52.5,42.424 " +
        "52.5,41.428 52.5,39.580 V24.153 C52.5,22.305 52.5,21.309 52.815,20.385 C53.187,19.291 54.058,18.420 " +
        "55.152,18.048 C56.076,17.733 57.072,17.733 58.92,17.733 Z M58.920,19.733 C57.648,19.733 56.962,19.733 " +
        "56.326,19.950 C55.573,20.206 54.973,20.806 54.717,21.559 C54.500,22.195 54.500,22.881 54.500,24.153 " +
        "L54.500,39.580 C54.500,40.852 54.500,41.538 54.717,42.174 C54.973,42.927 55.573,43.527 56.326,43.783 " +
        "C56.962,44.000 57.648,44.000 58.920,44.000 L61.280,44.000 C62.552,44.000 63.238,44.000 63.874,43.783 " +
        "C64.627,43.527 65.227,42.927 65.483,42.174 C65.700,41.538 65.700,40.852 65.700,39.580 L65.700,24.153 " +
        "C65.700,22.881 65.700,22.195 65.483,21.559 C65.227,20.806 64.627,20.206 63.874,19.950 C63.238,19.733 " +
        "62.552,19.733 61.280,19.733 L58.920,19.733 Z"
private const val SCREEN =
    "M58.920,19.733 L61.280,19.733 C62.552,19.733 63.238,19.733 63.874,19.950 C64.627,20.206 65.227,20.806 " +
        "65.483,21.559 C65.700,22.195 65.700,22.881 65.700,24.153 L65.700,39.580 C65.700,40.852 65.700,41.538 " +
        "65.483,42.174 C65.227,42.927 64.627,43.527 63.874,43.783 C63.238,44.000 62.552,44.000 61.280,44.000 " +
        "L58.920,44.000 C57.648,44.000 56.962,44.000 56.326,43.783 C55.573,43.527 54.973,42.927 54.717,42.174 " +
        "C54.500,41.538 54.500,40.852 54.500,39.580 L54.500,24.153 C54.500,22.881 54.500,22.195 54.717,21.559 " +
        "C54.973,20.806 55.573,20.206 56.326,19.950 C56.962,19.733 57.648,19.733 58.920,19.733 Z"
