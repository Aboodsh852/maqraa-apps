package org.alerteqaa.maqraa

import android.content.Context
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import org.json.JSONArray

// ───── A word of the Quran, found on the phone itself, with no network (shared/words.txt, scripts/words.py) ─────
/** [from]..[to]: the words of the verse that were asked for, counted from one. [exact]: written the very same way; [near]: only like it. */
class Found(val ref: Ref, val from: Int, val to: Int, val exact: Boolean, val near: Boolean)
/** A place written instead of a word: a page, and the verse in it if one was named. */
class Place(val name: String, val page: Int, val ref: Ref? = null)
object Finder {
    private var book: Array<List<String>>? = null
    @Synchronized private fun all(c: Context) = book ?: c.assets.open("words.txt").bufferedReader().readLines().map { it.split(' ') }.toTypedArray().also { book = it }
    /** How many words this verse has, known without its page. */
    fun size(c: Context, r: Ref): Int = all(c).getOrNull(r.index)?.size ?: 0
    /** What is typed, folded as the words of the file were. */
    fun fold(s: String): String { val b = StringBuilder(); for (x in s) when (x) { 'ٱ', 'أ', 'إ', 'آ', 'ا' -> b.append('ا'); 'ى', 'ئ' -> b.append('ي'); 'ؤ' -> b.append('و'); 'ة' -> b.append('ه'); 'ء', 'ـ' -> { }; in 'ب'..'ي' -> b.append(x); in '\u064B'..'\u065F', '\u0670', in '\u06D6'..'\u06ED' -> { }; else -> if (b.isNotEmpty() && b.last() != ' ') b.append(' ') }; return b.toString().trim() }
    private fun bone(s: String) = s.filter { it !in "اوي" }
    private val LONE = Regex("(^| )(يا|ها) (?=\\S)"); private val HAMZA = Regex("(?<=[\\u0621-\\u065F])[أئؤ]")
    /** As the mushaf prints it: «يا» and «ها» joined to what follows, one lam in «الّيل» and «الّذان». */
    private fun printed(s: String) = LONE.replace(fold(s), "$1$2").replace("الليل", "اليل").replace("اللذ", "الذ").replace("اللاتي", "الاتي").replace("اللايي", "الاي").replace("داوود", "داود")
    /** Four words that the page prints as one stand as two in the file: what follows them is counted one less. */
    private val JOINED = mapOf(2181 to 3, 8006 to 4, 13037 to 8, 37130 to 3)
    fun search(c: Context, text: String, most: Int = 300): List<Found> { val q = printed(text).split(' ').filter { it.isNotEmpty() }; if (q.isEmpty() || q.joinToString("").length < 2) return emptyList(); val n = q.size; val out = ArrayList<Found>(); val near = ArrayList<Found>(); val b = all(c); val bones = q.map(::bone); val r = printed(HAMZA.replace(text, "")).split(' ').filter { it.isNotEmpty() }.takeIf { it.size == n } ?: q; val alts = List(n) { i -> listOfNotNull(q[i], r[i].takeIf { it != q[i] && it.length > 3 }) } // «شيئا» is printed without the seat of its hamza
        fun one(w: String, i: Int): Int { val f = if ('|' in w) w.split('|') else listOf(w); val x = q[i]; if (x in f || r[i] in f) return 2; val first = i == 0; val last = i == n - 1
            if (f.any { y -> alts[i].any { z -> if (first && last) z.length > 2 && z in y else if (first) z.length > 1 && y.endsWith(z) else last && y.startsWith(z) } }) return 1
            return if (bones[i].length > 2 && f.any { bone(it) == bones[i] }) 0 else -1 }
        for (v in b.indices) { val w = b[v]; for (at in 0..w.size - n) { var s = 2; for (i in 0 until n) { s = minOf(s, one(w[at + i], i)); if (s < 0) break }; if (s < 0) continue; val ref = refAt(v); val two = JOINED[ref.code] ?: 99; (if (s > 0) out else near) += Found(ref, (at + 1).let { if (it > two) it - 1 else it }, (at + n).let { if (it > two) it - 1 else it }, s == 2, s == 0) }; if (out.size >= most * 4) break }
        return (if (out.isNotEmpty()) out.sortedBy { !it.exact } else near).take(most) }
    /** A place written instead of a word: «الكهف», «البقرة ٢٥٥», «٢:٢٥٥», «صفحة ٣٠٠», «جزء ٥». */
    fun place(text: String): List<Place> { val d = text.map { if (it in '٠'..'٩') '0' + (it - '٠') else it }.joinToString(""); val nums = Regex("\\d+").findAll(d).mapNotNull { it.value.toIntOrNull() }.toList(); val w = fold(d.filter { !it.isDigit() }).removePrefix("سوره ").replace(Regex(" (ال)?ايه$"), "").trim(); val out = ArrayList<Place>()
        fun aya(s: Int, a: Int) { if (s in 1..114 && a in 1..AYAT[s - 1]) out += Place("${SURAHS[s - 1]}، الآية ${ar(a)}", pageOf(Ref(s, a)), Ref(s, a)) }
        if (w.isEmpty()) { if (nums.size == 2) aya(nums[0], nums[1]) else nums.singleOrNull()?.let { if (it in 1..604) out += Place("صفحة ${ar(it)}", it); if (it in 1..30) out += Place("الجزء ${ar(it)}", JUZ_PAGE[it - 1]) } }
        else if (w == "صفحه") nums.firstOrNull()?.takeIf { it in 1..604 }?.let { out += Place("صفحة ${ar(it)}", it) } else if (w == "جز" || w == "الجز") nums.firstOrNull()?.takeIf { it in 1..30 }?.let { out += Place("الجزء ${ar(it)}", JUZ_PAGE[it - 1]) }
        else SURAHS.forEachIndexed { i, s -> val f = fold(s); if (f == w || (w.length > 1 && f == "ال$w") || (nums.isEmpty() && w.length > 2 && f.startsWith(w))) { if (nums.isEmpty()) out += Place("سورة $s", SURAH_PAGE[i]) else aya(i + 1, nums[0]) } }
        return out.take(4) }
}
@Composable fun FindScreen() { val c = LocalContext.current; var t by remember { mutableStateOf(Nav.text.ifEmpty { Nav.sought }.also { Nav.text = "" }) }; LaunchedEffect(t) { Nav.sought = t }; var most by remember(t) { mutableIntStateOf(12) }; val old = remember { mutableStateListOf<String>().apply { addAll(Api.plain.getString("found", "")!!.split('\n').filter { it.isNotEmpty() }) } }
    val l by produceState<List<Found>?>(null, t) { if (t.isBlank()) { value = null; return@produceState }; delay(220); value = withContext(Dispatchers.Default) { runCatching { Finder.search(c, t) }.getOrDefault(emptyList()) } }; val go = remember(t) { Finder.place(t) }
    fun open(page: Int, spot: Triple<Int, Int, Int>? = null) { val x = t.trim(); old.remove(x); old.add(0, x); Api.plain.edit().putString("found", old.take(8).joinToString("\n")).apply(); Nav.spot = spot; Nav.page = page; Nav.go("/app/mushaf") }
    PageOf(sky = Low(seat = search(t, "كلمةٌ من آية، أو سورةٌ، أو صفحة", if (Ear.able) ({ Dictate(t) { t = it.take(90) } }) else null) { t = it.take(90) })) {
        if (t.isBlank()) { if (old.isNotEmpty()) one { Card { Head("بحثت عنه من قبل", icon = "clock"); Wrap { old.take(8).forEach { x -> Chip(x) { t = x } } } } }; one { Card { Head("كيف أبحث؟", "ولو نسيت أوّل الآية، ويعمل بلا إنترنت"); Rows(listOf("فبأي آلاء ربكما" to "جزءٌ من آية، بلا تشكيل", "الكهف ١٠" to "سورةٌ ورقم آية", "صفحة ٣٠٠" to "أو جزءٌ برقمه")) { (x, s) -> Line(x, s, act = { t = x }) } } }; return@PageOf }
        if (go.isNotEmpty()) one { Card(12.dp) { Rows(go) { p -> Line(p.name, "صفحة ${ar(p.page)}", "mushaf", true, act = { open(p.page, p.ref?.let { Triple(it.s, it.a, 1) }) }) } } }
        val list = l; if (list == null) { if (go.isEmpty()) one { Wait() }; return@PageOf }
        if (list.isEmpty()) { if (go.isEmpty()) one { Empty("search", "لم نجدها", g("جرّب كلمةً واحدة من الآية، أو اكتبها كما تنطقها.", "جرّبي كلمةً واحدة من الآية، أو اكتبيها كما تنطقينها.")) }; return@PageOf }
        val n = list.map { it.ref.code }.distinct().size; one { Txt(if (!list[0].near) "في ${count(n, "آيةٍ واحدة", "آيتين", "آيات", "آيةً")}${if (list.size >= 300) " أو أكثر" else ""}" else "أقرب ما وجدنا", face(15f, 24f, FontWeight.SemiBold)) }
        rows(list.distinctBy { it.ref.code }.take(most), { it.ref.code }) { f -> FoundCard(f, list.filter { it.ref == f.ref }) { open(pageOf(f.ref), Triple(f.ref.s, f.ref.a, f.from)) } }
        if (n > most) one { Btn("المزيد", Look.Soft, small = true) { most += 20 } } } }
@Composable private fun FoundCard(f: Found, same: List<Found>, act: () -> Unit) { val w by produceState<List<Word>?>(null, f.ref) { value = runCatching { Quran.words(Span(f.ref, f.ref)) }.getOrDefault(emptyList()) }
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).clickable(role = Role.Button, onClick = act).padding(vertical = 14.dp), Arrangement.spacedBy(8.dp)) { Row(verticalAlignment = Alignment.CenterVertically) { Txt("${SURAHS[f.ref.s - 1]} ${ar(f.ref.a)}", face(15f, 24f, FontWeight.SemiBold), modifier = Modifier.weight(1f)); EndNote("صفحة ${ar(pageOf(f.ref))}") }
        val l = w; if (l == null) Spacer(Modifier.height(46.dp)) else if (l.isEmpty()) Txt("تظهر كلماتها حين يتّصل هاتفك", T.bodySmall) else { val from = if (l.size <= 26) 0 else maxOf(0, f.from - 9); Glyphs(l.drop(from).take(26), 25f, under = { x -> if (!x.end && same.any { x.w in it.from..it.to }) 2 else 0 }) } } }

// ───── Marks he puts in the mushaf himself. They stay on the phone ─────
class Flag(val s: Int, val a: Int, val w: Int, val name: String, val at: Long) { val ref get() = Ref(s, a) }
object Flags {
    var list by mutableStateOf(listOf<Flag>()); private set
    fun start() { list = runCatching { J(JSONArray(Api.plain.getString("flags", "[]"))).list.map { Flag(it["s"].i, it["a"].i, it["w"].i, it["n"].s, it["t"].n) } }.getOrDefault(emptyList()) }
    private fun save(l: List<Flag>) { list = l; Api.plain.edit().putString("flags", JSONArray(l.map { obj("s" to it.s, "a" to it.a, "w" to it.w, "n" to it.name, "t" to it.at) }).toString()).apply() }
    fun put(s: Int, a: Int, w: Int, name: String) = save((listOf(Flag(s, a, w, name.trim(), System.currentTimeMillis())) + list.filter { it.s != s || it.a != a }).take(60))
    fun drop(f: Flag) = save(list.filter { it !== f }); fun at(s: Int, a: Int) = list.firstOrNull { it.s == s && it.a == a }; fun clear() = save(emptyList())
}
@Composable fun FlagRow(w: Word) { val had = Flags.at(w.s, w.a); var name by remember(w) { mutableStateOf<String?>(null) }; val t = name
    if (t == null) Chip(if (had == null) g("ضع علامةً هنا", "ضعي علامةً هنا") else g("ارفع العلامة", "ارفعي العلامة"), had != null, "bookmark") { if (had != null) Flags.drop(had) else name = "" }
    else Column(verticalArrangement = Arrangement.spacedBy(9.dp)) { Wrap { listOf("وقفت هنا", "أراجعها", "أتدبّرها", "أحفظها").forEach { Chip(it, t == it) { name = it } } }; Field("أو اسمٌ لها (إن شئت)", t, { name = it }, 40); Btn("ضعها", Look.Go, "bookmark", small = true) { Flags.put(w.s, w.a, w.w, t); name = null; App.tell(g("وُضعت العلامة. تجدها في «إلى أين؟».", "وُضعت العلامة. تجدينها في «إلى أين؟».")) } } }
@Composable fun FlagList(go: (Flag) -> Unit) { if (Flags.list.isEmpty()) Empty("bookmark", "لا علامات بعد", g("المس كلمةً في المصحف، ثم «ضع علامةً هنا».", "المسي كلمةً في المصحف، ثم «ضعي علامةً هنا».")) else Rows(Flags.list) { f -> Line(f.name.ifEmpty { "علامة" }, "${SURAHS[f.s - 1]} ${ar(f.a)}، صفحة ${ar(pageOf(f.ref))}، ${day(f.at)}", "bookmark", true, act = { go(f) }) { Round("close", g("ارفعها", "ارفعيها"), fill = Tint, size = 38.dp) { Flags.drop(f) } } } }

// ───── The mushaf as thirty parts: how much of each was heard, and its pages ─────
/** Each page he read to his sheikh, with its last rating. */
fun readOf(turns: List<J>): Map<Int, Int> = HashMap<Int, Int>().also { m -> for (t in turns.reversed()) t["span"].span?.let { for (p in pagesOf(it)) m[p] = t["rating"].i.takeIf { r -> r > 0 } ?: m[p] ?: 3 } }
fun pagesIn(j: Int) = JUZ_PAGE[j - 1]..(if (j == 30) 604 else JUZ_PAGE[j] - 1)
fun sharesOf(read: Map<Int, Int>): List<Float> = List(30) { j -> pagesIn(j + 1).let { p -> p.count { it in read } / p.count().toFloat() } }
/** Where he is in the mushaf: the part of his wird, else the last he read of. */
fun juzNow(read: Map<Int, Int>, wird: Span?): Int = wird?.let { juzOf(pageOf(it.from)) } ?: read.keys.maxOrNull()?.let { juzOf(it) } ?: 30
/** One part as leaves: a touch on a leaf opens its page. */
@Composable fun JuzPart(juz: Int, read: Map<Int, Int>, wird: Span?, set: (Int) -> Unit, open: (Int) -> Unit) { val l = pagesIn(juz).toList(); val had = l.count { it in read }; val mine = wird?.let { pagesOf(it) }; val soft = if (Shade.night) Color(0xFF3F7A2E) else Color(0xFFB7DDA6); val number = held(15f, 22f, FontWeight.Medium, 1.15f)
    val name = @Composable { Txt("الجزء ${ar(juz)}", face(22f, 32f, FontWeight.Bold), lines = 1, modifier = Modifier.semantics { heading() }) }; val sum = @Composable { Txt(if (had == 0) "لم يُقرأ بعد" else if (had == l.size) "قُرئ كلّه" else "${ar(had)} من ${pagesText(l.size)}", face(14f, 20f), lines = 1) }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) { if (rememberBig() > 1.2f) Column(Modifier.weight(1f)) { name(); sum() } else Row(Modifier.weight(1f), Arrangement.spacedBy(11.dp), Alignment.CenterVertically) { name(); sum() }; Round("back", "الجزء السابق", juz > 1, SkyTint) { set(juz - 1) }; Round("next", "الجزء التالي", juz < 30, SkyTint) { set(juz + 1) } }
        Column(verticalArrangement = Arrangement.spacedBy(7.dp)) { l.chunked(7).forEach { row -> Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(7.dp)) { row.forEach { p -> val r = read[p]; val now = mine != null && p in mine; val right = p % 2 == 1; val a = if (right) 14.dp else 8.dp; val b = if (right) 8.dp else 14.dp; val shape = RoundedCornerShape(topStart = a, bottomStart = a, topEnd = b, bottomEnd = b); val base = Modifier.weight(1f).height(46.dp).clip(shape)
            Box((if (now) base.background(PurpleFill) else if (r == null) base.background(SkyTint) else if (r >= 3) base.background(Wash).border(2.6.dp, Settled, shape) else base.background(soft)).clickable(role = Role.Button) { open(p) }.clearAndSetSemantics { contentDescription = "صفحة ${ar(p)}، ${if (now) "الوِرد" else if (r == null) "لم تُقرأ بعد" else if (r >= 3) "أُتقنت" else "تُراجَع"}" }, Alignment.Center) { Txt(ar(p), number, if (now) Color.White else Purple, lines = 1) } }; repeat(7 - row.size) { Spacer(Modifier.weight(1f)) } } } }
        if (mine != null || read.isNotEmpty()) Row(Modifier.clearAndSetSemantics { }, Arrangement.spacedBy(18.dp), Alignment.CenterVertically) { val x = RoundedCornerShape(4.dp); listOfNotNull(if (mine != null) Modifier.background(Solid) to "الوِرد" else null, Modifier.background(Wash).border(2.6.dp, Settled, x) to "أُتقن", Modifier.background(soft) to "يُراجَع").forEach { (m, t) -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) { Box(Modifier.size(11.dp).clip(x).then(m)); Txt(t, face(13f, 18f)) } } } } }
/** The whole of it on a sheet over the mushaf. */
@Composable fun MapGrid(turns: List<J>, wird: Span?, open: (Int) -> Unit) { val read = remember(turns) { readOf(turns) }; val shares = remember(read) { sharesOf(read) }; var juz by remember { mutableIntStateOf(juzNow(read, wird)) }
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) { Txt(if (read.isEmpty()) "تمتلئ كلّما قرأت على ${g("شيخك", "معلّمتك")}" else "${pagesText(read.size)} قُرئت مع الشيخ من ٦٠٤", T.titleSmall); JuzLine(shares, juz, true) { juz = it }; JuzPart(juz, read, wird, { juz = it.coerceIn(1, 30) }, open) } }
