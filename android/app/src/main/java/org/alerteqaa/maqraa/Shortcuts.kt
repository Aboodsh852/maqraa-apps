package org.alerteqaa.maqraa

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex

// ───── «اختصاراتك»: four tools he chooses himself, one touch from his first page ─────
/** A tool under the short name it bears on a circle. */
class Tool(val key: String, val icon: String, val t: String, val h: String)
/** The very doors of [doorsOf], each with the same drawing: what is in one list is in the other. [home]: what his first page knows; before it is known nothing is left out. */
fun toolsOf(me: Me, home: J? = App.data[App.home]): List<Tool> = when {
    me.student -> listOfNotNull(Tool("mushaf", "mushaf", "المصحف", "/app/mushaf"), Tool("voice", "voice", g("سجّل صوتك", "سجّلي صوتك"), "/app/voice"), Tool("find", "search", g("ابحث", "ابحثي"), "/app/find"), Tool("challenge", "tiles", "تحدّي الحفظ", "/app/challenge"), if (Ear.able) Tool("recite", "mic", "المُسمِّع", "/app/recite") else null, Tool("practice", "phones", "مدرّب الحفظ", "/app/practice"), Tool("review", "swap", "المراجعة", "/app/review"), Tool("words", "ear", "كلماتك", "/app/words"),
        Tool("khatma", "day", "ختمتك", "/app/khatma"), Tool("path", "path", "مسيرتك", "/app/path"), Tool("notebook", "bookmark", "دفترك", "/app/notebook"), Tool("mirror", "eye", "مرآة التلاوة", "/app/mirror"), Tool("season", "spark", "حصاد الشهر", "/app/season"), Tool("ready", "phone", "هل هاتفي جاهز؟", "/app/ready"), Tool("month", "table", "تقرير الشهر", "/app/month"), Tool("quiz", "star", "اختبر نفسك", "/app/quiz"), Tool("train", "bolt", "تدريب اليوم", "/app/train"))
    me.sheikh -> listOfNotNull(Tool("hours", "clock", "أوقاتي", "/app/hours"), Tool("questions", "talk", "الأسئلة", "/app/questions"), Tool("announce", "horn", g("رسالةٌ لهم", "رسالةٌ لهنّ"), "/app/announce"), Tool("mushaf", "mushaf", "المصحف", "/app/mushaf"), Tool("log", "table", "سجلّ اللقاءات", "/app/log"), Tool("lessons", "bookmark", "الفوائد", "/app/lessons"), Tool("letters", "send", "رسائل جاهزة", "/app/letters"), if (home == null || home["halaqat"].list.any { it["kind"].s == "ijazah" }) Tool("isnad", "star", "الختمات", "/app/isnad") else null,
        Tool("find", "search", g("ابحث", "ابحثي"), "/app/find"), Tool("season", "spark", "حصاد الشهر", "/app/season"), Tool("khatma", "day", "ختمتك", "/app/khatma"), Tool("challenge", "tiles", "تحدّي الحفظ", "/app/challenge"), Tool("ready", "phones", "هل هاتفي جاهز؟", "/app/ready"))
    else -> listOf(Tool("report", "chart", "نبض المقرأة", "/app/report"), Tool("announce", "horn", "الرسائل", "/app/announce"), Tool("people", "people", "الناس", "/app/people"), Tool("board", "table", "لوحة اليوم", "/app/board"), Tool("letters", "send", "رسائل جاهزة", "/app/letters"), Tool("deck", "bolt", "ما ينتظر قرارك", "/app/deck"), Tool("automation", "swap", "العمل التلقائي", "/app/automation"), Tool("mushaf", "mushaf", "المصحف", "/app/mushaf"), Tool("find", "search", g("ابحث", "ابحثي"), "/app/find")) }
/** What each has chosen. It stays on the phone, under his own number, and is forgotten when he signs out. */
object Handy {
    private var turn by mutableIntStateOf(0); private val FIRST = mapOf("student" to "mushaf,voice,find,challenge", "supervisor" to "hours,questions,announce,mushaf", "admin" to "report,announce,people,board")
    private fun key(me: Me) = "tools.${me.role}.${me.code}"
    /** Always four seats, and nothing in the one he left empty. [fresh]: his very first days, when the trainer serves him more than his own recordings; what he has chosen himself always stands. */
    fun of(me: Me, fresh: Boolean = false): List<String> { turn; val l = (Api.plain.getString(key(me), null) ?: (if (fresh && me.student) "mushaf,practice,find,challenge" else FIRST[me.role]) ?: "").split(','); return List(4) { l.getOrElse(it) { "" } } }
    fun save(me: Me, l: List<String>) { Api.plain.edit().putString(key(me), l.joinToString(",")).apply(); turn++ }
    fun clear() { val e = Api.plain.edit(); Api.plain.all.keys.filter { it.startsWith("tools.") }.forEach { e.remove(it) }; e.apply(); turn++ }
}
/** The four on a first page. [fresh]: he has no sheikh yet. */
@Composable fun Shortcuts(title: String, fresh: Boolean = false, badge: (String) -> Int = { 0 }) { val me = App.me ?: return; var open by remember { mutableStateOf(false) }; val all = toolsOf(me); val l = Handy.of(me, fresh).mapNotNull { k -> all.firstOrNull { it.key == k } }.distinctBy { it.key }; val hold = { open = true }
    Heading(title, "كلّ الأدوات", "كلّ ما في المقرأة، مرتّبًا") { Nav.go("/app/more") }
    if (l.isEmpty()) Box(Modifier.padding(top = 14.dp)) { Btn(g("اختر اختصاراتك", "اختاري اختصاراتك"), Look.Soft, "grid") { open = true } }
    else if (rememberBig() > 1.5f) Column(Modifier.padding(top = 14.dp), Arrangement.spacedBy(14.dp)) { l.chunked(2).forEachIndexed { r, row -> Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp)) { row.forEachIndexed { i, x -> One(x, (r * 2 + i) % 2 == 1, badge(x.key), Modifier.weight(1f), true, hold) }; if (row.size == 1) Spacer(Modifier.weight(1f)) } } }
    else Row(Modifier.padding(top = 14.dp).fillMaxWidth(), if (l.size == 4) Arrangement.SpaceBetween else Arrangement.spacedBy(12.dp)) { l.forEachIndexed { i, x -> One(x, i % 2 == 1, badge(x.key), Modifier.width(76.dp), false, hold) } }
    if (open) ToolsSheet(fresh) { open = false } }
@Composable private fun One(x: Tool, green: Boolean, n: Int, m: Modifier, beside: Boolean, hold: () -> Unit) = Orb(x.icon, x.t, 62.dp, SolidColor(if (green) Wash else SkyTint), if (green) Settled else Purple, m, beside = beside, badge = n, hold = hold) { Nav.go(x.h) }

/** The chooser: the four in a tray, the rest below. A touch brings one in or sends it out, and a long touch carries it to another seat. */
@Composable fun ToolsSheet(fresh: Boolean = false, close: () -> Unit) { val me = App.me ?: return; val all = toolsOf(me); var l by remember { mutableStateOf(Handy.of(me, fresh).map { k -> if (all.any { it.key == k }) k else "" }) }; val tap = rememberTap(); var held by remember { mutableStateOf("") }; var dx by remember { mutableFloatStateOf(0f) }; var seat by remember { mutableIntStateOf(1) }
    fun put(x: List<String>) { tap(); l = x; Handy.save(me, x) }
    fun swap(k: String, to: Int) { val at = l.indexOf(k); if (at >= 0 && to in 0..3 && to != at) put(l.toMutableList().also { it[at] = it[to]; it[to] = k }) }
    Sheet("اختصاراتك", "أربعٌ تبقى قريبةً منك. ${g("المس لتضيف أو تُزيل", "المسي لتضيفي أو تُزيلي")}", close) {
        Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(30.dp)).background(Tint).onSizeChanged { seat = maxOf(1, it.width / 4) }.padding(top = 18.dp, bottom = 16.dp)) { l.forEachIndexed { i, k -> key(k.ifEmpty { "seat$i" }) { val x = all.firstOrNull { it.key == k }
            if (x == null) Box(Modifier.weight(1f), Alignment.TopCenter) { val c = if (Shade.night) Color(0xFF6A5DB5) else Color(0xFFB8B0E3); Canvas(Modifier.size(60.dp)) { drawCircle(c, size.minDimension / 2 - 1.dp.toPx(), style = Stroke(1.6.dp.toPx(), cap = StrokeCap.Round, pathEffect = PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 6.dp.toPx())))) } }
            else { val src = remember { MutableInteractionSource() }; Column(Modifier.weight(1f).zIndex(if (held == k) 1f else 0f).graphicsLayer { translationX = if (held == k) dx else 0f }.press(src, .95f).clickable(src, null, onClickLabel = g("أزلها", "أزيليها"), role = Role.Button) { put(l.map { if (it == k) "" else it }) }
                .semantics { customActions = listOf(CustomAccessibilityAction("قدّمها") { swap(k, l.indexOf(k) - 1); true }, CustomAccessibilityAction("أخّرها") { swap(k, l.indexOf(k) + 1); true }) }
                .pointerInput(k) { detectDragGesturesAfterLongPress(onDragStart = { held = k; dx = 0f; tap() }, onDragEnd = { held = "" }, onDragCancel = { held = "" }) { c, go -> c.consume(); dx += go.x; val at = l.indexOf(k); val to = if (dx < -seat / 2f) at + 1 else if (dx > seat / 2f) at - 1 else at; if (to != at && to in 0..3) { dx += if (to > at) seat else -seat; swap(k, to) } } }, Arrangement.spacedBy(7.dp), Alignment.CenterHorizontally) {
                Box { Box(Modifier.size(60.dp).soft(30.dp, Cast, .26f, 16.dp, 8.dp).clip(CircleShape).background(PurpleFill), Alignment.Center) { Icon(x.icon, 25.dp, Color.White, 1.9f) }; Box(Modifier.align(Alignment.TopStart).offset(x = (-3).dp, y = (-3).dp).size(22.dp).clip(CircleShape).background(Paper), Alignment.Center) { Icon("minus", 13.dp, Purple, 3f) } }
                Txt(x.t, face(13f, 18f, FontWeight.Medium), align = TextAlign.Center, lines = 2, modifier = Modifier.padding(horizontal = 3.dp)) } } } } }
        Spacer(Modifier.height(4.dp)); Txt("كلّ الأدوات", face(17f, 26f, FontWeight.Bold)); val fill = SolidColor(Tint)
        all.filter { it.key !in l }.chunked(4).forEach { row -> Row(Modifier.fillMaxWidth().padding(top = 2.dp, bottom = 3.dp)) { row.forEach { x -> Orb(x.icon, x.t, 56.dp, fill, Purple, Modifier.weight(1f), 23.dp, gap = 7.dp) { val at = l.indexOf(""); put(l.toMutableList().also { it[if (at >= 0) at else 3] = x.key }) } }; repeat(4 - row.size) { Spacer(Modifier.weight(1f)) } } }
        Spacer(Modifier.height(4.dp)); Btn("تمّ") { close() }; if (Nav.here != "/app/more") Line("كلّ الأدوات بشرحها", icon = "list", act = { close(); Nav.go("/app/more") })
    } }
