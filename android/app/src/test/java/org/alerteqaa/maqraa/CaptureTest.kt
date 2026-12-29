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
    private fun answers(code: String) = JSONObject(javaClass.classLoader!!.getResource("answers/$code.json")!!.readText())

    private fun shoot(code: String, screens: List<Pair<String, String>>, night: Boolean = false, look: (() -> Unit)? = null) {
        val all = answers(code); val missing = LinkedHashSet<String>()
        Api.fake = { _, path, _ -> all.optJSONObject(path)?.toString() ?: run { missing += path; throw ApiError(404, "not_found") } }
        val c = RuntimeEnvironment.getApplication(); runCatching { androidx.work.WorkManager.initialize(c, androidx.work.Configuration.Builder().build()) }; Api.start(c); Notify.start(c); Ear.pretend = true; Ear.check(c); Shade.mode = if (night) 2 else 0; Khatmas.save(if (code == "333333") Khatma(amman(System.currentTimeMillis()) - 9, 60, 88, (1..9L).associate { amman(System.currentTimeMillis()) - it to (it * 5 % 13).toInt() }, 1200, 1) else null)
        Quran.local = null // the pages come from the try-out site
        App.data.clear(); App.offline = false; App.become(J(all.getJSONObject("/me").getJSONObject("user"))); App.ready = true; Nav.link = ""; Nav.reset()
        var view: android.view.View? = null; rule.mainClock.autoAdvance = false // what moves by itself never rests: the clock is ours
        rule.setContent { view = LocalView.current; MaqraaTheme { CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) { Surface(Modifier.fillMaxSize(), color = Ground, contentColor = Purple) { Root() } } } }
        for ((name, href) in screens) {
            rule.runOnUiThread { Nav.asked = false; Nav.reset(); Nav.go(href); look?.invoke() }
            repeat(if (name == "mushaf") 60 else 16) { rest() }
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
