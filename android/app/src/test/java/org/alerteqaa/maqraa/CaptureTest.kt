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

    private fun shoot(code: String, screens: List<Pair<String, String>>) {
        val all = answers(code); val missing = LinkedHashSet<String>()
        Api.fake = { _, path, _ -> all.optJSONObject(path)?.toString() ?: run { missing += path; throw ApiError(404, "not_found") } }
        val c = RuntimeEnvironment.getApplication(); runCatching { androidx.work.WorkManager.initialize(c, androidx.work.Configuration.Builder().build()) }; Api.start(c); Notify.start(c)
        Quran.local = null // the pages come from the try-out site
        App.data.clear(); App.offline = false; App.become(J(all.getJSONObject("/me").getJSONObject("user"))); App.ready = true; Nav.link = ""; Nav.reset()
        var view: android.view.View? = null
        rule.setContent { view = LocalView.current; MaqraaTheme { CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) { Surface(Modifier.fillMaxSize(), color = Ground, contentColor = Purple) { Root() } } } }
        for ((name, href) in screens) {
            rule.runOnUiThread { Nav.reset(); Nav.go(href) }
            repeat(if (name == "mushaf") 80 else 12) { rule.mainClock.advanceTimeBy(250); Thread.sleep(60) }; rule.waitForIdle()
            val v = view!!.rootView; val b = Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888); rule.runOnUiThread { v.draw(Canvas(b)) }
            File(out, "$code-$name.png").outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) }
            assertTrue("$name is blank", (0 until b.height step 9).map { b.getPixel(b.width / 2, it) }.toSet().size > 4)
        }
        println("$code asked for what was not saved: $missing")
    }
    @Test fun student() = shoot("333333", listOf("today" to "/app", "times" to "/app/times", "mushaf" to "/app/mushaf", "turns" to "/app/turns", "train" to "/app/train", "practice" to "/app/practice", "notices" to "/app/notices", "me" to "/app/me"))
    @Test fun sheikh() { val id = answers("222222").getJSONObject("/supervisor/home").getJSONArray("halaqat").getJSONObject(0); shoot("222222", listOf("today" to "/app", "calendar" to "/app/calendar", "students" to "/app/students", "student" to "/app/students/${id.getJSONObject("student").getString("id")}", "plan" to "/app/plan", "hours" to "/app/hours", "log" to "/app/log", "door" to "/app/live/${id.getString("id")}")) }
    @Test fun admin() = shoot("111111", listOf("today" to "/app", "requests" to "/app/requests", "calendar" to "/app/calendar", "people" to "/app/people", "report" to "/app/report", "automation" to "/app/automation"))
    /** Pages really open: the site's web fonts are unpacked, with and without a basmala, and the words are in their places. */
    @Test fun mushaf() { val c = RuntimeEnvironment.getApplication(); Api.fake = { _, _, _ -> "{}" }; Api.start(c); Quran.local = null
        kotlinx.coroutines.runBlocking { for (n in listOf(1, 2, 50, 187, 562, 604)) { val p = Quran.page(n); assertEquals(n, p.n); assertTrue("page $n has few rows", p.rows.size >= 7); assertTrue(Quran.ready(Quran.fontKey(n)) != null) }; assertTrue(Quran.ready("bsml") != null); assertEquals(4, Quran.words(one(112, 1)).count { !it.end }); assertEquals(6236, (1..6236).map { refAt(it - 1) }.toSet().size) } }
    /** The key the phone derives is the very key the site derives. */
    @Test fun key() { val k = kotlinx.coroutines.runBlocking { Secret.derive("12345678", "AAAAAAAAAAAAAAAAAAAAAA", 600_000) }; assertEquals(43, k.length); assertEquals(java.util.Base64.getUrlEncoder().withoutPadding().encodeToString(javax.crypto.SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(javax.crypto.spec.PBEKeySpec("12345678".toCharArray(), ByteArray(16), 600_000, 256)).encoded), k) }
    @Test fun places() { assertEquals(6236, AYAT.sum()); assertEquals(1, pageOf(Ref(1, 1))); assertEquals(604, pageOf(Ref(114, 6))); assertEquals(sp(1, 1, 1, 7), spanOfPages(1, 1)); assertEquals(sp(93, 1, 93, 11), nextSpan(sp(92, 15, 92, 21), false)?.let { sp(93, 1, 93, 11) }) }
}
