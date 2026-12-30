package org.alerteqaa.maqraa

import android.content.Context
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.animation.core.withInfiniteAnimationFrameNanos
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.json.JSONObject
import java.util.concurrent.ConcurrentHashMap
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

// ───── The landing's own drawings (scripts/art.py), drawn here as curves: sharp at any size, and able to move ─────
class Curve(val path: Path, val fill: Color?, val ink: Color?, val w: Float, val a: Float, val part: Char, val clip: Path?, dash: PathEffect?) { /** Made once: these are drawn thirty times a second. */ val pen = Stroke(w, cap = StrokeCap.Round, join = StrokeJoin.Round, pathEffect = dash) }
class Drawing(val x: Float, val y: Float, val w: Float, val h: Float, val l: List<Curve>)
object Arts {
    private var raw: JSONObject? = null; private val made = ConcurrentHashMap<String, Drawing>()
    @Synchronized private fun all(c: Context) = raw ?: JSONObject(c.assets.open("art.json").bufferedReader().readText()).also { raw = it }
    private fun hex(s: String) = if (s.isEmpty()) null else Color(0xFF000000 or s.drop(1).toLong(16))
    fun of(c: Context, name: String): Drawing? = made[name] ?: runCatching {
        val j = J(all(c).getJSONObject(name)); val b = j["b"].list.map { it.f.toFloat() }; fun path(s: String) = PathParser().parsePathString(s).toPath()
        Drawing(b[0], b[1], b[2], b[3], j["l"].list.map { q -> Curve(path(q["d"].s), hex(q["f"].s), hex(q["s"].s), q["w"].f.toFloat(), if (q["o"].no) 1f else q["o"].f.toFloat(), q["g"].s.firstOrNull() ?: ' ', if (q["c"].no) null else path(q["c"].s), q["h"].list.takeIf { it.size > 1 }?.let { PathEffect.dashPathEffect(floatArrayOf(max(.1f, it[0].f.toFloat()), it[1].f.toFloat())) }) }).also { made[name] = it }
    }.getOrNull()
    fun warm(c: Context) { runCatching { for (n in listOf("sheikh", "teacher", "man", "woman", "n-mushaf", "s-circle")) of(c, n) } }
}
/** In the drawing's own units. [hand] and [nod]: degrees the raised hand and the head turn by; [dip]: how far the head bows. */
fun DrawScope.curves(d: Drawing, hand: Float = 0f, nod: Float = 0f, dip: Float = 0f, from: Int = 0) {
    for (i in from until d.l.size) { val q = d.l[i]
        when { q.part == 'h' && hand != 0f -> withTransform({ rotate(hand, Offset(44f, -122f)) }) { whole(q) }; q.part == 'n' && (nod != 0f || dip != 0f) -> withTransform({ translate(0f, dip); rotate(nod, Offset(0f, -134f)) }) { whole(q) }; else -> whole(q) } }
}
private fun DrawScope.whole(q: Curve) { val c = q.clip; if (c != null) clipPath(c) { bare(q) } else bare(q) }
private fun DrawScope.bare(q: Curve) { val fill = q.fill; val ink = q.ink; if (fill != null) drawPath(q.path, fill, q.a); if (ink != null) drawPath(q.path, ink, q.a, q.pen) }
@Composable fun Art(name: String, modifier: Modifier = Modifier) { val c = LocalContext.current; val d = remember(name) { Arts.of(c, name) } ?: return
    Canvas(modifier.aspectRatio(d.w / d.h, true)) { val k = size.width / d.w; withTransform({ clipRect(); scale(k, k, Offset.Zero); translate(-d.x, -d.y) }) { curves(d) } } }

// ───── A clock for what moves by itself: thirty pictures a second are enough ─────
@Composable fun rememberClock(on: Boolean = true): State<Float> { val t = remember { mutableFloatStateOf(0f) }; LaunchedEffect(on) { if (!on) return@LaunchedEffect; var from = 0L; var last = 0L; val base = t.floatValue; while (true) withInfiniteAnimationFrameNanos { n -> if (from == 0L) from = n; if (n - last > 31_000_000) { last = n; t.floatValue = base + (n - from) / 1e9f } } }; return t }

/** What the arc of voice between them says. */
sealed interface Voice {
    /** The landing's story: he reads, the sheikh hears, corrects, he reads again. */ object Story : Voice
    /** Quiet pulses between two who have not met yet. */ object Rest : Voice
    /** The meeting is open: his voice goes to the one who has not come in, again and again. */ object Call : Voice
    /** The whole arc lit, once, when something is finished. */ object Whole : Voice
    /** Their real voices, each 0..1, as they are now. */ class Real(val reader: () -> Float, val host: () -> Float) : Voice
}
private val HEAD = floatArrayOf(.2f, .5f, .34f, .85f, .18f, .55f, .3f, .7f, .36f, .9f, .62f, 1f, .2f, .5f, .34f, .8f, .6f, .95f)
private val CUT = HEAD + floatArrayOf(.16f, .55f); private val FULL = HEAD + floatArrayOf(1.15f, 1f); private val SAY = floatArrayOf(.34f, .8f, .7f, .9f, .24f, 0f, .4f, .75f, 1.1f, 1f)
private fun env(b: FloatArray, t: Float): Float { var s = 0f; var i = 0; while (i < b.size) { if (t < s) return 0f; if (t < s + b[i]) return b[i + 1] * sin(PI.toFloat() * (t - s) / b[i]).pow(.55f); s += b[i]; i += 2 }; return 0f }
val STORY = listOf("read" to 4.3f, "hear" to 1.3f, "fix" to 4f, "again" to 5.2f, "done" to 3.4f)
private val WHOLE = STORY.map { it.second }.sum()
fun phaseAt(t: Float): Pair<String, Float> { var x = t % WHOLE; for ((n, d) in STORY) { if (x < d) return n to x; x -= d }; return "done" to 0f }
/** The last second of a voice, sampled as it comes, so that it can be seen travelling. */
private class Trail { val a = FloatArray(40); var at = 0; fun put(v: Float) { at = (at + 1) % 40; a[at] = v }; fun ago(s: Float) = a[((at - (s * 30).toInt().coerceIn(0, 38)) % 40 + 40) % 40] }

/**
 * The student and the sheikh on their rugs, and the voice as one arc between them: it leaves the student in purple and comes back green.
 * [f]: women; [host], [guest]: who is really here (a figure not here yet is pale, and for null its rug is empty). What the meeting is comes in the middle.
 * [onSky]: it stands on the sky of a home screen, whose own light takes the place of the glow; [hurry]: the voice runs while the page is asked for again; without [rugs] there is only the arc; when it is not [fresh] the arc is there already, and is not born again.
 */
@Composable fun Scene(f: Boolean, voice: Voice, modifier: Modifier = Modifier, host: Boolean? = true, guest: Boolean? = true, move: Boolean = true, onSky: Boolean = false, hurry: Boolean = false, rugs: Boolean = true, fresh: Boolean = true, middle: @Composable ColumnScope.() -> Unit = {}) {
    val c = LocalContext.current; val sheikh = remember(f) { Arts.of(c, if (f) "teacher" else "sheikh") }; val student = remember(f) { Arts.of(c, if (f) "woman" else "man") }; val clock = rememberClock(move); val born = remember { Animatable(if (move && fresh) 0f else 1f) }
    LaunchedEffect(Unit) { born.animateTo(1f, tween(if (voice === Voice.Whole) 900 else 1100)) }; val a = remember { Trail() }; val b = remember { Trail() }; val night = Shade.night
    val P = if (onSky) Color.White else if (night) Color(0xFFB9AEF6) else Color(0xFF4A3E97); val L = if (onSky) Color.White.copy(alpha = if (night) .26f else .55f) else if (night) Color(0xFF4A3F85) else Color(0xFFD3C9F4); val G = if (onSky) (if (night) Color(0xFF97D77B) else Color(0xFF86CE68)) else if (night) Color(0xFF86CE68) else Color(0xFF5FAA43)
    fun now() = if (move) clock.value else 4f // when nothing may move, one pulse stands still on its way back
    BoxWithConstraints(modifier.fillMaxWidth().aspectRatio(1100f / 740f)) {
        if (onSky) { // three layers: the rugs are drawn once, the two when they stir, only the ticks thirty times a second
            val lean by remember(clock) { derivedStateOf { Math.round(sin(clock.value * 1.65f) * 1.7f * .4f * 6) / 6f } }; val bow by remember(clock) { derivedStateOf { Math.round(max(0f, sin(clock.value * .8f)).pow(6) * 3 * 4) / 4f } }
            if (rugs) Canvas(Modifier.fillMaxSize().graphicsLayer { }) { val k = size.width / 1100f; withTransform({ scale(k, k, Offset.Zero); translate(0f, -44f) }) { rug(RUG_HOST, true); rug(RUG_GUEST, true) } }
            if (rugs) Canvas(Modifier.fillMaxSize().graphicsLayer { }) { val k = size.width / 1100f; withTransform({ scale(k, k, Offset.Zero); translate(0f, -44f) }) { two(sheikh, student, host, guest, 17f, 0f, bow, lean) } }
            Canvas(Modifier.fillMaxSize().graphicsLayer { }) { val k = size.width / 1100f; val t = now(); withTransform({ scale(k, k, Offset.Zero); translate(0f, -44f) }) { arc(voice, "", t, if (hurry) t * 4 else t, born.value, a, b, P, L, G, .06f) } }
        } else Canvas(Modifier.fillMaxSize()) {
            val t = now(); val k = size.width / 1100f; val (phase, x) = if (voice === Voice.Story) phaseAt(t) else "" to t
            if (voice is Voice.Real) { a.put(voice.reader()); b.put(voice.host()) }
            withTransform({ scale(k, k, Offset.Zero); translate(0f, -44f) }) {
                drawCircle(Brush.radialGradient(listOf(Color.White.copy(alpha = if (night) .10f else 1f), Color.White.copy(alpha = if (night) .06f else .7f), Color.White.copy(alpha = 0f)), Offset(550f, 440f), 400f), 400f, Offset(550f, 440f))
                rug(RUG_HOST, false); rug(RUG_GUEST, false)
                val sway = sin(t * 1.65f) * 1.7f; val reads = phase == "read" || phase == "again" || (voice is Voice.Real && a.ago(0f) > .06f); val says = phase == "fix" || phase == "done" || (voice is Voice.Real && b.ago(0f) > .06f)
                val dip = if (phase == "hear") max(0f, sin(x / 1.3f * PI.toFloat() * 2)) * 5 else if (voice === Voice.Rest) max(0f, sin(t * .8f)).pow(6) * 3 else 0f
                two(sheikh, student, host, guest, if (says) sin(t * 5f) * 2.5f else 17f, if (reads) 3f else 0f, dip, if (reads) sway else if (phase == "fix") -4f else sway * .4f)
                arc(voice, phase, x, t, born.value, a, b, P, L, G, .015f)
            }
        }
        Column(Modifier.align(Alignment.TopCenter).padding(top = maxHeight * .17f).widthIn(max = maxWidth * .44f), Arrangement.spacedBy(2.dp), Alignment.CenterHorizontally, content = middle)
    }
}
private fun DrawScope.two(sheikh: Drawing?, student: Drawing?, host: Boolean?, guest: Boolean?, hand: Float, nod: Float, dip: Float, sway: Float) {
    if (sheikh != null && host != null) withTransform({ translate(270f, 668f); scale(1.78f, 1.78f, Offset.Zero) }) { figure(sheikh, host, hand, nod, dip) }
    if (student != null && guest != null) withTransform({ translate(838f, 680f); scale(1.62f, 1.62f, Offset.Zero) }) { figure(student, guest, 0f, sway, 0f) }
}
/** The voice itself: standing strokes from one to the other. [t]: the clock; [x]: how far into this part of the story; under [least] a stroke is at rest. */
private fun DrawScope.arc(voice: Voice, phase: String, x: Float, t: Float, born: Float, a: Trail, b: Trail, P: Color, L: Color, G: Color, least: Float) {
    val n = if (size.width < 460 * density) 53 else 75; val from = 28 * PI.toFloat() / 180; val span = PI.toFloat() - 2 * from
    for (i in 0 until n) { val u = (i + .5f) / n; if (abs(u - .5f) * 2 > born) continue; val g = -(from + u * span); val edge = sin(PI.toFloat() * u).pow(.55f); val back = 1 - u; var h = 0f; var ink = P
        when (voice) {
            Voice.Story -> when (phase) { "read" -> { val s = sin(i * 78.233f + floor(x * 9) * 12.9f) * 43758.547f; h = env(CUT, x - .1f - u * .75f) * (.16f + .84f * (s - floor(s))) }; "again" -> h = env(FULL, x - .1f - u * .75f) * (.68f + .32f * cos(u * 34 - x * 6)); "fix" -> { h = env(SAY, x - .2f - back * .75f) * (.72f + .28f * cos(back * 28 - x * 5)); ink = G }; "done" -> { h = max(exp(-(x * 1.1f - abs(u - .5f) * 2.1f).pow(2) * 16), exp(-((x - .7f) * 1.1f - abs(u - .5f) * 2.1f).pow(2) * 16)) * .85f; ink = G } }
            Voice.Rest -> { val go = (t * .34f) % 2f; h = if (go < 1) exp(-((go * 1.5f - .25f) - u).pow(2) * 46) * .62f else exp(-(((go - 1) * 1.5f - .25f) - back).pow(2) * 46) * .62f; if (go >= 1) ink = G; h = max(h, .035f + .03f * sin(u * 21 + t * 1.4f)) }
            Voice.Call -> { val go = (t * .4f + .02f) % 1f; h = max(.035f + .03f * sin(u * 21 + t * 1.4f), exp(-((go * 1.5f - .25f) - back).pow(2) * 30) * (.72f + .28f * cos(back * 28 - t * 5))); ink = G }
            Voice.Whole -> { h = .22f + .14f * cos(u * 40); ink = G }
            is Voice.Real -> { val s = a.ago(u * .8f) * (.7f + .3f * cos(u * 34 - t * 7)); val r = b.ago(back * .8f) * (.7f + .3f * cos(back * 28 - t * 6)); if (r > s) { h = r; ink = G } else h = s }
        }
        h *= edge; val len = 3.4f + 44 * h; val cx = cos(g); val cy = sin(g); drawLine(if (h < least) L else lerp(L, ink, min(1f, h * 2.4f)), Offset(550 + cx * (384 - len), 462 + cy * (384 - len)), Offset(550 + cx * (384 + len), 462 + cy * (384 + len)), 7.4f, StrokeCap.Round) }
}
private val PALE = Paint(); private val AROUND = Rect(-120f, -245f, 120f, 20f)
private fun DrawScope.figure(d: Drawing, here: Boolean, hand: Float, nod: Float, dip: Float) { if (here) curves(d, hand, nod, dip) else { val c = drawContext.canvas; PALE.alpha = if (Shade.night) .36f else .32f; c.saveLayer(AROUND, PALE); curves(d, hand, 0f, 0f); c.restore() } } // not here yet: the same figure, faint
private class Rug(val x: Float, val y: Float, val rx: Float, val ry: Float, top: Color, foot: Color, val side: Color, val line: Color, shade: Color) {
    val edge = Path().apply { moveTo(x - rx, y); lineTo(x - rx, y + 22); arcTo(Rect(x - rx, y + 22 - ry, x + rx, y + 22 + ry), 180f, -180f, false); lineTo(x + rx, y); close() }
    val fill = Brush.linearGradient(listOf(top, foot), Offset(x - rx, y - ry), Offset(x + rx, y + ry)); val dots = Stroke(2.6f, cap = StrokeCap.Round, pathEffect = PathEffect.dashPathEffect(floatArrayOf(1f, 10f))); val under = shade.copy(alpha = .3f)
}
private val RUG_HOST by lazy { Rug(270f, 664f, 232f, 76f, Color(0xFF86C66D), Color(0xFF5FAA43), Color(0xFF4B8F33), Color(0xFFD9EFCF), Color(0xFF2F6A1C)) }
private val RUG_GUEST by lazy { Rug(838f, 676f, 222f, 72f, Color(0xFF7466CF), Color(0xFF4A3E97), Color(0xFF372C7A), Color(0xFFC9BDF2), Color(0xFF241A5C)) }
private fun DrawScope.rug(r: Rug, onSky: Boolean) {
    drawOval(if (onSky) Color(0x212E226E) else Color(0x1A4A3E97), Offset(r.x - r.rx * .96f, r.y + 52 - r.ry), Size(r.rx * 1.92f, r.ry * 2)); drawPath(r.edge, r.side)
    drawOval(r.fill, Offset(r.x - r.rx, r.y - r.ry), Size(r.rx * 2, r.ry * 2)); drawOval(r.line, Offset(r.x - r.rx + 17, r.y - r.ry + 9), Size(r.rx * 2 - 34, r.ry * 2 - 18), style = r.dots); drawOval(r.under, Offset(r.x - r.rx * .7f, r.y + 8 - r.ry * .4f), Size(r.rx * 1.4f, r.ry * .8f))
}
private val SAYS = mapOf("read" to ("تقرأ من مكانك" to "تقرئين من بيتك"), "hear" to ("يسمعك شيخك" to "تسمعك معلّمتك"), "fix" to ("قِف بالألف، ومُدّها حركتين" to "قفي بالألف، ومُدّيها حركتين"), "again" to ("تُعيدها بين يديه" to "تُعيدينها بين يديها"), "done" to ("أحسنت، تقبّل الله منك" to "أحسنتِ، تقبّل الله منكِ"))
/** The landing's opening, whole: the verse between them and what is happening said in a word. */
@Composable fun Story(f: Boolean, modifier: Modifier = Modifier) { val clock = rememberClock(); val phase by remember { derivedStateOf { phaseAt(clock.value).first } }
    Scene(f, Voice.Story, modifier) { androidx.compose.material3.Text("وَرَتِّلِ ٱلْقُرْءَانَ\nتَرْتِيلًا", color = Purple, textAlign = TextAlign.Center, style = TextStyle(fontFamily = Hafs, fontSize = 21.sp, lineHeight = 35.sp)); Box(Modifier.clip(CircleShape).background(if (phase == "fix" || phase == "done") Leafy else Paper).padding(horizontal = 12.dp, vertical = 3.dp)) { val (m, w) = SAYS[phase]!!; Txt(if (f) w else m, T.labelSmall, if (phase == "fix" || phase == "done") Color.White else Purple, lines = 1) } } }

/** A voice as a row of standing lines; [level] 0..1 is how strong it is now. */
@Composable fun Wave(level: () -> Float, modifier: Modifier = Modifier, on: Boolean = true, color: Color = Green, n: Int = 27) { val clock = rememberClock(on); val rest = Tint2
    Canvas(modifier) { val t = clock.value; val v = if (on) level().coerceIn(0f, 1f) else 0f; val w = size.width / n; for (i in 0 until n) { val u = (i + .5f) / n; val far = 1 - abs(u - .5f) * 2; val h = (.10f + (.12f + .88f * v) * far.pow(.8f) * (.45f + .55f * abs(sin(i * 1.7f + t * 6.2f)) * (if (on) 1f else .3f))).coerceIn(.08f, 1f) * size.height; drawLine(if (on) color else rest, Offset(w * (i + .5f), (size.height - h) / 2), Offset(w * (i + .5f), (size.height + h) / 2), w * .46f, StrokeCap.Round) } } }
/** Something finished: small dots of the two colours rise once around it, and settle. */
@Composable fun Joy(key: Any = Unit, content: @Composable () -> Unit) { val a = remember(key) { Animatable(0f) }; LaunchedEffect(key) { a.animateTo(1f, tween(1700)) }
    Box(contentAlignment = Alignment.Center) { Canvas(Modifier.matchParentSize()) { val t = a.value; if (t > 0f && t < 1f) for (i in 0 until 34) { val r = (sin(i * 91.7f) * 43758.5f).let { it - floor(it) }; val q = (sin(i * 37.3f) * 15731.7f).let { it - floor(it) }; val g = (i / 34f) * 2 * PI.toFloat() + r; val far = size.minDimension * (.32f + .5f * r) * (1 - (1 - t).pow(3)); drawCircle(listOf(Color(0xFF5FAA43), Color(0xFF6A5CC2), Color(0xFFB7DDA6), Color(0xFFC9BDF2))[i % 4], (3f + 4f * q) * density * (1 - t * .55f), Offset(center.x + cos(g) * far, center.y + sin(g) * far * .8f + t * t * 34 * density), alpha = (1 - t).pow(.7f)) } }; content() } }
