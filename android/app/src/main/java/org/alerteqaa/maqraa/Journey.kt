package org.alerteqaa.maqraa

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.io.File

fun CoroutineScope.launchQuiet(job: suspend () -> Unit) = launch { runCatching { job() } }
private val today get() = amman(System.currentTimeMillis())
/** What was done today by the student's own hand, kept on the phone and forgotten tomorrow. */
object Today { private fun all(): Set<String> = Api.plain.getStringSet("today", emptySet())!!.let { s -> if ("d$today" in s) s else setOf("d$today") }
    var turn by mutableIntStateOf(0); fun has(k: String) = turn.let { k in all() }; fun put(k: String) { Api.plain.edit().putStringSet("today", all() + k).apply(); turn++ } }

// ───── The day as one path ─────
class Step(val key: String, val t: String, val sub: String, val icon: String, val done: Boolean, val minutes: Int, val end: String = "")
/** What the day asks of him, in the order that serves memory: what slipped, what is due, the new, then from memory. */
fun stepsOf(d: J, p: J?): List<Step> { val out = ArrayList<Step>(); val words = d["words"].i; val due = p?.get("hifz")?.get("queue")?.list ?: emptyList(); val h = d["halaqat"].list.filter { it["kind"].s != "tafsir" }.firstOrNull { it["portion"].span != null }; val wird = h?.get("portion")?.span
    if (words > 0) Today.put0("has:words"); if (due.isNotEmpty()) Today.put0("has:review")
    if (words > 0 || Today.has("has:words")) out += Step("words", "كلماتك", if (words > 0) count(words, "كلمةٌ تثبّتها", "كلمتان", "كلمات", "كلمةً") else "ثبتت لليوم", "ear", words == 0, (words + 1) / 2)
    if (due.isNotEmpty() || Today.has("has:review")) out += Step("review", "المراجعة", due.firstOrNull()?.get("span")?.span?.let(::spanText) ?: "تمّت لليوم", "swap", due.isEmpty(), due.size * 4)
    if (h != null && wird != null) { out += Step("wird", "الوِرد", spanText(wird), "mushaf", h["read"].yes, maxOf(4, ayatIn(wird)), "wird:${h["id"].s}"); if (Ear.able) out += Step("tasmee", "التسميع", "تُسمِعه هاتفك من حفظك", "mic", Today.has("said"), 3) }
    d["halaqat"].list.firstOrNull { it["kind"].s == "tafsir" && it["portion"].span != null }?.let { t -> out += Step("tafsir", "الدرس", spanText(t["portion"].span!!), "talk", t["read"].yes, 4, "wird:${t["id"].s}") }
    val tasks = d["halaqat"].list.flatMap { it["tasks"].list }; if (tasks.isNotEmpty()) out += Step("tasks", "المهامّ", tasks.count { !it["done"].yes }.let { if (it == 0) "أتممتها" else count(it, "مهمّةٌ باقية", "مهمّتان", "مهامّ", "مهمّة") }, "list", tasks.all { it["done"].yes }, tasks.count { !it["done"].yes } * 2)
    return out }
private fun Today.put0(k: String) { if (!has(k)) { val s = Api.plain.getStringSet("today", emptySet())!!; Api.plain.edit().putStringSet("today", (if ("d$today" in s) s else setOf("d$today")) + k).apply() } }
private fun mins(l: List<Step>) = maxOf(1, l.filter { !it.done }.sumOf { it.minutes })
@Composable fun DayPath(d: J, p: J?) { Today.turn; val l = stepsOf(d, p); if (l.isEmpty()) return; val n = l.count { it.done }; val at = l.indexOfFirst { !it.done }; val run = d["run"].i
    Card { Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) { Ring(n / l.size.toFloat(), 62.dp, 7.dp) { if (at < 0) Icon("check", 24.dp, Green, 2.8f) else Txt("${ar(n)}/${ar(l.size)}", T.titleSmall) }; Column(Modifier.weight(1f)) { Txt(if (at < 0) "أتممت يومك" else "يومك مع القرآن", T.titleLarge); Txt(if (at < 0) "تقبّل الله منك، وغدًا نكمل" else "نحو ${minutes(mins(l))}، خطوةً خطوة", T.bodySmall) }; if (run > 1) Row(Modifier.clip(CircleShape).background(Wash).clickable { Nav.go("/app/path") }.padding(11.dp, 6.dp), Arrangement.spacedBy(5.dp), Alignment.CenterVertically) { Icon("flame", 17.dp, Green, 2f); Txt(ar(run), T.titleSmall, Green) } }
        Row(Modifier.fillMaxWidth().padding(top = 5.dp)) { l.forEachIndexed { i, s -> val line = if (s.done) Leafy else Tint2; val before = if (i > 0 && l[i - 1].done) Leafy else Tint2; Column(Modifier.weight(1f).drawBehind { val y = 25.dp.toPx(); val m = size.width / 2; val w = 3.dp.toPx(); if (i > 0) drawLine(before, Offset(size.width, y), Offset(m, y), w); if (i < l.size - 1) drawLine(line, Offset(m, y), Offset(0f, y), w) }.clip(RoundedCornerShape(20.dp)).clickable { Nav.step = s.key; Nav.go("/app/session") }, Arrangement.spacedBy(5.dp), Alignment.CenterHorizontally) {
            Box(Modifier.size(50.dp).clip(CircleShape).background(Paper).padding(2.dp).clip(CircleShape).background(if (s.done) GreenFill else if (i == at) PurpleFill else androidx.compose.ui.graphics.SolidColor(Tint)), Alignment.Center) { Icon(if (s.done) "check" else s.icon, 22.dp, if (s.done || i == at) Color.White else Purple, if (s.done) 2.8f else 1.9f) }; Txt(s.t, T.labelSmall, align = TextAlign.Center, lines = 1) } } }
        if (at >= 0) Btn(if (n == 0) g("ابدأ جلسة اليوم", "ابدئي جلسة اليوم") else g("أكمل: ${l[at].t}", "أكملي: ${l[at].t}"), Look.Go, "play") { Nav.step = l[at].key; Nav.go("/app/session") } } }

/** One thing after another, with nothing to choose: the phone knows what comes next. */
@Composable fun SessionScreen(home: Query) { val d = home.data; val p = query("/student/progress"); val began = remember { System.currentTimeMillis() }; if (d == null) { PageOf(home.load) { one { Wait(home.error, home.load) } }; return }; Today.turn
    val l = remember(p.data != null) { stepsOf(d, p.data) }; var at by remember(l.size) { mutableIntStateOf(l.indexOfFirst { it.key == Nav.step }.let { if (it >= 0) it else maxOf(0, l.indexOfFirst { s -> !s.done }) }) }; val w = work(); val tap = rememberTap()
    fun next(mark: Boolean) { val s = l[at]; tap(); Recite.stop(); Ear.stop(); if (mark) { if (s.end.isNotEmpty()) App.scope.launchQuiet { Api.post("/student/ticks", obj("key" to s.end, "on" to true)); App.load(App.home) }; Today.put("did:${s.key}"); if (s.key == "tasmee") Today.put("said") }; App.refresh(App.home, "/student/progress"); at++ }
    if (at >= l.size) { PageOf { one { Spacer(Modifier.height(26.dp)) }; one { Hero { Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) { Joy { Box(Modifier.size(190.dp), Alignment.Center) { Done(112.dp) } }; Txt("أتممت جلسة اليوم", T.headlineMedium, align = TextAlign.Center); val run = maxOf(1, d["run"].i); Txt("في ${minutes(maxOf(1, ((System.currentTimeMillis() - began) / MIN).toInt()))}${if (run > 1) "، و${count(run, "يومٌ", "يومان متواصلان", "أيّامٍ متواصلة", "يومًا متواصلًا")} مع القرآن" else ""}", T.bodyLarge, align = TextAlign.Center); Btn("إلى يومي", Look.Go) { Nav.back() }; Btn("مسيرتي", Look.Light, "path") { Nav.back(); Nav.go("/app/path") } } } } }; return }
    val s = l[at]
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth().padding(16.dp, 4.dp), Arrangement.spacedBy(6.dp)) { l.forEachIndexed { i, x -> Box(Modifier.weight(1f).height(6.dp).clip(CircleShape).background(if (i < at || x.done) Leafy else if (i == at) Solid else Tint2)) } }
        Row(Modifier.padding(16.dp, 6.dp), Arrangement.spacedBy(11.dp), Alignment.CenterVertically) { Ico(s.icon, true, 42.dp); Column(Modifier.weight(1f)) { Txt("${ar(at + 1)} من ${ar(l.size)}: ${s.t}", T.titleMedium); Txt(s.sub, T.bodySmall, lines = 1) } }
        AnimatedContent(at, Modifier.weight(1f), { (fadeIn() + slideInHorizontally { -it / 5 }) togetherWith (fadeOut() + slideOutHorizontally { it / 5 }) }, label = "") { i -> Box(Modifier.fillMaxSize()) { when (l.getOrNull(i)?.key) { "words" -> WordsScreen(); "review" -> ReviewScreen(); "wird" -> PracticeScreen(home); "tasmee" -> TasmeeScreen(home); "tafsir" -> ReadStep(d); "tasks" -> TasksStep(home); else -> { } } } }
        Row(Modifier.fillMaxWidth().background(Paper).padding(14.dp, 11.dp), Arrangement.spacedBy(9.dp), Alignment.CenterVertically) { Btn("لاحقًا", Look.Soft, wide = false, small = true) { next(false) }; Btn(if (at == l.size - 1) "أتممتُها" else "أتممتُها، ثم ${l[at + 1].t}", Look.Go, "check", small = true, on = !w.busy, modifier = Modifier.weight(1f)) { next(true) } }
    } }
@Composable private fun ReadStep(d: J) { val x = d["halaqat"].list.firstOrNull { it["kind"].s == "tafsir" }?.get("portion")?.span ?: return; PageOf { one { Hero { Txt(spanText(x), T.headlineSmall); Listen(x, "tafsir"); Passage(x, 30f) } } } }
@Composable private fun TasksStep(q: Query) { val w = work(); PageOf(q.load) { val l = q.data?.get("halaqat")?.list?.flatMap { it["tasks"].list } ?: emptyList(); one { Card { Head("مهامّ شيخك", "علّم ما أتممته، ويراه", "list", true); l.forEach { t -> Check(t["title"].s, if (t["daily"].yes) "كلّ يوم" else "", t["done"].yes) { on -> w.run("", { q.load() }) { Api.post("/student/ticks", obj("key" to "task:${t["id"].s}", "on" to on)) } } } } } } }

// ───── A reading of the whole mushaf ─────
object Khatmas { var now by mutableStateOf<Khatma?>(null); private set
    fun start() { now = Khatma.of(Api.plain.getString("khatma", null)) }
    fun save(k: Khatma?) { now = k; Api.plain.edit().putString("khatma", k?.text()).apply(); Daily.set("khatma", if (k == null || k.minute < 0 || k.done) null else k.minute, "وِرد ختمتك", "بضع صفحاتٍ تبقيك على طريقك.", "/app/khatma"); Outside.refresh() }
    fun read(page: Int) { val k = now ?: return; if (page >= k.at) save(k.to(page + 1, today)) } }
@Composable fun KhatmaCard() { val k = Khatmas.now ?: return; val d = today; val due = k.due(d); Card(act = { Nav.go("/app/khatma") }) { Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) { Ring(k.read / 604f, 60.dp, 7.dp, Purple) { Txt("${ar(k.read * 100 / 604)}٪", T.labelMedium) }; Column(Modifier.weight(1f)) { Txt("ختمة التلاوة", T.titleMedium); Txt(if (k.done) "ختمتَ القرآن، تقبّل الله منك" else if (due == 0) "قرأت نصيب اليوم، تقبّل الله" else "اليوم ${pagesText(due)}، من صفحة ${ar(k.at)}", T.bodySmall) }; Icon("next", 17.dp) } } }
@Composable fun KhatmaScreen() { val k = Khatmas.now; var days by remember { mutableIntStateOf(30) }; var fresh by remember { mutableStateOf(true) }; var bell by remember { mutableIntStateOf(k?.minute ?: -1) }; var ask by remember { mutableStateOf<Asking?>(null) }; val d = today; val here = Api.plain.getInt("page", 1)
    PageOf { if (k == null) { one { Hero { Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) { Art("n-mushaf", Modifier.size(150.dp)) }; Txt("في كم تختم؟", T.headlineSmall); Tiles(listOf(30 to "شهر", 60 to "شهران", 90 to "ثلاثة أشهر", 180 to "ستّة أشهر", 365 to "سنة", 7 to "أسبوع"), 3, { it == days }) { days = it }; val left = if (fresh) 604 else 605 - here; Note("نحو ${pagesText((left + days - 1) / days)} كلّ يوم، وتختم ${fullDate(System.currentTimeMillis() + (days - 1) * DAY)}. وإن فاتك يومٌ وُزّع ما فيه على ما بقي."); if (here > 1) Seg(listOf(true to "من الفاتحة", false to "من صفحة ${ar(here)}"), fresh) { fresh = it }
        Toggle("ذكّرني كلّ يوم", if (bell >= 0) minutesClock(bell) else "في وقتٍ تختاره", bell >= 0) { bell = if (it) 1200 else -1 }; if (bell >= 0) TimeField(bell) { bell = it }; Btn("ابدأ الختمة", Look.Go, "play") { Khatmas.save(Khatma(d, days, if (fresh) 1 else here, emptyMap(), bell, 1)) } } }; return@PageOf }
        if (k.done) one { Hero { Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(11.dp), Alignment.CenterHorizontally) { Joy { Ring(1f, 140.dp, 12.dp) { Icon("mushaf", 52.dp, Green) } }; Txt("ختمتَ القرآن", T.headlineMedium); Txt("في ${count(k.day(d), "يومٍ واحد", "يومين", "أيّام", "يومًا")}. تقبّل الله منك، وجعله شاهدًا لك.", align = TextAlign.Center); Btn("ختمةٌ جديدة", Look.Go) { Khatmas.save(null) } } } }
        else { val due = k.due(d); val off = k.ahead(d); one { Deep { Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(17.dp)) { Ring(k.read / 604f, 104.dp, 10.dp, Color(0xFF93D477)) { Column(horizontalAlignment = Alignment.CenterHorizontally) { Count(k.read * 100 / 604, T.headlineSmall, Color.White, "٪"); Txt("ختمت", T.labelSmall) } }; Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) { Txt(if (due == 0) "أتممت نصيب اليوم" else "نصيبك اليوم", T.titleSmall); Txt(if (due == 0) "تقبّل الله منك" else pagesText(due), T.headlineMedium); if (due > 0) Txt("من ${SURAHS[surahOf(k.at)]}، صفحة ${ar(k.at)}") } }; Btn(if (due == 0) "زد إن شئت" else "اقرأ الآن", if (due == 0) Look.Light else Look.Go, "mushaf") { Nav.page = minOf(604, k.at); Nav.go("/app/mushaf") } } }
            one { Card { Head(if (off > 1) "متقدّمٌ ${pagesText(off)}" else if (off < -1) "متأخّرٌ ${pagesText(-off)}، ووُزّعت" else "على طريقك تمامًا", "تختم ${fullDate((k.start + k.days - 1) * DAY + 9 * HOUR)}، وبقي ${pagesText(k.left)}", if (off < -1) "clock" else "check", off >= -1); Bars((13 downTo 0).map { b -> val x = d - b; ar(java.time.LocalDate.ofEpochDay(x).dayOfMonth) to k.today(x) }, 96.dp); Txt("ما قرأته في آخر أسبوعين، بالصفحات", T.bodySmall) } }
            one { Card { Toggle("ذكّرني كلّ يوم", if (k.minute >= 0) minutesClock(k.minute) else "بنصيبك من الختمة", k.minute >= 0) { on -> Khatmas.save(Khatma(k.start, k.days, k.at, k.log, if (on) 1200 else -1, k.round)) }; if (k.minute >= 0) TimeField(k.minute) { Khatmas.save(Khatma(k.start, k.days, k.at, k.log, it, k.round)) }; Sep(); Link("أنهِ هذه الختمة", "close", Purple) { ask = Asking("إنهاء الختمة؟", "يُنسى موضعك فيها، ولا يتأثّر ما قرأته على شيخك.", "أنهِها") { Khatmas.save(null) } } } } } }
    Ask(ask) { ask = null } }

// ───── The road so far ─────
@Composable fun PathScreen(home: Query) { val c = LocalContext.current; val q = query("/student/days"); val m = query("/student/mushaf"); val d = home.data; val days = q.data?.get("days")?.list?.map { it["day"].n } ?: emptyList(); val met = q.data?.get("days")?.list?.filter { it["met"].yes }?.map { it["day"].n }?.toSet() ?: emptySet(); val turns = m.data?.get("turns")?.list ?: emptyList(); var card by remember { mutableStateOf(false) }
    PageOf(home.load, q.load, m.load) { if (d == null || (q.data == null && q.error == null) || (m.data == null && m.error == null)) { one { Wait(home.error, home.load) }; return@PageOf }; val run = d["run"].i; val pages = turns.filter { it["kind"].s != "tafsir" }.flatMap { t -> t["span"].span?.let { pagesOf(it).toList() } ?: emptyList() }.toSet().size; val came = maxOf(met.size, d["meetings"].list.count { it["present"].yes }); val l = stationsOf(turns, days, run, came)
        one { Deep { Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) { Box(Modifier.size(84.dp).clip(CircleShape).background(Color.White.copy(alpha = .14f)), Alignment.Center) { Icon("flame", 44.dp, Color(0xFFB7E3A2), 1.7f) }; Column(Modifier.weight(1f)) { Txt("أيّامٌ متواصلة", T.titleSmall); if (run == 0) Txt("ابدأ اليوم", T.headlineMedium) else Count(run, T.displaySmall, Color.White); Txt(if (run == 0 && days.isEmpty()) "ابدأها اليوم، ولو بآية" else "وأطول ما بلغت ${count(maxOf(run, best(days)), "يومٌ واحد", "يومان", "أيّام", "يومًا")}", T.bodySmall) } } } }
        one { Facts(listOf(Fact(ar(days.size), "يوم عمل", "day", true), Fact(ar(came), "لقاءً", "live"), Fact(ar(pages), "صفحة", "page", true), Fact(ar(turns.count { it["rating"].i == 4 }), "ممتاز", "star"))) }
        one { PactCard(d["week"].list) }; one { SeasonLine() }
        if (days.isNotEmpty()) one { Card { Head("ستّة أشهر", "كلّ مربّعٍ يوم، والأخضر الداكن يوم لقاء", "map", true); YearDots(days.toSet(), met, q.data!!["today"].n) } }
        one { Card { Head("محطّات الطريق", "${ar(l.count { it.share >= 1f })} من ${ar(l.size)} بلغتها", "path", true); l.forEachIndexed { i, s -> val got = s.share >= 1f; val here = !got && l.take(i).all { it.share >= 1f }; val line = if (got) Leafy else Tint2; Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), Arrangement.spacedBy(13.dp)) { Box(Modifier.width(46.dp).fillMaxHeight().drawBehind { if (i < l.size - 1) drawLine(line, Offset(size.width / 2, 44.dp.toPx()), Offset(size.width / 2, size.height + 8.dp.toPx()), 3.dp.toPx(), StrokeCap.Round) }, Alignment.TopCenter) { Box(Modifier.size(44.dp).clip(CircleShape).background(if (got) GreenFill else androidx.compose.ui.graphics.SolidColor(Tint)), Alignment.Center) { Icon(if (got) "check" else s.icon, 21.dp, if (got) Color.White else Purple, if (got) 2.7f else 1.8f) } }
            Column(Modifier.weight(1f).padding(bottom = 15.dp), Arrangement.spacedBy(4.dp)) { Txt(s.t, T.titleMedium, if (got) Green else Color.Unspecified); Txt(s.sub, T.bodySmall); if (!got && (here || s.share > .15f)) Meter(s.share) } } } } }
        d["halaqat"].list.firstOrNull { !it["goal"].no }?.let { h -> one { Card { Goal(h["goal"]) } } }; one { MarksCard(d["marks"].list) }; one { Came(d["meetings"].list, "حضورك") }
        one { Btn("اصنع بطاقةً وشاركها", Look.Soft, "send") { card = true } } }
    if (card && d != null) CardSheet(d, days, turns) { card = false } }
/** Twenty-six weeks, a square for each day. */
@Composable fun YearDots(days: Set<Long>, met: Set<Long>, today: Long) { val none = Tint; val some = if (Shade.night) Color(0xFF3F7A2E) else Color(0xFFB4DBA3); val more = Leafy; Canvas(Modifier.fillMaxWidth().aspectRatio(26f / 7f)) { val s = size.width / 26; val end = today + (6 - Math.floorMod(today + 4, 7L)); for (w in 0 until 26) for (r in 0 until 7) { val day = end - w * 7 - (6 - r); if (day <= today) drawRoundRect(if (day in met) more else if (day in days) some else none, Offset(w * s + s * .09f, r * s + s * .09f), Size(s * .82f, s * .82f), CornerRadius(s * .24f)) } } }
/** A picture of the month, made here and shared by whoever wishes. */
@Composable private fun CardSheet(d: J, days: List<Long>, turns: List<J>, close: () -> Unit) = Sheet("بطاقة مسيرتك", "صورةٌ تُرسلها لأهلك أو لشيخك", close) { val layer = rememberGraphicsLayer(); val scope = rememberCoroutineScope(); val c = LocalContext.current; val me = App.me ?: return@Sheet; val since = today - 30; val now = System.currentTimeMillis(); val month = turns.filter { it["at"].n > now - 30 * DAY && it["kind"].s != "tafsir" }
    Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(26.dp)).border(1.dp, Hair, RoundedCornerShape(26.dp)).drawWithContent { layer.record { this@drawWithContent.drawContent() }; drawLayer(layer) }) { androidx.compose.runtime.CompositionLocalProvider(androidx.compose.material3.LocalContentColor provides Color.White) { Column(Modifier.fillMaxWidth().deep().padding(22.dp, 24.dp), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) { Txt("مقرأة الارتقاء", T.titleSmall, Color(0xFFB7E3A2)); Txt(me.name, T.headlineMedium, align = TextAlign.Center); Txt("ثلاثون يومًا مع القرآن", T.bodyLarge); Row(Modifier.fillMaxWidth(), Arrangement.SpaceEvenly) { listOf(ar(days.count { it > since }) to "يوم عمل", ar(month.sumOf { it["span"].span?.let(::ayatIn) ?: 0 }) to "آية", ar(maxOf(d["run"].i, best(days))) to "أطول تواصل").forEach { (n, t) -> Column(horizontalAlignment = Alignment.CenterHorizontally) { Txt(n, T.displaySmall); Txt(t, T.labelMedium) } } }; month.firstOrNull()?.get("span")?.span?.let { Txt("آخر ما قرأ: ${spanText(it)}", T.titleSmall) } } } }
    Btn("شاركها", Look.Go, "send") { scope.launch { runCatching { picture(c, layer.toImageBitmap().asAndroidBitmap()) }.onFailure { App.tell("تعذّرت المشاركة.", true) } } } }
fun picture(c: Context, b: Bitmap) { val f = File(c.cacheDir, "share").apply { mkdirs() }.let { File(it, "maqraa.png") }; f.outputStream().use { b.copy(Bitmap.Config.ARGB_8888, false).compress(Bitmap.CompressFormat.PNG, 100, it) }; val u = FileProvider.getUriForFile(c, c.packageName + ".files", f); c.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("image/png").putExtra(Intent.EXTRA_STREAM, u).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION), null)) }
