package org.alerteqaa.maqraa

import android.Manifest
import android.app.AlarmManager
import android.app.Application
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.TimeUnit

class MaqraaApp : Application() { override fun onCreate() { super.onCreate(); app = this; Api.start(this); Recite.start(this); Notify.start(this); Push.start(this) }
    companion object { lateinit var app: Context } }

/**
 * Three roads to the phone, so a reminder is never lost:
 * 1. the meeting's own alarm, set on the phone from the last known times, which rings with no network at all;
 * 2. instant push through Firebase, once its four public values are in push.properties;
 * 3. a quiet look at the server every quarter of an hour, for whatever push did not bring.
 */
object Notify {
    private const val MEET = "meet"; private const val NEWS = "news"
    private lateinit var c: Context
    fun start(x: Context) { c = x.applicationContext; NotificationManagerCompat.from(c).createNotificationChannels(listOf(
        NotificationChannel(MEET, "اللقاءات ومواعيدها", NotificationManager.IMPORTANCE_HIGH).apply { description = "التذكير قبل اللقاء، وحين يُفتح، وما أُلغي أو نُقل"; enableVibration(true) },
        NotificationChannel(NEWS, "الأوراد والرسائل", NotificationManager.IMPORTANCE_DEFAULT).apply { description = "وِردك الجديد، وكلمة شيخك، والأسئلة والرسائل" }, NotificationChannel(MeetingService.CHANNEL, "اللقاء الجاري", NotificationManager.IMPORTANCE_LOW))) }
    fun allowed(x: Context) = (Build.VERSION.SDK_INT < 33 || ContextCompat.checkSelfPermission(x, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) && NotificationManagerCompat.from(x).areNotificationsEnabled()
    fun tap(x: Context, href: String): PendingIntent = PendingIntent.getActivity(x, href.hashCode(), Intent(x, MainActivity::class.java).setAction(Intent.ACTION_VIEW).setData(Uri.parse("maqraa://open$href")).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    fun show(key: String, title: String, body: String, href: String, meet: Boolean) {
        if (!allowed(c)) return
        val n = NotificationCompat.Builder(c, if (meet) MEET else NEWS).setSmallIcon(R.drawable.ic_note).setColor(0xFF4A3E97.toInt()).setContentTitle(title).setContentText(body).setStyle(NotificationCompat.BigTextStyle().bigText(body)).setContentIntent(tap(c, href)).setAutoCancel(true).setPriority(if (meet) NotificationCompat.PRIORITY_HIGH else NotificationCompat.PRIORITY_DEFAULT).setCategory(if (meet) NotificationCompat.CATEGORY_EVENT else NotificationCompat.CATEGORY_MESSAGE).setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
        if (href.startsWith("/app/live/")) n.addAction(0, "ادخل اللقاء", tap(c, href))
        try { NotificationManagerCompat.from(c).notify(key, 1, n.build()) } catch (_: SecurityException) { }
    }
    fun clear() { if (::c.isInitialized) NotificationManagerCompat.from(c).cancelAll() }
    /** Shown once, whichever road brought it first. */
    @Synchronized fun fresh(id: String): Boolean { val had = Api.plain.getStringSet("seen", emptySet())!!; if (id in had) return false; Api.plain.edit().putStringSet("seen", (had.toList().takeLast(150) + id).toSet()).apply(); return true }
    suspend fun look() {
        if (!Api.signedIn) return
        val d = Api.get("/notices"); val last = Api.plain.getLong("noticed", 0); val list = d["notices"].list
        if (last > 0 && !Push.live) for (n in list.filter { !it["read"].yes && it["at"].n > last }.reversed()) if (fresh(n["id"].s)) show(n["id"].s, n["title"].s, n["body"].s, n["href"].s, n["kind"].s == "halaqa")
        list.firstOrNull()?.let { Api.plain.edit().putLong("noticed", it["at"].n).apply() }
        if (last == 0L && list.isEmpty()) Api.plain.edit().putLong("noticed", System.currentTimeMillis()).apply()
    }
    fun schedule(x: Context) = WorkManager.getInstance(x).enqueueUniquePeriodicWork("look", ExistingPeriodicWorkPolicy.KEEP, PeriodicWorkRequestBuilder<LookWork>(15, TimeUnit.MINUTES).setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()).build())
}
class LookWork(x: Context, p: WorkerParameters) : CoroutineWorker(x, p) {
    override suspend fun doWork(): Result { if (!Api.signedIn) return Result.success()
        return try { Notify.look(); val role = Api.secret("me")?.let { JSONObject(it).optString("role") } ?: ""; if (role == "student" || role == "supervisor") Remind.plan(applicationContext, Api.get("/$role/home"), role); Result.success() } catch (e: ApiError) { if (e.status == 401 || e.status == 403) Result.success() else Result.retry() } }
}

/** The meeting's alarm on the phone itself: half an hour before (or what its owner chose), and at its hour. */
object Remind {
    var lead: Int get() = Api.plain.getInt("lead", 30); set(v) { Api.plain.edit().putInt("lead", v).apply() }
    fun plan(c: Context, home: J, role: String) {
        val now = System.currentTimeMillis(); val pairs = home["halaqat"].list
        val sorry = if (role == "student") pairs.flatMap { h -> h["excused"].list.map { J(obj("halaqa" to h["id"].s, "at" to it.n)) } } else home["excuses"].list
        val out = JSONArray(); for (m in agenda(pairs, now, now + 8 * DAY, now, emptyList(), sorry).filter { it.state == "next" }.take(12)) {
            val who = if (role == "student") m.h["supervisor"].s else m.h["student"]["name"].s; val wird = m.h["portion"].span?.let { "\nالوِرد: " + spanText(it) } ?: ""
            out.put(JSONObject().put("at", m.at - lead * MIN).put("id", m.h["id"].s + m.at).put("t", "لقاؤك بعد ${minutes(lead)}").put("b", "مع $who$wird").put("h", "/app/live/${m.h["id"].s}")); out.put(JSONObject().put("at", m.at).put("id", m.h["id"].s + m.at + "n").put("t", "حان وقت لقائك").put("b", "مع $who").put("h", "/app/live/${m.h["id"].s}")) }
        Api.secret("alarms", out.toString()); arm(c)
    }
    /** One alarm at a time: the nearest. Ringing sets the next. */
    fun arm(c: Context) {
        val l = Api.secret("alarms")?.let { J(JSONArray(it)).list } ?: return; val now = System.currentTimeMillis(); val m = c.getSystemService(AlarmManager::class.java); val p = PendingIntent.getBroadcast(c, 7, Intent(c, RemindReceiver::class.java), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val n = l.filter { it["at"].n > now }.minByOrNull { it["at"].n }; if (n == null) m.cancel(p) else m.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, n["at"].n, p)
    }
    fun ring(c: Context) { val now = System.currentTimeMillis(); Api.secret("alarms")?.let { J(JSONArray(it)).list }?.filter { it["at"].n in now - 20 * MIN..now + MIN }?.forEach { if (Notify.fresh("al" + it["id"].s)) Notify.show("al" + it["id"].s.take(23), it["t"].s, it["b"].s, it["h"].s, true) }; arm(c) }
    fun clear(c: Context) { Api.secret("alarms", null); c.getSystemService(AlarmManager::class.java).cancel(PendingIntent.getBroadcast(c, 7, Intent(c, RemindReceiver::class.java), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)); WorkManager.getInstance(c).cancelUniqueWork("look") }
}
class RemindReceiver : BroadcastReceiver() { override fun onReceive(c: Context, i: Intent) = Remind.ring(c) }
class BootReceiver : BroadcastReceiver() { override fun onReceive(c: Context, i: Intent) { if (Api.signedIn) { Remind.arm(c); Notify.schedule(c) } } }

/** Instant push. The phone's address goes to the server with the session, and leaves with it. */
object Push {
    val able get() = BuildConfig.FCM_APP.isNotEmpty()
    var live: Boolean get() = Api.plain.getBoolean("push", false); set(v) { Api.plain.edit().putBoolean("push", v).apply() }
    fun start(c: Context) { if (able && FirebaseApp.getApps(c).isEmpty()) FirebaseApp.initializeApp(c, FirebaseOptions.Builder().setApplicationId(BuildConfig.FCM_APP).setApiKey(BuildConfig.FCM_KEY).setProjectId(BuildConfig.FCM_PROJECT).setGcmSenderId(BuildConfig.FCM_SENDER).build()) }
    fun on() { if (able && Api.signedIn) FirebaseMessaging.getInstance().token.addOnSuccessListener { t -> App.scope.launch { send(t) } } }
    suspend fun send(t: String) { live = runCatching { Api.post("/push/app", obj("platform" to "android", "token" to t)) }.isSuccess }
    suspend fun off() { if (live) runCatching { Api.post("/push/app/off") }; live = false }
}
class PushService : FirebaseMessagingService() {
    override fun onNewToken(t: String) { if (Api.signedIn) runBlocking { Push.send(t) } }
    override fun onMessageReceived(m: RemoteMessage) { val d = m.data; val id = d["id"] ?: return; if (Api.signedIn && Notify.fresh(id)) Notify.show(id, d["t"] ?: return, d["b"] ?: "", d["u"] ?: "/app/notices", d["k"] == "halaqa"); if (App.me != null) App.refresh("/notices", App.home) }
}
