package org.alerteqaa.maqraa

import android.Manifest
import android.content.Context
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.net.ConnectivityManager
import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

// ───── The mirror: what comes back in his recitation, and whether it grows less ─────
class Slip(val code: String, val n: Int, val now: Int, val was: Int)
/** [trend]: 1 the notes grow fewer, -1 they grow more, 0 as they were or too little to say. */
class Mirror(val slips: List<Slip>, val ratings: List<Int>, val trend: Int, val size: Int)
fun mirrorOf(turns: List<J>): Mirror {
    val l = turns.filter { it["kind"].s != "tafsir" }.sortedByDescending { it["at"].n }.take(12); val half = (l.size + 1) / 2; val a = l.take(half); val b = l.drop(half)
    fun of(x: List<J>, c: String) = x.sumOf { t -> t["marks"].list.count { it["kind"].s == c } }
    val slips = l.flatMap { t -> t["marks"].list.map { it["kind"].s } }.distinct().map { Slip(it, of(l, it), of(a, it), of(b, it)) }.sortedByDescending { it.n }.take(4)
    val fa = a.sumOf { it["marks"].list.size } / maxOf(1, a.size).toDouble(); val fb = b.sumOf { it["marks"].list.size } / maxOf(1, b.size).toDouble()
    return Mirror(slips, l.map { it["rating"].i }.filter { it in 1..4 }.take(10).reversed(), if (l.size < 4) 0 else if (fa < fb * .8) 1 else if (fa > fb * 1.25 && fa - fb >= .5) -1 else 0, l.size)
}
fun mirrorSay(m: Mirror) = when { m.size == 0 -> "تظهر بعد أوّل تلاوة"; m.slips.isEmpty() -> "لا ملاحظات في آخر التلاوات، ما شاء الله"; m.trend > 0 -> "الملاحظات تقلّ، والتلاوة تتحسّن"; m.trend < 0 -> "زادت الملاحظات قليلًا، فخفّف المقدار وكرّر"; else -> "هذه أكثر ما يتكرّر، فابدأ بها" }
@Composable fun MirrorCard(turns: List<J>, pick: ((String) -> Unit)? = null) { val m = remember(turns) { mirrorOf(turns) }; if (m.size == 0) return
    Card { Head("مرآة التلاوة", mirrorSay(m), "eye", true)
        if (m.ratings.size > 1) { Row(Modifier.fillMaxWidth().height(74.dp), Arrangement.spacedBy(7.dp), Alignment.Bottom) { m.ratings.forEachIndexed { i, r -> Box(Modifier.weight(1f).fillMaxHeight(r / 4f).clip(RoundedCornerShape(9.dp)).background(if (i == m.ratings.lastIndex) Leafy else Tint2)) } }; Txt("تقدير آخر ${ar(m.ratings.size)} تلاوات، والأخضر آخرها: ${RATING[m.ratings.last()]}", T.bodySmall) }
        val top = m.slips.firstOrNull()?.n ?: 1
        m.slips.forEach { x -> Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).then(if (pick != null) Modifier.clickable { pick(x.code) } else Modifier).padding(vertical = 5.dp), Arrangement.spacedBy(6.dp)) { Row(verticalAlignment = Alignment.CenterVertically) { Txt(markLabel(x.code), T.titleMedium, modifier = Modifier.weight(1f)); Txt(if (x.now == 0) "لم يعد يتكرّر" else count(x.n, "مرّةً واحدة", "مرّتين", "مرّات", "مرّةً"), T.labelMedium, if (x.now == 0) Green else Color.Unspecified) }; Meter(x.n / top.toFloat(), x.now <= x.was) } } } }
@Composable fun MirrorScreen(home: Query) { val q = query("/student/turns"); val d = q.data; var held by remember { mutableStateOf("") }
    PageOf(q.load, home.load) { if (d == null) { one { Wait(q.error, q.load) }; return@PageOf }; val l = d["turns"].list
        if (l.isEmpty()) one { Card { Empty("eye", "مرآتك تنتظر أوّل تلاوة", "بعد لقائك الأوّل ترى هنا ما يتكرّر من الملاحظات، وهل يقلّ.") } } else one { MirrorCard(l) { held = it } }
        home.data?.let { h -> one { MarksCard(h["marks"].list) } }; one { VoiceLine() } }
    if (held.isNotEmpty()) Sheet(markLabel(held), "كيف تتخلّص منه", { held = "" }) { mark(held)?.let { Note(it.about) }; Btn("تدرّب على كلماتك", Look.Go, "ear") { held = ""; Nav.go("/app/words") }; Btn("سجّل واسمع نفسك", Look.Soft, "mic") { held = ""; Nav.go("/app/voice") } } }
@Composable fun VoiceLine() = Card(12.dp, { Nav.go("/app/voice") }) { Line("سجّل واسمع نفسك", "قارن تلاوتك بصوت القارئ", "mic", true) { Icon("next", 17.dp) } }

// ───── His own voice beside the reciter's. It never leaves the phone ─────
class Take(val file: File) { private val p = file.nameWithoutExtension.split('-'); val span = sp(p[0].toInt(), p[1].toInt(), p[2].toInt(), p[3].toInt()); val at = p[4].toLong(); val seconds = p.getOrNull(5)?.toIntOrNull() ?: 0 }
object Takes {
    var on by mutableStateOf(false); var level by mutableFloatStateOf(0f); var since by mutableLongStateOf(0L); var playing by mutableStateOf(""); var list by mutableStateOf(listOf<Take>())
    private var rec: MediaRecorder? = null; private var player: MediaPlayer? = null; private var file: File? = null
    private fun dir(c: Context) = File(c.filesDir, "takes").apply { mkdirs() }
    fun load(c: Context) { list = dir(c).listFiles().orEmpty().filter { it.name.endsWith(".m4a") && it.name.count { x -> x == '-' } == 5 }.mapNotNull { runCatching { Take(it) }.getOrNull() }.sortedByDescending { it.at } }
    fun begin(c: Context, x: Span) { hush(); Recite.stop(); val f = File(dir(c), "now.part"); file = f
        @Suppress("DEPRECATION") val r = if (Build.VERSION.SDK_INT >= 31) MediaRecorder(c) else MediaRecorder()
        runCatching { r.setAudioSource(MediaRecorder.AudioSource.MIC); r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4); r.setAudioEncoder(MediaRecorder.AudioEncoder.AAC); r.setAudioEncodingBitRate(96_000); r.setAudioSamplingRate(44_100); r.setMaxDuration(600_000); r.setOnInfoListener { _, what, _ -> if (what == MediaRecorder.MEDIA_RECORDER_INFO_MAX_DURATION_REACHED) end(c, x) }; r.setOutputFile(f.path); r.prepare(); r.start(); rec = r; since = System.currentTimeMillis(); on = true }.onFailure { r.release(); App.tell("تعذّر فتح المايك. أغلق ما يستعمله ثم أعد المحاولة.", true) } }
    fun hear() { level = ((rec?.let { runCatching { it.maxAmplitude }.getOrDefault(0) } ?: 0) / 12_000f).coerceIn(0f, 1f) }
    fun end(c: Context, x: Span?) { val r = rec ?: return; rec = null; on = false; level = 0f; val good = runCatching { r.stop() }.isSuccess; r.release(); val s = (System.currentTimeMillis() - since) / 1000; val f = file
        if (good && x != null && s >= 1 && f != null) f.renameTo(File(dir(c), "${x.from.s}-${x.from.a}-${x.to.s}-${x.to.a}-${System.currentTimeMillis()}-$s.m4a")) else f?.delete(); load(c); list.drop(12).forEach { it.file.delete() }; if (list.size > 12) load(c) }
    fun play(t: Take) { if (playing == t.file.name) { hush(); return }; hush(); Recite.stop(); runCatching { player = MediaPlayer().apply { setDataSource(t.file.path); setOnCompletionListener { hush() }; prepare(); start() }; playing = t.file.name }.onFailure { App.tell("تعذّر تشغيل التسجيل.", true) } }
    fun hush() { player?.release(); player = null; playing = "" }
    fun drop(c: Context, t: Take) { if (playing == t.file.name) hush(); t.file.delete(); load(c) }
    fun forget(c: Context) { hush(); dir(c).listFiles().orEmpty().forEach { it.delete() }; list = emptyList() }
}
@Composable fun VoiceScreen(home: Query) { val c = LocalContext.current; val wird = home.data?.get("halaqat")?.list?.filter { it["kind"].s != "tafsir" }?.firstNotNullOfOrNull { it["portion"].span }; var own by remember { mutableStateOf<Span?>(null) }; val x = own ?: wird ?: sp(1, 1, 1, 7); var pick by remember { mutableStateOf(false) }; val now by rememberUpdatedState(x); var ask by remember { mutableStateOf<Asking?>(null) }
    LaunchedEffect(Unit) { Takes.load(c) }; DisposableEffect(Unit) { onDispose { if (Takes.on) Takes.end(c, now); Takes.hush() } }; LaunchedEffect(Takes.on) { while (Takes.on) { Takes.hear(); delay(90) } }
    val go = asking(Manifest.permission.RECORD_AUDIO) { ok -> if (ok) Takes.begin(c, now) else App.tell("اسمح بالمايك لتسجّل تلاوتك.", true) }; val mine = Takes.list.firstOrNull { it.span == x }
    PageOf {
        one { Deep { Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) { Wave({ if (Takes.on) .2f + Takes.level * .8f else if (Takes.playing.isNotEmpty()) .5f else .06f }, Modifier.size(220.dp, 62.dp), Takes.on || Takes.playing.isNotEmpty(), Color(0xFFB7E3A2), 21)
            Box(Modifier.size(84.dp).clip(CircleShape).background(if (Takes.on) Color.White else Leafy).clickable { if (Takes.on) Takes.end(c, x) else go() }, Alignment.Center) { Icon(if (Takes.on) "stop" else "mic", 36.dp, if (Takes.on) Color(0xFF4A3E97) else Color.White, 2f, about = if (Takes.on) "أوقف التسجيل" else "ابدأ التسجيل") }
            Txt(if (Takes.on) "اقرأ، ثم المس الزرّ لتنهي" else if (mine != null) "والآن قارن بين الصوتين" else "المس المايك واقرأ", T.titleMedium, align = TextAlign.Center)
            if (mine != null && !Takes.on) Two({ m -> Btn(if (Takes.playing == mine.file.name) "أوقفه" else "صوتك", Look.Light, if (Takes.playing == mine.file.name) "stop" else "play", small = true, modifier = m) { Takes.play(mine) } }, { m -> Btn(if (Recite.key == "take") "أوقفه" else "القارئ", Look.Light, if (Recite.key == "take") "stop" else "sound", small = true, modifier = m) { Takes.hush(); if (Recite.key == "take") Recite.stop() else Recite.play(x, "take") } })
            Txt("تسجيلك يبقى على هاتفك، ولا يراه أحد.", T.bodySmall, align = TextAlign.Center) } } }
        one { Card { Row(verticalAlignment = Alignment.CenterVertically) { Txt(spanText(x), T.titleLarge, modifier = Modifier.weight(1f)); if (!Takes.on) Btn("مقطعٌ آخر", Look.Soft, "edit", wide = false, small = true) { pick = true } }; Passage(x, 28f) } }
        if (Takes.list.isNotEmpty()) one { Card { Head("تسجيلاتك", "آخر اثني عشر، لتسمع كيف تتقدّم", "voice"); Rows(Takes.list) { t -> Line(spanText(t.span), "${whenText(t.at)}، ${if (t.seconds < 60) "${ar(t.seconds)} ث" else minutes(t.seconds / 60)}", if (Takes.playing == t.file.name) "stop" else "play", true, act = { Takes.play(t) }) { Round("close", "احذفه", fill = Tint, size = 38.dp) { ask = Asking("حذف هذا التسجيل؟", "لا يمكن استرجاعه.", "احذفه") { Takes.drop(c, t) } } } } } } }
    Ask(ask) { ask = null }; if (pick) { var v by remember { mutableStateOf(x) }; Sheet("اختر المقطع", close = { pick = false }) { SpanPick(v) { v = it }; Btn("هذا", Look.Go) { own = v; pick = false } } } }

// ───── The portion without a network: its sound is kept on the phone by itself, when the network costs nothing ─────
object Shelf {
    private fun file(voice: Int, name: String) = File(MaqraaApp.app.filesDir, "recite/${Recite.VOICES[voice].first}/$name.mp3")
    fun local(voice: Int, name: String): File? = runCatching { file(voice, name).takeIf { it.length() > 0 }?.also { it.setLastModified(System.currentTimeMillis()) } }.getOrNull()
    var turn by mutableIntStateOf(0)
    fun has(x: Span) = turn >= 0 && runCatching { Recite.names(x).all { file(Recite.voice, it).length() > 0 } }.getOrDefault(false)
    suspend fun keep(c: Context, l: List<Span>) { if (Api.fake != null || c.getSystemService(ConnectivityManager::class.java).isActiveNetworkMetered) return; val voice = Recite.voice
        withContext(Dispatchers.IO) { for (x in l) { runCatching { Quran.words(x) }; for (n in Recite.names(x).take(80)) { val f = file(voice, n); if (f.length() > 0) continue; f.parentFile?.mkdirs(); val t = File(f.path + ".part")
            val ok = runCatching { val u = URL(Recite.address(voice, n)).openConnection() as HttpURLConnection; u.connectTimeout = 9000; u.readTimeout = 15_000; try { if (u.responseCode != 200) false else { u.inputStream.use { i -> t.outputStream().use { o -> i.copyTo(o) } }; t.renameTo(f) } } finally { u.disconnect() } }.getOrDefault(false); if (!ok) { t.delete(); return@withContext } } }
            val old = System.currentTimeMillis() - 21 * DAY; File(MaqraaApp.app.filesDir, "recite").walkTopDown().filter { it.isFile && it.lastModified() < old }.forEach { it.delete() } }
        turn++ }
}

// ───── The first steps: they tick themselves, then go ─────
private class First(val t: String, val s: String, val icon: String, val done: Boolean, val h: String)
@Composable fun StartCard(d: J) { val me = App.me ?: return; val c = LocalContext.current; var over by remember { mutableStateOf(Api.plain.getBoolean("started", false)) }; if (over) { BellAsk(); return }
    LaunchedEffect(Unit) { Takes.load(c) }; val bell = First("فعّل الإشعارات", "ليصلك تذكير لقائك", "bell", Notify.allowed(c), "/app/alerts"); val phone = First(g("جرّب هاتفك قبل اللقاء", "جرّبي هاتفك قبل اللقاء"), "الشبكة والمايك والسمّاعة", "phones", Readiness.at > 0, "/app/ready"); val pairs = d["halaqat"].list
    val l = when { me.student -> listOf(bell, phone, First("سجّل تلاوتك واسمعها", "وقارنها بصوت القارئ", "mic", Takes.list.isNotEmpty(), "/app/voice"), First("أتمّ خطوةً من يومك", "تبدأ بها أيّامك المتواصلة", "flame", d["run"].i > 0 || d["week"].list.any { it["on"].yes }, "/app/session"))
        me.sheikh -> listOf(First("حدّد أوقاتك", "فتُقترح منها مواعيد الطلاب", "clock", d["hours"].i > 0, "/app/hours"), bell, phone, First("دع الأوراد توضع وحدها", "بعد كلّ لقاء، بقدر كلّ طالب", "spark", pairs.isNotEmpty() && pairs.all { it["auto"].yes }, "/app/plan"))
        else -> listOf(First("أضف مشايخك", "ثم يحدّد كلٌّ أوقاته", "people", d["counts"]["supervisors"].i > 0, "/app/people"), bell, First("انظر ما ينتظر قرارك", "بطاقةً بطاقة، والمقترح جاهز", "bolt", d["counts"]["requests"].i + d["counts"]["unplaced"].i == 0, "/app/deck")) }
    val n = l.count { it.done }; fun close() { over = true; Api.plain.edit().putBoolean("started", true).apply() }; LaunchedEffect(n) { if (n == l.size) close() }
    Card { Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(13.dp)) { Ring(n / l.size.toFloat(), 54.dp, 6.dp) { Txt("${ar(n)}/${ar(l.size)}", T.labelMedium) }; Column(Modifier.weight(1f)) { Txt("خطواتك الأولى", T.titleLarge); Txt("تُعلَّم وحدها كلّما أتممت واحدة", T.bodySmall) }; Round("close", "أخفِها", fill = Tint, size = 38.dp) { close() } }
        Rows(l) { x -> Line(x.t, x.s, x.icon, !x.done, act = if (x.done) null else ({ Nav.go(x.h) })) { if (x.done) Tick(true) else Icon("next", 17.dp) } } } }

// ───── Messages already written: he looks, changes what he wishes, and sends ─────
class Msg(val id: String, val name: String, val why: String, val text: String)
/** One word for each student at most: the thing most worth saying to him now. */
fun sheikhMsgs(d: J): List<Msg> = d["halaqat"].list.filter { !it["student"].no }.mapNotNull { h -> val n = h["student"]["name"].s; val call = "يا ${callName(n)}"; val w = h["portion"].span?.let(::spanText); val id = h["id"].s
    when { h["missed"].i > 0 -> Msg(id, n, "غاب عن لقائه", g("افتقدتك $call في لقائنا. أرجو أن تكون بخير. إن لم يناسبك الموعد فاختر غيره من «مواعيدي».", "افتقدتكِ $call في لقائنا. أرجو أن تكوني بخير. إن لم يناسبكِ الموعد فاختاري غيره من «مواعيدي»."))
        h["rating"].i == 4 -> Msg(id, n, "تلاوته ممتازة", g("بارك الله فيك $call، تلاوتك الأخيرة ممتازة. زادك الله حفظًا وإتقانًا.", "بارك الله فيكِ $call، تلاوتكِ الأخيرة ممتازة. زادكِ الله حفظًا وإتقانًا."))
        h["openMarks"].i > 2 -> Msg(id, n, "${ar(h["openMarks"].i)} كلمات لم تثبت", g("$call، بقيت لك كلماتٌ من ملاحظات لقائنا. راجعها في «تدريب اليوم» قبل أن نلتقي.", "$call، بقيت لكِ كلماتٌ من ملاحظات لقائنا. راجعيها في «تدريب اليوم» قبل أن نلتقي."))
        h["practised"].i == 0 && w != null && h["kind"].s != "tafsir" -> Msg(id, n, "لم يتدرّب هذا الأسبوع", g("$call، وِردك $w. دقائق كلّ يومٍ تكفي، والقليل الدائم خيرٌ من كثيرٍ ينقطع.", "$call، وِردكِ $w. دقائق كلّ يومٍ تكفي، والقليل الدائم خيرٌ من كثيرٍ ينقطع.")); else -> null } }
/** Whoever was written to in the last three days is not written to again unless he is chosen. */
private object Said { private fun key(id: String) = "said:$id"; fun lately(id: String) = System.currentTimeMillis() - Api.plain.getLong(key(id), 0) < 3 * DAY; fun now(id: String) = Api.plain.edit().putLong(key(id), System.currentTimeMillis()).apply() }
@Composable fun LettersScreen(home: Query) { val me = App.me ?: return; if (me.admin) AdminLetters(home) else SheikhLetters(home) }
@Composable private fun SheikhLetters(home: Query) { val d = home.data; val off = remember { mutableStateMapOf<String, Boolean>() }; val own = remember { mutableStateMapOf<String, String>() }; var edit by remember { mutableStateOf<Msg?>(null) }; var turn by remember { mutableIntStateOf(0) }; val w = work(); val l = remember(d, turn) { d?.let(::sheikhMsgs) ?: emptyList() }; fun on(m: Msg) = !(off[m.id] ?: Said.lately(m.id))
    PageOf(home.load) { if (d == null) { one { Wait(home.error, home.load) }; return@PageOf }; if (l.isEmpty()) { one { Card { Empty("send", "لا رسالة تلزم اليوم", "حين يغيب أحدٌ أو يُتقن أو يتأخّر، تجد هنا كلمةً مكتوبةً له.") } }; return@PageOf }; val go = l.filter(::on)
        one { Btn(if (go.isEmpty()) "اختر من ترسل إليه" else "أرسل ${count(go.size, "رسالةً واحدة", "رسالتين", "رسائل", "رسالة")}", Look.Go, "send", on = go.isNotEmpty() && !w.busy) { w.run("وصلت كلماتك أصحابها.", { turn++; off.clear() }) { for (m in go) { Api.post("/announcements", obj("audience" to "halaqa", "title" to g("من شيخك", "من معلّمتك"), "body" to (own[m.id] ?: m.text), "halaqa" to m.id)); Said.now(m.id) } } } }
        l.forEach { m -> item(m.id) { Card { Check(m.name, m.why + if (Said.lately(m.id)) "، كتبتَ له قريبًا" else "", on(m)) { off[m.id] = !it }; Box(Modifier.clip(RoundedCornerShape(22.dp, 22.dp, 22.dp, 7.dp)).clickable { edit = m }) { Note(own[m.id] ?: m.text) }; Link("غيّرها", "edit") { edit = m } } } } }
    edit?.let { m -> var t by remember { mutableStateOf(own[m.id] ?: m.text) }; Sheet("إلى ${m.name}", close = { edit = null }) { Field("الرسالة", t, { t = it }, 500, 5, say = true); Btn("احفظها", Look.Go, "check", on = t.trim().length > 1) { own[m.id] = t.trim(); edit = null } } } }

private class Case(val id: String, val name: String, val why: String, val kind: String, val more: String = "")
private fun adminText(k: String, name: String, f: Boolean, child: Boolean, more: String): String { val hi = "السلام عليكم ورحمة الله"; val n = callName(name)
    return when (k) { "soon" -> if (child) "$hi\nنذكّركم بلقاء $n $more في مقرأة الارتقاء." else "$hi\n${if (f) "نذكّركِ بلقائكِ" else "نذكّرك بلقائك"} $more في مقرأة الارتقاء."
        "away" -> if (child) "$hi\nافتقدنا $n في لقاءات المقرأة. هل يناسبكم موعدٌ آخر فنرتّبه لكم؟" else if (f) "$hi\nافتقدناكِ يا $n في لقاءات المقرأة. هل يناسبكِ موعدٌ آخر فنرتّبه لكِ؟" else "$hi\nافتقدناك يا $n في لقاءات المقرأة. هل يناسبك موعدٌ آخر فنرتّبه لك؟"
        else -> if (child) "$hi\nنبشّركم: $n ${if (f) "مواظبةٌ في لقاءاتها، وتلاوتها" else "مواظبٌ في لقاءاته، وتلاوته"} تسرّنا. بارك الله لكم ${if (f) "فيها" else "فيه"}." else if (f) "$hi\nمواظبتكِ يا $n وتلاوتكِ تسرّنا. بارك الله فيكِ وثبّتكِ." else "$hi\nمواظبتك يا $n وتلاوتك تسرّنا. بارك الله فيك وثبّتك." } }
@Composable private fun AdminLetters(home: Query) { val d = home.data; val r = query("/admin/report?days=30"); val off = remember { mutableStateMapOf<String, Boolean>() }; var mail by remember { mutableStateOf<List<Letter>?>(null) }; val w = work(); val now = App.tick; var turn by remember { mutableIntStateOf(0) }
    val l = remember(d, r.data, turn) { if (d == null) emptyList() else agenda(d["halaqat"].list, midnight(now), midnight(now) + DAY, now, d["met"].list, d["excuses"].list).filter { it.state == "next" && !it.h["student"].no }.map { Case(it.h["student"]["id"].s, it.h["student"]["name"].s, "لقاؤه ${clock(it.at)}", "soon", "اليوم الساعة ${clock(it.at)} مع ${it.h["supervisor"].s}") } + (r.data?.get("students")?.list ?: emptyList()).let { s -> s.filter { it["meetings"].i >= 3 && pct(it["came"].i, it["meetings"].i) < 60 }.map { Case(it["student_id"].s, it["student"].s, "حضر ${ar(it["came"].i)} من ${ar(it["meetings"].i)}", "away") } + s.filter { it["meetings"].i >= 3 && it["came"].i == it["meetings"].i && it["rating"].f >= 3.4 }.map { Case(it["student_id"].s, it["student"].s, "حضر لقاءاته كلّها، وتلاوته حسنة", "great") } } }.distinctBy { it.kind + it.id }
    fun key(x: Case) = x.kind + x.id
    fun on(x: Case) = !(off[key(x)] ?: Said.lately(key(x)))
    PageOf(home.load, r.load) { if (d == null || (r.data == null && r.error == null)) { one { Wait(home.error, home.load) }; return@PageOf }; if (l.isEmpty()) { one { Card { Empty("send", "لا رسالة تلزم اليوم", "تذكير لقاءات اليوم، والسؤال عمّن يغيب، وشكر المواظبين: تُكتب هنا وحدها.") } }; return@PageOf }; val go = l.filter(::on)
        one { Btn(if (w.busy) "نكتبها…" else if (go.isEmpty()) "اختر من ترسل إليه" else "جهّز ${count(go.size, "رسالةً واحدة", "رسالتين", "رسائل", "رسالة")} للواتساب", Look.Go, "send", on = go.isNotEmpty() && !w.busy) { w.run { val out = ArrayList<Letter>(); for (x in go.take(40)) runCatching { val p = Api.get("/admin/people/${x.id}")["person"]; val kid = p["child"].yes && p["guardian_phone"].yes; val f = p["gender"].s == "f"; out += Letter(x.name, f, if (kid) p["guardian_phone"].s else p["phone"].s, adminText(x.kind, x.name, f, kid, x.more)); Said.now(key(x)) }; if (out.isEmpty()) App.tell("تعذّر تجهيزها. أعد المحاولة.", true) else mail = out } } }
        listOf(Triple("soon", "لقاءات اليوم", "تذكيرٌ لطيف"), Triple("away", "من يغيب كثيرًا", "سؤالٌ عنه، وعرض موعدٍ آخر"), Triple("great", "من يستحقّ الشكر", "كلمةٌ تثبّته")).forEach { (k, t, s) -> val x = l.filter { it.kind == k }; if (x.isNotEmpty()) one { Card { Head("$t: ${ar(x.size)}", s, if (k == "soon") "clock" else if (k == "away") "heart" else "star", k == "great"); x.forEach { c -> Check(c.name, c.why + if (Said.lately(key(c))) "، كُتبت له قريبًا" else "", on(c)) { off[key(c)] = !it } } } } } }
    mail?.let { Courier("رسائل اليوم", it) { mail = null; off.clear(); turn++ } } }
