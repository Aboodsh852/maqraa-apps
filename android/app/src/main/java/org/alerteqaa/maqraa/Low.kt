package org.alerteqaa.maqraa

import android.graphics.BlurMaskFilter
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.material3.pulltorefresh.rememberPullToRefreshState
import androidx.compose.material3.ripple
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.ClipOp
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.isTraversalGroup
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.traversalIndex
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

// ───── «سماءٌ خفيضة وصفحة»: every screen but a few has a low sky that says its one truth, and a page of type and air beneath it ─────
/** The address this page was opened at: while one screen passes into another, each still knows its own. */
val LocalHere = compositionLocalOf { "/app" }
/** Inside another screen, or under its own slim bar: the page alone, without a sky. */
val LocalInside = compositionLocalOf { false }
/** The screens whose own matter is the screen: the mushaf, a voice, a paper. A sky over them would be a picture beside the text. */
fun skyless(h: String) = h.endsWith("/mushaf") || h in setOf("/app/recite", "/app/season", "/app/challenge") || h.startsWith("/app/live") || h.startsWith("/app/cert/") || h.startsWith("/app/ijazah/")

/** The phone's own signs over this screen: light while a sky is under them. The last screen to speak for an address is the one heard. */
@Composable fun Lights(here: String, light: Boolean) { val mine = remember { Any() }; DisposableEffect(here) { onDispose { if (Above.lows[here]?.first === mine) Above.lows.remove(here) } }; SideEffect { if (Above.lows[here] != mine to light) Above.lows[here] = mine to light } }
/** Several screens walked one after another: each keeps its own sky, under the name of the step and the steps as a line. */
class Course(val title: String, val note: String, val steps: List<Int>)
val LocalCourse = compositionLocalOf<Course?> { null }

/** A circle at the end of the bar. */
class End(val icon: String, val about: String, val on: Boolean = true, val act: () -> Unit)
/** What sits on the seam, [high] points high: half in the sky, half on the page. [gap]: what is free under it; [stays]: it stops under the bar while a long list passes. */
class Sits(val high: Float, val stays: Boolean = false, val gap: Float = 18f, val body: @Composable () -> Unit)
/** The living line, [high] points high; every stroke of it stands for something counted. [about]: the same in words; empty when it speaks for itself. [must]: something is chosen by it, so it stays however large the words are. */
class Living(val high: Float, val about: String = "", val must: Boolean = false, val body: @Composable () -> Unit)
/**
 * What a low sky says. [say]: the screen's one truth; [line]: under it, ending in one [link]; [number]: only a share or a score. Without [say] the sky is quiet: the name, and what sits on the seam.
 * [wait]: nothing is known yet, or no more than [say]; what sits on the seam stays, for by it he may choose another answer; [error]: nothing came. [url]: whose answer is told by its hour when there is no network; [own]: what is said lives on this phone, and no network makes it old.
 */
class Low(val say: String = "", val line: String = "", val link: SkyLink? = null, val number: String = "", val living: Living? = null, val seat: Sits? = null, val ends: List<End> = emptyList(), val arrows: Pair<End, End>? = null, val note: String = "", val title: String = "", val wait: Boolean = false, val error: Throwable? = null, val url: String = "", val own: Boolean = false)
/** Before there is anything to say: the name alone; and if nothing came, that it did not. */
fun waiting(e: Throwable?, vararg ends: End) = Low(wait = e == null, error = e, ends = ends.toList())
fun deed(t: String, icon: String, on: Boolean = true, act: () -> Unit) = Sits(58f) { if (on) SeamBtn(SkyAct(t, icon, act = act)) else Btn(t, Look.Soft, icon, on = false) { } }
fun <X> chooser(l: List<Pair<X, String>>, v: X, stays: Boolean = false, pick: (X) -> Unit) = Sits(48f, stays) { SeamSeg(l, v, pick) }

/** Every measure of a low sky, in points. [words]: the height of the sentence and its line; [line]: of the living line; [seat]: of what sits on the seam; [drop]: how much lower the words begin, when the bar has something at its foot. */
class LowPlan(val w: Float, val h: Float, val t: Float, words: Float, line: Float, seat: Float, drop: Float = 0f) {
    val pad = w >= 600; val small = !pad && h < 700; val bar = t + 2; val barH = if (small) 44f else 46f; val side = if (small) 16f else 18f
    val say = t + drop + if (small) 50f else 53f; val living = say + words + 9
    private val foot = if (line > 0) living + line else say + words
    /** The peak of the sheet, and the depth of its shoulders. */
    val s = foot + if (seat > 0) 10 + seat / 2 else 17f; val d = min(48f, .085f * w)
    /** The height its light is spread over: only the upper sky is ever seen, for white words stand on it. */
    val light = max((s + d) / .62f, max((say + words) / .37f, if (line > 0) (living + line) / .42f else 0f))
    /** The margin of what is written: a column of 680 at most. */
    val edge = max(24f, (w - 680) / 2)
}
/** A low sky is never higher than [most]. When the words are large and the phone is small, the line leaves it first and stands on the page ([must]: it is said here or nowhere), and only then is the sentence smaller. [high]: how high the sky is with the line or without it, the sentence large or less. */
fun yields(most: Float, must: Boolean, high: (Boolean, Boolean) -> Float): Pair<Boolean, Boolean> { val l = if (must) listOf(true to true, true to false) else listOf(true to true, false to true, false to false); return l.firstOrNull { high(it.first, it.second) <= most } ?: l.last() }
/** [sub]: the link stands beside the line; [line]: the line is in the sky, and not on the page. */
private class LowLay(val style: TextStyle, val sub: Boolean, val line: Boolean, val tall: Float)

/** Wider than its place by [by] on each side: the sky is as wide as the window, whatever the margin of the list. */
fun Modifier.bleed(by: Dp) = layout { m, c -> val x = if (c.hasBoundedWidth) by.roundToPx() else 0; val w = c.maxWidth + 2 * x; val p = m.measure(if (x == 0) c else c.copy(minWidth = w, maxWidth = w)); layout(if (x == 0) p.width else c.maxWidth, p.height) { p.place(-x, 0) } }
/** What a finger may touch, a little wider than its words on both sides: its round corners never cut a letter, and the words stand on the line of the page. Without [act] it is nothing. [hold]: a long touch, and [holding] says what it does; who listens to the screen has it as a deed of its own. */
@OptIn(ExperimentalFoundationApi::class)
fun Modifier.reach(act: (() -> Unit)?, label: String? = null, hold: (() -> Unit)? = null, holding: String? = null, r: Dp = 18.dp): Modifier = if (act == null) this else bleed(10.dp).clip(RoundedCornerShape(r)).then(if (hold == null) Modifier.clickable(onClickLabel = label, role = Role.Button, onClick = act) else Modifier.semantics { customActions = listOf(CustomAccessibilityAction(holding ?: "") { hold(); true }) }.combinedClickable(onClickLabel = label, role = Role.Button, onLongClickLabel = holding, onLongClick = hold, onClick = act)).padding(horizontal = 10.dp)
/** The shadow the sheet casts on the sky: painted once, small, and kept. */
private fun CacheDrawScope.castOf(depth: Float): Pair<ImageBitmap, IntSize> { val z = 4f; val night = Shade.night; val up = 60.dp.toPx(); val wide = ceil(size.width / z).toInt().coerceAtLeast(1); val high = ceil((up + depth) / z).toInt().coerceAtLeast(1); val image = ImageBitmap(wide, high)
    val shade = seam(wide.toFloat(), depth / z, high * 2f).apply { translate(Offset(0f, (up - (if (night) 12 else 8).dp.toPx()) / z)) }; val pen = Paint().asFrameworkPaint().apply { isAntiAlias = true; color = Cast.copy(alpha = if (night) .5f else .26f).toArgb(); maskFilter = BlurMaskFilter((if (night) 30 else 20).dp.toPx() / z, BlurMaskFilter.Blur.NORMAL) }
    androidx.compose.ui.graphics.Canvas(image).nativeCanvas.drawPath(shade.asAndroidPath(), pen); return image to IntSize(size.width.roundToInt(), (high * z).roundToInt()) }
/** Three rings of light from under the page, and over them the page itself, as far up as the list has rolled. [halos]: without them it is the page alone, when it is a card that may be drawn aside. */
fun Modifier.lowSheet(p: LowPlan, hour: Int, halos: Boolean = true, y: () -> Float) = drawWithCache {
    val depth = p.d.dp.toPx(); val s = p.s.dp.toPx(); val k = (p.w / 390).coerceAtMost(1.7f).dp.toPx(); val path = seam(size.width, depth, size.height + depth * 2); val (image, whole) = castOf(depth); val up = 60.dp.toPx().roundToInt(); val o = Offset(size.width / 2, s + 66.dp.toPx())
    val fill = Brush.verticalGradient(0f to SkyPaper, .35f to SkyPaper, 1f to SkyGround, startY = 0f, endY = 700.dp.toPx()); val a = if (hour == 3) floatArrayOf(.05f, .04f, .03f) else floatArrayOf(.07f, .05f, .04f)
    onDrawBehind { val at = max(-depth, y()); if (halos && at > 0f) { drawCircle(Color.White, 300 * k, o, a[2]); drawCircle(Color.White, 215 * k, o, a[1]); drawCircle(Color.White, 140 * k, o, a[0]) }; translate(0f, at) { drawImage(image, dstOffset = IntOffset(0, -up), dstSize = whole); drawPath(path, fill) } }
}
/** The three rings alone, where the page itself is a card that may be drawn aside. */
fun Modifier.lowRings(p: LowPlan, hour: Int) = drawWithCache { val k = (p.w / 390).coerceAtMost(1.7f).dp.toPx(); val o = Offset(size.width / 2, (p.s + 66).dp.toPx()); val a = if (hour == 3) floatArrayOf(.05f, .04f, .03f) else floatArrayOf(.07f, .05f, .04f); onDrawBehind { drawCircle(Color.White, 300 * k, o, a[2]); drawCircle(Color.White, 215 * k, o, a[1]); drawCircle(Color.White, 140 * k, o, a[0]) } }
/** What stands behind while one screen passes into the next: the same light and the same page, so that nothing blinks. */
@Composable fun LowGhost() = BoxWithConstraints(Modifier.fillMaxSize()) { App.tick; val hour = Sky.now; val t = WindowInsets.statusBars.asPaddingValues().calculateTopPadding().value; val p = remember(maxWidth, maxHeight, t) { LowPlan(maxWidth.value, maxHeight.value, t, 59f, 0f, 0f) }; val one = LocalDensity.current.density; SkyBack(hour, p.light) { 0f }; Box(Modifier.fillMaxSize().lowSheet(p, hour) { p.s * one }) }

/** The first thing on a page has no space above it but the page's own. Written while the list is being told, on one thread. */
private var first = true
private fun above(gap: Dp): Dp = if (first) { first = false; 0.dp } else gap
/** One part of a page, with the air above it. */
fun LazyListScope.one(gap: Dp = 30.dp, key: Any? = null, content: @Composable () -> Unit) { val top = above(gap); item(key) { Enter { Column(Modifier.fillMaxWidth().padding(top = top)) { content() } } } }
/** Things of one sort, one under another, with a hair between them. */
fun <X> LazyListScope.rows(l: List<X>, key: (X) -> Any, gap: Dp = 12.dp, row: @Composable (X) -> Unit) { val top = above(gap); items(l.size, { key(l[it]) }) { i -> Enter { Column(Modifier.fillMaxWidth().padding(top = if (i == 0) top else 0.dp)) { if (i > 0) Sep(); row(l[i]) } } } }

/**
 * A screen: its low [sky], and its page, which rolls over it. Pulled down, it asks again. With no [sky] given it has the quiet one, with the screen's own name; within another screen it has none.
 */
@OptIn(ExperimentalMaterial3Api::class) @Composable
fun PageOf(vararg load: () -> Unit, sky: Low? = null, list: LazyListState = rememberLazyListState(), content: LazyListScope.() -> Unit) {
    var turning by remember { mutableStateOf(false) }; LaunchedEffect(turning) { if (turning) { delay(900); turning = false } }; val again = { load.forEach { it() } }; val pull = rememberPullToRefreshState()
    if (LocalInside.current) { SideEffect { Sky.list = list }; PullToRefreshBox(turning, { turning = true; again() }, Modifier.fillMaxSize()) { BoxWithConstraints(Modifier.fillMaxSize()) { val side = maxOf(24.dp, (maxWidth - 680.dp) / 2); CompositionLocalProvider(LocalPage provides true) { LazyColumn(Modifier.fillMaxSize().imePadding(), list, PaddingValues(side, 16.dp, side, LocalFoot.current)) { first = true; content() } } } }; return }
    val here = LocalHere.current; val low = sky ?: Low(); val still = rememberStill(); App.tick; val hour = Sky.now
    BoxWithConstraints(Modifier.fillMaxSize().semantics { isTraversalGroup = true }) {
        val density = LocalDensity.current; val px = density.density; val blank = low.wait && low.say.isEmpty(); val big = rememberBig(); val w = maxWidth.value; val h = maxHeight.value; val t = WindowInsets.statusBars.asPaddingValues().calculateTopPadding().value; val b = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding().value; val tm = rememberTextMeasurer(); val small = w < 600 && h < 700; val room = w - 2 * max(24f, (w - 680) / 2)
        val bad = low.error; val gone = App.offline && !low.wait && bad == null && !low.own; val born = if (gone) App.bornAt(low.url.ifEmpty { App.home }) else 0L
        val sorry = if (bad != null) say(bad) else ""; val say = if (bad != null) "تعذّر الاتصال" else low.say; val line = if (bad != null) sorry else if (gone) "بلا اتصال" + if (born > 0) "، وهذا آخر ما حُفظ ${if (day(born) == "اليوم") clock(born).substringBefore(' ') else day(born)}" else "" else low.line; val link = if (bad == null) low.link else null
        val seat = if (bad != null) deed(g("أعد المحاولة", "أعيدي المحاولة"), "refresh", act = again) else low.seat; val living = low.living?.takeIf { bad == null && !low.wait && (it.must || big <= 1.5f && h >= 480) }
        val under = if (say.isEmpty()) face(12.5f, 19f, FontWeight.Medium) else face(15f, 21f, FontWeight.Medium); val quiet = face(14f, 21f, FontWeight.SemiBold); val number = if (low.wait || bad != null) "" else low.number; val huge = big > 1.5f; val large = face(if (small) 25f else 28f, 38f, FontWeight.Bold)
        val drop = if (LocalCourse.current != null) 9f else 0f; val thread = living?.high ?: 0f; val sits = seat?.high ?: 0f; val must = gone || bad != null
        val lay = remember(say, line, link?.t, number, room, blank, gone, must, large, under, tm, thread, sits, w, h, t, drop) { with(density) { fun wide(x: String, y: TextStyle): Float { return tm.measure(x, y, softWrap = false, maxLines = 1).size.width / px }
            val free = if (number.isEmpty() || huge) room else room - min(130f, wide(number, face(54f, 56f, FontWeight.SemiBold))) - 14; val less = face(22f, 32f, FontWeight.Bold); val fits = wide(say, large) <= free
            fun tall(x: String, y: TextStyle, r: Float): Float { return tm.measure(x, y, constraints = Constraints(maxWidth = (r * px).toInt().coerceAtLeast(1))).lineCount * y.lineHeight.toPx() / px }
            val icon = if (gone) 24f else 0f; val beside = link != null && wide(line, under) + icon + wide(link.t, quiet) + 48 <= free
            fun words(one: Boolean, whole: Boolean): Float { return if (blank) 59f else (if (say.isEmpty()) 0f else tall(say, if (fits && whole) large else less, free)) + (if (!one || line.isEmpty()) 0f else tall(line, under, free - icon)) + (if (link == null || (beside && one)) 0f else 28f) + (if (huge && number.isNotEmpty()) 40f else 0f) }
            val (one, whole) = yields(.35f * h, must) { a, b -> LowPlan(w, h, t, words(a, b), thread, sits, drop).s }
            LowLay(if (fits && whole) large else less, beside && one, one, words(one, whole)) } }
        val p = remember(w, h, t, lay.tall, thread, sits, drop) { LowPlan(w, h, t, lay.tall, thread, sits, drop) }; val fade = (if (still) 16 else 70) * px
        val rise = remember { Animatable(if (still) 0f else 1f) }; LaunchedEffect(Unit) { rise.animateTo(0f, tween(420, easing = EASE)) }; val pulled = { pull.distanceFraction.coerceIn(0f, 2f) * 80 * px }
        val rolled = { if (list.firstVisibleItemIndex == 0) list.firstVisibleItemScrollOffset.toFloat() else 1e7f }; val paper = (p.s - t - 60) * px; val solid by remember(p) { derivedStateOf { rolled() > paper + 12 * px } }; val top = p.s - (seat?.high ?: 0f) / 2; val stuck by remember(p, seat?.stays) { derivedStateOf { seat?.stays == true && rolled() > (top - p.bar - p.barH - 8) * px } }
        Lights(here, !solid); SideEffect { if (here == Nav.here) { Sky.list = list; Sky.peak = p.s / h } }
        PullToRefreshBox(turning, { turning = true; again() }, Modifier.fillMaxSize(), pull, indicator = { }) {
            SkyBack(hour, p.light, pulled); Box(Modifier.fillMaxSize().lowSheet(p, hour) { p.s * px - rolled() + pulled() + rise.value * 16 * px })
            CompositionLocalProvider(LocalPage provides true) { LazyColumn(Modifier.fillMaxSize().graphicsLayer { translationY = pulled() + rise.value * 16 * px }.imePadding(), list, PaddingValues(p.edge.dp, 0.dp, p.edge.dp, LocalFoot.current + b.dp)) {
                item(key = "sky") { Box(Modifier.bleed(p.edge.dp).height((p.s + if (seat != null) seat.high / 2 + seat.gap else 32f).dp)) {
                    // the words are gone before the bar would touch them, and the page passes over them, never under
                    Box(Modifier.fillMaxSize().drawWithCache { val path = seam(size.width, p.d.dp.toPx(), size.height * 2).apply { translate(Offset(0f, p.s * px)) }; onDrawWithContent { if (rolled() < 1f) drawContent() else clipPath(path, ClipOp.Difference) { this@onDrawWithContent.drawContent() } } }) {
                        // once they are gone they are nowhere: no finger finds under the page a thread it cannot see
                        Column(Modifier.fillMaxWidth().layout { m, c -> val q = m.measure(c); layout(q.width, q.height) { val r = rolled(); if (r < fade) q.place(0, ((p.say - 8) * px + r * if (still) 0f else .78f).roundToInt()) } }.graphicsLayer { alpha = (1 - rolled() / fade).coerceIn(0f, 1f); compositingStrategy = CompositingStrategy.ModulateAlpha }.padding(horizontal = p.edge.dp, vertical = 8.dp)) { SkyWords(blank, say, line, link, number, gone, huge, lay, under, quiet)
                            if (living != null) Box(Modifier.padding(top = 9.dp).fillMaxWidth().height(living.high.dp).then(if (living.about.isNotEmpty()) Modifier.clearAndSetSemantics { contentDescription = living.about } else Modifier)) { living.body() } }
                    }
                    if (seat != null) Box(Modifier.align(Alignment.TopCenter).offset(y = top.dp).padding(horizontal = 24.dp).widthIn(max = 680.dp).fillMaxWidth().heightIn(min = seat.high.dp).graphicsLayer { alpha = if (stuck) 0f else 1f }.then(if (stuck) Modifier.clearAndSetSemantics { } else Modifier), Alignment.Center) { seat.body() }
                } }
                first = true; if (!lay.line && line.isNotEmpty()) one { Txt(line, face(15f, 22f, FontWeight.Medium), modifier = if (say.isNotEmpty()) Modifier.clearAndSetSemantics { } else Modifier) }
                if (low.wait) one { Wait() } else if (bad == null) content()
            } }
            LowBar(p, low, here, rolled, paper, solid, if (stuck) seat else null)
        }
    }
}
@Composable private fun SkyWords(wait: Boolean, say: String, line: String, link: SkyLink?, number: String, gone: Boolean, huge: Boolean, lay: LowLay, under: TextStyle, quiet: TextStyle) {
    if (wait) { Box(Modifier.padding(top = 6.dp).size(200.dp, 26.dp).clip(CircleShape).background(Color.White.copy(alpha = .16f))); Box(Modifier.padding(top = 13.dp).size(130.dp, 14.dp).clip(CircleShape).background(Color.White.copy(alpha = .16f)).clearAndSetSemantics { contentDescription = "لحظة…" }); return }
    val tie = @Composable { if (link != null) { val src = remember { MutableInteractionSource() }; Row(Modifier.press(src, .95f).clickable(src, null, role = Role.Button, onClick = link.act), Arrangement.spacedBy(7.dp), Alignment.CenterVertically) { if (link.icon.isNotEmpty()) Icon(link.icon, 16.dp, Color.White, 2.1f); Text(link.t, Modifier.snug(quiet), Color.White, style = quiet) } } }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        Column(Modifier.weight(1f)) {
            if (say.isNotEmpty()) Text(say, Modifier.semantics(mergeDescendants = true) { heading(); contentDescription = listOf(say, line).filter { it.isNotEmpty() }.joinToString("، ") }.snug(lay.style), Color.White, style = lay.style)
            if (line.isNotEmpty() && lay.line) Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(18.dp), Alignment.CenterVertically) { Row(Modifier.weight(1f, false).then(if (say.isNotEmpty()) Modifier.clearAndSetSemantics { } else Modifier), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { if (gone) Icon("bell-off", 16.dp, Color.White, 2f); Text(line, Modifier.snug(under), Color.White, style = under) }; if (lay.sub) tie() }
            if (link != null && !lay.sub) Box(Modifier.height(28.dp), Alignment.CenterStart) { tie() }
        }
        if (number.isNotEmpty() && !huge) OneLine(number, held(54f, 56f, FontWeight.SemiBold, 1.15f), Color.White, 130.dp)
    }
    if (number.isNotEmpty() && huge) OneLine(number, face(26f, 40f, FontWeight.SemiBold), Color.White, 200.dp)
}
/** The steps of a course, in the foot of the bar: 2 is behind, 1 is now. */
@Composable fun CourseLine(steps: List<Int>, paper: Boolean) = Row(Modifier.offset(y = (-4).dp).padding(horizontal = 24.dp).fillMaxWidth().clearAndSetSemantics { }, Arrangement.spacedBy(5.dp)) { steps.forEach { Box(Modifier.weight(1f).height(3.dp).clip(CircleShape).background(if (it == 2) (if (paper) Settled else inkOf(2)) else if (it == 1) (if (paper) Purple else Color.White) else if (paper) SkyTint2 else Color.White.copy(alpha = .3f))) } }
/** Who is here, or the way back; the name; and at the end what this screen needs at hand. Over the page it takes the paper, and what stays with it stands beneath it. */
@Composable fun LowBar(p: LowPlan, low: Low, here: String, rolled: () -> Float, paperAt: Float, solid: Boolean, seat: Sits?) { val me = App.me ?: return; val course = LocalCourse.current; val root = Nav.TABS[me.role].orEmpty().any { it.href == here }; val unread = if (root) App.data["/notices"]?.get("unread")?.i ?: 0 else 0
    val ink by animateColorAsState(if (solid) Purple else Color.White, tween(160), label = ""); val ball by animateColorAsState(if (solid) SkyTint else Color.White.copy(alpha = .16f), tween(160), label = ""); val paper = SkyPaper; val soft = with(LocalDensity.current) { 14.dp.toPx() }; val veil = remember(paper, soft) { Brush.verticalGradient(listOf(paper, paper.copy(alpha = 0f)), 0f, soft) }
    @Composable fun circle(icon: String, about: String, on: Boolean = true, act: () -> Unit) { val src = remember { MutableInteractionSource() }; Box(Modifier.press(src, .92f).size(44.dp).clip(CircleShape).background(ball).clickable(src, ripple(), on, role = Role.Button, onClick = act).clearAndSetSemantics { contentDescription = about; role = Role.Button }, Alignment.Center) { Icon(icon, 21.dp, ink.copy(alpha = if (on) 1f else .4f), 1.9f) } }
    // the paper of the bar is paper: a touch on it never reaches a row that is passing under it
    Column(Modifier.fillMaxWidth().then(if (solid) Modifier.pointerInput(Unit) { } else Modifier).drawBehind { val f = ((rolled() - paperAt) / 24.dp.toPx()).coerceIn(0f, 1f); if (f > 0f) { drawRect(paper, alpha = f); translate(0f, size.height) { drawRect(veil, size = Size(size.width, soft), alpha = f) } } }.semantics { isTraversalGroup = true; traversalIndex = -1f }) {
        Row(Modifier.padding(p.side.dp, p.bar.dp, p.side.dp, 5.dp).fillMaxWidth().heightIn(min = p.barH.dp), Arrangement.spacedBy(11.dp), Alignment.CenterVertically) {
            if (root) Box(Modifier.size(42.dp).clip(CircleShape).background(Brush.linearGradient(if (solid) listOf(SkyTint, SkyTint2) else listOf(Color.White, Color(0xFFE4DCFB)))).clickable(role = Role.Button) { Nav.go("/app/me") }.clearAndSetSemantics { contentDescription = "حسابي"; role = Role.Button }, Alignment.Center) { Text(initial(me.name), Modifier.padding(bottom = 3.dp), if (solid) Purple else Color(0xFF4A3E97), style = held(18f, 27f, FontWeight.Bold)) }
            else circle("back", "رجوع") { Nav.back() }
            BoxWithConstraints(Modifier.weight(1f), Alignment.CenterStart) { val room = maxWidth; OneLine(course?.title ?: low.title.ifEmpty { titleOf(here) }, held(18f, 28f, FontWeight.SemiBold, 1.3f), ink, room, Modifier.semantics { heading() }) }
            (course?.note ?: low.note).let { if (it.isNotEmpty()) OneLine(it, held(15f, 22f, FontWeight.SemiBold, 1.2f), ink, 90.dp) }
            low.arrows?.let { (a, z) -> Row(Modifier.clip(CircleShape).background(ball)) { listOf(a, z).forEach { x -> Box(Modifier.size(39.dp, 44.dp).clickable(x.on, role = Role.Button, onClick = x.act).clearAndSetSemantics { contentDescription = x.about; role = Role.Button }, Alignment.Center) { Icon(x.icon, 19.dp, ink.copy(alpha = if (x.on) 1f else .4f), 2f) } } } }
            low.ends.forEach { x -> circle(x.icon, x.about, x.on, x.act) }
            if (root) Box { circle("bell", "الإشعارات" + if (unread > 0) "، ${ar(unread)} جديدة" else "") { Nav.go("/app/notices") }; if (unread > 0) Box(Modifier.align(Alignment.TopEnd).offset(x = 2.dp, y = (-2).dp).heightIn(min = 18.dp).widthIn(min = 18.dp).clip(CircleShape).background(Leafy).padding(horizontal = 4.dp).clearAndSetSemantics { }, Alignment.Center) { Text(if (unread > 9) "٩+" else ar(unread), color = Color.White, style = held(11f, 17f, FontWeight.SemiBold), maxLines = 1) } }
        }
        if (course != null) CourseLine(course.steps, solid)
        if (seat != null) Box(Modifier.padding(horizontal = 24.dp).padding(top = 3.dp, bottom = 9.dp).align(Alignment.CenterHorizontally).widthIn(max = 680.dp).fillMaxWidth(), Alignment.Center) { seat.body() }
    }
}

// ───── What sits on the seam ─────
/** Two to four choices that change the whole page: a capsule of paper, the chosen one in violet. */
@Composable fun <X> SeamSeg(l: List<Pair<X, String>>, v: X, pick: (X) -> Unit) = BoxWithConstraints(Modifier.fillMaxWidth().soft(24.dp, Cast, .22f, 22.dp, 9.dp).clip(CircleShape).background(SkyPaper).padding(4.dp)) {
    val w = maxWidth / l.size; val i = l.indexOfFirst { it.first == v }; val x by animateDpAsState(w * max(0, i), spring(.8f, 500f), label = ""); val tap = rememberTap(); val style = face(15f, 24f, FontWeight.SemiBold)
    if (i >= 0) Box(Modifier.offset(x = x).width(w).height(40.dp).clip(CircleShape).background(PurpleFill))
    Row(Modifier.fillMaxWidth()) { l.forEach { (k, t) -> val on = k == v; Box(Modifier.weight(1f).height(40.dp).clip(CircleShape).clickable(role = Role.Tab) { tap(); pick(k) }.semantics { selected = on }, Alignment.Center) { OneLine(t, style, if (on) Color.White else Purple, w - 8.dp) } } }
}
/** What is looked for, on the seam. [end]: what stands at its end, a microphone most often. */
fun search(t: String, hint: String, end: (@Composable () -> Unit)? = null, set: (String) -> Unit) = Sits(52f) { SearchBox(t, hint, Modifier.soft(26.dp, Cast, .22f, 22.dp, 9.dp).clip(CircleShape).background(SkyPaper).heightIn(min = 52.dp), end, set) }
/** The same on the page itself: quieter, and lower. */
@Composable fun SearchLine(t: String, hint: String, set: (String) -> Unit) = SearchBox(t, hint, Modifier.clip(CircleShape).background(SkyTint).heightIn(min = 48.dp), null, set)
@Composable private fun SearchBox(t: String, hint: String, modifier: Modifier, end: (@Composable () -> Unit)?, set: (String) -> Unit) { val style = held(15.5f, 24f, FontWeight.Medium, 1.3f); val focus = LocalFocusManager.current
    Row(modifier.fillMaxWidth().padding(start = 18.dp, end = 5.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Icon("search", 20.dp, Purple, 2f)
        BasicTextField(t, { if (it.length <= 120) set(it) }, Modifier.weight(1f).semantics { contentDescription = hint }, textStyle = style.copy(color = Purple, textAlign = TextAlign.Start), singleLine = true, keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search), keyboardActions = KeyboardActions(onSearch = { focus.clearFocus() }), cursorBrush = SolidColor(Purple)) { field -> Box(contentAlignment = Alignment.CenterStart) { if (t.isEmpty()) OneLine(hint, style, Purple, 196.dp, Modifier.clearAndSetSemantics { }); field() } }
        if (t.isNotEmpty()) Round("close", g("امسحه", "امسحيه"), fill = Color.Transparent) { set("") } else end?.invoke() ?: Spacer(Modifier.width(10.dp)) } }
/** Whose page this is: his face on the seam. [sign]: what brings him here. */
fun faced(name: String, f: Boolean, sign: String = "", size: Float = 92f) = Sits(size, gap = 8f) { Box(Modifier.requiredSize(size.dp)) { Box(Modifier.fillMaxSize().soft((size / 2).dp, Cast, .2f, 22.dp, 10.dp).clip(CircleShape).background(SkyPaper).padding(4.dp).clip(CircleShape).background(Brush.linearGradient(if (f && !Shade.night) listOf(Color(0xFFEFF9E9), Color(0xFFD3EBC5)) else listOf(SkyTint, SkyTint2))), Alignment.Center) { Text(initial(name), Modifier.padding(bottom = 6.dp).clearAndSetSemantics { }, Purple, style = held(36f * size / 92, 54f * size / 92, FontWeight.Bold)) }
    if (sign.isNotEmpty()) Box(Modifier.align(Alignment.BottomEnd).size((38 * size / 92).coerceAtLeast(32f).dp).clip(CircleShape).background(SkyPaper).padding(3.dp).clip(CircleShape).background(Wash), Alignment.Center) { Icon(sign, 17.dp, Settled, 2f) } } }
/** The name under the face, and one line. [less]: on a small phone, where something larger follows. */
@Composable fun FaceName(name: String, line: String, more: String = "", less: Boolean = false) = Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) { Txt(name, if (less) face(22f, 31f, FontWeight.Bold) else face(28f, 40f, FontWeight.Bold), align = TextAlign.Center, modifier = Modifier.semantics { heading() }); if (line.isNotEmpty()) Txt(line, if (less) face(14f, 20f) else face(15f, 24f), align = TextAlign.Center); if (more.isNotEmpty()) Txt(more, face(14f, 22f, FontWeight.SemiBold), align = TextAlign.Center) }

// ───── The living lines ─────
/** One stroke: how high, and what it says. [c]: 0 at rest, 1 now or marked, 2 done. */
class Stick(val h: Float = 8f, val c: Int = 0)
private fun inkOf(c: Int) = if (c == 1) Color.White else if (c == 2) (if (Shade.night) Color(0xFF97D77B) else Color(0xFF86CE68)) else Color.White.copy(alpha = if (Shade.night) .30f else .42f)
@Composable private fun rememberBirth(): State<Float> { val still = rememberStill(); val a = remember { Animatable(if (still) 1f else 0f) }; LaunchedEffect(Unit) { a.animateTo(1f, tween(500, easing = EASE)) }; return a.asState() }
private fun grown(born: Float, u: Float) = ((born * 1.5f - u * .5f) * 1.2f).coerceIn(0f, 1f)
/** Strokes side by side over the whole width, the first at the start. */
@Composable fun Sticks(l: List<Stick>, modifier: Modifier = Modifier, paper: Boolean = false) { val born by rememberBirth(); val inks = if (paper) listOf(SkyTint2, Purple, Settled) else List(3) { inkOf(it) }
    Canvas(modifier.fillMaxWidth().height(30.dp)) { val w = 2.8.dp.toPx(); val n = l.size; for (i in 0 until n) { val u = if (n < 2) 0f else i / (n - 1f); val x = size.width - w / 2 - u * (size.width - w); val h = max(0f, l[i].h.dp.toPx() * grown(born, u) - w) / 2; drawLine(inks[l[i].c], Offset(x, center.y - h), Offset(x, center.y + h), w, StrokeCap.Round) } } }
/** Strokes in equal seats, one seat for each thing: a verse, a decision, a student. */
@Composable fun Groups(l: List<List<Stick>>, modifier: Modifier = Modifier, between: Dp = 13.dp) { val born by rememberBirth(); val inks = List(3) { inkOf(it) }
    Canvas(modifier.fillMaxWidth().height(30.dp)) { if (l.isEmpty()) return@Canvas; val seat = size.width / l.size; val free = max(seat * .45f, seat - between.toPx()); l.forEachIndexed { k, g -> val step = free / max(1, g.size); val w = min(2.8.dp.toPx(), step * .55f); g.forEachIndexed { i, s -> val x = size.width - k * seat - (seat - free) / 2 - (i + .5f) * step; val h = max(0f, s.h.dp.toPx() * grown(born, k / l.size.toFloat()) - w) / 2; drawLine(inks[s.c], Offset(x, center.y - h), Offset(x, center.y + h), w, StrokeCap.Round) } } } }

/**
 * The thirty parts of the mushaf as one line, and the finger on it chooses: along it, never up or down, so that the page still rolls. The phone's own gesture of going back begins beside it and not on it; and if the phone takes the finger all the same, the part goes back to where it began.
 * [read]: the share of each part that was heard. [paper]: it stands on a sheet and not in the sky.
 */
@Composable fun JuzLine(read: List<Float>, at: Int, paper: Boolean = false, set: (Int) -> Unit) { val tap = rememberTap(); val now by rememberUpdatedState(at); val put by rememberUpdatedState(set); fun of(x: Float, w: Float): Int { return (1 + ((1 - x / w) * 29).roundToInt()).coerceIn(1, 30) }; fun go(k: Int) { if (k != now) { tap(); put(k) } }; val style = held(13.5f, 20f, FontWeight.SemiBold, 1.15f)
    BoxWithConstraints(Modifier.fillMaxWidth().height(62.dp).systemGestureExclusion().pointerInput(Unit) { detectTapGestures { go(of(it.x, size.width.toFloat())) } }.pointerInput(Unit) { var was = 1; detectHorizontalDragGestures(onDragStart = { was = now }, onDragCancel = { if (now != was) put(was) }) { c, _ -> c.consume(); go(of(c.position.x, size.width.toFloat())) } }
        .clearAndSetSemantics { contentDescription = "الجزء"; stateDescription = "${ar(at)}، ${if (read[at - 1] == 0f) "لم يُقرأ بعد" else if (read[at - 1] >= 1f) "قُرئ كلّه" else "قُرئ منه"}"; progressBarRangeInfo = ProgressBarRangeInfo(at.toFloat(), 1f..30f, 28); setProgress { v -> go(v.roundToInt().coerceIn(1, 30)); true } }) { val w = maxWidth
        Sticks(remember(read, at) { List(30) { i -> if (i + 1 == at) Stick(30f, 1) else if (read[i] > 0f) Stick(9 + 20 * read[i], 2) else Stick(9f) } }, paper = paper)
        listOf(1, 5, 10, 15, 20, 25, 30).filter { abs(it - at) > 1 }.forEach { k -> Box(Modifier.offset(x = (w - 2.8.dp) * ((k - 1) / 29f) + 1.4.dp - 15.dp, y = 32.dp).size(30.dp), Alignment.Center) { OneLine(ar(k), style, if (paper) Purple else Color.White, 30.dp) } }
        Box(Modifier.offset(x = (w - 2.8.dp) * ((at - 1) / 29f) + 1.4.dp - 15.dp, y = 32.dp).size(30.dp).clip(CircleShape).background(if (paper) Solid else Color.White), Alignment.Center) { OneLine(ar(at), style, if (paper) Color.White else Color(0xFF4A3E97), 26.dp) } } }

/** How many meetings one stroke stands for, that no day may have more than five. */
fun strokesPer(l: List<Int>): Int = max(1, ceil((l.maxOrNull() ?: 0) / 5f).toInt())
/** Seven days from [start], their meetings under them. [n]: how many each has; [names]: another name than the day's own; a swipe moves the week. */
@Composable fun Week(start: Long, at: Int, n: List<Int>, names: List<String> = emptyList(), swipe: (Int) -> Unit = { }, pick: (Int) -> Unit) { val tap = rememberTap(); val per = strokesPer(n); val born by rememberBirth(); val go by rememberUpdatedState(swipe); val ink = Color(0xFF4A3E97); val lit = inkOf(2)
    Row(Modifier.fillMaxWidth().height(84.dp).systemGestureExclusion().pointerInput(Unit) { var x = 0f; detectHorizontalDragGestures(onDragStart = { x = 0f }, onDragEnd = { if (abs(x) > 56.dp.toPx()) go(if (x > 0) 1 else -1) }) { c, dx -> c.consume(); x += dx } }) { for (i in 0..6) { val d = start + i * DAY; val on = i == at; val name = names.getOrNull(i) ?: DAYS[weekDay(d, AMMAN)].removePrefix("ال"); val num = java.time.Instant.ofEpochMilli(d + AMMAN).atOffset(java.time.ZoneOffset.UTC).dayOfMonth
        Column(Modifier.weight(1f).clickable(remember { MutableInteractionSource() }, null, role = Role.Tab) { tap(); pick(i) }.clearAndSetSemantics { selected = on; role = Role.Tab; contentDescription = "${names.getOrNull(i) ?: DAYS[weekDay(d, AMMAN)]} ${ar(num)}، ${meetings(n[i])}" }, horizontalAlignment = Alignment.CenterHorizontally) {
            BoxWithConstraints(Modifier.fillMaxWidth().height(20.dp), Alignment.Center) { val room = maxWidth; OneLine(name, held(13f, 18f, if (on) FontWeight.Bold else FontWeight.Medium, 1.15f), Color.White, room - 4.dp) }
            Box(Modifier.requiredSize(44.dp).drawBehind { if (on) { drawCircle(Color.White, 28.dp.toPx(), alpha = .14f); drawCircle(Color.White, 21.dp.toPx()) } }, Alignment.Center) { OneLine(ar(num), held(21f, 30f, FontWeight.SemiBold, 1.1f), if (on) ink else Color.White, 36.dp) }
            Canvas(Modifier.padding(top = 3.dp).size(40.dp, 14.dp)) { val k = ceil(n[i] / per.toFloat()).toInt(); val w = 2.8.dp.toPx(); val step = 6.8.dp.toPx(); for (j in 0 until k) { val x = center.x + ((k - 1) / 2f - j) * step; val h = max(0f, (if (on) 13 else 11).dp.toPx() * grown(born, i / 7f) - w) / 2; drawLine(if (on) lit else Color.White, Offset(x, center.y - h), Offset(x, center.y + h), w, StrokeCap.Round) } }
        } } } }
fun arrows(week: Int, last: Int = 3, set: (Int) -> Unit) = End("back", "الأسبوع السابق", week > 0) { set(week - 1) } to End("next", "الأسبوع التالي", week < last) { set(week + 1) }

// ───── Small pieces of the page ─────
/** A face, and around its upper half the seven days: those he practised are lit, from the start. */
@Composable fun RingFace(name: String, f: Boolean, days: Int) { val lit = Settled; val rest = SkyTint2; Box(Modifier.size(64.dp, 58.dp).clearAndSetSemantics { if (days > 0) contentDescription = "${if (f) "تدرّبت" else "تدرّب"} ${count(days, "يومًا واحدًا", "يومين", "أيّام", "يومًا")} من آخر سبعة" }) { Canvas(Modifier.fillMaxSize()) { val o = Offset(size.width / 2, 34.dp.toPx()); val r = 29.dp.toPx(); val h = 2.dp.toPx(); for (g in 0..6) for (j in -1..1) { val a = ((g + .5f) * 180 / 7 + j * 6.4f) * PI.toFloat() / 180; val x = cos(a); val y = -sin(a); drawLine(if (g < days) lit else rest, Offset(o.x + x * (r - h), o.y + y * (r - h)), Offset(o.x + x * (r + h), o.y + y * (r + h)), 2.2.dp.toPx(), StrokeCap.Round) } }; Box(Modifier.align(Alignment.TopCenter).offset(y = 12.dp)) { Ava(name, f, 44.dp) } } }
/** Words that sift a list: the chosen one bold over a green line. */
@Composable fun <X> Filters(l: List<Pair<X, String>>, v: X, pick: (X) -> Unit) { val tap = rememberTap(); Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), Arrangement.spacedBy(20.dp)) { l.forEach { (k, t) -> val on = k == v; val src = remember { MutableInteractionSource() }; Box(Modifier.press(src, .95f).clickable(src, null, role = Role.Tab) { tap(); pick(k) }.semantics { selected = on }.heightIn(min = 44.dp).drawBehind { if (on) drawLine(Color(0xFF78C45C), Offset(1.5.dp.toPx(), size.height - 5.dp.toPx()), Offset(size.width - 1.5.dp.toPx(), size.height - 5.dp.toPx()), 3.dp.toPx(), StrokeCap.Round) }, Alignment.Center) { Txt(t, face(15f, 24f, if (on) FontWeight.Bold else FontWeight.Medium), lines = 1) } } } }
/** Somebody's own words: a green line at their start, and no box. */
@Composable fun Quote(t: String) = Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), Arrangement.spacedBy(14.dp)) { Box(Modifier.width(3.dp).fillMaxHeight().clip(CircleShape).background(Color(0xFF78C45C))); Txt(t, face(15.5f, 25f), modifier = Modifier.weight(1f)) }
/** What is counted, side by side: large numbers over their words; what is nothing is not said. */
@Composable fun Nums(vararg l: Pair<String, String>) { val x = l.filter { it.first != "٠" && it.first.isNotEmpty() }; if (x.isNotEmpty()) BoxWithConstraints(Modifier.fillMaxWidth()) { val each = maxWidth / x.size - 6.dp; Row(Modifier.fillMaxWidth()) { x.forEach { (n, t) -> Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }, horizontalAlignment = Alignment.CenterHorizontally) { OneLine(n, face(32f, 40f, FontWeight.SemiBold), Purple, each); OneLine(t, face(14f, 20f), Purple, each) } } } } }
/** The drawing of an empty page, and at most one thing to do. What it means is said by the sky. */
@Composable fun Nothing_(art: String, link: String = "", icon: String = "plus", act: () -> Unit = { }) = Column(Modifier.fillMaxWidth().padding(top = 12.dp), Arrangement.spacedBy(26.dp), Alignment.CenterHorizontally) { Art(art, Modifier.size(190.dp)); if (link.isNotEmpty()) InkLink(link, icon, act) }
/** A quiet deed in ink: an icon and its word, wide enough for a finger. */
@Composable fun InkLink(t: String, icon: String = "", act: () -> Unit) { val src = remember { MutableInteractionSource() }; Row(Modifier.press(src, .95f).clickable(src, null, role = Role.Button, onClick = act).heightIn(min = 44.dp), Arrangement.spacedBy(9.dp), Alignment.CenterVertically) { if (icon.isNotEmpty()) Icon(icon, 18.dp, Purple, 2f); Txt(t, face(15f, 24f, FontWeight.SemiBold)) } }
/** A reminder of every day: its switch turns it on, and a touch on its words chooses the hour, which is said once. [sub]: what it says while it is off; [minute]: below zero for none. */
@Composable fun BellRow(title: String, sub: String, minute: Int, set: (Int) -> Unit) { var open by remember { mutableStateOf(false) }; Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Column(Modifier.weight(1f).reach({ if (minute < 0) set(1200) else open = true }, if (minute < 0) null else g("غيّر الوقت", "غيّري الوقت")).heightIn(min = 66.dp).padding(vertical = 6.dp), Arrangement.Center) { Txt(title, face(16.5f, 25f, FontWeight.SemiBold)); Txt(if (minute >= 0) minutesClock(minute) else sub, face(14f, 20f)) }
        Flip(minute >= 0, modifier = Modifier.semantics { contentDescription = title }) { set(if (it) 1200 else -1) } }
    if (open) TimeDialog(minute, { open = false }, set) }
/** A share as a line: what it is, how much of it, and its number. */
@Composable fun ShareLine(t: String, n: Int) = Row(Modifier.fillMaxWidth().heightIn(min = 42.dp).semantics(mergeDescendants = true) { }, Arrangement.spacedBy(14.dp), Alignment.CenterVertically) { Txt(t, face(15f, 24f, FontWeight.Medium), modifier = Modifier.width(112.dp)); Box(Modifier.weight(1f)) { Meter(n / 100f) }; OneLine("${ar(n)}٪", face(16f, 24f, FontWeight.SemiBold), Purple, 50.dp, Modifier.widthIn(min = 44.dp)) }
/** The number of a day over its name, or an hour over its part: what leads a row of dates. */
@Composable fun Lead(top: String, under: String, large: Boolean = true) = Column(Modifier.width(50.dp), horizontalAlignment = Alignment.CenterHorizontally) { OneLine(top, if (large) face(22f, 28f, FontWeight.SemiBold) else face(17f, 24f, FontWeight.Bold), Purple, 50.dp); OneLine(under, face(13f, 18f), Purple, 50.dp) }

/** «ستّة أورادٍ جاهزة»: a number said as one says it, in a sentence. [f]: what is counted is feminine. */
fun many(n: Int, one: String, two: String, few: String, many: String, f: Boolean = false): String = when { n == 1 -> one; n == 2 -> two; n in 3..10 -> "${(if (f) FEW_F else FEW)[n - 3]} $few"; n % 100 in 3..10 -> "${ar(n)} $few"; else -> "${ar(n)} $many" }
private val FEW = listOf("ثلاثة", "أربعة", "خمسة", "ستّة", "سبعة", "ثمانية", "تسعة", "عشرة"); private val FEW_F = listOf("ثلاث", "أربع", "خمس", "ستّ", "سبع", "ثماني", "تسع", "عشر")
/** «خمسةٌ ينتظرون»: the number itself is who. */
fun these(n: Int, one: String, two: String, few: String, many: String, f: Boolean = false): String = when { n == 1 -> one; n == 2 -> two; n in 3..10 -> "${(if (f) FEW_F else FEW)[n - 3].let { if (it == "ثماني") "ثمانٍ" else "$itٌ" }} $few"; else -> "${ar(n)} $many" }
/** The number alone, as a word up to ten: «من سبع». */
fun bare(n: Int, f: Boolean = false): String = if (n == 2) (if (f) "اثنتين" else "اثنين") else if (n in 3..10) (if (f) FEW_F else FEW)[n - 3].let { if (it == "ثماني") "ثمانٍ" else it } else ar(n)
/** The word that stands under its number. */
fun unitOf(n: Int, one: String, two: String, few: String, many: String): String = if (n == 1) one else if (n == 2) two else if (n % 100 in 3..10) few else many
