package org.alerteqaa.maqraa

import android.app.AlarmManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver

/** «الوضع الميسّر»: larger words, and a first page with only what the day needs. For the young, and for those whose eyes tire. */
object Ease { var on by mutableStateOf(false); fun choose(v: Boolean) { on = v; Api.plain.edit().putBoolean("ease", v).apply() } }

class Door(val h: String, val i: String, val t: String, val s: String)
/** Everything the app can do, once, under names that say what it is for. Whatever may be a shortcut ([toolsOf]) is here, and whatever is here may be one. */
fun doorsOf(me: Me, home: J?): List<Pair<String, List<Door>>> = when {
    me.student -> listOf(
        g("احفظ وراجع", "احفظي وراجعي") to listOfNotNull(if (Ear.able) Door("/app/recite", "mic", "المُسمِّع", "يستمع إلى قراءتك ويتابعك كلمةً كلمة") else null, Door("/app/voice", "voice", g("سجّل واسمع نفسك", "سجّلي واسمعي نفسك"), g("قارن تلاوتك بصوت القارئ", "قارني تلاوتك بصوت القارئ")), Door("/app/practice", "phones", "مدرّب الحفظ", "آيةً آية، بالتكرار والستر"), Door("/app/review", "swap", "مراجعة اليوم", "ما حان وقته من محفوظك"), Door("/app/words", "ear", "كلماتي", g("ما علّم عليه شيخك، حتى يثبت", "ما علّمت عليه معلّمتك، حتى يثبت")), Door("/app/train", "bolt", "تدريب اليوم", "كلماتك وما حان وقت مراجعته"), Door("/app/quiz", "star", g("اختبر نفسك", "اختبري نفسك"), "خمسة مواضع من محفوظك"), Door("/app/challenge", "tiles", "تحدّي الحفظ", g("رتّب الآية، وأكملها، وقل ما يليها", "رتّبي الآية، وأكمليها، وقولي ما يليها")), Door("/app/khatma", "day", "ختمة التلاوة", "تقسم المصحف على أيّامك")),
        g("تابع تقدّمك", "تابعي تقدّمك") to listOf(Door("/app/path", "path", "مسيرتي", "أيّامك وصفحاتك وحضورك"), Door("/app/mirror", "eye", "مرآة التلاوة", "ما يتكرّر من الملاحظات، وهل يقلّ"), Door("/app/season", "spark", "حصاد الشهر", "ما جمعته في ثلاثين يومًا"), Door("/app/month", "table", "تقرير الشهر", g("صفحةٌ ترسلها لأهلك", "صفحةٌ ترسلينها لأهلك"))),
        "المصحف واللقاء" to listOf(Door("/app/mushaf", "mushaf", "المصحف", g("اقرأ واستمع", "اقرئي واستمعي")), Door("/app/find", "search", g("ابحث في القرآن", "ابحثي في القرآن"), "بكلمةٍ من آية، بلا إنترنت"), Door("/app/ready", "phone", "هل هاتفي جاهز؟", "الشبكة والمايك والسمّاعة")),
        g("شيخك", "معلّمتك") to listOf(Door("/app/notebook", "bookmark", "دفتري وأسئلتي", g("اسأل شيخك، واكتب فوائدك", "اسألي معلّمتك، واكتبي فوائدك"))))
    me.sheikh -> listOf(
        "لقاءاتك" to listOf(Door("/app/hours", "clock", "أوقاتي وإجازاتي", "متى تستقبل، ومتى تغيب"), Door("/app/log", "table", "سجلّ اللقاءات", "ما مضى منها وما قُرئ فيها")),
        g("طلابك", "طالباتك") to listOfNotNull(Door("/app/questions", "talk", "الأسئلة", "ما كتبوه لك، وجوابك عنه"), Door("/app/letters", "send", "رسائل جاهزة", "كلمةٌ مكتوبة لمن غاب أو أتقن"), Door("/app/announce", "horn", g("رسالةٌ لهم", "رسالةٌ لهنّ"), g("تصل هواتفهم دفعةً واحدة", "تصل هواتفهنّ دفعةً واحدة")), Door("/app/lessons", "bookmark", "الفوائد", "ما تكتبه لهم ليرجعوا إليه"), if (home?.get("halaqat")?.list?.any { it["kind"].s == "ijazah" } == true) Door("/app/isnad", "star", "الختمات والإجازات", "ما أتمّوه عليك") else null),
        "لك" to listOf(Door("/app/season", "spark", "حصاد الشهر", "ما نفع الله به على يديك"), Door("/app/mushaf", "mushaf", "المصحف", g("اقرأ واستمع", "اقرئي واستمعي")), Door("/app/find", "search", g("ابحث في القرآن", "ابحثي في القرآن"), "بكلمةٍ من آية، بلا إنترنت"), Door("/app/challenge", "tiles", "تحدّي الحفظ", g("رتّب الآية، وأكملها، وقل ما يليها", "رتّبي الآية، وأكمليها، وقولي ما يليها")), Door("/app/ready", "phones", "هل هاتفي جاهز؟", "الشبكة والمايك والسمّاعة"), Door("/app/khatma", "day", "ختمة التلاوة", "تقسم المصحف على أيّامك")))
    else -> listOf(
        "كلّ يوم" to listOf(Door("/app/deck", "bolt", "ما ينتظر قرارك", "بطاقةً بطاقة، والمقترح جاهز"), Door("/app/letters", "send", "رسائل جاهزة", "تذكير اليوم، ومن يغيب، ومن يُشكر"), Door("/app/announce", "horn", "الرسائل", "إلى الطلاب أو المشايخ أو الجميع")),
        "المقرأة" to listOf(Door("/app/people", "people", "الناس", "الطلاب والمشايخ وحساباتهم"), Door("/app/board", "table", "لوحة اليوم", "كلّ شيخٍ وساعاته أمامك"), Door("/app/report", "chart", "نبض المقرأة", "الحضور والمقاعد وتقارير الشهر"), Door("/app/automation", "swap", "العمل التلقائي", "ما ترسله المقرأة وحدها، ومتى")),
        "المصحف" to listOf(Door("/app/mushaf", "mushaf", "المصحف", g("اقرأ واستمع", "اقرئي واستمعي")), Door("/app/find", "search", g("ابحث في القرآن", "ابحثي في القرآن"), "بكلمةٍ من آية، بلا إنترنت")))
}
@Composable fun MoreScreen(home: Query) { val me = App.me ?: return; val d = home.data; var find by remember { mutableStateOf("") }; var change by remember { mutableStateOf(false) }; val k = Quran.plain(find.trim()); val alone = me.student && d != null && d["halaqat"].list.isEmpty(); if (change) ToolsSheet(alone) { change = false }
    // «اطلب بكلامك» is the microphone of the search: the same sheet answers both
    PageOf(home.load, sky = Low(seat = search(find, if (me.student) g("أداةٌ أو آية، أو قلها بصوتك", "أداةٌ أو آية، أو قوليها بصوتك") else "أداةٌ أو اسمٌ أو آية", { Round("mic", g("اطلب بكلامك", "اطلبي بكلامك"), fill = Color.Transparent) { Nav.asked = true } }) { find = it })) {
        if (k.isNotEmpty()) { val l = doorsOf(me, d).flatMap { it.second }.filter { k in Quran.plain(it.t + " " + it.s) }; val who = if (me.student) emptyList() else d?.get("halaqat")?.list?.filter { !it["student"].no && k in Quran.plain(it["student"]["name"].s) }?.distinctBy { it["student"]["id"].s }?.take(6) ?: emptyList()
            one { Card { Rows(who) { h -> Line(h["student"]["name"].s, timesText(h["times"].times), ava = h["student"]["name"].s, act = { Nav.go((if (me.sheikh) "/app/students/" else "/app/people/") + h["student"]["id"].s) }) }; if (who.isNotEmpty() && l.isNotEmpty()) Sep(); Rows(l) { x -> Line(x.t, x.s, x.i, act = { Nav.go(x.h) }) { } }; if (who.isNotEmpty() || l.isNotEmpty()) Sep(); Line(g("ابحث عنها في القرآن", "ابحثي عنها في القرآن"), "«${find.trim()}»", "search", true, act = { Nav.text = find.trim(); Nav.go("/app/find") }) } }; return@PageOf }
        if (!(Ease.on && me.student) || alone) one { Line(g("غيّر اختصاراتك", "غيّري اختصاراتك"), "أربعٌ تبقى قريبةً منك في صفحتك الأولى", "grid", true, act = { change = true }) { } }
        doorsOf(me, d).forEach { (t, l) -> one { Head(t); Rows(l) { x -> val n = if (x.h == "/app/questions") d?.get("asks")?.i ?: 0 else 0; Line(x.t, x.s, x.i, act = { Nav.go(x.h) }) { if (n > 0) Pill(ar(n), Solid, Color.White) } } } }
        one { Head("التطبيق"); Line("إعدادات الإشعارات", "ما يصلك، ومتى", "bell", act = { Nav.go("/app/alerts") }) { }; Sep(); Line("حسابي", "المظهر وكلمة المرور وأجهزتك", "me", act = { Nav.go("/app/me") }) { } } } }
/** Turns each time the page comes back to the front: what was allowed in the phone's settings shows at once. */
@Composable private fun rememberReturn(): Int { val c = LocalContext.current; var n by remember { mutableIntStateOf(0) }; DisposableEffect(c) { val l = (c as? ComponentActivity)?.lifecycle; val o = LifecycleEventObserver { _, e -> if (e == Lifecycle.Event.ON_RESUME) n++ }; l?.addObserver(o); onDispose { l?.removeObserver(o) } }; return n }
fun exact(c: Context) = Build.VERSION.SDK_INT < 31 || c.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()
private fun unbound(c: Context) = c.getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(c.packageName)
private fun openSetting(c: Context, i: Intent) { runCatching { c.startActivity(i) }.onFailure { runCatching { c.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${c.packageName}"))) } } }

/** What reaches the phone, when, and whether anything on the phone stands in its way. */
@Composable fun AlertsScreen() { val me = App.me ?: return; val c = LocalContext.current; val turn = rememberReturn(); val bell = query("/push"); val w = work(); var lead by remember { mutableIntStateOf(Remind.lead) }; var on by remember(turn) { mutableStateOf(Notify.allowed(c)) }; val sharp = remember(turn) { exact(c) }; val free = remember(turn) { unbound(c) }
    LaunchedEffect(sharp) { if (!me.admin) Remind.arm(c) }
    val ring = asking(*(if (Build.VERSION.SDK_INT >= 33) arrayOf(android.Manifest.permission.POST_NOTIFICATIONS) else emptyArray())) { ok -> on = ok && Notify.allowed(c); if (on) Push.on() else openSetting(c, Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, c.packageName)) }
    PageOf(bell.load, sky = if (!on) Low("الإشعارات مغلقة", g("تجدها داخل المقرأة فقط، حتى تفعّلها", "تجدينها داخل المقرأة فقط، حتى تفعّليها"), seat = deed(g("فعّلها", "فعّليها"), "bell", act = ring)) else Low()) {
        if (!on) { one { Nothing_("s-note") }; return@PageOf }
        one { Card { Head(if (sharp && free) "كلّ شيءٍ جاهز" else "تعمل، ويمكن أن تكون أدقّ", if (Push.live) "تصلك فور حدوثها" else "يصلك الجديد خلال ربع ساعة، وتذكير اللقاء من هاتفك نفسه")
            if (!sharp && !me.admin) { Line("التذكير في دقيقته", "قد يؤخّره هاتفك قليلًا حتى تسمح", "clock") { InkLink(g("اسمح", "اسمحي")) { if (Build.VERSION.SDK_INT >= 31) openSetting(c, Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:${c.packageName}"))) } } }
            if (!free) { Sep(); Line("توفير البطارية", g("قد يوقف الإشعارات. اختر المقرأة، ثم «بلا قيود»", "قد يوقف الإشعارات. اختاري المقرأة، ثم «بلا قيود»"), "bolt") { InkLink(g("افتحه", "افتحيه")) { openSetting(c, Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)) } } }
            Btn(g("جرّبها الآن", "جرّبيها الآن"), Look.Soft, wide = false, small = true) { Notify.show("try", "الإشعارات تعمل", "هكذا يصلك تذكير لقائك.", "/app/notices", true) } } }
        if (!me.admin) one { Head(g("ذكّرني قبل لقائي بـ", "ذكّريني قبل لقائي بـ")); Spacer(Modifier.height(12.dp)); Seg(listOf(10 to "١٠ د", 15 to "١٥ د", 30 to "٣٠ د", 60 to "ساعة"), lead) { lead = it; Remind.lead = it; App.data[App.home]?.let { d -> Remind.plan(c, d, me.role) } }
            val t = if (me.student) "وِردك اليوم" else "المقرأة اليوم"; val b = if (me.student) "دقائق قليلة تحفظ ما حفظت." else "نظرةٌ سريعة تكفي."; val daily = remember { mutableIntStateOf(Daily.minute("day")) }; Spacer(Modifier.height(10.dp)); Toggle(g("وذكّرني كلّ يوم", "وذكّريني كلّ يوم"), if (daily.intValue >= 0) minutesClock(daily.intValue) else if (me.student) "بوِردك ومراجعتك" else "بما ينتظرك", daily.intValue >= 0) { v -> daily.intValue = if (v) 1200 else -1; Daily.set("day", if (v) 1200 else null, t, b, "/app") }; if (daily.intValue >= 0) TimeField(daily.intValue) { daily.intValue = it; Daily.set("day", it, t, b, "/app") } }
        one { Head("ما يصلك", g("وما أغلقته تجده في صفحة الإشعارات", "وما أغلقته تجدينه في صفحة الإشعارات")); val mute = bell.data?.get("mute")?.list?.map { it.s } ?: emptyList()
            listOfNotNull(Triple("halaqa", "اللقاءات ومواعيدها", "حين تُفتح، وما أُلغي أو نُقل"), if (me.student) Triple("wird", "الأوراد والمراجعة", "وِردك الجديد، وتقدير قراءتك") else null, Triple("talk", "الأسئلة والرسائل", "الجواب والفوائد ورسائل الإدارة"), if (me.admin) Triple("admin", "أمور الإدارة", "الطلبات، وما تأخّر، وموجز الصباح") else null).forEach { (k, t, s) -> Toggle(t, s, k !in mute, bell.data != null && !w.busy) { v -> w.run("", { bell.load() }) { Api.post("/push/mute", obj("kinds" to if (v) mute - k else mute + k)) } } }
            Txt("من العاشرة والنصف ليلًا إلى السادسة والنصف صباحًا لا يصلك إلا ما يخصّ لقاءً قريبًا.", face(14f, 21f)) } } }

/** The words his sheikh marked, each with what it needs. */
@Composable fun MarksCard(l: List<J>) { var held by remember { mutableStateOf<J?>(null) }
    if (l.isNotEmpty()) Card { Head(g("كلماتٌ تراجعها", "كلماتٌ تراجعينها"), "تُطوى الكلمة إذا قرأتها صحيحةً في ثلاثة أيام"); Side { l.forEach { m -> MarkTile(m) { held = m } } } }
    held?.let { m -> Sheet(markLabel(m["kind"].s), "من ملاحظات ${g("شيخك", "معلّمتك")} على تلاوتك", { held = null }) { MarkBody(m); Btn(g("تدرّب على كلماتك", "تدرّبي على كلماتك"), Look.Go, "ear") { held = null; Nav.go("/app/words") } } } }
