package org.alerteqaa.maqraa

import android.content.Context
import android.graphics.Typeface
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.DataOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.text.Normalizer
import java.util.concurrent.ConcurrentHashMap
import java.util.zip.Inflater

class Word(val g: String, val s: Int, val a: Int, val w: Int, val text: String, val end: Boolean, val page: Int)
class Row_(val surah: Int, val basmala: Boolean, val words: List<Word>, val full: Boolean)
class Page(val n: Int, val em: Float, val rows: List<Row_>)

/** The Madina mushaf, page by page: words and that page's own font, fetched once and then kept on the phone. */
object Quran {
    private val pages = ConcurrentHashMap<Int, Page>(); private val fonts = ConcurrentHashMap<String, FontFamily>()
    private val dir get() = File(Api.dir, "mushaf").apply { mkdirs() }
    private fun name(n: Int) = "%03d".format(java.util.Locale.ROOT, n)
    /** Tests read the site's own folder. */
    var local: File? = null
    private suspend fun kept(file: String, path: String, turn: (ByteArray) -> ByteArray = { it }): File = withContext(Dispatchers.IO) {
        val f = File(dir, file); if (f.length() > 0) return@withContext f
        val b = turn(local?.let { File(it, path).readBytes() } ?: Api.file(path)); val t = File(dir, "$file.part${Thread.currentThread().id}"); t.writeBytes(b); t.renameTo(f); f
    }
    suspend fun font(key: String): FontFamily = fonts[key] ?: withContext(Dispatchers.IO) { val f = kept("$key.ttf", "/_q/f/$key.woff", ::unwrap); FontFamily(androidx.compose.ui.text.font.Typeface(Typeface.createFromFile(f))).also { fonts[key] = it } }
    fun ready(key: String) = fonts[key]
    fun fontKey(p: Int) = "p" + name(p)
    suspend fun page(n: Int): Page = pages[n] ?: coroutineScope {
        val font = async { font(fontKey(n)) }
        val raw = J(JSONObject(kept("${name(n)}.json", "/_q/p/${name(n)}.json").readText())); val width = raw["width"].f
        val rows = raw["lines"].list.map { l -> if (l["s"].yes) Row_(l["s"].i, false, emptyList(), false) else if (l["b"].yes) Row_(0, true, emptyList(), false) else Row_(0, false, l["t"].list.map { t -> val r = t[1].s.split(':').map { it.toIntOrNull() ?: 0 }; Word(t[0].s, r.getOrElse(0) { 0 }, r.getOrElse(1) { 0 }, r.getOrElse(2) { 0 }, t[2].s, t[2].no, n) }, l["w"].f > width * .93) }
        if (rows.any { it.basmala }) font("bsml")
        font.await(); Page(n, (width / 2048).toFloat(), rows).also { pages[n] = it }
    }
    suspend fun words(x: Span): List<Word> = coroutineScope { val a = pageOf(x.from); (a..minOf(pageOf(x.to), a + 7)).map { async { page(it) } }.awaitAll().flatMap { p -> p.rows.flatMap { it.words } }.filter { it.s > 0 && it.s * 1000 + it.a in x.from.code..x.to.code } }
    suspend fun word(s: Int, a: Int, w: Int): Word? { val n = pageOf(Ref(s, a)); for (p in n..minOf(604, n + 1)) page(p).rows.forEach { r -> r.words.firstOrNull { it.s == s && it.a == a && it.w == w }?.let { return it } }; return null }
    fun stored(): Int = (1..604).count { File(dir, "${name(it)}.json").exists() && File(dir, "${fontKey(it)}.ttf").exists() }
    suspend fun store(range: IntRange, step: (Int) -> Unit) = coroutineScope { val gate = Semaphore(4); var n = 0; kept("bsml.ttf", "/_q/f/bsml.woff", ::unwrap); range.map { p -> launch { gate.withPermit { kept("${name(p)}.json", "/_q/p/${name(p)}.json"); kept("${fontKey(p)}.ttf", "/_q/f/${fontKey(p)}.woff", ::unwrap); withContext(Dispatchers.Main) { step(++n) } } } }.forEach { it.join() } }

    /** A web font is an ordinary font with each table squeezed: opened here, so the site's own files serve the app. */
    fun unwrap(b: ByteArray): ByteArray {
        val h = ByteBuffer.wrap(b); if (h.getInt(0) != 0x774F4646) return b
        val n = h.getShort(12).toInt(); class Tb(val tag: Int, val sum: Int, val data: ByteArray)
        val tables = (0 until n).map { i -> val o = 44 + i * 20; val off = h.getInt(o + 4); val small = h.getInt(o + 8); val big = h.getInt(o + 12); val d = if (small == big) b.copyOfRange(off, off + big) else ByteArray(big).also { out -> Inflater().run { setInput(b, off, small); var at = 0; while (at < big && !finished()) { val k = inflate(out, at, big - at); if (k == 0) break; at += k }; end() } }; Tb(h.getInt(o), h.getInt(o + 16), d) }
        val bytes = ByteArrayOutputStream(); val w = DataOutputStream(bytes); val pow = Integer.highestOneBit(n); w.writeInt(h.getInt(4)); w.writeShort(n); w.writeShort(pow * 16); w.writeShort(Integer.numberOfTrailingZeros(pow)); w.writeShort((n - pow) * 16)
        var at = 12 + n * 16; for (t in tables) { w.writeInt(t.tag); w.writeInt(t.sum); w.writeInt(at); w.writeInt(t.data.size); at += (t.data.size + 3) / 4 * 4 }
        for (t in tables) { w.write(t.data); repeat((4 - t.data.size % 4) % 4) { w.write(0) } }
        return bytes.toByteArray()
    }

    // ───── Verses that resemble one another ─────
    private var table: J? = null
    suspend fun twins(c: Context, x: Span): List<Pair<Ref, List<Ref>>> = withContext(Dispatchers.IO) {
        val t = table ?: J(JSONObject(c.assets.open("twins.json").bufferedReader().readText())).also { table = it }; val out = ArrayList<Pair<Ref, List<Ref>>>()
        for (i in x.from.index..x.to.index) { val r = refAt(i); val like = t["${r.s}:${r.a}"].list; if (like.isNotEmpty()) out += r to like.map { val (s, a) = it.s.split(':'); Ref(s.toInt(), a.toInt()) } }; out
    }
    fun plain(w: String) = Normalizer.normalize(w, Normalizer.Form.NFD).replace(Regex("[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]"), "").replace(Regex("[ٱأإآ]"), "ا").replace('ى', 'ي').replace(Regex("[ءئؤ]"), "")
    fun differ(a: List<Word>, b: List<Word>): List<Pair<List<Word>, List<Word>>> {
        val x = a.map { plain(it.text) }; val y = b.map { plain(it.text) }; val l = Array(x.size + 1) { IntArray(y.size + 1) }
        for (i in x.indices.reversed()) for (j in y.indices.reversed()) l[i][j] = if (x[i] == y[j]) l[i + 1][j + 1] + 1 else maxOf(l[i + 1][j], l[i][j + 1])
        val out = ArrayList<Pair<List<Word>, List<Word>>>(); var i = 0; var j = 0; var p = ArrayList<Word>(); var q = ArrayList<Word>()
        fun flush() { if (p.isNotEmpty() || q.isNotEmpty()) out += p to q; p = ArrayList(); q = ArrayList() }
        while (i < x.size || j < y.size) if (i < x.size && j < y.size && x[i] == y[j]) { flush(); i++; j++ } else if (j >= y.size || (i < x.size && l[i + 1][j] >= l[i][j + 1])) p += a[i++] else q += b[j++]
        flush(); return out
    }
}

private fun glyph(size: TextUnit, font: FontFamily) = TextStyle(fontFamily = font, fontSize = size, lineHeight = TextUnit.Unspecified, textDirection = TextDirection.Rtl, platformStyle = PlatformTextStyle(includeFontPadding = false))
/** The size is the page's own: it does not follow the phone's text size, or the lines would break. */
@Composable fun fixed(dp: Float) = with(LocalDensity.current) { dp.dp.toPx().toSp() }
@Composable fun Glyph(w: Word, size: Float, hidden: Boolean = false, modifier: Modifier = Modifier) { val f = Quran.ready(Quran.fontKey(w.page)); if (f != null) Text(w.g, modifier.then(if (hidden) Modifier.clip(RoundedCornerShape(8.dp)).background(Tint2) else Modifier), color = if (hidden) Color.Transparent else Purple, style = glyph(fixed(size), f), softWrap = false) }
/** How wide each of these words is for a size of one: so lines are counted before anything is drawn. */
@Composable fun rememberWidths(l: List<Word>): List<Float> { val tm = rememberTextMeasurer(); val d = LocalDensity.current; return remember(l, tm, d) { val px = with(d) { 100.dp.toPx() }; l.map { w -> Quran.ready(Quran.fontKey(w.page))?.let { f -> tm.measure(w.g, glyph(with(d) { px.toSp() }, f), softWrap = false, maxLines = 1).size.width / px } ?: 1.6f } } }
@Composable fun WordAt(s: Int, a: Int, w: Int, size: Float = 34f) { val x by produceState<Word?>(null, s, a, w) { value = runCatching { Quran.word(s, a, w) }.getOrNull() }; Box(Modifier.heightIn(min = (size * 1.6f).dp), Alignment.Center) { x?.let { Glyph(it, size) } } }
@OptIn(ExperimentalLayoutApi::class) @Composable
fun Glyphs(words: List<Word>, size: Float = 28f, center: Boolean = false, hidden: (Int) -> Boolean = { false }, under: (Word) -> Int = { 0 }, tap: ((Word) -> Unit)? = null) = FlowRow(Modifier.fillMaxWidth(), Arrangement.spacedBy(5.dp, if (center) Alignment.CenterHorizontally else Alignment.Start), Arrangement.spacedBy(5.dp)) { words.forEachIndexed { i, w -> Glyph(w, size, hidden(i), Modifier.under(under(w)).then(if (tap != null && !w.end) Modifier.clickable { tap(w) } else Modifier)) } }
/** The place itself, said beneath the word and never on it: 1 a dot for a note, 2 a line for the word chosen now. */
private fun Modifier.under(k: Int): Modifier = if (k == 0) this else drawBehind { if (k == 2) drawLine(Green, Offset(size.width * .06f, size.height), Offset(size.width * .94f, size.height), 3.dp.toPx(), StrokeCap.Round) else drawCircle(Purple, 2.6.dp.toPx(), Offset(size.width / 2, size.height - 1.dp.toPx())) }
private fun J.on(w: Word) = this["s"].i == w.s && this["a"].i == w.a && this["w"].i == w.w && !w.end
private fun Word.same(x: Word?) = x != null && s == x.s && a == x.a && w == x.w && !end
fun placeOf(w: Word) = "${SURAHS[w.s - 1]}، الآية ${ar(w.a)}، الكلمة ${ar(w.w)}"
/** What each kind of sheikh looks for, the most his own first. The sheikh of tafsir marks no slips: he writes a benefit. */
fun groupsFor(kind: String): List<String> = when (kind) { "tafsir" -> emptyList(); "ijazah" -> listOf("لحنٌ جليّ", "التجويد", "الوقف", "الحفظ"); else -> listOf("الحفظ", "لحنٌ جليّ", "التجويد", "الوقف") }

@Composable fun SurahName(s: Int) = Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Tint).padding(5.dp), Alignment.Center) { Txt("سورة ${SURAHS[s - 1]}", T.titleSmall) }
@Composable fun Basmala(size: Float) { val f by produceState(Quran.ready("bsml")) { if (value == null) value = runCatching { Quran.font("bsml") }.getOrNull() }; f?.let { Text("ﭑﭒﭓ", Modifier.fillMaxWidth(), color = Purple, textAlign = TextAlign.Center, style = glyph(fixed(size), it)) } }
@Composable
fun Passage(x: Span, size: Float = 28f, notes: List<J> = emptyList(), chosen: Word? = null, fit: Float = 0f, tap: ((Word) -> Unit)? = null) {
    var failed by remember(x) { mutableStateOf(false) }; var turn by remember { mutableIntStateOf(0) }
    val words by produceState<List<Word>>(emptyList(), x, turn) { failed = false; value = try { Quran.words(x) } catch (e: Exception) { failed = true; emptyList() } }
    if (failed) Column { Alert("تعذّر فتح المصحف. تحقّق من الشبكة."); Link(g("أعد", "أعيدي"), "refresh") { turn++ } } else if (words.isEmpty()) Wait()
    else BoxWithConstraints(Modifier.fillMaxWidth()) { // [fit]: the height it should fill, when it has the whole screen
        val z = if (fit > 0f) kotlin.math.sqrt(maxWidth.value * fit / (words.size * 4.1f)).coerceIn(20f, 66f) * size else size
        Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp)) { words.groupBy { it.s }.forEach { (s, l) -> if (l[0].a == 1) { SurahName(s); if (s != 1 && s != 9) Basmala(z) }; Glyphs(l, z, under = { w -> if (w.same(chosen)) 2 else if (notes.any { it.on(w) }) 1 else 0 }, tap = tap) } } }
}
/** One page exactly as printed. No colour is ever put on the words: what needs saying is said in the margin and beneath. [full]: it fills the height it is given. */
@Composable
fun Leaf(p: Page?, max: Float = 40f, notes: List<J> = emptyList(), span: Span? = null, point: Triple<Int, Int, Int>? = null, onNotes: ((List<J>) -> Unit)? = null, chosen: Word? = null, full: Boolean = false, tap: ((Word) -> Unit)? = null) = BoxWithConstraints(if (full) Modifier.fillMaxSize() else Modifier.fillMaxWidth(), Alignment.Center) {
    if (p == null) { Box(Modifier.fillMaxWidth().height(maxWidth * 1.2f), Alignment.Center) { Wait() }; return@BoxWithConstraints }
    val side = if (full) 13f else 20f; val em = maxOf(p.em * 1.03f, 11f); val wide = (maxWidth.value - side * 2) / em; val size = if (full) minOf(wide, maxHeight.value / maxOf(p.rows.size, 9) / 1.72f) else minOf(max, wide)
    val font = Quran.ready(Quran.fontKey(p.n)) ?: return@BoxWithConstraints; val style = glyph(fixed(size), font); val spread = full && p.rows.size > 11
    Column(if (full) Modifier.widthIn(max = (size * em + side * 2).dp).then(if (spread) Modifier.fillMaxHeight() else Modifier) else Modifier.fillMaxWidth(), if (spread) Arrangement.SpaceBetween else Arrangement.spacedBy((size * .16f).dp), Alignment.CenterHorizontally) {
        for (r in p.rows) when {
            r.surah > 0 -> SurahName(r.surah)
            r.basmala -> Basmala(size)
            else -> {
                val mine = notes.filter { k -> r.words.any { k.on(it) } }; val inside = span != null && r.words.any { it.s > 0 && it.s * 1000 + it.a in span.from.code..span.to.code }; val flag = Flags.list.any { k -> r.words.any { it.s == k.s && it.a == k.a && it.w == k.w && !it.end } }; val here = point != null && r.words.any { it.s == point.first && it.a == point.second && it.w == point.third && !it.end }
                Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.width((side - 2).dp).fillMaxHeight(), Alignment.CenterStart) { if (inside) Box(Modifier.width(3.dp).fillMaxHeight().clip(CircleShape).background(Green)) }
                    Row(Modifier.weight(1f), if (r.full) Arrangement.SpaceBetween else Arrangement.spacedBy((size * .16f).dp, Alignment.CenterHorizontally)) { for (w in r.words) Text(w.g, Modifier.under(if (w.same(chosen)) 2 else if (mine.any { it.on(w) }) 1 else 0).then(if (tap != null && !w.end) Modifier.clickable { tap(w) } else Modifier), color = Purple, style = style, softWrap = false) }
                    Box(Modifier.width((side + 2).dp), Alignment.Center) { if (here) Icon("next", 20.dp, Green, 3.2f) else Column(horizontalAlignment = Alignment.CenterHorizontally) { if (flag) Icon("bookmark", 16.dp, Green, 2.6f); if (mine.isNotEmpty()) Box(Modifier.size(if (mine.size > 1) 17.dp else 10.dp).clip(CircleShape).background(if (mine.all { it["done"].yes }) Leafy else Solid).clickable(onNotes != null) { onNotes?.invoke(mine) }, Alignment.Center) { if (mine.size > 1) Txt(ar(mine.size), T.labelSmall, Color.White) } } }
                }
            }
        }
        if (!full) Txt(ar(p.n), T.titleSmall)
    }
}
/** The whole screen for the mushaf: the page, or the passage alone in the largest letters that fit. Its bar hides by itself. */
@Composable fun FullMushaf(page: Int, span: Span?, notes: List<J>, point: Triple<Int, Int, Int>?, chosen: Word?, turn: ((Int) -> Unit)?, tap: ((Word) -> Unit)?, close: () -> Unit) = androidx.compose.ui.window.Dialog(close, androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
    val view = androidx.compose.ui.platform.LocalView.current; LaunchedEffect(Unit) { (view.parent as? androidx.compose.ui.window.DialogWindowProvider)?.window?.let { w -> w.addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON); androidx.core.view.WindowInsetsControllerCompat(w, view).run { systemBarsBehavior = androidx.core.view.WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE; hide(androidx.core.view.WindowInsetsCompat.Type.systemBars()) } } }
    var text by remember { mutableStateOf(span != null && Api.plain.getBoolean("fulltext", false)) }; var zoom by remember { mutableFloatStateOf(1f) }; var bar by remember { mutableStateOf(true) }; LaunchedEffect(bar, page, zoom, text) { if (bar) { kotlinx.coroutines.delay(5000); bar = false } }; val go by rememberUpdatedState(turn); val n by rememberUpdatedState(page)
    androidx.compose.runtime.CompositionLocalProvider(androidx.compose.material3.LocalContentColor provides Purple) { Box(Modifier.fillMaxSize().background(Paper).displayCutoutPadding()) {
        if (text && span != null) BoxWithConstraints(Modifier.fillMaxSize()) { val h = maxHeight.value; Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).heightIn(min = maxHeight).padding(16.dp, 12.dp), Arrangement.Center) { Passage(span, zoom, notes, chosen, h - 60f, tap) } }
        else Box(Modifier.fillMaxSize().padding(vertical = 8.dp).pointerInput(Unit) { var x = 0f; detectHorizontalDragGestures(onDragStart = { x = 0f }, onDragEnd = { if (kotlin.math.abs(x) > 60.dp.toPx()) go?.invoke((n + if (x > 0) 1 else -1).coerceIn(1, 604)) }) { c, dx -> c.consume(); x += dx } }) { Leaf(rememberPage(page), notes = notes, span = span?.takeIf { page in pagesOf(it) }, point = point, chosen = chosen, full = true, tap = tap) }
        if (bar) Row(Modifier.align(Alignment.BottomCenter).padding(12.dp).fillMaxWidth().soft(28.dp, a = .35f, blur = 16.dp, dy = 7.dp).clip(RoundedCornerShape(28.dp)).background(if (Shade.night) Tint2 else Color.White).border(1.dp, Tint2, RoundedCornerShape(28.dp)).padding(7.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
            Round("shrink", "صغّر", fill = Tint, act = close); Column(Modifier.weight(1f)) { Txt(if (text && span != null) spanText(span) else SURAHS[surahOf(page)], T.titleSmall, lines = 1); if (!text) Txt("صفحة ${ar(page)}", T.labelSmall) }
            if (text) { Round("minus", "أصغر", zoom > .55f, Tint) { zoom -= .12f }; Round("plus", "أكبر", zoom < 1.9f, Tint) { zoom += .12f } } else if (turn != null) { Round("back", "الصفحة السابقة", page > 1, Tint) { turn(page - 1) }; Round("next", "الصفحة التالية", page < 604, Tint) { turn(page + 1) } }
            if (span != null) Chip(if (text) "الصفحة" else "المقطع", icon = if (text) "page" else "list") { text = !text; Api.plain.edit().putBoolean("fulltext", text).apply() }
        } else Box(Modifier.align(Alignment.BottomStart).padding(8.dp)) { Round("more", "الأدوات", fill = Tint2.copy(alpha = .75f), size = 38.dp) { bar = true } }
    } }
}
/** A word touched outside the meeting: the sheikh sends what to mend, by his kind; the student asks about it; anyone hears it. */
@Composable private fun WordSheet(w: Word, student: Boolean, places: List<J>, close: () -> Unit) = Sheet(placeOf(w), if (places.isEmpty()) "" else if (student) g("اسأل عنها شيخك، أو اسمعها", "اسألي عنها معلّمتك، أو اسمعيها") else g("تصله مهمّةً تظهر في يومه", "تصلها مهمّةً تظهر في يومها"), close) {
    var at by remember { mutableIntStateOf(0) }; val x = places.getOrNull(at); var picked by remember { mutableStateOf("") }; var t by remember { mutableStateOf("") }; var lesson by remember { mutableStateOf(false) }; val job = work(); val v = one(w.s, w.a)
    Box(Modifier.fillMaxWidth(), Alignment.Center) { Glyph(w, 52f) }; Row(verticalAlignment = Alignment.CenterVertically) { Listen(v, "w${w.s}:${w.a}", g("اسمع آيتها", "اسمعي آيتها")); TwinLink(v) }; FlagRow(w)
    if (x != null) { val id = x["halaqa"].s.ifEmpty { x["id"].s }; val k = kind(x["kind"].s); if (places.size > 1) Side { places.forEachIndexed { i, p -> Chip(kind(p["kind"].s).label, i == at) { at = i; picked = "" } } }
        if (student) { Field("سؤالك عن هذه الكلمة", t, { t = it }, 600, 3); Btn(g("أرسل السؤال", "أرسلي السؤال"), Look.Go, "send", on = t.trim().length > 2 && !job.busy) { job.run("وصل سؤالك.", close) { if (Api.post("/student/questions", obj("halaqa" to id, "body" to "في «${placeOf(w)}»: ${t.trim()}".take(600), "s" to w.s, "a" to w.a))["full"].yes) throw ApiError(409, "many_tasks") } } }
        else { groupsFor(k.key).forEach { g -> Txt(g, T.titleSmall); Wrap { MARKS.filter { it.group == g }.forEach { m -> Chip(m.label, picked == m.label) { picked = if (picked == m.label) "" else m.label } } } }; if (!k.recite) Btn(g("اكتب فائدةً في هذه الآية", "اكتبي فائدةً في هذه الآية"), Look.Go, "bookmark") { lesson = true }; Field(if (k.recite) "كلمةٌ معها (إن شئت)" else g("أو ما تريده منه فيها", "أو ما تريدينه منها فيها"), t, { t = it }, 60, 2)
            Btn(g("أرسلها له", "أرسليها لها"), if (k.recite) Look.Go else Look.Soft, "send", on = (picked.isNotEmpty() || t.trim().length > 1) && !job.busy) { job.run(g("وصلته الملاحظة.", "وصلتها الملاحظة."), close) { Api.post("/supervisor/halaqat/$id/tasks", obj("title" to listOf(picked, "${SURAHS[w.s - 1]} ${ar(w.a)}، الكلمة ${ar(w.w)}", t.trim()).filter { it.isNotEmpty() }.joinToString(": ").take(120), "daily" to false)) } }; if (lesson) LessonSheet(listOf(id to "له"), v, { lesson = false }) } } }
@Composable fun rememberPage(n: Int): Page? = produceState<Page?>(null, n) { value = null; while (value == null) { value = runCatching { Quran.page(n) }.getOrNull(); if (value == null) kotlinx.coroutines.delay(4000) } }.value

// ───── Verses that resemble these ─────
@Composable fun TwinLink(x: Span, chip: Boolean = false) {
    val c = LocalContext.current; val list by produceState<List<Pair<Ref, List<Ref>>>>(emptyList(), x) { value = runCatching { Quran.twins(c, x) }.getOrDefault(emptyList()) }; var open by remember { mutableStateOf(false) }
    if (list.isNotEmpty()) { val t = if (x.from == x.to) list[0].second.size.let { n -> if (n == 1) "تشبهها آيةٌ واحدة" else if (n == 2) "تشبهها آيتان" else "تشبهها ${count(n, "", "", "آيات", "آيةً")}" } else count(list.size, "فيه آيةٌ تتشابه", "فيه آيتان تتشابهان", "آيات تتشابه", "آيةً تتشابه"); if (chip) Chip(t, icon = "copy") { open = true } else if (LocalPage.current) InkLink(t, "swap") { open = true } else Link(t, "copy") { open = true } }
    if (open) TwinSheet(x, list) { open = false }
}
@Composable private fun TwinSheet(x: Span, list: List<Pair<Ref, List<Ref>>>, close: () -> Unit) = Sheet("متشابهات ${spanText(x)}", count(list.size, "آيةٌ واحدة تشبه غيرها", "آيتان تشبهان غيرهما", "آيات تشبه غيرها", "آيةً تشبه غيرها"), close) {
    var at by remember { mutableIntStateOf(0) }; var which by remember { mutableIntStateOf(0) }; val (me, like) = list[at]; val other = like[which.coerceAtMost(like.size - 1)]; fun name(r: Ref) = "${SURAHS[r.s - 1]} ${ar(r.a)}"
    if (list.size > 1) Side { list.forEachIndexed { i, t -> Chip(name(t.first), i == at) { at = i; which = 0 } } }
    if (like.size > 1) Side { like.forEachIndexed { i, r -> Chip(name(r), r == other) { which = i } } }
    val pair by produceState<Pair<List<Word>, List<Word>>?>(null, me, other) { value = null; value = runCatching { Quran.words(Span(me, me)).filter { !it.end } to Quran.words(Span(other, other)).filter { !it.end } }.getOrNull() }
    pair?.let { (a, b) ->
        for ((r, w) in listOf(me to a, other to b)) { Row(verticalAlignment = Alignment.CenterVertically) { Txt(name(r), T.titleMedium, modifier = Modifier.weight(1f)); Round("sound", g("اسمعها", "اسمعيها"), fill = Tint) { Recite.play(Span(r, r), "tw${r.code}") } }; Glyphs(w, 25f) }
        val d = remember(a, b) { Quran.differ(a, b) }; Sep(); Txt(if (d.isEmpty()) "لفظهما واحد، فاعرف ما بعد كلٍّ منهما" else "أين تختلفان", T.titleMedium)
        d.take(6).forEach { (p, q) -> Two({ m -> Column(m) { Txt(SURAHS[me.s - 1], T.bodySmall); if (p.isEmpty()) Txt("بلا زيادة") else Glyphs(p.take(9), 23f) } }, { m -> Column(m) { Txt(SURAHS[other.s - 1], T.bodySmall, Green); if (q.isEmpty()) Txt("بلا زيادة") else Glyphs(q.take(9), 23f) } }) }
    } ?: Wait()
}

// ───── The mushaf screen: the reader's own ─────
@Composable
fun MushafScreen(student: String = "") {
    val me = App.me ?: return; val book = if (me.student) query("/student/mushaf").data else if (student.isNotEmpty()) query("/supervisor/students/$student/mushaf").data else null
    val places = if (me.student) App.data[App.home]?.get("halaqat")?.list else if (student.isNotEmpty()) App.data["/supervisor/students/$student"]?.get("places")?.list else null; val wird = places?.sortedBy { it["kind"].s == "tafsir" }?.firstNotNullOfOrNull { it["portion"].span }
    val state = rememberPagerState((if (student.isEmpty()) Api.plain.getInt("page", 0) else 0).let { if (it > 0) it else wird?.let { w -> pageOf(w.from) } ?: 1 } - 1) { 604 }; val n = state.currentPage + 1; val scope = rememberCoroutineScope(); fun go(p: Int) = scope.launch { state.scrollToPage(p - 1) }
    LaunchedEffect(n) { if (student.isEmpty()) Api.plain.edit().putInt("page", n).apply(); runCatching { if (n < 604) Quran.page(n + 1) } }
    LaunchedEffect(n) { Nav.spot?.let { if (Nav.page == 0 && pageOf(Ref(it.first, it.second)) != n) Nav.spot = null } }
    LaunchedEffect(Nav.page) { if (Nav.page > 0) { state.scrollToPage(Nav.page - 1); Nav.page = 0 } }
    var full by remember { mutableStateOf(false) }; var word by remember { mutableStateOf<Word?>(null) }; var sheet by remember { mutableStateOf("") }; var shown by remember { mutableStateOf<List<J>>(emptyList()) }; val turns = book?.get("turns")?.list ?: emptyList(); val marks = book?.get("marks")?.list ?: emptyList(); val here = spanOfPages(n, n)
    // «يتابعني»: he reads aloud, the line he is on is marked in the margin, and the page turns by itself
    val c = LocalContext.current; var follow by remember { mutableStateOf(false) }; var spot by remember { mutableStateOf<Triple<Int, Int, Int>?>(null) }; val listen = asking(android.Manifest.permission.RECORD_AUDIO) { ok -> if (ok) { follow = true; App.tell(g("اقرأ من حيث شئت في الصفحة، وأنا أتابعك.", "اقرئي من حيث شئت في الصفحة، وأنا أتابعك.")) } else App.tell(g("اسمح بالميكروفون ليتابعك.", "اسمحي بالميكروفون ليتابعك."), true) }
    LaunchedEffect(follow, n) { spot = null; if (!follow) { if (Ear.on) Ear.stop(); return@LaunchedEffect }; val p = runCatching { Quran.page(n) }.getOrNull() ?: return@LaunchedEffect; val l = p.rows.flatMap { it.words }.filter { !it.end && it.s > 0 }; val t = Follow.Track(l.map { it.text }, loose = true); t.begin(); Ear.start(c, l.take(60).map { it.text }, true) { said, last -> t.hear(said); if (last) t.begin(); if (t.done > 0) spot = l[minOf(t.done, l.size - 1)].let { Triple(it.s, it.a, it.w) }; if (t.done >= l.size - 1 && n < 604) { Khatmas.read(n); go(n + 1) } } }
    LaunchedEffect(Ear.trouble) { if (Ear.trouble.isNotEmpty()) follow = false }; DisposableEffect(Unit) { onDispose { if (follow) Ear.stop() } }
    val k = if (student.isEmpty()) Khatmas.now?.takeIf { !it.done } else null; LaunchedEffect(n, k?.at) { if (k != null && n == k.at) { kotlinx.coroutines.delay(25_000); Khatmas.read(n) } }
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 6.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            Row(Modifier.weight(1f).clip(RoundedCornerShape(18.dp)).background(Paper).clickable { sheet = "where" }.padding(15.dp, 9.dp), Arrangement.spacedBy(9.dp), Alignment.CenterVertically) { Column(Modifier.weight(1f)) { Txt(SURAHS[surahOf(n)], T.titleMedium); Txt("الجزء ${ar(juzOf(n))} · صفحة ${ar(n)}", T.bodySmall) }; Icon("down", 17.dp) }
            Round("search", g("ابحث في القرآن", "ابحثي في القرآن")) { Nav.go("/app/find") }; Round("expand", "ملء الشاشة") { full = true }; if (book != null) Round("map", "الخريطة") { sheet = "map" }
        }
        Row(Modifier.padding(horizontal = 14.dp)) { Side { if (Ear.able && student.isEmpty()) Chip(if (follow) "يتابعك" else g("تابع قراءتي", "تابعي قراءتي"), follow, "mic") { if (follow) follow = false else listen() }; if (!follow) Listen(here, "page$n", g("اسمعها", "اسمعيها")); TwinLink(here, true); if (wird != null && n in pagesOf(wird)) Pill(if (me.student) "وِردك" else g("وِرده", "وِردها"), Solid, Color.White, "bookmark"); turns.firstOrNull { t -> t["span"].span?.let { n in pagesOf(it) } == true }?.let { Pill("${if (me.student) g("قرأتَها", "قرأتِها") else g("قرأها", "قرأتها")} ${day(it["at"].n)}${RATING[it["rating"].i]?.let { r -> " · $r" } ?: ""}", Wash, icon = "check") } } }
        HorizontalPager(state, Modifier.weight(1f), beyondViewportPageCount = 1) { i -> val p = rememberPage(i + 1); Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(10.dp, 8.dp).padding(bottom = LocalFoot.current - 14.dp + if (k != null) 58.dp else 0.dp)) { Card(12.dp) { Leaf(p, notes = marks, span = wird?.takeIf { i + 1 in pagesOf(it) }, point = if (follow && i + 1 == n) spot else Nav.spot?.takeIf { i + 1 == pageOf(Ref(it.first, it.second)) }, onNotes = if (book != null) ({ shown = it; sheet = "notes" }) else null, chosen = word, tap = { word = it }) } } }
    }
    if (k != null) Box(Modifier.fillMaxSize().padding(bottom = LocalFoot.current - 26.dp).padding(horizontal = 16.dp), Alignment.BottomCenter) { val due = k.due(amman(App.tick)); Row(Modifier.fillMaxWidth().soft(24.dp, a = .34f, blur = 18.dp, dy = 8.dp).clip(RoundedCornerShape(24.dp)).background(if (Shade.night) Tint2 else Color.White).border(1.dp, if (Shade.night) Color(0xFF5A4DA6) else Tint2, RoundedCornerShape(24.dp)).padding(start = 9.dp, end = 15.dp, top = 7.dp, bottom = 7.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) { Ring(k.read / 604f, 36.dp, 5.dp, Purple); Column(Modifier.weight(1f)) { Txt("ختمة التلاوة", T.labelMedium); Txt(if (n < k.at) g("وصلتَ إلى صفحة ${ar(k.at)}", "وصلتِ إلى صفحة ${ar(k.at)}") else if (due == 0) "أتممت نصيب اليوم" else "بقي ${pagesText(due)} اليوم", T.labelSmall) }; if (n >= k.at) Btn("قرأتُ إلى هنا", Look.Go, "check", wide = false, small = true) { Khatmas.read(n) } else Btn(g("اذهب إليها", "اذهبي إليها"), Look.Soft, wide = false, small = true) { go(minOf(604, k.at)) } } }
    if (full) FullMushaf(n, wird, marks, if (follow) spot else Nav.spot?.takeIf { pageOf(Ref(it.first, it.second)) == n }, word, { go(it) }, { word = it }) { full = false }
    word?.let { w -> WordSheet(w, me.student, if (me.student || student.isNotEmpty()) places ?: emptyList() else emptyList()) { word = null } }
    when (sheet) {
        "where" -> Sheet("إلى أين؟", close = { sheet = "" }) { var way by remember { mutableIntStateOf(0) }; var find by remember { mutableStateOf("") }; Seg(listOf(0 to "السور", 1 to "الأجزاء", 2 to "علاماتي"), way) { way = it }; Two({ m -> Btn(g("ابحث في الآيات", "ابحثي في الآيات"), Look.Soft, "search", small = true, modifier = m) { sheet = ""; Nav.go("/app/find") } }, { m -> Btn(g("احفظه بلا نت", "احفظيه بلا نت"), Look.Soft, "save", small = true, modifier = m) { sheet = "save" } })
            if (way == 2) FlagList { f -> Nav.spot = Triple(f.s, f.a, f.w); go(pageOf(f.ref)); sheet = "" } else if (way == 1) Tiles((1..30).map { it to ar(it) }, 5, { it == juzOf(n) }) { go(JUZ_PAGE[it - 1]); sheet = "" } else { Field(g("ابحث عن سورة", "ابحثي عن سورة"), find, { find = it }); Rows(SURAHS.withIndex().filter { find.isBlank() || find.trim() in it.value }) { (i, s) -> Line(s, "صفحة ${ar(SURAH_PAGE[i])}", act = { go(SURAH_PAGE[i]); sheet = "" }) { Pill(ar(i + 1)) } } } }
        "notes" -> Sheet("ملاحظات اللقاء", "على ما قُرئ في هذا السطر", { sheet = "" }) { Rows(shown) { k -> Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) { WordAt(k["s"].i, k["a"].i, k["w"].i, 36f); Column(Modifier.weight(1f)) { Txt(markLabel(k["kind"].s), T.titleMedium); Txt((if (k["at"].no) "" else day(k["at"].n)) + if (k["done"].yes) " · أُتقنت" else "", T.bodySmall) } } } }
        "map" -> Sheet(if (me.student) "خريطتك في المصحف" else g("خريطته في المصحف", "خريطتها في المصحف"), g("المس صفحةً لتفتحها", "المسي صفحةً لتفتحيها"), { sheet = "" }) { MapGrid(turns, wird) { go(it); sheet = "" } }
        "save" -> Sheet("المصحف على جهازك", g("ما تحفظه هنا يُفتح بلا شبكة", "ما تحفظينه هنا يُفتح بلا شبكة"), { sheet = "" }) { var have by remember { mutableIntStateOf(0) }; LaunchedEffect(Unit) { have = withContext(Dispatchers.IO) { Quran.stored() } }; var now by remember { mutableStateOf<Pair<Int, Int>?>(null) }; val w = work(); val j = juzOf(n); val r = JUZ_PAGE[j - 1]..(if (j == 30) 604 else JUZ_PAGE[j] - 1)
            Txt("${ar(have)} من ٦٠٤ صفحة محفوظةٌ على هذا الجهاز", T.titleMedium); Meter(have / 604f); now?.let { (a, b) -> Txt("نحفظ… ${ar(a * 100 / b)}٪"); Meter(a / b.toFloat(), false) }
            fun save(x: IntRange) = w.run("حُفظت، وتُفتح بلا شبكة.", { now = null; have = Quran.stored() }) { Quran.store(x) { now = it to x.count() } }
            Btn(g("احفظ الجزء ${ar(j)}، نحو ٢ م.ب", "احفظي الجزء ${ar(j)}، نحو ٢ م.ب"), icon = "save", on = !w.busy) { save(r) }; Btn(g("احفظ المصحف كلّه، نحو ٦٠ م.ب", "احفظي المصحف كلّه، نحو ٦٠ م.ب"), Look.Soft, on = !w.busy) { save(1..604) } }
    }
}
