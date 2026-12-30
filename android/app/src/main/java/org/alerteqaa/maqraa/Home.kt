package org.alerteqaa.maqraa

import android.Manifest
import android.content.Context
import android.os.Build
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.material3.ripple
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.random.Random

// ───── What the skies say: thought alone, no drawing, and tested so ─────
/** A number and what it counts: one and two are said, not written. */
private fun spell(n: Int, one: String, two: String, few: String, many: String = one): Pair<String, String> = when (n) { 1 -> one to ""; 2 -> two to ""; in 3..10 -> ar(n) to few; else -> ar(n) to many }
/** How long until then, for the middle of the arc. */
fun midOf(at: Long, now: Long): Mid { val left = at - now; if (left < MIN / 2) return Mid("", "الآن", word = true); val m = ((left + MIN / 2) / MIN).toInt(); val days = (date(at).toLocalDate().toEpochDay() - date(now).toLocalDate().toEpochDay()).toInt()
    val (n, u) = if (m < 60) spell(m, "دقيقة", "دقيقتين", "دقائق") else if (m < 1440) spell((m + 30) / 60, "ساعة", "ساعتين", "ساعات") else spell(max(1, days), "يوم", "يومين", "أيّام", "يومًا"); return Mid("بعد", n, u) }
private val SOON = Mid("", "قريبًا", word = true)
private fun aloud(m: Mid) = listOf(m.top, m.n, m.unit).filter { it.isNotEmpty() }.joinToString(" ")
private fun join(l: List<String>) = l.filter { it.isNotEmpty() }.joinToString("، ")

/** [key]: what the button does. */
class StudentNow(val key: String, val say: SkySay, val btn: String, val icon: String)
/** The first that is true wins. [h]: the meeting shown; [steps]: what the day asks; [first]: for who has no sheikh yet, the first of his first steps not taken. */
fun studentNow(l: List<J>, h: J?, steps: List<Step>, first: First?, now: Long): StudentNow { val us = g("أنت وشيخك", "أنتِ ومعلّمتك"); val left = steps.any { !it.done }
    if (h == null) return StudentNow(if (first != null) "first" else "mushaf", SkySay(g("نختار لك شيخًا", "نختار لكِ معلّمة"), listOf("يصلك الخبر هنا حين يتمّ"), SOON, g("أنت على بساطك، وبساط شيخك ينتظره", "أنتِ على بساطك، وبساط معلّمتك ينتظرها"), host = null), first?.verb ?: g("افتح المصحف", "افتحي المصحف"), first?.icon ?: "mushaf")
    val at = h["next"].n; val who = if (h["supervisor"].yes) "مع ${h["supervisor"].s}" else ""; val short = if (l.size > 1) kind(h["kind"].s).label else ""; fun lines(vararg x: String) = x.filter { it.isNotEmpty() }.distinct()
    fun day(soon: Boolean, say: SkySay) = if (!left) StudentNow("mushaf", say, g("افتح المصحف", "افتحي المصحف"), "mushaf") else StudentNow("step", say, if (soon) g("استعدّ للقاء", "استعدّي للقاء") else if (steps.any { it.done }) g("أكمل يومك", "أكملي يومك") else g("ابدأ يومك", "ابدئي يومك"), "play")
    if (h["liveAt"].yes) return StudentNow("live", SkySay(g("شيخك ينتظرك", "معلّمتك تنتظرك"), lines(join(listOf("اللقاء مفتوح", who)), short.ifEmpty { "اللقاء مفتوح" }), Mid("", "الآن", word = true), "$us، واللقاء مفتوحٌ الآن", voice = Voice.Call), g("ادخل اللقاء", "ادخلي اللقاء"), "live")
    if (at == 0L) return day(false, SkySay("يُحدَّد موعدك قريبًا", lines(who, short), SOON, "$us، والموعد يُحدَّد قريبًا"))
    val m = midOf(at, now); val on = whenText(at, now); val about = "$us، ${aloud(m)}"
    if (h["excused"].list.any { it.n == at }) return SkySay(g("اعتذرتَ عن لقائك", "اعتذرتِ عن لقائك"), lines(on, short), m, about, guest = false).let { if (h["owed"].i > 0) StudentNow("owed", it, g("احجز بديلًا", "احجزي بديلًا"), "calendar") else StudentNow("back", it, "سأحضر", "check") }
    val enter = g("ادخل وانتظر", "ادخلي وانتظري"); if (at - now < MIN / 2) return StudentNow("door", SkySay("حان موعدك", lines(g("يدخل شيخك بعد قليل", "تدخل معلّمتك بعد قليل"), short), m, about), enter, "live")
    val was = h["moved"].orNull?.let { "نُقل عن ${whenText(it["at"].n, now)}" } ?: ""; val say = SkySay(on, lines(join(listOf(was, who)), if (short.isEmpty()) was else short), m, about, "لقاؤك $on")
    return if (at - now < 45 * MIN) StudentNow("door", say, enter, "live") else day(at - now < 12 * HOUR, say) }

fun studentOf(x: Meet) = x.h["student"]["name"].s.ifEmpty { x.h["name"].s }
class SheikhNow(val key: String, val say: SkySay, val btn: String, val icon: String, val x: Meet? = null)
/** [here]: who stands at the door now. A meeting that runs comes before a student at the door: one room at a time. */
fun sheikhNow(any: Boolean, today: List<Meet>, later: List<Meet>, here: Set<String>, hours: Boolean, now: Long): SheikhNow { val open = g("افتح المصحف", "افتحي المصحف"); val begin = g("ابدأ اللقاء", "ابدئي اللقاء")
    if (!any) return SheikhNow(if (hours) "mushaf" else "hours", SkySay(g("لم يُسنَد إليك طالبٌ بعد", "لم تُسنَد إليك طالبةٌ بعد"), listOf(g("يظهر هنا بموعده", "تظهر هنا بموعدها")), SOON, g("أنت على بساطك، وبساط الطالب ينتظره", "أنتِ على بساطك، وبساط الطالبة ينتظرها"), guest = null), if (hours) open else g("حدّد أوقاتك", "حدّدي أوقاتك"), if (hours) "mushaf" else "clock")
    val x = today.firstOrNull { it.state == "live" } ?: today.firstOrNull { it.open && it.h["id"].s in here } ?: upNext(today)
    if (x != null) { val name = callName(studentOf(x)); val wird = x.h["portion"].span?.let(::spanText) ?: ""; val len = minutes(x.h["duration"].i); val lines = listOf(join(listOf(wird, len)), wird, len).filter { it.isNotEmpty() }.distinct(); val c = clock(x.at).split(' '); val hour = c[0]; val title = "$name، $hour"; val gone = ((now - x.at) / MIN).toInt()
        return when {
            x.state == "live" -> SheikhNow("enter", SkySay("لقاؤك مع $name", lines, Mid("", "الآن", word = true), "${g("أنت", "أنتِ")} و$name، واللقاء جارٍ الآن", title), g("عُد إلى اللقاء", "عودي إلى اللقاء"), "live", x)
            x.h["id"].s in here -> SheikhNow("enter", SkySay("$name عند الباب", lines, Mid(g("موعده", "موعدها"), hour, c.getOrElse(1) { "" }), "$name عند الباب، والموعد ${clock(x.at)}", title), begin, "live", x)
            x.state == "late" || x.at - now < MIN / 2 -> SheikhNow("enter", SkySay("حان لقاء $name", if (gone >= 3) listOf("مضى ${minutes(gone)}") else lines, Mid("", "الآن", word = true), "حان لقاء $name", title), begin, "live", x)
            else -> { val m = midOf(x.at, now); val near = x.at - now < 45 * MIN; SheikhNow(if (near) "enter" else "plan", SkySay("$name، ${clock(x.at)}", lines, m, "${g("أنت", "أنتِ")} و$name، ${aloud(m)}", title), if (near) begin else g("انظر خطّته", "انظري خطّتها"), if (near) "live" else "list", x) } } }
    val z = later.firstOrNull() ?: return SheikhNow("calendar", SkySay("لا لقاءات قريبة", mid = SOON, about = "لا لقاءات قريبة"), g("افتح التقويم", "افتحي التقويم"), "calendar"); val m = midOf(z.at, now); val on = whenText(z.at, now)
    return SheikhNow("calendar", SkySay(on, listOf(g("أوّلها ${callName(studentOf(z))}", "أولاها ${callName(studentOf(z))}")), m, "أوّل لقاءاتك القادمة ${aloud(m)}"), if (day(z.at, now) == "غدًا") g("انظر يوم غد", "انظري يوم غد") else g("انظر التقويم", "انظري التقويم"), "calendar") }

/** [key]: where the button leads; [one]: the one meeting it is about; [mark]: opening it means it was looked at today. */
class DaySay(val key: String, val t: String, val three: List<Pair<Int, String>>, val btn: String, val icon: String, val one: Meet? = null, val mark: List<String> = emptyList())
/**
 * The manager's day in one sentence. It comes from the figures, always: it never says that all is well on what it does not know.
 * [l]: today's meetings; [stale]: when the last answer came, if it is no longer fresh; [seen]: missed meetings already looked at today.
 */
fun daySay(l: List<Meet>, now: Long, stale: Long? = null, seen: Set<String> = emptySet()): DaySay { val on = l.filter { it.state != "off" && it.state != "sorry" }; val live = on.count { it.state == "live" }; val done = on.count { it.state == "done" }; val away = on.count { it.state == "away" }
    val late = on.filter { it.state == "late" && now - it.at > 5 * MIN }; val lost = on.filter { it.state == "missed" }; val next = on.filter { it.state == "next" || (it.state == "late" && now - it.at <= 5 * MIN) }; val ran = done + away; val unseen = lost.filter { it.key !in seen }
    val usual = listOf(live to "تجري الآن", ran to "تمّت", next.size to "قادمة"); val board = "لوحة اليوم"
    return when {
        stale != null -> DaySay("again", "آخر ما وصلنا ${if (day(stale, now) == "اليوم") clock(stale) else whenText(stale, now)}", if (on.isEmpty()) emptyList() else usual, g("أعد المحاولة", "أعيدي المحاولة"), "refresh")
        on.isEmpty() -> DaySay("calendar", "لا لقاءات اليوم", emptyList(), g("افتح التقويم", "افتحي التقويم"), "calendar")
        late.isNotEmpty() -> DaySay(if (late.size == 1) "one" else "board", count(late.size, "لقاءٌ تأخّر", "لقاءان تأخّرا", "لقاءات تأخّرت", "لقاءً تأخّر"), listOf(late.size to "تأخّر", live to "تجري الآن", ran to "تمّت"), if (late.size == 1) g("انظر فيه", "انظري فيه") else g("انظر فيها", "انظري فيها"), "eye", late[0])
        unseen.isNotEmpty() -> DaySay(if (unseen.size == 1) "one" else "board", count(unseen.size, "لقاءٌ لم يُعقد", "لقاءان لم يُعقدا", "لقاءات لم تُعقد", "لقاءً لم يُعقد"), listOf(lost.size to "لم يُعقد", live to "تجري الآن", ran to "تمّت"), if (unseen.size == 1) g("انظر فيه", "انظري فيه") else g("انظر فيها", "انظري فيها"), "eye", unseen[0], lost.map { it.key })
        live + next.size == 0 -> DaySay("board", "انتهت لقاءات اليوم", listOf(done to "تمّت", away to "غاب", lost.size to "لم يُعقد"), board, "table")
        live + ran == 0 -> DaySay("board", "${if (lost.isEmpty()) "أوّلها" else "التالي"} ${clock(next[0].at)}", usual, board, "table")
        else -> DaySay("board", "اليوم يسير كما ينبغي", usual, board, "table") } }
/** «وِردان وسؤالٌ وموعد»: what waits, said as one says it. */
fun partsText(l: List<Pair<Int, List<String>>>, glue: String = " و"): String { val x = l.filter { it.first > 0 }; return x.mapIndexed { i, (n, w) -> count(n, w[0], w[1], w[2], w[3]) + if (n == 1 && glue == " و" && i < x.size - 1) "\u064C" else "" }.joinToString(glue) }
private val WIRDS = listOf("وِرد", "وِردان", "أوراد", "وِردًا"); private val ASKS = listOf("سؤال", "سؤالان", "أسئلة", "سؤالًا"); private val DATES = listOf("موعد", "موعدان", "مواعيد", "موعدًا"); private val RATES = listOf("تقدير", "تقديران", "تقديرات", "تقديرًا"); private val AWAY = listOf("غائب", "غائبان", "غائبين", "غائبًا")

/** Whose meeting it is: his own page, or the board when it is of no one yet. */
fun personOf(x: Meet) = x.h["student"]["id"].s.let { if (it.isEmpty()) "/app/board" else "/app/people/$it" }
/** What wants a look from the manager, the most pressing first. */
class Need(val t: String, val s: String, val i: String, val h: String)
fun needsOf(d: J, l: List<Meet>, now: Long): List<Need> { val c = d["counts"]; return l.filter { it.state == "late" && now - it.at > 5 * MIN }.map { Need("لم يُفتح لقاء ${studentOf(it)}", "${it.h["supervisor"].s}، مضى ${minutes(((now - it.at) / MIN).toInt())}", "clock", personOf(it)) } +
    listOfNotNull(d["unplaced"].list.size.takeIf { it > 0 }?.let { Need(count(it, "طالبٌ بلا شيخ", "طالبان بلا شيخ", "طلابٌ بلا شيخ", "طالبًا بلا شيخ"), g("اختر لهم من «الناس»", "اختاري لهم من «الناس»"), "people", "/app/people?alone") }) +
    d["halaqat"].list.filter { !it["student"].no && it["times"].list.isEmpty() && it["next"].no }.map { Need("${it["student"]["name"].s} بلا موعد", "مع ${it["supervisor"].s}", "calendar", "/app/people/${it["student"]["id"].s}") } +
    listOfNotNull((c["supervisors"].i - c["ready"].i).takeIf { it > 0 }?.let { Need(count(it, "شيخٌ لم يحدّد أوقاته", "شيخان لم يحدّدا أوقاتهما", "مشايخ لم يحدّدوا أوقاتهم", "شيخًا لم يحدّدوا أوقاتهم"), "بأوقاتهم تُقترح المواعيد", "clock", "/app/people") }, c["invited"].i.takeIf { it > 0 }?.let { Need(count(it, "حسابٌ لم يُفعَّل", "حسابان لم يُفعَّلا", "حسابات لم تُفعَّل", "حسابًا لم يُفعَّل"), g("أعد إرسال رابط الدعوة", "أعيدي إرسال رابط الدعوة"), "key", "/app/people?new") }) +
    d["leaves"].list.map { Need(it["name"].s + if (it["id"].yes) " في إجازة" else "", "من ${day(it["from"].n)} إلى ${day(it["to"].n - 1)}", "calendar", if (it["id"].yes) "/app/people/${it["id"].s}" else "/app/calendar") } }

// ───── The first steps: they tick themselves, then go ─────
/** [t]: its name; [verb]: said as a thing to do; [s]: why. */
class First(val t: String, val verb: String, val s: String, val icon: String, val done: Boolean, val h: String)
fun firstSteps(c: Context, me: Me, d: J): List<First> { val bell = First("الإشعارات", g("فعّل الإشعارات", "فعّلي الإشعارات"), "ليصلك تذكير لقائك", "bell", Notify.allowed(c), "/app/alerts"); val tried = Readiness.at > 0; val phone = First("هاتفك جاهز", g("جرّب هاتفك", "جرّبي هاتفك"), "الشبكة والمايك والسمّاعة", "phones", tried, "/app/ready"); val pairs = d["halaqat"].list
    return when {
        me.student -> { val read = Api.plain.getInt("page", 0) > 0; listOf(bell, First(g(if (read) "فتحت المصحف" else "المصحف", if (read) "فتحتِ المصحف" else "المصحف"), g("افتح المصحف", "افتحي المصحف"), "يحفظ لك موضعك فيه", "mushaf", read, "/app/mushaf"), phone, First(g("سمّع آية", "سمّعي آية"), g("سمّع آية", "سمّعي آية"), g("تنكشف كلماتها وأنت تقرأ", "تنكشف كلماتها وأنتِ تقرئين"), "mic", Takes.list.isNotEmpty() || Api.plain.getBoolean("recited", false), if (Ear.able) "/app/recite" else "/app/voice")) }
        me.sheikh -> listOf(First("أوقاتك", g("حدّد أوقاتك", "حدّدي أوقاتك"), g("فتُقترح منها مواعيد الطلاب", "فتُقترح منها مواعيد الطالبات"), "clock", d["hours"].i > 0, "/app/hours"), bell, phone, First("الأوراد", g("دع الأوراد توضع وحدها", "دعي الأوراد توضع وحدها"), g("بعد كلّ لقاء، بقدر كلّ طالب", "بعد كلّ لقاء، بقدر كلّ طالبة"), "spark", pairs.isNotEmpty() && pairs.all { it["auto"].yes }, "/app/plan"))
        else -> listOf(First("المشايخ", g("أضف مشايخك", "أضيفي مشايخك"), "ثم يحدّد كلٌّ أوقاته", "people", d["counts"]["supervisors"].i > 0, "/app/people"), bell, First("القرارات", g("انظر ما ينتظر قرارك", "انظري ما ينتظر قرارك"), "بطاقةً بطاقة، والمقترح جاهز", "bolt", d["counts"]["requests"].i + d["counts"]["unplaced"].i == 0, "/app/deck")) } }
/** What is still small at the foot of every home: the first steps until they are done, then the bell if it was never opened. */
private class Start(val list: List<First>, val over: Boolean, val entry: Entry?, val sheet: @Composable () -> Unit, val ring: () -> Unit)
@Composable private fun rememberStart(me: Me, d: J?): Start { val c = LocalContext.current; var over by remember { mutableStateOf(Api.plain.getBoolean("started", false)) }; var open by remember { mutableStateOf(false) }; var turn by remember { mutableIntStateOf(0) }; LaunchedEffect(Unit) { if (me.student) Takes.load(c) }
    val l = if (d == null) emptyList() else turn.let { firstSteps(c, me, d) }; val n = l.count { it.done }; fun close() { over = true; open = false; Api.plain.edit().putBoolean("started", true).apply() }
    LaunchedEffect(n, l.size) { if (l.isNotEmpty() && n == l.size && !over) close() }
    val ring = asking(*(if (Build.VERSION.SDK_INT >= 33) arrayOf(Manifest.permission.POST_NOTIFICATIONS) else emptyArray())) { _ -> if (Notify.allowed(c)) { Push.on(); App.tell("يصلك التذكير على هاتفك.") } else { Api.plain.edit().putBoolean("nobell", true).apply(); if (!over) Nav.go("/app/alerts") }; turn++ }
    val entry = if (d == null) null else if (!over) Entry("path", "خطواتك الأولى: ${ar(n)} من ${ar(l.size)}") { open = true } else if (!Notify.allowed(c) && !Api.plain.getBoolean("nobell", false)) Entry("bell", g("فعّل التذكير", "فعّلي التذكير"), ring) else null
    return Start(l, over, entry, { if (open) Sheet("خطواتك الأولى", "تُعلَّم وحدها كلّما أتممت واحدة", { open = false }) { Rows(l) { x -> Line(x.verb, x.s, x.icon, !x.done, act = if (x.done) null else ({ open = false; if (x.icon == "bell") ring() else Nav.go(x.h) })) { if (x.done) Tick(true) else Icon("next", 17.dp) } }; Btn(g("أخفِها", "أخفيها"), Look.Soft) { close() } } }, ring) }

// ───── Words of the Quran in lines ─────
/** How many of these stand on one line: all of them, or as many as leave room for [tail]; and never all but the last, which is the verse's number. */
fun fitting(w: List<Int>, gap: Int, room: Int, tail: Int): Int { if (w.sum() + gap * max(0, w.size - 1) <= room) return w.size; var n = 0; var at = 0; while (n < w.size) { val next = at + w[n] + if (n > 0) gap else 0; if (next + tail > room) break; at = next; n++ }; return min(n, w.size - 2).coerceAtLeast(min(1, w.size)) }
/** Where the lines break: as few as the whole width allows, in the narrowest box that keeps their number, so that no line is left with a word alone. [tied]: the last piece, the verse's number, never stands without the word before it. */
fun balance(w: List<Int>, gap: Int, room: Int, tied: Boolean): List<IntRange> { if (w.isEmpty()) return emptyList()
    fun lines(box: Int): List<IntRange> { val out = ArrayList<IntRange>(); var from = 0; var at = 0; for (i in w.indices) { val next = if (i == from) w[i] else at + gap + w[i]; if (i > from && next > box) { val cut = if (tied && i == w.size - 1 && i - 1 > from) i - 1 else i; out.add(from until cut); from = cut; at = gap * (i - cut); for (k in cut..i) at += w[k] } else at = next }; out.add(from until w.size); return out }
    val n = lines(room).size; var lo = w.max(); var hi = max(lo, room); while (lo < hi) { val m = (lo + hi) / 2; if (lines(m).size <= n) hi = m else lo = m + 1 }; return lines(lo) }
/** A verse in balanced lines, each [line] high. [seat]: which words stand on a seat wider than themselves by [spare]; the lines are broken as if all of them did, so that nothing jumps when a word takes its place. */
@Composable fun Balanced(words: List<Word>, size: Float, line: Float, modifier: Modifier = Modifier, gap: Float = 5f, between: Float = 0f, center: Boolean = true, spare: Float = 0f, seat: (Int) -> Boolean = { false }, word: @Composable (Int, Word) -> Unit = { _, w -> Glyph(w, size) }) =
    Layout({ words.forEachIndexed { i, w -> Box(contentAlignment = Alignment.Center) { word(i, w) } } }, modifier.fillMaxWidth()) { ms, c ->
        val ps = ms.map { it.measure(Constraints()) }; val g = gap.dp.roundToPx(); val more = spare.dp.roundToPx(); val high = line.dp.roundToPx(); val space = between.dp.roundToPx(); val room = c.maxWidth
        val rows = balance(ps.mapIndexed { i, p -> if (more == 0 || seat(i)) p.width else p.width + more }, g, room, words.lastOrNull()?.end == true)
        layout(room, max(0, rows.size * high + (rows.size - 1) * space)) { rows.forEachIndexed { r, l -> var wide = g * (l.last - l.first); for (i in l) wide += ps[i].width; var x = if (center) (room + wide) / 2 else room; for (i in l) { x -= ps[i].width; ps[i].place(x, r * (high + space) + (high - ps[i].height) / 2); x -= g } } } }
/** A verse on one line: whole, with its number, if it fits; else as many whole words as fit, then «…» in the app's own letters, never to be taken for its end. [most]: no more words than this. */
@Composable fun FirstWords(words: List<Word>, size: Float, modifier: Modifier = Modifier, center: Boolean = true, most: Int = 99, dots: Boolean = true) { val small = with(LocalDensity.current) { (size * .86f).dp.toPx().toSp() }; val l = if (words.size > most) words.take(most) else words; val cut = l.size < words.size
    Layout({ l.forEach { w -> Box { Glyph(w, size) } }; Text("…", color = Purple, style = TextStyle(fontFamily = Plex, fontWeight = FontWeight.Medium, fontSize = small)) }, modifier) { ms, c ->
        val ps = ms.map { it.measure(Constraints()) }; val tail = ps.last(); val g = 5.dp.roundToPx(); val far = 7.dp.roundToPx(); val room = c.maxWidth; val rest = if (dots) tail.width + far else 0; val w = List(l.size) { ps[it].width }
        val n = if (cut) min(l.size, fitting(w + 0, g, room - rest - g, 0)) else fitting(w, g, room, rest); val more = dots && n < words.size; var wide = g * max(0, n - 1) + if (more) rest else 0; for (i in 0 until n) wide += w[i]; val high = (size * 1.75f).dp.roundToPx()
        layout(room, high) { var x = if (center) (room + wide) / 2 else room; for (i in 0 until n) { x -= w[i]; ps[i].place(x, (high - ps[i].height) / 2); x -= g }; if (more) tail.place(x + g - rest, (high - tail.height) / 2) } } }
/** The words of a passage: null while they come, none when they could not. */
@Composable fun rememberWords(x: Span?): List<Word>? { val l = remember(x) { mutableStateOf<List<Word>?>(null) }; LaunchedEffect(x, App.offline) { if (x != null && l.value.isNullOrEmpty()) l.value = runCatching { Quran.words(x) }.getOrDefault(emptyList()) }; return l.value }
fun plainText(l: List<Word>) = l.filter { !it.end }.joinToString(" ") { it.text }
/** What he recited well on his sheikh, verse by verse. */
fun knownOf(turns: List<J>): List<Ref> = turns.filter { it["kind"].s != "tafsir" && it["rating"].i >= 3 }.mapNotNull { it["span"].span }.flatMap { x -> (x.from.index..min(x.to.index, x.from.index + 300)).map { refAt(it) } }.distinct()
/** One short verse of them for each day, the same all day. */
@Composable private fun rememberVerse(turns: J?): List<Word> { val c = LocalContext.current; val day = amman(App.tick); return produceState(emptyList<Word>(), turns != null, day, App.offline) { val l = turns?.get("turns")?.list ?: return@produceState; value = runCatching { withContext(Dispatchers.Default) { knownOf(l).shuffled(Random(day)).firstOrNull { Finder.size(c, it) in 3..12 } }?.let { Quran.words(one(it.s, it.a)) } }.getOrNull() ?: emptyList() }.value }

// ───── The student ─────
/** A place on the thread of the day. */
private class Seat(val t: String, val icon: String, val done: Boolean, val sub: String, val time: String = "", val act: () -> Unit)
/** The day as one thread: what is done is small and settled, what is now is large and lifts the strokes near it like a voice, what comes waits. */
@Composable private fun DayThread(l: List<Seat>) { val at = l.indexOfFirst { !it.done }; val tap = rememberTap(); fun about(i: Int) = join(listOf(l[i].t, if (l[i].done) "تمّت" else if (i == at) "الآن" else "", l[i].sub))
    val node = @Composable { i: Int, big: androidx.compose.ui.unit.Dp -> val s = l[i]; val now = i == at; Box(Modifier.requiredSize(if (s.done) 33.dp else if (now) big else 40.dp).then(if (now) Modifier.soft(big / 2, Cast, .28f, 18.dp, 8.dp) else Modifier).clip(CircleShape).background(if (s.done) SolidColor(Settled) else if (now) PurpleFill else SolidColor(SkyTint)), Alignment.Center) { if (s.done) Icon("check", 17.dp, OnSettled, 3f) else Icon(s.icon, if (now) 26.dp else 20.dp, if (now) Color.White else Purple, if (now) 2f else 1.8f) } }
    if (rememberBig() > 1.5f) { Column(Modifier.padding(top = 8.dp)) { l.forEachIndexed { i, s -> val src = remember { MutableInteractionSource() }; Row(Modifier.fillMaxWidth().press(src, .98f).clickable(src, null, role = Role.Button) { tap(); s.act() }.clearAndSetSemantics { contentDescription = about(i) }.heightIn(min = 64.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) { Box(Modifier.width(56.dp), Alignment.Center) { node(i, 56.dp) }; Txt(s.t, face(16f, 25f, if (i == at) FontWeight.Bold else FontWeight.Medium), modifier = Modifier.weight(1f)); if (s.time.isNotEmpty() && !s.done) Txt(s.time, face(13f, 20f)) } } }; return }
    BoxWithConstraints(Modifier.fillMaxWidth().padding(top = 12.dp)) { val n = l.size; val seat = maxWidth / n; val big = if (seat < 50.dp) 46.dp else 56.dp; val lit = Lit; val dim = SkyTint2; val reach = if (at < 0) 1.1f else (at + .5f) / n
        // every step is named wherever all the names have room, a little smaller if need be; else only what is now
        val tm = rememberTextMeasurer(); val px = with(LocalDensity.current) { (seat - 3.dp).toPx() }; val styles = listOf(13f, 12.5f, 12f).map { face(it, 20f, FontWeight.Medium) }
        val fit = remember(tm, l.map { it.t }, at, px, styles) { styles.firstOrNull { y -> l.indices.all { i -> tm.measure(l[i].t, if (i == at) y.copy(fontWeight = FontWeight.Bold) else y, softWrap = false, maxLines = 1).size.width <= px } } }
        Canvas(Modifier.fillMaxWidth().height(56.dp)) { val w = size.width / density; val k = floor(w / 6.6f).toInt(); val y = size.height / 2; for (i in 0..k) { val x = i * w / k; val u = 1 - x / w; if (l.indices.any { abs(u - (it + .5f) / n) * w < (if (l[it].done) 16.5f else if (it == at) big.value / 2 else 20f) + 5 }) continue; val far = (max(abs(u - reach) * w, 30f) - 30) / 34; val h = (7 + 15 * exp(-far * far)) / 2; drawLine(if (u <= reach) lit else dim, Offset(x.dp.toPx(), y - h.dp.toPx()), Offset(x.dp.toPx(), y + h.dp.toPx()), 2.4.dp.toPx(), StrokeCap.Round) } }
        Row(Modifier.fillMaxWidth()) { l.forEachIndexed { i, s -> val src = remember { MutableInteractionSource() }; Column(Modifier.weight(1f).press(src, .95f).clickable(src, null, role = Role.Button) { tap(); s.act() }.clearAndSetSemantics { contentDescription = about(i) }, Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) { Box(Modifier.requiredSize(56.dp), Alignment.Center) { node(i, big) }
            if (fit != null || i == at) Text(s.t, Modifier.wrapContentWidth(unbounded = true), style = (fit ?: styles[0]).let { if (i == at) it.copy(fontWeight = FontWeight.Bold) else it }, maxLines = 1, softWrap = false) else Spacer(Modifier.height(20.dp)) } } } } }
/** What the reciter's voice is known by: the lesson of tafsir is another passage than the wird. */
private fun voiceOf(h: J) = if (h["kind"].s == "tafsir") "lesson" else "wird"
/** His wird: its name large, its first words as the mushaf prints them, and the three things done with it. [said]: takes this very passage to the screen that hears him, though he has more than one. */
@Composable private fun WirdPart(h: J, said: (Span) -> Unit, read: () -> Unit) { val x = h["portion"].span; val tafsir = h["kind"].s == "tafsir"; val key = voiceOf(h); val huge = rememberBig() > 1.5f
    Column(Modifier.lift(2.dp).fillMaxWidth()) { Txt(if (tafsir) "درسك القادم" else "وِردك", face(15f, 22f, FontWeight.SemiBold)); if (x == null) Txt(g("يضعه شيخك في أوّل لقاء", "تضعه معلّمتك في أوّل لقاء"), face(22f, 32f, FontWeight.Bold), modifier = Modifier.semantics { heading() }) else { Txt(spanText(x), face(28f, 40f, FontWeight.Bold), modifier = Modifier.semantics { heading() })
        val words = rememberWords(Span(x.from, x.from)); val edge = LocalEdge.current; var seen by remember { mutableStateOf(false) }; val a by animateFloatAsState(if (seen) 1f else 0f, tween(200), label = ""); val tap = rememberTap(); val verb = g("اقرأ", "اقرئي")
        Box(Modifier.padding(top = 12.dp).fillMaxWidth().clip(RoundedCornerShape(30.dp)).background(SkyTint).clickable(role = Role.Button) { tap(); read() }.clearAndSetSemantics { contentDescription = "$verb ${spanText(x)}. " + plainText(words ?: emptyList()) }.padding(14.dp, 16.dp, 14.dp, if (huge) 16.dp else 44.dp)) {
            // words of the Quran are never seen half behind the dock: they come when their whole height is above it
            Box(Modifier.fillMaxWidth().onGloballyPositioned { seen = it.positionInRoot().y + it.size.height <= edge }.graphicsLayer { alpha = a }.padding(vertical = 6.dp).heightIn(min = 42.dp), Alignment.Center) { if (words == null) Unit else if (words.isEmpty()) Txt("تظهر كلماته حين يتّصل هاتفك", face(14f, 22f)) else FirstWords(words, 24f, Modifier.fillMaxWidth()) } }
        val mine = Recite.key == key; val on = mine && Recite.playing; val white = SolidColor(SkyPaper); val book = tafsir || !Ear.able; val open = { Nav.page = pageOf(x.from); Nav.go("/app/mushaf") }
        @Composable fun acts(m: Modifier) { Orb("mushaf", verb, 60.dp, PurpleFill, Color.White, m, 24.dp, 1.9f, true, 7.dp, true, huge, act = read); Orb(if (on) "pause" else "sound", if (on) g("أوقف", "أوقفي") else g("اسمع", "اسمعي"), 60.dp, white, Purple, m, 24.dp, 1.9f, true, 7.dp, true, huge, ring = if (mine) (Recite.at + 1f) / max(1, Recite.size) else -1f) { Recite.play(x, key) }
            if (book) Orb("page", "المصحف", 60.dp, white, Purple, m, 24.dp, 1.9f, true, 7.dp, true, huge, act = open) else Orb("mic", g("سمّع", "سمّعي"), 60.dp, white, Purple, m, 24.dp, 1.9f, true, 7.dp, true, huge) { said(x) } }
        if (huge) Column(Modifier.padding(top = 14.dp), Arrangement.spacedBy(12.dp)) { acts(Modifier.fillMaxWidth()) } else Row(Modifier.lift(30.dp).fillMaxWidth(), Arrangement.spacedBy(34.dp, Alignment.CenterHorizontally)) { acts(Modifier.width(62.dp)) } } } }
/** One quiet line, and it changes: news of his meetings, else his sheikh's word, else a verse of what he has memorised. */
@Composable private fun QuietNews(t: String, act: () -> Unit) = Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(23.dp)).clickable(role = Role.Button, onClick = act), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) { Box(Modifier.size(46.dp).clip(CircleShape).background(SkyTint), Alignment.Center) { Icon("bell", 21.dp, Purple, 1.9f) }; Txt(t, face(16f, 26f), lines = 4, modifier = Modifier.weight(1f)) }
@Composable private fun QuietWord(name: String, t: String, f: Boolean, act: (() -> Unit)?) = Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(23.dp)).then(if (act != null) Modifier.clickable(role = Role.Button, onClick = act) else Modifier), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) { Ava(name, f && !Shade.night, 46.dp); Column(Modifier.weight(1f)) { Txt(name, face(13f, 20f, FontWeight.SemiBold), lines = 1); Txt(t, face(16f, 26f), lines = 3) } }
@Composable private fun QuietVerse(l: List<Word>) { val x = one(l[0].s, l[0].a); val on = Recite.key == "mine" && Recite.playing; val src = remember { MutableInteractionSource() }; val edge = LocalEdge.current; var seen by remember { mutableStateOf(false) }; val a by animateFloatAsState(if (seen) 1f else 0f, tween(200), label = "")
    Row(Modifier.fillMaxWidth().clickable(src, null, role = Role.Button) { Recite.play(x, "mine") }.clearAndSetSemantics { contentDescription = "من محفوظك، ${spanText(x)}. ${plainText(l)}. ${if (on) g("أوقفها", "أوقفيها") else g("اسمعها", "اسمعيها")}" }, Arrangement.spacedBy(14.dp), Alignment.CenterVertically) { Box(Modifier.press(src, .93f).size(46.dp).clip(CircleShape).background(Wash), Alignment.Center) { Icon(if (on) "pause" else "play", 19.dp, Settled, 2f) }
        Column(Modifier.weight(1f)) { Txt("من محفوظك", face(13f, 20f, FontWeight.SemiBold)); Balanced(l, 23f, 42f, Modifier.onGloballyPositioned { seen = it.positionInRoot().y + it.size.height <= edge }.graphicsLayer { alpha = a }, center = false) } } }
/** Seen on what was kept, with no network: said once, at the head of the page. */
@Composable private fun Offline() { if (App.offline) Row(Modifier.clip(CircleShape).background(SkyTint).padding(14.dp, 7.dp), Arrangement.spacedBy(9.dp), Alignment.CenterVertically) { Icon("bell-off", 17.dp); Txt("بلا اتصال. ترى آخر ما حُفظ على جهازك.", face(13f, 20f)) } }

@Composable fun StudentHome(q: Query, roll: Roll, unread: Int) { val me = App.me ?: return; val d = q.data; val p = query("/student/progress").data; val now = App.tick; val c = LocalContext.current; val w = work(); var chosen by remember { mutableStateOf("") }; var sheet by remember { mutableStateOf("") }; var owing by remember { mutableStateOf<J?>(null) }; val begin = rememberStart(me, d); Today.turn
    // What a sheet speaks of is held while it is open: a meeting that opens meanwhile, or passes, never puts another in its place under his finger.
    var moving by remember { mutableStateOf<Pair<J, Long>?>(null) }; var reading by remember { mutableStateOf<J?>(null) }
    val l = d?.get("halaqat")?.list?.map { renewed(it, now) }?.sortedBy { if (it["liveAt"].yes) 0 else if (it["next"].yes) it["next"].n else Long.MAX_VALUE } ?: emptyList(); val calls = l.filter { x -> x["liveAt"].yes || (x["next"].yes && x["next"].n - now < 45 * MIN && x["excused"].list.none { it.n == x["next"].n }) }.joinToString { it["id"].s }; LaunchedEffect(calls) { if (calls.isNotEmpty()) chosen = "" } // a meeting that opens is seen, whichever of his sheikhs he was looking at
    val h = l.firstOrNull { it["id"].s == chosen } ?: l.firstOrNull(); val at = h?.get("next")?.n ?: 0L; val id = h?.get("id")?.s ?: ""; val main = d?.get("halaqat")?.list?.filter { it["kind"].s != "tafsir" }?.firstNotNullOfOrNull { it["portion"].span }
    /** To a screen that takes the wird by itself: when what he sees is another passage of his, it is told which. */
    fun carry(x: Span, to: String) { if (x != main) Nav.span = x; Nav.go(to) }
    fun tick(k: String, on: Boolean) = w.run("", { q.load() }) { Api.post("/student/ticks", obj("key" to k, "on" to on)) }
    fun back() = w.run("سُحب اعتذارك، وننتظرك.", { q.load() }) { Api.post("/student/halaqat/$id/excuse", obj("at" to at, "undo" to true)) }
    LaunchedEffect(d) { if (d != null) Shelf.keep(c, d["halaqat"].list.flatMap { listOfNotNull(it["portion"].span, it["review"].span) }) }
    val steps = if (d == null) emptyList() else stepsOf(d, p); val soon = l.mapNotNull { it["next"].n.takeIf { n -> n > now } }.minOrNull(); val untried = begin.over && soon != null && soon - now < DAY && !Readiness.fine(now)
    val ready = Step("ready", "هاتفك", "الشبكة والمايك والسمّاعة", "phones", false, 1); val whole = if (untried) listOf(ready) + steps else steps; val first = begin.list.firstOrNull { !it.done }; val it_ = if (d == null) null else studentNow(l, h, whole, first, now)
    fun go(s: Step) { if (s.key == "ready") Nav.go("/app/ready") else { Nav.step = s.key; Nav.go("/app/session") } }
    fun walk(x: First) { if (x.icon == "bell") begin.ring() else Nav.go(x.h) }
    val bad = if (d == null) q.error else null; val sky = it_?.say ?: bad?.let { SkySay("تعذّر الاتصال", listOf(say(it)), about = "") }
    val act = if (it_ != null) SkyAct(it_.btn, it_.icon, it_.key == "live") { when (it_.key) { "live", "door" -> Nav.go("/app/live/$id"); "owed" -> { owing = h }; "back" -> back(); "first" -> first?.let { walk(it) }; "step" -> whole.firstOrNull { !it.done }?.let { go(it) }; else -> Nav.go("/app/mushaf") } } else if (bad != null) SkyAct(g("أعد المحاولة", "أعيدي المحاولة"), "refresh", act = q.load) else null
    val sorry = it_?.key == "owed" || it_?.key == "back"; val book = at > 0 && it_ != null && it_.key != "live" && !sorry; val verb = g("انقله أو اعتذر", "انقليه أو اعتذري")
    val news = if (d == null) emptyList() else newsOf(l, now); val last = d?.get("last")?.orNull?.takeIf { now - it["at"].n < 7 * DAY && (it["note"].yes || it["rating"].yes) }; val verse = rememberVerse(query(if (h != null && news.isEmpty() && last == null && !Ease.on) "/student/turns" else null).data)
    val khatma = Khatmas.now; val tasks = l.flatMap { it["tasks"].list }; val move: () -> Unit = { if (h != null) moving = h to at }
    Home(roll, q.load, me, unread, sky, act, if (book) move else if (it_?.key == "owed") ({ owing = h }) else null, if (book) verb else g("احجز بديلًا", "احجزي بديلًا"), if (book) SkyLink(verb, "swap", move) else if (it_?.key == "owed") SkyLink("سأحضر", "check") { back() } else null, if (l.size > 1) ({ sheet = "which" }) else null, end = {
        if (d != null || bad != null) { Section { if (Ease.on && h != null) Line("كلّ الأدوات", "كلّ ما في المقرأة، مرتّبًا", "list", true, act = { Nav.go("/app/more") }) else Shortcuts(if (d != null && h == null) g("ابدأ من الآن", "ابدئي من الآن") else "اختصاراتك", d != null && h == null) }
            if (d != null && h == null) Section { QuietWord("المقرأة", "لقاؤك الأوّل تعارفٌ وقراءةٌ يسيرة.", false, null) } else if (news.isNotEmpty()) Section { QuietNews(news.joinToString("\n")) { Nav.go("/app/times") } } else if (last != null) { val by = l.firstOrNull { it["kind"].s == last["kind"].s } ?: h; Section { QuietWord(by?.get("supervisor")?.s?.ifEmpty { null } ?: g("شيخك", "معلّمتك"), wordOf(last), me.f) { sheet = "word" } } } else if (verse.isNotEmpty()) Section { QuietVerse(verse) }
            val owes = l.firstOrNull { it["owed"].i > 0 && !(it === h && sorry) }; val small = listOfNotNull(owes?.let { x -> Entry("calendar", count(x["owed"].i, g("لك لقاءٌ تعوّضه", "لكِ لقاءٌ تعوّضينه"), g("لك لقاءان تعوّضهما", "لكِ لقاءان تعوّضينهما"), g("لقاءات تعوّضها", "لقاءات تعوّضينها"), g("لقاءً تعوّضه", "لقاءً تعوّضينه"))) { owing = x } }, if (h == null && !begin.over) null else begin.entry, khatma?.let { k -> Entry("mushaf", if (k.done) g("ختمتَ القرآن", "ختمتِ القرآن") else "ختمتك: الجزء ${ar(juzOf(min(604, k.at)))}") { Nav.go("/app/khatma") } }, if (Pact.days > 0 && d != null) Entry("flag", "عهدك: ${ar(Pact.kept(d["week"].list))} من ${ar(Pact.days)}") { Nav.go("/app/path") } else null); if (small.isNotEmpty()) Section { Entries(small) } } }) {
        if (App.offline && d != null) Offline(); if (d == null) { if (bad == null) Wait() }
        else if (h == null) Section { Heading("خطواتك الأولى", "${ar(begin.list.count { it.done })} من ${ar(begin.list.size)}"); DayThread(begin.list.map { x -> Seat(x.t, x.icon, x.done, x.s) { walk(x) } }) }
        else if (Ease.on) { Section { WirdPart(h, { carry(it, "/app/recite") }) { reading = h } }; if (untried) Section { Line(g("جرّب هاتفك قبل اللقاء", "جرّبي هاتفك قبل اللقاء"), "الشبكة والمايك والسمّاعة", "phones", true, act = { Nav.go("/app/ready") }) }
            if (tasks.isNotEmpty()) Section { Heading(g("ما طلبه شيخك", "ما طلبته معلّمتك"), "${ar(tasks.count { it["done"].yes })} من ${ar(tasks.size)}"); Spacer(Modifier.height(6.dp)); tasks.forEach { t -> Check(t["title"].s, if (t["daily"].yes) "كلّ يوم" else "", t["done"].yes) { on -> tick("task:${t["id"].s}", on) } } } }
        else { if (whole.isNotEmpty()) Section { Heading("يومك", if (whole.all { it.done }) "تقبّل الله منك" else "نحو ${count(mins(whole), "دقيقة", "دقيقتين", "دقائق", "دقيقة")}"); DayThread(whole.map { s -> Seat(s.t, s.icon, s.done, s.sub, minutes(max(1, s.minutes))) { go(s) } }) }; Section { WirdPart(h, { carry(it, "/app/recite") }) { reading = h } } } }
    begin.sheet(); owing?.let { BookSheet(it, null, q.load) { owing = null } }; moving?.let { (x, t) -> BookSheet(x, t, q.load) { moving = null } }
    when (sheet) { "which" -> Sheet("لقاءاتك", g("المس أحدها ليظهر في صفحتك، ومعه وِرده", "المسي أحدها ليظهر في صفحتك، ومعه وِرده"), { sheet = "" }) { Rows(l) { x -> Line("${kind(x["kind"].s).label}، مع ${x["supervisor"].s}", if (x["liveAt"].yes) "مفتوحٌ الآن" else if (x["next"].yes) whenText(x["next"].n, now) else "يُحدَّد موعده قريبًا", kind(x["kind"].s).icon, x === h, act = { chosen = x["id"].s; sheet = "" }) { if (x === h) Icon("check", 19.dp, Green, 2.6f) } } }
        "word" -> d?.get("last")?.let { x -> Sheet(g("كلمة شيخك", "كلمة معلّمتك"), "${x["halaqa"].s}، ${day(x["at"].n, now)}", { sheet = "" }) { x["span"].span?.let { Row(verticalAlignment = Alignment.CenterVertically) { Txt(spanText(it), T.titleMedium, modifier = Modifier.weight(1f)); Rate(x["rating"].i) } }; if (x["note"].yes) Note(x["note"].s); Btn("تلاواتي", Look.Soft, "voice") { sheet = ""; Nav.go("/app/turns") } } } }
    reading?.let { r -> val x = r["portion"].span; if (x != null) Sheet(spanText(x), r["review"].span?.let { "ومراجعتك: ${spanText(it)}" } ?: "", { reading = null }) { Listen(x, voiceOf(r)); Passage(x, 30f); Btn("قرأتُه", Look.Go, "check") { tick("wird:${r["id"].s}", true); reading = null }
        Side { if (r["kind"].s != "tafsir") Chip(g("تدرّب على حفظه", "تدرّبي على حفظه"), icon = "phones") { reading = null; carry(x, "/app/practice") }; Chip("تحدّي الحفظ", icon = "tiles") { reading = null; Nav.span = x; Nav.go("/app/challenge") }; Chip("في المصحف", icon = "page") { reading = null; Nav.page = pageOf(x.from); Nav.go("/app/mushaf") }; TwinLink(x, true) }; if (Shelf.has(x)) Txt(g("صوته محفوظٌ على هاتفك، تسمعه بلا إنترنت", "صوته محفوظٌ على هاتفك، تسمعينه بلا إنترنت"), T.bodySmall) } } }
/** What changed in his meetings, and must be known: a leave, a meeting cancelled, a word sent with a move. */
private fun newsOf(l: List<J>, now: Long): List<String> = l.flatMap { h -> listOfNotNull(h["leave"].orNull?.let { "${if (it["all"].yes) "المقرأة في إجازة" else g("شيخك في إجازة", "معلّمتك في إجازة")} من ${day(it["from"].n, now)} إلى ${day(it["to"].n - 1, now)}" }, h["moved"].orNull?.takeIf { it["note"].yes }?.let { "نُقل لقاؤك: ${it["note"].s}" }) + h["off"].list.map { "أُلغي لقاء ${whenText(it["at"].n, now)}${if (it["note"].yes) ": ${it["note"].s}" else ""}" } }.distinct().take(3)
private fun wordOf(x: J) = x["note"].s.ifEmpty { join(listOf(x["span"].span?.let(::spanText) ?: "", "تقديرك «${RATING[x["rating"].i] ?: ""}»")) }

// ───── The sheikh ─────
/** Today as a line of hours: a stroke every five minutes, and each student a bead at his time. A long touch on the empty line leaves the rest of the day. */
@Composable private fun HoursLine(l: List<Meet>, next: Meet?, now: Long, here: Set<String>, hold: (() -> Unit)?, touch: (Meet) -> Unit) = BoxWithConstraints(Modifier.fillMaxWidth().padding(top = 10.dp)) { val start = midnight(now)
    fun hours(t: Long) = (t - start) / HOUR.toFloat()
    val from = floor(hours(l.first().at)).toInt(); val to = floor(hours(l.last().at)).toInt() + 1; val near = l.zipWithNext { a, b -> hours(b.at) - hours(a.at) }.filter { it > 0 }.minOrNull() ?: 1f; val room = maxWidth.value; val hour = max(min(240f, max(100f, 46 / near)), (room - 36) / (to - from)); val rolls = 36 + hour * (to - from) > room + 1; val rim = if (rolls) 38f else 18f; val wide = 2 * rim + hour * (to - from); val scroll = rememberScrollState(); val one = LocalDensity.current.density
    fun x(t: Float) = rim + hour * (t - from)
    val at = hours(now); LaunchedEffect(start) { if (rolls) scroll.scrollTo(((x(at) - room * .35f) * one).toInt().coerceAtLeast(0)) }; val lit = Lit; val dim = SkyTint2; val big = next?.key; val label = (hour * near).coerceIn(46f, 76f); val rest by rememberUpdatedState(hold)
    fun reach(m: Meet) = if (m.key == big) 27f else if (m.state == "next" || m.state == "late" || m.state == "live") 20f else 16f
    Box(Modifier.then(if (rolls) Modifier.horizontalScroll(scroll) else Modifier).width(wide.dp).height(104.dp).pointerInput(Unit) { detectTapGestures(onLongPress = { rest?.invoke() }) }) {
        Canvas(Modifier.fillMaxWidth().height(70.dp)) { for (i in 0..(to - from) * 12) { val t = from + i / 12f; val p = x(t); if (l.any { abs(x(hours(it.at)) - p) < reach(it) + 5 }) continue; val h = (if (i % 12 == 0) 10 else 5).dp.toPx(); val px = size.width - p.dp.toPx(); drawLine(if (t <= at) lit else dim, Offset(px, 44.dp.toPx() - h), Offset(px, 44.dp.toPx() + h), 2.4.dp.toPx(), StrokeCap.Round) } }
        for (i in from..to) Txt(ar(if (i % 12 == 0) 12 else i % 12), face(13f, 18f, FontWeight.SemiBold), align = TextAlign.Center, lines = 1, modifier = Modifier.offset(x = (x(i.toFloat()) - 20).dp).width(40.dp).clearAndSetSemantics { })
        l.reversed().forEach { m -> val twin = l.count { it.at == m.at && l.indexOf(it) < l.indexOf(m) }; val on = m.key == big; val name = callName(studentOf(m)); val past = m.state == "done"; val dead = m.state in setOf("away", "missed", "off", "sorry"); val src = remember(m.key) { MutableInteractionSource() }
            val say = join(listOf(studentOf(m), clock(m.at), if (m.h["id"].s in here && m.open) "عند الباب" else mapOf("live" to "جارٍ الآن", "late" to "حان وقته", "done" to "تمّ", "away" to g("غاب", "غابت"), "missed" to "لم يُعقد", "off" to "أُلغي", "sorry" to g("اعتذر", "اعتذرت"))[m.state] ?: ""))
            Column(Modifier.offset(x = (x(hours(m.at)) + twin * 10 - label / 2).dp, y = 16.dp).width(label.dp).press(src, .95f).clickable(src, null, role = Role.Button) { touch(m) }.clearAndSetSemantics { contentDescription = say }, Arrangement.spacedBy(3.dp), Alignment.CenterHorizontally) {
                Box(Modifier.requiredSize(56.dp), Alignment.Center) { Box(Modifier.requiredSize(if (on) 54.dp else if (past || dead) 32.dp else 40.dp).then(if (on) Modifier.soft(27.dp, Cast, .34f, 18.dp, 9.dp) else Modifier).clip(CircleShape).background(if (on) PurpleFill else SolidColor(if (past) Settled else if (dead) SkyTint else SkyTint2)).then(if (m.state == "late" && !on) Modifier.border(2.dp, Purple, CircleShape) else Modifier), Alignment.Center) { if (past) Icon("check", 17.dp, OnSettled, 3f) else Text(initial(studentOf(m)), Modifier.padding(bottom = if (on) 4.dp else 2.dp), if (on) Color.White else Purple.copy(alpha = if (dead) .5f else 1f), style = held(if (on) 22f else 16f, if (on) 33f else 24f, FontWeight.Bold, 1.1f)) } }
                OneLine(name, face(13f, 20f, if (on) FontWeight.Bold else FontWeight.Medium), Purple, label.dp) } }
    } }
/** What waits for a decision: one strip with its number, opened as cards. */
@Composable private fun DecisionStrip(n: Int, parts: String) { val src = remember { MutableInteractionSource() }; val tap = rememberTap(); val shape = RoundedCornerShape(30.dp)
    Row(Modifier.lift(4.dp).fillMaxWidth().press(src).soft(30.dp, Cast, .26f, 26.dp, 14.dp).clip(shape).drawWithCache { val base = Brush.linearGradient(listOf(Color(0xFF5B4DB1), Color(0xFF4A3E97)), Offset(size.width, 0f), Offset(0f, size.height * .4f)); val glow = Brush.radialGradient(listOf(Color(0xFF7C6FD2), Color(0x007C6FD2)), Offset(size.width, 0f), size.width * .6f); onDrawBehind { drawRect(base); drawRect(glow) } }
        .clickable(src, ripple(), role = Role.Button) { tap(); Nav.go("/app/deck") }.clearAndSetSemantics { contentDescription = "ما ينتظر قرارك: ${ar(n)}. $parts" }.heightIn(min = 92.dp).padding(22.dp, 8.dp, 18.dp, 8.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
        OneLine(ar(n), face(50f, 54f, FontWeight.SemiBold), Color.White, 90.dp); Column(Modifier.weight(1f)) { Txt("ما ينتظر قرارك", face(18f, 27f, FontWeight.Bold), Color.White); Txt(parts, face(14f, 21f), Color.White) }; Box(Modifier.size(40.dp).clip(CircleShape).background(Color.White.copy(alpha = .16f)), Alignment.Center) { Icon("next", 20.dp, Color.White, 2.4f) } } }
/** Three at most who need him now, each with the reason under the name. */
@Composable private fun NeedFaces(l: List<J>, f: Boolean) { fun open(h: J) = Nav.go("/app/students/${h["student"]["id"].s}")
    if (rememberBig() > 1.5f) Column { l.forEach { h -> Line(h["student"]["name"].s, needOf(h), ava = h["student"]["name"].s, f = f, act = { open(h) }) } }
    else Row(Modifier.fillMaxWidth().padding(top = 14.dp), if (l.size == 3) Arrangement.SpaceBetween else Arrangement.spacedBy(18.dp)) { l.forEach { h -> val src = remember { MutableInteractionSource() }; val name = h["student"]["name"].s; Column(Modifier.widthIn(max = 106.dp).then(if (l.size == 3) Modifier.weight(1f, false) else Modifier).press(src, .95f).clickable(src, null, role = Role.Button) { open(h) }.semantics(mergeDescendants = true) { }, horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.size(66.dp).clip(CircleShape).background(Brush.linearGradient(listOf(SkyTint, SkyTint2))), Alignment.Center) { Text(initial(name), Modifier.padding(bottom = 4.dp).clearAndSetSemantics { }, Purple, style = held(26f, 39f, FontWeight.Bold, 1.2f)) }; OneLine(callName(name), face(16f, 24f, FontWeight.SemiBold), Purple, if (l.size == 3) 96.dp else 106.dp, Modifier.padding(top = 9.dp)); Txt(needOf(h), face(13f, 19f), align = TextAlign.Center, lines = 2) } } } }

@Composable fun SheikhHome(q: Query, roll: Roll, unread: Int) { val me = App.me ?: return; val d = q.data; val now = App.tick; val wait = query("/supervisor/waiting", 20_000).data; val plans = query("/supervisor/plans").data; val asks = query("/supervisor/questions").data; var open by remember { mutableStateOf<Meet?>(null) }; var sheet by remember { mutableStateOf("") }; val w = work(); val begin = rememberStart(me, d)
    val here = wait?.get("next")?.list?.filter { it["here"].yes }?.map { it["halaqa"].s }?.toSet() ?: emptySet(); val pairs = d?.get("halaqat")?.list ?: emptyList(); val start = midnight(now); val today = if (d == null) emptyList() else agenda(pairs, start, start + DAY, now, d["met"].list, d["excuses"].list); val later = if (d == null) emptyList() else agenda(pairs, start + DAY, start + 15 * DAY, now, emptyList(), d["excuses"].list).filter { it.state == "next" }
    val it_ = if (d == null) null else sheikhNow(pairs.isNotEmpty(), today, later, here, d["hours"].i > 0, now); val x = it_?.x; val bad = if (d == null) q.error else null; val sky = it_?.say ?: bad?.let { SkySay("تعذّر الاتصال", listOf(say(it)), about = "") }
    val act = if (it_ != null) SkyAct(it_.btn, it_.icon, x?.state == "live" || (x != null && x.h["id"].s in here)) { when (it_.key) { "enter" -> x?.let { Nav.go("/app/live/${it.h["id"].s}") }; "plan" -> { open = x }; "calendar" -> Nav.go("/app/calendar"); "hours" -> Nav.go("/app/hours"); else -> Nav.go("/app/mushaf") } } else if (bad != null) SkyAct(g("أعد المحاولة", "أعيدي المحاولة"), "refresh", act = q.load) else null
    val left = today.count { it.open }; val rest = today.filter { it.state == "next" || it.state == "late" }; val canRest = rest.size > 1; val plan = g("خطّته", "خطّتها"); val ahead = if (it_?.key == "calendar") later.firstOrNull() else null
    Home(roll, q.load, me, unread, sky, act, (x ?: ahead)?.let { m -> { open = m } }, "تفاصيل اللقاء", if (x != null && it_?.key == "enter") SkyLink(plan, "list") { open = x } else null, top = if (d == null || pairs.isEmpty()) null else ({
        Section { if (App.offline) { Offline(); Spacer(Modifier.height(18.dp)) }; Heading("يومك", if (today.isEmpty()) "" else if (left > 0) "بقي ${meetings(left)}" else "تقبّل الله منك", "يومك كلّه") { sheet = "day" }
            if (today.isEmpty()) Txt("لا لقاءات اليوم", face(16f, 26f), modifier = Modifier.padding(top = 6.dp)) else if (rememberBig() > 1.5f) Agenda(today, ::studentOf, { m -> m.h["portion"].span?.let(::spanText) ?: "بلا وِرد" }, me.f) { open = it } else HoursLine(today, x, now, here, if (canRest) ({ sheet = "rest" }) else null) { open = it } } }), end = {
        if (d != null || bad != null) { Section { Shortcuts("اختصاراتك") { k -> if (k == "questions") d?.get("asks")?.i ?: 0 else 0 } }; if (d != null) { val msgs = sheikhMsgs(d).size; val soon = pairs.mapNotNull { it["next"].n.takeIf { n -> n > now } }.minOrNull()
            val small = listOfNotNull(if (begin.over && d["hours"].i == 0 && pairs.isNotEmpty()) Entry("clock", g("حدّد أوقاتك", "حدّدي أوقاتك")) { Nav.go("/app/hours") } else null, begin.entry, if (begin.over && soon != null && soon - now < DAY && !Readiness.fine(now)) Entry("phones", g("جرّب هاتفك", "جرّبي هاتفك")) { Nav.go("/app/ready") } else null, if (msgs > 0) Entry("send", count(msgs, "رسالةٌ جاهزة", "رسالتان جاهزتان", "رسائل جاهزة", "رسالةً جاهزة")) { Nav.go("/app/letters") } else null); if (small.isNotEmpty()) Section { Entries(small) } } } }) {
        if (d == null) { if (bad == null) Wait() } else { val ready = sheikhDecisions(d, plans, asks, now); fun n(k: String) = ready.count { it.key.startsWith(k) }
            if (App.offline && pairs.isEmpty()) Offline()
            if (ready.isNotEmpty()) Section { DecisionStrip(ready.size, partsText(listOf(n("pl") to WIRDS, n("qu") to ASKS, n("sw") to DATES, n("ra") to RATES, n("mi") to AWAY)) + if (ready.size <= 6) ". دقيقةٌ تكفي" else "") }
            val need = pairs.filter { !it["student"].no && needOf(it).isNotEmpty() }.sortedByDescending { (if (it["missed"].i > 0) 8 else 0) + (if (it["rating"].i == 1) 4 else 0) + if (it["openMarks"].i > 2) 2 else 0 }.distinctBy { it["student"]["id"].s }
            if (need.isNotEmpty()) Section { Heading(g("من يحتاجك", "من تحتاجك"), g("كلّهم", "كلّهنّ"), g("طلابك الذين يحتاجون عنايتك", "طالباتك اللاتي يحتجن عنايتك")) { Nav.text = "=need"; Nav.go("/app/students") }; NeedFaces(need.take(3), me.f) } } }
    begin.sheet(); open?.let { MeetSheet(it, q.load) { open = null } }
    if (sheet == "day" && d != null) Sheet("يومك", if (left > 0) "بقي ${meetings(left)}" else "انتهت كلّها، تقبّل الله منك", { sheet = "" }) { Agenda(today, ::studentOf, { m -> if (m.h["id"].s in here) g("ينتظر عند الباب", "تنتظر عند الباب") else if (m.state == "sorry" && m.reason.isNotEmpty()) m.reason else m.h["portion"].span?.let(::spanText) ?: "بلا وِرد" }, me.f) { sheet = ""; open = it }; if (canRest) Btn("تعذّر عليّ بقيّة اليوم", Look.Soft, "bell-off", small = true) { sheet = "rest" }; Btn("التقويم", Look.Soft, "calendar", small = true) { sheet = ""; Nav.go("/app/calendar") } }
    if (sheet == "rest" && d != null) { var why by remember { mutableStateOf("") }; Sheet(g("تعتذر عن بقيّة اليوم؟", "تعتذرين عن بقيّة اليوم؟"), g("يصل الخبر كلَّ من بقي، ولهم أن يحجزوا بديلًا", "يصل الخبر كلَّ من بقيت، ولهنّ أن يحجزن بديلًا"), { sheet = "" }) { Field(g("كلمةٌ لهم (إن شئت)", "كلمةٌ لهنّ (إن شئتِ)"), why, { why = it }, say = true); Btn(g("أخبرهم واعتذر", "أخبريهنّ واعتذري"), on = !w.busy) { w.run("اعتُذر عن بقيّة اليوم، ووصلهم الخبر.", { sheet = ""; q.load() }) { Api.post("/supervisor/leaves", obj("from" to minOf(rest.minOfOrNull { it.at } ?: now, now) - MIN, "to" to midnight(now) + DAY, "note" to why)) } } } } }

// ───── The manager ─────
/** Which of today's missed meetings were already looked at; forgotten tomorrow. */
private object Looked { var turn by mutableIntStateOf(0); private fun mark() = "d${amman(System.currentTimeMillis())}"
    fun all(): Set<String> = turn.let { Api.plain.getStringSet("looked", emptySet())!!.let { s -> if (mark() in s) s else emptySet() } }
    fun put(l: List<String>) { if (l.isNotEmpty()) { Api.plain.edit().putStringSet("looked", all() + l + mark()).apply(); turn++ } } }
/** The day as a ring: a stroke lit for what is done, taller for what runs now, and the number of meetings in its light. */
@Composable private fun BoxScope.DayRing(p: SkyPlan, n: String, word: String, done: Float, live: Float, three: List<Pair<Int, String>>, fresh: Boolean) { val night = Shade.night; val ink = if (night) Color.White else Color(0xFF4A3E97); val green = if (night) Color(0xFF97D77B) else Color(0xFF86CE68); val still = rememberStill(); val a = remember { Animatable(if (still || !fresh) 1f else 0f) }; LaunchedEffect(Unit) { a.animateTo(1f, tween(1100, easing = EASE)) }
    if (!p.bare) { Canvas(Modifier.fillMaxSize().graphicsLayer { }) { val o = Offset(size.width / 2, p.ringY.dp.toPx()); val r = p.ringR.dp.toPx(); for (i in 0 until 72) { val u = i / 72f; val t = -PI.toFloat() * (.5f + 2 * u); val on = u < done * a.value; val now = !on && u < (done + live) * a.value; val h = (if (on) 5.4f else if (now) 8f else 3f).dp.toPx(); val x = cos(t); val y = sin(t); drawLine(if (on || now) green else Color.White.copy(alpha = if (night) .26f else .55f), Offset(o.x + x * (r - h), o.y + y * (r - h)), Offset(o.x + x * (r + h), o.y + y * (r + h)), 2.6.dp.toPx(), StrokeCap.Round) } }
        Column(Modifier.align(Alignment.TopCenter).offset(y = (p.ringY - p.ringIn).dp).size((p.ringIn * 2).dp), Arrangement.Center, Alignment.CenterHorizontally) { val z = if (p.pad) 98f else if (p.small) 56f else 76f; OneLine(n, face(z, z * .98f, FontWeight.SemiBold), ink, (p.ringIn * 1.45f).dp); if (word.isNotEmpty()) OneLine(word, face(if (p.pad) 18f else if (p.small) 12.5f else 15f, if (p.pad) 26f else if (p.small) 17f else 22f, FontWeight.SemiBold), ink, (p.ringIn * 1.55f).dp) } }
    if (three.isNotEmpty()) Row(Modifier.align(Alignment.TopCenter).offset(y = p.three.dp).widthIn(max = 460.dp).fillMaxWidth().padding(horizontal = 26.dp)) { val tint = if (p.bare) Color.White else ink; val each = ((min(p.w, 460f) - 52) / 3 - 4).dp; three.forEach { (k, t) -> Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) { OneLine(ar(k), face(24f, 28f, FontWeight.Bold), tint, each); OneLine(t, face(13.5f, 18f, FontWeight.SemiBold), tint, each) } } } }
private val TITLES = setOf("شيخ", "شيخة", "الشيخ", "الشيخة", "معلّم", "معلّمة", "المعلّم", "المعلّمة", "الأستاذ", "الأستاذة", "الدكتور", "الدكتورة")
private val JOINTS = setOf("عبد", "أبو", "ابو", "أبي", "أم", "ام", "بن", "ابن", "بنت", "آل")
/** A name in a narrow seat, and never with dots: whole words are left out from its end until it [fits]. What is left is still a name, and still tells him from the [others], though it must then be written smaller. */
fun shortName(name: String, others: List<String>, fits: (String) -> Boolean): String { val w = name.trim().split(Regex("\\s+")); fun head(n: Int) = w.take(n).joinToString(" ")
    val least = min(w.size, max(callName(name).split(' ').size, if (w[0] in TITLES) 2 else 1)); var n = w.size; while (n > least && (!fits(head(n)) || w[n - 1] in JOINTS)) n--
    while (n < w.size && (w[n - 1] in JOINTS || others.any { it != name && (it == head(n) || it.startsWith(head(n) + " ")) })) n++
    return head(n) }
/** The day's board in small: a line for each sheikh, a bead for each meeting, and now across them. Those who run or are late come first. */
@Composable private fun MiniBoard(l: List<Meet>, now: Long, open: () -> Unit) { val rows = remember(l) { l.groupBy { it.h["supervisor"].s.ifEmpty { "بلا شيخ" } }.toList().sortedWith(compareBy<Pair<String, List<Meet>>>({ r -> if (r.second.any { it.state == "live" || it.state == "late" }) 0 else 1 }, { r -> r.second.first().at })) }; val src = remember { MutableInteractionSource() }; val start = midnight(now)
    fun hours(t: Long) = (t - start) / HOUR.toFloat()
    val lit = Lit; val dim = SkyTint2; val paper = SkyPaper; val tm = rememberTextMeasurer(); val style = face(14f, 20f, FontWeight.SemiBold); val px = with(LocalDensity.current) { 84.dp.toPx() }; val names = rows.map { it.first }
    BoxWithConstraints(Modifier.fillMaxWidth().padding(top = 12.dp).press(src).clickable(src, null, role = Role.Button, onClick = open).clearAndSetSemantics { contentDescription = "لوحة اليوم: " + rows.take(4).joinToString("، ") { (n, x) -> "$n ${meetings(x.size)}" } }) { val room = maxWidth - 92.dp; val w = room.value; val most = max(3, floor(w / 48).toInt()); val a = floor(hours(l.minOf { it.at })).toInt(); val b = floor(hours(l.maxOf { it.at })).toInt() + 1; val at = hours(now)
        val from = if (b - a <= most) a else min(max(a, floor(at).toInt() - 1), b - most); val to = min(b, from + most) // a long day shows the hours around now
        fun x(t: Float) = 12 + (w - 24) * (t - from) / (to - from)
        Column { Box(Modifier.padding(start = 92.dp).fillMaxWidth().height(24.dp)) { for (i in from..to) Txt(ar(if (i % 12 == 0) 12 else i % 12), face(13f, 18f, FontWeight.SemiBold), align = TextAlign.Center, lines = 1, modifier = Modifier.offset(x = (x(i.toFloat()) - 20).dp).width(40.dp)) }
            Box { if (at > from && at < to) Canvas(Modifier.matchParentSize()) { val q = size.width - (92 + x(at)).dp.toPx(); drawLine(lit, Offset(q, 0f), Offset(q, size.height), 2.dp.toPx(), StrokeCap.Round, PathEffect.dashPathEffect(floatArrayOf(.1f, 6.dp.toPx()))) }
                Column { rows.take(4).forEach { (name, mine) -> Row(Modifier.fillMaxWidth().height(46.dp), verticalAlignment = Alignment.CenterVertically) { Box(Modifier.width(92.dp)) { OneLine(remember(name, names, style, px, tm) { shortName(name, names) { tm.measure(it, style, softWrap = false, maxLines = 1).size.width <= px } }, style, Purple, 84.dp) }; Box(Modifier.weight(1f).fillMaxHeight()) {
                    Canvas(Modifier.fillMaxSize()) { drawLine(dim, Offset(8.dp.toPx(), size.height / 2), Offset(size.width - 8.dp.toPx(), size.height / 2), 2.4.dp.toPx(), StrokeCap.Round, PathEffect.dashPathEffect(floatArrayOf(.1f, 6.6.dp.toPx()))) }
                    mine.filter { hours(it.at) >= from && hours(it.at) <= to }.forEach { m -> val live = m.state == "live"; val past = m.state == "done" || m.state == "away"; Box(Modifier.offset(x = (x(hours(m.at)) - 18).dp, y = 5.dp).size(36.dp).clip(CircleShape).background(paper).padding(4.dp).clip(CircleShape).background(if (live) Settled else if (past) Wash else if (m.state == "missed") SkyTint else dim).then(if (m.state == "late") Modifier.border(2.dp, Purple, CircleShape) else Modifier), Alignment.Center) { if (live) Icon("voice", 15.dp, OnSettled, 2.4f) else if (m.state == "done") Icon("check", 13.dp, Settled, 3.4f) } } } } }
                } }
            if (rows.size > 4) Txt("وغيرهم ${ar(rows.size - 4)}", face(13f, 20f), modifier = Modifier.padding(top = 4.dp)) } } }

@Composable fun AdminHome(q: Query, roll: Roll, unread: Int) { val me = App.me ?: return; val d = q.data; val tick = App.tick; val reqs = query("/admin/requests").data; val wants = query("/admin/wants").data; var all by remember { mutableStateOf(false) }; val begin = rememberStart(me, d); val bad = if (d == null) q.error else null; val huge = rememberBig() > 1.5f
    val report = query("/admin/report?days=30").data; val pulse = remember(report) { report?.let { pulseOf(it, null).score } }
    // The figures are read at the hour they came: what is old is never told as if it were now.
    val born = App.bornAt(App.home); val old = d != null && (App.offline || tick - born > 5 * MIN); val waits = old && !App.offline && q.error == null // the new answer is on its way: the sky says nothing until it comes, or fails
    val stale = if (old && !waits) born else null; val now = if (old) born else tick; val start = midnight(now); val l = if (d == null) emptyList() else agenda(d["halaqat"].list, start, start + DAY, now, d["met"].list, d["excuses"].list); val on = l.filter { it.state != "off" && it.state != "sorry" }
    val it_ = if (d == null || waits) null else daySay(l, if (stale != null) tick else now, stale, Looked.all()); val next = if (d == null || on.isNotEmpty()) null else agenda(d["halaqat"].list, start + DAY, start + 15 * DAY, now, emptyList(), d["excuses"].list).filter { it.state == "next" }.let { x -> x.firstOrNull()?.let { f -> f.at to x.count { amman(it.at) == amman(f.at) } } }
    val n = if (on.isEmpty()) next?.second ?: 0 else on.size; val word = if (n == 0) "لا مواعيد قريبة" else (if (n == 1) "لقاءٌ" else if (n == 2) "لقاءان" else if (n % 100 in 3..10) "لقاءات" else "لقاءً") + " " + if (next == null) "اليوم" else day(next.first, now).let { if (it in DAYS) "يوم $it" else it }
    val done = on.count { it.state == "done" || it.state == "away" }; val live = on.count { it.state == "live" }; val over = on.isNotEmpty() && on.none { it.open }; val board = { Nav.go("/app/board") }
    val sky = if (it_ != null) SkySay(it_.t, if (huge && n > 0) listOf(if (n < 3) word else "${ar(n)} $word") else emptyList(), about = "${if (n < 3) word else "${ar(n)} $word"}. ${it_.three.joinToString("، ") { (k, t) -> "$t ${ar(k)}" }}") else bad?.let { SkySay("تعذّر الاتصال", listOf(say(it))) }
    val act = if (it_ != null) SkyAct(it_.btn, it_.icon) { Looked.put(it_.mark); when (it_.key) { "again" -> q.load(); "calendar" -> Nav.go("/app/calendar"); "one" -> Nav.go(it_.one?.let(::personOf) ?: "/app/board"); else -> board() } } else if (bad != null) SkyAct(g("أعد المحاولة", "أعيدي المحاولة"), "refresh", act = q.load) else null
    Home(roll, q.load, me, unread, sky, act, ring = { p -> if (it_ != null) DayRing(p, ar(n), word, if (over) 1f else done / max(1, on.size).toFloat(), if (over) 0f else live / max(1, on.size).toFloat(), it_.three, roll.fresh) }, end = {
        if (d != null) { val a = reqs?.get("requests")?.list?.size ?: 0; val b = d["unplaced"].list.size; val z = wants?.get("wants")?.list?.count { it["suggest"].orNull != null } ?: 0
            if (a + b + z > 0) Section { DecisionStrip(a + b + z, partsText(listOf(a to listOf("طلب", "طلبان", "طلبات", "طلبًا"), b to listOf("طالبٌ بلا شيخ", "طالبان بلا شيخ", "طلابٍ بلا شيخ", "طالبًا بلا شيخ"), z to listOf("طلب شيخٍ آخر", "طلبا شيخٍ آخر", "طلبات شيخٍ آخر", "طلبَ شيخٍ آخر")), "، و")) } }
        if (d != null) { val needs = needsOf(d, l, now); if (needs.isNotEmpty()) Section { Heading(g("انظر في هذه", "انظري في هذه"), if (needs.size <= 3) "" else if (all) "أقلّ" else "كلّها ${ar(needs.size)}") { all = !all }; Column(Modifier.padding(top = 6.dp)) { (if (all) needs else needs.take(3)).forEachIndexed { i, x -> if (i > 0) Sep(); NeedLine(x) } } } }
        if (d != null || bad != null) Section { Shortcuts("اختصاراتك") }; if (d != null) Section { Entries(listOfNotNull(begin.entry, Entry("send", "رسائل اليوم جاهزة") { Nav.go("/app/letters") })) }; if (d != null) { val many = d["counts"]["students"].i; if (many > 0 || pulse != null) Section { PulseLine(many, pulse) } } }) {
        if (d == null) { if (bad == null) Wait() } else Section { Heading("لوحة اليوم", "كلّها", act = board); if (on.isEmpty()) Txt("لا لقاءات اليوم", face(16f, 26f), modifier = Modifier.padding(top = 6.dp)) else if (huge) Agenda(on.filter { it.open }.ifEmpty { on }.take(4), ::studentOf, { it.h["supervisor"].s.ifEmpty { "بلا شيخ" } }, false) { Nav.go(personOf(it)) } else MiniBoard(on, now, board) } }
    begin.sheet() }
/** How the maqraa itself is, in one quiet line at the foot of his page: how many read in it, and its pulse. */
@Composable private fun PulseLine(n: Int, score: Int?) = Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(23.dp)).clickable(onClickLabel = "نبض المقرأة", role = Role.Button) { Nav.go("/app/report") }, Arrangement.spacedBy(14.dp), Alignment.CenterVertically) { Ring((score ?: 0) / 100f, 46.dp, 4.dp, Settled, SkyTint2) { Icon("chart", 19.dp, Purple, 1.9f) }
    Txt(join(listOf(if (n > 0) students(n) else "", if (score != null) (if (n > 0) "ونبض المقرأة " else "نبض المقرأة ") + "${ar(score)} من ${ar(100)}" else "")), face(16f, 26f), modifier = Modifier.weight(1f)); Icon("next", 17.dp, Purple, 2f) }
@Composable private fun NeedLine(x: Need) = Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).clickable(role = Role.Button) { if ("?" in x.h) Nav.text = "=" + x.h.substringAfter("?"); Nav.go(x.h) }.heightIn(min = 64.dp).padding(vertical = 6.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) { Box(Modifier.size(42.dp).clip(CircleShape).background(SkyTint), Alignment.Center) { Icon(x.i, 21.dp, Purple, 1.9f) }; Column(Modifier.weight(1f)) { Txt(x.t, face(16f, 24f, FontWeight.SemiBold)); Txt(x.s, face(13.5f, 20f)) }; Icon("next", 17.dp, Purple, 2f) }
