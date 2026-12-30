package org.alerteqaa.maqraa

import android.Manifest
import android.content.Context
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.net.ConnectivityManager
import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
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
fun mirrorSay(m: Mirror) = when { m.size == 0 -> "تظهر بعد أوّل تلاوة"; m.slips.isEmpty() -> "لا ملاحظات في آخر التلاوات، ما شاء الله"; m.trend > 0 -> "الملاحظات تقلّ، والتلاوة تتحسّن"; m.trend < 0 -> g("زادت الملاحظات قليلًا، فخفّف المقدار وكرّر", "زادت الملاحظات قليلًا، فخفّفي المقدار وكرّري"); else -> g("هذه أكثر ما يتكرّر، فابدأ بها", "هذه أكثر ما يتكرّر، فابدئي بها") }
/** The last ratings as strokes, from «يُعيد» to «ممتاز», the last of them marked. */
fun mirrorSticks(l: List<Int>): List<Stick> = l.mapIndexed { i, r -> Stick(8 + (r - 1) * 22 / 3f, if (i == l.lastIndex) 1 else 2) }
@Composable fun MirrorCard(turns: List<J>, pick: ((String) -> Unit)? = null) { val m = remember(turns) { mirrorOf(turns) }; if (m.size == 0) return
    Card { Head("مرآة التلاوة", mirrorSay(m))
        if (m.ratings.size > 1) { Sticks(mirrorSticks(m.ratings), paper = true); Txt("تقدير آخر ${ar(m.ratings.size)} تلاوات، وآخرها: ${RATING[m.ratings.last()]}", face(14f, 21f)) }
        Slips(m, pick) } }
/** What comes back most in his recitation, each with how often. */
@Composable fun Slips(m: Mirror, pick: ((String) -> Unit)? = null) { Column {
        val top = m.slips.firstOrNull()?.n ?: 1
        m.slips.forEach { x -> Column(Modifier.fillMaxWidth().reach(if (pick != null) ({ pick(x.code) }) else null).padding(vertical = 9.dp), Arrangement.spacedBy(6.dp)) { Row(verticalAlignment = Alignment.CenterVertically) { Txt(markLabel(x.code), face(16.5f, 25f, FontWeight.SemiBold), modifier = Modifier.weight(1f)); Txt(if (x.now == 0) "لم يعد يتكرّر" else count(x.n, "مرّةً واحدة", "مرّتين", "مرّات", "مرّةً"), face(13.5f, 20f, FontWeight.SemiBold)) }; Meter(x.n / top.toFloat(), x.now <= x.was) } } } }
@Composable fun MirrorScreen(home: Query) { val q = query("/student/turns"); val d = q.data; var held by remember { mutableStateOf("") }
    val l = d?.get("turns")?.list ?: emptyList(); val m = remember(d) { mirrorOf(l) }; val say = mirrorSay(m).split("، ", limit = 2); val marks = home.data?.get("marks")?.list ?: emptyList()
    PageOf(q.load, home.load, sky = if (d == null) waiting(q.error) else if (m.size == 0) Low("مرآتك تنتظر أوّل تلاوة", "بعدها ${g("ترى", "ترين")} ما يتكرّر من الملاحظات، وهل يقلّ", url = "/student/turns") else Low(say[0], say.getOrElse(1) { "" }, living = if (m.ratings.size < 2) null else Living(30f, "تقدير آخر ${ar(m.ratings.size)} تلاوات، وآخرها: ${RATING[m.ratings.last()]}") { Sticks(mirrorSticks(m.ratings)) }, url = "/student/turns")) { if (d == null) return@PageOf
        if (m.size == 0) one { Nothing_("n-headset") } else if (m.slips.isNotEmpty()) one { Head("ما يتكرّر"); Slips(m) { held = it } }
        if (marks.isNotEmpty()) one { MarksCard(marks) }; one { VoiceLine() } }
    if (held.isNotEmpty()) Sheet(markLabel(held), g("كيف تتخلّص منه", "كيف تتخلّصين منه"), { held = "" }) { mark(held)?.let { Note(it.about) }; Btn(g("تدرّب على كلماتك", "تدرّبي على كلماتك"), Look.Go, "ear") { held = ""; Nav.go("/app/words") }; Btn(g("سجّل واسمع نفسك", "سجّلي واسمعي نفسك"), Look.Soft, "mic") { held = ""; Nav.go("/app/voice") } } }
@Composable fun VoiceLine() = Line(g("سجّل واسمع نفسك", "سجّلي واسمعي نفسك"), g("قارن تلاوتك بصوت القارئ", "قارني تلاوتك بصوت القارئ"), "mic", act = { Nav.go("/app/voice") })

// ───── His own voice beside the reciter's. It never leaves the phone ─────
class Take(val file: File) { private val p = file.nameWithoutExtension.split('-'); val span = sp(p[0].toInt(), p[1].toInt(), p[2].toInt(), p[3].toInt()); val at = p[4].toLong(); val seconds = p.getOrNull(5)?.toIntOrNull() ?: 0 }
object Takes {
    var on by mutableStateOf(false); var level by mutableFloatStateOf(0f); var since by mutableLongStateOf(0L); var playing by mutableStateOf(""); var share by mutableFloatStateOf(0f); /** How loud it was, as it goes. */ var heard by mutableStateOf(listOf<Float>()); var list by mutableStateOf(listOf<Take>())
    private var rec: MediaRecorder? = null; private var player: MediaPlayer? = null; private var file: File? = null
    private fun dir(c: Context) = File(c.filesDir, "takes").apply { mkdirs() }
    fun load(c: Context) { list = dir(c).listFiles().orEmpty().filter { it.name.endsWith(".m4a") && it.name.count { x -> x == '-' } == 5 }.mapNotNull { runCatching { Take(it) }.getOrNull() }.sortedByDescending { it.at } }
    fun begin(c: Context, x: Span) { hush(); heard = emptyList(); Recite.stop(); val f = File(dir(c), "now.part"); file = f
        @Suppress("DEPRECATION") val r = if (Build.VERSION.SDK_INT >= 31) MediaRecorder(c) else MediaRecorder()
        runCatching { r.setAudioSource(MediaRecorder.AudioSource.MIC); r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4); r.setAudioEncoder(MediaRecorder.AudioEncoder.AAC); r.setAudioEncodingBitRate(96_000); r.setAudioSamplingRate(44_100); r.setMaxDuration(600_000); r.setOnInfoListener { _, what, _ -> if (what == MediaRecorder.MEDIA_RECORDER_INFO_MAX_DURATION_REACHED) end(c, x) }; r.setOutputFile(f.path); r.prepare(); r.start(); rec = r; since = System.currentTimeMillis(); on = true }.onFailure { r.release(); App.tell("تعذّر فتح المايك. أغلق ما يستعمله ثم أعد المحاولة.", true) } }
    fun hear() { level = ((rec?.let { runCatching { it.maxAmplitude }.getOrDefault(0) } ?: 0) / 12_000f).coerceIn(0f, 1f); if (heard.size < 9000) heard = heard + level }
    /** How much of what is playing has passed. */
    fun follow() { share = player?.let { p -> runCatching { p.currentPosition / p.duration.coerceAtLeast(1).toFloat() }.getOrDefault(0f) } ?: 0f }
    private fun waveOf(f: File) = File(f.parentFile, f.nameWithoutExtension + ".wave")
    /** Its sound as it was recorded; nothing for those kept before this was written down. */
    fun wave(t: Take): List<Float> = runCatching { waveOf(t.file).readText().split(',').map { it.toFloat() } }.getOrDefault(emptyList())
    private fun lose(f: File) { waveOf(f).delete(); f.delete() }
    fun end(c: Context, x: Span?) { val r = rec ?: return; rec = null; on = false; level = 0f; val good = runCatching { r.stop() }.isSuccess; r.release(); val s = (System.currentTimeMillis() - since) / 1000; val f = file
        if (good && x != null && s >= 1 && f != null) File(dir(c), "${x.from.s}-${x.from.a}-${x.to.s}-${x.to.a}-${System.currentTimeMillis()}-$s.m4a").let { to -> if (f.renameTo(to)) runCatching { waveOf(to).writeText(binsOf(heard).joinToString(",")) } } else f?.delete(); load(c); list.drop(12).forEach { lose(it.file) }; if (list.size > 12) load(c) }
    fun play(t: Take) { if (playing == t.file.name) { hush(); return }; hush(); Recite.stop(); runCatching { player = MediaPlayer().apply { setDataSource(t.file.path); setOnCompletionListener { hush() }; prepare(); start() }; playing = t.file.name }.onFailure { App.tell("تعذّر تشغيل التسجيل.", true) } }
    fun hush() { player?.release(); player = null; playing = ""; share = 0f }
    fun drop(c: Context, t: Take) { if (playing == t.file.name) hush(); lose(t.file); load(c) }
    fun forget(c: Context) { hush(); dir(c).listFiles().orEmpty().forEach { it.delete() }; list = emptyList() }
}
/** A sound folded into [n] heights, each the loudest of its part. */
fun binsOf(l: List<Float>, n: Int = 52): List<Float> = List(n) { i -> if (l.isEmpty()) 0f else { val a = i * l.size / n; val b = maxOf(a + 1, (i + 1) * l.size / n); l.subList(a, minOf(b, l.size)).maxOrNull() ?: 0f } }
/** The recording as strokes: as loud as he was, and what has been played of it lit. While he records, the microphone itself. */
fun voiceSticks(wave: List<Float>, share: Float, live: Boolean): List<Stick> = List(52) { i -> val h = 8 + 22 * (wave.getOrNull(i) ?: 0f).coerceIn(0f, 1f); Stick(h, if (live) (if (i < wave.size) 1 else 0) else if (share > 0f && i < share * 52) 2 else 0) }
private fun lengthOf(t: Take) = if (t.seconds < 60) count(maxOf(1, t.seconds), "ثانية", "ثانيتان", "ثوانٍ", "ثانية") else minutes(t.seconds / 60)
/** The three voices of this screen, on the seam: his own, the microphone between them, and the reciter. */
private fun threeVoices(on: Boolean, mine: Take?, rec: () -> Unit, own: () -> Unit, other: () -> Unit) = Sits(78f, gap = 50f) { val night = Shade.night; val ink = if (night) Color(0xFF140F2E) else Color.White; val fill = if (night) Brush.verticalGradient(0f to Color(0xFFB4EA9C), .3f to Color(0xFF93D877), 1f to Color(0xFF7ECB62)) else GreenFill; val tap = rememberTap(); val src = remember { MutableInteractionSource() }; val go = once(rec)
    @Composable fun side(icon: String, t: String, act: () -> Unit) { val own_ = remember { MutableInteractionSource() }; Column(Modifier.width(98.dp).padding(top = 10.dp).clickable(own_, null, role = Role.Button) { tap(); act() }, Arrangement.spacedBy(20.dp), Alignment.CenterHorizontally) { Box(Modifier.press(own_, .93f).size(58.dp).soft(29.dp, Cast, .2f, 16.dp, 8.dp).clip(CircleShape).background(if (night) SkyTint2 else Color.White), Alignment.Center) { Icon(icon, 23.dp, Purple, 2f) }; Txt(t, face(14f, 20f, FontWeight.Medium), lines = 1) } }
    Row(horizontalArrangement = Arrangement.Center) { val both = mine != null && !on; if (both) side(if (Takes.playing == mine?.file?.name) "pause" else "play", "صوتك", own)
        Column(Modifier.width(98.dp).clickable(src, null, role = Role.Button) { tap(); go() }, Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) { Box(Modifier.press(src, .95f).size(78.dp).soft(39.dp, Leafy, .42f, 20.dp, 10.dp).clip(CircleShape).background(fill), Alignment.Center) { Icon(if (on) "stop" else "mic", 34.dp, ink, 2f) }; OneLine(if (on) g("أوقف", "أوقفي") else if (mine != null) g("أعد التسجيل", "أعيدي التسجيل") else g("سجّل", "سجّلي"), face(14f, 20f, FontWeight.Medium), Purple, 98.dp) }
        if (both) side(if (Recite.key == "take") "stop" else "sound", "القارئ", other) } }
@Composable fun VoiceScreen(home: Query) { val c = LocalContext.current; val wird = home.data?.get("halaqat")?.list?.filter { it["kind"].s != "tafsir" }?.firstNotNullOfOrNull { it["portion"].span }; var own by remember { mutableStateOf<Span?>(null) }; val x = own ?: wird ?: sp(1, 1, 1, 7); var pick by remember { mutableStateOf(false) }; val now by rememberUpdatedState(x); var gone by remember { mutableStateOf<Take?>(null) }; val tap = rememberTap()
    LaunchedEffect(Unit) { Takes.load(c) }; DisposableEffect(Unit) { onDispose { if (Takes.on) Takes.end(c, now); Takes.hush() } }; LaunchedEffect(Takes.on) { while (Takes.on) { Takes.hear(); delay(90) } }
    val go = asking(Manifest.permission.RECORD_AUDIO) { ok -> if (ok) Takes.begin(c, now) else App.tell(g("اسمح بالمايك لتسجّل تلاوتك.", "اسمحي بالمايك لتسجّلي تلاوتك."), true) }; val mine = Takes.list.firstOrNull { it.span == x }; val wave = remember(mine?.file?.name) { mine?.let { Takes.wave(it) } ?: emptyList() }; val mineOn = mine != null && Takes.playing == mine.file.name; LaunchedEffect(Takes.playing) { while (Takes.playing.isNotEmpty()) { Takes.follow(); delay(90) } }
    PageOf(sky = Low(if (Takes.on) g("اقرأ، ثم المس الزرّ لتنهي", "اقرئي، ثم المسي الزرّ لتنهي") else if (mine != null) g("قارن بين الصوتين", "قارني بين الصوتين") else g("المس المايك واقرأ", "المسي المايك واقرئي"), "تسجيلك يبقى على هاتفك، ولا يراه أحد", living = Living(30f, if (Takes.on) "التسجيل جارٍ" else if (mine != null) "تسجيلك، ${ar(mine.seconds)} ثانية" else "لا تسجيل لهذا المقطع بعد") { Sticks(if (Takes.on) voiceSticks(Takes.heard.takeLast(52), 0f, true) else voiceSticks(wave, if (mineOn) Takes.share else 0f, false)) },
        seat = threeVoices(Takes.on, mine, { if (Takes.on) Takes.end(c, x) else go() }, { mine?.let { Takes.play(it) } }) { Takes.hush(); if (Recite.key == "take") Recite.stop() else Recite.play(x, "take") }, own = true)) {
        one(16.dp) { Heading(spanText(x), if (Takes.on) "" else "مقطعٌ آخر", act = if (Takes.on) null else ({ pick = true })); Spacer(Modifier.height(10.dp)); Passage(x, 28f) }
        // a recording is lost by a long touch, as on the iPhone, and the heading says so
        if (Takes.list.isNotEmpty()) one { Head("تسجيلاتك", "آخر اثني عشر، لتسمع كيف تتقدّم".let { g(it, "آخر اثني عشر، لتسمعي كيف تتقدّمين") }) { EndNote(g("اضغط مطوّلًا لتحذف", "اضغطي مطوّلًا لتحذفي")) }; Rows(Takes.list) { t -> val on = Takes.playing == t.file.name; PageLine(spanText(t.span), "${whenText(t.at)}، ${lengthOf(t)}", { Takes.play(t) }, { Ico(if (on) "stop" else "play", on) }, hold = { tap(); gone = t }, holding = g("احذفه", "احذفيه")) { } } } }
    gone?.let { t -> Sheet(g("احذف هذا التسجيل؟", "احذفي هذا التسجيل؟"), "${spanText(t.span)}، ${lengthOf(t)}. لا يمكن استرجاعه.", { gone = null }) { Btn(g("احذفه", "احذفيه")) { gone = null; Takes.drop(c, t) }; Btn(g("أبقه", "أبقيه"), Look.Soft) { gone = null } } }; if (pick) { var v by remember { mutableStateOf(x) }; Sheet(g("اختر المقطع", "اختاري المقطع"), close = { pick = false }) { SpanPick(v) { v = it }; Btn("هذا", Look.Go) { own = v; pick = false } } } }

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

// ───── Messages already written: he looks, changes what he wishes, and sends ─────
class Msg(val id: String, val name: String, val why: String, val text: String)
/** One word for each student at most: the thing most worth saying to him now. */
fun sheikhMsgs(d: J): List<Msg> = d["halaqat"].list.filter { !it["student"].no }.mapNotNull { h -> val n = h["student"]["name"].s; val call = "يا ${callName(n)}"; val w = h["portion"].span?.let(::spanText); val id = h["id"].s
    when { h["missed"].i > 0 -> Msg(id, n, "غاب عن لقائه", g("افتقدتك $call في لقائنا. أرجو أن تكون بخير. إن لم يناسبك الموعد فاختر غيره من «مواعيدي».", "افتقدتكِ $call في لقائنا. أرجو أن تكوني بخير. إن لم يناسبكِ الموعد فاختاري غيره من «مواعيدي»."))
        h["rating"].i == 4 -> Msg(id, n, "تلاوته ممتازة", g("بارك الله فيك $call، تلاوتك الأخيرة ممتازة. زادك الله حفظًا وإتقانًا.", "بارك الله فيكِ $call، تلاوتكِ الأخيرة ممتازة. زادكِ الله حفظًا وإتقانًا."))
        h["openMarks"].i > 2 -> Msg(id, n, "${ar(h["openMarks"].i)} كلمات لم تثبت", g("$call، بقيت لك كلماتٌ من ملاحظات لقائنا. راجعها في «تدريب اليوم» قبل أن نلتقي.", "$call، بقيت لكِ كلماتٌ من ملاحظات لقائنا. راجعيها في «تدريب اليوم» قبل أن نلتقي."))
        h["practised"].i == 0 && w != null && h["kind"].s != "tafsir" -> Msg(id, n, "لم يتدرّب هذا الأسبوع", g("$call، وِردك $w. دقائق كلّ يومٍ تكفي، والقليل الدائم خيرٌ من كثيرٍ ينقطع.", "$call، وِردكِ $w. دقائق كلّ يومٍ تكفي، والقليل الدائم خيرٌ من كثيرٍ ينقطع.")); else -> null } }
/** How many are written and wait to be sent. */
fun lettersSay(n: Int) = many(n, "رسالةٌ جاهزة", "رسالتان جاهزتان", "رسائل جاهزة", "رسالةً جاهزة", true)
/** Whoever was written to in the last three days is not written to again unless he is chosen. */
private object Said { private fun key(id: String) = "said:$id"; fun lately(id: String) = System.currentTimeMillis() - Api.plain.getLong(key(id), 0) < 3 * DAY; fun now(id: String) = Api.plain.edit().putLong(key(id), System.currentTimeMillis()).apply() }
@Composable fun LettersScreen(home: Query) { val me = App.me ?: return; if (me.admin) AdminLetters(home) else SheikhLetters(home) }
@Composable private fun SheikhLetters(home: Query) { val d = home.data; val off = remember { mutableStateMapOf<String, Boolean>() }; val own = remember { mutableStateMapOf<String, String>() }; var edit by remember { mutableStateOf<Msg?>(null) }; var turn by remember { mutableIntStateOf(0) }; val w = work(); val l = remember(d, turn) { d?.let(::sheikhMsgs) ?: emptyList() }; fun on(m: Msg) = !(off[m.id] ?: Said.lately(m.id))
    val go = l.filter { on(it) }; fun send() { w.run("وصلت كلماتك أصحابها.", { turn++; off.clear() }) { for (m in go) { Api.post("/announcements", obj("audience" to "halaqa", "title" to g("من شيخك", "من معلّمتك"), "body" to (own[m.id] ?: m.text), "halaqa" to m.id)); Said.now(m.id) } } }
    PageOf(home.load, sky = if (d == null) waiting(home.error) else if (l.isEmpty()) Low("لا رسالة تلزم اليوم", "حين يغيب أحدٌ أو يُتقن تجد هنا كلمةً له".let { g(it, "حين تغيب إحداهنّ أو تُتقن تجدين هنا كلمةً لها") }) else Low(lettersSay(l.size), g("انظر فيها، وغيّر ما شئت", "انظري فيها، وغيّري ما شئت"), seat = deed(if (go.isEmpty()) g("اختر من ترسل إليه", "اختاري من ترسلين إليها") else "${g("أرسل", "أرسلي")} ${count(go.size, "رسالةً واحدة", "رسالتين", "رسائل", "رسالة")}", "send", go.isNotEmpty() && !w.busy) { send() })) { if (d == null) return@PageOf; if (l.isEmpty()) { one { Nothing_("s-note") }; return@PageOf }
        rows(l, { it.id }, 0.dp) { m -> Column(Modifier.fillMaxWidth().padding(vertical = 10.dp), Arrangement.spacedBy(6.dp)) { Check(m.name, m.why + if (Said.lately(m.id)) g("، كتبتَ له قريبًا", "، كتبتِ لها قريبًا") else "", on(m)) { off[m.id] = !it }; Box(Modifier.fillMaxWidth().reach({ edit = m }, g("غيّرها", "غيّريها")).padding(vertical = 4.dp)) { Quote(own[m.id] ?: m.text) }; InkLink(g("غيّرها", "غيّريها"), "edit") { edit = m } } } }
    edit?.let { m -> var t by remember { mutableStateOf(own[m.id] ?: m.text) }; Sheet("إلى ${m.name}", close = { edit = null }) { Field("الرسالة", t, { t = it }, 500, 5, say = true); Btn(g("احفظها", "احفظيها"), Look.Go, "check", on = t.trim().length > 1) { own[m.id] = t.trim(); edit = null } } } }

private class Case(val id: String, val name: String, val why: String, val kind: String, val more: String = "")
private fun adminText(k: String, name: String, f: Boolean, child: Boolean, more: String): String { val hi = "السلام عليكم ورحمة الله"; val n = callName(name)
    return when (k) { "soon" -> if (child) "$hi\nنذكّركم بلقاء $n $more في مقرأة الارتقاء." else "$hi\n${if (f) "نذكّركِ بلقائكِ" else "نذكّرك بلقائك"} $more في مقرأة الارتقاء."
        "away" -> if (child) "$hi\nافتقدنا $n في لقاءات المقرأة. هل يناسبكم موعدٌ آخر فنرتّبه لكم؟" else if (f) "$hi\nافتقدناكِ يا $n في لقاءات المقرأة. هل يناسبكِ موعدٌ آخر فنرتّبه لكِ؟" else "$hi\nافتقدناك يا $n في لقاءات المقرأة. هل يناسبك موعدٌ آخر فنرتّبه لك؟"
        else -> if (child) "$hi\nنبشّركم: $n ${if (f) "مواظبةٌ في لقاءاتها، وتلاوتها" else "مواظبٌ في لقاءاته، وتلاوته"} تسرّنا. بارك الله لكم ${if (f) "فيها" else "فيه"}." else if (f) "$hi\nمواظبتكِ يا $n وتلاوتكِ تسرّنا. بارك الله فيكِ وثبّتكِ." else "$hi\nمواظبتك يا $n وتلاوتك تسرّنا. بارك الله فيك وثبّتك." } }
@Composable private fun AdminLetters(home: Query) { val d = home.data; val r = query("/admin/report?days=30"); val off = remember { mutableStateMapOf<String, Boolean>() }; var mail by remember { mutableStateOf<List<Letter>?>(null) }; val w = work(); val now = App.tick; var turn by remember { mutableIntStateOf(0) }
    val l = remember(d, r.data, turn) { if (d == null) emptyList() else agenda(d["halaqat"].list, midnight(now), midnight(now) + DAY, now, d["met"].list, d["excuses"].list).filter { it.state == "next" && !it.h["student"].no }.map { Case(it.h["student"]["id"].s, it.h["student"]["name"].s, "لقاؤه ${clock(it.at)}", "soon", "اليوم الساعة ${clock(it.at)} مع ${it.h["supervisor"].s}") } + (r.data?.get("students")?.list ?: emptyList()).let { s -> s.filter { it["meetings"].i >= 3 && pct(it["came"].i, it["meetings"].i) < 60 }.map { Case(it["student_id"].s, it["student"].s, "حضر ${ar(it["came"].i)} من ${ar(it["meetings"].i)}", "away") } + s.filter { it["meetings"].i >= 3 && it["came"].i == it["meetings"].i && it["rating"].f >= 3.4 }.map { Case(it["student_id"].s, it["student"].s, "حضر لقاءاته كلّها، وتلاوته حسنة", "great") } } }.distinctBy { it.kind + it.id }
    fun key(x: Case) = x.kind + x.id
    fun on(x: Case) = !(off[key(x)] ?: Said.lately(key(x)))
    val go = l.filter { on(it) }; val ready = d != null && (r.data != null || r.error != null); fun send() { w.run { val out = ArrayList<Letter>(); for (x in go.take(40)) runCatching { val p = Api.get("/admin/people/${x.id}")["person"]; val kid = p["child"].yes && p["guardian_phone"].yes; val f = p["gender"].s == "f"; out += Letter(x.name, f, if (kid) p["guardian_phone"].s else p["phone"].s, adminText(x.kind, x.name, f, kid, x.more)); Said.now(key(x)) }; if (out.isEmpty()) App.tell("تعذّر تجهيزها. أعد المحاولة.", true) else mail = out } }
    PageOf(home.load, r.load, sky = if (!ready) waiting(home.error) else if (l.isEmpty()) Low("لا رسالة تلزم اليوم", "رسائل التذكير والسؤال والشكر تُكتب هنا وحدها") else Low(lettersSay(l.size), "تُفتح في واتساب واحدةً واحدة", seat = deed(if (w.busy) "نكتبها…" else if (go.isEmpty()) g("اختر من ترسل إليه", "اختاري من ترسلين إليه") else "${g("جهّز", "جهّزي")} ${count(go.size, "رسالةً واحدة", "رسالتين", "رسائل", "رسالة")}", "send", go.isNotEmpty() && !w.busy) { send() })) { if (!ready) return@PageOf; if (l.isEmpty()) { one { Nothing_("s-note") }; return@PageOf }
        listOf(Triple("soon", "لقاءات اليوم", "تذكيرٌ لطيف"), Triple("away", "من يغيب كثيرًا", "سؤالٌ عنه، وعرض موعدٍ آخر"), Triple("great", "من يستحقّ الشكر", "كلمةٌ تثبّته")).forEach { (k, t, s) -> val x = l.filter { it.kind == k }; if (x.isNotEmpty()) one { Card { Head(t, s) { EndNote(ar(x.size)) }; Rows(x) { c -> Check(c.name, c.why + if (Said.lately(key(c))) "، كُتبت له قريبًا" else "", on(c)) { off[key(c)] = !it } } } } } }
    mail?.let { Courier("رسائل اليوم", it) { mail = null; off.clear(); turn++ } } }
