package org.alerteqaa.maqraa

import android.app.UiModeManager
import android.graphics.BlurMaskFilter
import android.os.Build
import android.provider.Settings
import androidx.compose.animation.Crossfade
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.indication
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.material3.pulltorefresh.rememberPullToRefreshState
import androidx.compose.material3.ripple
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.layout.AlignmentLine
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.isTraversalGroup
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.traversalIndex
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

// ───── «سماءٌ وصفحة»: a home screen is a sky that says what is now, with one button, and a white page that rises over it ─────
private fun pick(day: Long, night: Long) = Color(if (Shade.night) night else day)
val SkyPaper get() = pick(0xFFFFFFFF, 0xFF1A1440); val SkyGround get() = pick(0xFFF6F3FE, 0xFF140F2E); val SkyTint get() = pick(0xFFF3EFFD, 0xFF2A2259); val SkyTint2 get() = pick(0xFFE2DAF8, 0xFF3D3373)
/** [Lit]: a stroke that has been reached; [Settled]: what is done, and [OnSettled] the tick on it; [Cast]: the shadow of what is touched. */
val Lit get() = pick(0xFF78C45C, 0xFF86CE68); val Settled get() = pick(0xFF5FAA43, 0xFF97D77B); val OnSettled get() = pick(0xFFFFFFFF, 0xFF140F2E); val Cast get() = pick(0xFF4A3E97, 0xFF040212)
val EASE = CubicBezierEasing(.2f, .8f, .2f, 1f)

/** The sky by the hour of the phone's own clock, always within the violet family. The dark look has the night sky, whatever the hour. */
object Sky {
    /** Tests choose the hour, and turn the page themselves: of the home, and of the screens within ([list] is always that of the screen he is at). */ var only = -1; var roll: Roll? = null; var list: androidx.compose.foundation.lazy.LazyListState? = null
    /** How much of the screen the low sky of [list] takes. */ var peak = 0f
    /** What rises when the app opens rises once, not at every return to the tab. */ var risen = false
    /** 0 dawn, 1 day, 2 dusk (and the evening with it). */ fun at(minute: Int) = if (minute in 270 until 420) 0 else if (minute in 420 until 990) 1 else 2
    val now: Int get() = if (Shade.night) 3 else if (only >= 0) only else java.time.LocalTime.now().let { at(it.hour * 60 + it.minute) }
    private val OFF = floatArrayOf(0f, .36f, .47f, .64f, .77f, .88f, 1f)
    private val STOPS = listOf(longArrayOf(0xFF3D3285, 0xFF5647AC, 0xFF6A5BBD, 0xFFA092EA, 0xFFD2C9F8, 0xFFE6DEFD, 0xFFFBF9FF), longArrayOf(0xFF4F41A5, 0xFF5A4BB6, 0xFF6E60C4, 0xFFA497EA, 0xFFCCC3F6, 0xFFDCD4FB, 0xFFF2EEFE), longArrayOf(0xFF35296F, 0xFF4A3E97, 0xFF5D51AA, 0xFF9285DD, 0xFFC1B7F0, 0xFFD3CAF8, 0xFFEBE6FD), longArrayOf(0xFF0E0A22, 0xFF1A1440, 0xFF1F1849, 0xFF2C2362, 0xFF3D327F, 0xFF43388A, 0xFF5648A4))
    fun brush(hour: Int, height: Float): Brush { val l = STOPS[hour]; return Brush.verticalGradient(*Array(7) { OFF[it] to Color(l[it]) }, startY = 0f, endY = height) }
    private val DISC = floatArrayOf(.97f, .96f, .94f, .16f); private val DEEP = floatArrayOf(.83f, .83f, .81f, .14f)
    fun disc(hour: Int, y: Float, r: Float) = Brush.verticalGradient(0f to Color.White.copy(alpha = DISC[hour]), .55f to Color.White.copy(alpha = DEEP[hour]), 1f to Color.White.copy(alpha = 0f), startY = y - r, endY = y + r)
    fun halo(hour: Int, i: Int) = if (hour == 3) floatArrayOf(.045f, .035f, .03f)[i] else floatArrayOf(.08f, .06f, .05f)[i]
}
/** One curve is at once the sky's edge and the sheet's shoulders: [d] deep at the sides, its peak in the middle. */
fun seam(w: Float, d: Float, h: Float) = Path().apply { moveTo(0f, d); cubicTo(.03f * w, .42f * d, .20f * w, 0f, .5f * w, 0f); cubicTo(.80f * w, 0f, .97f * w, .42f * d, w, d); lineTo(w, h); lineTo(0f, h); close() }

// ───── Words of the drawing's own sizes ─────
/** The whole height of every line is kept: the app's other styles trim the first and the last, and here each is measured. */
fun face(size: Float, line: Float, w: FontWeight = FontWeight.Normal): TextStyle { val z = if (Ease.on) 1.15f else 1f; return TextStyle(fontFamily = Plex, fontSize = (size * z).sp, lineHeight = (line * z).sp, fontWeight = w, textDirection = TextDirection.Rtl, lineHeightStyle = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None)) }
/** How much larger than drawn the words are now, by the phone's setting and the app's own. */
@Composable fun rememberBig() = LocalDensity.current.fontScale * if (Ease.on) 1.15f else 1f
/** Words in a seat that does not grow with them: they follow the phone's text only up to [most] of the drawn size. */
@Composable fun held(size: Float, line: Float, w: FontWeight, most: Float = 1f): TextStyle { val z = min(1f, most / rememberBig()); return face(size * z, line * z, w) }
/** Each line takes the height the drawing gives it, and no more: this alphabet asks for one and a half times its size, and a sign borrowed from another font for more still, which would push all that is under it. The letters stand where they are drawn, by their own baseline, and nothing of them is cut. */
fun Modifier.snug(style: TextStyle) = layout { m, c -> val p = m.measure(c); val l = style.lineHeight.toPx(); val h = min(p.height, (max(1, (p.height / l).toInt()) * l).roundToInt()); val b = p[FirstBaseline]; val y = if (b == AlignmentLine.Unspecified) (h - p.height) / 2 else (l / 2 + BASE * style.fontSize.toPx()).roundToInt() - b; layout(p.width, h) { p.place(0, y) } }
/** How far under the middle of its line the letters of [Plex] stand, for a size of one: 1.085 above the baseline and .415 under it. */
private const val BASE = .335f
/** One line that is neither broken nor cut: it grows smaller instead. */
@Composable fun OneLine(t: String, style: TextStyle, color: Color, room: Dp, modifier: Modifier = Modifier) {
    val tm = rememberTextMeasurer(); val px = with(LocalDensity.current) { room.toPx() }; val z = remember(tm, t, style, px) { val w = tm.measure(t, style, softWrap = false, maxLines = 1).size.width; if (w > px) max(.5f, px / w) else 1f }; val y = if (z < 1f) style.copy(fontSize = style.fontSize * z, lineHeight = style.lineHeight * z) else style
    Text(t, modifier.snug(y), color, style = y, softWrap = false, maxLines = 1, overflow = TextOverflow.Visible)
}
/** Animations turned off in the phone's settings: nothing moves by itself. */
@Composable fun rememberStill(): Boolean { val c = LocalContext.current; return remember { Settings.Global.getFloat(c.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f } }
/** The phone asks for words of high contrast: those on green turn dark. */
@Composable private fun rememberStrong(): Boolean { val c = LocalContext.current; return remember { runCatching { Settings.Secure.getInt(c.contentResolver, "high_text_contrast_enabled", 0) == 1 }.getOrDefault(false) || (Build.VERSION.SDK_INT >= 34 && runCatching { c.getSystemService(UiModeManager::class.java).contrast >= .5f }.getOrDefault(false)) } }

// ───── What the sky says ─────
/** What stands in the middle of the arc: a number between two small words, or one word alone. */
data class Mid(val top: String, val n: String, val unit: String = "", val word: Boolean = false)
/** [lines]: the line under the sentence, the fullest first; the first that has room is shown. [about]: the scene, for who cannot see it. [title]: the sentence in the bar, once the sky has gone. */
class SkySay(val t: String, val lines: List<String> = emptyList(), val mid: Mid? = null, val about: String = "", val title: String = t, val host: Boolean? = true, val guest: Boolean? = true, val voice: Voice = Voice.Rest)
/** The one button. [ring]: the meeting is open now, and it calls. */
class SkyAct(val t: String, val icon: String, val ring: Boolean = false, val act: () -> Unit)
class SkyLink(val t: String, val icon: String, val act: () -> Unit)
/** How far a home has rolled, and where on the way its button leaves the eye and its bar takes the paper (in pixels). */
class Roll(val s: ScrollState) { var button by mutableFloatStateOf(Float.MAX_VALUE); var paper by mutableFloatStateOf(Float.MAX_VALUE); /** The app has just been opened: what is born in the sky is born now, and not at every return to the tab. */ var fresh = false }
@Composable fun rememberRoll(): Roll { val s = rememberScrollState(); return remember(s) { Roll(s).also { Sky.roll = it } } }
/** How far down the window the eye sees before the dock, in pixels: words of the Quran wait until they are above it. */
val LocalEdge = compositionLocalOf { Float.MAX_VALUE }

/** Every measure of the sky, in points, from the window ([w], [h]), the status bar [t], the size of the words [big] and the height they took [words]. [art]: the end of a game, whose light stands a little lower and has no greeting over it. */
class SkyPlan(val w: Float, val h: Float, val t: Float, val big: Float, words: Float, val ring: Boolean, val art: Boolean = false) {
    val pad = w >= 600 && h >= 480; val small = !pad && h < 700; /** A phone on its side. */ val flat = !pad && h < 480; /** No scene: words and the button only. */ val bare = flat || big > 1.5f
    val bar = t + if (pad) 8f else 2f; val barH = if (small) 44f else 46f; val side = if (pad) 32f else if (small) 16f else 18f
    val say = t + if (art) (if (small) 24f else 38f) else if (pad) 68f else if (small) 51f else 50f
    private val drawn = if (ring) (if (pad) 52f else if (small) 34f else 42f) else if (pad) 81f else if (small) 56f else 67f
    private val more = if (words == 0f) 0f else max(0f, words - drawn)
    val sy = if (art) say + drawn + more + 9 else t + more + if (pad) 160f else if (small) 109f else 122f
    val sw = max(230f, if (art) min(if (pad) 440f else min(w - 46, 344f), (.557f * h - sy - 75) / .66f) else (if (pad) min(440f, (.58f * h - t - 234) / .66f) else if (small) min(min(w - 46, 384f), (.55f * h - t - 148) / .66f) else max(250f, min(min(w - 46, 384f), (.53f * h - t - 167) / .66f))) - more / .66f)
    /** The manager's ring: its middle, its radius, the light inside it, and the three numbers under it. */
    val ringY = t + more + if (pad) 262f else if (small) 168f else 204f; val ringR = if (pad) 130f else if (small) 74f else 99f; val ringIn = if (pad) 110f else if (small) 62f else 84f
    val three = if (bare) say + words + 10 else t + more + if (pad) 418f else if (small) 248f else 312f
    val k = if (ring) ringIn / 268 else sw / 1100; val cy = if (ring) ringY else sy + 418 * k
    /** The peak of the sheet. */
    val s = if (flat) max(150f, t + 126) else if (bare) say + words + (if (ring) 62 * big else 0f) + 55 else if (ring) t + more + (if (pad) 520f else if (small) 325f else 398f) + max(0f, big - 1) * 46 else sy + 726 * k + (if (art) 46 else if (pad) 45 else if (small) 10 else 16) + 29
    val d = if (flat) 24f else if (!pad && (w <= 360 || h < 700)) .10f * w else if (w <= 430) .108f * w else if (w >= 1000) 64f else min(64f, 46.4f + (w - 430) * .045f)
    /** The height its light is spread over: with no scene the words still stand on its deep part. */
    val light = if (bare) max(s + d, (say + words + 8) / .45f) else s + d
    /** What is free over the sentence, up to the greeting, and under its line, down to the strokes of the arc or the ring. */
    private val over = max(8f, say - 2 - (bar + barH / 2 + 10 * min(big, 1.3f))); private val below = if (bare) 40f else max(6f, (if (ring) ringY - ringR - 8 else sy + 20 * k) - (say + (if (words == 0f) drawn else words) - 4))
    /** The words of the sky climb slower than the scene, which climbs at half the page's way: so much slower, that they are gone just before they would touch the greeting and the arc would touch them. When nothing may move by itself they go with the page, and are gone all the sooner. */
    fun climb(still: Boolean) = if (still) 1f else .5f * over / (over + below)
    /** How far the page has rolled when they are gone. */ fun fade(still: Boolean) = if (still) over else min(90f, 2 * (over + below))
}
private class SkyLay(val style: TextStyle, val sub: String, val tall: Float)

/** Takes its height and tells its parent nothing of it: what stands in the sky passes under the sheet. */
private fun Modifier.tall(h: Float) = layout { m, c -> val p = m.measure(Constraints.fixed(c.maxWidth, h.dp.roundToPx())); layout(p.width, 0) { p.place(0, 0) } }
/** Raised over what is above it, and the room it leaves is given back. */
fun Modifier.lift(by: Dp) = layout { m, c -> val p = m.measure(c); val d = by.roundToPx(); layout(p.width, max(0, p.height - d)) { p.place(0, -d) } }

/** The sheet: its shoulders, its slow gradient, and the shadow it casts on the sky, painted once and kept. [half]: from its top to its peak. */
private fun Modifier.sheet(d: Float, half: () -> Float) = drawWithCache {
    val y = half().dp.toPx(); val depth = d.dp.toPx(); val night = Shade.night; val path = seam(size.width, depth, max(depth, size.height - y)).apply { translate(Offset(0f, y)) }; val a = SkyPaper; val b = SkyGround
    val fill = Brush.verticalGradient(0f to a, .35f to a, 1f to b, startY = y, endY = y + 700.dp.toPx())
    val z = 4f; val up = 60.dp.toPx(); val wide = ceil(size.width / z).toInt().coerceAtLeast(1); val high = ceil((up + depth) / z).toInt().coerceAtLeast(1); val image = ImageBitmap(wide, high)
    val shade = seam(wide.toFloat(), depth / z, high * 2f).apply { translate(Offset(0f, (up - (if (night) 12 else 8).dp.toPx()) / z)) }; val pen = Paint().asFrameworkPaint().apply { isAntiAlias = true; color = Cast.copy(alpha = if (night) .5f else .24f).toArgb(); maskFilter = BlurMaskFilter((if (night) 30 else 22).dp.toPx() / z, BlurMaskFilter.Blur.NORMAL) }
    androidx.compose.ui.graphics.Canvas(image).nativeCanvas.drawPath(shade.asAndroidPath(), pen); val at = IntOffset(0, (y - up).roundToInt()); val whole = IntSize(size.width.roundToInt(), (high * z).roundToInt())
    onDrawBehind { drawImage(image, dstOffset = at, dstSize = whole); drawPath(path, fill) }
}
/** The light itself, still behind everything. When the hour turns, one sky passes slowly into the next. */
@Composable fun SkyBack(hour: Int, height: Float, pulled: () -> Float) {
    var was by remember { mutableIntStateOf(hour) }; var now by remember { mutableIntStateOf(hour) }; val a = remember { Animatable(1f) }; val ground = SkyGround
    LaunchedEffect(hour) { if (hour != now) { was = now; now = hour; a.snapTo(0f); a.animateTo(1f, tween(1200)); was = hour } }
    Box(Modifier.fillMaxSize().drawWithCache { val h = height.dp.toPx(); val old = Sky.brush(was, h); val new = Sky.brush(now, h); val whole = Size(size.width, h); onDrawBehind { drawRect(ground); scale(1f, 1 + pulled() / h, Offset.Zero) { if (a.value < 1f) drawRect(old, size = whole); drawRect(new, size = whole, alpha = a.value) } } })
}
/** Three rings of light and the disc within them. */
@Composable private fun Halos(p: SkyPlan, hour: Int, pulled: () -> Float) = Box(Modifier.fillMaxSize().drawWithCache {
    val o = Offset(size.width / 2, p.cy.dp.toPx()); val k = p.k.dp.toPx(); val r = (if (p.ring) 268 else 334) * k; val disc = Sky.disc(hour, o.y, r); val a = FloatArray(3) { Sky.halo(hour, it) }
    onDrawBehind { drawCircle(Color.White, 700 * k, o, a[2]); drawCircle(Color.White, 560 * k, o, a[1]); drawCircle(Color.White, 452 * k, o, a[0]); scale(1 + pulled() / 600.dp.toPx(), o) { drawCircle(disc, r, o) } }
})

/** The button on the seam: the one green thing of the first view. */
@Composable fun SeamBtn(a: SkyAct, modifier: Modifier = Modifier, live: Boolean = true, wide: Boolean = false) {
    val src = remember { MutableInteractionSource() }; val tap = rememberTap(); val go = once(a.act); val night = Shade.night; val ink = if (night || rememberStrong()) Color(0xFF140F2E) else Color.White; val still = rememberStill(); val clock = rememberClock(a.ring && live && !still)
    val fill = if (night) Brush.verticalGradient(0f to Color(0xFFB4EA9C), .3f to Color(0xFF93D877), 1f to Color(0xFF7ECB62)) else GreenFill
    Box(if (wide) modifier.fillMaxWidth() else modifier, Alignment.Center) {
        if (a.ring) Canvas(Modifier.matchParentSize().graphicsLayer { }) { val v = if (still) .58f else (clock.value / 1.8f) % 1f; val g = 12.dp.toPx() * v; drawRoundRect(Color(0xFF78C45C), Offset(-g, -g), Size(size.width + 2 * g, size.height + 2 * g), CornerRadius(size.height / 2 + g), alpha = if (still) .32f else .32f * (1 - v)) }
        Row(Modifier.press(src, .97f).soft(29.dp, if (night) Color(0xFF7ECB62) else Leafy, if (night) .28f else .45f, if (night) 30.dp else 22.dp, if (night) 12.dp else 10.dp).clip(CircleShape).background(fill).drawBehind { drawRoundRect(Color.White.copy(alpha = if (night) .45f else .35f), Offset(size.height * .3f, 1.2.dp.toPx()), Size(max(0f, size.width - size.height * .6f), 1.3.dp.toPx()), CornerRadius(3f)) }
            .clickable(src, ripple(), role = Role.Button) { tap(); go() }.then(if (wide) Modifier.fillMaxWidth() else Modifier.semantics { traversalIndex = -3f }.widthIn(min = 252.dp)).heightIn(min = 58.dp).padding(horizontal = 30.dp, vertical = 14.dp), Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
            if (a.icon.isNotEmpty()) Icon(a.icon, 22.dp, ink, 2.1f); Txt(a.t, face(19f, 28f, FontWeight.Bold), ink, TextAlign.Center, modifier = Modifier.weight(1f, false)) }
    }
}
/** What stands in the arc. When it changes, one passes into the other. It grows but a little with the phone's words: beside it is a hand. */
@Composable private fun BoxScope.Middle(p: SkyPlan, m: Mid) { val ink = if (Shade.night) Color.White else Color(0xFF4A3E97); val room = (p.sw * .44f).dp; val label = if (p.pad) held(18f, 24f, FontWeight.SemiBold, 1.1f) else if (p.small) held(12.5f, 15f, FontWeight.SemiBold, 1.1f) else held(14f, 18f, FontWeight.SemiBold, 1.1f)
    if (m.word) Box(Modifier.align(Alignment.TopCenter).offset(y = (p.sy + 256 * p.k - 40).dp).height(80.dp).width(room), Alignment.Center) { Crossfade(m, animationSpec = tween(250), label = "") { x -> OneLine(x.n, held(if (x.n.length > 4) 38f else 44f, 60f, FontWeight.SemiBold, 1.24f), ink, room) } }
    else Box(Modifier.align(Alignment.TopCenter).offset(y = (p.sy + 122 * p.k).dp).width(room), Alignment.TopCenter) { Crossfade(m, animationSpec = tween(250), label = "") { x -> Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
        if (x.top.isNotEmpty() && p.big <= 1.16f) OneLine(x.top, label, ink, room); val n = (if (x.unit.isEmpty()) 34f else if (':' in x.n) 38f else 50f) * if (p.pad) 1.24f else if (p.small) .72f else 1f // one and two are said in words, and words are smaller than numbers
        OneLine(x.n, held(n, n * 1.08f, FontWeight.SemiBold, 1.24f), ink, room); if (x.unit.isNotEmpty()) OneLine(x.unit, label, ink, room) } } }
}

/**
 * A home screen: the sky with its sentence, its scene and its one button, and over it the page. What is under the finger is all in the page that rolls: the sky only follows it, at half its speed.
 * [say]: null while nothing is known yet. [open]: what touching the sentence does, and [hint] says it; [link]: the same, seen, under the sentence; [more]: the line under it opens a choice (two sheikhs).
 * [ring]: the manager has numbers in his sky, not a scene; [art]: another drawing in the light of the scene; without [bar] no greeting and no bell. [top], [start], [end]: the page; on a wide window the first lies over the two others, side by side.
 */
@OptIn(ExperimentalMaterial3Api::class) @Composable
fun Home(roll: Roll, load: () -> Unit, me: Me, unread: Int, say: SkySay?, act: SkyAct?, open: (() -> Unit)? = null, hint: String = "", link: SkyLink? = null, more: (() -> Unit)? = null, ring: (@Composable BoxScope.(SkyPlan) -> Unit)? = null, art: (@Composable BoxScope.(SkyPlan) -> Unit)? = null, bar: Boolean = true, top: (@Composable () -> Unit)? = null, end: @Composable ColumnScope.() -> Unit = { }, start: @Composable ColumnScope.() -> Unit) = BoxWithConstraints(Modifier.fillMaxSize().semantics { isTraversalGroup = true }) {
    val density = LocalDensity.current; val big = rememberBig(); val w = maxWidth.value; val h = maxHeight.value; val t = WindowInsets.statusBars.asPaddingValues().calculateTopPadding().value; val b = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding().value
    val still = rememberStill(); App.tick; val hour = Sky.now; val s = roll.s; val pad = w >= 600 && h >= 480; val small = !pad && h < 700; val flat = !pad && h < 480; val ease = Ease.on; val tm = rememberTextMeasurer()
    val under = if (pad) face(19f, 28f, FontWeight.Medium) else if (small) face(14.5f, 21f, FontWeight.Medium) else face(16f, 24f, FontWeight.Medium); val quiet = face(if (pad) 15f else 13f, if (pad) 28f else 20f, FontWeight.SemiBold)
    val lay = remember(say?.t, say?.lines, link?.t, more != null, w, h, density, ease, tm) { with(density) {
        val large = if (pad) face(40f, 52f, FontWeight.Bold) else if (small) face(27f, 34f, FontWeight.Bold) else face(32f, 42f, FontWeight.Bold); val less = if (pad) face(32f, 42f, FontWeight.Bold) else if (small) face(23f, 30f, FontWeight.Bold) else face(26f, 34f, FontWeight.Bold)
        val px = (if (flat) w * .5f else w - 48).dp.toPx(); val text = say?.t ?: ""; val l = say?.lines ?: emptyList()
        fun wide(x: String, y: TextStyle) = tm.measure(x, y, softWrap = false, maxLines = 1).size.width
        val style = if (wide(text, large) <= px) large else less; val side = (if (link == null) 0f else wide(link.t, quiet) + 37.dp.toPx()) + if (more == null) 0f else 20.dp.toPx()
        val sub = if (link == null && more == null) l.firstOrNull() ?: "" else l.firstOrNull { wide(it, under) + side <= px } ?: if (link == null) l.lastOrNull() ?: "" else ""
        val a = tm.measure(text, style, constraints = Constraints(maxWidth = px.toInt())).lineCount * style.lineHeight.toPx(); val b0 = if (link == null) 0f else quiet.lineHeight.toPx(); val c = if (sub.isEmpty()) b0 else max(b0, tm.measure(sub, under, constraints = Constraints(maxWidth = max(1f, px - side).toInt())).lineCount * under.lineHeight.toPx())
        SkyLay(style, sub, if (say == null) 0f else (a + c) / density.density + if (c > 0f) 1 else 0) } }
    val p = remember(w, h, t, big, lay.tall, ring != null, art != null) { SkyPlan(w, h, t, big, lay.tall, ring != null, art != null) }; val climb = p.climb(still); val fade = p.fade(still)
    var turning by remember { mutableStateOf(false) }; LaunchedEffect(turning) { if (turning) { delay(900); turning = false } }; val pull = rememberPullToRefreshState(); val pulled = { pull.distanceFraction.coerceIn(0f, 2f) * 80 * density.density }
    val first = remember { (!Sky.risen && !still).also { roll.fresh = it } }; val rise = remember { Animatable(if (first) 0f else 1f) }; val up = remember { Animatable(if (first) 0f else 1f) }; val pop = remember { Animatable(if (first) .94f else 1f) }; val opening = remember { if (first) Opening(300) else null }
    LaunchedEffect(Unit) { Sky.risen = true; if (first) { launch { rise.animateTo(1f, tween(460, easing = EASE)) }; launch { delay(90); up.animateTo(1f, tween(520, easing = EASE)) }; delay(240); pop.animateTo(1f, spring(.7f, 420f)) } }
    val one = density.density; SideEffect { roll.button = (p.s + 29 - t - 48) * one; roll.paper = (p.s - t - 60) * one }
    val gone by remember(roll, one) { derivedStateOf { roll.s.value > 200 * one } }; val silent by remember(roll, one, fade) { derivedStateOf { roll.s.value >= fade * one } }; val solid by remember(roll, one) { derivedStateOf { roll.s.value > roll.paper + 12 * one } }
    val away by remember(roll) { derivedStateOf { roll.s.value > roll.button } }; val half = remember { mutableFloatStateOf(29f) }; val playing = LocalFoot.current > 150.dp; val alone = LocalFoot.current < 100.dp; val edge = (h - b - 90 - if (playing) 66 else 0) * one
    PullToRefreshBox(turning, { turning = true; load() }, Modifier.fillMaxSize(), pull, indicator = { }) {
        SkyBack(hour, p.light, pulled)
        Column(Modifier.fillMaxSize().semantics { isTraversalGroup = false }.verticalScroll(s)) {
            Box(Modifier.fillMaxWidth().height((p.s - 29).dp)) {
                if (!p.bare || ring != null) Box(Modifier.tall(p.s + p.d + 60).offset { IntOffset(0, ((if (still) 0f else s.value * .5f) + (1 - rise.value) * 16 * one + pulled() * .5f).roundToInt()) }.graphicsLayer { alpha = rise.value * (1 - s.value / (200 * one)).coerceIn(0f, 1f) }.clearAndSetSemantics { if (!say?.about.isNullOrEmpty() && !gone) { contentDescription = say!!.about; role = Role.Image; traversalIndex = -1.5f } }) {
                    if (!p.bare) Halos(p, hour, pulled)
                    if (ring != null) { if (say != null && !p.flat) ring.invoke(this, p) }
                    else if (art != null) art.invoke(this, p)
                    else { Scene(me.f, say?.voice ?: Voice.Rest, Modifier.align(Alignment.TopCenter).offset(y = p.sy.dp).width(p.sw.dp), if (say == null) true else say.host, if (say == null) true else say.guest, !still && !gone, onSky = true, hurry = turning, fresh = first); say?.mid?.let { Middle(p, it) } }
                }
                Row(Modifier.fillMaxWidth().offset(y = (p.say - 8).dp).padding(horizontal = 24.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
                    // it is moved first and faded after, each stroke by itself: no layer has an edge that could cut a word
                    Column(Modifier.weight(1f).offset { IntOffset(0, (s.value * (1 - climb) + pulled() * .5f).roundToInt()) }.graphicsLayer { alpha = (1 - s.value / (fade * one)).coerceIn(0f, 1f); compositingStrategy = CompositingStrategy.ModulateAlpha }.then(if (silent) Modifier.clearAndSetSemantics { } else Modifier).padding(vertical = 8.dp), horizontalAlignment = if (p.flat) Alignment.Start else Alignment.CenterHorizontally) {
                        if (say == null) { Box(Modifier.padding(top = 8.dp).size(190.dp, 26.dp).clip(CircleShape).background(Color.White.copy(alpha = .16f))); Box(Modifier.padding(top = 13.dp).size(130.dp, 14.dp).clip(CircleShape).background(Color.White.copy(alpha = .16f))) }
                        else {
                            val still_ = remember { MutableInteractionSource() }; val touch = if (open != null && !silent) Modifier.clickable(still_, null, onClickLabel = hint, onClick = open) else Modifier
                            Text(say.t, touch.semantics(mergeDescendants = true) { heading(); contentDescription = (listOf(say.t) + say.lines.take(1)).joinToString("، "); traversalIndex = -4f }.snug(lay.style), Color.White, style = lay.style, textAlign = if (p.flat) TextAlign.Start else TextAlign.Center)
                            if (lay.sub.isNotEmpty() || link != null) Row(Modifier.padding(top = 1.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
                                if (lay.sub.isNotEmpty()) Row(if (more != null && !silent) Modifier.clickable(remember { MutableInteractionSource() }, null, onClickLabel = g("اختر لقاءً آخر", "اختاري لقاءً آخر"), onClick = more).semantics { traversalIndex = -3.8f } else Modifier.clearAndSetSemantics { }.then(touch), Arrangement.spacedBy(4.dp), Alignment.CenterVertically) { Text(lay.sub, Modifier.weight(1f, false).snug(under), Color.White, style = under, textAlign = if (p.flat) TextAlign.Start else TextAlign.Center); if (more != null) Icon("down", 16.dp, Color.White, 2.1f) }
                                if (link != null) Row(Modifier.clickable(remember { MutableInteractionSource() }, null, !silent, role = Role.Button, onClick = link.act).semantics { traversalIndex = -3.5f }, Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { Icon(link.icon, 15.dp, Color.White, 2.1f); Text(link.t, Modifier.snug(quiet), Color.White, style = quiet) }
                            }
                        }
                    }
                    if (p.flat && act != null) SeamBtn(act)
                }
            }
            Box(Modifier.fillMaxWidth().heightIn(min = max(0f, h - p.s + 29).dp).graphicsLayer { translationY = (1 - up.value) * 28 * one + pulled() }.sheet(p.d) { half.floatValue }, Alignment.TopCenter) {
                Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                    Box(Modifier.padding(horizontal = 24.dp).heightIn(min = 58.dp).onSizeChanged { half.floatValue = if (p.flat) 29f else it.height / one / 2 }, Alignment.Center) { if (act != null && !p.flat) SeamBtn(act, Modifier.graphicsLayer { scaleX = pop.value; scaleY = pop.value }, !away) }
                    val cols = w >= 720 && !p.flat; Spacer(Modifier.height(if (cols) 37.dp else 17.dp))
                    CompositionLocalProvider(LocalOpening provides opening, LocalEdge provides edge) {
                        if (cols) { val each = ((w - 92 - 44) / 2).coerceAtMost(400f).dp; Column(Modifier.width(each * 2 + 44.dp), Arrangement.spacedBy(34.dp)) { top?.invoke(); Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(44.dp)) { Column(Modifier.width(each), Arrangement.spacedBy(34.dp), content = start); Column(Modifier.width(each), Arrangement.spacedBy(34.dp), content = end) } } }
                        else Column(Modifier.widthIn(max = if (w >= 600) 528.dp else 1000.dp).fillMaxWidth().padding(horizontal = 24.dp), Arrangement.spacedBy(34.dp)) { top?.invoke(); start(); end() }
                    }
                    Spacer(Modifier.height(((if (alone) 28 else 135) + b + if (playing) 66 else 0).dp))
                }
            }
        }
        if (bar) SkyBar(p, me, unread, say?.title ?: "", roll, solid)
    }
}
/** Who is here, the bell, and nothing else. Over the page it takes the paper, and its words turn to ink. */
@Composable private fun SkyBar(p: SkyPlan, me: Me, unread: Int, title: String, roll: Roll, solid: Boolean) {
    val ink by animateColorAsState(if (solid) Purple else Color.White, tween(160), label = ""); val ball by animateColorAsState(if (solid) SkyTint else Color.White.copy(alpha = .16f), tween(160), label = ""); val paper = SkyPaper; val soft = with(LocalDensity.current) { 14.dp.toPx() }; val veil = remember(paper, soft) { Brush.verticalGradient(listOf(paper, paper.copy(alpha = 0f)), 0f, soft) }; val s = roll.s; val style = face(17f, 28f, FontWeight.SemiBold)
    val hello = if (me.admin) "السلام عليكم، ${DAYS[weekDay(App.tick)]} ${hijri(App.tick)}" else if (me.name.startsWith("ال")) "السلام عليكم، ${me.name}" else "السلام عليكم يا ${callName(me.name)}"
    Row(Modifier.fillMaxWidth().drawBehind { val f = ((s.value - roll.paper) / 24.dp.toPx()).coerceIn(0f, 1f); if (f > 0f) { drawRect(paper, alpha = f); translate(0f, size.height) { drawRect(veil, size = Size(size.width, soft), alpha = f) } } }.padding(p.side.dp, p.bar.dp, p.side.dp, 7.dp).heightIn(min = p.barH.dp), Arrangement.spacedBy(11.dp), Alignment.CenterVertically) {
        Box(Modifier.size(42.dp).clip(CircleShape).background(Brush.linearGradient(listOf(Color.White, Color(0xFFE4DCFB)))).clickable(role = Role.Button) { Nav.go("/app/me") }.clearAndSetSemantics { contentDescription = "حسابي"; traversalIndex = -1.9f }, Alignment.Center) { Text(initial(me.name), Modifier.padding(bottom = 3.dp), Color(0xFF4A3E97), style = held(18f, 27f, FontWeight.Bold)) }
        BoxWithConstraints(Modifier.weight(1f), Alignment.CenterStart) { val room = maxWidth
            OneLine(hello, style, ink, room, Modifier.graphicsLayer { alpha = 1 - ((s.value / density - 120) / 60).coerceIn(0f, 1f) }.semantics { traversalIndex = -5f })
            if (title.isNotEmpty()) OneLine(title, style, ink, room, Modifier.graphicsLayer { alpha = ((s.value / density - 120) / 60).coerceIn(0f, 1f) }.clearAndSetSemantics { })
        }
        Box(Modifier.clickable(remember { MutableInteractionSource() }, null, role = Role.Button) { Nav.go("/app/notices") }.clearAndSetSemantics { contentDescription = "الإشعارات" + if (unread > 0) "، ${ar(unread)} جديدة" else ""; traversalIndex = -2f }) {
            Box(Modifier.size(44.dp).clip(CircleShape).background(ball), Alignment.Center) { Icon("bell", 22.dp, ink, 1.9f) }
            if (unread > 0) Box(Modifier.align(Alignment.TopEnd).offset(x = 2.dp, y = (-2).dp).heightIn(min = 18.dp).widthIn(min = 18.dp).clip(CircleShape).background(Leafy).padding(horizontal = 4.dp), Alignment.Center) { Text(if (unread > 9) "٩+" else ar(unread), color = Color.White, style = held(11f, 17f, FontWeight.SemiBold), maxLines = 1) }
        }
    }
}

// ───── Pieces of the page ─────
/** One section of the page: a single thing for the space between sections, and it rises in its turn when the app opens. */
@Composable fun Section(content: @Composable ColumnScope.() -> Unit) = Enter { Column(Modifier.fillMaxWidth(), content = content) }
/** A small heading, and at its end a quiet word, touched or not. */
@Composable fun Heading(t: String, end: String = "", about: String = "", act: (() -> Unit)? = null) = Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp)) {
    Txt(t, face(19f, 28f, FontWeight.Bold), modifier = Modifier.weight(1f).alignByBaseline().semantics { heading() })
    if (end.isNotEmpty()) { val src = remember { MutableInteractionSource() }; Txt(end, face(14f, 20f, FontWeight.Medium), lines = 1, modifier = Modifier.alignByBaseline().then(if (act != null) Modifier.press(src, .94f).clickable(src, null, onClickLabel = about.ifEmpty { null }, role = Role.Button, onClick = act) else Modifier)) }
}
/** A round door with its word under it, or [beside] it when the words are very large. [ring]: a share drawn around it, below zero for none; [hold]: what a long touch does. */
@OptIn(ExperimentalFoundationApi::class) @Composable
fun Orb(icon: String, t: String, size: Dp, fill: Brush, tint: Color, modifier: Modifier = Modifier, pic: Dp = 25.dp, weight: Float = 1.8f, bold: Boolean = false, gap: Dp = 8.dp, soft: Boolean = false, beside: Boolean = false, badge: Int = 0, ring: Float = -1f, hold: (() -> Unit)? = null, act: () -> Unit) {
    val src = remember { MutableInteractionSource() }; val tap = rememberTap(); val m = modifier.combinedClickable(src, null, role = Role.Button, onLongClickLabel = if (hold == null) null else g("غيّر اختصاراتك", "غيّري اختصاراتك"), onLongClick = hold) { tap(); act() }; val style = if (bold) face(14f, 20f, FontWeight.SemiBold) else face(13f, 18f, FontWeight.Medium)
    val ball = @Composable { Box(contentAlignment = Alignment.Center) {
        Box(Modifier.press(src, .93f).size(size).then(if (soft) Modifier.soft(size / 2, Cast, .17f, 18.dp, 8.dp) else Modifier).clip(CircleShape).background(fill).indication(src, ripple()), Alignment.Center) { Icon(icon, pic, tint, weight) }
        if (ring >= 0f) Ring(ring, size + 9.dp, 3.dp, Settled, SkyTint2)
        if (badge > 0) Box(Modifier.align(Alignment.TopEnd).heightIn(min = 19.dp).widthIn(min = 19.dp).clip(CircleShape).background(Leafy).padding(horizontal = 4.dp), Alignment.Center) { Text(if (badge > 9) "٩+" else ar(badge), color = Color.White, style = held(11f, 17f, FontWeight.SemiBold), maxLines = 1) }
    } }
    if (beside) Row(m, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { ball(); Txt(t, style, modifier = Modifier.weight(1f)) } else Column(m, Arrangement.spacedBy(gap), Alignment.CenterHorizontally) { ball(); Txt(t, style, align = TextAlign.Center, lines = 2) }
}
/** A small thing said quietly at the foot of the page, and opened by a touch. */
class Entry(val icon: String, val t: String, val act: () -> Unit)
@Composable fun Entries(l: List<Entry>) { if (l.isNotEmpty()) FlowRow(Modifier.lift(8.dp), Arrangement.spacedBy(22.dp)) { l.take(2).forEach { x -> val src = remember { MutableInteractionSource() }; Row(Modifier.press(src, .96f).clickable(src, null, role = Role.Button, onClick = x.act).heightIn(min = 44.dp), Arrangement.spacedBy(7.dp), Alignment.CenterVertically) { Icon(x.icon, 17.dp, Purple, 1.9f); Txt(x.t, face(14f, 20f, FontWeight.SemiBold)) } } } }
