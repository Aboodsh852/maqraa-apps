package org.alerteqaa.maqraa

import android.view.HapticFeedbackConstants
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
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
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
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
import kotlinx.coroutines.launch

// ───── The logo's two colours, exactly, on pale lavender ground ─────
val Purple = Color(0xFF4A3E97); val Green = Color(0xFF5FAA43)
val Wash = Color(0xFFE9F5E3); val Tint = Color(0xFFF1EFFA); val Tint2 = Color(0xFFE4E0F4); val Ground = Color(0xFFF6F5FB); val Hair = Color(0xFFECE9F5)
val PurpleFill = Brush.verticalGradient(listOf(Color(0xFF5B4DB3), Purple)); val GreenFill = Brush.verticalGradient(listOf(Color(0xFF6DB953), Green))
val DeepFill = Brush.linearGradient(listOf(Color(0xFF5F51B8), Purple, Color(0xFF41358A)))
val HeroFill = Brush.linearGradient(listOf(Color.White, Color(0xFFF5F3FC), Wash), start = Offset(900f, 0f), end = Offset(0f, 900f))
val Plex = FontFamily(Font(R.font.plex_regular), Font(R.font.plex_medium, FontWeight.Medium), Font(R.font.plex_semibold, FontWeight.SemiBold), Font(R.font.plex_bold, FontWeight.Bold))
val Hafs = FontFamily(Font(R.font.kfgqpc_hafs))
private fun st(size: Int, line: Int, w: FontWeight = FontWeight.Normal) = TextStyle(fontFamily = Plex, fontSize = size.sp, lineHeight = line.sp, fontWeight = w, textDirection = TextDirection.Rtl)

@Composable
fun MaqraaTheme(content: @Composable () -> Unit) = MaterialTheme(
    colorScheme = lightColorScheme(primary = Purple, onPrimary = Color.White, primaryContainer = Tint2, onPrimaryContainer = Purple, secondary = Green, onSecondary = Color.White, secondaryContainer = Wash, onSecondaryContainer = Purple, tertiary = Green, background = Ground, onBackground = Purple, surface = Ground, onSurface = Purple, surfaceVariant = Tint, onSurfaceVariant = Purple, surfaceContainer = Color.White, surfaceContainerLow = Color.White, surfaceContainerHigh = Color.White, surfaceContainerHighest = Tint, outline = Color(0xFFB8B0E3), outlineVariant = Hair, error = Purple, onError = Color.White, inverseSurface = Purple, inverseOnSurface = Color.White),
    typography = Typography(displaySmall = st(30, 42, FontWeight.Bold), headlineMedium = st(25, 37, FontWeight.Bold), headlineSmall = st(22, 33, FontWeight.Bold), titleLarge = st(19, 29, FontWeight.Bold), titleMedium = st(16, 25, FontWeight.SemiBold), titleSmall = st(14, 22, FontWeight.SemiBold), bodyLarge = st(16, 27), bodyMedium = st(15, 25), bodySmall = st(13, 21), labelLarge = st(15, 22, FontWeight.SemiBold), labelMedium = st(13, 19, FontWeight.SemiBold), labelSmall = st(12, 17, FontWeight.SemiBold)),
    shapes = Shapes(small = RoundedCornerShape(14.dp), medium = RoundedCornerShape(20.dp), large = RoundedCornerShape(26.dp), extraLarge = RoundedCornerShape(30.dp)), content = content)
val T @Composable get() = MaterialTheme.typography

private val paths = HashMap<String, Path>()
@Composable
fun Icon(name: String, size: Dp = 22.dp, tint: Color = LocalContentColor.current, weight: Float = 1.8f, about: String = "", modifier: Modifier = Modifier) {
    val p = remember(name) { paths.getOrPut(name) { PathParser().parsePathString(ICONS[name] ?: "").toPath() } }
    Canvas(modifier.size(size).let { if (about.isEmpty()) it else it.semantics { contentDescription = about } }) { scale(this.size.width / 24f, Offset.Zero) { drawPath(p, tint, style = Stroke(weight, cap = StrokeCap.Round, join = StrokeJoin.Round)) } }
}
@Composable fun Txt(t: String, style: TextStyle = T.bodyMedium, color: Color = Color.Unspecified, align: TextAlign? = null, lines: Int = Int.MAX_VALUE, modifier: Modifier = Modifier) = Text(t, modifier, color, style = style, textAlign = align, maxLines = lines, overflow = TextOverflow.Ellipsis)

@Composable
fun rememberTap(): () -> Unit { val v = LocalView.current; return { v.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP) } }

enum class Look { Main, Go, Soft, Light, Line }
@Composable
fun Btn(text: String, look: Look = Look.Main, icon: String = "", wide: Boolean = true, small: Boolean = false, on: Boolean = true, modifier: Modifier = Modifier, act: () -> Unit) {
    val src = remember { MutableInteractionSource() }; val down by src.collectIsPressedAsState(); val s by animateFloatAsState(if (down) .97f else 1f, spring(.5f), label = ""); val tap = rememberTap()
    val shape = RoundedCornerShape(if (small) 14.dp else 18.dp); val filled = on && (look == Look.Main || look == Look.Go)
    val base = modifier.then(if (wide) Modifier.fillMaxWidth() else Modifier).scale(s).then(if (filled) Modifier.shadow(6.dp, shape, spotColor = if (look == Look.Go) Green else Purple, ambientColor = Color.Transparent) else Modifier).clip(shape)
    val fill = when { !on -> base.background(Tint); look == Look.Main -> base.background(PurpleFill); look == Look.Go -> base.background(GreenFill); look == Look.Soft -> base.background(Tint); else -> base.background(Color.White) }
    Row(fill.clickable(src, ripple(), on, role = Role.Button) { tap(); act() }.heightIn(min = if (small) 44.dp else 54.dp).padding(horizontal = if (small) 14.dp else 20.dp, vertical = 8.dp), Arrangement.spacedBy(9.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
        val c = if (filled) Color.White else Purple
        if (icon.isNotEmpty()) Icon(icon, if (small) 18.dp else 21.dp, c)
        Txt(text, if (small) T.labelLarge else T.titleMedium, c, TextAlign.Center, modifier = Modifier.weight(1f, false))
    }
}
@Composable fun Link(text: String, icon: String = "", color: Color = Green, on: Boolean = true, act: () -> Unit) = Row(Modifier.clip(RoundedCornerShape(12.dp)).clickable(on, role = Role.Button, onClick = act).heightIn(min = 44.dp).padding(horizontal = 6.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { if (icon.isNotEmpty()) Icon(icon, 18.dp, color); Txt(text, T.labelLarge, color) }
@Composable fun Round(icon: String, about: String, on: Boolean = true, fill: Color = Color.White, tint: Color = Purple, size: Dp = 44.dp, act: () -> Unit) = Box(Modifier.size(size).clip(CircleShape).background(if (on) fill else fill.copy(alpha = .5f)).clickable(on, role = Role.Button, onClick = act), Alignment.Center) { Icon(icon, 21.dp, if (on) tint else tint.copy(alpha = .45f), about = about) }
@Composable
fun Chip(text: String, on: Boolean = false, icon: String = "", enabled: Boolean = true, act: () -> Unit) {
    val bg by animateColorAsState(if (on) Purple else Color.White, label = ""); val fg by animateColorAsState(if (on) Color.White else Purple, label = "")
    Surface(act, Modifier.heightIn(min = 42.dp), enabled, CircleShape, bg, fg, border = if (on) null else androidx.compose.foundation.BorderStroke(1.dp, Hair)) { Row(Modifier.padding(horizontal = 15.dp, vertical = 8.dp), Arrangement.spacedBy(7.dp), Alignment.CenterVertically) { if (icon.isNotEmpty()) Icon(icon, 17.dp); Txt(text, T.labelLarge) } }
}
@Composable fun Pill(text: String, fill: Color = Tint, color: Color = Purple, icon: String = "") = Row(Modifier.clip(CircleShape).background(fill).padding(horizontal = 11.dp, vertical = 4.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { if (icon.isNotEmpty()) Icon(icon, 15.dp, color); Txt(text, T.labelMedium, color) }
@Composable fun Rate(r: Int) { if (r in 1..4) Pill(RATING[r]!!, if (r == 4) Wash else if (r == 3) Tint2 else Tint, if (r == 4) Green else Purple) }
@Composable fun Ava(name: String, f: Boolean = false, size: Dp = 46.dp) = Box(Modifier.size(size).clip(CircleShape).background(if (f) Brush.linearGradient(listOf(Color(0xFFEEF8E8), Color(0xFFD7EDCA))) else Brush.linearGradient(listOf(Color(0xFFEFEDFA), Color(0xFFE2DEF3)))), Alignment.Center) { Text(initial(name), color = Purple, style = T.titleLarge.copy(fontSize = (size.value * .4f).sp)) }
@Composable fun Ico(name: String, green: Boolean = false, size: Dp = 44.dp) = Box(Modifier.size(size).clip(RoundedCornerShape(15.dp)).background(if (green) Wash else Tint), Alignment.Center) { Icon(name, 22.dp, if (green) Green else Purple) }

@Composable fun Card(pad: Dp = 18.dp, act: (() -> Unit)? = null, modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    val m = modifier.fillMaxWidth().shadow(5.dp, RoundedCornerShape(26.dp), spotColor = Purple.copy(alpha = .35f), ambientColor = Color.Transparent).clip(RoundedCornerShape(26.dp)).background(Color.White)
    Column((if (act != null) m.clickable(onClick = act) else m).padding(pad), Arrangement.spacedBy(11.dp), content = content)
}
@Composable fun Hero(content: @Composable ColumnScope.() -> Unit) = Column(Modifier.fillMaxWidth().shadow(8.dp, RoundedCornerShape(30.dp), spotColor = Purple.copy(alpha = .4f), ambientColor = Color.Transparent).clip(RoundedCornerShape(30.dp)).background(HeroFill).padding(21.dp), Arrangement.spacedBy(13.dp), content = content)
@Composable fun Deep(content: @Composable ColumnScope.() -> Unit) = CompositionLocalProvider(LocalContentColor provides Color.White) {
    Column(Modifier.fillMaxWidth().shadow(12.dp, RoundedCornerShape(30.dp), spotColor = Purple, ambientColor = Color.Transparent).clip(RoundedCornerShape(30.dp)).background(DeepFill).rings().padding(21.dp), Arrangement.spacedBy(12.dp), content = content)
}
/** Circles of sound in the corner of the meeting's card. */
private fun Modifier.rings() = drawBehind { for (i in 1..6) drawCircle(Color.White.copy(alpha = .11f - i * .013f), i * 34.dp.toPx(), Offset(0f, size.height), style = Stroke(1.3.dp.toPx())) }
@Composable fun Head(title: String, sub: String = "", icon: String = "", green: Boolean = false, end: @Composable () -> Unit = {}) = Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { if (icon.isNotEmpty()) Ico(icon, green); Column(Modifier.weight(1f)) { Txt(title, T.titleLarge); if (sub.isNotEmpty()) Txt(sub, T.bodySmall) }; end() }
@Composable fun Line(title: String, sub: String = "", icon: String = "", green: Boolean = false, ava: String = "", f: Boolean = false, act: (() -> Unit)? = null, end: @Composable () -> Unit = { if (act != null) Icon("next", 17.dp) }) =
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).then(if (act != null) Modifier.clickable(onClick = act) else Modifier).heightIn(min = 58.dp).padding(vertical = 7.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { if (ava.isNotEmpty()) Ava(ava, f) else if (icon.isNotEmpty()) Ico(icon, green); Column(Modifier.weight(1f)) { Txt(title, T.titleMedium); if (sub.isNotEmpty()) Txt(sub, T.bodySmall) }; end() }
@Composable fun Sep() = HorizontalDivider(color = Hair)
@Composable fun <X> Rows(list: List<X>, row: @Composable (X) -> Unit) = Column { list.forEachIndexed { i, x -> if (i > 0) Sep(); row(x) } }
@Composable fun Note(t: String) = Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp, 20.dp, 20.dp, 6.dp)).background(Wash).padding(15.dp)) { Txt(t, T.bodyLarge) }
@Composable fun Alert(t: String, icon: String = "") = Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(Tint).padding(14.dp), Arrangement.spacedBy(10.dp)) { if (icon.isNotEmpty()) Icon(icon, 19.dp); Txt(t, T.bodyMedium) }
@Composable fun Empty(icon: String, title: String, sub: String = "") = Column(Modifier.fillMaxWidth().padding(vertical = 14.dp), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) { Box(Modifier.size(66.dp).clip(CircleShape).background(Wash), Alignment.Center) { Icon(icon, 30.dp, Green) }; Txt(title, T.titleLarge, align = TextAlign.Center); if (sub.isNotEmpty()) Txt(sub, align = TextAlign.Center) }
@Composable fun Wait(error: Throwable? = null, again: () -> Unit = {}) = if (error != null) Card { Empty("refresh", say(error)); Btn("أعد المحاولة", Look.Soft, act = again) } else Box(Modifier.fillMaxWidth().height(170.dp), Alignment.Center) { CircularProgressIndicator(strokeWidth = 3.dp, trackColor = Tint2) }
@Composable fun Meter(v: Float, green: Boolean = true) { val x by animateFloatAsState(v.coerceIn(0f, 1f), label = ""); Box(Modifier.fillMaxWidth().height(8.dp).clip(CircleShape).background(Tint)) { Box(Modifier.fillMaxWidth(x).fillMaxHeight().clip(CircleShape).background(if (green) GreenFill else PurpleFill)) } }
@OptIn(ExperimentalLayoutApi::class) @Composable fun Wrap(content: @Composable FlowRowScope.() -> Unit) = FlowRow(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp), Arrangement.spacedBy(8.dp), content = content)
@Composable fun Side(content: @Composable RowScope.() -> Unit) = Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), Arrangement.spacedBy(8.dp), Alignment.CenterVertically, content)
@Composable fun Two(a: @Composable (Modifier) -> Unit, b: @Composable (Modifier) -> Unit) = Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(9.dp), Alignment.CenterVertically) { a(Modifier.weight(1f)); b(Modifier.weight(1f)) }
@Composable fun <X> Seg(list: List<Pair<X, String>>, value: X, pick: (X) -> Unit) = Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(Tint).padding(4.dp), Arrangement.spacedBy(3.dp)) {
    list.forEach { (k, label) -> val on = k == value; val bg by animateColorAsState(if (on) Color.White else Color.Transparent, label = ""); Box(Modifier.weight(1f).heightIn(min = 42.dp).clip(RoundedCornerShape(14.dp)).background(bg).clickable(role = Role.Tab) { pick(k) }.padding(horizontal = 4.dp, vertical = 8.dp), Alignment.Center) { Txt(label, if (on) T.labelLarge.copy(fontWeight = FontWeight.Bold) else T.labelLarge, align = TextAlign.Center, lines = 1) } }
}
/** Choices side by side, [cols] in a row. */
@Composable fun <X> Tiles(list: List<Pair<X, String>>, cols: Int, on: (X) -> Boolean, pick: (X) -> Unit) = Column(verticalArrangement = Arrangement.spacedBy(8.dp)) { list.chunked(cols).forEach { row -> Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp)) { row.forEach { (k, label) -> val sel = on(k); val bg by animateColorAsState(if (sel) Purple else Tint, label = ""); Box(Modifier.weight(1f).heightIn(min = 52.dp).clip(RoundedCornerShape(18.dp)).background(bg).clickable { pick(k) }.padding(8.dp), Alignment.Center) { Txt(label, T.labelLarge, if (sel) Color.White else Purple, TextAlign.Center) } }; repeat(cols - row.size) { Spacer(Modifier.weight(1f)) } } } }
@Composable fun Toggle(title: String, sub: String = "", on: Boolean, enabled: Boolean = true, set: (Boolean) -> Unit) = Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).clickable(enabled, role = Role.Switch) { set(!on) }.heightIn(min = 54.dp).padding(vertical = 6.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Column(Modifier.weight(1f)) { Txt(title, T.titleMedium); if (sub.isNotEmpty()) Txt(sub, T.bodySmall) }; Switch(on, set, enabled = enabled, colors = SwitchDefaults.colors(checkedTrackColor = Green, uncheckedTrackColor = Tint2, uncheckedBorderColor = Color.Transparent, uncheckedThumbColor = Color.White)) }
@Composable fun Check(title: String, sub: String = "", on: Boolean, set: (Boolean) -> Unit) = Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).clickable(role = Role.Checkbox) { set(!on) }.heightIn(min = 52.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) { Checkbox(on, set, colors = CheckboxDefaults.colors(checkedColor = Green, uncheckedColor = Color(0xFFB8B0E3))); Column(Modifier.weight(1f)) { Txt(title, T.titleMedium); if (sub.isNotEmpty()) Txt(sub, T.bodySmall) } }
@Composable fun Field(label: String, value: String, set: (String) -> Unit, max: Int = 200, lines: Int = 1, type: KeyboardType = KeyboardType.Text, ltr: Boolean = false, look: VisualTransformation = VisualTransformation.None, hint: String = "", end: (@Composable () -> Unit)? = null) =
    OutlinedTextField(value, { if (it.length <= max) set(it) }, Modifier.fillMaxWidth(), label = { Txt(label, T.bodyMedium) }, placeholder = if (hint.isEmpty()) null else ({ Txt(hint) }), minLines = lines, singleLine = lines == 1, visualTransformation = look, trailingIcon = end, keyboardOptions = KeyboardOptions(keyboardType = type), textStyle = T.bodyLarge.copy(textDirection = if (ltr) TextDirection.Ltr else TextDirection.ContentOrRtl, textAlign = TextAlign.Start), shape = RoundedCornerShape(18.dp), colors = OutlinedTextFieldDefaults.colors(unfocusedContainerColor = Tint, focusedContainerColor = Color.White, unfocusedBorderColor = Color.Transparent))
@OptIn(ExperimentalMaterial3Api::class) @Composable
fun <X> Pick(label: String, list: List<Pair<X, String>>, value: X, modifier: Modifier = Modifier, pick: (X) -> Unit) {
    var open by remember { mutableStateOf(false) }
    ExposedDropdownMenuBox(open, { open = it }, modifier) {
        OutlinedTextField(list.firstOrNull { it.first == value }?.second ?: "", {}, Modifier.menuAnchor(MenuAnchorType.PrimaryNotEditable).fillMaxWidth(), readOnly = true, singleLine = true, label = { Txt(label, T.bodyMedium, lines = 1) }, trailingIcon = { Icon("down", 16.dp) }, textStyle = T.bodyLarge, shape = RoundedCornerShape(18.dp), colors = OutlinedTextFieldDefaults.colors(unfocusedContainerColor = Tint, focusedContainerColor = Color.White, unfocusedBorderColor = Color.Transparent))
        if (open) ModalBottomSheet({ open = false }, containerColor = Color.White) { val at = rememberScrollState(); val i = list.indexOfFirst { it.first == value }; androidx.compose.foundation.lazy.LazyColumn(Modifier.fillMaxWidth().padding(horizontal = 14.dp), androidx.compose.foundation.lazy.rememberLazyListState(maxOf(0, i - 3))) { items(list.size) { n -> val (k, t) = list[n]; Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(if (k == value) Tint else Color.Transparent).clickable { pick(k); open = false }.padding(16.dp, 13.dp)) { Txt(t, T.titleMedium, modifier = Modifier.weight(1f)); if (k == value) Icon("check", 18.dp, Green, 2.6f) } } } }
    }
}
@OptIn(ExperimentalMaterial3Api::class) @Composable
fun Sheet(title: String, sub: String = "", close: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val s = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ModalBottomSheet(close, sheetState = s, containerColor = Color.White, contentColor = Purple) { Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).imePadding().padding(horizontal = 18.dp).padding(bottom = 26.dp), Arrangement.spacedBy(13.dp)) { Column { Txt(title, T.headlineSmall); if (sub.isNotEmpty()) Txt(sub, T.bodyMedium) }; content() } }
}
class Asking(val title: String, val text: String, val yes: String, val act: () -> Unit)
@Composable fun Ask(a: Asking?, close: () -> Unit) { if (a != null) AlertDialog(close, { TextButton({ close(); a.act() }) { Txt(a.yes, T.labelLarge) } }, dismissButton = { TextButton(close) { Txt("رجوع", T.labelLarge) } }, title = { Txt(a.title, T.titleLarge) }, text = { Txt(a.text) }, containerColor = Color.White) }

/** Days on the phone's own calendar. Every date is a day of Amman. */
@OptIn(ExperimentalMaterial3Api::class) @Composable
fun DateField(label: String, at: Long?, modifier: Modifier = Modifier, set: (Long) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Row(modifier.clip(RoundedCornerShape(18.dp)).background(Tint).clickable { open = true }.padding(15.dp, 10.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) { Icon("calendar", 20.dp); Column { Txt(label, T.bodySmall); Txt(if (at == null) "اختر يومًا" else "${DAYS[weekDay(at, AMMAN)]} ${dayMonth(at + 12 * HOUR)}", T.titleMedium) } }
    if (open) { val s = rememberDatePickerState(at?.plus(AMMAN) ?: System.currentTimeMillis()); DatePickerDialog({ open = false }, { TextButton({ s.selectedDateMillis?.let { set(it - AMMAN) }; open = false }) { Txt("اختره", T.labelLarge) } }, colors = DatePickerDefaults.colors(containerColor = Color.White)) { DatePicker(s, colors = DatePickerDefaults.colors(containerColor = Color.White)) } }
}
@OptIn(ExperimentalMaterial3Api::class) @Composable
fun TimeField(minute: Int, set: (Int) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box(Modifier.clip(RoundedCornerShape(13.dp)).background(Tint).clickable { open = true }.padding(12.dp, 9.dp)) { Txt(if (minute == 1440) "١٢ ليلًا" else minutesClock(minute), T.labelLarge) }
    if (open) { val s = rememberTimePickerState(minute / 60 % 24, minute % 60, false); AlertDialog({ open = false }, { TextButton({ set(s.hour * 60 + s.minute); open = false }) { Txt("اختره", T.labelLarge) } }, text = { TimePicker(s) }, containerColor = Color.White) }
}
@Composable fun Toast() {
    val t = App.toast; LaunchedEffect(t) { if (t != null) { kotlinx.coroutines.delay(if (t.second) 5200 else 3400); if (App.toast === t) App.toast = null } }
    var last by remember { mutableStateOf(t) }; if (t != null) last = t
    AnimatedVisibility(t != null) { last?.let { (text, warn) -> Row(Modifier.padding(14.dp).shadow(14.dp, RoundedCornerShape(20.dp)).clip(RoundedCornerShape(20.dp)).background(Purple).padding(15.dp, 13.dp), Arrangement.spacedBy(11.dp), Alignment.CenterVertically) { Icon(if (warn) "bell-off" else "check", 19.dp, Color.White, 2.4f); Txt(text, T.titleMedium, Color.White) } } }
}
