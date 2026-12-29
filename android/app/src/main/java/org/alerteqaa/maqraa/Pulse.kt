package org.alerteqaa.maqraa

import android.content.Intent
import android.provider.ContactsContract
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp

// ───── «نبض المقرأة»: one number, why it is so, and what to do about it ─────
private fun word(s: Int) = if (s >= 90) "المقرأة بخيرٍ حال" else if (s >= 75) "حالٌ حسنة، وفيها ما يُصلَح" else if (s >= 55) "تحتاج التفاتة" else "تحتاج عملًا قريبًا"
@Composable fun PulseCard(p: Pulse, act: (() -> Unit)? = null) = Deep { Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(17.dp)) { Ring(p.score / 100f, 108.dp, 11.dp, Color(0xFF93D477)) { Column(horizontalAlignment = Alignment.CenterHorizontally) { Count(p.score, T.headlineMedium, Color.White); Txt("من ١٠٠", T.labelSmall) } }; Column(Modifier.weight(1f), Arrangement.spacedBy(4.dp)) { Txt("نبض المقرأة", T.titleSmall); Txt(word(p.score), T.titleLarge); if (p.seats > 0) Txt("وتتّسع لنحو ${count(p.seats, "طالبٍ آخر", "طالبين آخرين", "طلابٍ آخرين", "طالبًا آخر")}", T.bodySmall) } }
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(9.dp)) { listOf(p.came to "الحضور", p.held to "انعقاد اللقاءات", p.filled to "شغل الأوقات").forEach { (n, t) -> Column(Modifier.weight(1f).clip(RoundedCornerShape(19.dp)).background(Color.White.copy(alpha = .11f)).padding(9.dp, 8.dp), Arrangement.spacedBy(3.dp), Alignment.CenterHorizontally) { Count(n, T.titleLarge, Color.White, "٪"); Meter(n / 100f); Txt(t, T.labelSmall, lines = 1) } } }
    if (act != null) Btn("كلّ الأرقام", Look.Light, "chart", small = true, act = act) }
/** Where the free hours are: the greener, the more room. */
@Composable fun FreeMap(p: Pulse) = Card { Head("أين الأوقات الخالية؟", "الأشدّ خضرةً أوسع، بالساعات في الأسبوع", "map", true); val top = maxOf(60, p.free.values.maxOrNull() ?: 60); Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(5.dp)) { Column(Modifier.width(48.dp), Arrangement.spacedBy(5.dp)) { Txt("", T.labelSmall); listOf("صباحًا", "عصرًا", "مساءً").forEach { Box(Modifier.height(42.dp), Alignment.CenterStart) { Txt(it, T.labelSmall) } } }
    (0..6).forEach { d -> Column(Modifier.weight(1f), Arrangement.spacedBy(5.dp), Alignment.CenterHorizontally) { Txt(DAYS[d].removePrefix("ال").take(4), T.labelSmall, lines = 1); (0..2).forEach { k -> val m = p.free[d to k] ?: 0; val v = m / top.toFloat(); Box(Modifier.fillMaxWidth().height(42.dp).clip(RoundedCornerShape(12.dp)).background(if (m == 0) Tint else lerp(Wash, Leafy, v * .92f)), Alignment.Center) { if (m >= 30) Txt(ar((m + 30) / 60), T.labelMedium, if (v > .5f) Color.White else Purple) } } } } } }
@Composable fun Insights(l: List<Insight>, n: Int = 6) { if (l.isNotEmpty()) Card { Head("ما تقوله الأرقام", "المس أيّها لتعمل فيه", "eye", true); Rows(l.take(n)) { x -> Line(x.t, x.sub, x.icon, act = { Nav.go(x.href) }) } } }

/** Names and numbers pasted, or picked from the phone's contacts: everyone added at once, their invitations ready. */
@Composable fun BulkSheet(first: String, close: () -> Unit, saved: () -> Unit) { val c = LocalContext.current; var t by remember { mutableStateOf(first) }; var who by remember { mutableIntStateOf(0) }; var made by remember { mutableStateOf(listOf<J>()) }; var step by remember { mutableIntStateOf(-1) }; val w = work(); val l = remember(t) { peopleIn(t) }; val bad = remember { mutableStateListOf<String>() }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { r -> r.data?.data?.let { u -> runCatching { c.contentResolver.query(u, arrayOf(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME, ContactsContract.CommonDataKinds.Phone.NUMBER), null, null, null)?.use { q -> if (q.moveToFirst()) t = (t.trim() + "\n" + q.getString(0) + " " + q.getString(1)).trim() } } } }
    if (made.isNotEmpty() && step < 0) { Courier("دعواتهم جاهزة", made.map { x -> Letter(x["name"].s, x["gender"].s == "f", x["phone"].s, inviteText(x)) }) { saved(); close() }; return }
    Sheet("أضِف طلابًا معًا", "سطرٌ لكلّ واحد: الاسم ثم رقمه", close) { Field("الصقهم هنا، أو أملِهم", t, { t = it }, 6000, 5, hint = "أحمد سالم 0791234567"); Btn("من جهات الاتصال", Look.Soft, "people", small = true) { runCatching { pick.launch(Intent(Intent.ACTION_PICK, ContactsContract.CommonDataKinds.Phone.CONTENT_URI)) } }; Seg(listOf(0 to "رجال", 1 to "نساء"), who) { who = it }
        if (l.isNotEmpty()) Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(Tint).padding(14.dp), Arrangement.spacedBy(5.dp)) { Txt("قرأتُ ${count(l.size, "اسمًا واحدًا", "اسمين", "أسماء", "اسمًا")}", T.titleSmall); l.take(8).forEach { (n, p) -> Row(Modifier.fillMaxWidth()) { Txt(n, T.titleSmall, modifier = Modifier.weight(1f), lines = 1); Txt(p.ifEmpty { "بلا رقم" }, T.bodySmall) } }; if (l.size > 8) Txt("و${ar(l.size - 8)} غيرهم", T.bodySmall) }
        if (step >= 0) Meter(step / maxOf(1, l.size).toFloat()); bad.forEach { Alert(it) }; Btn(if (step >= 0) "${ar(step)} من ${ar(l.size)}…" else "أضفهم وجهّز دعواتهم", Look.Go, "check", on = l.isNotEmpty() && !w.busy) { w.run { bad.clear(); val out = ArrayList<J>(); step = 0; for ((n, p) in l) { try { out += Api.post("/admin/people", obj("role" to "student", "name" to n, "gender" to if (who == 0) "m" else "f", "phone" to p, "goal" to "hifz", "prefs" to Prefs().json(), "child" to false)) } catch (e: ApiError) { if (e.status == 401) throw e; bad += "$n: ${say(e)}" }; step++ }; step = -1; made = out } }
        Txt("للصغار نحتاج إذن وليّ الأمر، فأضفهم واحدًا واحدًا.", T.bodySmall) } }
/** «أحمد سالم 0791234567» in every line, whatever stands between them. */
fun peopleIn(t: String): List<Pair<String, String>> = t.lines().mapNotNull { x -> val s = x.map { if (it in '٠'..'٩') '0' + (it - '٠') else it }.joinToString(""); val p = Regex("\\+?[0-9][0-9 \\-()]{6,}").find(s)?.value ?: ""; val n = (if (p.isEmpty()) s else s.replace(p, " ")).replace(Regex("[0-9.،,;:\\-_|\\t()+]+"), " ").replace(Regex("\\s+"), " ").trim(); if (n.length < 2) null else n to p.filter { it.isDigit() || it == '+' } }.distinct().take(60)

/** The month's page for every family: written by itself, sent one after another. */
@Composable fun ReportsSheet(close: () -> Unit) { var kids by remember { mutableStateOf(true) }; val q = query("/admin/people?role=student"); val l = q.data?.get("people")?.list?.filter { it["status"].s == "active" && (!kids || it["child"].yes) } ?: emptyList(); var step by remember { mutableIntStateOf(-1) }; var mail by remember { mutableStateOf<List<Letter>?>(null) }; val w = work()
    mail?.let { m -> Courier("تقارير الشهر", m, close); return }
    Sheet("تقارير الشهر للأهل", "ما قرأه كلٌّ وحضوره وكلمة شيخه، في رسالةٍ واحدة", close) { Seg(listOf(true to "أولياء الصغار", false to "الطلاب كلّهم"), kids) { kids = it }; if (q.data == null) Wait(q.error, q.load) else if (l.isEmpty()) Alert("لا أحد في هذه القائمة.") else { Txt("${students(l.size)}، وتُكتب الرسائل ممّا في السجلّ.", T.titleSmall); if (step >= 0) Meter(step / l.size.toFloat()); Btn(if (step >= 0) "نكتب ${ar(step)} من ${ar(l.size)}…" else "اكتبها كلّها", Look.Go, "edit", on = !w.busy) { w.run { val out = ArrayList<Letter>(); step = 0; for (p in l.take(80)) { runCatching { val m = Api.get("/admin/people/${p["id"].s}/month"); if (m["meetings"].i > 0) { val x = Api.get("/admin/people/${p["id"].s}")["person"]; out += Letter(p["name"].s, p["gender"].s == "f", if (x["child"].yes && x["guardian_phone"].yes) x["guardian_phone"].s else x["phone"].s, "السلام عليكم\n" + monthText(m)) } }; step++ }; step = -1; if (out.isEmpty()) App.tell("لا لقاءات هذا الشهر بعد.", true) else mail = out } } } } }
