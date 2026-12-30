package org.alerteqaa.maqraa

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import kotlinx.coroutines.launch

// ───── «أنجزها»: everything waiting for a decision, one card at a time, the best answer already chosen ─────
/** [yes] is the suggested answer; [choices] when there are several; [writes] when it wants words. [safe]: may be done with all the others in one touch. */
class Decision(val key: String, val icon: String, val who: String, val f: Boolean, val sort: String, val title: String, val body: String = "", val yes: String = "", val act: (suspend (String) -> Unit)? = null, val no: String = "", val deny: (suspend () -> Unit)? = null, val choices: List<Pair<String, suspend () -> Unit>> = emptyList(), val writes: String = "", val ready: List<String> = emptyList(), val href: String = "", val safe: Boolean = false)
class Letter(val name: String, val f: Boolean, val phone: String, val text: String)

fun sheikhDecisions(d: J, plans: J?, asks: J?, now: Long): List<Decision> { val out = ArrayList<Decision>(); val pairs = d["halaqat"].list; val f = App.me?.f == true
    pairs.filter { it["swap"].orNull != null }.forEach { h -> val s = h["swap"]; out += Decision("sw" + s["id"].s, "swap", h["student"]["name"].s, f, "يطلب موعدًا آخر", timesText(s["times"].times), "بدل: ${timesText(h["times"].times)}${if (s["note"].yes) "\n«${s["note"].s}»" else ""}", "اعتمده", { Api.post("/supervisor/swaps/${s["id"].s}", obj("ok" to true)) }, "لا يناسبني", { Api.post("/supervisor/swaps/${s["id"].s}", obj("ok" to false)) }) }
    agenda(pairs, now - 3 * DAY, now, now, d["met"].list, d["excuses"].list).filter { it.met?.get("unrated")?.yes == true }.forEach { x -> val t = x.met!!["unrated"].s; out += Decision("ra$t", "star", x.h["student"]["name"].s, f, "بلا تقدير", "كيف كانت قراءته؟", "لقاء ${whenText(x.at, now)}", choices = RATING.map { (n, l) -> l to suspend { Api.post("/supervisor/turns/$t", obj("rating" to n)); Unit } }) }
    plans?.get("students")?.list?.forEach { s -> val next = s["next"].span ?: return@forEach; val rev = s["review"].span ?: s["nowReview"].span; if (s["why"].s == "unread" && next == s["now"].span && rev == s["nowReview"].span) return@forEach; val k = kind(s["kind"].s)
        out += Decision("pl" + s["halaqa"].s, "mushaf", s["name"].s, f, mapOf("new" to "أوّل وِردٍ له", "again" to "قدّرتَ له «يعيد»، فيعيد وِرده", "forward" to "قرأ وِرده، وهذا ما يليه بقدره", "unread" to "وِرده القادم").getOrDefault(s["why"].s, "وِرده القادم"), spanText(next), if (k.review && rev != null) "ومراجعة: ${spanText(rev)}" else if (s["last"]["rating"].yes) "آخر تقدير: ${RATING[s["last"]["rating"].i]}" else "", "اعتمده", { Api.post("/supervisor/plans", obj("list" to listOf(obj("halaqa" to s["halaqa"].s, "from" to next.from, "to" to next.to, "review" to if (k.review) rev else null)))) }, href = "/app/plan", safe = true) }
    asks?.get("questions")?.list?.filter { it["answer"].no }?.forEach { q -> out += Decision("qu" + q["id"].s, "talk", q["student"].s, f, "يسألك${if (q["s"].yes) " عن ${SURAHS[q["s"].i - 1]} ${ar(q["a"].i)}" else ""}", q["body"].s, whenText(q["at"].n, now), "أرسل الجواب", { t -> Api.post("/supervisor/questions/${q["id"].s}/answer", obj("answer" to t)) }, writes = "جوابك، بقلمك أو بصوتك", ready = listOf("سؤالٌ حسن، نناقشه في لقائنا القادم إن شاء الله.", "نعم، وهو الصواب.", "أعد قراءة الموضع، ثم أخبرني بما فهمت.")) }
    pairs.filter { it["missed"].i >= 2 && !it["student"].no }.forEach { h -> out += Decision("mi" + h["id"].s, "heart", h["student"]["name"].s, f, "غاب لقاءين متتاليين", "أرسل له كلمةً تعيده؟", "", "أرسلها", { t -> Api.post("/announcements", obj("audience" to "halaqa", "halaqa" to h["id"].s, "title" to "افتقدناك", "body" to t)) }, writes = "كلمتك", ready = listOf(if (f) "السلام عليكم، افتقدناكِ في لقاءاتنا، ونسأل الله أن تكوني بخير. ننتظركِ في موعدكِ القادم." else "السلام عليكم، افتقدناك في لقاءاتنا، ونسأل الله أن تكون بخير. ننتظرك في موعدك القادم.")) }
    return out }
/** The manager's: [mail] collects the invitations to be sent when he is done. */
fun adminDecisions(d: J, reqs: J?, wants: J?, found: Map<String, J>, now: Long, mail: (J) -> Unit): List<Decision> { val out = ArrayList<Decision>()
    fun place(s: J, kind: String) = obj("supervisor" to s["supervisor"].s, "kind" to kind, "duration" to s["duration"].i, "times" to s["times"].times)
    reqs?.get("requests")?.list?.forEach { r -> val s = r["suggest"].orNull; val f = r["gender"].s == "f"; val head = "${audience(r["gender"].s, r["child"].yes)}، يريد ${kind(r["kind"].s).label}"; val note = if (r["note"].yes) "\n«${r["note"].s}»" else ""
        val no: suspend () -> Unit = { Api.post("/admin/requests/${r["id"].s}/decline") }
        if (s != null) out += Decision("rq" + r["id"].s, "inbox", r["name"].s, f, head, timesText(s["times"].times), "${if (s["fit"].yes) "يناسب وقته" else "أقرب ما وُجد له"}، مع ${s["name"].s}، ${minutes(s["duration"].i)}$note", "اقبله بهذا", { mail(Api.post("/admin/requests/${r["id"].s}/accept", obj("place" to place(s, r["kind"].s)))) }, "اعتذر عنه", no, href = "/app/requests", safe = s["fit"].yes)
        else out += Decision("rq" + r["id"].s, "inbox", r["name"].s, f, head, if (r["child"].yes && !r["solo_ok"].yes) "ينقصه إذن وليّ أمره باللقاء الفرديّ" else "لا شيخ خاليًا في وقته الآن", note.trim(), "اقبله، ويُوضع لاحقًا", { mail(Api.post("/admin/requests/${r["id"].s}/accept", obj())) }, "اعتذر عنه", no, href = "/app/requests") }
    wants?.get("wants")?.list?.forEach { w -> val s = w["suggest"].orNull ?: return@forEach; out += Decision("wa" + w["id"].s, "plus", w["name"].s, w["gender"].s == "f", "يريد ${kind(w["kind"].s).label} مع شيخه الحاليّ", timesText(s["times"].times), "مع ${s["name"].s}", "ضعه معه", { Api.post("/admin/halaqat", place(s, w["kind"].s).put("student", w["student"].s)); Api.post("/admin/wants/${w["id"].s}", obj("ok" to true)) }, "اعتذر", { Api.post("/admin/wants/${w["id"].s}", obj("ok" to false)) }, safe = s["fit"].yes) }
    d["unplaced"].list.forEach { u -> val m = found[u["id"].s] ?: return@forEach; out += Decision("un" + u["id"].s, "people", u["name"].s, u["gender"].s == "f", "بلا شيخ", timesText(m["times"].times), "عند ${m["name"].s}، وعنده ${students(m["students"].i)}", "ضعه عنده", { Api.post("/admin/halaqat", obj("student" to u["id"].s, "supervisor" to m["id"].s, "kind" to "hifz", "duration" to m["lesson"].i, "times" to m["times"].times)) }, href = "/app/people/${u["id"].s}", safe = m["fit"].yes) }
    return out }

@Composable fun DeckScreen(home: Query) { val me = App.me ?: return; val d = home.data; val now = remember { System.currentTimeMillis() }; val plans = if (me.sheikh) query("/supervisor/plans") else null; val asks = if (me.sheikh) query("/supervisor/questions") else null; val reqs = if (me.admin) query("/admin/requests") else null; val wants = if (me.admin) query("/admin/wants") else null; val mail = remember { mutableStateListOf<J>() }; var post by remember { mutableStateOf(false) }
    val found by produceState<Map<String, J>?>(if (me.admin) null else emptyMap(), d != null) { if (me.admin && d != null) value = d["unplaced"].list.take(8).mapNotNull { u -> runCatching { Api.get("/admin/match?student=${u["id"].s}&kind=hifz") }.getOrNull()?.takeIf { it["guardian"].yes }?.get("sheikhs")?.list?.firstOrNull { !it["other"].yes && it["times"].list.isNotEmpty() }?.let { u["id"].s to it } }.toMap() }
    val wait = d == null || found == null || (plans != null && plans.data == null && plans.error == null) || (asks != null && asks.data == null && asks.error == null) || (wants != null && wants.data == null && wants.error == null) || (reqs != null && reqs.data == null && reqs.error == null); if (wait) { PageOf(home.load) { one { Wait(home.error, home.load) } }; return }
    val all = remember { mutableStateListOf<Decision>().also { it += if (me.sheikh) sheikhDecisions(d!!, plans?.data, asks?.data, now) else adminDecisions(d!!, reqs?.data, wants?.data, found!!, now) { x -> mail += x } } }; val total = remember { all.size }; var did by remember { mutableIntStateOf(0) }; var later by remember { mutableIntStateOf(0) }; val began = remember { System.currentTimeMillis() }; var bulk by remember { mutableStateOf<Pair<Int, Int>?>(null) }; val scope = rememberCoroutineScope(); val tap = rememberTap()
    fun over() { App.refresh(App.home, if (me.sheikh) "/supervisor/plans" else "/admin/requests") }
    val letters = @Composable { if (post) Courier("أرسل دعواتهم", mail.map { x -> Letter(x["name"].s, x["gender"].s == "f", x["phone"].s, inviteText(x)) }) { post = false; mail.clear(); Nav.back() } }
    if (all.isEmpty()) { PageOf { one { Spacer(Modifier.height(18.dp)) }; one { Hero { Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) { Joy { Box(Modifier.size(180.dp), Alignment.Center) { Done(108.dp) } }; Txt(if (total == 0) "لا شيء ينتظرك" else if (did == 0) "تركتها لوقتٍ آخر" else "أنجزت ${count(did, "قرارًا واحدًا", "قرارين", "قرارات", "قرارًا")}", T.headlineMedium, align = TextAlign.Center); Txt(if (did > 0) "في ${stopwatch(System.currentTimeMillis() - began)}${if (later > 0) "، وبقي ${ar(later)} لوقتٍ آخر" else "، ولم يبق شيء"}" else "حين يجدّ ما يحتاج قرارك تجده هنا.", align = TextAlign.Center); if (mail.isNotEmpty()) Btn("أرسل ${count(mail.size, "الدعوة", "الدعوتين", "دعوات", "دعوة")}", Look.Go, "send") { post = true }; Btn("إلى ${if (me.admin) "نظرتي" else "يومي"}", if (mail.isEmpty()) Look.Go else Look.Light) { Nav.back() } } } } }; letters(); return }
    val top = all.first(); val x = remember(top.key) { Animatable(0f) }; var words by remember(top.key) { mutableStateOf(top.ready.firstOrNull() ?: "") }; val w = work(); var sure by remember(top.key) { mutableStateOf(false) }
    fun away(to: Float, then: () -> Unit) { tap(); scope.launch { x.animateTo(to, tween(230)); then(); all.remove(top); if (all.isEmpty()) over() } }
    fun run(job: suspend () -> Unit) { if (w.busy) return; w.run("", { did++; away(1500f) { } }) { job() } }
    val safe = all.filter { it.safe }
    Column(Modifier.fillMaxSize().padding(horizontal = 16.dp), Arrangement.spacedBy(13.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(11.dp)) { Box(Modifier.weight(1f)) { Meter((total - all.size) / total.toFloat()) }; Txt("${ar(total - all.size + 1)} من ${ar(total)}", T.titleSmall) }
        bulk?.let { (a, b) -> Card { Txt("ننفّذ… ${ar(a)} من ${ar(b)}", T.titleMedium); Meter(a / b.toFloat()) } } ?: if (safe.size > 2) Btn("نفّذ المقترح كلّه، ${count(safe.size, "قرار", "قراران", "قرارات", "قرارًا")}", Look.Soft, "bolt", small = true, on = !w.busy) { scope.launch { bulk = 0 to safe.size; safe.forEachIndexed { i, s -> try { s.act?.invoke(""); all.remove(s); did++ } catch (e: Exception) { App.tell("${s.who}: ${say(e)}", true) }; bulk = i + 1 to safe.size }; bulk = null; if (all.isEmpty()) over() } } else Unit
        Box(Modifier.weight(1f).fillMaxWidth()) { all.take(3).reversed().forEach { q -> val i = all.indexOf(q); key(q.key) { val shape = RoundedCornerShape(34.dp)
            Column(Modifier.zIndex((3 - i).toFloat()).fillMaxWidth().fillMaxHeight(.94f).graphicsLayer { if (i == 0) { translationX = x.value; rotationZ = x.value / 60f } else { val s = 1 - i * .05f + (minOf(1f, kotlin.math.abs(x.value) / 700f)) * .05f; scaleX = s; scaleY = s; translationY = (i * 27).dp.toPx(); alpha = if (i == 2) .7f else 1f } }.soft(34.dp, a = .2f).clip(shape).background(Paper).border(1.dp, Hair, shape).then(if (i == 0) Modifier.pointerInput(q.key) { detectHorizontalDragGestures(onDragEnd = { if (x.value > size.width * .32f && q.act != null && q.writes.isEmpty() && q.choices.isEmpty()) run { q.act.invoke("") } else if (x.value < -size.width * .32f) { later++; away(-1500f) { } } else scope.launch { x.animateTo(0f, spring(.6f, 380f)) } }) { c, dx -> c.consume(); scope.launch { x.snapTo(x.value + dx) } } } else Modifier).verticalScroll(rememberScrollState()).padding(22.dp), Arrangement.spacedBy(14.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
                Box { Ava(q.who, q.f, 92.dp); Box(Modifier.align(Alignment.BottomStart).size(36.dp).clip(CircleShape).background(Paper).padding(3.dp).clip(CircleShape).background(Wash), Alignment.Center) { Icon(q.icon, 18.dp, Green) } }
                Column(horizontalAlignment = Alignment.CenterHorizontally) { Txt(q.who, T.headlineMedium, align = TextAlign.Center); Txt(q.sort, align = TextAlign.Center) }
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(26.dp)).background(Tint).then(if (q.href.isNotEmpty()) Modifier.clickable { Nav.go(q.href) } else Modifier).padding(18.dp), Arrangement.spacedBy(5.dp), Alignment.CenterHorizontally) { Txt(q.title, T.headlineSmall, align = TextAlign.Center); if (q.body.isNotEmpty()) Txt(q.body, align = TextAlign.Center) }
                if (i == 0) { if (q.writes.isNotEmpty()) { Field(q.writes, words, { words = it }, 600, 3); if (q.ready.size > 1) Wrap { q.ready.forEach { t -> Chip(t.take(26) + if (t.length > 26) "…" else "", words == t) { words = t } } } }
                    if (q.choices.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(9.dp)) { q.choices.chunked(2).forEach { r -> Row(horizontalArrangement = Arrangement.spacedBy(9.dp)) { r.forEach { (t, job) -> Btn(t, if (t == RATING[4]) Look.Go else Look.Soft, on = !w.busy, modifier = Modifier.weight(1f)) { run(job) } } } } }
                    else q.act?.let { act -> Btn(if (w.busy) "لحظة…" else q.yes, Look.Go, "check", on = !w.busy && (q.writes.isEmpty() || words.isNotBlank())) { run { act(words) } } }
                    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(9.dp)) { Btn("لاحقًا", Look.Light, small = true, modifier = Modifier.weight(1f)) { later++; away(-1500f) { } }; q.deny?.let { no -> Btn(if (sure) "أكّد: ${q.no}" else q.no, if (sure) Look.Main else Look.Light, small = true, on = !w.busy, modifier = Modifier.weight(1f)) { if (sure) run(no) else sure = true } } } }
            } } } }
        Txt("اسحب البطاقة يمينًا لتعتمد، ويسارًا لتؤجّل", T.labelSmall, align = TextAlign.Center, modifier = Modifier.fillMaxWidth().navigationBarsPadding().padding(bottom = 6.dp))
    }; letters() }

/** Letters one after another: a touch opens WhatsApp with the words written, and back here the next one is ready. */
@Composable fun Courier(title: String, l: List<Letter>, close: () -> Unit) { val c = LocalContext.current; var i by remember { mutableIntStateOf(0) }; val x = l.getOrNull(i)
    Sheet(title, "تُكتب الرسالة عنك، وتضغط أنت «إرسال» في واتساب", close) { if (l.size > 1) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(11.dp)) { Box(Modifier.weight(1f)) { Meter(i / l.size.toFloat()) }; Txt("${ar(minOf(l.size, i + 1))} من ${ar(l.size)}", T.titleSmall) }
        if (x == null) { Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) { Joy { Box(Modifier.size(130.dp), Alignment.Center) { Done(84.dp) } }; Txt("فُتحت لك كلّها", T.titleLarge) }; Btn("تمّ", Look.Go, act = close) }
        else { Line(x.name, if (x.phone.isEmpty()) "لا رقم له، فاختر كيف ترسلها" else x.phone, ava = x.name, f = x.f); Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(24.dp, 24.dp, 24.dp, 8.dp)).background(Wash).padding(16.dp)) { Txt(x.text) }
            Btn(if (x.phone.isEmpty()) "أرسلها" else "أرسلها إلى ${callName(x.name)} على واتساب", Look.Go, "send") { if (x.phone.isEmpty()) share(c, x.text) else whatsapp(c, x.phone, x.text); i++ }; Two({ m -> Btn("انسخها", Look.Soft, "copy", small = true, modifier = m) { copy(c, x.text) } }, { m -> Btn("تخطَّه", Look.Soft, small = true, modifier = m) { i++ } }) } } }
