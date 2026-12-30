package org.alerteqaa.maqraa

import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.chrono.HijrahDate
import java.time.temporal.ChronoField
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.random.Random

// ───── What the server answers, read without a class for every screen ─────
class J(private val v: Any?) {
    operator fun get(k: String) = J((v as? JSONObject)?.opt(k))
    operator fun get(i: Int) = J((v as? JSONArray)?.opt(i))
    val no: Boolean get() = v == null || v == JSONObject.NULL
    val yes: Boolean get() = when (v) { is Boolean -> v; is Number -> v.toDouble() != 0.0; is String -> v.isNotEmpty(); null, JSONObject.NULL -> false; else -> true }
    val s: String get() = if (no) "" else v.toString()
    val n: Long get() = (v as? Number)?.toLong() ?: 0
    val i: Int get() = n.toInt()
    val f: Double get() = (v as? Number)?.toDouble() ?: 0.0
    val list: List<J> get() = (v as? JSONArray)?.let { a -> List(a.length()) { J(a.opt(it)) } } ?: emptyList()
    val orNull: J? get() = if (no) null else this
    override fun toString() = v?.toString() ?: ""
    /** The same, with one thing in it changed. */
    fun with(k: String, x: Any?): J { val o = v as? JSONObject ?: return this; return J(JSONObject().apply { o.keys().forEach { put(it, o.opt(it)) }; put(k, x ?: JSONObject.NULL) }) }
}
fun obj(vararg p: Pair<String, Any?>): JSONObject = JSONObject().apply { p.forEach { (k, x) -> if (x != null) put(k, when (x) { is Span -> x.json(); is Ref -> x.json(); is List<*> -> JSONArray().also { a -> x.forEach { e -> a.put(when (e) { is Span -> e.json(); is Time -> obj("d" to e.d, "m" to e.m); else -> e }) } }; else -> x }) } }

// ───── The mushaf's places ─────
data class Ref(val s: Int, val a: Int) { val code get() = s * 1000 + a; fun json(): JSONObject = obj("s" to s, "a" to a) }
data class Span(val from: Ref, val to: Ref) { fun json(): JSONObject = obj("from" to from, "to" to to) }
val J.ref get() = Ref(this["s"].i, this["a"].i)
val J.span: Span? get() = if (this["from"].no) null else Span(this["from"].ref, this["to"].ref)
fun one(s: Int, a: Int) = Span(Ref(s, a), Ref(s, a))
fun sp(s: Int, a: Int, t: Int, b: Int) = Span(Ref(s, a), Ref(t, b))

fun pageOf(r: Ref): Int { var lo = 0; var hi = 603; while (lo < hi) { val m = (lo + hi + 1) / 2; if (PAGE_START[m] <= r.code) lo = m else hi = m - 1 }; return lo + 1 }
fun juzOf(p: Int): Int = JUZ_PAGE.indexOfLast { it <= p } + 1
fun surahOf(p: Int): Int = SURAH_PAGE.indexOfLast { it <= p }
private val BEFORE = IntArray(115).also { for (i in 0 until 114) it[i + 1] = it[i] + AYAT[i] }
val Ref.index get() = BEFORE[s - 1] + a - 1
fun refAt(i: Int): Ref { var s = 1; while (s < 114 && BEFORE[s] <= i) s++; return Ref(s, i - BEFORE[s - 1] + 1) }
fun ayatIn(x: Span) = x.to.index - x.from.index + 1
fun pagesOf(x: Span): IntRange = pageOf(x.from)..pageOf(x.to)
fun spanOfPages(a: Int, b: Int): Span { val f = PAGE_START[a - 1]; val from = Ref(f / 1000, f % 1000); return if (b >= 604) Span(from, Ref(114, 6)) else PAGE_START[b].let { Span(from, refAt(Ref(it / 1000, it % 1000).index - 1)) } }
fun nextSpan(x: Span, back: Boolean = false): Span? {
    val size = max(1, ayatIn(x)); val end = x.to
    val from = when { end.a < AYAT[end.s - 1] -> Ref(end.s, end.a + 1); back -> if (x.from.s == 1) return null else Ref(x.from.s - 1, 1); end.s == 114 -> return null; else -> Ref(end.s + 1, 1) }
    val last = AYAT[from.s - 1]; var to = min(last, from.a + size - 1); if (last - to <= 3) to = last
    return Span(from, Ref(from.s, to))
}
/** Five places to be asked from, inside one passage. */
fun quizFrom(x: Span, n: Int): List<Span> {
    val all = (x.from.index until x.to.index).filter { refAt(it).let { r -> r.a < AYAT[r.s - 1] } }.shuffled(); val used = HashSet<Int>(); val out = ArrayList<Span>()
    for (i in all) { if (out.size >= n) break; if (i in used || i - 1 in used || i + 1 in used) continue; used += i; var e = i + 1; while (e < i + 4 && e + 1 <= x.to.index && refAt(e + 1).s == refAt(i).s) e++; out += Span(refAt(i), refAt(e)) }
    return out
}

// ───── The language of the maqraa ─────
class Kind(val key: String, val label: String, val meet: String, val sheikh: String, val sheikha: String, val about: String, val icon: String, val criteria: List<String>, val counts: Boolean, val recite: Boolean, val how: String, val review: Boolean)
val KINDS = listOf(
    Kind("hifz", "الحفظ والضبط", "لقاء حفظٍ وضبط", "شيخ الحفظ والضبط", "شيخة الحفظ والضبط", "تسميعٌ وتصحيح: وِردٌ جديد ومراجعةُ القديم، والأخطاء تُعدّ باللمس.", "mushaf", listOf("الضبط", "التجويد", "الطلاقة"), true, true, "كيف كانت قراءة", true),
    Kind("ijazah", "الإسناد", "لقاء إسناد", "شيخ الإسناد", "شيخة الإسناد", "ختمةٌ كاملة على شيخٍ مُسنِد، يُحسب ما عُرض منها حتى تُكتب الإجازة بسندها.", "star", listOf("الإتقان", "التجويد", "الأداء"), true, true, "كيف كان عرض", false),
    Kind("tafsir", "التفسير", "لقاء تفسير", "شيخ التفسير", "شيخة التفسير", "مدارسةٌ لمعاني الآيات مع شيخها، وفوائد تبقى في دفتر الطالب.", "talk", listOf("فهم المعاني", "الاستنباط"), false, false, "كيف كان فهم", false),
)
fun kind(k: String) = KINDS.firstOrNull { it.key == k } ?: KINDS[0]
fun kindsOf(s: String) = s.split(',').mapNotNull { k -> KINDS.firstOrNull { it.key == k } }
val RATING = mapOf(4 to "ممتاز", 3 to "جيّد جدًّا", 2 to "جيّد", 1 to "يُعيد")
val LEVEL = mapOf(3 to "أتقن", 2 to "قارب", 1 to "يعيد")
val QUIZ_GRADE = mapOf(2 to "أتمّه", 1 to "تعثّر", 0 to "لم يذكره")
val SOUND = mapOf(3 to "واضح", 2 to "يتقطّع", 1 to "لا يُسمع")
val CHEERS = listOf("أحسنت", "ما شاء الله", "بارك الله فيك", "أنصت معي")
val SIGNS = listOf("لا أسمع الصوت", "أعد من فضلك", "أستأذن دقائق", "عندي سؤال")
val DAYS = listOf("الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت")
val PARTS = listOf("any" to "أيّ وقت", "morning" to "صباحًا", "noon" to "ظهرًا وعصرًا", "evening" to "مساءً")
val LENGTHS = listOf(15, 20, 30, 45, 60)
fun audience(gender: String, child: Boolean) = if (gender == "m") (if (child) "فتيان" else "رجال") else if (child) "فتيات" else "نساء"

class Mark(val code: String, val group: String, val label: String, val about: String)
val MARKS = listOf(
    Mark("k.madd", "التجويد", "المدّ", "إطالة الصوت بحرف المدّ: حركتان في الطبيعيّ، ويزيد إن جاء بعده همزٌ أو سكون."),
    Mark("k.ghunna", "التجويد", "الغنّة", "صوتٌ يخرج من الخيشوم، يلازم النون والميم، ويبقى حركتين إذا شُدّدتا."),
    Mark("k.idgham", "التجويد", "الإدغام", "تدخل النون الساكنة أو التنوين في الحرف بعدها فيُنطق مشدّدًا. وحروفه مجموعةٌ في «يرملون»، بلا غنّةٍ في اللام والراء."),
    Mark("k.ikhfa", "التجويد", "الإخفاء", "تُنطق النون الساكنة أو التنوين بين الإظهار والإدغام، مع غنّةٍ بقدر حركتين، عند خمسة عشر حرفًا."),
    Mark("k.qalqala", "التجويد", "القلقلة", "نبرةٌ تُسمع في الحرف إذا سكن، ولا تُميله إلى حركة. وحروفها مجموعةٌ في «قطب جد»."),
    Mark("k.tafkhim", "التجويد", "التفخيم والترقيق", "التفخيم أن يمتلئ الفم بصدى الحرف، وحروفه الدائمة في «خصّ ضغط قظ». والترقيق ضدّه."),
    Mark("k.makhraj", "التجويد", "المخرج", "الموضع الذي يخرج منه الحرف. لتعرفه أدخل عليه همزةً وسكّنه، فحيث انقطع الصوت فهو مخرجه."),
    Mark("j.haraka", "لحنٌ جليّ", "تغيير حركة", "تغيير الحركة لحنٌ جليّ، وقد يغيّر المعنى. اقرأ الكلمة ببطءٍ حرفًا حرفًا كما ضُبطت."),
    Mark("j.harf", "لحنٌ جليّ", "تغيير حرف", "إبدال حرفٍ بحرفٍ لحنٌ جليّ. انطق الحرف وحده ساكنًا بعد همزة، ثم ضعه في كلمته."),
    Mark("h.forget", "الحفظ", "نسيان", "اقرأ الآية التي قبلها ثم هي، حتى يستدعي آخرُ الأولى أوّلَ الثانية."),
    Mark("h.swap", "الحفظ", "إبدال كلمة", "قارن الكلمة بالتي قلتها مكانها، واقرأ الآية نظرًا ثلاثًا وعينك على موضعها من السطر."),
    Mark("h.drop", "الحفظ", "إسقاط", "عُدّ كلمات الجملة وأنت تقرؤها نظرًا، ثم قلها من حفظك بعددها."),
    Mark("h.waver", "الحفظ", "تردّد", "التردّد أوّل النسيان: كرّر الآية عشرًا متّصلةً بما بعدها."),
    Mark("h.fath", "الحفظ", "فُتح عليه", "اكشف أوّل كلمةٍ بعد موضع وقوفك، وكرّر الوصل بينهما حتى لا تحتاج إلى من يفتح عليك."),
    Mark("h.twin", "الحفظ", "خلطها بمتشابه", "افتح الآية التي تشبهها، واعرف الكلمة التي تفترقان عندها، واربطها باسم سورتها."),
    Mark("w.waqf", "الوقف", "الوقف والابتداء", "تقف حيث يتمّ المعنى، وتبتدئ بما يستقيم به الكلام. وعلامات المصحف تدلّك."),
)
fun mark(code: String) = MARKS.firstOrNull { it.code == code }
fun markLabel(code: String) = mark(code)?.label ?: ""
fun suggest(k: Kind, levels: Map<String, Int>, j: Int, kh: Int, t: Int, touched: Boolean): Int = when {
    k.counts && (touched || levels.isNotEmpty()) -> (j * 2 + kh + t * .5).let { if (it == 0.0) 4 else if (it <= 2) 3 else if (it <= 5) 2 else 1 }
    levels.isEmpty() -> 0
    else -> levels.values.average().let { if (it >= 2.8) 4 else if (it >= 2.3) 3 else if (it >= 1.7) 2 else 1 }
}

// ───── Words and numbers ─────
fun ar(n: Any): String = (if (n is Double || n is Float) n.toString().replace('.', '٫') else n.toString()).map { if (it in '0'..'9') '٠' + (it - '0') else it }.joinToString("")
fun count(n: Int, one: String, two: String, few: String, many: String) = when { n == 1 -> one; n == 2 -> two; n % 100 in 3..10 -> "${ar(n)} $few"; else -> "${ar(n)} $many" }
fun spanText(x: Span): String {
    val a = SURAHS[x.from.s - 1]
    if (x.from.s == x.to.s) return if (x.from.a == 1 && x.to.a == AYAT[x.from.s - 1]) "سورة $a" else if (x.from.a == x.to.a) "$a، الآية ${ar(x.from.a)}" else "$a ${ar(x.from.a)}\u2060–\u2060${ar(x.to.a)}"
    return "$a ${ar(x.from.a)} – ${SURAHS[x.to.s - 1]} ${ar(x.to.a)}"
}
fun minutes(n: Int) = count(n, "دقيقة", "دقيقتان", "دقائق", "دقيقة")
fun meetings(n: Int) = if (n == 0) "لا لقاءات" else count(n, "لقاءٌ واحد", "لقاءان", "لقاءات", "لقاءً")
fun students(n: Int, f: Boolean = false) = if (n == 0) "لا أحد بعد" else if (f) count(n, "طالبةٌ واحدة", "طالبتان", "طالبات", "طالبةً") else count(n, "طالبٌ واحد", "طالبان", "طلاب", "طالبًا")
fun pagesText(n: Int) = count(n, "صفحةٌ واحدة", "صفحتان", "صفحات", "صفحة")
fun initial(name: String) = name.replace(Regex("[\u064B-\u0670\u065F]"), "").removePrefix("ال").trim().take(1)
fun callName(name: String): String { val w = name.trim().split(Regex("\\s+")); return if (w.size > 1 && w[0] in setOf("شيخ", "شيخة", "عبد", "أبو", "ابو", "أم", "ام", "نور", "سيف", "صلاح", "شمس", "ضياء", "عماد", "محيي", "تقي")) w[0] + " " + w[1] else w[0] }

// ───── Time: the student sees their own country's clock, the staff see Amman's, on which every meeting stands ─────
const val MIN = 60_000L; const val HOUR = 3_600_000L; const val DAY = 86_400_000L; const val AMMAN = 3 * HOUR
object Zone { var amman = false; val here get() = ZoneId.systemDefault().rules.getOffset(Instant.now()).totalSeconds * 1000L; val abroad get() = here != AMMAN; val offset get() = if (amman) AMMAN else here; val id: ZoneOffset get() = ZoneOffset.ofTotalSeconds((offset / 1000).toInt()) }
private fun dayIndex(at: Long, o: Long = Zone.offset) = Math.floorDiv(at + o, DAY)
fun weekDay(at: Long, o: Long = Zone.offset) = Math.floorMod(dayIndex(at, o) + 4, 7L).toInt()
fun date(at: Long) = Instant.ofEpochMilli(at).atOffset(Zone.id)
fun clock(at: Long) = minutesClock(Math.floorMod(at + Zone.offset, DAY).div(MIN).toInt())
fun minutesClock(m: Int): String { val h = m / 60; return "${ar(if (h % 12 == 0) 12 else h % 12)}:${ar("%02d".format(java.util.Locale.ROOT, m % 60))} ${if (m < 720) "صباحًا" else if (m < 780) "ظهرًا" else "مساءً"}" }
val MONTHS = listOf("كانون الثاني", "شباط", "آذار", "نيسان", "أيّار", "حزيران", "تمّوز", "آب", "أيلول", "تشرين الأوّل", "تشرين الثاني", "كانون الأوّل")
private val HIJRI = listOf("محرّم", "صفر", "ربيع الأوّل", "ربيع الآخر", "جمادى الأولى", "جمادى الآخرة", "رجب", "شعبان", "رمضان", "شوّال", "ذو القعدة", "ذو الحجّة")
fun dayMonth(at: Long) = date(at).let { "${ar(it.dayOfMonth)} ${MONTHS[it.monthValue - 1]}" }
fun fullDate(at: Long) = "${dayMonth(at)} ${ar(date(at).year)}"
fun monthYear(at: Long) = date(at).let { "${MONTHS[it.monthValue - 1]} ${ar(it.year)}" }
fun hijri(at: Long, year: Boolean = false) = HijrahDate.from(date(at).toLocalDate()).let { "${ar(it.get(ChronoField.DAY_OF_MONTH))} ${HIJRI[it.get(ChronoField.MONTH_OF_YEAR) - 1]}${if (year) " ${ar(it.get(ChronoField.YEAR))}" else ""}" }
fun day(at: Long, now: Long = System.currentTimeMillis()): String = when (val d = dayIndex(at) - dayIndex(now)) { 0L -> "اليوم"; 1L -> "غدًا"; -1L -> "أمس"; -2L -> "أوّل أمس"; in 2L..6L -> DAYS[weekDay(at)]; else -> dayMonth(at) }
/** The heading of a day gone by: when it is told by its date, by its name too. */
fun dayHead(at: Long, now: Long = System.currentTimeMillis()): String { val t = day(at, now); return if (t == dayMonth(at)) "${DAYS[weekDay(at)]} $t" else t }
fun whenText(at: Long, now: Long = System.currentTimeMillis()) = "${day(at, now)} ${clock(at)}"
fun until(at: Long, now: Long): String { val m = ((at - now) / MIN.toDouble()).roundToInt(); if (m <= 0) return "حان وقته"; if (m < 60) return "بعد " + count(m, "دقيقة", "دقيقتين", "دقائق", "دقيقة"); val h = (m / 60.0).roundToInt(); return if (h < 24) "بعد " + count(h, "ساعة", "ساعتين", "ساعات", "ساعة") else "" }
fun stopwatch(ms: Long): String { val s = max(0, ms / 1000); return ar(if (s >= 3600) "%d:%02d:%02d".format(java.util.Locale.ROOT, s / 3600, s % 3600 / 60, s % 60) else "%d:%02d".format(java.util.Locale.ROOT, s / 60, s % 60)) }
fun midnight(at: Long) = Math.floorDiv(at + AMMAN, DAY) * DAY - AMMAN

// ───── Meetings ─────
data class Time(val d: Int, val m: Int)
val J.times get() = list.map { Time(it["d"].i, it["m"].i) }
private fun shift(t: List<Time>, by: Int) = t.map { val w = Math.floorMod(it.d * 1440 + it.m + by, 10080); Time(w / 1440, w % 1440) }
private val gap get() = if (Zone.amman) 0 else ((Zone.here - AMMAN) / MIN).toInt()
fun toHere(t: List<Time>) = shift(t, gap)
fun toAmman(t: List<Time>) = shift(t, -gap)
fun timesText(t: List<Time>): String { if (t.isEmpty()) return "لم تُحدَّد مواعيده"; val l = t.sortedWith(compareBy({ it.d }, { it.m })); return l.map { it.m }.distinct().joinToString("، ") { m -> l.filter { it.m == m }.joinToString(" و") { DAYS[it.d] } + " " + minutesClock(m) } }

class Meet(val h: J, val at: Long, val was: Long?, val extra: Boolean, val state: String, val met: J?, val reason: String) { val key get() = h["id"].s + at; val open get() = state in setOf("live", "late", "next") }
private class Raw(val at: Long, val was: Long?, val extra: Boolean)
private fun meetingsIn(h: J, from: Long, to: Long): List<Raw> {
    val changes = h["changes"].list; val touched = changes.map { it["at"].n }.toSet(); val leaves = h["leaves"].list; val out = ArrayList<Raw>()
    fun off(at: Long) = leaves.any { at >= it["from"].n && at < it["to"].n }
    var d = midnight(from); val times = h["times"].times
    while (d < to) { val w = weekDay(d, AMMAN); for (t in times) { val at = d + t.m * MIN; if (t.d == w && at >= from && at < to && at !in touched && !off(at)) out += Raw(at, null, false) }; d += DAY }
    for (c in changes) if (!c["to"].no) { val t = c["to"].n; if (t >= from && t < to && !off(t)) out += Raw(t, if (t == c["at"].n) null else c["at"].n, t == c["at"].n) }
    return out.sortedBy { it.at }
}
fun meetingsCount(h: J, from: Long, to: Long, sorry: Set<Long> = emptySet()) = meetingsIn(h, from, to).count { it.at !in sorry }
fun agenda(pairs: List<J>, from: Long, to: Long, now: Long, met: List<J> = emptyList(), excuses: List<J> = emptyList()): List<Meet> {
    val out = ArrayList<Meet>()
    for (h in pairs) {
        val id = h["id"].s; val len = h["duration"].i * MIN; val live = h["liveAt"].n; val held = h["held"].n
        for (m in meetingsIn(h, max(from, h["since"].n - HOUR), to)) {
            fun near(x: Long) = x > m.at - 45 * MIN && x < m.at + len
            val done = met.firstOrNull { it["halaqa"].s == id && near(it["at"].n) }; val sorry = excuses.firstOrNull { it["halaqa"].s == id && it["at"].n == m.at }
            val state = when { live > 0 && near(live) -> "live"; done != null && !done["until"].no -> if (done["came"].yes) "done" else "away"; done == null && held > 0 && near(held) -> "done"; sorry != null -> "sorry"; m.at + len < now -> "missed"; now > m.at + 3 * MIN -> "late"; else -> "next" }
            out += Meet(h, m.at, m.was, m.extra, state, done, sorry?.get("reason")?.s ?: "")
        }
        for (c in h["changes"].list) if (c["to"].no && c["at"].n in from until to) out += Meet(h, c["at"].n, null, false, "off", null, c["note"].s)
    }
    return out.sortedBy { it.at }
}
/** When he meets next, as the server said it. If that has gone by since the page was kept, then as his times say: an app opened with no network never waits for yesterday's meeting. */
fun renewed(h: J, now: Long): J { val at = h["next"].n; if (at == 0L || h["liveAt"].yes || at + max(15, h["duration"].i) * MIN > now) return h
    return h.with("next", agenda(listOf(h), now, now + 15 * DAY, now).firstOrNull { it.state == "next" }?.at) }
fun upNext(l: List<Meet>) = l.firstOrNull { it.state == "live" } ?: l.firstOrNull { it.state == "late" } ?: l.firstOrNull { it.state == "next" }

/** What is free in a week, or on real dates: windows filled with meetings side by side around the taken ones. */
private fun pack(a: Int, b: Int, len: Int, busy: List<Pair<Int, Int>>): List<Int> { val out = ArrayList<Int>(); var at = a; for ((s, e) in busy.filter { it.second > a && it.first < b }.sortedBy { it.first } + (b to b)) { while (at + len <= s) { out += at; at += len }; at = max(at, ceil(e / 5.0).toInt() * 5) }; return out }
fun freeWeekly(hours: List<J>, taken: List<Triple<Int, Int, Int>>, len: Int) = hours.flatMap { w -> pack(w["a"].i, w["b"].i, len, taken.filter { it.first == w["d"].i }.map { it.second to it.second + it.third }).map { Time(w["d"].i, it) } }
fun freeOn(dayStart: Long, hours: List<J>, busy: List<Meet>, len: Int, from: Long, leaves: List<J>): List<Long> {
    val w = weekDay(dayStart, AMMAN); val taken = busy.filter { it.state !in setOf("off", "sorry") && it.at in dayStart until dayStart + DAY }.map { ((it.at - dayStart) / MIN).toInt().let { m -> m to m + it.h["duration"].i } }
    return hours.filter { it["d"].i == w }.flatMap { pack(it["a"].i, it["b"].i, len, taken) }.map { dayStart + it * MIN }.filter { at -> at >= from && leaves.none { at >= it["from"].n && at < it["to"].n } }.sorted()
}
fun pct(a: Number, b: Number) = if (b.toDouble() == 0.0) 0 else floor(a.toDouble() / b.toDouble() * 100).toInt()
