package org.alerteqaa.maqraa

import android.Manifest
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.IconButton
import androidx.compose.material3.ripple
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay

/** The phone's own recogniser: what is said, as words, while it is said. The maqraa neither keeps the sound nor receives it. */
object Ear {
    private var present = false; /** While a meeting holds the microphone, nothing else may. */ var held by mutableStateOf(false); val able get() = present && !held
    var on by mutableStateOf(false); private set
    var level by mutableFloatStateOf(0f); private set
    var trouble by mutableStateOf("")
    private val main = Handler(Looper.getMainLooper()); private var r: SpeechRecognizer? = null; private var heard: ((String, Boolean) -> Unit)? = null; private var keep = false; private var hints = emptyList<String>(); private var tries = 0; private var app: Context? = null; private var best = ""
    /** Tests have no recogniser, and must still show the buttons. */ var pretend = false
    fun check(c: Context) { present = pretend || runCatching { SpeechRecognizer.isRecognitionAvailable(c) }.getOrDefault(false) }
    private val offline get() = Api.plain.getBoolean("earoff", true)
    fun start(c: Context, words: List<String> = emptyList(), going: Boolean = false, said: (String, Boolean) -> Unit) { stop(); app = c.applicationContext; heard = said; keep = going; hints = words; tries = 0; trouble = ""; on = true; Recite.stop(); if (!pretend) listen() }
    fun stop() { on = false; keep = false; level = 0f; heard = null; main.removeCallbacksAndMessages(null); r?.let { x -> runCatching { x.cancel(); x.destroy() } }; r = null }
    private fun later(ms: Long) { main.removeCallbacksAndMessages(null); main.postDelayed({ if (on) listen() }, ms) }
    private fun listen() {
        val c = app ?: return; best = ""; val x = r ?: SpeechRecognizer.createSpeechRecognizer(c).also { r = it; it.setRecognitionListener(ears) }
        val i = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM).putExtra(RecognizerIntent.EXTRA_LANGUAGE, "ar-SA").putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true).putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, c.packageName).putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, offline)
        if (keep) i.putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_MINIMUM_LENGTH_MILLIS, 50_000L).putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 5000L).putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 5000L)
        if (Build.VERSION.SDK_INT >= 33 && hints.isNotEmpty()) i.putStringArrayListExtra(RecognizerIntent.EXTRA_BIASING_STRINGS, ArrayList(hints.take(60)))
        runCatching { x.startListening(i) }.onFailure { fail("تعذّر الاستماع على هذا الهاتف.") }
    }
    private fun fail(t: String) { val was = on; stop(); if (was) { trouble = t; App.tell(t, true) } }
    private val ears = object : RecognitionListener {
        private fun words(b: Bundle?) = b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull() ?: ""
        override fun onReadyForSpeech(p: Bundle?) { }; override fun onBeginningOfSpeech() { }; override fun onBufferReceived(b: ByteArray?) { }; override fun onEndOfSpeech() { level = 0f }; override fun onEvent(t: Int, p: Bundle?) { }
        override fun onRmsChanged(db: Float) { level = level * .5f + ((db + 2f) / 12f).coerceIn(0f, 1f) * .5f }
        override fun onPartialResults(p: Bundle?) { val t = words(p); if (t.isNotEmpty()) { best = t; tries = 0; heard?.invoke(t, false) } }
        override fun onResults(p: Bundle?) { val t = words(p).ifEmpty { best }; if (t.isNotEmpty()) heard?.invoke(t, true); if (keep && on) later(60) else stop() }
        override fun onError(e: Int) { if (!on) return; if (best.isNotEmpty()) { heard?.invoke(best, true); best = "" }
            when (e) {
                SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> if (keep) later(80) else stop()
                SpeechRecognizer.ERROR_RECOGNIZER_BUSY, SpeechRecognizer.ERROR_CLIENT, 11 -> if (tries++ < 4) { r?.let { runCatching { it.destroy() } }; r = null; later(350) } else fail(g("تعذّر الاستماع الآن. أعد المحاولة.", "تعذّر الاستماع الآن. أعيدي المحاولة."))
                SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> fail(g("الميكروفون محجوب. اسمح به من إعدادات الهاتف.", "الميكروفون محجوب. اسمحي به من إعدادات الهاتف."))
                // No Arabic on the phone itself: the phone's own service may hear it through the network.
                SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_NETWORK_TIMEOUT, SpeechRecognizer.ERROR_SERVER, 12, 13 -> if (offline) { Api.plain.edit().putBoolean("earoff", false).apply(); later(120) } else { Api.plain.edit().putBoolean("earoff", true).apply(); fail("التعرّف على الكلام في هاتفك يحتاج الشبكة الآن.") }
                else -> if (keep && tries++ < 6) later(400) else fail(g("تعذّر الاستماع الآن. أعد المحاولة.", "تعذّر الاستماع الآن. أعيدي المحاولة."))
            } }
    }
}
/** «أملِه بصوتك»: speaks into any long field. */
@Composable fun Dictate(now: String, set: (String) -> Unit) { val c = LocalContext.current; var mine by remember { mutableStateOf(false) }; val put by rememberUpdatedState(set); val value by rememberUpdatedState(now)
    val ask = asking(Manifest.permission.RECORD_AUDIO) { ok -> if (ok) { val base = value.trim(); mine = true; Ear.start(c) { t, _ -> put("$base $t".trim()) } } else App.tell(g("اسمح بالميكروفون لتملي بصوتك.", "اسمحي بالميكروفون لتملي بصوتك."), true) }
    LaunchedEffect(Ear.on) { if (!Ear.on) mine = false }; DisposableEffect(Unit) { onDispose { if (mine) Ear.stop() } }
    IconButton({ if (mine) Ear.stop() else ask() }) { if (mine) Wave({ Ear.level }, Modifier.size(28.dp, 24.dp), n = 7) else Icon("mic", 21.dp, about = g("أملِه بصوتك", "أمليه بصوتك")) } }

// ───── «المُسمِّع»: covered words uncover themselves as he recites ─────
@Composable fun TasmeeScreen(home: Query) {
    val c = LocalContext.current; val pairs = home.data?.get("halaqat")?.list ?: emptyList(); val h = pairs.filter { it["kind"].s != "tafsir" }.firstOrNull { it["portion"].span != null }; val wird = h?.get("portion")?.span
    var own by remember { mutableStateOf(Nav.span) }; LaunchedEffect(Unit) { Nav.span = null }; val x = own ?: wird; var pick by remember { mutableStateOf<Span?>(null) }; var round by remember { mutableIntStateOf(0) }; var bad by remember { mutableStateOf(false) }
    val words by produceState<List<Word>>(emptyList(), x, round) { value = emptyList(); bad = false; if (x != null) value = try { Quran.words(x) } catch (e: Exception) { bad = true; emptyList() } }
    if (x == null || bad || words.isEmpty()) PageOf(home.load) { if (x == null) one { Card { Empty("mushaf", g("ماذا تُسمِّع؟", "ماذا تُسمِّعين؟"), g("اختر سورةً أو آياتٍ تحفظها، فتُستر أمامك وتنكشف كلمةً كلمةً وأنت تقرأ.", "اختاري سورةً أو آياتٍ تحفظينها، فتُستر أمامك وتنكشف كلمةً كلمةً وأنت تقرئين.")); Btn(g("اختر المقطع", "اختاري المقطع"), icon = "mushaf") { pick = sp(78, 1, 78, 10) } } } else one { Wait(if (bad) ApiError(0, "offline") else null) { round++ } } }
    else key(x, round) { Hearing(x, words, x == wird, { pick = x }, { round++ }) { if (h != null && x == wird) App.scope.launchQuiet { Api.post("/student/ticks", obj("key" to "wird:${h["id"].s}", "on" to true)); App.load(App.home) } } }
    pick?.let { p -> Sheet(g("ماذا تُسمِّع؟", "ماذا تُسمِّعين؟"), close = { pick = null }) { SpanPick(p) { pick = it }; Btn(g("ابدأ", "ابدئي"), Look.Go) { own = p; round++; pick = null }; if (wird != null && x != wird) Btn("وِردي: ${spanText(wird)}", Look.Soft) { own = null; round++; pick = null } } }
}
@Composable private fun Hearing(x: Span, words: List<Word>, isWird: Boolean, change: () -> Unit, again: () -> Unit, finished: () -> Unit) {
    val c = LocalContext.current; val said = remember { words.filter { !it.end } }; val track = remember { Follow.Track(said.map { it.text }, x.from.a <= 2) }; var turn by remember { mutableIntStateOf(0) }; var peek by remember { mutableStateOf(false) }; var starts by remember { mutableStateOf(false) }; var still by remember { mutableLongStateOf(0L) }; var ended by remember { mutableStateOf(false) }
    val ayat = remember { words.groupBy { it.s * 1000 + it.a }.toList() }; val list = rememberLazyListState(); val tap = rememberTap(); turn.let { }
    val here = said.getOrNull(track.done); val at = if (here == null) ayat.size - 1 else ayat.indexOfFirst { it.first == here.s * 1000 + here.a }
    fun end() { Ear.stop(); if (!ended) { ended = true; Api.plain.edit().putBoolean("recited", true).apply(); if (track.share >= .8f) finished() } }
    val ask = asking(Manifest.permission.RECORD_AUDIO) { ok -> if (ok) { track.begin(); still = System.currentTimeMillis(); Ear.start(c, said.drop(track.done).take(60).map { it.text }, true) { t, last -> val was = track.done; track.hear(t); if (last) track.begin(); if (track.done != was) { still = System.currentTimeMillis(); tap() }; turn++; if (track.over) end() } } else App.tell(g("اسمح بالميكروفون ليتابعك.", "اسمحي بالميكروفون ليتابعك."), true) }
    DisposableEffect(Unit) { onDispose { Ear.stop() } }; LaunchedEffect(at) { if (at > 0) list.animateScrollToItem(at + 1, -120) }
    var stuck by remember { mutableStateOf(false) }; LaunchedEffect(Ear.on) { while (Ear.on) { delay(700); stuck = System.currentTimeMillis() - still > 7000 }; stuck = false }
    if (ended || track.over) { Result(x, said, track, isWird, again); return }
    Column(Modifier.fillMaxSize()) {
        LazyColumn(Modifier.weight(1f), list, PaddingValues(16.dp, 6.dp, 16.dp, 24.dp), verticalArrangement = Arrangement.spacedBy(13.dp)) {
            item { Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(9.dp)) { Column(Modifier.weight(1f)) { Txt(spanText(x), T.titleLarge); Txt(if (Ear.on) g("أسمعك… اقرأ على مهلك", "أسمعك… اقرئي على مهلك") else g("اضغط الميكروفون واقرأ من حفظك", "اضغطي الميكروفون واقرئي من حفظك"), T.bodySmall) }; Btn(g("غيّره", "غيّريه"), Look.Soft, "edit", wide = false, small = true) { Ear.stop(); change() } } }
            itemsIndexed(ayat, { _, a -> a.first }) { i, (code, l) -> val first = l.first()
                val shape = RoundedCornerShape(24.dp); Box(Modifier.fillMaxWidth().clip(shape).background(if (i == at) Paper else Color.Transparent).padding(if (i == at) 14.dp else 8.dp, 10.dp)) { FlowRow(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) { l.forEach { w -> if (w.end) Glyph(w, 30f) else { val n = said.indexOf(w); val s = track.state[n]; val shown = s > 0 || peek && i == at || starts && w === first; Dotted(if (s == 2) Purple else if (s == 3) Green else null) { Glyph(w, 30f, !shown) } } } } } }
        }
        Column(Modifier.fillMaxWidth().soft(34.dp, a = .22f, dy = (-6).dp).clip(RoundedCornerShape(topStart = 34.dp, topEnd = 34.dp)).background(Paper).padding(18.dp, 15.dp), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
            Meter(track.done / said.size.toFloat()); if (stuck) Txt("توقّفت؟ أفتح عليك كلمة", T.titleSmall, Green)
            Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                Bubble("hand", g("افتح عليّ", "افتحي عليّ")) { track.open(); still = System.currentTimeMillis(); turn++; if (track.over) end() }
                val src = remember { MutableInteractionSource() }; Box(Modifier.press(src, .93f).size(82.dp).soft(41.dp, if (Ear.on) Leafy else Color(0xFF4A3E98), .5f, 18.dp, 8.dp).clip(CircleShape).background(if (Ear.on) GreenFill else PurpleFill).clickable(src, ripple(), role = Role.Button) { if (Ear.on) Ear.stop() else ask() }, Alignment.Center) { if (Ear.on) Wave({ Ear.level }, Modifier.size(46.dp, 34.dp), color = Color.White, n = 9) else Icon("mic", 34.dp, Color.White, about = g("ابدأ التسميع", "ابدئي التسميع")) }
                Bubble(if (peek) "eye-off" else "eye", if (peek) g("استرها", "استريها") else g("أرني", "أريني")) { peek = !peek }
            }
            if (Ear.trouble.isNotEmpty()) Alert(Ear.trouble, "mic-off")
            Row(verticalAlignment = Alignment.CenterVertically) { Chip("أوائل الآيات ظاهرة", starts) { starts = !starts }; Spacer(Modifier.weight(1f)); if (track.done > 0) Link("انتهيت", "check") { end() } }
        }
    }
}
@Composable private fun Bubble(icon: String, t: String, act: () -> Unit) = Column(Modifier.width(92.dp).clip(RoundedCornerShape(20.dp)).clickable(role = Role.Button, onClick = act).padding(vertical = 6.dp), Arrangement.spacedBy(5.dp), Alignment.CenterHorizontally) { Box(Modifier.size(48.dp).clip(CircleShape).background(Tint), Alignment.Center) { Icon(icon, 23.dp) }; Txt(t, T.labelMedium, lines = 1) }
/** What needs saying of a word is said under it, never on it. */
@Composable private fun Dotted(c: Color?, content: @Composable () -> Unit) = Box(Modifier.drawBehind { if (c != null) drawCircle(c, 3.dp.toPx(), androidx.compose.ui.geometry.Offset(size.width / 2, size.height + 2.dp.toPx())) }) { content() }
@Composable private fun Result(x: Span, said: List<Word>, t: Follow.Track, isWird: Boolean, again: () -> Unit) { val soft = remember { t.unsure().map { said[it] } }; val opened = remember { t.opened().map { said[it] } }; val p = (t.share * 100).toInt(); val w = work(); var sent by remember { mutableStateOf(false) }; val weak = (soft + opened).distinctBy { it.s * 1000 + it.a }
    PageOf { one { Hero { Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) { Joy { Ring(p / 100f, 128.dp, 12.dp) { Txt("${ar(p)}٪", T.headlineMedium) } }; Txt(if (p >= 97 && opened.isEmpty()) "سمّعتها كاملةً، ثبّتها الله" else if (p >= 80) "أحسنت، حفظٌ حسن" else "بارك الله فيك، تحتاج إعادة", T.headlineSmall, align = TextAlign.Center); Txt(spanText(x) + if (opened.isNotEmpty()) "، وفُتح عليك في ${count(opened.size, "كلمة", "كلمتين", "كلمات", "كلمةً")}" else "", align = TextAlign.Center); if (isWird && p >= 80) Pill(g("عُلّم وِردك، ويراه شيخك", "عُلّم وِردك، وتراه معلّمتك"), Wash, Green, "check") } } }
        if (weak.isNotEmpty()) one { Card { Head(g("راجع هذه بعينك", "راجعي هذه بعينك"), g("لم أتبيّنها من صوتك، أو فُتح عليك فيها. والحكم لشيخك", "لم أتبيّنها من صوتك، أو فُتح عليك فيها. والحكم لمعلّمتك"), "eye"); Rows(weak.take(12)) { v -> Row(Modifier.fillMaxWidth().padding(vertical = 5.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { WordAt(v.s, v.a, v.w, 34f); Txt("${SURAHS[v.s - 1]} ${ar(v.a)}", T.titleSmall, modifier = Modifier.weight(1f)); Round("sound", g("اسمع الآية", "اسمعي الآية"), fill = Tint) { Recite.play(one(v.s, v.a), "ts${v.s}:${v.a}") } } } } }
        one { Column(verticalArrangement = Arrangement.spacedBy(9.dp)) { Btn(g("سمّعها مرّةً أخرى", "سمّعيها مرّةً أخرى"), if (p >= 97) Look.Soft else Look.Go, "refresh", act = again); if (weak.isNotEmpty() && !sent) Btn("تعود إليّ في مراجعة الغد", Look.Soft, "swap", on = !w.busy) { w.run("تعود إليك غدًا إن شاء الله.", { sent = true; App.refresh("/student/progress") }) { for (n in weak.map { pageOf(Ref(it.s, it.a)) }.distinct().take(4)) Api.post("/student/reviews", obj("from" to n, "to" to n, "firm" to false)) } }; Btn("تحدّي الحفظ", Look.Soft, "tiles") { Nav.step = "tasmee"; Nav.span = x; Nav.go("/app/challenge") }; Btn(g("عُد إلى يومك", "عودي إلى يومك"), Look.Line) { Nav.back() } } }
        one { Txt("يتابع المُسمِّع حفظك كلمةً كلمة، ولا يحكم على تجويدك. وصوتك يعالجه هاتفك، ولا تحفظه المقرأة.", T.bodySmall, align = TextAlign.Center, modifier = Modifier.fillMaxWidth()) } } }
