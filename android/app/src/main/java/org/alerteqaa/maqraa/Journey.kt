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
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.io.File
import kotlin.math.max
import kotlin.math.min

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
fun mins(l: List<Step>) = maxOf(1, l.filter { !it.done }.sumOf { it.minutes })

/** One thing after another, with nothing to choose: the phone knows what comes next. */
@Composable fun SessionScreen(home: Query) { val d = home.data; val p = query("/student/progress"); val began = remember { System.currentTimeMillis() }; if (d == null) { PageOf(home.load, sky = waiting(home.error)) { }; return }; Today.turn
    val l = remember(p.data != null) { stepsOf(d, p.data) }; var at by remember(l.size) { mutableIntStateOf(l.indexOfFirst { it.key == Nav.step }.let { if (it >= 0) it else maxOf(0, l.indexOfFirst { s -> !s.done }) }) }; val w = work(); val tap = rememberTap()
    fun next(mark: Boolean) { val s = l.getOrNull(at) ?: return; tap(); Recite.stop(); Ear.stop(); if (mark) { if (s.end.isNotEmpty()) App.scope.launchQuiet { Api.post("/student/ticks", obj("key" to s.end, "on" to true)); App.load(App.home) }; Today.put("did:${s.key}"); if (s.key == "tasmee") Today.put("said") }; App.refresh(App.home, "/student/progress"); at++ }
    if (at >= l.size) { val run = maxOf(1, d["run"].i); PageOf(sky = Low("أتممت جلسة اليوم", "في ${minutes(maxOf(1, ((System.currentTimeMillis() - began) / MIN).toInt()))}${if (run > 1) "، و${count(run, "يومٌ", "يومان متواصلان", "أيّامٍ متواصلة", "يومًا متواصلًا")} مع القرآن" else ""}", seat = deed("إلى يومي", "day") { Nav.back() })) { one { Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(16.dp), Alignment.CenterHorizontally) { Joy { Box(Modifier.size(190.dp), Alignment.Center) { Done(112.dp) } }; InkLink("مسيرتي", "path") { Nav.back(); Nav.go("/app/path") } } } }; return }
    // with large words the two buttons are taller, and what is above them ends higher
    var tall by remember { mutableIntStateOf(0) }; val foot = maxOf(96.dp, with(LocalDensity.current) { tall.toDp() } - WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding() + 14.dp); Box(Modifier.fillMaxSize()) {
        AnimatedContent(at, Modifier.fillMaxSize(), { (fadeIn() + slideInHorizontally { -it / 5 }) togetherWith (fadeOut() + slideOutHorizontally { it / 5 }) }, label = "") { i -> val x = l.getOrNull(i); if (x != null) { val course = Course(x.t, "${ar(i + 1)} من ${ar(l.size)}", l.mapIndexed { k, s -> if (k < i || s.done) 2 else if (k == i) 1 else 0 })
            CompositionLocalProvider(LocalFoot provides foot, LocalCourse provides course) { when (x.key) { "words" -> WordsScreen(); "review" -> ReviewScreen(); "wird" -> PracticeScreen(home); "tasmee" -> HeardStep(home, course); "tafsir" -> ReadStep(d); "tasks" -> TasksStep(home); else -> { } } } } }
        Column(Modifier.align(Alignment.BottomCenter).fillMaxWidth().onSizeChanged { tall = it.height }.background(SkyPaper)) { Sep(); Row(Modifier.align(Alignment.CenterHorizontally).navigationBarsPadding().widthIn(max = 680.dp).fillMaxWidth().padding(20.dp, 11.dp), Arrangement.spacedBy(9.dp), Alignment.CenterVertically) { CompositionLocalProvider(LocalPage provides true) { Btn("لاحقًا", Look.Soft, wide = false) { next(false) }; Btn(if (at == l.size - 1) "أتممتُها" else "أتممتُها، ثم ${l[at + 1].t}", icon = "check", on = !w.busy, modifier = Modifier.weight(1f)) { next(true) } } } }
    } }
/** His own voice is the screen here: no sky over it, only the slim bar. */
@Composable private fun HeardStep(home: Query, course: Course) { Lights(LocalHere.current, false); Column(Modifier.fillMaxSize().air().statusBarsPadding().padding(bottom = LocalFoot.current).navigationBarsPadding()) { Row(Modifier.fillMaxWidth().padding(16.dp, 5.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) { Round("back", "رجوع") { Nav.back() }; Txt(course.title, T.titleLarge, lines = 1, modifier = Modifier.weight(1f)); Txt(course.note, T.titleSmall) }; CourseLine(course.steps, true); Box(Modifier.weight(1f)) { CompositionLocalProvider(LocalInside provides true, LocalFoot provides 20.dp) { TasmeeScreen(home) } } } }
@Composable private fun ReadStep(d: J) { val x = d["halaqat"].list.firstOrNull { it["kind"].s == "tafsir" }?.get("portion")?.span ?: return; PageOf(sky = Low(spanText(x), "${ayatIn(x).let { count(it, "آيةٌ واحدة", "آيتان", "آيات", "آيةً") }} من درس التفسير")) { one { Column(verticalArrangement = Arrangement.spacedBy(14.dp)) { Listen(x, "tafsir"); Passage(x, 30f) } } } }
@Composable private fun TasksStep(q: Query) { val w = work(); val l = q.data?.get("halaqat")?.list?.flatMap { it["tasks"].list } ?: emptyList(); val left = l.count { !it["done"].yes }; PageOf(q.load, sky = Low(if (left == 0) "أتممت مهامّك" else count(left, "مهمّةٌ باقية", "مهمّتان باقيتان", "مهامّ باقية", "مهمّةً باقية"), g("علّم ما أتممته، ويراه شيخك", "علّمي ما أتممته، وتراه معلّمتك"))) { one { Rows(l) { t -> Check(t["title"].s, if (t["daily"].yes) "كلّ يوم" else "", t["done"].yes) { on -> w.run("", { q.load() }) { Api.post("/student/ticks", obj("key" to "task:${t["id"].s}", "on" to on)) } } } } } }

// ───── A reading of the whole mushaf ─────
object Khatmas { var now by mutableStateOf<Khatma?>(null); private set
    fun start() { now = Khatma.of(Api.plain.getString("khatma", null)) }
    fun save(k: Khatma?) { now = k; Api.plain.edit().putString("khatma", k?.text()).apply(); Daily.set("khatma", if (k == null || k.minute < 0 || k.done) null else k.minute, "وِرد ختمتك", "بضع صفحاتٍ تبقيك على طريقك.", "/app/khatma"); Outside.refresh() }
    fun read(page: Int) { val k = now ?: return; if (page >= k.at) save(k.to(page + 1, today)) } }
private fun byPages(n: Int) = count(n, "صفحةً واحدة", "صفحتين", "صفحات", "صفحةً")
/** The mushaf as strokes of ten pages each: what is read, where he stands, what is left. */
fun khatmaSticks(at: Int): List<Stick> { val now = (at - 1) / 10; return List(61) { i -> if (at > 604 || i < now) Stick(18f, 2) else if (i == now) Stick(30f, 1) else Stick() } }
@Composable fun KhatmaScreen() { val k = Khatmas.now; var days by remember { mutableIntStateOf(30) }; var fresh by remember { mutableStateOf(true) }; var bell by remember { mutableIntStateOf(k?.minute ?: -1) }; var ask by remember { mutableStateOf<Asking?>(null) }; val d = today; val here = Api.plain.getInt("page", 1); val due = k?.due(d) ?: 0
    val line = if (k == null) null else Living(30f, "ختمت ${ar(min(604, k.read))} من ٦٠٤ صفحات") { Sticks(khatmaSticks(k.at)) }
    PageOf(sky = if (k == null) Low(g("في كم تختم؟", "في كم تختمين؟"), "تُقسم صفحاته على أيّامك بالسواء", own = true) else if (k.done) Low(g("ختمتَ القرآن", "ختمتِ القرآن"), "في ${count(k.day(d), "يومٍ واحد", "يومين", "أيّام", "يومًا")}. تقبّل الله منك", number = "١٠٠٪", living = line, seat = deed("ختمةٌ جديدة", "refresh") { Khatmas.save(null) }, own = true)
        else Low(if (due == 0) "أتممت نصيب اليوم" else count(due, "صفحةٌ واحدة اليوم", "صفحتان اليوم", "صفحاتٍ اليوم", "صفحةً اليوم"), "${if (due == 0) "وقفت عند" else "من"} ${SURAHS[surahOf(k.at)]}، صفحة ${ar(k.at)}", number = "${ar(k.read * 100 / 604)}٪", living = line, seat = deed(if (due == 0) g("زد إن شئت", "زيدي إن شئت") else g("اقرأ الآن", "اقرئي الآن"), "mushaf") { Nav.page = minOf(604, k.at); Nav.go("/app/mushaf") }, own = true)) {
        if (k == null) { one { Column(verticalArrangement = Arrangement.spacedBy(16.dp)) { Tiles(listOf(30 to "شهر", 60 to "شهران", 90 to "ثلاثة أشهر", 180 to "ستّة أشهر", 365 to "سنة", 7 to "أسبوع"), 3, { it == days }) { days = it }; val left = if (fresh) 604 else 605 - here; Txt("نحو ${pagesText((left + days - 1) / days)} كلّ يوم، ${g("وتختم", "وتختمين")} ${fullDate(System.currentTimeMillis() + (days - 1) * DAY)}. وإن فاتك يومٌ وُزّع ما فيه على ما بقي.", face(15f, 24f)); if (here > 1) Seg(listOf(true to "من الفاتحة", false to "من صفحة ${ar(here)}"), fresh) { fresh = it }
            BellRow(g("ذكّرني كلّ يوم", "ذكّريني كلّ يوم"), g("في وقتٍ تختاره", "في وقتٍ تختارينه"), bell) { bell = it }; Btn(g("ابدأ الختمة", "ابدئي الختمة"), Look.Go, "play") { Khatmas.save(Khatma(d, days, if (fresh) 1 else here, emptyMap(), bell, 1)) } } }; return@PageOf }
        if (k.done) { one { Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(14.dp), Alignment.CenterHorizontally) { Joy { Ring(1f, 140.dp, 12.dp) { Icon("mushaf", 52.dp, Settled) } }; Txt("جعله الله شاهدًا لك", face(15f, 24f)) } }; return@PageOf }
        val off = k.ahead(d); one { Head(if (off > 1) "${g("متقدّمٌ", "متقدّمةٌ")} ${byPages(off)}" else if (off < -1) "${g("متأخّرٌ", "متأخّرةٌ")} ${byPages(-off)}، ووُزّعت" else "على طريقك تمامًا", "${g("تختم", "تختمين")} ${fullDate((k.start + k.days - 1) * DAY + 9 * HOUR)}، وبقي ${pagesText(k.left)}"); Spacer(Modifier.height(14.dp)); Bars((13 downTo 0).map { b -> val x = d - b; ar(java.time.LocalDate.ofEpochDay(x).dayOfMonth) to k.today(x) }, 96.dp); Txt("صفحاتك في آخر أسبوعين", face(14f, 21f), modifier = Modifier.padding(top = 8.dp)) }
        one { BellRow(g("ذكّرني كلّ يوم", "ذكّريني كلّ يوم"), "بنصيبك من الختمة", k.minute) { Khatmas.save(Khatma(k.start, k.days, k.at, k.log, it, k.round)) }; Sep(); Line(g("أنهِ هذه الختمة", "أنهي هذه الختمة"), act = { ask = Asking("إنهاء الختمة؟", "يُنسى موضعك فيها، ولا يتأثّر ما قرأته على ${g("شيخك", "معلّمتك")}.", g("أنهِها", "أنهيها")) { Khatmas.save(null) } }) } }
    Ask(ask) { ask = null } }

// ───── The road so far ─────
/** The last thirty days as strokes, the first of them first: a day with a meeting is the highest. */
fun pathSticks(days: Set<Long>, met: Set<Long>, today: Long): List<Stick> = List(30) { i -> val d = today - 29 + i; if (d in met) Stick(30f, 2) else if (d in days) Stick(19f, 2) else Stick() }
/** «١٠ أيّامٍ مع القرآن», and under it what holds them together. */
fun pathSay(n: Int) = if (n == 0) g("ابدأ اليوم، ولو بآية", "ابدئي اليوم، ولو بآية") else count(n, "يومٌ مع القرآن", "يومان مع القرآن", "أيّامٍ مع القرآن", "يومًا مع القرآن")
fun pathLine(n: Int, run: Int, top: Int) = if (n == 0 && top == 0) "يُضيء هنا كلّ يومٍ تعمل فيه".let { g(it, it.replace("تعمل", "تعملين")) } else "من ثلاثين، " + if (run > 1 && run >= top) "ومتواصلٌ منها الآن ${count(run, "يومٌ واحد", "يومان", "أيّام", "يومًا")}" else "وأطول تواصلٍ ${count(top, "يومٌ واحد", "يومان", "أيّام", "يومًا")}" + if (run > 1) "، ومعك الآن ${ar(run)}" else ""
/** The four stations round where he is: the two behind, the next, and the one after. */
fun nearStations(l: List<Station>): List<Station> { val i = l.indexOfFirst { it.share < 1f }.let { if (it < 0) l.size else it }; val from = (i - 2).coerceIn(0, max(0, l.size - 4)); return l.drop(from).take(4) }
@Composable fun PathScreen(home: Query) { val q = query("/student/days"); val m = query("/student/mushaf"); val d = home.data; val days = q.data?.get("days")?.list?.map { it["day"].n } ?: emptyList(); val met = q.data?.get("days")?.list?.filter { it["met"].yes }?.map { it["day"].n }?.toSet() ?: emptySet(); val turns = m.data?.get("turns")?.list ?: emptyList(); var card by remember { mutableStateOf(false) }; var all by remember { mutableStateOf(false) }; var year by remember { mutableStateOf(false) }
    val ready = d != null && (q.data != null || q.error != null) && (m.data != null || m.error != null); val run = d?.get("run")?.i ?: 0; val now = maxOf(q.data?.get("today")?.n ?: 0L, amman(App.tick)); val lately = days.toSet().count { it in now - 29..now }; val end = listOf(End("send", g("اصنع بطاقةً وشاركها", "اصنعي بطاقةً وشاركيها")) { card = true })
    val pages = turns.filter { it["kind"].s != "tafsir" }.flatMap { t -> t["span"].span?.let { pagesOf(it).toList() } ?: emptyList() }.toSet().size; val came = maxOf(met.size, d?.get("meetings")?.list?.count { it["present"].yes } ?: 0); val fine = turns.count { it["rating"].i == 4 }; val l = stationsOf(turns, days, run, came)
    PageOf(home.load, q.load, m.load, sky = if (!ready) waiting(home.error) else if (q.data == null) Low(ends = end, url = "/student/days") else Low(pathSay(lately), pathLine(lately, run, maxOf(run, best(days))), living = Living(30f, "${count(lately, "يومٌ", "يومان", "أيّام", "يومًا")} من ثلاثين") { Sticks(pathSticks(days.toSet(), met, now)) }, ends = end, url = "/student/days")) { if (!ready || d == null) return@PageOf
        one { PactCard(d["week"].list) }
        if (came + pages + fine > 0) one { Nums(ar(came) to unitOf(came, "لقاء", "لقاءان", "لقاءات", "لقاءً"), ar(pages) to unitOf(pages, "صفحة", "صفحتان", "صفحات", "صفحةً"), ar(fine) to "ممتاز") }
        one { Heading("محطّات الطريق", "${ar(l.count { it.share >= 1f })} من ${ar(l.size)}", "كلّ المحطّات") { all = true }; DayThread(nearStations(l).map { s -> Seat(s.seat, s.icon, s.share >= 1f, s.sub) { all = true } }) }
        one { SeasonLine(); if (days.isNotEmpty()) { Sep(); PageLine("ستّة أشهر، يومًا يومًا", if (year) "كلّ مربّعٍ يوم، والأخضر الداكن يوم لقاء" else "", { year = !year }) { Icon(if (year) "minus" else "next", 17.dp) }; if (year) { Spacer(Modifier.height(6.dp)); YearDots(days.toSet(), met, now) } } }
        d["halaqat"].list.firstOrNull { !it["goal"].no }?.let { h -> one { Card { Goal(h["goal"]) } } }; if (d["marks"].list.isNotEmpty()) one { MarksCard(d["marks"].list) }; if (d["meetings"].list.isNotEmpty()) one { Came(d["meetings"].list, "حضورك") } }
    if (all) Sheet("محطّات الطريق", "${ar(l.count { it.share >= 1f })} من ${ar(l.size)} بلغتها", { all = false }) { Column { l.forEachIndexed { i, s -> val got = s.share >= 1f; val here = !got && l.take(i).all { it.share >= 1f }; val line = if (got) Settled else Tint2; Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), Arrangement.spacedBy(13.dp)) { Box(Modifier.width(46.dp).fillMaxHeight().drawBehind { if (i < l.size - 1) drawLine(line, Offset(size.width / 2, 44.dp.toPx()), Offset(size.width / 2, size.height + 8.dp.toPx()), 3.dp.toPx(), StrokeCap.Round) }, Alignment.TopCenter) { Box(Modifier.size(44.dp).clip(CircleShape).background(if (got) Settled else Tint), Alignment.Center) { Icon(if (got) "check" else s.icon, 21.dp, if (got) OnSettled else Purple, if (got) 2.7f else 1.8f) } }
        Column(Modifier.weight(1f).padding(bottom = 15.dp), Arrangement.spacedBy(4.dp)) { Txt(s.t, T.titleMedium); Txt(s.sub, T.bodySmall); if (!got && (here || s.share > .15f)) Meter(s.share) } } } } }
    if (card && d != null) CardSheet(d, days, turns) { card = false } }
/** Twenty-six weeks, a square for each day. */
@Composable fun YearDots(days: Set<Long>, met: Set<Long>, today: Long) { val none = Tint; val some = if (Shade.night) Color(0xFF3F7A2E) else Color(0xFFB4DBA3); val more = Leafy; Canvas(Modifier.fillMaxWidth().aspectRatio(26f / 7f)) { val s = size.width / 26; val end = today + (6 - Math.floorMod(today + 4, 7L)); for (w in 0 until 26) for (r in 0 until 7) { val day = end - w * 7 - (6 - r); if (day <= today) drawRoundRect(if (day in met) more else if (day in days) some else none, Offset(w * s + s * .09f, r * s + s * .09f), Size(s * .82f, s * .82f), CornerRadius(s * .24f)) } } }
/** A picture of the month, made here and shared by whoever wishes. */
@Composable private fun CardSheet(d: J, days: List<Long>, turns: List<J>, close: () -> Unit) = Sheet("بطاقة مسيرتك", g("صورةٌ تُرسلها لأهلك أو لشيخك", "صورةٌ تُرسلينها لأهلك أو لمعلّمتك"), close) { val layer = rememberGraphicsLayer(); val scope = rememberCoroutineScope(); val c = LocalContext.current; val me = App.me ?: return@Sheet; val since = today - 30; val now = System.currentTimeMillis(); val month = turns.filter { it["at"].n > now - 30 * DAY && it["kind"].s != "tafsir" }
    Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(26.dp)).border(1.dp, Hair, RoundedCornerShape(26.dp)).drawWithContent { layer.record { this@drawWithContent.drawContent() }; drawLayer(layer) }) { androidx.compose.runtime.CompositionLocalProvider(androidx.compose.material3.LocalContentColor provides Color.White) { Column(Modifier.fillMaxWidth().deep().padding(22.dp, 24.dp), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) { Txt("مقرأة الارتقاء", T.titleSmall, Color(0xFFB7E3A2)); Txt(me.name, T.headlineMedium, align = TextAlign.Center); Txt("ثلاثون يومًا مع القرآن", T.bodyLarge); Row(Modifier.fillMaxWidth(), Arrangement.SpaceEvenly) { listOf(ar(days.count { it > since }) to "يوم عمل", ar(month.sumOf { it["span"].span?.let(::ayatIn) ?: 0 }) to "آية", ar(maxOf(d["run"].i, best(days))) to "أطول تواصل").forEach { (n, t) -> Column(horizontalAlignment = Alignment.CenterHorizontally) { Txt(n, T.displaySmall); Txt(t, T.labelMedium) } } }; month.firstOrNull()?.get("span")?.span?.let { Txt("آخر ما قرأ: ${spanText(it)}", T.titleSmall) } } } }
    Btn("شاركها", Look.Go, "send") { scope.launch { runCatching { picture(c, layer.toImageBitmap().asAndroidBitmap()) }.onFailure { App.tell("تعذّرت المشاركة.", true) } } } }
fun picture(c: Context, b: Bitmap) { val f = File(c.cacheDir, "share").apply { mkdirs() }.let { File(it, "maqraa.png") }; f.outputStream().use { b.copy(Bitmap.Config.ARGB_8888, false).compress(Bitmap.CompressFormat.PNG, 100, it) }; val u = FileProvider.getUriForFile(c, c.packageName + ".files", f); c.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("image/png").putExtra(Intent.EXTRA_STREAM, u).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION), null)) }
