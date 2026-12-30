package org.alerteqaa.maqraa

import androidx.compose.ui.graphics.graphicsLayer
import android.Manifest
import android.content.Context
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.BatteryManager
import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

// ───── «هل هاتفي جاهز؟»: the network, the microphone and the speaker, tried before the sheikh is waiting ─────
private object Probe {
    private var rec: MediaRecorder? = null; private var player: MediaPlayer? = null; private fun file(c: Context) = File(c.cacheDir, "probe.m4a")
    fun begin(c: Context): Boolean { end(); @Suppress("DEPRECATION") val r = if (Build.VERSION.SDK_INT >= 31) MediaRecorder(c) else MediaRecorder()
        return runCatching { r.setAudioSource(MediaRecorder.AudioSource.MIC); r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4); r.setAudioEncoder(MediaRecorder.AudioEncoder.AAC); r.setAudioSamplingRate(44_100); r.setOutputFile(file(c).path); r.prepare(); r.start(); rec = r }.onFailure { r.release() }.isSuccess }
    fun level() = ((rec?.let { runCatching { it.maxAmplitude }.getOrDefault(0) } ?: 0) / 12_000f).coerceIn(0f, 1f)
    fun end() { rec?.let { runCatching { it.stop() }; it.release() }; rec = null; player?.release(); player = null }
    fun play(c: Context) = runCatching { player?.release(); player = MediaPlayer().apply { setDataSource(file(c).path); prepare(); start() } }
    fun forget(c: Context) { end(); file(c).delete() }
}
/** [state]: 0 not yet, 1 now, 2 good, 3 needs a hand. */
private class Trial(val t: String, val icon: String) { var state by mutableIntStateOf(0); var say by mutableStateOf("") }
object Readiness { val at get() = Api.plain.getLong("ready", 0L); fun fine(now: Long) = now - at < 14 * DAY; fun keep() = Api.plain.edit().putLong("ready", System.currentTimeMillis()).apply() }
@Composable fun ReadyScreen() { val c = LocalContext.current; val scope = rememberCoroutineScope(); val l = remember { listOf(Trial("الشبكة", "bolt"), Trial("المايك", "mic"), Trial("السمّاعة", "sound"), Trial("البطارية والإشعارات", "bell")) }; var step by remember { mutableIntStateOf(0) }; var level by remember { mutableFloatStateOf(0f) }; var ask by remember { mutableStateOf(false) }
    DisposableEffect(Unit) { onDispose { Probe.forget(c) } }
    fun put(i: Int, good: Boolean, say: String) { l[i].say = say; l[i].state = if (good) 2 else 3 }
    fun last() { val b = c.getSystemService(BatteryManager::class.java); val left = b?.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY) ?: 100; val low = left in 1..20 && b?.isCharging != true; val bell = Notify.allowed(c); put(3, !low && bell, if (low) "بقي ${ar(left)}٪، فاشحن هاتفك قبل اللقاء" else if (!bell) "الإشعارات مغلقة، فلن يصلك التذكير" else "كلاهما بخير"); step = 3; if (l.take(3).all { it.state == 2 }) Readiness.keep() }
    val speak = asking(Manifest.permission.RECORD_AUDIO) { ok -> if (!ok) { put(1, false, if (App.me?.sheikh == true) g("اسمح بالمايك، فبدونه لا يسمعك طالبك", "اسمحي بالمايك، فبدونه لا تسمعك طالبتك") else g("اسمح بالمايك، فبدونه لا يسمعك شيخك", "اسمحي بالمايك، فبدونه لا تسمعك معلّمتك")); put(2, false, "تُجرَّب بعد المايك"); last() } else scope.launch {
        l[1].state = 1; Recite.stop(); if (!Probe.begin(c)) { put(1, false, "يستعمله تطبيقٌ آخر. أغلقه ثم أعد"); put(2, false, "تُجرَّب بعد المايك"); last(); return@launch }
        var top = 0f; repeat(45) { delay(90); level = Probe.level(); top = maxOf(top, level) }; level = 0f; Probe.end(); put(1, top > .07f, if (top > .07f) "صوتك يصل واضحًا" else "لا يلتقط صوتك. أبعد ما يغطّيه، واقترب منه")
        if (top <= .07f) { put(2, false, "تُجرَّب بعد المايك"); last(); return@launch }
        l[2].state = 1; val a = c.getSystemService(AudioManager::class.java); val quiet = a.getStreamVolume(AudioManager.STREAM_MUSIC) * 4 < a.getStreamMaxVolume(AudioManager.STREAM_MUSIC); Probe.play(c); l[2].say = if (quiet) "صوت هاتفك منخفض، فارفعه" else "تسمع الآن ما قلته"; delay(2600); ask = true } }
    fun begin() { step = 1; ask = false; l.forEach { it.state = 0; it.say = "" }; l[0].state = 1; scope.launch {
        val times = withContext(Dispatchers.IO) { (0..4).mapNotNull { val t = System.nanoTime(); runCatching { Api.get("/me") }.getOrNull()?.let { (System.nanoTime() - t) / 1_000_000 } }.drop(1).sorted() }
        val mid = times.getOrNull(times.size / 2); put(0, mid != null && mid < 900, if (mid == null) "لا اتصال. افتح الواي فاي أو البيانات" else if (mid < 350) "سريعةٌ تكفي الصوت والصورة" else if (mid < 900) "تكفي الصوت، والأفضل أن تقترب من الواي فاي" else "بطيئة. اقترب من الواي فاي، أو أغلق ما يحمّل"); speak() } }
    val good = step == 3 && l.all { it.state == 2 }; val fine = l.count { it.state == 2 }
    PageOf(sky = Low(if (l[1].state == 1) g("قل: بسم الله الرحمن الرحيم", "قولي: بسم الله الرحمن الرحيم") else if (ask) "هل سمعت صوتك واضحًا؟" else if (step == 0) g("جرّب هاتفك قبل اللقاء", "جرّبي هاتفك قبل اللقاء") else if (good) "كلّ شيءٍ جاهز" else if (step == 3) readySay(fine) else "لحظة…",
        if (step == 0) "الشبكة والمايك والسمّاعة، في نصف دقيقة" else if (good) "نراك على خير" else if (step == 3) g("انظر ما يحتاج يدك، ثم أعد الفحص", "انظري ما يحتاج يدك، ثم أعيدي الفحص") else "ما تقوله لا يخرج من هاتفك",
        // one seat for each trial: lit when it is good, high while it is tried, and the microphone's strokes follow his voice
        living = Living(30f, "${ar(fine)} من ٤ بخير") { Groups(l.mapIndexed { k, x -> List(7) { i -> if (x.state == 2) Stick(18f, 2) else if (x.state == 1) Stick(if (k == 1) 8 + 22 * level * (1 - .12f * kotlin.math.abs(i - 3)) else listOf(20f, 26f, 22f, 30f, 22f, 26f, 20f)[i], 1) else Stick() } }) },
        seat = if (step == 0) deed(g("ابدأ الفحص", "ابدئي الفحص"), "play") { begin() } else if (step == 3 && !good) deed(g("أعد الفحص", "أعيدي الفحص"), "refresh") { begin() } else null, own = true)) {
        if (ask) one { Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { Btn("نعم", Look.Go, "check") { ask = false; put(2, true, g("تسمع بوضوح", "تسمعين بوضوح")); last() }; Btn("لا", Look.Soft) { ask = false; put(2, false, g("ارفع صوت الهاتف، أو أعد وصل سمّاعتك", "ارفعي صوت الهاتف، أو أعيدي وصل سمّاعتك")); last() } } }
        one { Rows(l) { x -> Line(x.t, x.say.ifEmpty { if (x.state == 1) "نجرّبها الآن…" else "لم تُجرَّب بعد" }, x.icon, x.state == 2) { when (x.state) { 2 -> Tick(true); 3 -> Box(Modifier.size(27.dp).clip(CircleShape).background(SkyTint2), Alignment.Center) { Icon("edit", 15.dp) }; 1 -> Wave({ .6f }, Modifier.size(34.dp, 22.dp), n = 7); else -> Tick(false) } } } }
        if (good) one(12.dp) { InkLink(g("أعد الفحص", "أعيدي الفحص"), "refresh") { begin() } }; if (step == 3 && !Notify.allowed(c)) one { Btn(g("افتح إعدادات الإشعارات", "افتحي إعدادات الإشعارات"), Look.Soft, "bell") { Nav.go("/app/alerts") } } } }
/** Of the four trials, how many are good. */
fun readySay(n: Int) = if (n == 0) "بقي ما يُصلَح" else these(n, "واحدٌ من أربعة", "اثنان من أربعة", "من أربعة", "من أربعة")

// ───── «لوحة اليوم»: every sheikh a line, every meeting a block in its hour, and now a line across them ─────
@Composable fun BoardScreen(q: Query) { val d = q.data; val now = App.tick; var at by remember { mutableIntStateOf(0) }; var led by remember { mutableStateOf(false) }; val zero = midnight(now); val all = if (d == null) emptyList() else agenda(d["halaqat"].list, zero, zero + 7 * DAY, now, d["met"].list, d["excuses"].list).filter { it.state != "off" }; LaunchedEffect(d != null) { if (d != null && !led) { led = true; at = all.firstOrNull()?.let { ((midnight(it.at) - zero) / DAY).toInt().coerceIn(0, 6) } ?: 0 } }; val start = zero + at * DAY; val on = all.filter { it.at in start until start + DAY }; val n = (0..6).map { i -> all.count { it.at in zero + i * DAY until zero + (i + 1) * DAY } }; var open by remember { mutableStateOf<Meet?>(null) }
    PageOf(q.load, sky = if (d == null) waiting(q.error) else Low(living = Living(84f, must = true) { Week(zero, at, n, listOf("اليوم", "غدًا"), { by -> at = (at + by).coerceIn(0, 6) }) { at = it } })) { if (d == null) return@PageOf
        one { Head(daysSay(on.size, start, now)); if (on.isEmpty()) Nothing_("s-circle") else BoardCount(on) }
        if (on.isNotEmpty()) one(20.dp) { DayBoard(on, start, now) { open = it } } }
    open?.let { x -> Sheet(x.h["student"]["name"].s.ifEmpty { x.h["name"].s }, "${whenText(x.at, now)}، ${minutes(x.h["duration"].i)}، مع ${x.h["supervisor"].s}", { open = null }) { x.h["portion"].span?.let { Line(spanText(it), "وِرده", "mushaf", true) }; if (x.reason.isNotEmpty()) Note(x.reason); Btn("ملفّه", Look.Soft, "people") { open = null; Nav.go("/app/people/${x.h["student"]["id"].s}") } } } }
/** The day's sum and the board's key in one line: what there is none of is not named. */
@OptIn(ExperimentalLayoutApi::class) @Composable private fun BoardCount(l: List<Meet>) { val none = Color.Transparent; val rest = l.count { it.state in setOf("away", "missed", "sorry") }; FlowRow(Modifier.fillMaxWidth().padding(top = 6.dp), Arrangement.spacedBy(20.dp)) { listOf(Triple(l.count { it.state == "live" }, "تجري الآن", 0), Triple(l.count { it.state == "late" }, "تأخّرت", 1), Triple(l.count { it.state == "next" }, "قادمة", 2), Triple(l.count { it.state == "done" }, "تمّت", 3), Triple(rest, "لم تُعقد", 4)).filter { it.first > 0 }.forEach { (n, t, k) -> Row(Modifier.heightIn(min = 34.dp).semantics(mergeDescendants = true) { }, Arrangement.spacedBy(7.dp), Alignment.CenterVertically) {
    Box(Modifier.size(12.dp).clip(CircleShape).background(when (k) { 1 -> Solid; 2 -> SkyTint2; 3 -> Wash; 4 -> SkyTint; else -> none }).then(if (k == 0) Modifier.border(2.8.dp, Settled, CircleShape) else if (k == 4) Modifier.border(1.4.dp, SkyTint2, CircleShape) else Modifier)); Txt(ar(n), face(21f, 28f, FontWeight.SemiBold)); Txt(t, face(14f, 20f)) } } } }
/** Every sheikh a dotted line under his name, and his meetings on it, each in its hour; now is a line of green dots across them all. It opens on now. */
@Composable private fun DayBoard(l: List<Meet>, start: Long, now: Long, pick: (Meet) -> Unit) { val hour = 104.dp * maxOf(1f, 30f / l.minOf { it.h["duration"].i }.coerceAtLeast(10)) // a short meeting still has room for its name
    fun m(x: Long): Int { return ((x - start) / MIN).toInt() }
    val from = l.minOf { m(it.at) } / 60; val to = minOf(24, l.maxOf { m(it.at) + it.h["duration"].i } / 60 + 1); val scroll = rememberScrollState(); val px = with(LocalDensity.current) { hour.toPx() }; val here = m(now); val dots = SkyTint2; val lit = Lit; val room = with(LocalDensity.current) { 24.dp.toPx() }
    LaunchedEffect(start) { if (here / 60 in from until to) scroll.scrollTo(maxOf(0f, (here / 60f - from) * px - px * .8f).toInt()) }; val rows = l.groupBy { it.h["supervisor"].s.ifEmpty { "بلا شيخ" } }.toList().sortedBy { it.second.minOf { x -> x.at } }
    Box(Modifier.bleed(24.dp).horizontalScroll(scroll)) { Column(Modifier.width(hour * (to - from) + 48.dp).drawBehind { if (here in from * 60..to * 60) { val x = size.width - room - (here / 60f - from) * px; drawLine(lit, Offset(x, 26.dp.toPx()), Offset(x, size.height), 2.6.dp.toPx(), StrokeCap.Round, PathEffect.dashPathEffect(floatArrayOf(.1f, 6.dp.toPx()))) } }.padding(horizontal = 24.dp), Arrangement.spacedBy(10.dp)) {
        val word = held(14f, 20f, FontWeight.Medium, 1.3f); Row(Modifier.heightIn(min = 20.dp).clearAndSetSemantics { }) { (from until to).forEach { Txt(ar(if (it % 12 == 0) 12 else it % 12), word, lines = 1, modifier = Modifier.width(hour)) } }
        rows.forEach { (name, x) -> Column(verticalArrangement = Arrangement.spacedBy(5.dp)) { Txt(name, face(15f, 24f, FontWeight.SemiBold), lines = 1, modifier = Modifier.graphicsLayer { translationX = -scroll.value.toFloat() }.background(SkyPaper).padding(end = 8.dp)); lanes(x).forEach { lane -> Box(Modifier.fillMaxWidth().height(50.dp).drawBehind { drawLine(dots, Offset(size.width + room, center.y), Offset(-room, center.y), 2.6.dp.toPx(), StrokeCap.Butt, PathEffect.dashPathEffect(floatArrayOf(2.6.dp.toPx(), 6.dp.toPx()))) }, Alignment.CenterStart) { lane.forEach { e -> val live = e.state == "live"; val wide = hour * (e.h["duration"].i / 60f) - 4.dp; val who = callName(e.h["student"]["name"].s.ifEmpty { e.h["name"].s })
            Box(Modifier.offset(x = hour * (m(e.at) / 60f - from) - 4.dp).size(wide + 8.dp, 50.dp).clip(RoundedCornerShape(25.dp)).background(SkyPaper).padding(4.dp).clip(RoundedCornerShape(21.dp)).then(when (e.state) { "live" -> Modifier.border(2.8.dp, Settled, RoundedCornerShape(21.dp)); "late" -> Modifier.background(PurpleFill); "done" -> Modifier.background(Wash); "next" -> Modifier.background(SkyTint2); else -> Modifier.background(SkyTint) }).clickable(role = Role.Button) { pick(e) }.clearAndSetSemantics { contentDescription = "$who، ${clock(e.at)}، ${mapOf("live" to "يجري الآن", "late" to "تأخّر", "done" to "تمّ", "next" to "قادم", "away" to "غاب", "missed" to "لم يُعقد", "sorry" to "اعتذر")[e.state] ?: ""}" }, Alignment.Center) { OneLine(who, face(15f, 22f, if (live) FontWeight.Bold else FontWeight.SemiBold), if (e.state == "late") Color.White else Purple, wide - 10.dp) } } } } } } } } }
/** Meetings at one hour stand under each other. */
fun lanes(l: List<Meet>): List<List<Meet>> { val out = ArrayList<ArrayList<Meet>>(); for (x in l.sortedBy { it.at }) (out.firstOrNull { it.last().let { e -> e.at + e.h["duration"].i * MIN <= x.at } } ?: ArrayList<Meet>().also { out += it }).add(x); return out }

// ───── Those with the sheikh, the ones who need him first ─────
/** What stands in this student's way now, or nothing. */
fun needOf(h: J): String = when { h["missed"].i > 0 -> g("غاب عن لقائه", "غابت عن لقائها"); h["rating"].i == 1 -> g("يعيد وِرده", "تعيد وِردها"); h["openMarks"].i > 2 -> count(h["openMarks"].i, "", "", "كلمات لم تثبت", "كلمةً لم تثبت"); h["practised"].i == 0 && h["portion"].span != null && h["kind"].s != "tafsir" -> g("لم يتدرّب هذا الأسبوع", "لم تتدرّب هذا الأسبوع"); else -> "" }
/** «خمسةٌ يحتاجون عنايتك», or how many they are when none does. */
fun studentsSay(need: Int, all: Int): String { val f = App.me?.f == true; return if (need > 0) (if (f) these(need, "واحدةٌ تحتاج عنايتك", "اثنتان تحتاجان عنايتك", "يحتجن عنايتك", "طالبةً يحتجن عنايتك", true) else these(need, "واحدٌ يحتاج عنايتك", "اثنان يحتاجان عنايتك", "يحتاجون عنايتك", "طالبًا يحتاجون عنايتك")) else if (all == 1) g("معك طالبٌ واحد", "معك طالبةٌ واحدة") else if (all == 2) g("معك طالبان", "معك طالبتان") else "${g("طلابك", "طالباتك")} ${bare(all, f)}" }
fun studentsLine(need: Int, all: Int, today: Int): String { val f = App.me?.f == true; val t = if (today == 0) "لا لقاء اليوم" else if (f) these(today, "واحدةٌ لقاؤها اليوم", "اثنتان لقاؤهما اليوم", "لقاؤهنّ اليوم", "لقاؤهنّ اليوم", true) else these(today, "واحدٌ لقاؤه اليوم", "اثنان لقاؤهما اليوم", "لقاؤهم اليوم", "لقاؤهم اليوم"); return if (need > 0 && all > 1) "من ${bare(all, f)}، و$t" else t }
/** Seven strokes for each student, lit for the days he practised; when they are many, only those who need care. */
fun careSticks(l: List<J>): List<List<Stick>> = (if (l.size > 12) l.filter { needOf(it).isNotEmpty() }.ifEmpty { l } else l).take(12).map { h -> List(7) { i -> if (i < h["practised"].i) Stick(22f, 2) else Stick() } }
@Composable fun StudentsScreen(q: Query) { var find by remember { mutableStateOf("") }; var only by remember { mutableStateOf(if (Nav.text == "=need") "need" else "") }; LaunchedEffect(Unit) { if (Nav.text == "=need") Nav.text = "" }; val now = App.tick
    val whole = q.data?.get("halaqat")?.list?.filter { !it["student"].no }?.map { renewed(it, now) }?.sortedBy { it["next"].n.takeIf { n -> n > 0 } ?: Long.MAX_VALUE } ?: emptyList(); fun fits(h: J, w: String) = when (w) { "today" -> h["next"].yes && amman(h["next"].n) == amman(now); "need" -> needOf(h).isNotEmpty(); "great" -> h["rating"].i == 4; else -> true }
    val need = whole.count { fits(it, "need") }; val today = whole.count { fits(it, "today") }; val kinds = listOf("" to "الكلّ", "today" to "اليوم", "need" to "عنايتك", "great" to g("أتقن", "أتقنت")).mapNotNull { (w, t) -> val n = whole.count { fits(it, w) }; if (w.isEmpty() || n > 0 || only == w) w to "$t ${ar(n)}" else null }
    PageOf(q.load, sky = if (q.data == null) waiting(q.error) else if (whole.isEmpty()) Low(g("لا طلاب بعد", "لا طالبات بعد"), g("يظهرون هنا حين تضعهم الإدارة معك", "يظهرن هنا حين تضعهنّ الإدارة معك")) else Low(studentsSay(need, whole.size), studentsLine(need, whole.size, today), living = Living(30f, "أيّام التدرّب من آخر سبعة") { Groups(careSticks(whole)) }, seat = if (kinds.size > 1) chooser(kinds, only, true) { only = it } else null)) {
        if (q.data == null) return@PageOf; if (whole.isEmpty()) { one { Nothing_("n-room") }; return@PageOf }
        if (whole.size > 6) one { SearchLine(find, "ابحث بالاسم".let { g(it, "ابحثي بالاسم") }) { find = it } }
        val k = Quran.plain(find.trim()); val l = whole.filter { fits(it, only) && (k.isEmpty() || k in Quran.plain(it["student"]["name"].s)) }; if (l.isEmpty()) one { Empty("people", "لا أحد هنا") }
        rows(l, { it["id"].s }) { h -> val name = h["student"]["name"].s; val why = needOf(h); Row(Modifier.fillMaxWidth().reach({ Nav.go("/app/students/${h["student"]["id"].s}") }).padding(vertical = 10.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { RingFace(name, App.me?.f == true, h["practised"].i)
            Column(Modifier.weight(1f)) { Txt(name, face(16.5f, 25f, FontWeight.SemiBold), lines = 1); Txt("${if (h["next"].yes) whenText(h["next"].n, now) else "بلا موعد"}، ${h["portion"].span?.let(::spanText) ?: "بلا وِرد"}", face(14f, 20f)); if (why.isNotEmpty()) Txt(why, face(14f, 20f, FontWeight.SemiBold)) }; EndWord(RATING[h["rating"].i] ?: "") } } } }
