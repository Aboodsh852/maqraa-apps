package org.alerteqaa.maqraa

import android.graphics.Color as AColor
import android.os.SystemClock
import android.view.HapticFeedbackConstants
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.*
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay

// ───── The logo's two colours on pale lavender by day, and on deep violet by night ─────
object Shade {
    /** 0 day always, 1 like the phone, 2 night always. */
    var mode by mutableIntStateOf(0); var phone by mutableStateOf(false)
    val night get() = mode == 2 || (mode == 1 && phone)
    fun choose(m: Int) { mode = m; Api.plain.edit().putInt("shade", m).apply() }
}
private fun two(day: Long, night: Long) = Color(if (Shade.night) night else day)
/** Ink: words and drawings. What white is written on is [Solid] or [Leafy]. */
val Purple get() = two(0xFF4A3E97, 0xFFE9E5FF); val Green get() = two(0xFF5FAA43, 0xFF97D77B)
val Solid get() = two(0xFF4A3E97, 0xFF6C5FC8); val Leafy = Color(0xFF5FAA43)
val Paper get() = two(0xFFFFFFFF, 0xFF221B4A); val Ground get() = two(0xFFF8F6FE, 0xFF140F2E); val Hair get() = two(0xFFECE7FB, 0xFF362D68)
val Wash get() = two(0xFFE6F4DF, 0xFF264029); val Tint get() = two(0xFFF3EFFD, 0xFF2D2559); val Tint2 get() = two(0xFFE2DAF8, 0xFF403675)
val PurpleFill get() = Brush.verticalGradient(listOf(Color(0xFF6A5CC2), Color(0xFF4A3E97))); val GreenFill get() = Brush.verticalGradient(listOf(Color(0xFF78C45C), Color(0xFF5FAA43)))
val HeroFill get() = if (Shade.night) Brush.linearGradient(listOf(Color(0xFF2A2159), Color(0xFF221B4A), Color(0xFF213A2E)), Offset(900f, 0f), Offset(0f, 900f)) else Brush.linearGradient(listOf(Color.White, Color(0xFFF4F0FE), Color(0xFFE8F5E1)), Offset(900f, 0f), Offset(0f, 900f))
val Plex = FontFamily(Font(R.font.plex_regular), Font(R.font.plex_medium, FontWeight.Medium), Font(R.font.plex_semibold, FontWeight.SemiBold), Font(R.font.plex_bold, FontWeight.Bold))
val Hafs = FontFamily(Font(R.font.kfgqpc_hafs))
private fun st(z: Float, size: Int, line: Int, w: FontWeight = FontWeight.Normal) = TextStyle(fontFamily = Plex, fontSize = (size * z).sp, lineHeight = (line * z).sp, fontWeight = w, textDirection = TextDirection.Rtl)

@Composable
fun MaqraaTheme(content: @Composable () -> Unit) {
    val base = if (Shade.night) darkColorScheme() else lightColorScheme(); val z = if (Ease.on) 1.15f else 1f
    MaterialTheme(
        colorScheme = base.copy(primary = Solid, onPrimary = Color.White, primaryContainer = Tint2, onPrimaryContainer = Purple, secondary = Leafy, onSecondary = Color.White, secondaryContainer = Wash, onSecondaryContainer = Purple, tertiary = Green, background = Ground, onBackground = Purple, surface = Ground, onSurface = Purple, surfaceVariant = Tint, onSurfaceVariant = Purple, surfaceContainer = Paper, surfaceContainerLow = Paper, surfaceContainerHigh = Paper, surfaceContainerHighest = Tint, outline = two(0xFFB8B0E3, 0xFF6A5DB5), outlineVariant = Hair, error = Purple, onError = Color.White, inverseSurface = Solid, inverseOnSurface = Color.White),
        typography = Typography(displaySmall = st(z, 30, 43, FontWeight.Bold), headlineMedium = st(z, 25, 37, FontWeight.Bold), headlineSmall = st(z, 22, 33, FontWeight.Bold), titleLarge = st(z, 19, 29, FontWeight.Bold), titleMedium = st(z, 16, 25, FontWeight.SemiBold), titleSmall = st(z, 14, 22, FontWeight.SemiBold), bodyLarge = st(z, 16, 27), bodyMedium = st(z, 15, 25), bodySmall = st(z, 13, 21), labelLarge = st(z, 15, 22, FontWeight.SemiBold), labelMedium = st(z, 13, 19, FontWeight.SemiBold), labelSmall = st(z, 12, 17, FontWeight.SemiBold)),
        shapes = Shapes(small = RoundedCornerShape(14.dp), medium = RoundedCornerShape(20.dp), large = RoundedCornerShape(26.dp), extraLarge = RoundedCornerShape(32.dp)), content = content)
}
val T @Composable get() = MaterialTheme.typography

/** On a page of the new kind nothing has a box of its own: type, air, and a hair between rows. In a sheet, in the room and before signing in the pieces keep their cards. */
val LocalPage = compositionLocalOf { false }

// ───── Light and depth ─────
/** One wide shadow of the logo's purple, as if the light came from above; at night, none. */
fun Modifier.soft(r: Dp = 28.dp, color: Color = Color(0xFF4A3E97), a: Float = .15f, blur: Dp = 24.dp, dy: Dp = 13.dp) = drawBehind {
    if (Shade.night && color == Color(0xFF4A3E97)) return@drawBehind
    drawIntoCanvas { c ->
        val p = Paint(); val f = p.asFrameworkPaint(); f.color = AColor.TRANSPARENT; f.setShadowLayer(blur.toPx(), 0f, dy.toPx(), color.copy(alpha = a).toArgb())
        val x = 9.dp.toPx(); if (size.width > x * 3) c.drawRoundRect(x, 10.dp.toPx(), size.width - x, size.height, r.toPx(), r.toPx(), p)
    }
}
/** The screen's own air: lavender from above, a breath of green below. */
fun Modifier.air() = drawWithCache {
    val night = Shade.night; val a = if (night) Color(0xFF2B2160) else Color(0xFFE6DEFC); val b = if (night) Color(0xFF17301F) else Color(0xFFE4F3DC)
    val one = Brush.radialGradient(listOf(a, a.copy(alpha = 0f)), Offset(size.width * .1f, -size.height * .04f), size.width * 1.15f); val two = Brush.radialGradient(listOf(b, b.copy(alpha = 0f)), Offset(size.width * .95f, size.height * 1.02f), size.width * .95f); val g = Ground
    onDrawBehind { drawRect(g); drawRect(one); drawRect(two) }
}
/** The deep card: a violet night with a green glow at its foot and rings of sound. */
fun Modifier.deep() = drawWithCache {
    val base = Brush.linearGradient(listOf(Color(0xFF5B4DB1), Color(0xFF4A3E97), Color(0xFF3C317F)), Offset(size.width, 0f), Offset(0f, size.height))
    val moon = Brush.radialGradient(listOf(Color(0xFF7C6FD2), Color(0x007C6FD2)), Offset(size.width * .94f, 0f), size.width * .75f); val leaf = Brush.radialGradient(listOf(Color(0x735FAA43), Color(0x005FAA43)), Offset(0f, size.height), size.width * .55f)
    onDrawBehind { drawRect(base); drawRect(moon); drawRect(leaf); for (i in 1..7) drawCircle(Color.White.copy(alpha = .10f - i * .011f), i * 36.dp.toPx(), Offset(size.width * .04f, size.height * 1.02f), style = Stroke(1.2.dp.toPx())) }
}
@Composable fun Modifier.press(src: MutableInteractionSource, to: Float = .975f): Modifier { val down by src.collectIsPressedAsState(); val s by animateFloatAsState(if (down) to else 1f, spring(.55f, 700f), label = ""); return scale(s) }

// ───── Entering: the cards of a page rise one after another, once ─────
class Opening(/** How long the first of them waits, in milliseconds. */ val wait: Long = 0) { private val at = SystemClock.uptimeMillis(); var n = 0; val fresh get() = SystemClock.uptimeMillis() - at < 1200 && n < 9 }
val LocalOpening = compositionLocalOf<Opening?> { null }
@Composable fun Enter(content: @Composable () -> Unit) {
    val o = LocalOpening.current; val i = remember { if (o != null && o.fresh) o.n++ else -1 }; if (i < 0) { content(); return }
    val a = remember { Animatable(0f) }; LaunchedEffect(Unit) { delay((o?.wait ?: 0L) + i * 48L); a.animateTo(1f, tween(460, easing = CubicBezierEasing(.2f, .8f, .2f, 1f))) }
    Column(Modifier.fillMaxWidth().graphicsLayer { alpha = a.value; translationY = (1 - a.value) * 26.dp.toPx() }) { content() }
}

// ───── Words and drawings ─────
val EXTRA = mapOf(
    "moon" to "M19.5 14.2 C18.4 14.7 17.2 15 16 15 C11.6 15 8 11.4 8 7 C8 5.8 8.3 4.6 8.8 3.5 C5.7 4.9 3.5 8 3.5 11.6 C3.5 16.5 7.5 20.5 12.4 20.5 C15.6 20.5 18.2 17.4 19.5 14.2 Z",
    "flame" to "M12 3.2 C12.6 6.4 17.5 8.6 17.5 14 C17.5 17.4 15 20.4 12 20.4 C9 20.4 6.5 17.9 6.5 14.6 C6.5 12.4 7.6 10.9 8.7 9.8 C9 11.2 9.8 12 10.7 12.2 C10.1 9 10.6 5.6 12 3.2 Z",
    "chart" to "M4 20 L20 20 M7 16.5 L7 11 M12 16.5 L12 5.5 M17 16.5 L17 8.5",
    "speed" to "M4.5 16.5 C3.8 15.2 3.5 14 3.5 12.6 C3.5 7.9 7.3 4.6 12 4.6 C16.7 4.6 20.5 7.9 20.5 12.6 C20.5 14 20.2 15.2 19.5 16.5 M12 13 L15.6 9",
    "sleep" to "M5.5 6 L12.5 6 L5.5 14 L12.5 14 M15 12 L19.5 12 L15 17.5 L19.5 17.5",
    "undo" to "M8.5 5 L4.5 9 L8.5 13 M4.8 9 L14.5 9 C17.5 9 19.5 11.2 19.5 14 C19.5 16.8 17.5 19 14.5 19 L9 19",
    "tiles" to "M13.6 4 L18.6 4 C19.7 4 20.6 4.9 20.6 6 L20.6 8.6 C20.6 9.7 19.7 10.6 18.6 10.6 L13.6 10.6 C12.5 10.6 11.6 9.7 11.6 8.6 L11.6 6 C11.6 4.9 12.5 4 13.6 4 Z M5.4 4 L6.8 4 C7.9 4 8.8 4.9 8.8 6 L8.8 8.6 C8.8 9.7 7.9 10.6 6.8 10.6 L5.4 10.6 C4.3 10.6 3.4 9.7 3.4 8.6 L3.4 6 C3.4 4.9 4.3 4 5.4 4 Z M8.6 13.6 L15.4 13.6 C16.5 13.6 17.4 14.5 17.4 15.6 L17.4 18.2 C17.4 19.3 16.5 20.2 15.4 20.2 L8.6 20.2 C7.5 20.2 6.6 19.3 6.6 18.2 L6.6 15.6 C6.6 14.5 7.5 13.6 8.6 13.6 Z",
    "path" to "M6 19.5 C4.6 19.5 3.5 18.4 3.5 17 C3.5 15.6 4.6 14.5 6 14.5 L17.5 14.5 C19.2 14.5 20.5 13.2 20.5 11.5 C20.5 9.8 19.2 8.5 17.5 8.5 L7 8.5 M9.5 6 L7 8.5 L9.5 11",
)
private val paths = HashMap<String, Path>()
@Composable
fun Icon(name: String, size: Dp = 22.dp, tint: Color = LocalContentColor.current, weight: Float = 1.8f, about: String = "", modifier: Modifier = Modifier) {
    val p = remember(name) { paths.getOrPut(name) { PathParser().parsePathString(ICONS[name] ?: EXTRA[name] ?: "").toPath() } }
    Canvas(modifier.size(size).let { if (about.isEmpty()) it else it.semantics { contentDescription = about } }) { scale(this.size.width / 24f, Offset.Zero) { drawPath(p, tint, style = Stroke(weight, cap = StrokeCap.Round, join = StrokeJoin.Round)) } }
}
@Composable fun Txt(t: String, style: TextStyle = T.bodyMedium, color: Color = Color.Unspecified, align: TextAlign? = null, lines: Int = Int.MAX_VALUE, modifier: Modifier = Modifier) = Text(t, modifier, color, style = style, textAlign = align, maxLines = lines, overflow = TextOverflow.Ellipsis)
/** A word of the title in green, over the landing's own stroke of the pen. */
@Composable fun Penned(t: String, style: TextStyle = T.displaySmall) { val a = remember { Animatable(0f) }; LaunchedEffect(Unit) { delay(350); a.animateTo(1f, tween(700)) }; val c = Green
    Text(t, Modifier.drawBehind { val y = size.height * 1.03f; val w = size.width * a.value; val r = size.width; if (w > 1) { val p = Path().apply { moveTo(r, y - 2.dp.toPx()); quadraticTo(r - w / 2, y - 7.dp.toPx(), r - w, y - 1.dp.toPx()) }; val q = Path().apply { moveTo(r - w * .12f, y + 4.dp.toPx()); quadraticTo(r - w * .5f, y, r - w * .82f, y + 4.dp.toPx()) }; val s = Stroke(2.6.dp.toPx(), cap = StrokeCap.Round); drawPath(p, c, style = s); drawPath(q, c.copy(alpha = .55f), style = s) } }, c, style = style, maxLines = 1, overflow = TextOverflow.Ellipsis) }

@Composable
fun rememberTap(): () -> Unit { val v = LocalView.current; return { v.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP) } }

/** A second touch right after the first is the same touch: what it did is not done twice. */
@Composable fun once(act: () -> Unit): () -> Unit { val last = remember { longArrayOf(-1000L) }; return { val now = SystemClock.uptimeMillis(); if (now - last[0] > 400) { last[0] = now; act() } } }

enum class Look { Main, Go, Soft, Light, Line }
@Composable
fun Btn(text: String, look: Look = Look.Main, icon: String = "", wide: Boolean = true, small: Boolean = false, on: Boolean = true, modifier: Modifier = Modifier, act: () -> Unit) {
    // on a page the one green deed has the look of the sky's own: white stands on green only where it is large and bold
    if (LocalPage.current && look == Look.Go && on && !small) { SeamBtn(SkyAct(text, icon, act = act), modifier, wide = wide); return }
    val src = remember { MutableInteractionSource() }; val tap = rememberTap(); val go = once(act); val filled = on && (look == Look.Main || look == Look.Go); val shape = CircleShape; val r = if (small) 22.dp else 28.dp
    val base = modifier.then(if (wide) Modifier.fillMaxWidth() else Modifier).press(src, .97f).then(if (filled) Modifier.soft(r, if (look == Look.Go) Leafy else Color(0xFF4A3E98), .42f, 14.dp, 7.dp) else Modifier).clip(shape)
    val page = LocalPage.current; val fill = when { !on -> base.background(Tint); page && look == Look.Soft -> base.background(SkyTint2); page && look != Look.Main && look != Look.Go -> base.border(1.4.dp, SkyTint2, shape); look == Look.Main -> base.background(PurpleFill); look == Look.Go -> base.background(GreenFill); look == Look.Soft -> base.background(Tint); else -> base.background(Paper).border(1.3.dp, Hair, shape) }
    Row(fill.then(if (filled) Modifier.drawBehind { drawRoundRect(Color.White.copy(alpha = .20f), Offset(size.height * .3f, 1.2.dp.toPx()), Size(maxOf(0f, size.width - size.height * .6f), 1.3.dp.toPx()), CornerRadius(3f)) } else Modifier).clickable(src, ripple(), on, role = Role.Button) { tap(); go() }.heightIn(min = if (small) 44.dp else 55.dp).padding(horizontal = if (small) 15.dp else 22.dp, vertical = 8.dp), Arrangement.spacedBy(9.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
        val c = if (filled) Color.White else if (on) Purple else Purple.copy(alpha = .5f)
        if (icon.isNotEmpty()) Icon(icon, if (small) 18.dp else 21.dp, c)
        Txt(text, if (small) T.labelLarge else T.titleMedium, c, TextAlign.Center, modifier = Modifier.weight(1f, false))
    }
}
@Composable fun Link(text: String, icon: String = "", color: Color = Green, on: Boolean = true, act: () -> Unit) = Row(Modifier.clip(CircleShape).clickable(on, role = Role.Button, onClick = act).heightIn(min = 44.dp).padding(horizontal = 8.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { if (icon.isNotEmpty()) Icon(icon, 18.dp, color); Txt(text, T.labelLarge, color) }
@Composable fun Round(icon: String, about: String, on: Boolean = true, fill: Color = Paper, tint: Color = Purple, size: Dp = 44.dp, act: () -> Unit) { val src = remember { MutableInteractionSource() }; Box(Modifier.press(src, .9f).size(size).clip(CircleShape).background(if (on) fill else fill.copy(alpha = .5f)).then(if (fill == Paper) Modifier.border(1.dp, Hair, CircleShape) else Modifier).clickable(src, ripple(), on, role = Role.Button, onClick = act), Alignment.Center) { Icon(icon, 21.dp, if (on) tint else tint.copy(alpha = .4f), about = about) } }
@Composable
fun Chip(text: String, on: Boolean = false, icon: String = "", enabled: Boolean = true, act: () -> Unit) {
    val bg by animateColorAsState(if (on) Solid else Paper, label = ""); val fg by animateColorAsState(if (on) Color.White else Purple, label = "")
    Surface(act, Modifier.heightIn(min = 42.dp).then(if (on) Modifier.semantics { selected = true } else Modifier), enabled, CircleShape, bg, fg, border = if (on) null else androidx.compose.foundation.BorderStroke(1.dp, Hair)) { Row(Modifier.padding(horizontal = 15.dp, vertical = 8.dp), Arrangement.spacedBy(7.dp), Alignment.CenterVertically) { if (icon.isNotEmpty()) Icon(icon, 17.dp); Txt(text, T.labelLarge) } }
}
@Composable fun Pill(text: String, fill: Color = Tint, color: Color = Purple, icon: String = "") = Row(Modifier.clip(CircleShape).background(fill).padding(horizontal = 11.dp, vertical = 4.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { if (icon.isNotEmpty()) Icon(icon, 15.dp, color); Txt(text, T.labelMedium, color) }
@Composable fun Rate(r: Int) { if (r in 1..4) if (LocalPage.current) EndWord(RATING[r]!!) else Pill(RATING[r]!!, if (r == 4) Wash else if (r == 3) Tint2 else Tint, if (r == 4) Green else Purple) }
@Composable fun Ava(name: String, f: Boolean = false, size: Dp = 46.dp) = Box(Modifier.size(size).clip(CircleShape).background(if (Shade.night) Brush.linearGradient(listOf(Tint2, Tint)) else if (f) Brush.linearGradient(listOf(Color(0xFFEFF9E9), Color(0xFFD3EBC5))) else Brush.linearGradient(listOf(Color(0xFFF0ECFD), Color(0xFFDCD3F8)))), Alignment.Center) { Text(initial(name), color = Purple, style = T.titleLarge.copy(fontSize = (size.value * .4f).sp)) }
@Composable fun Ico(name: String, green: Boolean = false, size: Dp = 44.dp) = Box(Modifier.size(size).clip(if (LocalPage.current) CircleShape else RoundedCornerShape(size * .34f)).background(if (green) Wash else Tint), Alignment.Center) { Icon(name, size * .5f, if (green) Green else Purple) }

// ───── Cards ─────
/** On a page: a column and no more. [box]: it keeps its card there too, for a paper that is shared. */
@Composable fun Card(pad: Dp = 18.dp, act: (() -> Unit)? = null, modifier: Modifier = Modifier, box: Boolean = false, content: @Composable ColumnScope.() -> Unit) {
    if (LocalPage.current && !box) { Column(modifier.fillMaxWidth().reach(act).padding(vertical = if (act != null) 4.dp else 0.dp), Arrangement.spacedBy(9.dp), content = content); return }
    val src = remember { MutableInteractionSource() }; val shape = RoundedCornerShape(28.dp); val m = modifier.fillMaxWidth().then(if (act != null) Modifier.press(src) else Modifier).soft().clip(shape).background(Paper).border(1.dp, Hair, shape)
    Column((if (act != null) m.clickable(src, ripple(), onClick = act) else m).padding(pad), Arrangement.spacedBy(11.dp), content = content)
}
@Composable fun Hero(content: @Composable ColumnScope.() -> Unit) { if (LocalPage.current) { Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(9.dp), content = content); return }; val shape = RoundedCornerShape(32.dp); Column(Modifier.fillMaxWidth().soft(32.dp).clip(shape).background(HeroFill).border(1.dp, Hair, shape).padding(21.dp), Arrangement.spacedBy(13.dp), content = content) }
@Composable fun Deep(content: @Composable ColumnScope.() -> Unit) = CompositionLocalProvider(LocalContentColor provides Color.White) { Column(Modifier.fillMaxWidth().soft(32.dp, a = .42f, blur = 26.dp, dy = 15.dp).clip(RoundedCornerShape(32.dp)).deep().padding(21.dp), Arrangement.spacedBy(12.dp), content = content) }
@Composable fun Head(title: String, sub: String = "", icon: String = "", green: Boolean = false, end: @Composable () -> Unit = {}) = if (LocalPage.current) Column(Modifier.fillMaxWidth()) { Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Txt(title, face(19f, 28f, FontWeight.Bold), modifier = Modifier.weight(1f).semantics { heading() }); end() }; if (sub.isNotEmpty()) Txt(sub, face(14f, 21f)) } else Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { if (icon.isNotEmpty()) Ico(icon, green); Column(Modifier.weight(1f)) { Txt(title, T.titleLarge); if (sub.isNotEmpty()) Txt(sub, T.bodySmall) }; end() }
@Composable fun Line(title: String, sub: String = "", icon: String = "", green: Boolean = false, ava: String = "", f: Boolean = false, act: (() -> Unit)? = null, end: @Composable () -> Unit = { if (act != null) Icon("next", 17.dp) }) = if (LocalPage.current) PageLine(title, sub, act, { if (ava.isNotEmpty()) Ava(ava, f) else if (icon.isNotEmpty()) Ico(icon, green) }, end = end) else
    Row(Modifier.fillMaxWidth().reach(act).heightIn(min = 60.dp).padding(vertical = 7.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { if (ava.isNotEmpty()) Ava(ava, f) else if (icon.isNotEmpty()) Ico(icon, green); Column(Modifier.weight(1f)) { Txt(title, T.titleMedium); if (sub.isNotEmpty()) Txt(sub, T.bodySmall) }; end() }
/** A row of a page: what leads it, its words, and one thing at its end. [mark]: a green dot before the title, for what is new; [hold]: what a long touch does, and [holding] says it. */
@Composable fun PageLine(title: String, sub: String = "", act: (() -> Unit)? = null, lead: @Composable () -> Unit = { }, mark: Boolean = false, hold: (() -> Unit)? = null, holding: String? = null, end: @Composable () -> Unit = { if (act != null) Icon("next", 17.dp) }) = Row(Modifier.fillMaxWidth().reach(act, hold = hold, holding = holding).heightIn(min = 66.dp).padding(vertical = 8.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) { lead(); Column(Modifier.weight(1f)) { if (mark) Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) { Box(Modifier.size(8.dp).clip(CircleShape).background(Settled).semantics { contentDescription = "جديد" }); Txt(title, face(16.5f, 25f, FontWeight.SemiBold)) } else Txt(title, face(16.5f, 25f, FontWeight.SemiBold)); if (sub.isNotEmpty()) Txt(sub, face(14f, 20f)) }; end() }
/** A quiet word at the end of a heading. */
@Composable fun EndNote(t: String) { if (t.isNotEmpty()) Txt(t, face(14f, 20f, FontWeight.Medium)) }
/** The word at the end of a row. */
@Composable fun EndWord(t: String) { if (t.isNotEmpty()) Txt(t, face(13.5f, 20f, FontWeight.SemiBold)) }
@Composable fun Sep() = HorizontalDivider(color = Hair)
@Composable fun <X> Rows(list: List<X>, row: @Composable (X) -> Unit) = Column { list.forEachIndexed { i, x -> if (i > 0) Sep(); row(x) } }
@Composable fun Note(t: String) = if (LocalPage.current) Quote(t) else Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp, 22.dp, 22.dp, 7.dp)).background(Wash).padding(15.dp)) { Txt(t, T.bodyLarge) }
@Composable fun Alert(t: String, icon: String = "") = Row(if (LocalPage.current) Modifier.fillMaxWidth() else Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(Tint).padding(14.dp), Arrangement.spacedBy(10.dp)) { if (icon.isNotEmpty()) Icon(icon, 19.dp); Txt(t, T.bodyMedium) }
private val PICTURE = mapOf("mushaf" to "n-mushaf", "bookmark" to "n-mushaf", "calendar" to "s-circle", "talk" to "s-note", "bell" to "s-note", "horn" to "s-note", "people" to "n-room", "inbox" to "s-form", "table" to "s-form", "star" to "s-scroll", "voice" to "n-headset")
@Composable fun Empty(icon: String, title: String, sub: String = "") = Column(Modifier.fillMaxWidth().padding(vertical = 12.dp), Arrangement.spacedBy(9.dp), Alignment.CenterHorizontally) {
    val p = PICTURE[icon]; if (p != null) Art(p, Modifier.size(if (LocalPage.current) 190.dp else 132.dp)) else if (icon == "check") Done(82.dp) else Box(Modifier.size(70.dp).clip(CircleShape).background(Wash), Alignment.Center) { Icon(icon, 31.dp, Green) }
    Txt(title, T.titleLarge, align = TextAlign.Center); if (sub.isNotEmpty()) Txt(sub, align = TextAlign.Center) }
/** A ring that closes, then a tick. */
@Composable fun Done(size: Dp = 82.dp) { val a = remember { Animatable(0f) }; LaunchedEffect(Unit) { delay(120); a.animateTo(1f, tween(950, easing = CubicBezierEasing(.3f, .7f, .2f, 1f))) }; val c = Green; val w = Wash
    Canvas(Modifier.size(size)) { val u = this.size.width; drawCircle(w); drawArc(c, -90f, -360f * minOf(1f, a.value / .62f), false, Offset(u * .05f, u * .05f), Size(u * .9f, u * .9f), style = Stroke(u * .055f, cap = StrokeCap.Round)); val t = ((a.value - .5f) / .5f).coerceIn(0f, 1f)
        if (t > 0) { val p = Path().apply { moveTo(u * .33f, u * .52f); val k = minOf(1f, t / .4f); lineTo(u * (.33f + .12f * k), u * (.52f + .12f * k)); if (t > .4f) { val q = (t - .4f) / .6f; lineTo(u * (.45f + .24f * q), u * (.64f - .26f * q)) } }; drawPath(p, c, style = Stroke(u * .07f, cap = StrokeCap.Round, join = StrokeJoin.Round)) } } }
/** While we wait: the shape of what is coming, with light passing over it. */
@Composable fun Wait(error: Throwable? = null, again: () -> Unit = {}) = if (error != null) Card { Empty("refresh", say(error)); Btn(g("أعد المحاولة", "أعيدي المحاولة"), Look.Soft, act = again) } else {
    val x by rememberInfiniteTransition(label = "").animateFloat(0f, 1f, infiniteRepeatable(tween(1300, easing = LinearEasing)), label = ""); val a = Tint; val b = if (Shade.night) Tint2 else Color(0xFFFBFAFF)
    fun Modifier.shine() = drawWithCache { val w = size.width; onDrawBehind { drawRect(Brush.linearGradient(listOf(a, b, a), Offset(w * (1.6f - x * 2.6f) - w * .3f, 0f), Offset(w * (1.6f - x * 2.6f) + w * .3f, w * .12f))) } }
    if (LocalPage.current) Column(Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = "لحظة…" }, Arrangement.spacedBy(24.dp)) { listOf(.62f, .5f, .7f, .44f).forEach { u -> Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) { Box(Modifier.size(46.dp).clip(CircleShape).shine()); Column(Modifier.weight(1f), Arrangement.spacedBy(9.dp)) { Box(Modifier.fillMaxWidth(u).height(15.dp).clip(CircleShape).shine()); Box(Modifier.fillMaxWidth(u * .62f).height(12.dp).clip(CircleShape).shine()) } } } }
    else Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(13.dp)) { Box(Modifier.fillMaxWidth().height(118.dp).clip(RoundedCornerShape(28.dp)).shine()); Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) { Box(Modifier.size(46.dp).clip(CircleShape).shine()); Column(Modifier.weight(1f), Arrangement.spacedBy(9.dp)) { Box(Modifier.fillMaxWidth(.72f).height(15.dp).clip(CircleShape).shine()); Box(Modifier.fillMaxWidth(.44f).height(12.dp).clip(CircleShape).shine()) } } }
}

// ───── Measures ─────
@Composable fun Meter(v: Float, green: Boolean = true) { var on by remember { mutableStateOf(false) }; LaunchedEffect(Unit) { on = true }; val x by animateFloatAsState(if (on) v.coerceIn(0f, 1f) else 0f, tween(800, easing = CubicBezierEasing(.2f, .8f, .2f, 1f)), label = ""); Box(Modifier.fillMaxWidth().height(if (LocalPage.current) 8.dp else 9.dp).clip(CircleShape).background(if (LocalContentColor.current == Color.White) Color.White.copy(alpha = .18f) else Tint2)) { Box(Modifier.fillMaxWidth(x).fillMaxHeight().clip(CircleShape).background(if (LocalPage.current) SolidColor(if (green) Settled else Solid) else if (green) GreenFill else PurpleFill)) } }
/** How much of it is done, as a ring; what is inside says it in words. */
@Composable fun Ring(v: Float, size: Dp = 72.dp, weight: Dp = 8.dp, color: Color = Green, track: Color = if (LocalContentColor.current == Color.White) Color.White.copy(alpha = .18f) else Tint2, content: @Composable BoxScope.() -> Unit = {}) { var on by remember { mutableStateOf(false) }; LaunchedEffect(Unit) { on = true }; val x by animateFloatAsState(if (on) v.coerceIn(0f, 1f) else 0f, tween(1100, easing = CubicBezierEasing(.2f, .8f, .2f, 1f)), label = "")
    Box(Modifier.size(size).drawBehind { val w = weight.toPx(); val s = Size(this.size.width - w, this.size.height - w); val o = Offset(w / 2, w / 2); drawArc(track, 0f, 360f, false, o, s, style = Stroke(w)); if (x > .002f) drawArc(color, -90f, -360f * x, false, o, s, style = Stroke(w, cap = StrokeCap.Round)) }, Alignment.Center, content = content) }
/** A number that counts itself up when first seen. */
@Composable fun Count(n: Int, style: TextStyle = T.headlineSmall, color: Color = Color.Unspecified, end: String = "") { val a = remember { Animatable(0f) }; LaunchedEffect(n) { a.animateTo(n.toFloat(), tween(850, easing = CubicBezierEasing(.2f, .8f, .2f, 1f))) }; Txt(ar(Math.round(a.value)) + end, style, color, lines = 1) }
/** Columns side by side, the last one lit. */
@Composable fun Bars(l: List<Pair<String, Int>>, height: Dp = 112.dp, lit: Int = l.size - 1) { val top = maxOf(1, l.maxOfOrNull { it.second } ?: 1); var on by remember { mutableStateOf(false) }; LaunchedEffect(Unit) { on = true }
    BoxWithConstraints(Modifier.fillMaxWidth()) { val room = (maxWidth - 6.dp * (l.size - 1)) / maxOf(1, l.size); val word = held(12f, 17f, FontWeight.SemiBold, 1.4f)
        Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(6.dp), Alignment.Bottom) { l.forEachIndexed { i, (t, n) -> val h by animateFloatAsState(if (on) n / top.toFloat() else 0f, tween(700, i * 35, CubicBezierEasing(.2f, .8f, .2f, 1f)), label = ""); Column(Modifier.weight(1f).clearAndSetSemantics { contentDescription = "$t: ${ar(n)}" }, Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) { OneLine(if (n > 0) ar(n) else "", word, Purple, room); Box(Modifier.width(10.dp).height(10.dp + (height - 10.dp) * h).clip(CircleShape).background(if (i == lit) Settled else SkyTint2)); OneLine(t, word, Purple, room) } } } } }

// ───── Arranging ─────
@OptIn(ExperimentalLayoutApi::class) @Composable fun Wrap(content: @Composable FlowRowScope.() -> Unit) = FlowRow(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp), Arrangement.spacedBy(8.dp), content = content)
@Composable fun Side(content: @Composable RowScope.() -> Unit) = Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), Arrangement.spacedBy(8.dp), Alignment.CenterVertically, content)
@Composable fun Two(a: @Composable (Modifier) -> Unit, b: @Composable (Modifier) -> Unit) = Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(9.dp), Alignment.CenterVertically) { a(Modifier.weight(1f)); b(Modifier.weight(1f)) }
/** One of a few: the white seat slides to what is chosen. On a page it is a capsule, as on the seam. */
@Composable fun <X> Seg(list: List<Pair<X, String>>, value: X, pick: (X) -> Unit) = BoxWithConstraints(Modifier.fillMaxWidth().clip(RoundedCornerShape(if (LocalPage.current) 23.dp else 21.dp)).background(Tint).padding(4.dp)) { val high = if (LocalPage.current) 38.dp else 42.dp; val r = if (LocalPage.current) 19.dp else 17.dp; val ink = LocalContentColor.current
    val w = maxWidth / list.size; val i = list.indexOfFirst { it.first == value }; val x by animateDpAsState(w * maxOf(0, i), spring(.8f, 500f), label = ""); val tap = rememberTap()
    if (i >= 0) Box(Modifier.offset(x = x).width(w).height(high).padding(horizontal = 1.5.dp).soft(r, a = .2f, blur = 8.dp, dy = 3.dp).clip(RoundedCornerShape(r)).background(if (Shade.night) Solid else Color.White))
    Row(Modifier.fillMaxWidth()) { list.forEach { (k, label) -> val on = k == value; Box(Modifier.weight(1f).height(high).clip(RoundedCornerShape(r)).clickable(role = Role.Tab) { tap(); pick(k) }.semantics { selected = on }, Alignment.Center) { OneLine(label, if (on) T.labelLarge.copy(fontWeight = FontWeight.Bold) else T.labelLarge, if (on && Shade.night) Color.White else ink, w - 10.dp) } } }
}
/** Choices side by side, [cols] in a row. */
@Composable fun <X> Tiles(list: List<Pair<X, String>>, cols: Int, on: (X) -> Boolean, pick: (X) -> Unit) = Column(verticalArrangement = Arrangement.spacedBy(8.dp)) { val tap = rememberTap(); list.chunked(cols).forEach { row -> Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp)) { row.forEach { (k, label) -> val sel = on(k); val bg by animateColorAsState(if (sel) Solid else Tint, label = ""); val src = remember { MutableInteractionSource() }; Box(Modifier.weight(1f).press(src).heightIn(min = 52.dp).clip(RoundedCornerShape(20.dp)).background(bg).clickable(src, ripple()) { tap(); pick(k) }.semantics { selected = sel }.padding(8.dp), Alignment.Center) { Txt(label, T.labelLarge, if (sel) Color.White else Purple, TextAlign.Center) } }; repeat(cols - row.size) { Spacer(Modifier.weight(1f)) } } } }
/** A row that is turned on and off, the whole of it one thing for a finger and for who listens to the screen. */
private fun Modifier.flips(on: Boolean, enabled: Boolean, role: Role, set: (Boolean) -> Unit): Modifier = bleed(10.dp).clip(RoundedCornerShape(18.dp)).toggleable(on, enabled, role, set).padding(horizontal = 10.dp)
/** The switch itself, its seat of one size whether on or off. Without [set] the row around it is what is touched. */
@Composable fun Flip(on: Boolean, enabled: Boolean = true, modifier: Modifier = Modifier, set: ((Boolean) -> Unit)?) = Switch(on, set, modifier, thumbContent = { Spacer(Modifier.size(SwitchDefaults.IconSize)) }, enabled = enabled, colors = SwitchDefaults.colors(checkedTrackColor = Leafy, checkedThumbColor = Color.White, uncheckedTrackColor = Tint2, uncheckedBorderColor = Color.Transparent, uncheckedThumbColor = Color.White))
@Composable fun Toggle(title: String, sub: String = "", on: Boolean, enabled: Boolean = true, icon: String = "", set: (Boolean) -> Unit) = Row(Modifier.fillMaxWidth().flips(on, enabled, Role.Switch, set).heightIn(min = if (LocalPage.current) 66.dp else 54.dp).padding(vertical = 6.dp), Arrangement.spacedBy(if (LocalPage.current) 14.dp else 12.dp), Alignment.CenterVertically) { if (icon.isNotEmpty()) Ico(icon); Column(Modifier.weight(1f)) { Txt(title, if (LocalPage.current) face(16.5f, 25f, FontWeight.SemiBold) else T.titleMedium); if (sub.isNotEmpty()) Txt(sub, if (LocalPage.current) face(14f, 20f) else T.bodySmall) }; Flip(on, enabled, set = null) }
@Composable fun Check(title: String, sub: String = "", on: Boolean, set: (Boolean) -> Unit) { val tap = rememberTap(); Row(Modifier.fillMaxWidth().flips(on, true, Role.Checkbox) { tap(); set(it) }.heightIn(min = if (LocalPage.current) 60.dp else 52.dp).padding(vertical = 5.dp), Arrangement.spacedBy(if (LocalPage.current) 14.dp else 12.dp), Alignment.CenterVertically) { Tick(on); Column(Modifier.weight(1f)) { Txt(title, if (LocalPage.current) face(16.5f, 25f, FontWeight.SemiBold) else T.titleMedium); if (sub.isNotEmpty()) Txt(sub, if (LocalPage.current) face(14f, 20f) else T.bodySmall) } } }
@Composable fun Tick(on: Boolean, size: Dp = 27.dp) { val a by animateFloatAsState(if (on) 1f else 0f, spring(.55f, 600f), label = ""); val edge = if (Shade.night) Color(0xFF6A5DB5) else Color(0xFFC3BAEA); Canvas(Modifier.size(size)) { val u = this.size.width; drawCircle(edge, u / 2 - 1.dp.toPx(), style = Stroke(1.8.dp.toPx())); if (a > .01f) { drawCircle(Leafy, u / 2 * a.coerceAtMost(1.08f)); val p = Path().apply { moveTo(u * .29f, u * .52f); lineTo(u * .44f, u * .67f); lineTo(u * .72f, u * .36f) }; drawPath(p, Color.White.copy(alpha = a.coerceIn(0f, 1f)), style = Stroke(u * .1f, cap = StrokeCap.Round, join = StrokeJoin.Round)) } } }
/** [say]: a microphone at its end writes what is spoken. Long fields have it by themselves. */
@Composable fun Field(label: String, value: String, set: (String) -> Unit, max: Int = 200, lines: Int = 1, type: KeyboardType = KeyboardType.Text, ltr: Boolean = false, look: VisualTransformation = VisualTransformation.None, hint: String = "", say: Boolean = lines > 1, end: (@Composable () -> Unit)? = null) =
    OutlinedTextField(value, { if (it.length <= max) set(it) }, Modifier.fillMaxWidth(), label = { Txt(label, T.bodyMedium) }, placeholder = if (hint.isEmpty()) null else ({ Txt(hint) }), minLines = lines, singleLine = lines == 1, visualTransformation = look, trailingIcon = end ?: if (say && Ear.able) ({ Dictate(value) { set(it.take(max)) } }) else null, keyboardOptions = KeyboardOptions(keyboardType = type), textStyle = T.bodyLarge.copy(textDirection = if (ltr) TextDirection.Ltr else TextDirection.ContentOrRtl, textAlign = TextAlign.Start), shape = RoundedCornerShape(20.dp), colors = OutlinedTextFieldDefaults.colors(unfocusedContainerColor = Tint, focusedContainerColor = Paper, unfocusedBorderColor = Color.Transparent))
@OptIn(ExperimentalMaterial3Api::class) @Composable
fun <X> Pick(label: String, list: List<Pair<X, String>>, value: X, modifier: Modifier = Modifier, pick: (X) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Row(modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(Tint).clickable { open = true }.padding(16.dp, 9.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Column(Modifier.weight(1f)) { Txt(label, T.bodySmall, lines = 1); Txt(list.firstOrNull { it.first == value }?.second ?: g("اختر", "اختاري"), T.titleMedium, lines = 1) }; Icon("down", 16.dp) }
    if (open) ModalBottomSheet({ open = false }, containerColor = Paper, contentColor = Purple) { val i = list.indexOfFirst { it.first == value }; var find by remember { mutableStateOf("") }; val shown = if (find.isBlank()) list else list.filter { Quran.plain(find.trim()) in Quran.plain(it.second) }
        if (list.size > 40) Box(Modifier.padding(horizontal = 16.dp)) { Field(g("ابحث", "ابحثي"), find, { find = it }) }
        androidx.compose.foundation.lazy.LazyColumn(Modifier.fillMaxWidth().padding(horizontal = 14.dp), androidx.compose.foundation.lazy.rememberLazyListState(maxOf(0, i - 3))) { items(shown.size) { n -> val (k, t) = shown[n]; Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(if (k == value) Tint else Color.Transparent).clickable { pick(k); open = false }.padding(16.dp, 13.dp)) { Txt(t, T.titleMedium, modifier = Modifier.weight(1f)); if (k == value) Icon("check", 18.dp, Green, 2.6f) } } } }
}
@OptIn(ExperimentalMaterial3Api::class) @Composable
fun Sheet(title: String, sub: String = "", close: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val s = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ModalBottomSheet(close, sheetState = s, containerColor = Paper, contentColor = Purple, shape = RoundedCornerShape(topStart = 34.dp, topEnd = 34.dp), scrimColor = Color(0xFF17123A).copy(alpha = .46f), dragHandle = { Box(Modifier.padding(top = 12.dp, bottom = 10.dp).size(44.dp, 5.dp).clip(CircleShape).background(Tint2)) }) { Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).imePadding().padding(horizontal = 19.dp).padding(bottom = 26.dp), Arrangement.spacedBy(13.dp)) { Column { Txt(title, T.headlineSmall); if (sub.isNotEmpty()) Txt(sub, T.bodyMedium) }; CompositionLocalProvider(LocalPage provides false) { content() } } }
}
class Asking(val title: String, val text: String, val yes: String, val act: () -> Unit)
@Composable fun Ask(a: Asking?, close: () -> Unit) { if (a != null) AlertDialog(close, { TextButton(once { close(); a.act() }) { Txt(a.yes, T.labelLarge) } }, dismissButton = { TextButton(close) { Txt("رجوع", T.labelLarge) } }, title = { Txt(a.title, T.titleLarge) }, text = { Txt(a.text) }, containerColor = Paper, titleContentColor = Purple, textContentColor = Purple) }

/** Days on the phone's own calendar. Every date is a day of Amman. */
@OptIn(ExperimentalMaterial3Api::class) @Composable
fun DateField(label: String, at: Long?, modifier: Modifier = Modifier, set: (Long) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Row(modifier.clip(RoundedCornerShape(20.dp)).background(Tint).clickable { open = true }.padding(15.dp, 10.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) { Icon("calendar", 20.dp); Column { Txt(label, T.bodySmall); Txt(if (at == null) g("اختر يومًا", "اختاري يومًا") else "${DAYS[weekDay(at, AMMAN)]} ${dayMonth(at + 12 * HOUR)}", T.titleMedium) } }
    if (open) { val s = rememberDatePickerState(at?.plus(AMMAN) ?: System.currentTimeMillis()); DatePickerDialog({ open = false }, { TextButton({ s.selectedDateMillis?.let { set(it - AMMAN) }; open = false }) { Txt(g("اختره", "اختاريه"), T.labelLarge) } }, colors = DatePickerDefaults.colors(containerColor = Paper)) { DatePicker(s, colors = DatePickerDefaults.colors(containerColor = Paper)) } }
}
@OptIn(ExperimentalMaterial3Api::class) @Composable
fun TimeField(minute: Int, set: (Int) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box(Modifier.clip(RoundedCornerShape(15.dp)).background(Tint).clickable { open = true }.padding(13.dp, 9.dp)) { Txt(if (minute == 1440) "١٢ ليلًا" else minutesClock(minute), T.labelLarge) }
    if (open) TimeDialog(minute, { open = false }, set)
}
@OptIn(ExperimentalMaterial3Api::class) @Composable
fun TimeDialog(minute: Int, close: () -> Unit, set: (Int) -> Unit) { val s = rememberTimePickerState(minute / 60 % 24, minute % 60, false); AlertDialog(close, { TextButton({ set(s.hour * 60 + s.minute); close() }) { Txt(g("اختره", "اختاريه"), T.labelLarge) } }, text = { TimePicker(s) }, containerColor = Paper) }
@Composable fun Toast() {
    val t = App.toast; LaunchedEffect(t) { if (t != null) { delay(if (t.second) 5200 else 3400); if (App.toast === t) App.toast = null } }
    var last by remember { mutableStateOf(t) }; if (t != null) last = t
    AnimatedVisibility(t != null, enter = fadeIn() + slideInVertically(spring(.7f, 420f)) { it }, exit = fadeOut() + slideOutVertically { it / 2 }) { last?.let { (text, warn) -> Row(Modifier.padding(14.dp).soft(24.dp, Color(0xFF241A5C), .4f, 18.dp, 9.dp).clip(RoundedCornerShape(24.dp)).background(Solid).padding(15.dp, 13.dp), Arrangement.spacedBy(11.dp), Alignment.CenterVertically) { Box(Modifier.size(30.dp).clip(CircleShape).background(if (warn) Color.White.copy(alpha = .18f) else Leafy), Alignment.Center) { Icon(if (warn) "bell-off" else "check", 17.dp, Color.White, 2.4f) }; Txt(text, T.titleMedium, Color.White) } } }
}
