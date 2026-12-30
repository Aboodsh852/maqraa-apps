package org.alerteqaa.maqraa

import android.Manifest
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.CalendarContract
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.text.Layout
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.text.TextUtils
import android.widget.RemoteViews
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.vector.PathParser
import androidx.core.content.ContextCompat
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.content.res.ResourcesCompat
import androidx.core.graphics.drawable.IconCompat
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import kotlin.math.max
import kotlin.math.min

/** What was kept for the widgets, told at this hour, though the app was not opened since: a meeting that has gone by gives its place to the one after it, and what was done yesterday is not today's. */
fun cardAt(d: J, now: Long): J { val l = d["line"].list; val student = d["role"].s == "student"; var x = d
    if (l.isNotEmpty()) { val m = l.firstOrNull { it["end"].n > now }; x = x.with("at", m?.get("at")?.n ?: 0L).with("id", m?.get("id")?.s).with("who", m?.get("who")?.s); if (!student) x = x.with("wird", m?.get("wird")?.s) } else if (d["at"].n > 0 && d["at"].n < now - 2 * HOUR) x = x.with("at", 0L)
    if (d["day"].yes && d["day"].n != amman(now)) x = x.with("done", 0).with("all", if (student) d["all"].i else l.count { amman(it["at"].n) == amman(now) })
    return x }
/** What the maqraa shows outside its own window: on the home screen, in the phone's calendar, under the icon and in the quick settings. */
object Outside {
    private lateinit var c: Context; fun start(x: Context) { c = x.applicationContext }
    val card: J get() = cardAt(J(runCatching { JSONObject(Api.secret("outside") ?: "{}") }.getOrDefault(JSONObject())), System.currentTimeMillis())
    /** From the last known home page: called whenever it changes. */
    fun keep(home: J, me: Me) { if (!::c.isInitialized) return; val now = System.currentTimeMillis(); val pairs = home["halaqat"].list; val sorry = if (me.student) pairs.flatMap { h -> h["excused"].list.map { J(obj("halaqa" to h["id"].s, "at" to it.n)) } } else home["excuses"].list
        val l = agenda(pairs, now - 30 * MIN, now + 14 * DAY, now, if (me.student) emptyList() else home["met"].list, sorry).filter { it.open }; val x = l.firstOrNull(); val steps = if (me.student) stepsOf(home, App.data["/student/progress"]) else emptyList(); val day = agenda(pairs, midnight(now), midnight(now) + DAY, now, home["met"].list, sorry)
        Api.secret("outside", obj("role" to me.role, "f" to me.f, "at" to (x?.at ?: 0L), "id" to x?.h?.get("id")?.s, "who" to if (me.student) x?.h?.get("supervisor")?.s else x?.h?.get("student")?.get("name")?.s, "wird" to (if (me.student) pairs.filter { it["kind"].s != "tafsir" }.firstNotNullOfOrNull { it["portion"].span } else x?.h?.get("portion")?.span)?.let(::spanText), "done" to if (me.student) steps.count { it.done } else day.count { it.state == "done" || it.state == "away" }, "all" to if (me.student) steps.size else day.count { it.state != "off" }, "run" to home["run"].i,
            "day" to amman(now), "line" to l.take(20).map { m -> obj("at" to m.at, "end" to m.at + max(15, m.h["duration"].i) * MIN, "id" to m.h["id"].s, "who" to if (me.student) m.h["supervisor"].s else m.h["student"]["name"].s, "wird" to if (me.student) null else m.h["portion"].span?.let(::spanText)) }).toString())
        refresh(); shortcuts(me); if (Dates.on && !me.admin) App.scope.launchQuiet { withContext(Dispatchers.IO) { Dates.sync(c, l, me) } } }
    fun refresh() { if (!::c.isInitialized) return; val m = AppWidgetManager.getInstance(c) ?: return; for (k in listOf(MeetWidget::class.java, DayWidget::class.java)) runCatching { val ids = m.getAppWidgetIds(ComponentName(c, k)); if (ids.isNotEmpty()) c.sendBroadcast(Intent(c, k).setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE).putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)) }; if (Build.VERSION.SDK_INT >= 24) runCatching { TileService.requestListeningState(c, ComponentName(c, MeetTile::class.java)) } }
    fun clear() { if (!::c.isInitialized) return; Api.secret("outside", null); refresh(); runCatching { ShortcutManagerCompat.removeAllDynamicShortcuts(c) }; App.scope.launchQuiet { withContext(Dispatchers.IO) { Dates.drop(c) } } }
    /** Held under the icon: straight to what is needed most. */
    private fun shortcuts(me: Me) = runCatching { val l = if (me.student) listOf(listOf("live", "ادخل لقائي", "/app/live"), listOf("play", "جلسة اليوم", "/app/session"), listOf("mic", "سمّع لي", "/app/recite"), listOf("mushaf", "المصحف", "/app/mushaf")) else if (me.sheikh) listOf(listOf("live", "ابدأ اللقاء", "/app/live"), listOf("bolt", "ما ينتظرني", "/app/deck"), listOf("calendar", "التقويم", "/app/calendar"), listOf("people", "طلابي", "/app/students")) else listOf(listOf("bolt", "ما ينتظرني", "/app/deck"), listOf("inbox", "الطلبات", "/app/requests"), listOf("chart", "نبض المقرأة", "/app/report"), listOf("people", "الناس", "/app/people"))
        ShortcutManagerCompat.setDynamicShortcuts(c, l.mapIndexed { i, (icon, t, h) -> ShortcutInfoCompat.Builder(c, h).setShortLabel(t).setIcon(IconCompat.createWithAdaptiveBitmap(sign(icon))).setIntent(Intent(c, MainActivity::class.java).setAction(Intent.ACTION_VIEW).setData(Uri.parse("maqraa://open$h"))).setRank(i).build() }) }
    private fun sign(name: String): Bitmap { val b = Bitmap.createBitmap(216, 216, Bitmap.Config.ARGB_8888); val g = Canvas(b); g.drawColor(0xFFF1EDFC.toInt()); val p = PathParser().parsePathString(ICONS[name] ?: EXTRA[name] ?: "").toPath().asAndroidPath(); g.translate(66f, 66f); g.scale(3.5f, 3.5f); g.drawPath(p, Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeWidth = 1.9f; strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND; color = 0xFF4A3E97.toInt() }); return b }
}

// ───── Widgets: drawn as pictures, in the app's own letters and colours ─────
class Brush_(private val c: Context, w: Int, h: Int) { val b: Bitmap = Bitmap.createBitmap(max(1, w), max(1, h), Bitmap.Config.ARGB_8888); val g = Canvas(b); val k = c.resources.displayMetrics.density; val w = w / k; val h = h / k; init { g.scale(k, k) }
    private fun face(id: Int): Typeface = runCatching { ResourcesCompat.getFont(c, id) }.getOrNull() ?: Typeface.DEFAULT; private val bold = face(R.font.plex_bold); private val semi = face(R.font.plex_semibold); private val plain = face(R.font.plex_regular)
    /** Written from the right edge [x]; returns where the next line may begin. */
    fun say(t: String, x: Float, y: Float, wide: Float, size: Float, color: Int, weight: Int = 1, lines: Int = 1): Float { val p = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { typeface = if (weight == 2) bold else if (weight == 1) semi else plain; textSize = size; this.color = color }; val l = StaticLayout.Builder.obtain(t, 0, t.length, p, max(1f, wide).toInt()).setAlignment(Layout.Alignment.ALIGN_NORMAL).setTextDirection(TextDirectionHeuristics.RTL).setMaxLines(lines).setEllipsize(TextUtils.TruncateAt.END).setIncludePad(false).build(); g.save(); g.translate(x - wide, y); l.draw(g); g.restore(); return y + l.height }
    fun night(r: Float) { val q = Paint(Paint.ANTI_ALIAS_FLAG); val e = RectF(0f, 0f, w, h); q.shader = LinearGradient(w, 0f, 0f, h, intArrayOf(0xFF5B4DB1.toInt(), 0xFF4A3E97.toInt(), 0xFF3C317F.toInt()), null, Shader.TileMode.CLAMP); g.drawRoundRect(e, r, r, q); q.shader = RadialGradient(0f, h, max(1f, w * .6f), 0x735FAA43, 0x005FAA43, Shader.TileMode.CLAMP); g.drawRoundRect(e, r, r, q); q.shader = RadialGradient(w * .94f, 0f, max(1f, w * .7f), 0xFF7C6FD2.toInt(), 0x007C6FD2, Shader.TileMode.CLAMP); g.drawRoundRect(e, r, r, q) }
    fun paper(r: Float) { val q = Paint(Paint.ANTI_ALIAS_FLAG); q.shader = LinearGradient(w, 0f, 0f, h, intArrayOf(0xFFFFFFFF.toInt(), 0xFFF4F0FE.toInt(), 0xFFE8F5E1.toInt()), null, Shader.TileMode.CLAMP); g.drawRoundRect(RectF(0f, 0f, w, h), r, r, q) }
    fun ring(x: Float, y: Float, r: Float, weight: Float, v: Float, on: Int, off: Int) { val q = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeWidth = weight; strokeCap = Paint.Cap.ROUND; color = off }; g.drawCircle(x, y, r, q); if (v > 0) { q.color = on; g.drawArc(RectF(x - r, y - r, x + r, y + r), -90f, -360f * min(1f, v), false, q) } }
    /** One of the landing's seated figures, its foot at ([x], [y]). */
    fun figure(name: String, x: Float, y: Float, s: Float) { val d = Arts.of(c, name) ?: return; g.save(); g.translate(x, y); g.scale(s, s); val q = Paint(Paint.ANTI_ALIAS_FLAG); for (z in d.l) { z.fill?.let { q.style = Paint.Style.FILL; q.color = it.toArgb(); q.alpha = (z.a * 255).toInt(); g.drawPath(z.path.asAndroidPath(), q) }; z.ink?.let { q.style = Paint.Style.STROKE; q.strokeWidth = z.w; q.strokeCap = Paint.Cap.ROUND; q.strokeJoin = Paint.Join.ROUND; q.color = it.toArgb(); q.alpha = (z.a * 255).toInt(); g.drawPath(z.path.asAndroidPath(), q) } }; g.restore() }
}
/** The next meeting, as wide as it is given. */
fun meetPicture(c: Context, w: Int, h: Int): Bitmap { val d = Outside.card; val f = d["f"].yes; val p = Brush_(c, w, h); val white = 0xFFFFFFFF.toInt(); val mild = 0xD9FFFFFF.toInt(); val leaf = 0xFFB7E3A2.toInt(); p.night(26f); val now = System.currentTimeMillis(); val at = d["at"].n; val who = if (d["role"].s == "student") (if (f) "teacher" else "sheikh") else if (f) "woman" else "man"; val wide = p.w > 210; val s = min(.62f, (p.h - 14) / 236f)
    if (wide) { val q = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0x26FFFFFF }; g(p, q, s); p.figure(who, 100 * s + 14, p.h - 13, s) }; val x = p.w - 18; val room = if (wide) p.w - 200 * s - 40 else p.w - 34; Zone.amman = d["role"].s != "student" && d["role"].yes
    var y = p.say(if (at == 0L) "مقرأة الارتقاء" else if (at < now) "لقاؤك الآن" else "لقاؤك القادم", x, 15f, room, 13f, leaf); y = p.say(if (at == 0L) (if (d["role"].no) "افتح المقرأة لترى موعدك" else "لا لقاء قريبًا") else if (wide) whenText(at, now) else day(at, now), x, y + 3, room, if (wide) 21f else 19f, white, 2, if (at == 0L) 2 else 1); if (!wide && at > 0) y = p.say(clock(at), x, y, room, 19f, white, 2)
    if (at > 0) { y = p.say("مع ${d["who"].s}", x, y + 3, room, 13.5f, mild, 0); if (d["wird"].yes && p.h - y > 43) { val t = "الوِرد: ${d["wird"].s}"; val q = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0x2EFFFFFF }; p.g.drawRoundRect(RectF(x - room, p.h - 41, x + 4, p.h - 14), 13f, 13f, q); p.say(t, x - 7, p.h - 37, room - 16, 13f, white) } }; return p.b }
private fun g(p: Brush_, q: Paint, s: Float) = p.g.drawOval(RectF(14f, p.h - 13 - 22 * s, 14 + 200 * s, p.h - 13 + 16 * s), q)
/** The day's ring, and what remains of it. */
fun dayPicture(c: Context, w: Int, h: Int): Bitmap { val d = Outside.card; val p = Brush_(c, w, h); p.paper(26f); val ink = 0xFF4A3E97.toInt(); val leaf = 0xFF5FAA43.toInt(); val all = d["all"].i; val n = d["done"].i; val r = min(p.w * .23f, p.h * .23f); p.ring(p.w - 18 - r, 20 + r, r, r * .26f, if (all == 0) 0f else n / all.toFloat(), leaf, 0xFFE2DAF8.toInt()); val t = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { textSize = r * .62f; color = ink; textAlign = Paint.Align.CENTER; typeface = runCatching { ResourcesCompat.getFont(c, R.font.plex_bold) }.getOrNull() }; p.g.drawText("${ar(n)}/${ar(all)}", p.w - 18 - r, 20 + r + r * .22f, t)
    if (d["run"].i > 1) p.say(count(d["run"].i, "يومٌ", "يومان", "أيّام", "يومًا"), p.w - 2 * r - 30, 20 + r * .7f, p.w - 2 * r - 44, 13f, leaf, 2); val y = p.say(if (d["role"].s == "student" || d["role"].no) (if (all > 0 && n >= all) "أتممت يومك" else "يومك مع القرآن") else "لقاءات اليوم", p.w - 17, p.h - 58, p.w - 32, 15f, ink, 2); p.say(if (d["role"].s == "student") d["wird"].s.ifEmpty { "افتح المصحف" } else if (all == 0) "لا لقاءات اليوم" else "تمّ ${ar(n)} من ${ar(all)}", p.w - 17, y + 1, p.w - 32, 12.5f, ink, 0); return p.b }
abstract class Pictured(private val draw: (Context, Int, Int) -> Bitmap, private val href: String) : AppWidgetProvider() {
    override fun onUpdate(c: Context, m: AppWidgetManager, ids: IntArray) { for (id in ids) runCatching { val o = m.getAppWidgetOptions(id); val k = c.resources.displayMetrics.density; val w = max(o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH), 110); val h = max(o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT), 110); val v = RemoteViews(c.packageName, R.layout.widget); v.setImageViewBitmap(R.id.pic, draw(c, (min(w, 420) * k).toInt(), (min(h, 210) * k).toInt())); v.setOnClickPendingIntent(R.id.pic, Notify.tap(c, if (href == "/app/live" && Outside.card["at"].n - System.currentTimeMillis() > 45 * MIN) "/app" else href)); m.updateAppWidget(id, v) } }
    override fun onAppWidgetOptionsChanged(c: Context, m: AppWidgetManager, id: Int, o: Bundle?) = onUpdate(c, m, intArrayOf(id))
}
class MeetWidget : Pictured(::meetPicture, "/app/live")
class DayWidget : Pictured(::dayPicture, "/app/session")

/** One touch in the quick settings: into the meeting. */
class MeetTile : TileService() {
    override fun onStartListening() { val d = Outside.card; val at = d["at"].n; qsTile?.run { label = "اللقاء"; if (Build.VERSION.SDK_INT >= 29) subtitle = if (at > 0) { Zone.amman = d["role"].s != "student"; whenText(at) } else "لا موعد"; state = if (at > 0 && at - System.currentTimeMillis() < 45 * MIN) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE; updateTile() } }
    @Suppress("DEPRECATION") override fun onClick() { val p = Notify.tap(this, "/app/live"); if (Build.VERSION.SDK_INT >= 34) startActivityAndCollapse(p) else startActivityAndCollapse(Intent(this, MainActivity::class.java).setAction(Intent.ACTION_VIEW).setData(Uri.parse("maqraa://open/app/live")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
}

// ───── The phone's own calendar, kept true by itself ─────
object Dates {
    val need = arrayOf(Manifest.permission.READ_CALENDAR, Manifest.permission.WRITE_CALENDAR); private const val NAME = "مقرأة الارتقاء"
    var on: Boolean get() = Api.plain.getBoolean("dates", false); set(v) { Api.plain.edit().putBoolean("dates", v).apply() }
    private fun may(c: Context) = need.all { ContextCompat.checkSelfPermission(c, it) == PackageManager.PERMISSION_GRANTED }
    private fun ours(u: Uri) = u.buildUpon().appendQueryParameter(CalendarContract.CALLER_IS_SYNCADAPTER, "true").appendQueryParameter(CalendarContract.Calendars.ACCOUNT_NAME, NAME).appendQueryParameter(CalendarContract.Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL).build()
    private fun find(c: Context): Long = c.contentResolver.query(CalendarContract.Calendars.CONTENT_URI, arrayOf(CalendarContract.Calendars._ID), "${CalendarContract.Calendars.ACCOUNT_NAME} = ? AND ${CalendarContract.Calendars.ACCOUNT_TYPE} = ?", arrayOf(NAME, CalendarContract.ACCOUNT_TYPE_LOCAL), null)?.use { if (it.moveToFirst()) it.getLong(0) else -1 } ?: -1
    private fun make(c: Context): Long = c.contentResolver.insert(ours(CalendarContract.Calendars.CONTENT_URI), ContentValues().apply { put(CalendarContract.Calendars.ACCOUNT_NAME, NAME); put(CalendarContract.Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL); put(CalendarContract.Calendars.NAME, NAME); put(CalendarContract.Calendars.CALENDAR_DISPLAY_NAME, NAME); put(CalendarContract.Calendars.CALENDAR_COLOR, 0xFF4A3E97.toInt()); put(CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL, CalendarContract.Calendars.CAL_ACCESS_OWNER); put(CalendarContract.Calendars.OWNER_ACCOUNT, NAME); put(CalendarContract.Calendars.VISIBLE, 1); put(CalendarContract.Calendars.SYNC_EVENTS, 1) })?.let { ContentUris.parseId(it) } ?: -1
    /** What is not in [l] leaves the calendar, what is new enters it, the rest is not touched. */
    fun sync(c: Context, l: List<Meet>, me: Me) { if (!may(c)) return; val id = find(c).let { if (it >= 0) it else make(c) }; if (id < 0) return; val now = System.currentTimeMillis()
        val want = l.filter { it.at > now - HOUR }.associateBy { x -> "${x.at}|${title(x, me)}" }; val have = HashMap<String, Long>()
        c.contentResolver.query(CalendarContract.Events.CONTENT_URI, arrayOf(CalendarContract.Events._ID, CalendarContract.Events.DTSTART, CalendarContract.Events.TITLE), "${CalendarContract.Events.CALENDAR_ID} = ? AND ${CalendarContract.Events.DTSTART} > ?", arrayOf(id.toString(), (now - HOUR).toString()), null)?.use { while (it.moveToNext()) have["${it.getLong(1)}|${it.getString(2)}"] = it.getLong(0) }
        for ((k, e) in have) if (k !in want) c.contentResolver.delete(ours(ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, e)), null, null)
        for ((k, x) in want) if (k !in have) c.contentResolver.insert(ours(CalendarContract.Events.CONTENT_URI), ContentValues().apply { put(CalendarContract.Events.CALENDAR_ID, id); put(CalendarContract.Events.TITLE, title(x, me)); put(CalendarContract.Events.DTSTART, x.at); put(CalendarContract.Events.DTEND, x.at + x.h["duration"].i * MIN); put(CalendarContract.Events.EVENT_TIMEZONE, "Asia/Amman"); put(CalendarContract.Events.DESCRIPTION, (x.h["portion"].span?.let { "الوِرد: ${spanText(it)}\n" } ?: "") + "https://${Api.host}/app/live/${x.h["id"].s}") }) }
    private fun title(x: Meet, me: Me) = if (me.student) "لقاؤك مع ${x.h["supervisor"].s}" else "لقاء ${x.h["student"]["name"].s}"
    fun drop(c: Context) { if (!may(c)) return; val id = find(c); if (id >= 0) runCatching { c.contentResolver.delete(ours(ContentUris.withAppendedId(CalendarContract.Calendars.CONTENT_URI, id)), null, null) } }
}
