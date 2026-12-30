package org.alerteqaa.maqraa

import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import android.util.Base64
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKeys
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.io.File
import java.security.SecureRandom
import java.text.Normalizer
import java.util.concurrent.TimeUnit
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.PBEKeySpec

class ApiError(val status: Int, val code: String, val retry: Int = 0) : Exception(code)

/** The site's own API. The session is the same cookie the browser holds, kept here in the phone's encrypted store. */
object Api {
    val site = BuildConfig.SITE
    val host = site.removePrefix("https://")
    val agent = "MaqraaApp/${BuildConfig.VERSION_NAME} (Android ${Build.VERSION.RELEASE ?: ""})"
    val http: OkHttpClient = OkHttpClient.Builder().connectTimeout(12, TimeUnit.SECONDS).readTimeout(25, TimeUnit.SECONDS).followRedirects(false).build()
    private lateinit var safe: SharedPreferences
    lateinit var dir: File
    lateinit var plain: SharedPreferences
    /** Tests answer from saved files instead of the network. */
    var fake: ((String, String, JSONObject?) -> String)? = null
    /** Where the network and the files are waited for. */
    var io: CoroutineDispatcher = Dispatchers.IO

    fun start(c: Context) {
        dir = c.filesDir
        plain = c.getSharedPreferences("maqraa", Context.MODE_PRIVATE)
        safe = if (fake != null) plain else runCatching { open(c) }.getOrElse { c.deleteSharedPreferences("safe"); open(c) } // a lost key: sign in again, never crash
    }
    private fun open(c: Context) = EncryptedSharedPreferences.create("safe", MasterKeys.getOrCreate(MasterKeys.AES256_GCM_SPEC), c, EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV, EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM)

    val cookie get() = safe.getString("cookie", null)
    val signedIn get() = cookie != null
    private fun keep(set: List<String>) {
        val c = set.firstOrNull { it.startsWith("__Host-mq=") } ?: return
        val token = c.substringBefore(';')
        safe.edit().apply { if (token.length < 20) remove("cookie") else putString("cookie", token) }.apply()
    }
    fun secret(k: String): String? = safe.getString(k, null)
    fun secret(k: String, v: String?) = safe.edit().apply { if (v == null) remove(k) else putString(k, v) }.apply()

    suspend fun get(path: String) = call("GET", path, null)
    suspend fun post(path: String, body: JSONObject = JSONObject()) = call("POST", path, body)
    private suspend fun call(method: String, path: String, body: JSONObject?): J = withContext(io) {
        fake?.let { return@withContext J(JSONObject(it(method, path, body))) }
        val r = Request.Builder().url("$site/api$path").header("user-agent", agent).header("accept", "application/json")
        cookie?.let { r.header("cookie", it) }
        if (method == "POST") r.header("origin", site).post(body.toString().toRequestBody("application/json".toMediaType()))
        val res = try { http.newCall(r.build()).execute() } catch (e: java.io.IOException) { throw ApiError(0, "offline") }
        res.use {
            keep(it.headers("set-cookie"))
            val text = runCatching { it.body?.string() ?: "" }.getOrDefault("")
            val data = runCatching { JSONObject(text) }.getOrDefault(JSONObject())
            if (!it.isSuccessful) throw ApiError(it.code, data.optString("error", "server"), data.optInt("retry"))
            J(data)
        }
    }
    suspend fun file(path: String): ByteArray = withContext(Dispatchers.IO) {
        try { http.newCall(Request.Builder().url(site + path).header("user-agent", agent).build()).execute().use { if (!it.isSuccessful) throw ApiError(it.code, "server"); it.body!!.bytes() } } catch (e: java.io.IOException) { throw ApiError(0, "offline") }
    }
}

// ───── The password never leaves the phone: a key is derived from it here ─────
object Secret {
    private const val ROUNDS = 600_000
    private const val B64 = Base64.URL_SAFE or Base64.NO_WRAP or Base64.NO_PADDING
    suspend fun derive(password: String, salt: String, rounds: Int): String = withContext(Dispatchers.Default) {
        if (rounds < ROUNDS) throw ApiError(500, "server") // a forged server may ask for few rounds
        val spec = PBEKeySpec(Normalizer.normalize(password, Normalizer.Form.NFKC).toCharArray(), Base64.decode(salt, B64), rounds, 256)
        Base64.encodeToString(SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).encoded, B64)
    }
    suspend fun fresh(password: String): Pair<String, String> { val salt = Base64.encodeToString(ByteArray(16).also { SecureRandom().nextBytes(it) }, B64); return salt to derive(password, salt, ROUNDS) }
    private val EASY = setOf("12345678", "123456789", "1234567890", "87654321", "11111111", "00000000", "password", "qwertyui", "12341234", "aaaaaaaa")
    fun weakness(p: String, code: String) = when { p.length < 8 -> "ثمانية أحرفٍ أو أرقامٍ على الأقل."; p.lowercase() in EASY || p.toSet().size < 4 || (code.isNotEmpty() && code in p) -> "سهلةٌ على التخمين. اختر غيرها."; else -> "" }
}

private val SAY = mapOf(
    "offline" to "لا اتصال بالشبكة. تحقّق منها ثم أعد المحاولة.", "wrong_login" to "رقم الدخول أو كلمة المرور غير صحيحة.", "wrong_password" to "كلمة المرور الحالية غير صحيحة.",
    "invite_gone" to "هذا الرابط استُعمل أو انتهت مدّته. اطلب رابطًا جديدًا من إدارة المقرأة.", "sign_in" to "انتهت جلستك. سجّل دخولك من جديد.", "not_found" to "لم نجد ما تبحث عنه.",
    "wrong_audience" to "هذا الشيخ لا يناسب فئته.", "wrong_supervisor" to "الطالب والشيخ ليسا من جنسٍ واحد.", "identity_fixed" to "لا يتغيّر هذا لمن له شيخٌ أو طلاب.", "already_decided" to "بُتَّ في هذا الطلب من قبل.",
    "not_yourself" to "لا توقف حسابك بنفسك.", "not_open" to "لم يُفتح اللقاء بعد.", "removed" to "أُخرجت من هذا اللقاء.", "child_alone" to "الصغير لا يلتقي شيخه وحده إلا بإذن وليّ أمره. راجع الإدارة.",
    "busy" to "هذا الوقت شُغل. اختر غيره.", "student_busy" to "للطالب لقاءٌ آخر في هذا الوقت.", "needs_guardian" to "لم يأذن وليّ أمره باللقاء الفرديّ بعد.", "on_leave" to "هذا الوقت في إجازتك.",
    "too_late" to "بقي على موعده أقلّ من ساعتين، فلا يُنقل. اعتذر عنه.", "nothing_owed" to "لا لقاء لك تعوّضه الآن.", "no_selfbook" to "الحجز عند شيخك باليد. راسله.", "many_tasks" to "ستّ مهامّ تكفي. أنهِ واحدةً أوّلًا.",
    "have_kind" to "لك شيخٌ في هذا الاختصاص.", "closed_twice" to "في هذه المدّة إجازةٌ سُجّلت من قبل.", "not_whole" to "لم يُسمع كلّه بعد، فلا تُكتب به شهادة.", "held_twice" to "في سجلّكما لقاءٌ في هذا الوقت.",
    "trip_twice" to "سجّلت غيابًا في هذه المدّة من قبل.", "too_many" to "المقاطع كثيرة. اجمعها في مقاطع أطول.", "audio_down" to "تعذّر الصوت الآن. نعيد المحاولة.", "audio_off" to "خادم الصوت غير مفعّل بعد.",
    "not_here" to "خرج الطالب من اللقاء.", "no_camera" to "الكاميرا غير مسموحة في هذا اللقاء.", "cameras_full" to "الكاميرات المفتوحة كثيرة. أعد بعد قليل.", "camstop" to "أغلق الشيخ كاميرتك.",
    "cam_saving" to "الصورة متوقّفة حتى أوّل الشهر، لنبقى ضمن ميزانية المقرأة. والصوت كما هو.", "cam_down" to "تعذّرت الصورة الآن. أعد فتح الكاميرا.",
)
private val FIELD = mapOf("name" to "اكتب الاسم بالحروف.", "phone" to "رقم الهاتف غير صحيح.", "code" to "رقم الدخول ستّة أرقام.", "guardian" to "نحتاج اسم وليّ الأمر وموافقته.", "span" to "مدى الآيات غير صحيح.", "hours" to "في أوقاتك تداخل. راجعها.", "to" to "هذا الوقت لا يصلح. اختر غيره.", "at" to "تغيّر هذا الموعد. حدّث الصفحة.")
fun sayCode(c: String) = SAY[c] ?: ""
fun say(e: Throwable): String = when {
    e !is ApiError -> "حدث خطأ. أعد المحاولة."
    e.code == "slow_down" -> if (e.retry in 1..89) "محاولاتٌ كثيرة. أعد بعد دقيقة." else if (e.retry > 0) "محاولاتٌ كثيرة. أعد بعد ${ar((e.retry + 59) / 60)} دقائق." else "محاولاتٌ كثيرة. انتظر قليلًا ثم أعد."
    e.code.startsWith("bad_input:") -> FIELD[e.code.drop(10)] ?: "في البيانات خطأ. راجعها."
    else -> SAY[e.code] ?: "حدث خطأ. أعد المحاولة."
}

class Me(val name: String, val role: String, val gender: String, val code: String, val child: Boolean) {
    val f get() = gender == "f"; val student get() = role == "student"; val sheikh get() = role == "supervisor"; val admin get() = role == "admin"
}

/** Who I am, and what the screens share. */
object App {
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    var me by mutableStateOf<Me?>(null)
    var ready by mutableStateOf(false)
    var door by mutableStateOf<J?>(null)
    var offline by mutableStateOf(false)
    var tick by mutableStateOf(System.currentTimeMillis())
    var toast by mutableStateOf<Pair<String, Boolean>?>(null)
    val data = mutableStateMapOf<String, J>()
    /** When each answer reached this phone, so that what is old is never told as new. */
    private val born = java.util.concurrent.ConcurrentHashMap<String, Long>()
    fun bornAt(url: String): Long = born[url] ?: File(Api.dir, "kept/${url.replace('/', '_')}").lastModified()
    private val WORTH = Regex("^/(student|supervisor|admin)/(home|progress|notebook|lessons|turns)$|^/notices$")

    private fun meOf(u: J) = Me(u["name"].s, u["role"].s, u["gender"].s, u["code"].s, u["child"].yes)
    fun become(u: J) { me = meOf(u); Zone.amman = me!!.role != "student"; Api.secret("me", u.toString()) }
    suspend fun boot() {
        Api.secret("me")?.let { if (Api.signedIn) runCatching { become(J(JSONObject(it))) } } // the last screens show at once, then refresh
        if (me != null) ready = true
        try {
            val r = Api.get("/me"); offline = false; door = r["door"].orNull
            if (r["user"].no) { if (me != null) forget() } else become(r["user"])
        } catch (e: Exception) { offline = true }
        ready = true
    }
    fun forget() { me = null; data.clear(); born.clear(); Api.secret("me", null); Api.secret("cookie", null); File(Api.dir, "kept").deleteRecursively(); Notify.clear(); Outside.clear() }
    suspend fun signOut(c: Context) { Recite.stop(); Takes.forget(c); Push.off(); runCatching { Api.post("/auth/logout") }; forget(); Nav.reset(); Khatmas.save(null); Flags.clear(); Pact.choose(0); Api.plain.edit().remove("found").remove("recited").remove("looked").apply(); Handy.clear(); Nav.sought = ""; Daily.set("day", null, "", "", ""); Dates.on = false; Remind.clear(c) }
    fun tell(t: String, warn: Boolean = false) { toast = t to warn }
    fun fail(e: Throwable) { if (e is CancellationException) return; if (e is ApiError && e.status == 401 && e.code == "sign_in") forget(); tell(say(e), true) }
    fun kept(url: String): J? { data[url]?.let { return it }; if (!WORTH.matches(url)) return null; return runCatching { J(JSONObject(File(Api.dir, "kept/${url.replace('/', '_')}").readText())) }.getOrNull() }
    suspend fun load(url: String): J {
        val d = Api.get(url); born[url] = System.currentTimeMillis(); data[url] = d; offline = false
        if (WORTH.matches(url)) withContext(Api.io) { runCatching { File(Api.dir, "kept").mkdirs(); File(Api.dir, "kept/${url.replace('/', '_')}").writeText(d.toString()) } }
        return d
    }
    fun refresh(vararg urls: String) = scope.launch { for (u in urls) runCatching { load(u) } }
    val home get() = "/${me?.role}/home"
}
fun g(m: String, f: String) = if (App.me?.gender == "f") f else m

class Query(val data: J?, val error: Throwable?, val load: () -> Unit)
/** The kept copy at once, then the fresh one; again when the app returns, and every [every] ms while it is open. */
@Composable
fun query(url: String?, every: Long = 0): Query {
    var error by remember(url) { mutableStateOf<Throwable?>(null) }
    var turn by remember(url) { mutableStateOf(0) }
    val owner = LocalLifecycleOwner.current
    LaunchedEffect(url, turn) {
        if (url == null) return@LaunchedEffect
        while (true) {
            try { App.load(url); error = null } catch (e: CancellationException) { throw e } catch (e: Exception) {
                error = e
                if (e is ApiError && e.status == 401) { App.forget(); return@LaunchedEffect }
                if (e is ApiError && e.status == 0) App.offline = true
            }
            if (every == 0L) break
            delay(every)
        }
    }
    DisposableEffect(url, owner) {
        var first = true
        val o = LifecycleEventObserver { _, e -> if (e == Lifecycle.Event.ON_START) { if (!first) turn++; first = false } }
        owner.lifecycle.addObserver(o); onDispose { owner.lifecycle.removeObserver(o) }
    }
    return Query(if (url == null) null else App.data[url] ?: remember(url) { App.kept(url) }, error) { turn++ }
}
/** One change at a time: the button rests until the answer comes. */
class Work { var busy by mutableStateOf(false)
    fun run(done: String = "", then: () -> Unit = {}, job: suspend () -> Unit) { if (busy) return; busy = true; App.scope.launch { try { job(); if (done.isNotEmpty()) App.tell(done); then() } catch (e: Exception) { App.fail(e) }; busy = false } }
}
@Composable fun work() = remember { Work() }
