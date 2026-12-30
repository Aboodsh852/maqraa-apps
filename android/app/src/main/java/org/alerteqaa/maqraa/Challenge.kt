package org.alerteqaa.maqraa

import android.content.Context
import android.view.HapticFeedbackConstants
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ripple
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import kotlin.math.max
import kotlin.math.min
import kotlin.random.Random

// ───── «تحدّي الحفظ»: five quiet questions from what he has memorised. Nothing is scored, timed, or sent to anyone ─────
/** A verse of the passage: its words, without their number. */
class Aya(val r: Ref, val words: List<Word>, val end: Word? = null) { val texts = words.map { it.text }; val plain = texts.map { Quran.plain(it) } }
/** One question about the verse [at] of the passage. [kind]: 0 its words in order ([given]: how many of them stand in place already; [tiles]: where each of the others stands, shuffled), 1 the word that is missing ([gap]), 2 what comes after it. [picks]: the answers to choose from, [right] the true one. */
class Riddle(val kind: Int, val at: Int, val tiles: List<Int> = emptyList(), val gap: Int = -1, val picks: List<List<Word>> = emptyList(), val right: Int = -1, val given: Int = 0)
/** The sizes of one question, all by one measure [z]: the air grows less before the words do. What is touched is never under fifty high. */
class Cut(val z: Float) { private val air = z * z; val word = 33 * z; val line = 62 * z; val gap = 9 * z; val between = 12 * air; val side = 7 * z; val top = 26 * air; val pad = 30 * air; val least = 156 * air; val above = 34 * air; val tile = 30 * z; val tall = max(50f, 70 * z); val wide = max(56f, 78 * z); val edge = 17 * z; val apart = 12 * z; val rows = 14 * air; val pick = max(52f, 72 * z)
    /** A whole verse of [n] words, its number after it. */ fun verse(n: Int) = (if (n > 12) 26 else 33) * z }
/** Everything here is plain thought, and tested so: which verses, what is hidden, and answers that never look like one another. */
object Challenge {
    /** Tests open a game already at this question, and always the same one; five is its end. */ var show = -1
    fun ayat(words: List<Word>): List<Aya> = words.groupBy { it.s * 1000 + it.a }.values.map { l -> Aya(Ref(l[0].s, l[0].a), l.filter { !it.end }, l.firstOrNull { it.end }) }
    /** Without what only joins it to the word before it. */
    private fun bare(s: String): String { var x = s; if (x.length > 3 && x[0] in "وف") x = x.drop(1); if (x.length > 3 && x[0] in "بك") x = x.drop(1); if (x.length > 4 && x.startsWith("ال")) x = x.drop(2) else if (x.length > 4 && x.startsWith("لل")) x = x.drop(2); return x }
    /** Too near to stand side by side as two answers: the same letters once the marks are gone, or the same word with something joined to it, or one letter apart. */
    fun like(a: String, b: String): Boolean { val x = Follow.word(a); val y = Follow.word(b); return x.plain == y.plain || bare(x.plain) == bare(y.plain) || Follow.like(x, y) >= .75f }
    /** The words of a verse out of their order, always. */
    fun shuffle(t: List<String>, rnd: Random): List<Int> { repeat(12) { val x = t.indices.shuffled(rnd); if (x.map { i -> t[i] } != t) return x }; return t.indices.drop(1) + t.indices.take(1) }
    /** A word to hide, and two others of this passage that could not stand there: none like it, none like the other, and none that anywhere in the passage follows the same word or comes before the same. */
    fun gap(l: List<Aya>, i: Int, rnd: Random): Riddle? { val v = l[i]; val pool = l.indices.sortedBy { if (it == i) 1 else 0 }.flatMap { l[it].words }.filter { Quran.plain(it.text).length >= 3 }.distinctBy { Quran.plain(it.text) }
        for (k in v.words.indices.filter { v.plain[it].length >= 3 && v.plain.count { w -> w == v.plain[it] } == 1 }.shuffled(rnd)) { val right = v.words[k]; val before = v.plain.getOrNull(k - 1); val after = v.plain.getOrNull(k + 1)
            fun fits(w: String) = l.any { y -> y.plain.indices.any { j -> y.plain[j] == w && ((before != null && y.plain.getOrNull(j - 1) == before) || (after != null && y.plain.getOrNull(j + 1) == after)) } }
            val wrong = ArrayList<Word>(); for (w in pool.shuffled(rnd).sortedBy { if (it.s == v.r.s && it.a == v.r.a) 1 else 0 }) { if (wrong.size == 2) break; if (like(w.text, right.text) || wrong.any { like(it.text, w.text) } || fits(Quran.plain(w.text))) continue; wrong.add(w) }
            if (wrong.size == 2) { val picks = (wrong + right).shuffled(rnd); return Riddle(1, i, gap = k, picks = picks.map { listOf(it) }, right = picks.indexOf(right)) } }
        return null }
    private fun opens(a: Aya, b: Aya) = a.plain.take(3) == b.plain.take(3)
    /** What comes after a verse, and two other beginnings. It is not asked of a verse that stands twice in the passage, itself or its twin: then two answers would both be true. */
    fun next(l: List<Aya>, i: Int, twins: (Ref, Ref) -> Boolean, rnd: Random): Riddle? { val v = l[i]; val n = l.getOrNull(i + 1) ?: return null; if (n.r.s != v.r.s || n.r.a != v.r.a + 1 || n.words.size < 4) return null
        if (l.indices.any { it != i && (twins(l[it].r, v.r) || l[it].plain == v.plain) }) return null
        val wrong = ArrayList<Aya>(); for (x in l.shuffled(rnd)) { if (wrong.size == 2) break; if (x === v || x === n || x.words.size < 4 || twins(x.r, n.r) || opens(x, n) || wrong.any { twins(it.r, x.r) || opens(it, x) }) continue; wrong.add(x) }
        if (wrong.size < 2) return null; val picks = (wrong + n).shuffled(rnd); return Riddle(2, i, picks = picks.map { it.words }, right = picks.indexOf(n)) }
    /** Eight words in the hand at once, and no more: of a longer verse the first ones stand in their places from the beginning. */
    const val HAND = 8
    fun order(v: Aya, i: Int, rnd: Random): Riddle { val given = max(0, v.words.size - HAND); return Riddle(0, i, shuffle(v.texts.drop(given), rnd).map { it + given }, given = given) }
    /** How high the question [r] stands, from the foot of its title to its last tile, when it is cut to [c] on a page [room] wide. [w]: how wide each word is for a size of one. */
    fun high(r: Riddle, w: List<Float>, room: Float, c: Cut): Float { fun rows(size: Float, gap: Float, more: (Int) -> Float) = balance(w.mapIndexed { i, x -> ((x * size + more(i)) * 4).toInt() + 1 }, (gap * 4).toInt() + 1, ((room - 40) * 4).toInt(), r.kind == 2).size
        val panel = if (r.kind == 2) { val z = c.verse(w.size - 1); val n = rows(z, 7f) { 0f }; n * z * 1.88f + (n - 1) * 4 } else { val n = rows(c.word, c.gap) { i -> if (r.kind == 0 || i == r.gap) c.side * 2 else 0f }; n * c.line + (n - 1) * c.between }
        var n = 1; var at = 0f; for (i in r.tiles) { val x = max(c.wide, w[i] * c.tile + c.edge * 2 + 1); at = if (at == 0f) x else if (at + c.apart + x > room) { n++; x } else at + c.apart + x }
        return c.top + c.pad * 2 + max(c.least, panel) + c.above + if (r.kind == 0) n * c.tall + (n - 1) * c.rows else 3 * c.pick + 2 * c.rows }
    /** The largest cut in which all of it is seen at once in [tall]. */
    fun cut(r: Riddle, w: List<Float>, room: Float, tall: Float): Cut { val l = listOf(1f, .92f, .85f, .78f, .72f, .66f).map { Cut(it) }; return l.firstOrNull { high(r, w, room, it) <= tall } ?: l.last() }
    fun one(l: List<Aya>, i: Int, kind: Int, twins: (Ref, Ref) -> Boolean, rnd: Random): Riddle? = when (kind) { 0 -> order(l[i], i, rnd); 1 -> gap(l, i, rnd); else -> next(l, i, twins, rnd) }
    /** Up to [n] questions, the three kinds in turn, from verses of four words to [most], each verse asked as few times as can be. */
    fun make(l: List<Aya>, twins: (Ref, Ref) -> Boolean, rnd: Random, n: Int = 5, most: Int = 16): List<Riddle> { val fit = l.indices.filter { l[it].words.size in 4..most }; val used = IntArray(l.size); val out = ArrayList<Riddle>(); var last = -1
        for (q in 0 until n) for (step in 0 until 3) { val kind = (q + step) % 3; val r = fit.filter { i -> out.none { it.kind == kind && it.at == i } }.shuffled(rnd).sortedBy { used[it] * 2 + if (it == last) 1 else 0 }.firstNotNullOfOrNull { one(l, it, kind, twins, rnd) } ?: continue; out.add(r); used[r.at]++; last = r.at; break }
        return out }
    /** The hard ones once more, asked anew. */
    fun again(l: List<Aya>, hard: List<Riddle>, twins: (Ref, Ref) -> Boolean, rnd: Random): List<Riddle> = hard.distinctBy { it.at }.mapNotNull { one(l, it.at, it.kind, twins, rnd) ?: one(l, it.at, 0, twins, rnd) }
    /** A long passage is taken three pages at a time, another place each time. */
    fun window(x: Span, rnd: Random): Span { val a = pageOf(x.from); val b = pageOf(x.to); if (b - a < 3) return x; val p = rnd.nextInt(a, b - 1); val y = spanOfPages(p, p + 2); return Span(if (y.from.code < x.from.code) x.from else y.from, if (y.to.code > x.to.code) x.to else y.to) }
}
private class Game(val span: Span, val l: List<Aya>, val q: List<Riddle>, val twins: (Ref, Ref) -> Boolean, val round: Int = 1)
private suspend fun gameOf(c: Context, x: Span): Game { val rnd = Random(if (Challenge.show >= 0) 7L else System.nanoTime()); val y = Challenge.window(x, rnd); val words = Quran.words(y); val t = runCatching { Quran.twins(c, y) }.getOrDefault(emptyList()).associate { (a, l) -> a to l.toSet() }; val twins = { a: Ref, b: Ref -> t[a]?.contains(b) == true || t[b]?.contains(a) == true }
    return withContext(Dispatchers.Default) { val l = Challenge.ayat(words); Game(y, l, Challenge.make(l, twins, rnd), twins) } }

/** Only what this screen began to play. */
private fun hush() { if (Recite.key.startsWith("game")) Recite.stop() }
private fun fromText(x: Span) = if (x.from.s != x.to.s) "من ${spanText(x)}" else if (x.from.a == 1 && x.to.a == AYAT[x.from.s - 1]) "من ${spanText(x)}" else if (x.from == x.to) "من سورة ${SURAHS[x.from.s - 1]}، الآية ${ar(x.from.a)}" else "من سورة ${SURAHS[x.from.s - 1]}، ${ar(x.from.a)}\u2060–\u2060${ar(x.to.a)}"

@Composable fun ChallengeScreen(home: Query) { val me = App.me ?: return; val c = LocalContext.current; val pairs = if (me.student) home.data?.get("halaqat")?.list?.filter { it["kind"].s != "tafsir" } ?: emptyList() else emptyList(); val wird = pairs.firstNotNullOfOrNull { it["portion"].span }; val review = pairs.firstNotNullOfOrNull { it["review"].span }
    val past = query(if (me.student) "/student/turns" else null); val read = past.data?.get("turns")?.list?.filter { it["kind"].s != "tafsir" }?.mapNotNull { it["span"].span }?.distinct()?.filter { it != wird && it != review }?.take(5) ?: emptyList(); val page = remember { Api.plain.getInt("page", 0) }
    var x by remember { mutableStateOf(Nav.span) }; LaunchedEffect(Unit) { Nav.span = null }; var game by remember { mutableStateOf<Game?>(null) }; var bad by remember { mutableStateOf(false) }; var turn by remember { mutableIntStateOf(0) }; var at by remember { mutableIntStateOf(0) }; val hard = remember { mutableStateListOf<Riddle>() }; var choose by remember { mutableStateOf(false) }
    // His wird; else what he last recited; else the page he last opened. Whatever it is, its name stands above the question, and a touch changes it.
    val known = !me.student || ((home.data != null || home.error != null) && (wird != null || past.data != null || past.error != null)); val first = wird ?: read.firstOrNull() ?: if (page in 1..604) spanOfPages(page, page) else null; LaunchedEffect(known, first) { if (x == null && known) x = first }
    fun start(y: Span) { hush(); x = y; game = null; bad = false; at = 0; hard.clear(); choose = false; turn++ }
    DisposableEffect(Unit) { onDispose { hush() } }
    BoxWithConstraints(Modifier.fillMaxSize()) { val y = x; val wide = maxWidth - 92.dp
        LaunchedEffect(y, turn, App.offline) { if (y != null && game == null) { bad = false; try { val z = gameOf(c, y); if (Challenge.show >= 0) { at = min(Challenge.show, z.q.size); if (at == z.q.size) hard.addAll(z.q.take(2)) }; game = z } catch (e: CancellationException) { throw e } catch (e: Exception) { bad = true } } }
        val play = game; if (play != null && play.q.isNotEmpty() && at >= play.q.size) GameEnd(me, play, hard.toList(), { hard.toList().let { h -> if (h.isEmpty()) return@let; hard.clear(); at = 0; game = Game(play.span, play.l, Challenge.again(play.l, h, play.twins, Random(System.nanoTime())), play.twins, play.round + 1) } }) { Nav.back() }
        else { val night = Shade.night; Column(Modifier.fillMaxSize().drawWithCache { val b = if (night) Brush.verticalGradient(listOf(Color(0xFF1F1849), Color(0xFF140F2E))) else Brush.verticalGradient(0f to Color(0xFFDCD3FA), .34f to Color(0xFFEFEAFE), 1f to Color(0xFFF8F6FE)); onDrawBehind { drawRect(b) } }.statusBarsPadding().navigationBarsPadding(), horizontalAlignment = Alignment.CenterHorizontally) {
            GameTop(if (play == null) -1 else at, play?.q?.size ?: 0)
            if (y != null) { val src = remember { MutableInteractionSource() }; Row(Modifier.padding(top = 4.dp).press(src, .95f).clickable(src, null, onClickLabel = g("اختر مقطعًا آخر", "اختاري مقطعًا آخر"), role = Role.Button) { choose = true }.padding(horizontal = 12.dp), Arrangement.spacedBy(5.dp), Alignment.CenterVertically) { OneLine(spanText(y), face(14f, 22f, FontWeight.SemiBold), Purple, wide); Icon("down", 14.dp, Purple, 2.1f) } }
            if (play != null && play.q.isNotEmpty()) AnimatedContent(at to play.round, Modifier.weight(1f).fillMaxWidth(), { (fadeIn(tween(260)) + slideInHorizontally(tween(300, easing = EASE)) { -it / 8 }) togetherWith fadeOut(tween(140)) }, label = "") { (i, _) -> val r = play.q.getOrNull(i); if (r != null) Question(play, r, i, { if (hard.none { it.at == r.at }) hard.add(r) }) { hush(); if (at == i) at++ } }
            else Column(Modifier.weight(1f).widthIn(max = 560.dp).padding(24.dp, 26.dp), Arrangement.spacedBy(14.dp)) {
                if (bad) Wait(ApiError(0, "offline")) { turn++ } else if (play != null) Card { Empty("mushaf", "هذا المقطع لا يصلح للتحدّي", "نأخذ من آياته ما كان بين أربع كلماتٍ وستّ عشرة. ${g("اختر", "اختاري")} مقطعًا آخر."); Btn(g("اختر المقطع", "اختاري المقطع"), Look.Go, "mushaf") { choose = true } }
                else if (y == null && known) Card { Empty("mushaf", g("ماذا تتحدّى؟", "ماذا تتحدّين؟"), g("ما تحفظه من سورةٍ أو آيات: ترتّب كلماتها، وتكمل ناقصها، وتذكر ما يليها.", "ما تحفظينه من سورةٍ أو آيات: ترتّبين كلماتها، وتكملين ناقصها، وتذكرين ما يليها.")); Btn(g("اختر المقطع", "اختاري المقطع"), Look.Go, "mushaf") { choose = true } } else Wait() }
        } } }
    if (choose) { var pick by remember { mutableStateOf<Span?>(null) }; val p = pick; Sheet(g("في أيّ مقطعٍ تتحدّى حفظك؟", "في أيّ مقطعٍ تتحدّين حفظك؟"), "من هاتفك وحده، ولا يراه أحد", { choose = false }) {
        if (p != null) { SpanPick(p) { pick = it }; Btn(g("ابدأ", "ابدئي"), Look.Go) { start(p) } }
        else { Rows(listOfNotNull(wird?.let { "وِردك" to it }, review?.let { "مراجعتك" to it }) + read.map { g("قرأته على شيخك", "قرأتِه على معلّمتك") to it }) { (t, s) -> Line(spanText(s), t, if (t == "وِردك") "mushaf" else if (t == "مراجعتك") "swap" else "voice", s == x, act = { start(s) }) }; Btn("مقطعٌ بعينه", Look.Soft, "edit") { pick = x?.takeIf { it.from.s == it.to.s } ?: sp(67, 1, 67, 30) } } } } }
/** Out, how far, and nothing else. [at]: below zero while the questions are made. */
@Composable private fun GameTop(at: Int, n: Int) = Row(Modifier.fillMaxWidth().padding(20.dp, 4.dp, 20.dp, 0.dp).heightIn(min = 44.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) { val done = Leafy; val now = Purple; val rest = if (Shade.night) Color(0xFF3D3373) else Color(0xFFC9BDF2)
    Round("close", g("أغلق التحدّي", "أغلقي التحدّي"), fill = if (Shade.night) Color.White.copy(alpha = .1f) else Color.White.copy(alpha = .7f)) { Nav.back() }
    Canvas(Modifier.size((40 * n).dp, 24.dp)) { for (k in 0 until n) for (i in 0 until 5) { val x = size.width - (k * 6 + i + .5f) * size.width / (6 * n); val h = (if (k == at) 7f else 4f).dp.toPx(); drawLine(if (k < at) done else if (k == at) now else rest, Offset(x, center.y - h), Offset(x, center.y + h), 2.6.dp.toPx(), StrokeCap.Round) } }
    Box(Modifier.widthIn(min = 52.dp), Alignment.CenterEnd) { if (n > 0) Txt("${ar(min(n, at + 1))} من ${ar(n)}", held(15f, 22f, FontWeight.SemiBold, 1.15f), lines = 1) } }

private fun middle(c: LayoutCoordinates) = c.positionInRoot().let { Offset(it.x + c.size.width / 2f, it.y + c.size.height / 2f) }
/** A word on its way from where it was touched to its place. */
@Composable private fun Flying(from: Offset?, content: @Composable () -> Unit) { val a = remember { Animatable(if (from == null) 1f else 0f) }; LaunchedEffect(Unit) { a.animateTo(1f, tween(280, easing = EASE)) }; Box(Modifier.graphicsLayer { if (from != null) { translationX = from.x * (1 - a.value); translationY = from.y * (1 - a.value) } }) { content() } }
/** What is touched when wrong: it shakes gently three times, with no colour and no word; or, when nothing may move, its edge shows once. */
@Composable private fun rememberShake(n: Int): Pair<Animatable<Float, androidx.compose.animation.core.AnimationVector1D>, Boolean> { val still = rememberStill(); val a = remember { Animatable(0f) }; var edge by remember { mutableStateOf(false) }
    LaunchedEffect(n) { if (n > 0) { if (still) { edge = true; delay(420); edge = false } else { repeat(3) { a.animateTo(5f, tween(46)); a.animateTo(-5f, tween(46)) }; a.animateTo(0f, tween(40)) } } }; return a to edge }

@Composable private fun Question(play: Game, r: Riddle, i: Int, mark: () -> Unit, done: () -> Unit) = BoxWithConstraints(Modifier.fillMaxSize()) { val v = play.l[r.at]; val n = v.words.size; val small = maxHeight < 560.dp; val tap = rememberTap(); val view = LocalView.current
    var set by remember { mutableIntStateOf(r.given) }; val gone = remember { mutableStateListOf<Int>() }; var slips by remember { mutableIntStateOf(0) }; var here by remember { mutableIntStateOf(0) }; val shake = remember { mutableStateMapOf<Int, Int>() }; var won by remember { mutableStateOf(false) }; val out = remember { mutableStateListOf<Int>() }
    val tiles = remember { HashMap<Int, Offset>() }; val seats = remember { HashMap<Int, Offset>() }; val from = remember { HashMap<Int, Offset>() }; val over = if (r.kind == 0) set >= n else won; LaunchedEffect(over) { if (over) { delay(900); done() } }
    fun wrong(k: Int) { shake[k] = (shake[k] ?: 0) + 1; view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK); slips++; if (slips >= 2) mark() }
    fun place(k: Int) { if (set >= n || k in gone) return; val a = tiles[k]; val b = seats[set]; if (a != null && b != null) from[set] = Offset(a.x - b.x, a.y - b.y); gone.add(k); set++; here = 0; tap() }
    /** The same word twice in a verse: either of its two tiles is right. */
    fun touch(k: Int) { if (set >= n || k in gone) return; if (v.texts[r.tiles[k]] == v.texts[set]) place(k) else { here++; wrong(k) } }
    fun choose(k: Int) { if (won || k in out) return; if (k == r.right) { val a = tiles[k]; val b = seats[r.gap]; if (r.kind == 1 && a != null && b != null) from[r.gap] = Offset(a.x - b.x, a.y - b.y); won = true; tap() } else { wrong(k); out.add(k) } }
    val title = if (small) face(24f, 34f, FontWeight.Bold) else face(30f, 42f, FontWeight.Bold); val under = face(16f, 25f); val foot = if (small) 12f else 34f; val round = RoundedCornerShape(18.dp); val paper = Paper; val empty = if (Shade.night) SkyTint2 else SkyTint
    // All of it is cut to one measure, the largest in which every tile stands whole above the foot.
    val l = if (r.kind == 2) v.words + listOfNotNull(v.end) else v.words; val w = rememberWidths(l); val room = min(600f, maxWidth.value) - 48; val high = maxHeight.value - (title.lineHeight.value + under.lineHeight.value + 24) * LocalDensity.current.fontScale - 36 - foot; val c = remember(w, room, high) { Challenge.cut(r, w, room, high) }; val size = c.word; var panel by remember { mutableIntStateOf(0) }
    Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
        Column(Modifier.weight(1f).widthIn(max = 600.dp).verticalScroll(rememberScrollState()).padding(horizontal = 24.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Txt(when (r.kind) { 0 -> g("رتّب الآية", "رتّبي الآية"); 1 -> g("أكمل الآية", "أكملي الآية"); else -> "ما التالية؟" }, title, align = TextAlign.Center, modifier = Modifier.semantics { heading() }.snug(title))
            Txt(when (r.kind) { 0 -> g("المس كلماتها واحدةً بعد واحدة", "المسي كلماتها واحدةً بعد واحدة"); 1 -> "أيُّ كلمةٍ مكانها هنا؟"; else -> "أيُّها يليها؟" }, under, align = TextAlign.Center)
            Spacer(Modifier.height(c.top.dp))
            // the panel stands over the tiles, for the words fly to it across them; its shadow alone lies beneath them
            if (panel > 0) Box(Modifier.fillMaxWidth().beneath(panel).soft(34.dp, Cast, .13f, 40.dp, 18.dp))
            Box(Modifier.zIndex(1f).fillMaxWidth().onSizeChanged { panel = it.height }.background(paper, RoundedCornerShape(34.dp)).clearAndSetSemantics { contentDescription = when (r.kind) { 0 -> if (set == 0) "الآية فارغة، ${count(n, "كلمةٌ واحدة", "كلمتان", "كلمات", "كلمة")}" else v.texts.take(set).joinToString(" ") + if (set < n) "، ثم ${ar(n - set)} باقية" else ""; 1 -> v.texts.mapIndexed { k, t -> if (k == r.gap && !won) "كلمةٌ ناقصة" else t }.joinToString(" "); else -> v.texts.joinToString(" ") }; liveRegion = LiveRegionMode.Polite }.padding(horizontal = 20.dp, vertical = c.pad.dp).heightIn(min = c.least.dp), Alignment.Center) {
                @Composable fun seat(x: Word, now: Boolean) { Box(Modifier.height(c.line.dp).clip(round).background(if (now) paper else empty).then(if (now) Modifier.border(2.dp, Color(0xFF8E81DA), round) else Modifier).padding(horizontal = c.side.dp), Alignment.Center) { Box(Modifier.alpha(0f)) { Glyph(x, size) } } }
                when (r.kind) {
                    0 -> Balanced(v.words, size, c.line, gap = c.gap, between = c.between, spare = c.side * 2, seat = { it >= set }) { k, x -> Box(Modifier.onGloballyPositioned { seats[k] = middle(it) }) { if (k < set) Flying(from[k]) { Glyph(x, size) } else seat(x, k == set) } }
                    1 -> Balanced(v.words, size, c.line, gap = c.gap, between = c.between) { k, x -> if (k != r.gap) Glyph(x, size) else Box(Modifier.onGloballyPositioned { seats[k] = middle(it) }, Alignment.Center) { if (won) Box(Modifier.padding(horizontal = c.side.dp)) { Flying(from[k]) { Glyph(x, size) } } else seat(x, true) } }
                    else -> { val z = c.verse(n); Balanced(l, z, z * 1.88f, gap = 7f, between = 4f) } } }
            if (r.kind == 0) FlowRow(Modifier.padding(top = c.above.dp, bottom = 16.dp).fillMaxWidth(), Arrangement.spacedBy(c.apart.dp, Alignment.CenterHorizontally), Arrangement.spacedBy(c.rows.dp)) { val next = if (here >= 2 && set < n) r.tiles.indices.firstOrNull { it !in gone && v.texts[r.tiles[it]] == v.texts[set] } else null
                r.tiles.forEachIndexed { k, x -> Tile(v.words[x], c, k in gone, k == next, shake[k] ?: 0, { tiles[k] = it }) { touch(k) } } }
            else Column(Modifier.padding(top = c.above.dp, bottom = 16.dp), Arrangement.spacedBy(c.rows.dp)) { r.picks.forEachIndexed { k, x -> Pick_(x, r.kind == 1, c, won && k == r.right, k in out, shake[k] ?: 0, { tiles[k] = it }) { choose(k) } } }
        }
        val src = remember { MutableInteractionSource() }; val key = "game$i"; val on = Recite.key == key && Recite.playing
        Row(Modifier.press(src, .96f).clickable(src, null, !over, role = Role.Button) { mark(); if (r.kind == 0) r.tiles.indices.firstOrNull { it !in gone && v.texts[r.tiles[it]] == v.texts[set] }?.let { place(it) } else Recite.play(one(v.r.s, v.r.a), key) }.padding(horizontal = 16.dp).heightIn(min = 44.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Icon(if (r.kind == 0) "eye" else if (on) "pause" else "sound", 19.dp, Purple, 1.9f); Txt(if (r.kind == 0) g("أرني الكلمة التالية", "أريني الكلمة التالية") else if (on) g("أوقف الصوت", "أوقفي الصوت") else g("اسمع الآية", "اسمعي الآية"), face(16f, 24f, FontWeight.SemiBold)) }
        Spacer(Modifier.height(foot.dp))
    } }
/** As high as [h] pixels, and takes no room of its own. */
private fun Modifier.beneath(h: Int) = layout { m, c -> val p = m.measure(Constraints.fixed(c.maxWidth, h)); layout(p.width, 0) { p.place(0, 0) } }
/** What is touched: white by day, and by night a step lighter than the panel, or it would not be seen. */
private val Slate get() = if (Shade.night) Tint else Color.White
/** A word to be set in its place. Once set, its seat here stays, so that no other word moves under the finger. */
@Composable private fun Tile(w: Word, c: Cut, gone: Boolean, risen: Boolean, wrong: Int, at: (Offset) -> Unit, act: () -> Unit) { val src = remember { MutableInteractionSource() }; val (x, edge) = rememberShake(wrong); val up by animateDpAsState(if (risen) (-4).dp else 0.dp, tween(200), label = ""); val r = (22 * c.z).dp; val round = RoundedCornerShape(r)
    Box(Modifier.onGloballyPositioned { at(middle(it)) }.alpha(if (gone) 0f else 1f).graphicsLayer { translationX = x.value.dp.toPx(); translationY = up.toPx() }.then(if (gone) Modifier.clearAndSetSemantics { } else Modifier).press(src, .95f).soft(r, Cast, .15f, 22.dp, 10.dp).clip(round).background(Slate).then(if (edge) Modifier.border(2.dp, Color(0xFF8E81DA), round) else Modifier).clickable(src, ripple(), !gone, role = Role.Button, onClick = act).clearAndSetSemantics { contentDescription = w.text }.height(c.tall.dp).widthIn(min = c.wide.dp).padding(horizontal = c.edge.dp), Alignment.Center) { Glyph(w, c.tile) } }
/** One of the three answers: a word, or the beginning of a verse. The true one takes a green edge and a small tick; a wrong one fades and is touched no more. */
@Composable private fun Pick_(l: List<Word>, word: Boolean, c: Cut, right: Boolean, gone: Boolean, wrong: Int, at: (Offset) -> Unit, act: () -> Unit) { val src = remember { MutableInteractionSource() }; val (x, edge) = rememberShake(wrong); val a by animateFloatAsState(if (gone && !x.isRunning) .45f else 1f, tween(220), label = ""); val round = RoundedCornerShape(24.dp)
    Box(Modifier.onGloballyPositioned { at(middle(it)) }.fillMaxWidth().graphicsLayer { translationX = x.value.dp.toPx(); alpha = a }.press(src, .98f).soft(24.dp, Cast, .14f, 22.dp, 10.dp).clip(round).background(Slate).then(if (right) Modifier.border(2.dp, Settled, round) else if (edge) Modifier.border(2.dp, Color(0xFF8E81DA), round) else Modifier).clickable(src, ripple(), !gone && !right, role = Role.Button, onClick = act).clearAndSetSemantics { contentDescription = (if (word) l else l.take(6)).joinToString(" ") { it.text } + if (right) "، صحيح" else if (gone) "، ليست هي" else "" }.height(c.pick.dp).padding(horizontal = 14.dp), Alignment.Center) {
        if (word) Glyph(l[0], 32 * c.z) else FirstWords(l, max(19f, 24 * c.z), Modifier.fillMaxWidth().padding(horizontal = 22.dp), most = if (l.size <= 6) 6 else 5)
        if (right) Box(Modifier.align(Alignment.CenterEnd)) { Icon("check", 18.dp, Settled, 2.8f) } } }

private val FIVE = listOf("", "سؤالًا", "سؤالين", "ثلاثة", "أربعة", "خمسة")
/** The end: the arc lit whole, once, over the open mushaf; and what was hard, to be taken again by whoever wishes. */
@Composable private fun GameEnd(me: Me, play: Game, hard: List<Riddle>, again: () -> Unit, close: () -> Unit) { val c = LocalContext.current; val book = remember { Arts.of(c, "n-mushaf") }; val still = rememberStill(); DisposableEffect(Unit) { Above.game = true; onDispose { Above.game = false } }; val n = hard.size
    val say = SkySay(if (play.round > 1) g("أعدتَ الصعب", "أعدتِ الصعب") else "${g("أتممتَ", "أتممتِ")} ${FIVE.getOrElse(play.q.size) { "خمسة" }}", listOf(fromText(play.span)), about = "مصحفٌ مفتوح، والقوس فوقه مضيءٌ كلّه")
    Home(rememberRoll(), { }, me, 0, say, if (n > 0) SkyAct(g("أعد الصعب", "أعيدي الصعب"), "refresh", act = again) else SkyAct("تمّ", "check", act = close), art = { p ->
        Scene(me.f, Voice.Whole, Modifier.align(Alignment.TopCenter).offset(y = p.sy.dp).width(p.sw.dp), move = !still, onSky = true, rugs = false); val z = 236 * p.k * 1100 / 344
        if (book != null) Canvas(Modifier.align(Alignment.TopCenter).offset(y = (p.cy - 122 * p.k * 1100 / 344).dp).size(z.dp)) { val k = size.width / book.w; withTransform({ scale(k, k, Offset.Zero); translate(-book.x, -book.y) }) { curves(book, from = 1) } }
    }, bar = false) {
        if (n == 0) Txt("كلّها من حفظك", face(28f, 40f, FontWeight.Bold), modifier = Modifier.semantics { heading() })
        else Column { Txt(if (n == 2) g("تعيدهما مرّةً؟", "تعيدينهما مرّةً؟") else g("تعيدها مرّةً؟", "تعيدينها مرّةً؟"), face(15f, 22f, FontWeight.SemiBold)); Txt(if (n == 1) "آيةٌ صعبت ${g("عليك", "عليكِ")}" else if (n == 2) "آيتان صعبتا ${g("عليك", "عليكِ")}" else "${ar(n)} آياتٍ صعبت ${g("عليك", "عليكِ")}", face(28f, 40f, FontWeight.Bold), modifier = Modifier.semantics { heading() }); Spacer(Modifier.height(10.dp))
            hard.forEachIndexed { i, r -> val v = play.l[r.at]; if (i > 0) Sep(); Row(Modifier.fillMaxWidth().heightIn(min = 66.dp).clearAndSetSemantics { contentDescription = "الآية ${ar(v.r.a)}: ${v.texts.take(6).joinToString(" ")}" }, Arrangement.spacedBy(14.dp), Alignment.CenterVertically) { Box(Modifier.size(42.dp).clip(CircleShape).background(SkyTint), Alignment.Center) { Txt(ar(v.r.a), face(16f, 22f, FontWeight.Bold), lines = 1) }; FirstWords(v.words + listOfNotNull(v.end), 24f, Modifier.weight(1f), center = false, most = 6) } }
            Box(Modifier.fillMaxWidth().padding(top = 18.dp), Alignment.Center) { val src = remember { MutableInteractionSource() }; Row(Modifier.press(src, .96f).clickable(src, null, role = Role.Button, onClick = close).padding(horizontal = 20.dp).heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) { Txt("يكفي اليوم", face(16f, 24f, FontWeight.SemiBold)) } } } } }
