package org.alerteqaa.maqraa

import android.Manifest
import android.content.Context
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.BatteryManager
import android.os.Build
import androidx.compose.foundation.background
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextAlign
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
    PageOf {
        one { Deep { Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(11.dp), Alignment.CenterHorizontally) { val good = step == 3 && l.all { it.state == 2 }
            if (l[1].state == 1) Wave({ .15f + level * .85f }, Modifier.size(230.dp, 70.dp), true, Color(0xFFB7E3A2), 23) else Box(Modifier.size(84.dp).clip(CircleShape).background(Color.White.copy(alpha = .14f)), Alignment.Center) { Icon(if (good) "check" else if (step == 3) "eye" else "phones", 40.dp, Color(0xFFB7E3A2), if (good) 2.6f else 1.7f) }
            Txt(if (l[1].state == 1) g("قل: بسم الله الرحمن الرحيم", "قولي: بسم الله الرحمن الرحيم") else if (ask) "هل سمعت صوتك واضحًا؟" else if (step == 0) g("جرّب هاتفك قبل اللقاء", "جرّبي هاتفك قبل اللقاء") else if (good) "هاتفك جاهزٌ للقاء" else if (step == 3) "بقي شيءٌ يُصلَح" else "لحظة…", T.headlineSmall, align = TextAlign.Center)
            Txt(if (step == 0) "الشبكة والمايك والسمّاعة، في نصف دقيقة" else if (good) "نراك على خير" else if (step == 3) g("انظر ما عليه علامة، ثم أعد الفحص", "انظري ما عليه علامة، ثم أعيدي الفحص") else "ما تقوله لا يخرج من هاتفك", align = TextAlign.Center)
            if (ask) Two({ m -> Btn("نعم", Look.Go, "check", modifier = m) { ask = false; put(2, true, g("تسمع بوضوح", "تسمعين بوضوح")); last() } }, { m -> Btn("لا", Look.Light, modifier = m) { ask = false; put(2, false, "ارفع صوت الهاتف، أو أعد وصل سمّاعتك"); last() } })
            else if (step == 0 || step == 3) Btn(if (step == 0) "ابدأ الفحص" else "أعد الفحص", if (good) Look.Light else Look.Go, if (step == 0) "play" else "refresh") { begin() } } } }
        one { Card { Rows(l) { x -> Line(x.t, x.say.ifEmpty { if (x.state == 1) "نجرّبها الآن…" else "لم تُجرَّب بعد" }, x.icon, x.state == 2) { when (x.state) { 2 -> Tick(true); 3 -> Box(Modifier.size(27.dp).clip(CircleShape).background(Tint2), Alignment.Center) { Icon("edit", 15.dp) }; 1 -> Wave({ .6f }, Modifier.size(34.dp, 22.dp), n = 7); else -> Tick(false) } } } } }
        if (step == 3 && !Notify.allowed(c)) one { Btn("افتح إعدادات الإشعارات", Look.Soft, "bell") { Nav.go("/app/alerts") } } } }
/** Beside the first meetings, until the phone has been tried once. */
@Composable fun ReadyLine(d: J) { val now = App.tick; val next = d["halaqat"].list.mapNotNull { it["next"].n.takeIf { n -> n > now } }.minOrNull() ?: return; if (next - now > DAY || Readiness.fine(now) || !Api.plain.getBoolean("started", false)) return // among the first steps until they are done
    Card(12.dp, { Nav.go("/app/ready") }) { Line("هل هاتفك جاهزٌ للقاء؟", g("جرّب الشبكة والمايك والسمّاعة في نصف دقيقة", "جرّبي الشبكة والمايك والسمّاعة في نصف دقيقة"), "phones", true) { Icon("next", 17.dp) } } }

// ───── «لوحة اليوم»: every sheikh a line, every meeting a block in its hour, and now a line across them ─────
@Composable fun BoardScreen(q: Query) { val d = q.data; val now = App.tick; var at by remember { mutableIntStateOf(0) }; var led by remember { mutableStateOf(false) }; LaunchedEffect(d != null) { if (d != null && !led) { led = true; val a = agenda(d["halaqat"].list, midnight(now), midnight(now) + 7 * DAY, now, emptyList(), d["excuses"].list).filter { it.state != "off" }; at = a.firstOrNull()?.let { ((midnight(it.at) - midnight(now)) / DAY).toInt() } ?: 0 } }; val start = midnight(now) + at * DAY; var open by remember { mutableStateOf<Meet?>(null) }
    PageOf(q.load) { if (d == null) { one { Wait(q.error, q.load) }; return@PageOf }; val l = agenda(d["halaqat"].list, start, start + DAY, now, d["met"].list, d["excuses"].list); val on = l.filter { it.state != "off" }
        one { Side { (0..6).forEach { i -> Chip(if (i == 0) "اليوم" else if (i == 1) "غدًا" else DAYS[weekDay(start - at * DAY + i * DAY, AMMAN)], at == i) { at = i } } } }
        if (on.isEmpty()) { one { Card { Empty("calendar", "لا لقاءات في هذا اليوم") } }; return@PageOf }
        if (at == 0) one { Facts(listOf(Fact(ar(on.count { it.state == "live" }), "تجري الآن", "live", true), Fact(ar(on.count { it.state == "late" }), "تأخّرت", "clock"), Fact(ar(on.count { it.state == "next" }), "قادمة", "calendar"), Fact(ar(on.count { it.state == "done" }), "تمّت", "check", true))) }
        one { DayBoard(on, start, now) { open = it } }
        one { Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(13.dp, Alignment.CenterHorizontally)) { listOf(Leafy to "الآن", Solid to "تأخّر", Tint2 to "قادم", Wash to "تمّ").forEach { (x, t) -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) { Box(Modifier.size(12.dp).clip(CircleShape).background(x)); Txt(t, T.labelSmall) } } } } }
    open?.let { x -> Sheet(x.h["student"]["name"].s.ifEmpty { x.h["name"].s }, "${whenText(x.at, now)}، ${minutes(x.h["duration"].i)}، مع ${x.h["supervisor"].s}", { open = null }) { x.h["portion"].span?.let { Line(spanText(it), "وِرده", "mushaf", true) }; if (x.reason.isNotEmpty()) Note(x.reason); Btn("ملفّه", Look.Soft, "people") { open = null; Nav.go("/app/people/${x.h["student"]["id"].s}") } } } }
@Composable private fun DayBoard(l: List<Meet>, start: Long, now: Long, pick: (Meet) -> Unit) { val hour = if (l.minOf { it.h["duration"].i } < 30) 200.dp else 116.dp // a short meeting still has room for its name
    fun m(x: Long) = ((x - start) / MIN).toInt()
    val from = l.minOf { m(it.at) } / 60; val to = minOf(24, l.maxOf { m(it.at) + it.h["duration"].i } / 60 + 1); val scroll = rememberScrollState(); val px = with(LocalDensity.current) { hour.toPx() }; val here = m(now)
    LaunchedEffect(start) { if (here / 60 in from until to) scroll.scrollTo(maxOf(0f, (here / 60f - from) * px - px * .8f).toInt()) }; val rail = Hair; val rows = l.groupBy { it.h["supervisor"].s.ifEmpty { "بلا شيخ" } }.toList().sortedBy { it.second.minOf { x -> x.at } }
    Card(0.dp) { Column(Modifier.horizontalScroll(scroll).padding(vertical = 14.dp, horizontal = 16.dp)) { Column(Modifier.width(hour * (to - from)).drawBehind { for (i in 0..(to - from)) drawLine(rail, Offset(size.width - i * px, 26.dp.toPx()), Offset(size.width - i * px, size.height), 1.dp.toPx()); if (here in from * 60..to * 60) { val x = size.width - (here / 60f - from) * px; drawLine(Leafy, Offset(x, 22.dp.toPx()), Offset(x, size.height), 2.4.dp.toPx()); drawCircle(Leafy, 5.dp.toPx(), Offset(x, 22.dp.toPx())) } }, Arrangement.spacedBy(10.dp)) {
        Row(Modifier.height(20.dp)) { (from until to).forEach { Txt(minutesClock(it * 60).replace(":٠٠", ""), T.labelSmall, lines = 1, modifier = Modifier.width(hour)) } }
        rows.forEach { (name, x) -> Column(verticalArrangement = Arrangement.spacedBy(5.dp)) { Txt(name, T.labelMedium, lines = 1); lanes(x).forEach { lane -> Box(Modifier.fillMaxWidth().height(50.dp)) { lane.forEach { e -> val c = when (e.state) { "live" -> Leafy; "late" -> Solid; "done" -> Wash; "next" -> Tint2; else -> Tint }; val dark = e.state in setOf("live", "late")
            Column(Modifier.offset(x = hour * (m(e.at) / 60f - from)).width(hour * (e.h["duration"].i / 60f) - 4.dp).fillMaxHeight().clip(RoundedCornerShape(14.dp)).background(c).clickable { pick(e) }.padding(horizontal = 9.dp), Arrangement.Center) { Txt(callName(e.h["student"]["name"].s.ifEmpty { e.h["name"].s }), T.labelMedium, if (dark) Color.White else Purple, lines = 1); Txt(if (e.state == "away") "غاب" else if (e.state == "missed") "لم يُعقد" else if (e.state == "sorry") "اعتذر" else clock(e.at).substringBefore(' '), T.labelSmall, if (dark) Color.White else Purple, lines = 1) } } } } } } } } } }
/** Meetings at one hour stand under each other. */
fun lanes(l: List<Meet>): List<List<Meet>> { val out = ArrayList<ArrayList<Meet>>(); for (x in l.sortedBy { it.at }) (out.firstOrNull { it.last().let { e -> e.at + e.h["duration"].i * MIN <= x.at } } ?: ArrayList<Meet>().also { out += it }).add(x); return out }

// ───── Those with the sheikh, the ones who need him first ─────
/** What stands in this student's way now, or nothing. */
fun needOf(h: J): String = when { h["missed"].i > 0 -> g("غاب عن لقائه", "غابت عن لقائها"); h["rating"].i == 1 -> g("يعيد وِرده", "تعيد وِردها"); h["openMarks"].i > 2 -> count(h["openMarks"].i, "", "", "كلمات لم تثبت", "كلمةً لم تثبت"); h["practised"].i == 0 && h["portion"].span != null && h["kind"].s != "tafsir" -> g("لم يتدرّب هذا الأسبوع", "لم تتدرّب هذا الأسبوع"); else -> "" }
@Composable fun StudentsScreen(q: Query) { var find by remember { mutableStateOf("") }; var only by remember { mutableStateOf("") }; val now = App.tick
    PageOf(q.load) { val whole = q.data?.get("halaqat")?.list?.filter { !it["student"].no }?.sortedBy { it["next"].n.takeIf { n -> n > 0 } ?: Long.MAX_VALUE }; if (whole == null) { one { Wait(q.error, q.load) }; return@PageOf }
        if (whole.isEmpty()) { one { Card { Empty("people", g("لا طلاب بعد", "لا طالبات بعد"), "يظهرون هنا حين تضعهم الإدارة معك.") } }; return@PageOf }
        fun fits(h: J, w: String) = when (w) { "today" -> h["next"].yes && amman(h["next"].n) == amman(now); "need" -> needOf(h).isNotEmpty(); "great" -> h["rating"].i == 4; else -> true }
        if (whole.size > 6) one { Field("ابحث بالاسم", find, { find = it }) }
        one { Side { listOf("" to "الكلّ", "today" to "اليوم", "need" to g("يحتاج عنايتك", "تحتاج عنايتك"), "great" to "أتقن").forEach { (w, t) -> val n = whole.count { fits(it, w) }; if (w.isEmpty() || n > 0) Chip("$t ${ar(n)}", only == w) { only = w } } } }
        val k = Quran.plain(find.trim()); val l = whole.filter { fits(it, only) && (k.isEmpty() || k in Quran.plain(it["student"]["name"].s)) }; if (l.isEmpty()) one { Card { Empty("people", "لا أحد هنا") } }
        l.forEach { h -> item(h["id"].s) { val name = h["student"]["name"].s; val need = needOf(h); Card(13.dp, { Nav.go("/app/students/${h["student"]["id"].s}") }) { Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(13.dp)) { Ring(h["practised"].i / 7f, 58.dp, 4.5.dp) { Ava(name, App.me?.f == true, 44.dp) }; Column(Modifier.weight(1f)) { Txt(name, T.titleMedium, lines = 1); Txt("${if (h["next"].yes) whenText(h["next"].n, now) else "بلا موعد"}، ${h["portion"].span?.let(::spanText) ?: "بلا وِرد"}", T.bodySmall); if (need.isNotEmpty()) Box(Modifier.padding(top = 5.dp)) { Pill(need, Tint2) } }; Rate(h["rating"].i) } } } }
        if (l.isNotEmpty()) one { Txt("الحلقة حول الاسم: أيّام التدرّب من آخر سبعة.", T.bodySmall) } } }
