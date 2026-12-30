package org.alerteqaa.maqraa

import android.app.Application
import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Surface
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.unit.LayoutDirection
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/** Every main screen drawn with no device, from the answers a real local server gave (scripts/answers.mjs), into build/pictures. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], application = Application::class, qualifiers = "ar-w390dp-h844dp-xhdpi")
class CaptureTest {
    @get:Rule val rule = createComposeRule()
    private val out = File("build/pictures").apply { mkdirs() }
    /** The phone is in Amman, as its people are. */
    init { java.util.TimeZone.setDefault(java.util.TimeZone.getTimeZone("Asia/Amman")) }
    private fun answers(code: String) = JSONObject(javaClass.classLoader!!.getResource("answers/$code.json")!!.readText())

    /** The window as a phone gives it: without the test's own title over it, the sky under the clock, and the phone's three buttons, or its thin line, at the foot. */
    private fun phone(v: android.view.View) { generateSequence(v.context) { (it as? android.content.ContextWrapper)?.baseContext }.filterIsInstance<android.app.Activity>().firstOrNull()?.actionBar?.let { if (it.isShowing) it.hide() }
        val m = v.resources.displayMetrics; val short = m.heightPixels < 700 * m.density; val clock = ((if (short) 24 else 36) * m.density).toInt(); val foot = ((if (short) 48 else 24) * m.density).toInt()
        androidx.core.view.ViewCompat.dispatchApplyWindowInsets(v, androidx.core.view.WindowInsetsCompat.Builder().setInsets(androidx.core.view.WindowInsetsCompat.Type.statusBars(), androidx.core.graphics.Insets.of(0, clock, 0, 0)).setInsets(androidx.core.view.WindowInsetsCompat.Type.navigationBars(), androidx.core.graphics.Insets.of(0, 0, 0, foot)).build()) }
    /** [tick]: the hour it is on the phone; [hour]: the sky, 0 dawn, 1 day, 2 dusk; [roll]: how far the home is rolled, in pixels, once everything has come; [net]: without it no answer ever comes; [change]: the saved answers made to say what this picture needs; [mid]: what happens while the page is open; [extra]: what stands over the screen. */
    private fun shoot(code: String, screens: List<Pair<String, String>>, night: Boolean = false, tick: Long = System.currentTimeMillis(), hour: Int = 1, roll: Int = 0, net: Boolean = true, change: (JSONObject) -> Unit = { }, mid: () -> Unit = { }, extra: @androidx.compose.runtime.Composable () -> Unit = { }, look: (() -> Unit)? = null) {
        val all = answers(code).also(change); val missing = LinkedHashSet<String>(); App.tick = tick; Sky.only = hour; Challenge.show = -1
        Api.fake = { _, path, _ -> if (!net) throw ApiError(0, "offline"); all.optJSONObject(path)?.toString() ?: run { missing += path; throw ApiError(404, "not_found") } }
        val c = RuntimeEnvironment.getApplication(); runCatching { androidx.work.WorkManager.initialize(c, androidx.work.Configuration.Builder().build()) }; Api.start(c); Notify.start(c); Ear.pretend = true; Ear.check(c); Shade.mode = if (night) 2 else 0; Pact.choose(if (code == "333333") 5 else 0); Khatmas.save(if (code == "333333") Khatma(amman(System.currentTimeMillis()) - 9, 60, 88, (1..9L).associate { amman(System.currentTimeMillis()) - it to (it * 5 % 13).toInt() }, 1200, 1) else null)
        Quran.local = null // the pages come from the try-out site
        App.data.clear(); App.offline = false; App.become(J(all.getJSONObject("/me").getJSONObject("user"))); App.ready = true; Nav.link = ""; Nav.reset()
        var view: android.view.View? = null; rule.mainClock.autoAdvance = false // what moves by itself never rests: the clock is ours
        rule.setContent { view = LocalView.current; MaqraaTheme { CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) { Surface(Modifier.fillMaxSize(), color = Ground, contentColor = Purple) { Root(); extra() } } } }
        for ((name, href) in screens) {
            rule.runOnUiThread { Nav.asked = false; Nav.reset(); Nav.go(href); look?.invoke() }
            repeat(if (name == "mushaf" || name.startsWith("home") || name.startsWith("game")) 56 else 16) { i -> rule.runOnUiThread { phone(view!!); if (i == 36) mid(); if (i >= 36 && roll > 0) Sky.roll!!.s.let { s -> s.dispatchRawDelta(roll - s.value.toFloat()) } }; rest() } // under fifteen seconds: then the clock of the phone turns by itself
            if (roll > 0) Sky.roll!!.s.let { s -> assertTrue("$name has nothing to roll", s.maxValue > 400); assertTrue("$name did not roll: ${s.value} of ${s.maxValue}", s.value >= minOf(roll, s.maxValue) - 60) }
            val v = view!!.rootView; val b = Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888); rule.runOnUiThread { v.draw(Canvas(b)); over(b) }
            File(out, "$code-$name${if (night) "-night" else ""}.png").outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) }
            assertTrue("$name is blank", (0 until b.height step 9).map { b.getPixel(b.width / 2, it) }.toSet().size > 4)
        }
        println("$code asked for what was not saved: $missing")
    }
    /** A quarter of a second passes: for the clock, for the network, and for whoever waits on the main thread. */
    private fun rest() { rule.runOnUiThread { androidx.compose.runtime.snapshots.Snapshot.sendApplyNotifications() }; rule.mainClock.advanceTimeBy(250); Thread.sleep(45); org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idle() }
    /** A sheet lives in a window of its own: drawn over the page, as the eye sees it. */
    private fun over(b: Bitmap) { val d = org.robolectric.shadows.ShadowDialog.getLatestDialog() ?: return; if (!d.isShowing) return; val v = d.window!!.decorView; val c = Canvas(b); c.drawColor(0x66171239); v.draw(c) }
    @Test fun student() = shoot("333333", listOf("today" to "/app", "times" to "/app/times", "mushaf" to "/app/mushaf", "turns" to "/app/turns", "train" to "/app/train", "practice" to "/app/practice", "notices" to "/app/notices", "me" to "/app/me", "session" to "/app/session", "recite" to "/app/recite", "khatma" to "/app/khatma", "path" to "/app/path", "more" to "/app/more", "alerts" to "/app/alerts", "mirror" to "/app/mirror", "voice" to "/app/voice", "season" to "/app/season", "ready" to "/app/ready"))
    /** A verse looked for by some of its words, without its marks. */
    @Test fun find() { val c = RuntimeEnvironment.getApplication(); assertEquals(31, Finder.search(c, "فبأي آلاء ربكما تكذبان").size); Finder.search(c, "إبراهيم").let { assertEquals(69, it.size); assertEquals(58, it.count { x -> x.exact }) }; assertEquals(Ref(2, 255), Finder.search(c, "الله لا إله إلا هو الحي القيوم لا تأخذه").single().ref); assertEquals(89, Finder.search(c, "يا أيها الذين آمنوا").size); assertTrue(Finder.search(c, "الليل").size > 60); assertTrue(Finder.search(c, "والليل إذا يغشى").any { it.ref == Ref(92, 1) }); assertTrue(Finder.search(c, "شيئا").size > 60); for (x in listOf("يا موسى", "الرؤيا", "هنيئا مريئا", "داوود", "ها أنتم", "يسأل", "الصلاة", "السماوات", "الرحمن", "يسألونك", "العالمين", "التوراة")) assertTrue(x, Finder.search(c, x).isNotEmpty()); for (x in listOf("البقرة ٢٥٥", "البقرة آية ٢٥٥", "البقرة، الآية ٢٥٥", "2:255")) assertEquals(x, Ref(2, 255), Finder.place(x)[0].ref); assertEquals(293, Finder.place("الكهف")[0].page); assertEquals(300, Finder.place("صفحة 300")[0].page); assertEquals(518, Finder.place("سورة ق")[0].page); Finder.place("962790123456")
        shoot("333333", listOf("find" to "/app/find")) { Nav.text = "ألم يروا إلى الطير" } }
    @Config(sdk = [35], application = Application::class, qualifiers = "ar-w800dp-h1180dp-xhdpi") @Test fun tablet() = shoot("333333", listOf("tablet-today" to "/app", "tablet-path" to "/app/path"))
    /** Notices allowed on this phone: the settings themselves, not the door before them. */
    @Test fun alerts() { org.robolectric.Shadows.shadowOf(RuntimeEnvironment.getApplication()).grantPermissions(android.Manifest.permission.POST_NOTIFICATIONS); shoot("333333", listOf("alerts-on" to "/app/alerts")) }
    /** «الوضع الميسّر»: larger words, only what the day needs. */
    @Test fun ease() { shoot("333333", listOf("ease" to "/app", "ease-more" to "/app/more")) { Ease.on = true }; Ease.on = false }
    @Test fun night() = shoot("333333", listOf("today" to "/app", "mushaf" to "/app/mushaf", "khatma" to "/app/khatma"), true)
    /** The page alone on the whole screen, a word chosen, two notes beneath their words. */
    @Test fun full() { val c = RuntimeEnvironment.getApplication(); Api.fake = { _, _, _ -> "{}" }; Api.start(c); Quran.local = null; Shade.mode = 0; val p = kotlinx.coroutines.runBlocking { Quran.page(563) }; val w = p.rows.flatMap { it.words }.first { it.s == 67 && it.a == 19 && it.w == 4 }; val notes = listOf(J(obj("s" to 67, "a" to 17, "w" to 3, "kind" to "k.madd")), J(obj("s" to 67, "a" to 21, "w" to 2, "kind" to "h.forget"))); rule.mainClock.autoAdvance = false; val text = androidx.compose.runtime.mutableStateOf(false); Api.plain.edit().putBoolean("fulltext", false).commit()
        rule.setContent { MaqraaTheme { CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) { androidx.compose.runtime.key(text.value) { FullMushaf(563, sp(67, 19, 67, 25), notes, null, w, { }, { }) { } } } } }
        for (n in listOf("page", "passage")) { rule.runOnUiThread { Api.plain.edit().putBoolean("fulltext", n == "passage").commit(); text.value = n == "passage" }; repeat(12) { rest() }; val b = Bitmap.createBitmap(780, 1688, Bitmap.Config.ARGB_8888); rule.runOnUiThread { over(b) }; File(out, "0-full-$n.png").outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) } } }

    // ───── The home screens ─────
    /** The last time the clocks of Amman said this: never later than now, so that no answer looks old. */
    private fun clockAt(h: Int, m: Int): Long { val t = midnight(System.currentTimeMillis()) + h * HOUR + m * MIN; return if (t > System.currentTimeMillis()) t - DAY else t }
    private fun halaqat(o: JSONObject, home: String) = o.getJSONObject(home).getJSONArray("halaqat").let { a -> List(a.length()) { a.getJSONObject(it) } }
    /** The student's day: the lesson of memorising [minutes] from [now], the other far off, nothing cancelled, and a kind word three days old at most. */
    private fun student(o: JSONObject, now: Long, minutes: Int, live: Boolean = false, note: String = "أحسنت في المدود، وأعد الآية العشرين مرّتين.") { val home = o.getJSONObject("/student/home")
        halaqat(o, "/student/home").forEach { h -> val it = h.getString("kind") == "hifz"; h.put("next", now + if (it) minutes * MIN else 3 * DAY).put("liveAt", if (it && live) now - MIN else JSONObject.NULL).put("leave", JSONObject.NULL) }; home.getJSONObject("last").put("at", now - DAY).put("note", note).put("rating", if (note.isEmpty()) JSONObject.NULL else 3) }
    /** The same account as a girl's, with her teacher. */
    private fun girl(o: JSONObject) { o.getJSONObject("/me").getJSONObject("user").put("name", "مريم").put("gender", "f"); halaqat(o, "/student/home").forEach { it.put("supervisor", if (it.getString("kind") == "hifz") "معلّمة الحفظ التجريبيّة" else "معلّمة التفسير التجريبيّة") } }
    private fun later() = clockAt(14, 0)
    @Test fun homeLater() = shoot("333333", listOf("home-later" to "/app"), tick = later(), change = { student(it, later(), 180) })
    @Test fun homeLive() = shoot("333333", listOf("home-live" to "/app"), tick = clockAt(17, 1), hour = 2, change = { student(it, clockAt(17, 1), 0, true) })
    @Test fun homeNight() = shoot("333333", listOf("home-later" to "/app"), true, later(), change = { student(it, later(), 180) })
    /** No word from her teacher, so the quiet line is a verse of what she knows. */
    @Test fun homeGirl() = shoot("333333", listOf("home-girl" to "/app"), tick = clockAt(5, 40), hour = 0, change = { student(it, clockAt(5, 40), 20, note = ""); girl(it) })
    @Test fun homeGirlFoot() = shoot("333333", listOf("home-girl-foot" to "/app"), tick = clockAt(5, 40), hour = 0, roll = FOOT, change = { student(it, clockAt(5, 40), 20, note = ""); girl(it) })
    @Test fun homeNew() = shoot("333333", listOf("home-new" to "/app"), change = { it.getJSONObject("/student/home").put("halaqat", org.json.JSONArray()).put("last", JSONObject.NULL).put("words", 0) })
    /** Excused from it, and a meeting owed: the button books another, and his own place is pale. */
    @Test fun homeSorry() = shoot("333333", listOf("home-sorry" to "/app"), tick = later(), hour = 2, change = { o -> student(o, later(), 300); halaqat(o, "/student/home").first { it.getString("kind") == "hifz" }.let { it.put("excused", org.json.JSONArray(listOf(it.getLong("next")))).put("owed", 1) } })
    @Test fun homeEase() { shoot("333333", listOf("home-ease" to "/app"), tick = later(), change = { student(it, later(), 180) }) { Ease.on = true }; Ease.on = false }
    /** Rolled a little: the words are half gone, whole, and touch nothing. Then the small title over the sky, the bar of paper, and the foot. */
    @Test fun homeNudged() = shoot("333333", listOf("home-nudged" to "/app"), tick = later(), roll = 50, change = { student(it, later(), 180) })
    @Test fun homeScrolled() = shoot("333333", listOf("home-scrolled" to "/app"), tick = later(), roll = 600, change = { student(it, later(), 180) })
    @Test fun homeSolid() = shoot("333333", listOf("home-solid" to "/app"), tick = later(), roll = 860, change = { student(it, later(), 180) })
    @Test fun homeSolidNight() = shoot("333333", listOf("home-solid" to "/app"), true, later(), roll = 860, change = { student(it, later(), 180) })
    @Test fun homeFoot() = shoot("333333", listOf("home-foot" to "/app"), tick = later(), roll = FOOT, change = { student(it, later(), 180) })
    /** No network and nothing kept: it says so, and what to do. */
    @Test fun homeNothing() = shoot("333333", listOf("home-nothing" to "/app"), net = false)
    @Config(sdk = [35], application = Application::class, qualifiers = "ar-w360dp-h640dp-xhdpi") @Test fun homeSmall() = shoot("333333", listOf("home-small" to "/app"), tick = later(), change = { student(it, later(), 180) })
    @Config(sdk = [35], application = Application::class, qualifiers = "ar-w360dp-h640dp-xhdpi", fontScale = 1.3f) @Test fun homeSmallLarge() = shoot("333333", listOf("home-small-large" to "/app"), tick = later(), change = { student(it, later(), 180) })
    @Config(sdk = [35], application = Application::class, qualifiers = "ar-w390dp-h844dp-xhdpi", fontScale = 1.8f) @Test fun homeHuge() = shoot("333333", listOf("home-huge" to "/app"), tick = later(), change = { student(it, later(), 180) })
    @Config(sdk = [35], application = Application::class, qualifiers = "ar-w820dp-h1180dp-xhdpi") @Test fun homeTablet() = shoot("333333", listOf("home-tablet" to "/app"), tick = later(), change = { student(it, later(), 180) })
    private val FOOT = 20_000
    /** Five of his students this evening: one done, one at the door, three to come. */
    private fun evening(o: JSONObject, now: Long) { val home = o.getJSONObject("/supervisor/home"); val start = midnight(now); val at = listOf("سعد" to 17 * 60, "عمر" to 17 * 60 + 30, "بلال" to 18 * 60 + 15, "خالد" to 19 * 60, "أنس" to 19 * 60 + 45).toMap(); home.put("met", org.json.JSONArray()).put("excuses", org.json.JSONArray())
        halaqat(o, "/supervisor/home").forEach { h -> val m = at[h.getString("name")]; h.put("since", 0).put("held", JSONObject.NULL).put("times", org.json.JSONArray().also { a -> if (m != null) a.put(JSONObject().put("d", weekDay(now, AMMAN)).put("m", m)) }).put("next", if (m != null) start + m * MIN else now + 3 * DAY)
            if (h.getString("name") == "سعد") home.getJSONArray("met").put(JSONObject().put("halaqa", h.getString("id")).put("at", start + 17 * HOUR).put("until", start + 17 * HOUR + 25 * MIN).put("came", true).put("unrated", JSONObject.NULL).put("rating", 4))
            if (h.getString("name") == "عمر") o.put("/supervisor/waiting", JSONObject().put("next", org.json.JSONArray().put(JSONObject().put("halaqa", h.getString("id")).put("here", true).put("at", start + m!! * MIN)))) } }
    @Test fun homeSheikh() = shoot("222222", listOf("home" to "/app"), tick = clockAt(17, 28), hour = 2, change = { evening(it, clockAt(17, 28)) })
    @Test fun homeSheikhSolid() = shoot("222222", listOf("home-solid" to "/app"), tick = clockAt(17, 28), hour = 2, roll = 860, change = { evening(it, clockAt(17, 28)) })
    @Test fun homeSheikhFoot() = shoot("222222", listOf("home-foot" to "/app"), tick = clockAt(17, 28), hour = 2, roll = FOOT, change = { evening(it, clockAt(17, 28)) })
    @Config(sdk = [35], application = Application::class, qualifiers = "ar-w360dp-h640dp-xhdpi", fontScale = 1.3f) @Test fun homeSheikhSmall() = shoot("222222", listOf("home-small-large" to "/app"), tick = clockAt(17, 28), hour = 2, change = { evening(it, clockAt(17, 28)) })
    /** No student yet: the rug of the student is empty. */
    @Test fun homeSheikhNew() = shoot("222222", listOf("home-new" to "/app"), change = { it.getJSONObject("/supervisor/home").put("halaqat", org.json.JSONArray()).put("met", org.json.JSONArray()).put("excuses", org.json.JSONArray()) })
    /** Twelve meetings of the maqraa at ten past three: seven done, two running, three to come; or two of them late. */
    private fun afternoon(o: JSONObject, now: Long, late: Boolean = false) { val home = o.getJSONObject("/admin/home"); val start = midnight(now); val l = halaqat(o, "/admin/home"); val met = org.json.JSONArray(); val out = org.json.JSONArray()
        listOf(0 to 780, 0 to 825, 0 to 870, 0 to 900, 0 to 972, 1 to 810, 1 to 855, 1 to 905, 1 to 990, 2 to 795, 2 to 840, 2 to 948).forEachIndexed { i, (who, m) -> val h = JSONObject(l[who].toString()); val at = start + m * MIN; val runs = !late && (m == 900 || m == 905)
            h.put("id", "h_test$i").put("since", 0).put("held", JSONObject.NULL).put("duration", 30).put("liveAt", if (runs) at else JSONObject.NULL).put("times", org.json.JSONArray().put(JSONObject().put("d", weekDay(now, AMMAN)).put("m", m))).put("next", at); out.put(h); if (m < 900) met.put(JSONObject().put("halaqa", "h_test$i").put("at", at).put("until", at + 28 * MIN).put("came", true).put("unrated", JSONObject.NULL).put("rating", 3)) }
        home.put("halaqat", out).put("met", met).put("excuses", org.json.JSONArray()) }
    @Test fun homeAdmin() = shoot("111111", listOf("home" to "/app"), tick = clockAt(15, 10), change = { afternoon(it, clockAt(15, 10)) })
    @Test fun homeAdminLate() = shoot("111111", listOf("home-late" to "/app"), tick = clockAt(15, 10), change = { afternoon(it, clockAt(15, 10), true) })
    @Test fun homeAdminNudged() = shoot("111111", listOf("home-nudged" to "/app"), tick = clockAt(15, 10), roll = 40, change = { afternoon(it, clockAt(15, 10)) })
    @Test fun homeAdminSolid() = shoot("111111", listOf("home-solid" to "/app"), tick = clockAt(15, 10), roll = 820, change = { afternoon(it, clockAt(15, 10)) })
    @Test fun homeAdminFoot() = shoot("111111", listOf("home-foot" to "/app"), tick = clockAt(15, 10), roll = FOOT, change = { afternoon(it, clockAt(15, 10)) })
    @Config(sdk = [35], application = Application::class, qualifiers = "ar-w360dp-h640dp-xhdpi") @Test fun homeAdminSmall() = shoot("111111", listOf("home-small" to "/app"), tick = clockAt(15, 10), change = { afternoon(it, clockAt(15, 10)) })
    @Config(sdk = [35], application = Application::class, qualifiers = "ar-w390dp-h844dp-xhdpi", fontScale = 1.8f) @Test fun homeAdminHuge() = shoot("111111", listOf("home-huge" to "/app"), tick = clockAt(15, 10), change = { afternoon(it, clockAt(15, 10)) })
    /** The network goes while he looks: what he sees is told by its hour. */
    @Test fun homeAdminOffline() = shoot("111111", listOf("home-offline" to "/app"), tick = clockAt(15, 10), change = { afternoon(it, clockAt(15, 10)) }, mid = { App.offline = true })
    @Test fun chooser() = shoot("333333", listOf("chooser" to "/app"), tick = later(), change = { student(it, later(), 180) }, extra = { ToolsSheet { } })
    /** The three games on his own wird, and the end of them. */
    private fun game(name: String, show: Int, night: Boolean = false) { try { shoot("333333", listOf(name to "/app/challenge"), night) { Challenge.show = show } } finally { Challenge.show = -1 } }
    @Test fun gameOrder() = game("game-order", 0)
    @Test fun gameFill() = game("game-fill", 1)
    @Test fun gameNext() = game("game-next", 2)
    @Test fun gameNight() = game("game-order", 0, true)
    @Config(sdk = [35], application = Application::class, qualifiers = "ar-w360dp-h640dp-xhdpi") @Test fun gameSmall() = game("game-order-small", 0)
    @Config(sdk = [35], application = Application::class, qualifiers = "ar-w360dp-h640dp-xhdpi") @Test fun gameSmallNext() = game("game-next-small", 2)
    @Test fun gameEnd() = game("game-end", 5)

    /** Made-up verses, each word a word: «١ ب ج» would be too near to one another. */
    private fun aya(s: Int, a: Int, t: String) = Aya(Ref(s, a), t.split(' ').mapIndexed { i, w -> Word("", s, a, i + 1, w, false, 1) })
    private val some = listOf(aya(1, 1, "كتاب مسطور عند الجبل"), aya(1, 2, "سماء مرفوعة فوق الأرض كلها"), aya(1, 3, "نجوم تهدي السائرين ليلا"), aya(1, 4, "بحار تجري بأمر ربها دائما"), aya(1, 5, "رياح تحمل المطر بعيدا"), aya(1, 6, "شجر يثمر"), aya(1, 7, "طيور صافات تسبح ربها بكرة"))
    private val none = { _: Ref, _: Ref -> false }
    /** The questions themselves: what is hidden, what is shuffled, and answers that never look like one another. */
    @Test fun games() { assertTrue(Challenge.like("وَٱلْأَرْضِ", "ٱلْأَرْضَ")); assertTrue(Challenge.like("رَحِيمٌ", "رَحِيمًا")); assertTrue(!Challenge.like("غَفُورٌ", "رَحِيمٌ")); assertTrue(!Challenge.like("السماء", "الجبل"))
        for (seed in 1..200) { val r = kotlin.random.Random(seed); for (v in some) { val x = Challenge.shuffle(v.texts, r); assertEquals(v.texts.indices.toList(), x.sorted()); assertTrue(x.map { v.texts[it] } != v.texts) }
            assertTrue(Challenge.shuffle(listOf("قل", "قل", "هو"), r).map { listOf("قل", "قل", "هو")[it] } != listOf("قل", "قل", "هو"))
            for (i in some.indices.filter { some[it].words.size > 3 }) { val g = Challenge.gap(some, i, r)!!; val right = g.picks[g.right][0]; assertEquals(some[i].words[g.gap], right); assertEquals(3, g.picks.size); for (a in 0..2) for (b in 0..2) if (a != b) assertTrue(!Challenge.like(g.picks[a][0].text, g.picks[b][0].text)) }
            val n = Challenge.next(some, 1, none, r)!!; assertEquals(some[2].words, n.picks[n.right]); assertTrue(n.picks.none { it === some[1].words }); assertTrue(n.picks.all { it.size >= 4 }) }
        // a word that follows the same word elsewhere is never offered: «بأمر» and «بإذن» both follow «تجري»
        val two = listOf(aya(2, 1, "بحار تجري بأمر ربها"), aya(2, 2, "أنهار تجري رقراقة أبدا"), aya(2, 3, "جبال راسخات فوق الثرى")); for (seed in 1..200) Challenge.gap(two, 0, kotlin.random.Random(seed))?.let { g -> if (g.gap == 2) assertTrue(g.picks.none { it[0].text == "رقراقة" }) }
        val r = kotlin.random.Random(3); assertEquals(null, Challenge.next(some, 6, none, r)); assertEquals(null, Challenge.next(some, 4, none, r)) // the last verse, and one whose follower is too short
        assertEquals(null, Challenge.next(some, 1, { a, b -> setOf(a.a, b.a) == setOf(2, 5) }, r)) // its twin stands in the passage too: two answers would be true
        for (seed in 1..100) { val n = Challenge.next(some, 1, { a, b -> setOf(a.a, b.a) == setOf(3, 5) }, kotlin.random.Random(seed)); assertTrue(n == null || n.picks.none { it === some[4].words }) } // never the twin of the true one
        val same = listOf(aya(3, 1, "كتاب مسطور عند الجبل"), aya(3, 2, "قل هو الذي أنشأكم"), aya(3, 3, "قل هو الذي ذرأكم"), aya(3, 4, "نجوم تهدي السائرين ليلا"), aya(3, 5, "رياح تحمل المطر بعيدا")); for (seed in 1..100) assertTrue(Challenge.next(same, 0, none, kotlin.random.Random(seed))!!.picks.none { it === same[2].words })
        for (seed in 1..200) { val q = Challenge.make(some, none, kotlin.random.Random(seed)); assertEquals(5, q.size); assertEquals(listOf(0, 1, 2, 0, 1), q.map { it.kind }); assertTrue(q.all { some[it.at].words.size in 4..16 }); assertEquals(5, q.map { it.kind to it.at }.toSet().size); val again = Challenge.again(some, q.take(2) + q.take(1), none, kotlin.random.Random(seed)); assertEquals(q.take(2).map { it.at }, again.map { it.at }) }
        assertTrue(Challenge.make(listOf(aya(4, 1, "شجر يثمر")), none, r).isEmpty()); assertTrue(Challenge.make(listOf(some[0]), none, r).all { it.at == 0 })
        for (seed in 1..50) { val x = Challenge.window(sp(2, 1, 2, 286), kotlin.random.Random(seed)); assertTrue(pageOf(x.to) - pageOf(x.from) <= 3); assertTrue(x.from.code >= 2001 && x.to.code <= 2286) }; assertEquals(sp(67, 19, 67, 25), Challenge.window(sp(67, 19, 67, 25), r)) }
    /** Never more than eight words in the hand, the first ones of a longer verse in their places already; and on the smallest phone, with its three buttons, all of them whole above the foot. */
    @Test fun hand() { val r = kotlin.random.Random(5); val wide = listOf(1.3f, .5f, .8f, 1.8f, 2.1f, .9f, 1.7f, 1.2f)
        for (n in 4..16) { val v = aya(5, 1, List(n) { "كلمة$it" }.joinToString(" ")); repeat(40) { val q = Challenge.order(v, 0, r); assertEquals(maxOf(0, n - 8), q.given); assertEquals((q.given until n).toList(), q.tiles.sorted()); assertTrue(q.tiles.size <= 8); assertTrue(q.tiles != q.tiles.sorted()) }
            val w = List(n) { wide[it % 8] }; for (q in listOf(Challenge.order(v, 0, r), Riddle(1, 0, gap = 1), Riddle(2, 0))) { val l = if (q.kind == 2) w + 1.4f else w; for ((room, tall) in listOf(312f to 363f, 342f to 549f)) { val c = Challenge.cut(q, l, room, tall); assertTrue("$n words, kind ${q.kind}, room $room", Challenge.high(q, l, room, c) <= tall); assertTrue(c.tall >= 48f && c.pick >= 48f) } }
            if (n <= 8) assertEquals(1f, Challenge.cut(Challenge.order(v, 0, r), w, 342f, 549f).z) } }
    /** The same on a true passage, with the true twins. */
    @Test fun gamesOnPages() { val c = RuntimeEnvironment.getApplication(); Api.fake = { _, _, _ -> "{}" }; Api.start(c); Quran.local = null; kotlinx.coroutines.runBlocking { val l = Challenge.ayat(Quran.words(sp(67, 1, 67, 30))); assertEquals(30, l.size); assertTrue(l.all { it.end != null }); val t = Quran.twins(c, sp(67, 1, 67, 30)).associate { it.first to it.second.toSet() }; val twins = { a: Ref, b: Ref -> t[a]?.contains(b) == true || t[b]?.contains(a) == true }
        for (seed in 1..60) { val q = Challenge.make(l, twins, kotlin.random.Random(seed)); assertEquals(5, q.size); for (x in q) when (x.kind) { 1 -> for (a in 0..2) for (b in 0..2) if (a != b) assertTrue(!Challenge.like(x.picks[a][0].text, x.picks[b][0].text)); 2 -> { assertEquals(l[x.at + 1].words, x.picks[x.right]); assertTrue(x.picks.map { p -> p.take(3).map { Quran.plain(it.text) } }.toSet().size == 3) } } } } }
    /** Lines of a verse: as few as can be, none with a word alone when it can be helped, and its number never without the word before it. */
    @Test fun lines() { assertEquals(listOf(0..2, 3..5), balance(listOf(50, 50, 50, 50, 50, 20), 5, 210, true)); assertEquals(listOf(0..3), balance(listOf(50, 50, 50, 20), 5, 200, true)); assertEquals(listOf(0..1, 2..3), balance(listOf(50, 50, 50, 20), 5, 165, true)); assertEquals(emptyList<IntRange>(), balance(emptyList(), 5, 100, true)); for (n in 1..16) for (room in listOf(90, 170, 300)) { val w = List(n) { 30 + it * 7 % 40 }; val l = balance(w, 5, room, true); assertEquals((0 until n).toList(), l.flatten()); if (n > 2) assertTrue(l.last().count() > 1 || w[n - 2] + w[n - 1] + 5 > room) }
        assertEquals(4, fitting(listOf(50, 50, 50, 20), 5, 200, 30)); assertEquals(2, fitting(listOf(50, 50, 50, 20), 5, 184, 20)); assertEquals(1, fitting(listOf(50, 50, 50, 20), 5, 90, 30)); assertEquals(1, fitting(listOf(500, 20), 5, 90, 30)) }
    /** A name in a narrow seat loses whole words from its end, never letters, and is never the name of another. */
    @Test fun names() { fun short(n: String, most: Int, vararg others: String) = shortName(n, listOf(n) + others) { it.length <= most }
        assertEquals("شيخ الحفظ", short("شيخ الحفظ التجريبي", 12, "شيخ الإسناد التجريبي")); assertEquals("شيخ الحفظ التجريبي", short("شيخ الحفظ التجريبي", 40)); assertEquals("شيخ الحفظ", short("شيخ الحفظ التجريبي", 3)); assertEquals("أحمد", short("أحمد محمود الخطيب", 6)); assertEquals("أحمد محمود", short("أحمد محمود الخطيب", 6, "أحمد سالم")); assertEquals("عبد الرحمن", short("عبد الرحمن سالم", 4)); assertEquals("محمد", short("محمد عبد الله", 9)); assertEquals("الشيخ محمد", short("الشيخ محمد عبد الله", 14)); assertEquals("سارة", short("سارة", 1)) }
    /** The words of the sky are gone before they touch the greeting, and before the arc touches them. */
    @Test fun fading() { for ((w, h, t) in listOf(Triple(390f, 844f, 36f), Triple(390f, 844f, 0f), Triple(360f, 640f, 24f), Triple(412f, 915f, 24f), Triple(820f, 1180f, 24f))) for (big in listOf(1f, 1.15f, 1.3f, 1.5f)) for (ring in listOf(false, true)) for (still in listOf(false, true)) { val p = SkyPlan(w, h, t, big, 0f, ring); val far = p.fade(still); val up = far * p.climb(still); assertTrue(far >= 8f)
            assertTrue("$w $h $big: the greeting", p.say - up >= p.bar + p.barH / 2 + 10 - .1f); if (!still && !ring) assertTrue("$w $h $big: the arc", p.sy + 20 * p.k - far / 2 >= p.say + (if (p.pad) 81 else if (p.small) 56 else 67) - 4 - up - .1f) } }
    /** Whatever may be a shortcut is in the list of all tools, whatever is in the list may be a shortcut, and each bears the same drawing in both. */
    @Test fun tools() { Ear.pretend = true; Ear.check(RuntimeEnvironment.getApplication()); for ((role, home) in listOf("student" to "333333", "supervisor" to "222222", "admin" to "111111").map { (r, c) -> r to J(answers(c).getJSONObject("/$r/home")) }) { val me = Me("سعد", role, "m", "1", false); App.me = me; assertEquals(doorsOf(me, home).flatMap { it.second }.map { it.h to it.i }.toSet(), toolsOf(me, home).map { it.h to it.icon }.toSet()); assertEquals(toolsOf(me, home).size, toolsOf(me, home).map { it.key }.toSet().size) } }
    /** What the sheikh's sky says: whoever is at the door, then who is late, then who comes. */
    @Test fun sheikhSky() { Zone.amman = true; App.me = Me("شيخ الحفظ", "supervisor", "m", "1", false); val now = clockAt(14, 0); fun m(state: String, inMin: Int, id: String = "h$inMin") = Meet(J(JSONObject().put("id", id).put("duration", 30).put("student", JSONObject().put("name", "عمر سالم").put("id", "s"))), now + inMin * MIN, null, false, state, null, "")
        fun say(l: List<Meet>, here: Set<String> = emptySet(), later: List<Meet> = emptyList()) = sheikhNow(true, l, later, here, true, now)
        assertEquals("عمر عند الباب", say(listOf(m("next", 10)), setOf("h10")).say.t); assertEquals("لقاؤك مع عمر", say(listOf(m("live", -5), m("next", 10)), setOf("h10")).say.t); say(listOf(m("late", -5))).let { assertEquals("حان لقاء عمر", it.say.t); assertEquals("مضى ٥ دقائق", it.say.lines[0]) }; say(listOf(m("next", 0))).let { assertEquals("حان لقاء عمر", it.say.t); assertEquals("enter", it.key) }
        say(listOf(m("next", 20))).let { assertEquals("عمر، ٢:٢٠ مساءً", it.say.t); assertEquals("enter", it.key) }; assertEquals("plan", say(listOf(m("next", 60))).key); say(emptyList(), later = listOf(m("next", 26 * 60))).let { assertEquals("غدًا ٤:٠٠ مساءً", it.say.t); assertEquals("calendar", it.key) }; sheikhNow(false, emptyList(), emptyList(), emptySet(), false, now).let { assertEquals("hours", it.key); assertEquals(null, it.say.guest); assertEquals(true, it.say.host) } }
    /** The manager's sentence comes from the figures, and is right in every case. */
    @Test fun manager() { Zone.amman = true; App.me = Me("المدير", "admin", "m", "1", false); val now = clockAt(15, 10); fun m(state: String, ago: Int, id: Int = ago) = Meet(J(JSONObject().put("id", "h$id").put("duration", 30)), now - ago * MIN, null, false, state, null, "")
        fun say(vararg l: Meet, stale: Long? = null, seen: Set<String> = emptySet()) = daySay(l.toList(), now, stale, seen)
        say(m("done", 60), m("live", 5), stale = now - 10 * MIN).let { assertEquals("again", it.key); assertEquals("آخر ما وصلنا ٣:٠٠ مساءً", it.t); assertEquals(listOf(1, 1, 0), it.three.map { x -> x.first }) }
        say().let { assertEquals("لا لقاءات اليوم", it.t); assertEquals("calendar", it.key); assertTrue(it.three.isEmpty()) }; assertEquals("لا لقاءات اليوم", say(m("off", -30), m("sorry", -60)).t)
        say(m("late", 12), m("done", 60)).let { assertEquals("لقاءٌ تأخّر", it.t); assertEquals("one", it.key); assertEquals("انظر فيه", it.btn); assertEquals(listOf(1, 0, 1), it.three.map { x -> x.first }) }; say(m("late", 12), m("late", 20)).let { assertEquals("لقاءان تأخّرا", it.t); assertEquals("board", it.key); assertEquals("انظر فيها", it.btn) }
        assertEquals("٣ لقاءات تأخّرت", say(m("late", 12), m("late", 20), m("late", 22)).t); assertEquals("١١ لقاءً تأخّر", say(*Array(11) { m("late", 10 + it) }).t)
        val lost = m("missed", 90); say(lost, m("next", -30)).let { assertEquals("لقاءٌ لم يُعقد", it.t); assertEquals(listOf(lost.key), it.mark); assertEquals(lost, it.one) }; assertEquals("لقاءان لم يُعقدا", say(lost, m("missed", 100), m("next", -30)).t); assertEquals("أوّلها ٣:٤٠ مساءً", say(lost, m("next", -30), seen = setOf(lost.key)).t)
        say(m("done", 60), m("away", 90), m("missed", 120), seen = setOf(m("missed", 120).key)).let { assertEquals("انتهت لقاءات اليوم", it.t); assertEquals(listOf(1 to "تمّت", 1 to "غاب", 1 to "لم يُعقد"), it.three) }
        assertEquals("أوّلها ٣:٤٠ مساءً", say(m("next", -30), m("next", -60)).t); say(m("done", 60), m("live", 5), m("late", 4), m("next", -30)).let { assertEquals("اليوم يسير كما ينبغي", it.t); assertEquals(listOf(1, 1, 2), it.three.map { x -> x.first }) }
        assertEquals("وِردان وسؤالٌ وموعد", partsText(listOf(2 to listOf("وِرد", "وِردان", "أوراد", "وِردًا"), 1 to listOf("سؤال", "سؤالان", "أسئلة", "سؤالًا"), 1 to listOf("موعد", "موعدان", "مواعيد", "موعدًا"), 0 to listOf("", "", "", "")))) }
    /** What the student's sky says, the first true line of the table. */
    /** Kept yesterday and opened today with no network: the next meeting comes from his times, and one that is open or still running stays. */
    @Test fun yesterday() { Zone.amman = true; val now = clockAt(14, 0); val w = weekDay(now + DAY, AMMAN); fun h(next: Long, live: Long = 0) = J(JSONObject("{\"id\":\"h\",\"duration\":30,\"times\":[{\"d\":$w,\"m\":600}],\"next\":$next,\"liveAt\":$live}"))
        assertEquals(midnight(now) + DAY + 600 * MIN, renewed(h(now - DAY), now)["next"].n); assertEquals(now - 10 * MIN, renewed(h(now - 10 * MIN), now)["next"].n); assertEquals(now - DAY, renewed(h(now - DAY, now - HOUR), now)["next"].n); assertEquals(0L, renewed(h(0), now)["next"].n) }
    @Test fun skies() { Zone.amman = true; val now = clockAt(14, 0); App.me = Me("يوسف", "student", "m", "1", false); fun h(next: Long, live: Boolean = false, sorry: Boolean = false, owed: Int = 0) = J(JSONObject().put("id", "h").put("kind", "hifz").put("supervisor", "شيخ الحفظ").put("next", if (next == 0L) JSONObject.NULL else next).put("liveAt", if (live) now else JSONObject.NULL).put("owed", owed).put("excused", org.json.JSONArray(if (sorry) listOf(next) else emptyList<Long>())))
        val left = listOf(Step("wird", "الوِرد", "", "mushaf", false, 5)); val begun = listOf(Step("words", "كلماتك", "", "ear", true, 1)) + left; val over = listOf(Step("wird", "الوِرد", "", "mushaf", true, 5)); fun say(x: J?, s: List<Step> = left) = studentNow(listOfNotNull(x), x, s, null, now)
        assertEquals("نختار لك شيخًا", say(null).say.t); assertEquals(null, say(null).say.host); say(h(now, true)).let { assertEquals("شيخك ينتظرك", it.say.t); assertEquals("live", it.key); assertEquals("ادخل اللقاء", it.btn) }
        say(h(now + 3 * HOUR, sorry = true)).let { assertEquals("back", it.key); assertEquals(false, it.say.guest); assertEquals("سأحضر", it.btn) }; assertEquals("owed", say(h(now + 3 * HOUR, sorry = true, owed = 1)).key); say(h(now)).let { assertEquals("حان موعدك", it.say.t); assertEquals("door", it.key) }
        say(h(now + 20 * MIN)).let { assertEquals("ادخل وانتظر", it.btn); assertEquals(Mid("بعد", "٢٠", "دقيقة"), it.say.mid) }; say(h(now + 3 * HOUR)).let { assertEquals("اليوم ٥:٠٠ مساءً", it.say.t); assertEquals("استعدّ للقاء", it.btn); assertEquals(Mid("بعد", "٣", "ساعات"), it.say.mid); assertEquals("مع شيخ الحفظ", it.say.lines[0]) }
        assertEquals("ابدأ يومك", say(h(now + 19 * HOUR)).btn); assertEquals("أكمل يومك", say(h(now + 19 * HOUR), begun).btn); assertEquals("افتح المصحف", say(h(now + 19 * HOUR), over).btn); assertEquals("يُحدَّد موعدك قريبًا", say(h(0)).say.t); assertEquals(Mid("بعد", "يومين"), midOf(now + 2 * DAY, now)); assertEquals(Mid("بعد", "ساعتين"), midOf(now + 2 * HOUR, now)); assertEquals("الآن", midOf(now, now).n)
        App.me = Me("مريم", "student", "f", "2", false); assertEquals("معلّمتك تنتظرك", say(h(now, true)).say.t); assertEquals("نختار لكِ معلّمة", say(null).say.t); assertEquals("ادخلي وانتظري", say(h(now + 20 * MIN)).btn); assertEquals("استعدّي للقاء", say(h(now + 3 * HOUR)).btn)
        assertEquals(listOf(2, 0, 0, 1, 1, 2, 2), listOf(269, 270, 419, 420, 989, 990, 1439).map { Sky.at(it) })
        SkyPlan(390f, 844f, 54f, 1f, 0f, false).let { assertEquals(448f, it.s, 4f); assertEquals(344f, it.sw, 2f); assertEquals(42f, it.d, 1f) }; SkyPlan(360f, 640f, 26f, 1f, 0f, false).let { assertEquals(352f, it.s, 4f); assertEquals(270f, it.sw, 2f) }; SkyPlan(820f, 1180f, 36f, 1f, 0f, false).let { assertEquals(560f, it.s, 4f); assertEquals(440f, it.sw, 1f) }; assertEquals(452f, SkyPlan(390f, 844f, 54f, 1f, 0f, true).s, 1f) }
    @Test fun helper() = shoot("222222", listOf("helper" to "/app/students")) { Nav.text = "?انقل لقاء أنس إلى الغد الساعة ٧ مساءً"; Nav.asked = true }
    /** The door before anyone signs in, and the welcome before it. */
    @Test fun door() { val c = RuntimeEnvironment.getApplication(); val all = answers("333333"); Api.fake = { _, p, _ -> if (p == "/me") JSONObject().put("door", all.getJSONObject("/me").getJSONObject("door")).put("demo", true).toString() else throw ApiError(404, "not_found") }; Api.start(c); Notify.start(c); Shade.mode = 0; App.me = null; App.door = J(all.getJSONObject("/me").getJSONObject("door")); App.ready = true; Nav.link = ""; Nav.reset(); var view: android.view.View? = null; rule.mainClock.autoAdvance = false; val first = androidx.compose.runtime.mutableStateOf(true)
        rule.setContent { view = LocalView.current; MaqraaTheme { CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) { Surface(Modifier.fillMaxSize(), color = Ground, contentColor = Purple) { androidx.compose.foundation.layout.Box(Modifier.fillMaxSize().air()) { if (first.value) Welcome { } else LoginScreen() } } } } }
        for (n in listOf("welcome", "login")) { rule.runOnUiThread { first.value = n == "welcome" }; repeat(14) { rest() }; val v = view!!.rootView; val b = Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888); rule.runOnUiThread { v.draw(Canvas(b)) }; File(out, "0-$n.png").outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) } } }
    /** The widgets, as they will stand on the home screen. */
    @Test fun widgets() { val c = RuntimeEnvironment.getApplication(); Api.fake = { _, _, _ -> "{}" }; Api.start(c); Outside.start(c); Zone.amman = false; Api.secret("outside", obj("role" to "student", "f" to false, "at" to System.currentTimeMillis() + 5 * HOUR, "id" to "h", "who" to "شيخ الحفظ التجريبي", "wird" to spanText(sp(67, 19, 67, 25)), "done" to 2, "all" to 4, "run" to 6).toString()); for ((n, b) in listOf("wide" to meetPicture(c, 680, 340), "small" to meetPicture(c, 320, 320), "day" to dayPicture(c, 320, 320))) File(out, "0-widget-$n.png").outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) } }
    /** The sentences and the recitations both apps must understand alike (shared/cases.json). */
    @Test fun brain() { val c = RuntimeEnvironment.getApplication(); Api.fake = { _, _, _ -> "{}" }; Api.start(c); val j = J(JSONObject(File("../../shared/cases.json").readText())); val bad = ArrayList<String>(); fun ref(x: String) = x.split(':').let { Ref(it[0].toInt(), it[1].toInt()) }
        for (x in j["wish"].list) { val role = x[0].s; val w = wish(x[1].s, role, j["people"][role].list.map { it[0].s to it[1].s }, j["today"].i, j["now"].i); val e = x[2]; fun say(k: String, got: Any?) { val want = e[k]; if (!want.no && want.s != got.toString()) bad += "«${x[1].s}» $k: wanted ${want.s}, got $got" }; if (w == null) { bad += "«${x[1].s}»: nothing"; continue }; say("kind", w.kind); say("who", w.who); say("day", w.day); say("last", w.last); say("minute", w.minute); say("sure", w.sure); say("page", w.page); say("text", w.text); say("span", w.span?.let { "${it.from.s}:${it.from.a}-${it.to.s}:${it.to.a}" }) }
        for ((n, x) in j["follow"].list.withIndex()) { val t = Follow.Track(x["text"].s.split(' '), true); t.begin(); x["says"].list.forEachIndexed { i, s -> t.hear(s.s); if (t.done != x["done"][i].i) bad += "follow ${n + 1}.${i + 1}: wanted ${x["done"][i].i}, got ${t.done}" }; if (t.unsure().size != x["unsure"].i) bad += "follow ${n + 1}: unsure ${t.unsure()}" }
        for (r in 1..4) println(Say.notes("يوسف", r == 2, "hifz", sp(67, 19, 67, 25), r, 4 - r, 2, 1, if (r > 2) emptyList() else listOf("k.madd" to Ref(67, 19), "k.ghunna" to Ref(67, 21))).joinToString("\n")); for (m in listOf(15, 20, 30, 45, 60)) assertEquals(m, planOf("hifz", m, sp(67, 19, 67, 25), sp(66, 1, 66, 12), 4, false).sumOf { it.minutes })
        val k = Khatma(100, 30, 1, emptyMap(), -1, 1); assertEquals(21, k.due(100)); assertEquals(0, k.to(22, 100).due(100)); assertTrue(k.due(110) > 21); assertEquals(k.to(50, 103).text(), Khatma.of(k.to(50, 103).text())!!.text()); println(bad.joinToString("\n")); assertEquals(bad.joinToString("\n"), 0, bad.size) }
    @Test fun sheikh() { val id = answers("222222").getJSONObject("/supervisor/home").getJSONArray("halaqat").getJSONObject(0); shoot("222222", listOf("today" to "/app", "calendar" to "/app/calendar", "students" to "/app/students", "student" to "/app/students/${id.getJSONObject("student").getString("id")}", "plan" to "/app/plan", "deck" to "/app/deck", "hours" to "/app/hours", "log" to "/app/log", "season" to "/app/season", "more" to "/app/more", "letters" to "/app/letters", "door" to "/app/live/${id.getString("id")}")) }
    @Test fun admin() = shoot("111111", listOf("today" to "/app", "deck" to "/app/deck", "requests" to "/app/requests", "calendar" to "/app/calendar", "people" to "/app/people", "report" to "/app/report", "board" to "/app/board", "automation" to "/app/automation", "more" to "/app/more", "letters" to "/app/letters", "alerts" to "/app/alerts"))
    /** Pages really open: the site's web fonts are unpacked, with and without a basmala, and the words are in their places. */
    @Test fun mushaf() { val c = RuntimeEnvironment.getApplication(); Api.fake = { _, _, _ -> "{}" }; Api.start(c); Quran.local = null
        kotlinx.coroutines.runBlocking { for (n in listOf(1, 2, 50, 187, 562, 604)) { val p = Quran.page(n); assertEquals(n, p.n); assertTrue("page $n has few rows", p.rows.size >= 7); assertTrue(Quran.ready(Quran.fontKey(n)) != null) }; assertTrue(Quran.ready("bsml") != null); assertEquals(4, Quran.words(one(112, 1)).count { !it.end }); assertEquals(6236, (1..6236).map { refAt(it - 1) }.toSet().size) } }
    /** The key the phone derives is the very key the site derives. */
    @Test fun key() { val k = kotlinx.coroutines.runBlocking { Secret.derive("12345678", "AAAAAAAAAAAAAAAAAAAAAA", 600_000) }; assertEquals(43, k.length); assertEquals(java.util.Base64.getUrlEncoder().withoutPadding().encodeToString(javax.crypto.SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(javax.crypto.spec.PBEKeySpec("12345678".toCharArray(), ByteArray(16), 600_000, 256)).encoded), k) }
    /** The mirror: the newer half against the older. */
    @Test fun mirror() { fun t(at: Int, vararg k: String) = J(JSONObject().put("kind", "hifz").put("at", at).put("rating", 3).put("marks", org.json.JSONArray(k.map { JSONObject().put("kind", it) })))
        val m = mirrorOf(listOf(t(4), t(3, "k.madd"), t(2, "k.madd", "h.forget"), t(1, "k.madd", "h.forget"))); assertEquals(1, m.trend); assertEquals("k.madd", m.slips[0].code); assertEquals(3, m.slips[0].n); assertEquals(0, m.slips[1].now); assertEquals(-1, mirrorOf(listOf(t(4, "k.madd", "k.madd"), t(3, "k.madd"), t(2), t(1))).trend); assertEquals(0, mirrorOf(listOf(t(1, "k.madd"))).trend) }
    @Test fun places() { assertEquals(6236, AYAT.sum()); assertEquals(1, pageOf(Ref(1, 1))); assertEquals(604, pageOf(Ref(114, 6))); assertEquals(sp(1, 1, 1, 7), spanOfPages(1, 1)); assertEquals(sp(93, 1, 93, 11), nextSpan(sp(92, 15, 92, 21), false)?.let { sp(93, 1, 93, 11) }) }
}
