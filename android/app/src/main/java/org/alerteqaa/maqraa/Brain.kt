package org.alerteqaa.maqraa

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

// Everything here is plain thought: no screen, no network. The same rules, word for word, are in Brain.swift,
// and both must answer shared/cases.json alike.

// ───── Arabic as it is said, whatever way it was written ─────
private val NUM = mapOf("واحد" to 1, "واحده" to 1, "احدي" to 1, "احد" to 1, "اثنين" to 2, "اثنان" to 2, "اثنتين" to 2, "ثنتين" to 2, "اتنين" to 2, "ثلاث" to 3, "ثلاثه" to 3, "تلاته" to 3, "تلات" to 3, "اربع" to 4, "اربعه" to 4, "خمس" to 5, "خمسه" to 5, "ست" to 6, "سته" to 6, "سبع" to 7, "سبعه" to 7, "ثمان" to 8, "ثماني" to 8, "ثمانيه" to 8, "تمانيه" to 8, "تسع" to 9, "تسعه" to 9, "عشر" to 10, "عشره" to 10, "حداشر" to 11, "احدعشر" to 11, "اثناعشر" to 12, "اطنعش" to 12, "عشرين" to 20, "عشرون" to 20, "ثلاثين" to 30, "ثلاثون" to 30, "اربعين" to 40, "اربعون" to 40, "خمسين" to 50, "خمسون" to 50, "ستين" to 60, "ستون" to 60, "سبعين" to 70, "سبعون" to 70, "ثمانين" to 80, "ثمانون" to 80, "تسعين" to 90, "تسعون" to 90, "ميه" to 100, "مائه" to 100, "مئه" to 100, "مه" to 100).mapKeys { fold(it.key) }
private val ORD = mapOf("الاول" to 1, "الاولي" to 1, "الواحده" to 1, "الثاني" to 2, "الثانيه" to 2, "الثالث" to 3, "الثالثه" to 3, "الرابع" to 4, "الرابعه" to 4, "الخامس" to 5, "الخامسه" to 5, "السادس" to 6, "السادسه" to 6, "السابع" to 7, "السابعه" to 7, "الثامن" to 8, "الثامنه" to 8, "التاسع" to 9, "التاسعه" to 9, "العاشر" to 10, "العاشره" to 10, "العشرين" to 20, "العشرون" to 20, "الثلاثين" to 30, "الثلاثون" to 30).mapKeys { fold(it.key) }
/** Letters only: no vowels, one alef, one haa, Western digits, single spaces. */
fun fold(s: String): String { val b = StringBuilder(); val l = Quran.plain(s); for (i in l.indices) { val c = l[i]; val x = when { c in '٠'..'٩' -> '0' + (c - '٠'); c in '۰'..'۹' -> '0' + (c - '۰'); c == 'ة' -> 'ه'; c.isLetterOrDigit() -> c.lowercaseChar(); c == ':' && b.isNotEmpty() && b.last() in '0'..'9' && l.getOrNull(i + 1)?.isDigit() == true -> ':'; else -> ' ' }; if (x != ' ' || (b.isNotEmpty() && b.last() != ' ')) b.append(x) }; return b.toString().trim() }
private val FOLDS = java.util.concurrent.ConcurrentHashMap<String, String>()
private fun key(s: String) = FOLDS.getOrPut(s) { fold(s) }
private fun keys(vararg s: String) = s.map { fold(it) }.toSet()
/** The words of a sentence, numbers already read: «خمسة وعشرين» is 25, «الحادية عشرة» is 11. */
private fun tokens(s: String): List<String> {
    val w = fold(s).split(' ').filter { it.isNotEmpty() }; val out = ArrayList<String>(); var i = 0
    while (i < w.size) { val x = w[i]; val next = w.getOrNull(i + 1) ?: ""
        if (x == "الحاديه" || x == "الحادي") { out += "11"; i += if (next.startsWith("عشر")) 2 else 1; continue }
        val o = ORD[x]; if (o != null && next.startsWith("عشر") && o < 10) { out += (o + 10).toString(); i += 2; continue }
        if (o != null) { out += "#$o"; i++; continue } // an ordinal: the hour, or a juz, or only a word
        val n = NUM[x]
        if (n != null && n < 10) { if (next.startsWith("عشر") && next.length <= 4) { out += (n + 10).toString(); i += 2; continue }; val t = if (next.startsWith("و")) NUM[next.drop(1)] else null; if (t != null && t in 20..90) { out += (n + t).toString(); i += 2; continue } }
        out += n?.toString() ?: x; i++ }
    return out
}
/** One prefix off, never two: «اللقاء» is «لقاء», not «قاء». */
private fun bare(w: String): String { val x = if (w.length > 3) w.removePrefix("و") else w; return when { x.length > 5 && x.startsWith("بال") -> x.drop(3); x.length > 3 && (x.startsWith("لل") || x.startsWith("ال")) -> x.drop(2); x.length > 3 && (x[0] == 'ل' || x[0] == 'ب') -> x.drop(1); else -> x } }

// ───── «قل ما تريد»: what one sentence asks for ─────
/** [kind] is what to do; the rest is what the sentence said, and only that. [day] and [last]: days from today, -1 when unsaid. [minute] of the day, -1 when unsaid; [sure]: morning or evening was said. */
data class Wish(val kind: String, val who: String = "", val day: Int = -1, val last: Int = -1, val minute: Int = -1, val sure: Boolean = false, val span: Span? = null, val page: Int = 0, val text: String = "")
private val WEEK by lazy { DAYS.map { fold(it) } }
private val AM = keys("صباحًا", "الصبح", "فجرًا"); private val PM = keys("مساءً", "المساء", "ليلًا", "بالليل", "عصرًا", "ظهرًا")
/** Names that are also people's names, hours or days: taken for a surah only when «سورة» comes before them, or nothing else is meant. */
private val SHARED = keys("يوسف", "ابراهيم", "محمد", "مريم", "نوح", "هود", "يونس", "لقمان", "طه", "يس", "الجمعه", "العصر", "الفجر", "الليل", "الناس", "النور", "الفتح", "نصر", "النصر", "الشمس", "القمر", "الاحزاب")
private val FOLDED by lazy { SURAHS.map { fold(it) } }
private val AYA = keys("آية", "الآية", "آيات", "الآيات")
private class Read(val w: List<String>, role: String, people: List<Pair<String, String>>, today: Int, now: Int) {
    val used = BooleanArray(w.size); var who = ""; var day = -1; var last = -1; var minute = -1; var sure = false; var span: Span? = null; var page = 0
    fun has(vararg k: String) = k.any { q -> val x = key(q); w.any { it == x || bare(it) == x } }
    fun at(vararg k: String) = w.indexOfFirst { z -> k.any { q -> val x = key(q); z == x || bare(z) == x } }
    private fun num(i: Int) = w.getOrNull(i)?.removePrefix("#")?.toIntOrNull()
    init {
        // whose
        var best = 0; for ((id, name) in people) { val n = fold(name).split(' ').filter { it.length > 1 && it !in setOf("شيخ", "شيخه", "الشيخ", "الشيخه", "التجريبي", "التجريبيه") }; if (n.isEmpty()) continue
            for (i in w.indices) { if (w[i].removePrefix("ل") != n[0] && w[i] != n[0] && bare(w[i]) != n[0] && w[i].removePrefix("ب") != n[0]) continue; if (i > 0 && (w[i - 1] == "سوره" || w[i - 1] == "سورت")) continue; var k = 1; while (k < n.size && i + k < w.size && w[i + k] == n[k]) k++; val score = k * 2 + (if (k == n.size) 1 else 0); if (score > best) { best = score; who = id; used.fill(false); for (j in i until i + k) used[j] = true } } }
        // which day
        fun dayAt(i: Int): Pair<Int, Int>? { val x = w[i]; val y = w.getOrNull(i + 1) ?: ""; return when { used[i] -> null; x == "بعد" && y in setOf("غد", "غدا", "بكره", "بكرا") -> 2 to 2; x == "اليوم" || x == "الليله" || x == "النهارده" -> 0 to 1; x == "غدا" || x == "بكره" || x == "بكرا" || x == "غد" || x == "لغد" || x == "الغد" || x == "للغد" -> 1 to 1; else -> { val d = WEEK.indexOf(if (x.startsWith("لل")) "ال" + x.drop(2) else x.removePrefix("و").let { z -> if (z in WEEK) z else x }).let { if (it < 0 && i > 0 && w[i - 1] == "يوم") WEEK.indexOf("ال$x") else it }; if (d < 0 || (i > 0 && w[i - 1] == "سوره")) null else ((d - today + 7) % 7).let { (if (it == 0 && w.getOrNull(i + 1) in setOf("القادم", "المقبل", "الجاي")) 7 else it) to 1 } } } }
        val days = ArrayList<Int>(); var i = 0; while (i < w.size) { val d = dayAt(i); if (d != null) { days += d.first; for (j in i until i + d.second) used[j] = true; if (i > 0 && w[i - 1] == "يوم") used[i - 1] = true; i += d.second } else i++ }
        if (days.isNotEmpty()) { day = days[0]; if (days.size > 1) last = days.last().let { if (it < day) it + 7 else it } }
        // at what hour
        val h = at("الساعه", "ساعه").let { if (it >= 0 && w[it] != "ساعه") it else -1 }; val clock = w.indexOfFirst { Regex("\\d{1,2}:\\d{2}").matches(it) }; var j = -1
        if (clock >= 0) { val (a, b) = w[clock].split(':'); minute = a.toInt() * 60 + b.toInt(); used[clock] = true; j = clock } else if (h >= 0) num(h + 1)?.let { if (it in 1..23) { minute = it * 60; j = h + 1; used[h + 1] = true } }
        if (minute < 0) { val p = w.indexOfFirst { it in AM || it in PM }; if (p > 0 && !used[p - 1]) num(p - 1)?.let { if (it in 1..12) { minute = it * 60; j = p - 1; used[p - 1] = true } } }
        if (h >= 0) used[h] = true
        if (minute >= 0) { for (k in j + 1..min(j + 4, w.size - 1)) { if (used[k]) continue; when (w[k]) { "ونصف", "ونص", "نصف", "والنصف", "النصف" -> { minute += 30; used[k] = true }; "وربع", "والربع" -> { minute += 15; used[k] = true }; "وثلث", "والثلث" -> { minute += 20; used[k] = true }; "ربع", "ربعا" -> if (w[k - 1] == "الا") { minute -= 15; used[k] = true; used[k - 1] = true }; "ثلث", "ثلثا" -> if (w[k - 1] == "الا") { minute -= 20; used[k] = true; used[k - 1] = true } } }
            val am = has("صباحا", "الصبح", "فجرا"); val pm = has("مساء", "المساء", "ليلا", "بالليل", "عصرا", "المغرب", "العشاء", "ظهرا"); sure = am || pm || minute >= 780; if (pm && minute < 720) minute += 720; if (am && minute >= 720) minute -= 720; if (!sure && minute < 720) minute += 720; w.forEachIndexed { k, x -> if (x in AM || x in PM) used[k] = true } }
        // «بعد ساعة»
        if (minute < 0) { val a = at("بعد"); if (a >= 0 && day < 0) { val x = w.getOrNull(a + 1) ?: ""; val y = w.getOrNull(a + 2) ?: ""; val m = when { x == "ساعه" -> 60; x == "ساعتين" -> 120; num(a + 1) != null && y.startsWith("ساع") -> num(a + 1)!! * 60; num(a + 1) != null && y.startsWith("دقي") -> num(a + 1)!!; else -> 0 }; if (m > 0 && now + m < 1440) { minute = now + m; day = 0; sure = true; for (k in a..min(a + 2, w.size - 1)) used[k] = true } } }
        // which place in the mushaf
        val asked = at("سوره"); val opens = has("افتح", "افتحي", "شغل", "شغلي", "اسمع", "اسمعني", "سمعني", "اقرا", "اقراي", "وري", "ورني", "ورد", "ورده", "وردها", "احفظ", "اختبرني"); var s = -1; var len = 0; var from = -1
        for (k in w.indices) { if (used[k] && k != asked + 1) continue; for (n in FOLDED.indices) { val name = FOLDED[n].split(' '); val hit = name.indices.all { z -> w.getOrNull(k + z).let { x -> x == name[z] || x?.removePrefix("ب") == name[z] || (z == 0 && x == "و" + name[z]) } }; if (!hit || name.size < len) continue; val shy = FOLDED[n] in SHARED && !(asked >= 0 && asked == k - 1) && !(opens && who.isEmpty() && day < 0 && minute < 0); if (shy) continue; s = n + 1; len = name.size; from = k } }
        val juz = at("الجزء", "جزء"); val pg = at("الصفحه", "صفحه")
        val said = w.joinToString(" "); val known = if ("الكرسي" in said) one(2, 255) else if ("خواتيم البقره" in said || "اواخر البقره" in said) sp(2, 285, 2, 286) else null
        if (known != null) { span = known; page = pageOf(known.from) } else if (juz >= 0) { val y = w.getOrNull(juz + 1) ?: ""; val n = when (y) { "عم" -> 30; "تبارك" -> 29; else -> num(juz + 1) ?: 0 }; if (n in 1..30) { span = spanOfPages(JUZ_PAGE[n - 1], if (n == 30) 604 else JUZ_PAGE[n] - 1); page = JUZ_PAGE[n - 1]; used[juz] = true; used[juz + 1] = true } }
        else if (pg >= 0 && num(pg + 1) in 1..604) { page = num(pg + 1)!!; used[pg] = true; used[pg + 1] = true }
        else if (s > 0) { for (k in from until from + len) used[k] = true; if (asked >= 0) used[asked] = true; val n = (from + len until w.size).filter { !used[it] }.mapNotNull { k -> w[k].toIntOrNull()?.let { k to it } }.filter { it.second in 1..AYAT[s - 1] }.take(2); n.forEach { used[it.first] = true }; for (k in w.indices) if (w[k] in AYA) used[k] = true
            span = when (n.size) { 0 -> sp(s, 1, s, AYAT[s - 1]); 1 -> sp(s, n[0].second, s, if (has("من") && !has("ايه")) AYAT[s - 1] else n[0].second); else -> sp(s, min(n[0].second, n[1].second), s, max(n[0].second, n[1].second)) }; page = pageOf(span!!.from) }
    }
}
/** What was said after the word that begins a message: «أرسل لطلابي: …», «اسأل شيخي …». */
private fun after(raw: String, vararg k: String): String { val w = raw.trim().split(Regex("\\s+")); val l = k.map { key(it) }; val i = w.indexOfLast { x -> fold(x) in l }; return if (i < 0) "" else w.drop(i + 1).joinToString(" ").trim(' ', ':', '،', '.') }
fun wish(raw: String, role: String, people: List<Pair<String, String>>, today: Int, now: Int): Wish? {
    val w = tokens(raw); if (w.isEmpty()) return null; val r = Read(w, role, people, today, now)
fun a(vararg k: String) = r.has(*k)
        fun make(k: String, text: String = "") = Wish(k, r.who, r.day, r.last, r.minute, r.sure, r.span, r.page, text)
        
    val meet = a("لقاء", "لقائي", "لقاءي", "لقاءه", "لقاءات", "لقاءاتي", "موعد", "موعدي", "موعده", "مواعيدي", "حصه", "درس", "درسي"); val move = a("انقل", "انقلي", "اجل", "اجلي", "غير", "غيري", "قدم", "قدمي", "نقل", "تاجيل", "اخر"); val cancel = a("الغ", "الغي", "احذف", "الغاء")
    val sorry = a("اعتذر", "اعتذار", "معتذر", "اعتذري") || (a("لن", "لا", "ما", "مش") && a("استطيع", "احضر", "اقدر", "بقدر", "اتي", "احضور")) || a("تعذر"); val away = a("اجازه", "مسافر", "مسافره", "ساسافر", "اسافر", "سفر", "اغيب", "ساغيب", "غياب", "عطله")
    val listen = a("شغل", "شغلي", "اسمع", "اسمعني", "سمعني", "استمع"); val enter = a("ادخل", "ادخلي", "ابدا", "ابداي", "ابدئي", "افتح", "دخول") && (meet || r.who.isNotEmpty() || a("شيخي", "معلمتي")); val ask = a("متي", "كم", "اين", "ما", "ماذا", "ايش", "شو", "هل")
    val wird = a("ورد", "وردي", "ورده", "وردها", "اورادهم", "اوراد"); val send = a("ارسل", "ارسلي", "ابعث", "ابعثي", "اكتب", "بلغ", "اخبر", "اعلن")
    val common = when {
        a("ذكرني", "ذكريني", "نبهني") -> make("remind"); a("الوضع", "وضع") && a("ليلي", "الليل", "ليل") || a("الليلي") -> make("night"); a("حسابي", "الاعدادات", "كلمه") && a("حسابي", "الاعدادات", "المرور") -> make("me"); a("اشعارات", "الاشعارات", "اشعاراتي") -> make("notices"); else -> null }
    if (common != null) return common
    if (role == "student") return when {
        r.day >= 0 && r.last > r.day && (away || sorry) -> make("trip"); move && (meet || r.day >= 0) && !wird -> make("move"); sorry || cancel && meet -> make("excuse"); away -> make("trip")
        a("سمع", "سمعي", "سمعلي", "تسميع", "اسمع") && a("لي", "نفسي", "تسميع", "سمعلي") || a("تسميع") -> make("recite"); a("اسال", "سؤال", "اسالي") && !a("كم") -> make("ask", after(raw, "اسال", "شيخي", "معلمتي", "سؤال", "اسالي"))
        listen && (r.span != null || wird) -> make("listen"); a("ابدا", "ابداي", "ابدئي") && a("يومي", "اليوم", "جلسه", "التدريب", "تدريبي") && !meet -> make("session"); enter && !wird && r.span == null -> make("enter"); a("متي", "كم") && (meet || a("شيخي")) || ask && meet -> make("when")
        a("ختمه", "ختمتي", "الختمه") -> make("khatma"); a("قرات", "انهيت", "اتممت", "خلصت") && wird -> make("done"); a("راجع", "مراجعه", "مراجعتي", "اراجع") -> make("review"); a("كلماتي", "اخطايي", "اخطاءي", "اخطائي") -> make("words"); a("اختبرني", "اختبار", "اختبر") -> make("quiz"); a("احفظ", "حفظ", "تدرب", "درب") && r.page == 0 -> make("practice"); a("تقرير") -> make("report")
        wird -> make("wird"); r.page > 0 -> make("open"); a("المصحف", "مصحف") -> make("open"); a("مواعيدي", "جدولي") || meet -> make("when"); else -> null }
    if (role == "supervisor") return when {
        a("ارتاح", "بقيه", "باقي") && (sorry || cancel || a("اليوم")) && r.who.isEmpty() -> make("rest"); away && r.who.isEmpty() -> make("leave"); r.who.isNotEmpty() && a("مهمه", "واجب", "كلفه") -> make("task", people.firstOrNull { it.first == r.who }?.second?.let { n -> val last = fold(n).split(' ').last(); after(raw, last, "ل$last", "مهمه", "واجب") } ?: "")
        r.who.isNotEmpty() && (wird || (r.span != null && !listen && !a("افتح", "افتحي"))) && r.span != null -> make("portion"); a("زايد", "اضافي", "زياده", "تعويض") && r.who.isNotEmpty() -> make("extra"); move && r.who.isNotEmpty() -> make("move"); (cancel || sorry) && r.who.isNotEmpty() -> make("cancel"); send && (a("لطلابي", "طلابي", "طالباتي", "لطالباتي", "لهم", "للجميع", "الجميع") || r.who.isNotEmpty()) -> make("tell", after(raw, "لطلابي", "طلابي", "لطالباتي", "طالباتي", "لهم", "للجميع", *people.filter { it.first == r.who }.flatMap { p -> fold(p.second).split(' ').last().let { listOf(it, "ل$it") } }.toTypedArray()))
        enter && r.span == null -> make("enter"); (a("متي", "كم") || ask) && (meet || r.who.isNotEmpty()) -> make("when"); a("اعتمد", "اعتمدي", "انجز", "انجزي") || a("ينتظر", "ينتظرني", "القرارات", "قرارات") -> make("deck"); wird -> make("plans"); listen && r.span != null -> make("listen"); a("اوقاتي", "دوامي") -> make("hours"); a("اسيله", "الاسيله", "اسءله", "اسله", "الاسله", "سؤال") -> make("questions"); a("سجل", "السجل") -> make("log")
        r.who.isNotEmpty() -> make("person"); r.page > 0 || a("المصحف") -> make("open"); a("تقويم", "التقويم", "جدولي") || meet -> make("when"); else -> null }
    return when {
        a("اجازه", "عطله") && (r.day >= 0 || a("المقراه")) -> make("closure"); send -> make("tell", after(raw, "للجميع", "الجميع", "للطلاب", "الطلاب", "للمشايخ", "المشايخ", "لهم")).let { it.copy(who = if (a("المشايخ", "مشايخ", "للمشايخ", "شيوخ")) "supervisors" else if (a("الطلاب", "طلاب", "للطلاب")) "students" else "all") }
        a("اقبل", "اقبلي", "انجز", "اعتمد") || a("قرارات", "القرارات", "ينتظرني", "ينتظر") -> make("deck"); a("طلبات", "الطلبات") -> make("requests"); a("اضف", "اضيفي", "ضف", "سجل") && a("طالب", "طالبا", "طالبه", "طلاب", "شيخ", "شيخا") -> make("add", after(raw, "طالب", "طالبا", "طالبه", "اسمه", "اسمها", "شيخا", "شيخ")); a("تقارير") && a("الاهل", "اهالي", "اولياء", "الاولياء", "للاهل", "الشهر") -> make("reports"); a("تقرير", "احصاء", "نبض", "ارقام") || a("كيف") && a("المقراه") -> make("report"); a("غاب", "غياب", "الغايبين", "يغيب", "الغاءبين") -> make("report"); a("دعوات", "الدعوات", "يفعل", "يفعلوا") -> make("invites")
        r.who.isNotEmpty() -> make("person"); a("مواعيد", "المواعيد", "لقاءات", "تقويم", "التقويم") -> make("calendar"); a("تلقائي", "التلقائي") -> make("automation"); a("طالب", "الطلاب", "المشايخ", "الناس") -> make("people"); else -> null }
}
/** Of the times that are free, the nearest to what was asked. */
fun nearest(free: List<Long>, w: Wish, now: Long): Long? { if (w.day < 0 && w.minute < 0) return null; val m0 = midnight(now); val day = if (w.day >= 0) free.filter { it >= m0 + w.day * DAY && it < m0 + (w.day + 1) * DAY } else free; if (w.minute < 0) return day.firstOrNull(); val of = { t: Long -> Math.floorMod(t + AMMAN, DAY) / MIN }; val want = (w.minute - if (Zone.amman) 0 else ((Zone.here - AMMAN) / MIN).toInt()).toLong(); val alt = if (w.sure) want else (want + 720) % 1440; return day.minByOrNull { t -> min(abs(of(t) - want), abs(of(t) - alt) + 1) } }

// ───── «المُسمِّع»: following a reciter through hidden words ─────
private val OPENERS = keys("الم", "المص", "الر", "المر", "كهيعص", "طه", "طسم", "طس", "يس", "ص", "حم", "عسق", "ق", "ن")
object Follow {
    class W(val plain: String, val bone: String)
    /** [W.bone]: the consonants that stay whatever the spelling, so that «الصلوٰة» and «الصلاة» are one. */
    fun word(raw: String): W { val p = fold(raw).replace(" ", ""); return W(p, p.filter { it !in "اويءىأإآؤئ" }) }
    private fun gap(a: String, b: String): Float { if (a == b) return 1f; if (min(a.length, b.length) * 2 < max(a.length, b.length)) return 0f; var p = IntArray(b.length + 1) { it }; for (i in 1..a.length) { val q = IntArray(b.length + 1); q[0] = i; for (j in 1..b.length) q[j] = min(min(q[j - 1], p[j]) + 1, p[j - 1] + if (a[i - 1] == b[j - 1]) 0 else 1); p = q }; return 1f - p[b.length] / max(a.length, b.length).toFloat() }
    fun like(a: W, b: W): Float { if (a.plain == b.plain) return 1f; val s = gap(a.bone, b.bone); val short = min(a.bone.length, b.bone.length) <= 1; return max(if (short) s * .5f else s, gap(a.plain, b.plain)) }
    fun join(a: W, b: W) = W(a.plain + b.plain, a.bone + b.bone)
    /** 0 covered, 1 heard, 2 not made out, 3 opened for him. */
    class Track(texts: List<String>, private val first: Boolean = false, private val loose: Boolean = false) {
        val words = texts.map { word(it) }; private val pairs = List(words.size) { if (it > 0) join(words[it - 1], words[it]) else words[it] }; val free = texts.mapIndexed { i, t -> i < 3 && fold(t) in OPENERS && first }; val state = IntArray(texts.size); var done = 0; private var from = 0; private var was = 0
        val over get() = done >= words.size
        fun begin() { from = max(0, done - 8); was = done }
        private fun drop(j: Int) = if (free[j]) 0f else if (words[j].bone.length <= 1) .34f else .78f
        fun hear(text: String) {
            if (over) return; var said = fold(text); for (x in listOf("اعوذ بالله من الشيطان الرجيم", "بسم الله الرحمن الرحيم")) if (said.startsWith(x) && words.first().plain != "بسم") said = said.removePrefix(x).trim()
            val t = said.split(' ').filter { it.isNotEmpty() }.takeLast(90).map { word(it) }; if (t.isEmpty()) return; val two = List(t.size) { if (it > 0) join(t[it - 1], t[it]) else t[it] }; val any = loose && was == 0; if (any && t.size < 3) return; val n = if (any) words.size else min(words.size - from, t.size * 2 + 14); val free0 = was - from; val m = t.size; var lo = n
            val c = Array(m + 1) { FloatArray(n + 1) { 1e6f } }; val step = Array(m + 1) { IntArray(n + 1) }; c[0][0] = 0f; for (j in 1..n) { c[0][j] = if (j <= free0 || any) 0f else c[0][j - 1] + drop(from + j - 1); step[0][j] = 2 }
            for (i in 1..m) for (j in 0..n) { var b = c[i - 1][j] + .56f; var s = 1; if (j > 0) { val d = c[i][j - 1] + drop(from + j - 1); if (d < b) { b = d; s = 2 }; val w = words[from + j - 1]; val k = like(t[i - 1], w); if (k >= .55f && c[i - 1][j - 1] + 1 - k <= b) { b = c[i - 1][j - 1] + 1 - k; s = 3 }; if (i > 1) { val q = like(two[i - 1], w); if (q >= .72f && c[i - 2][j - 1] + 1 - q + .05f < b) { b = c[i - 2][j - 1] + 1 - q + .05f; s = 4 } }; if (j > 1) { val q = like(t[i - 1], pairs[from + j - 1]); if (q >= .72f && c[i - 1][j - 2] + 1 - q + .05f < b) { b = c[i - 1][j - 2] + 1 - q + .05f; s = 5 } } }; c[i][j] = b; step[i][j] = s }
            var end = 0; for (j in 0..n) if (c[m][j] < c[m][end] - 1e-4f) end = j; if (end <= free0) return; var i = m; var j = end; var hits = 0; val got = HashMap<Int, Int>()
            while (i > 0 || j > 0) when (step[i][j]) { 1 -> i--; 2 -> { j--; if (j >= free0) got[from + j] = 2 }; 3 -> { i--; j--; hits++; lo = min(lo, j); if (j >= free0) got[from + j] = 1 }; 4 -> { i -= 2; j--; hits++; lo = min(lo, j); if (j >= free0) got[from + j] = 1 }; 5 -> { i--; j -= 2; hits++; lo = min(lo, j); if (j >= free0) got[from + j] = 1; if (j + 1 >= free0) got[from + j + 1] = 1 }; else -> { i = 0; j = 0 } }
            if (hits * 5 < (end - (if (any) lo else free0)) * 2 || c[m][end] > m * .56f - .3f && end - free0 > 2) return // mostly noise: wait for more
            for ((k, v) in got) if (state[k] != 3) state[k] = if (v == 2 && (free[k] || words[k].bone.length <= 1)) 1 else v
            for (k in from + end until words.size) if (state[k] != 3) state[k] = 0; done = max(from + end, was)
        }
        /** «افتح عليّ»: the next word is shown, and remembered. */
        fun open() { if (!over) { state[done] = 3; done++; begin() } }
        fun unsure() = state.indices.filter { state[it] == 2 }; fun opened() = state.indices.filter { state[it] == 3 }
        val share: Float get() { val n = done; return if (n == 0) 0f else state.take(n).count { it == 1 } / n.toFloat() }
    }
}

// ───── The sheikh's word, written from what he marked ─────
object Say {
    private fun list(l: List<String>) = when (l.size) { 0 -> ""; 1 -> l[0]; else -> l.dropLast(1).joinToString("، ") + " و" + l.last() }
    private val OF = mapOf("k.madd" to "مقادير المدود", "k.ghunna" to "الغنّة", "k.idgham" to "الإدغام", "k.ikhfa" to "الإخفاء", "k.qalqala" to "القلقلة", "k.tafkhim" to "التفخيم والترقيق", "k.makhraj" to "مخارج الحروف", "j.haraka" to "ضبط الحركات", "j.harf" to "ضبط الحروف", "h.forget" to "ربط الآيات", "h.swap" to "ألفاظ الآيات", "h.drop" to "ما سقط من الكلمات", "h.waver" to "ما تردّدت فيه", "h.fath" to "المواضع التي فُتح عليك فيها", "h.twin" to "المتشابه", "w.waqf" to "الوقف والابتداء")
    /** Three ways to say it, the best first. [marks]: code to the verse it was on. */
    fun notes(name: String, f: Boolean, kind: String, span: Span?, rating: Int, j: Int, k: Int, t: Int, marks: List<Pair<String, Ref>>): List<String> {
fun g(m: String, w: String) = if (f) w else m
            val x = callName(name); val what = span?.let(::spanText) ?: g("وِردك", "وِردكِ"); val top = marks.groupingBy { it.first }.eachCount().toList().sortedByDescending { it.second }.mapNotNull { OF[it.first] }.distinct().take(2); val where = marks.map { it.second }.distinct().take(3)
        val place = if (where.isEmpty()) "" else if (where.size == 1) " في الآية ${ar(where[0].a)}" else " في الآيات ${list(where.sortedBy { it.code }.map { ar(it.a) })}"
        if (kind == "tafsir") return listOf("بارك الله ${g("فيك", "فيكِ")} يا $x، " + (if (rating >= 3) "فهمٌ حسنٌ ل$what. ${g("اكتب", "اكتبي")} فائدةً واحدةً ${g("تعمل", "تعملين")} بها حتى نلتقي." else "${g("أعد", "أعيدي")} قراءة $what مع فوائد الدرس قبل لقائنا."), "${g("أحسنت", "أحسنتِ")} يا $x. ${g("اقرأ", "اقرئي")} آيات الدرس القادم قبل الموعد.", "${g("راجع", "راجعي")} فوائد الدرس، و${g("اسأل", "اسألي")} عمّا أشكل ${g("عليك", "عليكِ")}.")
        val care = if (top.isNotEmpty()) "${g("انتبه", "انتبهي")} إلى ${list(top)}$place" else if (j > 0) "${g("راجع", "راجعي")} مواضع الخطأ نظرًا" else if (t > 2) "${g("كرّر", "كرّري")} مواضع التردّد متّصلةً بما بعدها" else ""
        val a = when (rating) { 4 -> "ما شاء الله يا $x، ${g("قرأت", "قرأتِ")} $what قراءةً متقنة. ${if (care.isEmpty()) g("ثبّتها في صلاتك.", "ثبّتيها في صلاتكِ.") else "$care، و${g("ثبّتها في صلاتك.", "ثبّتيها في صلاتكِ.")}"}"; 3 -> "${g("أحسنت", "أحسنتِ")} يا $x في $what. ${if (care.isEmpty()) g("كرّرها في صلاتك حتى تزداد ثباتًا.", "كرّريها في صلاتكِ حتى تزداد ثباتًا.") else "$care، ثم ${g("أعدها", "أعيديها")} مرّتين من ${g("حفظك.", "حفظكِ.")}"}"; 2 -> "جيّدٌ يا $x، و$what تحتاج مزيد تثبيت. ${if (care.isEmpty()) "" else "$care. "}${g("كرّرها نظرًا خمسًا، ثم من حفظك، قبل لقائنا.", "كرّريها نظرًا خمسًا، ثم من حفظكِ، قبل لقائنا.")}"; 1 -> "لا بأس يا $x، نعيد $what في اللقاء القادم. ${g("اقرأها نظرًا عشرًا، ثم آيةً آيةً من حفظك", "اقرئيها نظرًا عشرًا، ثم آيةً آيةً من حفظكِ")}${if (care.isEmpty()) "." else "، و$care."}"; else -> "بارك الله ${g("فيك", "فيكِ")} يا $x على $what. ${if (care.isEmpty()) "" else "$care."}" }.trim()
        val b = if (care.isEmpty()) g("سُررت بقراءتك اليوم، زادك الله ثباتًا.", "سُررت بقراءتكِ اليوم، زادكِ الله ثباتًا.") else "$care. ${g("اسمع", "اسمعي")} الآية بصوت قارئٍ متقن ثم ${g("أعدها", "أعيديها")} كما ${g("سمعت.", "سمعتِ.")}"
        val c = if (rating >= 3) g("زادك الله حرصًا يا $x، ولقاؤنا القادم مع ما يليها.", "زادكِ الله حرصًا يا $x، ولقاؤنا القادم مع ما يليها.") else g("راجعها كلّ يومٍ قليلًا يا $x، فالقليل الدائم يثبت.", "راجعيها كلّ يومٍ قليلًا يا $x، فالقليل الدائم يثبت."); return listOf(a, b, c).distinct()
    }
}

// ───── A reading of the whole mushaf, day by day: what is missed spreads over what is left ─────
class Khatma(val start: Long, val days: Int, val at: Int, val log: Map<Long, Int>, val minute: Int, val round: Int) {
    val done get() = at > 604; val read get() = at - 1; val left get() = 605 - at
    fun day(today: Long) = (today - start).toInt() + 1; fun daysLeft(today: Long) = max(1, days - (today - start).toInt())
    fun today(d: Long) = log[d] ?: 0
    /** Pages still to read today: an even share of what was left this morning. */
    fun due(d: Long): Int { val morning = left + today(d); val share = (morning + daysLeft(d) - 1) / daysLeft(d); return max(0, min(share, morning) - today(d)) }
    fun share(d: Long): Int { val morning = left + today(d); return (morning + daysLeft(d) - 1) / daysLeft(d) }
    /** Pages ahead of an even pace (below zero: behind it). */
    fun ahead(d: Long): Int = read - today(d) - (604L * min(days.toLong(), max(0L, d - start)) / days).toInt()
    fun to(page: Int, d: Long): Khatma { val p = page.coerceIn(1, 605); return Khatma(start, days, p, log + (d to max(0, today(d) + p - at)), minute, round) }
    fun text() = listOf(start, days, at, minute, round).joinToString(",") + ";" + log.toList().takeLast(200).joinToString(",") { "${it.first}:${it.second}" }
    companion object { fun of(t: String?): Khatma? = runCatching { val (a, b) = t!!.split(';', limit = 2); val n = a.split(',').map { it.toLong() }; Khatma(n[0], n[1].toInt(), n[2].toInt(), b.split(',').filter { it.isNotEmpty() }.associate { x -> x.split(':').let { it[0].toLong() to it[1].toInt() } }, n[3].toInt(), n[4].toInt()) }.getOrNull() }
}
fun amman(at: Long) = Math.floorDiv(at + AMMAN, DAY)

// ───── The half hour, shared out before it begins ─────
class Part_(val t: String, val sub: String, val minutes: Int, val icon: String)
/** What this meeting should hold, from what is known of him. The minutes add up to the meeting's own. */
fun planOf(kind: String, minutes: Int, portion: Span?, review: Span?, open: Int, first: Boolean): List<Part_> {
    if (first) return listOf(Part_("سلامٌ وتعارف", "ما يحفظ، وما يريد", max(3, minutes / 6), "heart"), Part_("اسمع قراءته", "الفاتحة ثم ما تختار", minutes - max(3, minutes / 6) - max(3, minutes / 6), "voice"), Part_("ضع هدفه ووِرده", "بقدر ما سمعت", max(3, minutes / 6), "flag"))
    val out = ArrayList<Part_>(); val end = max(2, minutes / 12); var left = minutes - end; if (open > 0 && kind != "tafsir") { val m = max(2, minutes / 12); out += Part_("كلماته السابقة", count(open, "كلمةٌ لم تثبت", "كلمتان لم تثبتا", "كلمات لم تثبت", "كلمةً لم تثبت"), m, "ear"); left -= m }
    if (review != null && kind == "hifz") { val m = max(3, left * 3 / 10); out += Part_("المراجعة", spanText(review), m, "swap"); left -= m }
    val quiz = if (kind == "hifz" && left >= 14) max(3, left / 6) else 0; out += Part_(if (kind == "tafsir") "الدرس" else "الوِرد", portion?.let(::spanText) ?: "تختارانه معًا", left - quiz, "mushaf"); if (quiz > 0) out += Part_("موضعان من حفظه", "اختبارٌ سريع", quiz, "spark"); out += Part_("التقدير والوِرد القادم", "جاهزٌ بلمسة", end, "check"); return out
}

// ───── What the numbers of the maqraa say, in sentences ─────
class Insight(val t: String, val sub: String, val icon: String, val href: String, val weight: Int)
class Pulse(val score: Int, val came: Int, val held: Int, val filled: Int, val seats: Int, val say: List<Insight>, val free: Map<Pair<Int, Int>, Int>)
/** [free]: minutes nobody has taken, by day and part of the day (0 morning, 1 noon, 2 evening). */
fun pulseOf(report: J, places: J?): Pulse { val s = report["sheikhs"].list
    fun sum(k: String) = s.sumOf { it[k].n }
    val meetings = sum("meetings"); val lost = sum("lost"); val came = if (meetings == 0L) 100 else pct(sum("came"), meetings); val held = if (meetings + lost == 0L) 100 else pct(meetings, meetings + lost); val open = sum("open"); val filled = if (open == 0L) 0 else min(100, pct(sum("booked"), open)); val late = s.filter { !it["late"].no }; val sharp = if (late.isEmpty()) 100 else max(0, 100 - late.sumOf { it["late"].i } * 6 / late.size)
    val seats = s.sumOf { x -> max(0, x["free"].i / 2) }; val say = ArrayList<Insight>(); val waiting = report["waiting"].i; if (waiting > 0) say += Insight(if (seats >= waiting) "تستطيع أن تقبل كلّ من ينتظر" else "المنتظرون أكثر من المقاعد", "${count(waiting, "طلبٌ ينتظر", "طلبان ينتظران", "طلبات تنتظر", "طلبًا ينتظر")}، والمقاعد الخالية ${ar(seats)}", "inbox", "/app/requests", 90)
    s.filter { it["lost"].i > 1 }.sortedByDescending { it["lost"].i }.take(2).forEach { say += Insight("${it["name"].s}: ${count(it["lost"].i, "لقاءٌ لم يُعقد", "لقاءان لم يُعقدا", "لقاءات لم تُعقد", "لقاءً لم يُعقد")}", if (it["gender"].s == "f") "بلا إلغاءٍ ولا اعتذار، فاسألها" else "بلا إلغاءٍ ولا اعتذار، فاسأله", "clock", "/app/people/${it["id"].s}", 80) }
    report["students"].list.filter { it["meetings"].i >= 3 && pct(it["came"].i, it["meetings"].i) < 60 }.sortedBy { pct(it["came"].i, it["meetings"].i) }.take(3).forEach { say += Insight("حضور ${it["student"].s} ${ar(pct(it["came"].i, it["meetings"].i))}٪", "مع ${it["supervisor"].s}، ${if (it["gender"].s == "f") "ولعلّ موعدها لا يناسبها" else "ولعلّ موعده لا يناسبه"}", "people", "/app/people/${it["student_id"].s}", 70) }
    val quiet = report["students"].list.filter { it["meetings"].i == 0 }; if (quiet.size > 1) say += Insight("${students(quiet.size)} بلا لقاءٍ في هذه المدّة", quiet.take(3).joinToString("، ") { it["student"].s }, "bell-off", "/app/people/${quiet[0]["student_id"].s}", 60)
    s.filter { it["open"].n > 0 && pct(it["booked"].n, it["open"].n) >= 85 }.take(1).forEach { say += Insight("وقت ${it["name"].s} يكاد يمتلئ", if (it["gender"].s == "f") "بقي عندها ${ar(it["free"].i)}، فوجّه الجدد إلى غيرها" else "بقي عنده ${ar(it["free"].i)}، فوجّه الجدد إلى غيره", "bolt", "/app/people/${it["id"].s}", 50) }; val w = report["weeks"].list.map { it["n"].i }; if (w.size > 2 && w[w.size - 2] > w[w.size - 3] && w[w.size - 3] > 0) say += Insight("الأسبوع الماضي أنشط ممّا قبله", "${meetings(w[w.size - 2])} بعد ${ar(w[w.size - 3])}", "chart", "/app/report", 20)
    val free = HashMap<Pair<Int, Int>, Int>(); places?.get("sheikhs")?.list?.forEach { x -> x["hours"].list.forEach { h -> for (p in 0..2) { val a = listOf(0, 720, 1020)[p]; val b = listOf(720, 1020, 1440)[p]; val m = min(b, h["b"].i) - max(a, h["a"].i); if (m > 0) (h["d"].i to p).let { free[it] = (free[it] ?: 0) + m } } } }; places?.get("halaqat")?.list?.forEach { h -> h["times"].times.forEach { t -> val p = if (t.m < 720) 0 else if (t.m < 1020) 1 else 2; (t.d to p).let { free[it] = (free[it] ?: 0) - h["duration"].i } } }
    return Pulse((came * 40 + held * 35 + sharp * 25) / 100, came, held, filled, seats, say.sortedByDescending { it.weight }, free.mapValues { max(0, it.value) }) }

// ───── Stations on the way ─────
/** [short]: its name in a narrow seat; [goal]: what is counted toward it, as in «٤ من ٧ أيّام». */
class Station(val t: String, val sub: String, val icon: String, val share: Float, val n: Int = 0, val of: Int = 1, val short: String = t, val goal: String = "") { val seat get() = if (share >= 1f || of < 2) short else "${ar(n)} من $goal" }
/** What he has reached and what comes next, from what his sheikh heard. */
fun stationsOf(turns: List<J>, days: List<Long>, run: Int, came: Int): List<Station> { val pages = HashSet<Int>(); val ayat = HashSet<Int>(); turns.forEach { t -> if (t["kind"].s != "tafsir") t["span"].span?.let { x -> pages += pagesOf(x); for (i in x.from.index..min(x.to.index, x.from.index + 700)) ayat += i } }
    val whole = (1..114).filter { s -> val a = Ref(s, 1).index; (a until a + AYAT[s - 1]).all { it in ayat } }; val fine = turns.count { it["rating"].i == 4 }; fun st(t: String, sub: String, icon: String, n: Int, of: Int, short: String, goal: String = short) = Station(t, sub, icon, min(1f, n / of.toFloat()), n, of, short, goal)
    return listOf(st("أوّل لقاء", "بدأت الطريق", "live", came, 1, "أوّل لقاء"), st("أوّل سورةٍ كاملة", whole.firstOrNull()?.let { "سورة ${SURAHS[it - 1]}" } ?: "تُسمِعها شيخك كلّها", "star", whole.size, 1, "أوّل سورة"), st("سبعة أيّامٍ متواصلة", "مع القرآن كلّ يوم", "flame", max(run, best(days)), 7, "٧ أيّام"), st("عشر صفحات", "سمعها شيخك", "page", pages.size, 10, "١٠ صفحات"), st("خمسة تقديرات «ممتاز»", "من شيخك", "heart", fine, 5, "٥ ممتازة"), st("جزءٌ كامل", "عشرون صفحة", "bookmark", pages.size, 20, "جزءٌ كامل", "٢٠ صفحة"), st("ثلاثون يومًا متواصلًا", "عادةٌ لا تنقطع", "flame", max(run, best(days)), 30, "٣٠ يومًا"), st("عشرون لقاءً", "صحبةٌ مباركة", "people", came, 20, "٢٠ لقاءً"), st("خمسة أجزاء", "مئة صفحة", "mushaf", pages.size, 100, "٥ أجزاء", "١٠٠ صفحة"), st("نصف القرآن", "ثلاثمئةٍ وصفحتان", "path", pages.size, 302, "نصفه", "٣٠٢ صفحة"), st("القرآن كلّه", "ستّمئةٍ وأربع صفحات", "ring", pages.size, 604, "كلّه", "٦٠٤ صفحات")) }
/** The longest unbroken run of days. */
fun best(days: List<Long>): Int { var top = 0; var n = 0; var last = -9L; for (d in days.distinct().sorted()) { n = if (d == last + 1) n + 1 else 1; last = d; top = max(top, n) }; return top }
