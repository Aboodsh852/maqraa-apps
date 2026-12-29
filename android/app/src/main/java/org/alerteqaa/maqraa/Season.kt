package org.alerteqaa.maqraa

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.LocalContentColor
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

// ───── «حصاد الشهر»: what thirty days gathered, said one thing at a time, then a picture to share ─────
/** One page of it: what it is about, one number, and what that number means. */
class Leafpage(val top: String, val n: Int, val unit: String, val sub: String, val icon: String, val bars: List<Pair<String, Int>> = emptyList(), val lit: Int = -1)
private fun weekdays(at: List<Long>): Pair<List<Pair<String, Int>>, Int>? { if (at.size < 3) return null; val n = IntArray(7); at.forEach { n[weekDay(it)]++ }; val top = n.indices.maxByOrNull { n[it] } ?: return null; return DAYS.mapIndexed { i, d -> d.removePrefix("ال") to n[i] } to top }
private fun surahsIn(l: List<Span>): String { val s = l.map { it.from.s }.distinct().sortedDescending(); return when { s.isEmpty() -> ""; s.size == 1 -> "كلّها من سورة ${SURAHS[s[0] - 1]}"; s.size <= 4 -> "من سور " + s.joinToString(" و") { SURAHS[it - 1] }; else -> "من ${count(s.size, "سورة", "سورتين", "سور", "سورة")}" } }
fun studentSeason(days: J?, turns: List<J>, now: Long): List<Leafpage> { val since = now - 30 * DAY; val d = days?.get("days")?.list?.filter { it["day"].n * DAY > since } ?: emptyList(); val l = turns.filter { it["at"].n > since && it["kind"].s != "tafsir" }; val spans = l.mapNotNull { it["span"].span }; val met = d.count { it["met"].yes }; val marks = l.flatMap { it["marks"].list }; val fixed = marks.count { it["done"].yes }; val top = l.count { it["rating"].i == 4 }; val ayat = spans.sumOf(::ayatIn)
    return listOfNotNull(if (d.isEmpty()) null else Leafpage("ثلاثون يومًا", d.size, count(d.size, "يومٌ مع القرآن", "يومان مع القرآن", "أيّامٍ مع القرآن", "يومًا مع القرآن").replace(Regex("^[٠-٩]+ "), ""), if (met > 0) "منها ${meetings(met)} مع ${g("شيخك", "معلّمتك")}، وأطول تواصلٍ ${count(best(d.map { it["day"].n }), "يومٌ واحد", "يومان", "أيّام", "يومًا")}" else "وأطول تواصلٍ ${count(best(d.map { it["day"].n }), "يومٌ واحد", "يومان", "أيّام", "يومًا")}", "flame"),
        if (ayat == 0) null else Leafpage(g("قرأت على شيخك", "قرأتِ على معلّمتك"), ayat, count(ayat, "آية", "آيتان", "آيات", "آية").replace(Regex("^[٠-٩]+ "), ""), surahsIn(spans), "mushaf"),
        weekdays(d.map { it["day"].n * DAY + 9 * HOUR })?.let { (b, t) -> Leafpage("أكثر أيّامك", b[t].second, "مرّات يوم ${DAYS[t]}", "فاجعله يومًا لا يفوتك", "calendar", b, t) },
        if (top == 0) null else Leafpage("تقدير «ممتاز»", top, if (top == 1) "مرّةً واحدة" else if (top == 2) "مرّتين" else if (top <= 10) "مرّات" else "مرّةً", "من ${count(l.size, "تلاوةٍ واحدة", "تلاوتين", "تلاوات", "تلاوة")} هذا الشهر", "star"),
        if (fixed == 0) null else Leafpage("كلماتٌ أصلحتها", fixed, if (fixed == 1) "كلمة" else if (fixed == 2) "كلمتان" else if (fixed <= 10) "كلمات" else "كلمة", "ثبتت بعد أن أخطأت فيها، وبقيت ${ar(marks.size - fixed)}", "check")) }
fun sheikhSeason(log: J?, now: Long): List<Leafpage> { val since = now - 30 * DAY; val l = log?.get("log")?.list?.filter { it["at"].n > since } ?: emptyList(); val s = log?.get("sum"); val n = s?.get("meetings")?.i ?: 0; val hours = ((s?.get("spent")?.n ?: 0) / HOUR.toDouble()).let { Math.round(it).toInt() }; val spans = l.flatMap { it["turns"].list }.mapNotNull { it["span"].span }; val ayat = spans.sumOf(::ayatIn)
    return listOfNotNull(if (n == 0) null else Leafpage("هذا الشهر", n, if (n == 1) "لقاءٌ عقدته" else if (n == 2) "لقاءان عقدتهما" else if (n <= 10) "لقاءاتٍ عقدتها" else "لقاءً عقدته", "مع ${students(s!!["students"].i)}${if (hours > 0) "، في نحو ${count(hours, "ساعة", "ساعتين", "ساعات", "ساعةً")}" else ""}", "live"),
        if (ayat == 0) null else Leafpage("سمعت من كتاب الله", ayat, if (ayat in 3..10) "آيات" else "آية", surahsIn(spans), "ear"),
        weekdays(l.map { it["at"].n })?.let { (b, t) -> Leafpage("أكثر أيّامك عطاءً", b[t].second, "لقاءات يوم ${DAYS[t]}", "بتوقيت عمّان", "calendar", b, t) },
        l.groupBy { it["student"]["name"].s }.maxByOrNull { e -> e.value.count { it["present"].yes } }?.takeIf { it.key.isNotEmpty() && it.value.size > 1 }?.let { (k, v) -> val c = v.count { it["present"].yes }; if (c < 2) null else Leafpage(g("أكثرهم حضورًا", "أكثرهنّ حضورًا"), c, if (c <= 10) (if (c == 2) "لقاءان" else "لقاءات") else "لقاءً", k, "heart") }) }
@Composable fun SeasonScreen() { val me = App.me ?: return; val days = query(if (me.student) "/student/days" else null); val turns = query(if (me.student) "/student/turns" else "/supervisor/log"); val now = remember { System.currentTimeMillis() }; if (turns.data == null) { PageOf(turns.load) { one { Wait(turns.error, turns.load) } }; return }
    val l = remember(days.data, turns.data) { if (me.student) studentSeason(days.data, turns.data["turns"].list, now) else sheikhSeason(turns.data, now) }
    if (l.isEmpty()) { PageOf { one { Card { Empty("spark", "حصادك يبدأ من أوّل لقاء", "بعد أيّامٍ من العمل ترى هنا ما جمعته في شهرك.") } } }; return }
    var at by remember { mutableIntStateOf(0) }; val run = remember(at) { Animatable(0f) }; var hold by remember { mutableStateOf(false) }; val last = at >= l.size; LaunchedEffect(at, hold) { if (!last && !hold) { run.animateTo(1f, tween(((1 - run.value) * 6500).toInt(), easing = LinearEasing)); at++ } }; val tap = rememberTap()
    Column(Modifier.fillMaxSize().padding(14.dp, 4.dp, 14.dp, 16.dp).navigationBarsPadding()) { CompositionLocalProvider(LocalContentColor provides Color.White) { Box(Modifier.fillMaxSize().soft(36.dp, a = .4f).clip(RoundedCornerShape(36.dp)).deep()) {
        if (!last) Box(Modifier.fillMaxSize().pointerInput(l.size) { detectTapGestures(onPress = { hold = true; tryAwaitRelease(); hold = false }, onTap = { p -> tap(); if (p.x > size.width * .66f) { if (at > 0) at-- } else at++ }) })
        Row(Modifier.fillMaxWidth().padding(20.dp, 17.dp), Arrangement.spacedBy(6.dp)) { for (i in 0..l.size) Box(Modifier.weight(1f).height(4.dp).clip(CircleShape).background(Color.White.copy(alpha = .22f))) { Box(Modifier.fillMaxHeight().fillMaxWidth(if (i < at || last) 1f else if (i == at) run.value else 0f).clip(CircleShape).background(Color(0xFFB7E3A2))) } }
        AnimatedContent(at, Modifier.fillMaxSize().padding(24.dp, 44.dp, 24.dp, 24.dp), { (fadeIn(tween(420)) + slideInVertically(tween(520)) { it / 9 }) togetherWith fadeOut(tween(180)) }, label = "") { i -> val p = l.getOrNull(i); if (p != null) SeasonPage(p) else SeasonEnd(me, l) { at = 0 } } } } } }
/** The voice of the landing, closed into a ring around what was gathered. */
@Composable private fun Rays(modifier: Modifier) { val clock = rememberClock(); val born = remember { Animatable(0f) }; LaunchedEffect(Unit) { born.animateTo(1f, tween(1300)) }
    Canvas(modifier) { val t = clock.value; val n = 84; val r = size.minDimension * .42f; for (i in 0 until n) { val u = i / n.toFloat(); if (u > born.value) break; val g = -PI.toFloat() * (.5f + 2 * u); val v = (sin(u * 6 * PI.toFloat() + t * 1.1f) * .5f + .5f) * (sin(u * 2 * PI.toFloat() * 5 - t * .7f) * .35f + .65f); val h = size.minDimension * (.012f + .05f * v); drawLine(if (v > .55f) Color(0xFFB7E3A2) else Color.White.copy(alpha = .34f), Offset(center.x + cos(g) * (r - h), center.y + sin(g) * (r - h)), Offset(center.x + cos(g) * (r + h), center.y + sin(g) * (r + h)), 2.6.dp.toPx(), StrokeCap.Round) } } }
@Composable private fun SeasonPage(p: Leafpage) = Column(Modifier.fillMaxSize(), Arrangement.spacedBy(8.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
    Box(Modifier.size(78.dp).clip(CircleShape).background(Color.White.copy(alpha = .13f)), Alignment.Center) { Icon(p.icon, 38.dp, Color(0xFFB7E3A2), 1.7f) }; Spacer(Modifier.height(10.dp)); Txt(p.top, T.titleLarge, align = TextAlign.Center)
    if (p.bars.isEmpty()) Box(Modifier.size(272.dp), Alignment.Center) { Rays(Modifier.fillMaxSize()); Column(horizontalAlignment = Alignment.CenterHorizontally) { Count(p.n, T.displaySmall.copy(fontSize = (if (p.n > 999) 58 else 84).sp, lineHeight = 96.sp), Color.White); Txt(p.unit, T.titleLarge, Color(0xFFB7E3A2), TextAlign.Center, 2) } } else { Txt(DAYS[p.lit], T.displaySmall.copy(fontSize = 52.sp, lineHeight = 70.sp), align = TextAlign.Center); val top = maxOf(1, p.bars.maxOf { it.second }); Row(Modifier.fillMaxWidth().height(130.dp), Arrangement.spacedBy(8.dp), Alignment.Bottom) { p.bars.forEachIndexed { i, (t, n) -> Column(Modifier.weight(1f), Arrangement.spacedBy(5.dp), Alignment.CenterHorizontally) { Box(Modifier.fillMaxWidth().height((8 + 88 * n / top).dp).clip(RoundedCornerShape(10.dp)).background(if (i == p.lit) Color(0xFF93D477) else Color.White.copy(alpha = .2f))); Txt(t.take(5), T.labelSmall, lines = 1) } } } }
    Txt(p.sub, T.bodyLarge, align = TextAlign.Center) }
@Composable private fun SeasonEnd(me: Me, l: List<Leafpage>, again: () -> Unit) { val layer = rememberGraphicsLayer(); val scope = rememberCoroutineScope(); val c = LocalContext.current; val now = System.currentTimeMillis()
    Column(Modifier.fillMaxSize(), Arrangement.spacedBy(14.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
        Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(30.dp)).drawWithContent { layer.record { this@drawWithContent.drawContent() }; drawLayer(layer) }) { Column(Modifier.fillMaxWidth().background(Color(0xFF3C317F)).padding(20.dp, 22.dp), Arrangement.spacedBy(13.dp), Alignment.CenterHorizontally) { Txt("مقرأة الارتقاء", T.labelLarge, Color(0xFFB7E3A2)); Txt(if (me.student) me.name else "حصاد ${me.name}", T.headlineMedium, align = TextAlign.Center); Txt("ثلاثون يومًا حتى ${dayMonth(now)}", T.bodyMedium)
            l.filter { it.bars.isEmpty() }.take(4).forEach { p -> Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(Color.White.copy(alpha = .1f)).padding(14.dp, 9.dp), Arrangement.spacedBy(11.dp), Alignment.CenterVertically) { Icon(p.icon, 22.dp, Color(0xFFB7E3A2)); Txt(p.top, T.titleSmall, modifier = Modifier.weight(1f)); Txt(ar(p.n), T.titleLarge) } }; Txt(if (me.student) "اللهم اجعل القرآن ربيع قلوبنا" else "نفع الله بك وبمن علّمت", T.titleSmall, Color(0xFFB7E3A2)) } }
        Btn("شاركها صورةً", Look.Go, "send") { scope.launch { runCatching { picture(c, layer.toImageBitmap().asAndroidBitmap()) }.onFailure { App.tell("تعذّرت المشاركة.", true) } } }; Btn("من أوّلها", Look.Light, "refresh", small = true, act = again) } }
@Composable fun SeasonLine() = Card(12.dp, { Nav.go("/app/season") }) { Line("حصاد الشهر", "ما جمعته في ثلاثين يومًا، صفحةً صفحة", "spark", true) { Icon("next", 17.dp) } }

// ───── «عهد الأسبوع»: how many days he promises himself. It is kept even when one day slips ─────
object Pact { var days by mutableIntStateOf(0); private set; fun start() { days = Api.plain.getInt("pact", 0) }; fun choose(n: Int) { days = n; Api.plain.edit().putInt("pact", n).apply() } }
@Composable fun PactCard(week: List<J>) { val n = week.count { it["on"].yes }; var edit by remember { mutableStateOf(false) }; Card { if (Pact.days == 0 || edit) { Head("عهد الأسبوع", "كم يومًا تعمل فيه؟ والقليل الدائم خير", "flag", true); Tiles((3..7).map { it to ar(it) }, 5, { it == Pact.days }) { Pact.choose(it); edit = false } } else { val kept = n >= Pact.days
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) { Ring(n / Pact.days.toFloat(), 60.dp, 7.dp) { Txt("${ar(n)}/${ar(Pact.days)}", T.titleSmall) }; Column(Modifier.weight(1f)) { Txt(if (kept) "وفيت بعهد أسبوعك" else "عهد الأسبوع", T.titleLarge); Txt(if (kept) "تقبّل الله منك، وثبّتك" else "بقي ${count(Pact.days - n, "يومٌ واحد", "يومان", "أيّام", "يومًا")}، وإن فاتك يومٌ فبعده آخر", T.bodySmall) }; Round("edit", "غيّره", fill = Tint, size = 38.dp) { edit = true } } } } }
