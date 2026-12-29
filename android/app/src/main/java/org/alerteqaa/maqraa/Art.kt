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
class Curve(val path: Path, val fill: Color?, val ink: Color?, val w: Float, val a: Float, val part: Char, val clip: Path?, val dash: PathEffect?)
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
fun DrawScope.curves(d: Drawing, hand: Float = 0f, nod: Float = 0f, dip: Float = 0f) {
    fun one(q: Curve) { q.fill?.let { drawPath(q.path, it, q.a) }; q.ink?.let { drawPath(q.path, it, q.a, Stroke(q.w, cap = StrokeCap.Round, join = StrokeJoin.Round, pathEffect = q.dash)) } }
    for (q in d.l) { val say = { if (q.clip != null) clipPath(q.clip) { one(q) } else one(q) }
        when { q.part == 'h' && hand != 0f -> withTransform({ rotate(hand, Offset(44f, -122f)) }) { say() }; q.part == 'n' && (nod != 0f || dip != 0f) -> withTransform({ translate(0f, dip); rotate(nod, Offset(0f, -134f)) }) { say() }; else -> say() } }
}
@Composable fun Art(name: String, modifier: Modifier = Modifier) { val c = LocalContext.current; val d = remember(name) { Arts.of(c, name) } ?: return
    Canvas(modifier.aspectRatio(d.w / d.h, true)) { val k = size.width / d.w; withTransform({ clipRect(); scale(k, k, Offset.Zero); translate(-d.x, -d.y) }) { curves(d) } } }

// ───── A clock for what moves by itself: thirty pictures a second are enough ─────
@Composable fun rememberClock(on: Boolean = true): State<Float> { val t = remember { mutableFloatStateOf(0f) }; LaunchedEffect(on) { if (!on) return@LaunchedEffect; var from = 0L; var last = 0L; val base = t.floatValue; while (true) withInfiniteAnimationFrameNanos { n -> if (from == 0L) from = n; if (n - last > 31_000_000) { last = n; t.floatValue = base + (n - from) / 1e9f } } }; return t }

/** What the arc of voice between them says. */
sealed interface Voice {
    /** The landing's story: he reads, the sheikh hears, corrects, he reads again. */ object Story : Voice
    /** Quiet pulses between two who have not met yet. */ object Rest : Voice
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
 * [f]: women; [him], [her]: who is really here (a figure not here yet is pale). What the meeting is comes in the middle.
 */
@Composable fun Scene(f: Boolean, voice: Voice, modifier: Modifier = Modifier, host: Boolean = true, guest: Boolean = true, move: Boolean = true, middle: @Composable ColumnScope.() -> Unit = {}) {
    val c = LocalContext.current; val sheikh = remember(f) { Arts.of(c, if (f) "teacher" else "sheikh") }; val student = remember(f) { Arts.of(c, if (f) "woman" else "man") }; val clock = rememberClock(move); val born = remember { Animatable(if (move) 0f else 1f) }
    LaunchedEffect(Unit) { born.animateTo(1f, tween(1100)) }; val a = remember { Trail() }; val b = remember { Trail() }; val night = Shade.night; val P = if (night) Color(0xFFB9AEF6) else Color(0xFF4A3E97); val L = if (night) Color(0xFF4A3F85) else Color(0xFFD3C9F4); val G = if (night) Color(0xFF86CE68) else Color(0xFF5FAA43)
    BoxWithConstraints(modifier.fillMaxWidth().aspectRatio(1100f / 740f)) {
        Canvas(Modifier.fillMaxSize()) {
            val t = clock.value; val k = size.width / 1100f; val (phase, x) = if (voice === Voice.Story) phaseAt(t) else "" to t
            if (voice is Voice.Real) { a.put(voice.reader()); b.put(voice.host()) }
            withTransform({ scale(k, k, Offset.Zero); translate(0f, -44f) }) {
                drawCircle(Brush.radialGradient(listOf(Color.White.copy(alpha = if (night) .10f else 1f), Color.White.copy(alpha = if (night) .06f else .7f), Color.White.copy(alpha = 0f)), Offset(550f, 440f), 400f), 400f, Offset(550f, 440f))
                rug(270f, 664f, 232f, 76f, Color(0xFF86C66D), Color(0xFF5FAA43), Color(0xFF4B8F33), Color(0xFFD9EFCF), Color(0xFF2F6A1C)); rug(838f, 676f, 222f, 72f, Color(0xFF7466CF), Color(0xFF4A3E97), Color(0xFF372C7A), Color(0xFFC9BDF2), Color(0xFF241A5C))
                val sway = sin(t * 1.65f) * 1.7f; val reads = phase == "read" || phase == "again" || (voice is Voice.Real && a.ago(0f) > .06f); val says = phase == "fix" || phase == "done" || (voice is Voice.Real && b.ago(0f) > .06f)
                val dip = if (phase == "hear") max(0f, sin(x / 1.3f * PI.toFloat() * 2)) * 5 else if (voice === Voice.Rest) max(0f, sin(t * .8f)).pow(6) * 3 else 0f
                sheikh?.let { d -> withTransform({ translate(270f, 668f); scale(1.78f, 1.78f, Offset.Zero) }) { figure(d, host, if (says) sin(t * 5f) * 2.5f else 17f, if (reads) 3f else 0f, dip) } }
                student?.let { d -> withTransform({ translate(838f, 680f); scale(1.62f, 1.62f, Offset.Zero) }) { figure(d, guest, 0f, if (reads) sway else if (phase == "fix") -4f else sway * .4f, 0f) } }
                val n = if (size.width < 460 * density) 53 else 75; val from = 28 * PI.toFloat() / 180; val span = PI.toFloat() - 2 * from
                for (i in 0 until n) { val u = (i + .5f) / n; if (abs(u - .5f) * 2 > born.value) continue; val g = -(from + u * span); val edge = sin(PI.toFloat() * u).pow(.55f); val back = 1 - u; var h = 0f; var ink = P
                    when (voice) {
                        Voice.Story -> when (phase) { "read" -> { val s = sin(i * 78.233f + floor(x * 9) * 12.9f) * 43758.547f; h = env(CUT, x - .1f - u * .75f) * (.16f + .84f * (s - floor(s))) }; "again" -> h = env(FULL, x - .1f - u * .75f) * (.68f + .32f * cos(u * 34 - x * 6)); "fix" -> { h = env(SAY, x - .2f - back * .75f) * (.72f + .28f * cos(back * 28 - x * 5)); ink = G }; "done" -> { for (s in listOf(0f, .7f)) h = max(h, exp(-((x - s) * 1.1f - abs(u - .5f) * 2.1f).pow(2) * 16) * .85f); ink = G } }
                        Voice.Rest -> { val go = (t * .34f) % 2f; h = if (go < 1) exp(-((go * 1.5f - .25f) - u).pow(2) * 46) * .62f else exp(-(((go - 1) * 1.5f - .25f) - back).pow(2) * 46) * .62f; if (go >= 1) ink = G; h = max(h, .035f + .03f * sin(u * 21 + t * 1.4f)) }
                        is Voice.Real -> { val s = a.ago(u * .8f) * (.7f + .3f * cos(u * 34 - t * 7)); val r = b.ago(back * .8f) * (.7f + .3f * cos(back * 28 - t * 6)); if (r > s) { h = r; ink = G } else h = s }
                    }
                    h *= edge; val len = 3.4f + 44 * h; val cx = cos(g); val cy = sin(g); drawLine(if (h < .015f) L else lerp(L, ink, min(1f, h * 2.4f)), Offset(550 + cx * (384 - len), 462 + cy * (384 - len)), Offset(550 + cx * (384 + len), 462 + cy * (384 + len)), 7.4f, StrokeCap.Round) }
            }
        }
        Column(Modifier.align(Alignment.TopCenter).padding(top = maxHeight * .17f).widthIn(max = maxWidth * .44f), Arrangement.spacedBy(2.dp), Alignment.CenterHorizontally, content = middle)
    }
}
private fun DrawScope.figure(d: Drawing, here: Boolean, hand: Float, nod: Float, dip: Float) { if (here) curves(d, hand, nod, dip) else { val c = drawContext.canvas; c.saveLayer(Rect(-120f, -245f, 120f, 20f), Paint().apply { alpha = if (Shade.night) .36f else .32f }); curves(d, hand, 0f, 0f); c.restore() } } // not here yet: the same figure, faint
private fun DrawScope.rug(x: Float, y: Float, rx: Float, ry: Float, top: Color, foot: Color, side: Color, line: Color, shade: Color) {
    drawOval(Color(0xFF4A3E97).copy(alpha = .1f), Offset(x - rx * .96f, y + 52 - ry), Size(rx * 1.92f, ry * 2)); drawPath(Path().apply { moveTo(x - rx, y); lineTo(x - rx, y + 22); arcTo(Rect(x - rx, y + 22 - ry, x + rx, y + 22 + ry), 180f, -180f, false); lineTo(x + rx, y); close() }, side)
    drawOval(Brush.linearGradient(listOf(top, foot), Offset(x - rx, y - ry), Offset(x + rx, y + ry)), Offset(x - rx, y - ry), Size(rx * 2, ry * 2)); drawOval(line, Offset(x - rx + 17, y - ry + 9), Size(rx * 2 - 34, ry * 2 - 18), style = Stroke(2.6f, cap = StrokeCap.Round, pathEffect = PathEffect.dashPathEffect(floatArrayOf(1f, 10f)))); drawOval(shade.copy(alpha = .3f), Offset(x - rx * .7f, y + 8 - ry * .4f), Size(rx * 1.4f, ry * .8f))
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
