package org.alerteqaa.maqraa

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch

// ───── «أنجزها»: everything waiting for a decision, one card at a time, the best answer already chosen ─────
/** [yes] is the suggested answer; [choices] when there are several; [writes] when it wants words. [safe]: may be done with all the others in one touch. */
class Decision(val key: String, val icon: String, val who: String, val f: Boolean, val sort: String, val title: String, val body: String = "", val yes: String = "", val act: (suspend (String) -> Unit)? = null, val no: String = "", val deny: (suspend () -> Unit)? = null, val choices: List<Pair<String, suspend () -> Unit>> = emptyList(), val writes: String = "", val ready: List<String> = emptyList(), val href: String = "", val safe: Boolean = false)
class Letter(val name: String, val f: Boolean, val phone: String, val text: String)

fun sheikhDecisions(d: J, plans: J?, asks: J?, now: Long): List<Decision> { val out = ArrayList<Decision>(); val pairs = d["halaqat"].list; val f = App.me?.f == true
    pairs.filter { it["swap"].orNull != null }.forEach { h -> val s = h["swap"]; out += Decision("sw" + s["id"].s, "swap", h["student"]["name"].s, f, g("يطلب موعدًا آخر", "تطلب موعدًا آخر"), timesText(s["times"].times), "بدل: ${timesText(h["times"].times)}${if (s["note"].yes) "\n«${s["note"].s}»" else ""}", g("اعتمده", "اعتمديه"), { Api.post("/supervisor/swaps/${s["id"].s}", obj("ok" to true)) }, "لا يناسبني", { Api.post("/supervisor/swaps/${s["id"].s}", obj("ok" to false)) }) }
    agenda(pairs, now - 3 * DAY, now, now, d["met"].list, d["excuses"].list).filter { it.met?.get("unrated")?.yes == true }.forEach { x -> val t = x.met!!["unrated"].s; out += Decision("ra$t", "star", x.h["student"]["name"].s, f, "بلا تقدير", g("كيف كانت قراءته؟", "كيف كانت قراءتها؟"), "لقاء ${whenText(x.at, now)}", choices = RATING.map { (n, l) -> l to suspend { Api.post("/supervisor/turns/$t", obj("rating" to n)); Unit } }) }
    plans?.get("students")?.list?.forEach { s -> val next = s["next"].span ?: return@forEach; val rev = s["review"].span ?: s["nowReview"].span; if (s["why"].s == "unread" && next == s["now"].span && rev == s["nowReview"].span) return@forEach; val k = kind(s["kind"].s)
        out += Decision("pl" + s["halaqa"].s, "mushaf", s["name"].s, f, (if (f) mapOf("new" to "أوّل وِردٍ لها", "again" to "قدّرتِ لها «تعيد»، فتعيد وِردها", "forward" to "قرأت وِردها، وهذا ما يليه بقدرها") else mapOf("new" to "أوّل وِردٍ له", "again" to "قدّرتَ له «يعيد»، فيعيد وِرده", "forward" to "قرأ وِرده، وهذا ما يليه بقدره")).getOrDefault(s["why"].s, g("وِرده القادم", "وِردها القادم")), spanText(next), if (k.review && rev != null) "ومراجعة: ${spanText(rev)}" else if (s["last"]["rating"].yes) "آخر تقدير: ${RATING[s["last"]["rating"].i]}" else "", g("اعتمده", "اعتمديه"), { Api.post("/supervisor/plans", obj("list" to listOf(obj("halaqa" to s["halaqa"].s, "from" to next.from, "to" to next.to, "review" to if (k.review) rev else null)))) }, href = "/app/plan", safe = true) }
    asks?.get("questions")?.list?.filter { it["answer"].no }?.forEach { q -> out += Decision("qu" + q["id"].s, "talk", q["student"].s, f, "${g("يسألك", "تسألك")}${if (q["s"].yes) " عن ${SURAHS[q["s"].i - 1]} ${ar(q["a"].i)}" else ""}", q["body"].s, whenText(q["at"].n, now), g("أرسل الجواب", "أرسلي الجواب"), { t -> Api.post("/supervisor/questions/${q["id"].s}/answer", obj("answer" to t)) }, writes = "جوابك، بقلمك أو بصوتك", ready = listOf("سؤالٌ حسن، نناقشه في لقائنا القادم إن شاء الله.", "نعم، وهو الصواب.", g("أعد قراءة الموضع، ثم أخبرني بما فهمت.", "أعيدي قراءة الموضع، ثم أخبريني بما فهمت."))) }
    pairs.filter { it["missed"].i >= 2 && !it["student"].no }.forEach { h -> out += Decision("mi" + h["id"].s, "heart", h["student"]["name"].s, f, g("غاب لقاءين متتاليين", "غابت لقاءين متتاليين"), g("أرسل له كلمةً تعيده؟", "أرسلي لها كلمةً تعيدها؟"), "", g("أرسلها", "أرسليها"), { t -> Api.post("/announcements", obj("audience" to "halaqa", "halaqa" to h["id"].s, "title" to g("افتقدناك", "افتقدناكِ"), "body" to t)) }, writes = "كلمتك", ready = listOf(if (f) "السلام عليكم، افتقدناكِ في لقاءاتنا، ونسأل الله أن تكوني بخير. ننتظركِ في موعدكِ القادم." else "السلام عليكم، افتقدناك في لقاءاتنا، ونسأل الله أن تكون بخير. ننتظرك في موعدك القادم.")) }
    return out }
/** The manager's: [mail] collects the invitations to be sent when he is done. */
fun adminDecisions(d: J, reqs: J?, wants: J?, found: Map<String, J>, now: Long, mail: (J) -> Unit): List<Decision> { val out = ArrayList<Decision>()
    fun place(s: J, kind: String) = obj("supervisor" to s["supervisor"].s, "kind" to kind, "duration" to s["duration"].i, "times" to s["times"].times)
    reqs?.get("requests")?.list?.forEach { r -> val s = r["suggest"].orNull; val f = r["gender"].s == "f"; val head = "${audience(r["gender"].s, r["child"].yes)}، ${if (f) "تريد" else "يريد"} ${kind(r["kind"].s).label}"; val note = if (r["note"].yes) "\n«${r["note"].s}»" else ""
        val no: suspend () -> Unit = { Api.post("/admin/requests/${r["id"].s}/decline") }
        if (s != null) out += Decision("rq" + r["id"].s, "inbox", r["name"].s, f, head, timesText(s["times"].times), "${if (s["fit"].yes) (if (f) "يناسب وقتها" else "يناسب وقته") else if (f) "أقرب ما وُجد لها" else "أقرب ما وُجد له"}، مع ${s["name"].s}، ${minutes(s["duration"].i)}$note", if (f) "اقبلها بهذا" else "اقبله بهذا", { mail(Api.post("/admin/requests/${r["id"].s}/accept", obj("place" to place(s, r["kind"].s)))) }, if (f) "اعتذر عنها" else "اعتذر عنه", no, href = "/app/requests", safe = s["fit"].yes)
        else out += Decision("rq" + r["id"].s, "inbox", r["name"].s, f, head, if (r["child"].yes && !r["solo_ok"].yes) (if (f) "ينقصها إذن وليّ أمرها باللقاء الفرديّ" else "ينقصه إذن وليّ أمره باللقاء الفرديّ") else "لا شيخ خاليًا في وقته الآن", note.trim(), if (f) "اقبلها، وتُوضع لاحقًا" else "اقبله، ويُوضع لاحقًا", { mail(Api.post("/admin/requests/${r["id"].s}/accept", obj())) }, if (f) "اعتذر عنها" else "اعتذر عنه", no, href = "/app/requests") }
    wants?.get("wants")?.list?.forEach { w -> val s = w["suggest"].orNull ?: return@forEach; out += Decision("wa" + w["id"].s, "plus", w["name"].s, w["gender"].s == "f", if (w["gender"].s == "f") "تريد ${kind(w["kind"].s).label} مع معلّمتها" else "يريد ${kind(w["kind"].s).label} مع شيخه الحاليّ", timesText(s["times"].times), "مع ${s["name"].s}", "ضعه معه", { Api.post("/admin/halaqat", place(s, w["kind"].s).put("student", w["student"].s)); Api.post("/admin/wants/${w["id"].s}", obj("ok" to true)) }, "اعتذر", { Api.post("/admin/wants/${w["id"].s}", obj("ok" to false)) }, safe = s["fit"].yes) }
    d["unplaced"].list.forEach { u -> val m = found[u["id"].s] ?: return@forEach; out += Decision("un" + u["id"].s, "people", u["name"].s, u["gender"].s == "f", "بلا شيخ", timesText(m["times"].times), "عند ${m["name"].s}، وعنده ${students(m["students"].i)}", "ضعه عنده", { Api.post("/admin/halaqat", obj("student" to u["id"].s, "supervisor" to m["id"].s, "kind" to "hifz", "duration" to m["lesson"].i, "times" to m["times"].times)) }, href = "/app/people/${u["id"].s}", safe = m["fit"].yes) }
    return out }

@Composable fun DeckScreen(home: Query) { val me = App.me ?: return; val d = home.data; val now = remember { System.currentTimeMillis() }; val plans = if (me.sheikh) query("/supervisor/plans") else null; val asks = if (me.sheikh) query("/supervisor/questions") else null; val reqs = if (me.admin) query("/admin/requests") else null; val wants = if (me.admin) query("/admin/wants") else null; val mail = remember { mutableStateListOf<J>() }; var post by remember { mutableStateOf(false) }
    val found by produceState<Map<String, J>?>(if (me.admin) null else emptyMap(), d != null) { if (me.admin && d != null) value = d["unplaced"].list.take(8).mapNotNull { u -> runCatching { Api.get("/admin/match?student=${u["id"].s}&kind=hifz") }.getOrNull()?.takeIf { it["guardian"].yes }?.get("sheikhs")?.list?.firstOrNull { !it["other"].yes && it["times"].list.isNotEmpty() }?.let { u["id"].s to it } }.toMap() }
    val wait = d == null || found == null || (plans != null && plans.data == null && plans.error == null) || (asks != null && asks.data == null && asks.error == null) || (wants != null && wants.data == null && wants.error == null) || (reqs != null && reqs.data == null && reqs.error == null); if (wait) { PageOf(home.load, sky = waiting(home.error)) { }; return }
    val all = remember { mutableStateListOf<Decision>().also { it += if (me.sheikh) sheikhDecisions(d!!, plans?.data, asks?.data, now) else adminDecisions(d!!, reqs?.data, wants?.data, found!!, now) { x -> mail += x } } }; val total = remember { all.size }; var did by remember { mutableIntStateOf(0) }; var later by remember { mutableIntStateOf(0) }; val began = remember { System.currentTimeMillis() }; var bulk by remember { mutableStateOf<Pair<Int, Int>?>(null) }; val scope = rememberCoroutineScope(); val tap = rememberTap()
    fun over() { App.refresh(App.home, if (me.sheikh) "/supervisor/plans" else "/admin/requests") }
    val letters = @Composable { if (post) Courier("أرسل دعواتهم", mail.map { x -> Letter(x["name"].s, x["gender"].s == "f", x["phone"].s, inviteText(x)) }) { post = false; mail.clear(); Nav.back() } }
    if (all.isEmpty()) { val home2 = "إلى ${if (me.admin) "نظرتي" else "يومي"}"; PageOf(sky = Low(deckSay(did, total), if (did > 0) "في ${stopwatch(System.currentTimeMillis() - began)}${if (later > 0) "، وبقي ${ar(later)} لوقتٍ آخر" else "، ولم يبق شيء"}" else "حين يجدّ ما يحتاج قرارك تجده هنا", seat = if (mail.isNotEmpty()) deed("أرسل ${count(mail.size, "الدعوة", "الدعوتين", "دعوات", "دعوة")}", "send") { post = true } else deed(home2, if (me.admin) "grid" else "day") { Nav.back() })) { one { Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(16.dp), Alignment.CenterHorizontally) { Joy { Box(Modifier.size(180.dp), Alignment.Center) { Done(108.dp) } }; if (mail.isNotEmpty()) InkLink(home2) { Nav.back() } } } }; letters(); return }
    val top = all.first(); val x = remember(top.key) { Animatable(0f) }; var words by remember(top.key) { mutableStateOf(top.ready.firstOrNull() ?: "") }; val w = work(); var sure by remember(top.key) { mutableStateOf(false) }; val seen = remember { Api.plain.getInt("deckhint", 0) }; var gone by remember(top.key) { mutableStateOf(false) }
    // a card is decided once: a second touch while it leaves, or while the answer is on its way, does nothing; and if no answer came it goes back to its place
    fun back() { scope.launch { x.animateTo(0f, spring(.6f, 380f)) } }
    fun away(to: Float, then: () -> Unit) { if (gone) return; gone = true; tap(); Api.plain.edit().putInt("deckhint", minOf(9, seen + did + later + 1)).apply(); scope.launch { x.animateTo(to, tween(230)); then(); all.remove(top); if (all.isEmpty()) over() } }
    fun run(job: suspend () -> Unit) { if (w.busy || gone || bulk != null) return; w.run("", { did++; away(1500f) { } }) { try { job() } catch (e: Exception) { back(); throw e } } }
    fun put() { if (w.busy || gone || bulk != null) { if (!gone) back(); return }; later++; away(-1500f) { } }
    val safe = all.filter { it.safe }; fun whole() { if (w.busy || gone || bulk != null) return; scope.launch { bulk = 0 to safe.size; safe.forEachIndexed { i, s -> try { s.act?.invoke(""); all.remove(s); did++ } catch (e: Exception) { App.tell("${s.who}: ${say(e)}", true) }; bulk = i + 1 to safe.size }; bulk = null; if (all.isEmpty()) over() } }
    val here = LocalHere.current; Lights(here, true); App.tick; val hour = Sky.now; val density = LocalDensity.current; var foot by remember { mutableIntStateOf(0) }; val at = total - all.size
    BoxWithConstraints(Modifier.fillMaxSize()) { val t = WindowInsets.statusBars.asPaddingValues().calculateTopPadding().value; val ball = if (maxWidth < 600.dp && maxHeight < 700.dp) 72f else 92f; val p = remember(maxWidth, maxHeight, t, ball) { LowPlan(maxWidth.value, maxHeight.value, t, 0f, 30f, ball) }; val px = density.density; val wide = maxWidth
        val ime = WindowInsets.ime; val typing by remember(ime, density) { derivedStateOf { ime.getBottom(density) > 0 } }; val scroll = rememberScrollState(); LaunchedEffect(top.key) { scroll.scrollTo(0) }
        SkyBack(hour, p.light) { 0f }; Box(Modifier.fillMaxSize().lowRings(p, hour))
        // what comes next stands behind with its shoulders showing, and grows as this one is drawn aside
        if (all.size > 1) Box(Modifier.fillMaxSize().graphicsLayer { val k = minOf(1f, kotlin.math.abs(x.value) / 700f); scaleX = .9f + .1f * k; translationY = -13 * px * (1 - k); alpha = .45f + .55f * k; transformOrigin = TransformOrigin(.5f, 0f) }.drawWithCache { val sheet = seam(size.width, p.d * px, size.height * 1.2f).apply { translate(Offset(0f, p.s * px)) }; val paper = SkyPaper; onDrawBehind { drawPath(sheet, paper) } }) else Box(Modifier.fillMaxSize().drawBehind { drawRect(SkyPaper, Offset(0f, (p.s + p.d + 40) * px)) })
        key(top.key) { Box(Modifier.fillMaxSize().graphicsLayer { translationX = x.value; rotationZ = x.value / 90f; transformOrigin = TransformOrigin(.5f, .6f) }.lowSheet(p, hour, false) { p.s * px }.pointerInput(top.key) { detectHorizontalDragGestures(onDragEnd = { if (x.value > size.width * .32f && top.act != null && top.writes.isEmpty() && top.choices.isEmpty()) run { top.act.invoke("") } else if (x.value < -size.width * .32f) put() else scope.launch { x.animateTo(0f, spring(.6f, 380f)) } }, onDragCancel = { scope.launch { x.animateTo(0f, spring(.6f, 380f)) } }) { c, dx -> c.consume(); scope.launch { x.snapTo(x.value + dx) } } }) {
            Column(Modifier.align(Alignment.TopCenter).widthIn(max = 680.dp).fillMaxSize().padding(top = (p.s - ball / 2 - 16).dp, bottom = with(density) { foot.toDp() }).verticalScroll(scroll).padding(24.dp, 16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                faced(top.who, top.f, top.icon, ball).body(); Spacer(Modifier.height(if (p.small) 8.dp else 12.dp)); FaceName(top.who, top.sort, less = p.small); Spacer(Modifier.height(if (p.small) 8.dp else 24.dp)); val long = top.title.length > 60
                Column(Modifier.fillMaxWidth().reach(if (top.href.isNotEmpty()) ({ Nav.go(top.href) }) else null, "افتحه في مكانه").padding(vertical = 4.dp), Arrangement.spacedBy(if (p.small) 4.dp else 8.dp), Alignment.CenterHorizontally) { Txt(top.title, face(if (long) 20f else if (p.small) 22f else 26f, if (long) 31f else if (p.small) 32f else 38f, FontWeight.Bold), align = TextAlign.Center); if (top.body.isNotEmpty()) Txt(top.body, face(15f, 24f), align = TextAlign.Center) } }
            // what is under the foot is there to be rolled to: it fades, and is not cut
            if (scroll.canScrollForward) Box(Modifier.align(Alignment.BottomCenter).padding(bottom = with(density) { foot.toDp() }).fillMaxWidth().height(28.dp).background(Brush.verticalGradient(listOf(SkyPaper.copy(alpha = 0f), SkyPaper)))) } }
        Box(Modifier.padding(horizontal = p.edge.dp).offset(y = p.living.dp).fillMaxWidth().clearAndSetSemantics { contentDescription = "القرار ${ar(at + 1)} من ${ar(total)}" }) { Groups(remember(at, total) { deckSticks(at, total) }) }
        LowBar(p, Low(note = "${ar(at + 1)} من ${ar(total)}"), here, { 0f }, 1e9f, false, null)
        CompositionLocalProvider(LocalPage provides true) { Column(Modifier.align(Alignment.BottomCenter).widthIn(max = minOf(wide, 560.dp)).fillMaxWidth().onSizeChanged { foot = it.height }.imePadding().navigationBarsPadding().padding(24.dp, 8.dp, 24.dp, if (p.small) 8.dp else 14.dp), Arrangement.spacedBy(if (p.small) 8.dp else 12.dp), Alignment.CenterHorizontally) {
            val b = bulk; if (b != null) { Txt("ننفّذ… ${ar(b.first)} من ${ar(b.second)}", face(16.5f, 25f, FontWeight.SemiBold)); Meter(b.first / b.second.toFloat()); return@Column }
            if (top.writes.isNotEmpty()) { Field(top.writes, words, { words = it }, 600, 2); if (top.ready.size > 1) Side { top.ready.forEach { r -> Chip(r.take(26) + if (r.length > 26) "…" else "", words == r) { words = r } } } }
            if (top.choices.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(9.dp)) { top.choices.chunked(2).forEach { r -> Row(horizontalArrangement = Arrangement.spacedBy(9.dp)) { r.forEach { (name, job) -> Btn(name, Look.Soft, on = !w.busy, modifier = Modifier.weight(1f)) { run(job) } } } } }
            else top.act?.let { act -> Btn(if (w.busy) "لحظة…" else top.yes, Look.Go, "check", on = !w.busy && (top.writes.isEmpty() || words.isNotBlank())) { run { act(words) } } }
            // while he writes, the keyboard takes half the screen: only the field and its button stay over it
            if (!typing) Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(9.dp)) { Btn("لاحقًا", Look.Line, modifier = Modifier.weight(1f)) { put() }; top.deny?.let { no -> Btn(if (sure) "${g("أكّد", "أكّدي")}: ${top.no}" else top.no, if (sure) Look.Main else Look.Line, on = !w.busy, modifier = Modifier.weight(1f)) { if (sure) run(no) else sure = true } } }
            if (safe.size > 2 && top.writes.isEmpty()) InkLink("${g("نفّذ", "نفّذي")} المقترح كلّه، ${count(safe.size, "قرار", "قراران", "قرارات", "قرارًا")}", "bolt") { if (!w.busy) whole() }
            if (typing) Unit else if (App.offline) Txt("بلا اتصال، وهذا آخر ما حُفظ", face(13f, 18f), align = TextAlign.Center) else if (seen + did + later < 3 && !(p.small && rememberBig() > 1.15f)) Txt(g("اسحب الصفحة يمينًا لتعتمد، ويسارًا لتؤجّل", "اسحبي الصفحة يمينًا لتعتمدي، ويسارًا لتؤجّلي"), face(13f, 18f), align = TextAlign.Center) } }
    }; letters() }
/** What was done in one sitting. */
fun deckSay(did: Int, total: Int) = if (total == 0) "لا شيء ينتظرك" else if (did == 0) g("تركتها لوقتٍ آخر", "تركتِها لوقتٍ آخر") else "${g("أنجزتَ", "أنجزتِ")} ${many(did, "قرارًا واحدًا", "قرارين", "قرارات", "قرارًا")}"
/** Five strokes for each decision; past twelve they are read as the share that is done. */
fun deckSticks(at: Int, total: Int): List<List<Stick>> = if (total <= 12) List(total) { k -> List(5) { if (k < at) Stick(18f, 2) else if (k == at) Stick(24f, 1) else Stick(10f) } } else { val now = at * 12 / total; List(12) { k -> List(5) { if (k < now) Stick(18f, 2) else if (k == now) Stick(24f, 1) else Stick(10f) } } }

/** Letters one after another: a touch opens WhatsApp with the words written, and back here the next one is ready. */
@Composable fun Courier(title: String, l: List<Letter>, close: () -> Unit) { val c = LocalContext.current; var i by remember { mutableIntStateOf(0) }; val x = l.getOrNull(i)
    Sheet(title, "تُكتب الرسالة عنك، وتضغط أنت «إرسال» في واتساب", close) { if (l.size > 1) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(11.dp)) { Box(Modifier.weight(1f)) { Meter(i / l.size.toFloat()) }; Txt("${ar(minOf(l.size, i + 1))} من ${ar(l.size)}", T.titleSmall) }
        if (x == null) { Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) { Joy { Box(Modifier.size(130.dp), Alignment.Center) { Done(84.dp) } }; Txt("فُتحت لك كلّها", T.titleLarge) }; Btn("تمّ", Look.Go, act = close) }
        else { Line(x.name, if (x.phone.isEmpty()) "لا رقم له، فاختر كيف ترسلها" else x.phone, ava = x.name, f = x.f); Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(24.dp, 24.dp, 24.dp, 8.dp)).background(Wash).padding(16.dp)) { Txt(x.text) }
            Btn(if (x.phone.isEmpty()) "أرسلها" else "أرسلها إلى ${callName(x.name)} على واتساب", Look.Go, "send") { if (x.phone.isEmpty()) share(c, x.text) else whatsapp(c, x.phone, x.text); i++ }; Two({ m -> Btn("انسخها", Look.Soft, "copy", small = true, modifier = m) { copy(c, x.text) } }, { m -> Btn("تخطَّه", Look.Soft, small = true, modifier = m) { i++ } }) } } }
