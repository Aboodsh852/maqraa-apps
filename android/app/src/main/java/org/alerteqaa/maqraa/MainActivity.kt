package org.alerteqaa.maqraa

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color as AColor
import android.net.ConnectivityManager
import android.net.Network
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

/** The same addresses as the site, so a notice opens the very screen it speaks of. The apps' own are /app/deck, session, recite, khatma and path. */
object Nav {
    val stack = mutableStateListOf("/app"); val here get() = stack.last(); var page by mutableIntStateOf(0); var link by mutableStateOf(""); var straight = ""; /** What was last looked for in the Quran, there again on the way back. */ var sought = ""; var span: Span? = null; /** A word looked for: the mushaf marks its line. */ var spot by mutableStateOf<Triple<Int, Int, Int>?>(null); var step = ""; var text by mutableStateOf(""); var deeper = true; var asked by mutableStateOf(false)
    val TABS = mapOf("student" to listOf(Tab("/app", "day", "اليوم"), Tab("/app/times", "calendar", "مواعيدي"), Tab("/app/mushaf", "mushaf", "المصحف"), Tab("/app/turns", "voice", "تلاواتي")),
        "supervisor" to listOf(Tab("/app", "day", "يومي"), Tab("/app/calendar", "calendar", "التقويم"), Tab("/app/students", "people", "طلابي"), Tab("/app/plan", "spark", "الأوراد")),
        "admin" to listOf(Tab("/app", "grid", "نظرة"), Tab("/app/requests", "inbox", "الطلبات"), Tab("/app/calendar", "calendar", "المواعيد"), Tab("/app/people", "people", "الناس")))
    fun reset() { stack.clear(); stack += "/app" }
    /** «/app/live» alone means the nearest meeting. */
    private fun whole(h: String) = if (h != "/app/live") h else Outside.card.let { if (it["id"].yes && it["at"].n - System.currentTimeMillis() < HOUR) "/app/live/${it["id"].s}" else "/app" }
    fun go(raw: String) { val h = whole(raw.substringBefore('?').ifEmpty { "/app" }); if (h == here) return; deeper = true; if (TABS[App.me?.role].orEmpty().any { it.href == h }) { deeper = false; stack.clear(); if (h != "/app") stack += "/app"; stack += h } else stack += h }
    fun back() { deeper = false; if (stack.size > 1) stack.removeAt(stack.size - 1) }
    /** From a notice, or a link of the site opened on the phone. */
    fun open(u: Uri) { val p = u.path ?: "/app"; val f = u.fragment ?: ""; if (p == "/app/activate" || p == "/app/follow" || p == "/app/verify" || p == "/app/join") { link = "$p#$f" } else if (p.startsWith("/app")) { link = ""; go(p) } }
}
class Tab(val href: String, val icon: String, val label: String)
/** The phone's own signs at the top are light while a sky is under them: of a home screen, or of the end of a game. */
object Above { var home by mutableStateOf(false); var game by mutableStateOf(false); val light get() = home || game }
/** How much of the foot of a page the floating bar covers. */
val LocalFoot = compositionLocalOf<Dp> { 28.dp }

class MainActivity : ComponentActivity() {
    private fun bars() { val dark = SystemBarStyle.dark(AColor.TRANSPARENT); val light = SystemBarStyle.light(AColor.TRANSPARENT, AColor.TRANSPARENT); enableEdgeToEdge(if (Shade.night || Above.light) dark else light, if (Shade.night) dark else light) }
    private fun look(c: Configuration) { Shade.phone = c.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES }
    override fun onCreate(b: Bundle?) {
        installSplashScreen().setKeepOnScreenCondition { !App.ready }; super.onCreate(b); look(resources.configuration); bars()
        if (!App.ready) App.scope.launch { App.boot() }; if (b == null) intent?.data?.let { u -> App.scope.launch { snapshotFlow { App.ready }.first { it }; Nav.open(u) } }
        setContent { val night = Shade.night; val sky = Above.light; LaunchedEffect(night, sky) { bars() }; MaqraaTheme { CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) { Surface(Modifier.fillMaxSize(), color = Ground, contentColor = Purple) { Root() } } } }
    }
    /** After an hour in the pocket the clock says the present at once, and not at its next turn. */
    override fun onStart() { super.onStart(); App.tick = System.currentTimeMillis() }
    override fun onNewIntent(i: Intent) { super.onNewIntent(i); i.data?.let(Nav::open) }
    override fun onConfigurationChanged(c: Configuration) { super.onConfigurationChanged(c); look(c) }
}

@Composable
fun Root() {
    LaunchedEffect(Unit) { while (true) { delay(15_000); App.tick = System.currentTimeMillis() } }
    val c = LocalContext.current; var welcomed by remember { mutableStateOf(Api.plain.getBoolean("welcomed", false)) }
    DisposableEffect(Unit) { val m = c.getSystemService(ConnectivityManager::class.java); val cb = object : ConnectivityManager.NetworkCallback() { override fun onAvailable(n: Network) { App.scope.launch { if (App.offline && App.me != null) App.refresh(App.home) } } }; runCatching { m.registerDefaultNetworkCallback(cb) }; onDispose { runCatching { m.unregisterNetworkCallback(cb) } } }
    Box(Modifier.fillMaxSize().air()) {
        val link = Nav.link
        when {
            !App.ready -> Box(Modifier.fillMaxSize(), Alignment.Center) { Wave({ .5f }, Modifier.size(120.dp, 56.dp), n = 13) }
            link.isNotEmpty() -> { BackHandler { Nav.link = "" }; val (p, f) = link.split('#', limit = 2); when (p) { "/app/activate" -> ActivateScreen(f); "/app/follow" -> FollowScreen(f); "/app/verify" -> VerifyScreen(f); else -> JoinScreen() } }
            App.me == null -> if (!welcomed && Api.fake == null) Welcome { welcomed = true; Api.plain.edit().putBoolean("welcomed", true).apply() } else LoginScreen()
            Nav.here.startsWith("/app/live/") -> key(Nav.here) { RoomScreen(Nav.here.removePrefix("/app/live/")) }
            else -> Shell()
        }
        Box(Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 90.dp)) { Toast() }
    }
}

@Composable
private fun Shell() {
    val me = App.me ?: return; val c = LocalContext.current; val home = query(App.home, if (me.admin) 45_000 else 40_000); val notices = query("/notices", 120_000); val d = home.data; val now = App.tick
    LaunchedEffect(d) { if (d != null) { if (!me.admin) Remind.plan(c, d, me.role); Outside.keep(d, me) } }
    LaunchedEffect(me.code) { Notify.schedule(c); Push.on() }
    LaunchedEffect(notices.data) { notices.data?.get("notices")?.list?.firstOrNull()?.let { Api.plain.edit().putLong("noticed", it["at"].n).apply() } }
    val here = Nav.here; BackHandler(Nav.stack.size > 1) { Nav.back() }; val tabs = Nav.TABS[me.role]!!; val root = tabs.any { it.href == here }; val alone = here in setOf("/app/session", "/app/recite", "/app/deck", "/app/season", "/app/challenge"); val unread = notices.data?.get("unread")?.i ?: 0
    // The home rolls under its own bar: how far it has gone is known here, for the dock and for the phone's own signs.
    val roll = rememberRoll(); val sky = here == "/app"; val turn = 12 * LocalDensity.current.density; val paper by remember(roll, turn) { derivedStateOf { roll.s.value > roll.paper + turn } }; val passed by remember(roll) { derivedStateOf { roll.s.value > roll.button } }; val scope = rememberCoroutineScope()
    LaunchedEffect(sky, paper) { Above.home = sky && !paper }; DisposableEffect(Unit) { onDispose { Above.home = false } }
    val near = if (me.admin) null else d?.get("halaqat")?.list?.map { renewed(it, now) }?.filter { h -> h["liveAt"].yes || (h["next"].yes && h["next"].n - now < 45 * MIN && !(if (me.student) h["excused"].list.any { it.n == h["next"].n } else d["excuses"].list.any { it["halaqa"].s == h["id"].s && it["at"].n == h["next"].n })) }?.minByOrNull { if (it["liveAt"].yes) 0 else it["next"].n }
    Box(Modifier.fillMaxSize()) {
        CompositionLocalProvider(LocalFoot provides if (alone) 28.dp else if (Recite.key.isNotEmpty() && !Recite.key.startsWith("room")) 190.dp else 124.dp) {
            AnimatedContent(here, Modifier.fillMaxSize(), { val k = if (Nav.deeper) -1 else 1; (fadeIn(tween(240)) + slideInHorizontally(tween(330, easing = CubicBezierEasing(.2f, .8f, .2f, 1f))) { k * it / 7 }) togetherWith (fadeOut(tween(130)) + slideOutHorizontally(tween(260)) { -k * it / 12 }) }, label = "") { h -> CompositionLocalProvider(LocalOpening provides remember { Opening() }) {
                if (h == "/app" || h == "/app/challenge") Box(Modifier.fillMaxSize()) { Screen(h, me, home, notices, roll) }
                else Column(Modifier.fillMaxSize().statusBarsPadding()) {
                    Head_(h, tabs.any { it.href == h }, me, unread)
                    AnimatedVisibility(App.offline) { Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 3.dp).clip(CircleShape).background(Tint2).padding(14.dp, 7.dp), Arrangement.spacedBy(9.dp), Alignment.CenterVertically) { Icon("bell-off", 17.dp); Txt("بلا اتصال. ترى آخر ما حُفظ على جهازك.", T.bodySmall) } }
                    Box(Modifier.weight(1f).fillMaxWidth()) { Screen(h, me, home, notices, roll) }
                }
            } }
        }
        if (sky) Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().background(Brush.verticalGradient(0f to SkyGround.copy(alpha = 0f), .6f to SkyGround, 1f to SkyGround)).navigationBarsPadding().height(100.dp))
        else if (!alone) Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(116.dp).background(Brush.verticalGradient(listOf(Ground.copy(alpha = 0f), Ground.copy(alpha = .94f)))))
        // At home the one green thing is the sky's own button: the dock takes the meeting only when that button has rolled away.
        Column(Modifier.align(Alignment.BottomCenter).fillMaxWidth().navigationBarsPadding()) { if (here != "/app/recite") MiniPlayer(); if (!alone) Dock(tabs, here, if (sky && !passed) null else near, { t -> if (t.href == "/app/requests") d?.get("counts")?.get("requests")?.i ?: 0 else if (me.sheikh && t.href == "/app") d?.get("halaqat")?.list?.count { it["swap"].orNull != null } ?: 0 else 0 }, { scope.launch { roll.s.animateScrollTo(0) } }) { Nav.asked = true } }
    }
    if (Nav.asked) HelperSheet(d) { Nav.asked = false }
}
/** The top of a page: its name. The home has its own, on the sky. */
@Composable private fun Head_(here: String, root: Boolean, me: Me, unread: Int) = Row(Modifier.fillMaxWidth().padding(16.dp, 7.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
    if (root) Box(Modifier.clip(CircleShape).clickable { Nav.go("/app/me") }.border(2.dp, Paper, CircleShape)) { Ava(me.name, me.f, 48.dp) } else Round("back", "رجوع") { Nav.back() }
    Txt(titleOf(here), T.headlineSmall, lines = 1, modifier = Modifier.weight(1f))
    if (root) { Round("list", "كلّ الأدوات") { Nav.go("/app/more") }; Box { Round("bell", "الإشعارات") { Nav.go("/app/notices") }; if (unread > 0) Box(Modifier.align(Alignment.TopStart).heightIn(min = 19.dp).widthIn(min = 19.dp).clip(CircleShape).background(Paper).padding(1.5.dp).clip(CircleShape).background(Leafy).padding(horizontal = 4.dp), Alignment.Center) { Txt(if (unread > 9) "٩+" else ar(unread), T.labelSmall, Color.White, lines = 1) } } }
}
/** Four doors and, between them, the one thing most needed now: the meeting when it is near, otherwise «اطلب». Their names grow with the phone's words only as far as each stands whole in its seat. */
@Composable private fun Dock(tabs: List<Tab>, here: String, near: J?, badge: (Tab) -> Int, again: () -> Unit, ask: () -> Unit) = BoxWithConstraints(Modifier.fillMaxWidth().wrapContentWidth().widthIn(max = 560.dp).padding(16.dp, 8.dp, 16.dp, 12.dp)) { val tap = rememberTap(); val word = held(12f, 17f, FontWeight.SemiBold, 1.2f); val room = (maxWidth - 98.dp) / 4; val sheet = if (here == "/app") SkyPaper else Paper; val live = near?.get("liveAt")?.yes == true
    Row(Modifier.padding(top = 13.dp).fillMaxWidth().height(70.dp).soft(35.dp, Color(0xFF2B2160), .26f, 22.dp, 11.dp).clip(CircleShape).background(sheet).border(1.dp, Hair, CircleShape).padding(horizontal = 9.dp), verticalAlignment = Alignment.CenterVertically) {
        tabs.forEachIndexed { i, t -> if (i == 2) Spacer(Modifier.width(74.dp)); val on = here == t.href; val a by animateFloatAsState(if (on) 1f else 0f, spring(.7f, 420f), label = ""); val n = badge(t)
            Column(Modifier.weight(1f).fillMaxHeight().clip(CircleShape).clickable(role = Role.Tab) { tap(); if (on && here == "/app") again() else Nav.go(t.href) }.semantics { selected = on }, Arrangement.spacedBy(2.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) { Box(contentAlignment = Alignment.Center) { Box(Modifier.size(46.dp, 30.dp).scale(a).clip(CircleShape).background(Tint2)); Icon(t.icon, 23.dp, weight = 1.75f + a * .5f); if (n > 0) Box(Modifier.align(Alignment.TopStart).size(17.dp).clip(CircleShape).background(Leafy), Alignment.Center) { OneLine(ar(n), held(11f, 17f, FontWeight.SemiBold), Color.White, 15.dp) } }; OneLine(if (t.href == "/app/students") g("طلابي", "طالباتي") else t.label, word, Purple, room) } }
    }
    val src = remember { MutableInteractionSource() }; val clock = rememberClock(near != null)
    Column(Modifier.align(Alignment.TopCenter), Arrangement.spacedBy(1.dp), Alignment.CenterHorizontally) { Box(Modifier.drawBehind { if (near != null) { val v = clock.value * .55f % 1f; drawCircle((if (live) Leafy else Color(0xFF6A5CC2)).copy(alpha = (1 - v) * .32f), size.minDimension / 2 * (1 + v * .42f)) } }.press(src, .9f).size(58.dp).soft(29.dp, if (live) Leafy else Color(0xFF4A3E98), .5f, 15.dp, 7.dp).clip(CircleShape).background(if (live) GreenFill else PurpleFill).border(3.dp, sheet, CircleShape).clickable(src, ripple(), role = Role.Button) { tap(); if (near != null) Nav.go("/app/live/${near["id"].s}") else ask() }, Alignment.Center) { Icon(if (live) "live" else if (near != null) "mic" else "voice", 26.dp, Color.White, 2.1f, about = if (near != null) "اللقاء" else "قل ما تريد") }; OneLine(if (live) g("ادخل", "ادخلي") else if (near != null) "اللقاء" else "اطلب", word, Purple, 72.dp) }
}
private fun titleOf(h: String): String { val me = App.me; return when { h == "/app/times" -> "مواعيدي"; h.endsWith("/mushaf") -> "المصحف"; h == "/app/turns" -> "تلاواتي"; h == "/app/train" -> "تدريب اليوم"; h == "/app/review" -> "مراجعة اليوم"; h == "/app/practice" -> "مدرّب الحفظ"; h == "/app/words" -> "كلماتي"; h == "/app/quiz" -> "اختبر نفسك"; h == "/app/notebook" -> "دفتري"; h == "/app/session" -> "جلسة اليوم"; h == "/app/recite" -> "المُسمِّع"; h == "/app/khatma" -> "ختمة التلاوة"; h == "/app/path" -> "مسيرتي"; h == "/app/deck" -> "ما ينتظر قرارك"; h.endsWith("/month") -> "تقرير الشهر"; h.startsWith("/app/students/") -> g("ملفّ الطالب", "ملفّ الطالبة"); h.startsWith("/app/people/") -> "الملفّ"; h == "/app/calendar" -> if (me?.admin == true) "المواعيد" else "التقويم"; h == "/app/students" -> g("طلابي", "طالباتي"); h == "/app/plan" -> "الأوراد"; h == "/app/hours" -> "أوقاتي وإجازاتي"; h == "/app/isnad" -> "الختمات والإجازات"; h == "/app/questions" -> g("أسئلة طلابك", "أسئلة طالباتك"); h == "/app/log" -> "سجلّ اللقاءات"; h == "/app/lessons" -> "الفوائد"; h == "/app/announce" -> "الرسائل"; h == "/app/requests" -> "الطلبات"; h == "/app/people" -> "الناس"; h == "/app/report" -> "نبض المقرأة"; h == "/app/automation" -> "العمل التلقائي"; h == "/app/notices" -> "الإشعارات"; h == "/app/me" -> "حسابي"; h == "/app/more" -> "كلّ الأدوات"; h == "/app/mirror" -> "مرآة التلاوة"; h == "/app/find" -> "ابحث في القرآن"; h == "/app/ready" -> "هل هاتفي جاهز؟"; h == "/app/season" -> "حصاد الشهر"; h == "/app/board" -> "لوحة اليوم"; h == "/app/voice" -> "سجّل واسمع نفسك"; h == "/app/letters" -> "رسائل جاهزة"; h == "/app/alerts" -> "إعدادات الإشعارات"; h.startsWith("/app/cert/") -> "شهادة إتمام"; h.startsWith("/app/ijazah/") -> "الإجازة"; else -> "" } }

@Composable
fun Screen(h: String, me: Me, home: Query, notices: Query, roll: Roll) {
    val id = h.split('/').getOrElse(3) { "" }; val unread = notices.data?.get("unread")?.i ?: 0
    when {
        h == "/app/notices" -> NoticesScreen(notices); h == "/app/me" -> MeScreen(); h == "/app/more" -> MoreScreen(home); h == "/app/alerts" -> AlertsScreen(); h.startsWith("/app/cert/") -> CertScreen(id); h.startsWith("/app/ijazah/") -> IjazahScreen(id); h == "/app/khatma" && !me.admin -> KhatmaScreen(); h == "/app/find" -> FindScreen(); h == "/app/challenge" && !me.admin -> ChallengeScreen(home); h == "/app/mushaf" && me.admin -> MushafScreen()
        me.student -> when (h) { "/app/times" -> TimesScreen(home); "/app/mushaf" -> MushafScreen(); "/app/turns" -> TurnsScreen(home); "/app/train" -> TrainScreen(home); "/app/review" -> ReviewScreen(); "/app/practice" -> PracticeScreen(home); "/app/words" -> WordsScreen(); "/app/quiz" -> QuizScreen(); "/app/notebook" -> NotebookScreen(home); "/app/month" -> MonthScreen("/student/month"); "/app/session" -> SessionScreen(home); "/app/recite" -> TasmeeScreen(home); "/app/path" -> PathScreen(home); "/app/mirror" -> MirrorScreen(home); "/app/voice" -> VoiceScreen(home); "/app/ready" -> ReadyScreen(); "/app/season" -> SeasonScreen(); else -> StudentHome(home, roll, unread) }
        h == "/app/deck" -> DeckScreen(home); h == "/app/letters" -> LettersScreen(home)
        me.sheikh -> when { h == "/app/ready" -> ReadyScreen(); h == "/app/season" -> SeasonScreen(); h == "/app/calendar" -> SheikhCalendar(home); h == "/app/students" -> StudentsScreen(home); h == "/app/plan" -> PlanScreen(); h == "/app/hours" -> HoursScreen(); h == "/app/isnad" -> IsnadScreen(); h == "/app/questions" -> QuestionsScreen(); h == "/app/log" -> LogScreen(); h == "/app/lessons" -> LessonsScreen(home); h == "/app/announce" -> AnnounceScreen(home); h == "/app/mushaf" -> MushafScreen(); h.endsWith("/mushaf") -> MushafScreen(id); h.endsWith("/month") -> MonthScreen("/supervisor/students/$id/month"); h.startsWith("/app/students/") -> StudentScreen(id); else -> SheikhHome(home, roll, unread) }
        else -> when { h == "/app/requests" -> RequestsScreen(); h == "/app/calendar" -> AdminCalendar(); h == "/app/people" -> PeopleScreen(); h == "/app/report" -> ReportScreen(); h == "/app/board" -> BoardScreen(home); h == "/app/announce" -> AnnounceScreen(home); h == "/app/automation" -> AutomationScreen(); h.endsWith("/month") -> MonthScreen("/admin/people/$id/month"); h.startsWith("/app/people/") -> PersonScreen(id); else -> AdminHome(home, roll, unread) }
    }
}

/** A screen of cards: pulled down, it asks again. */
@OptIn(ExperimentalMaterial3Api::class) @Composable
fun PageOf(vararg load: () -> Unit, content: LazyListScope.() -> Unit) {
    var turning by remember { mutableStateOf(false) }; LaunchedEffect(turning) { if (turning) { delay(900); turning = false } }
    PullToRefreshBox(turning, { turning = true; load.forEach { it() } }, Modifier.fillMaxSize()) { val side = maxOf(16.dp, (LocalConfiguration.current.screenWidthDp.dp - 680.dp) / 2); LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(side, 8.dp, side, LocalFoot.current), verticalArrangement = Arrangement.spacedBy(15.dp), content = content) }
}
fun LazyListScope.one(content: @Composable () -> Unit) = item { Enter(content) }
/** Asks for what is needed at the moment it is needed, then goes on either way. */
@Composable fun asking(vararg p: String, then: (Boolean) -> Unit): () -> Unit { val c = LocalContext.current; val act by rememberUpdatedState(then); val l = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { r -> act(r.values.all { it }) }; return { if (p.all { c.checkSelfPermission(it) == android.content.pm.PackageManager.PERMISSION_GRANTED }) act(true) else l.launch(arrayOf(*p)) } }
/** «يصلك التذكير على هاتفك»: asked once, beside the first meeting, never as a wall. */
@Composable fun BellAsk() { val c = LocalContext.current; var hide by remember { mutableStateOf(Notify.allowed(c) || Api.plain.getBoolean("nobell", false)) }; val ask = asking(*(if (Build.VERSION.SDK_INT >= 33) arrayOf(Manifest.permission.POST_NOTIFICATIONS) else emptyArray())) { ok -> hide = true; if (ok) { Push.on(); App.tell("يصلك التذكير على هاتفك.") } else Api.plain.edit().putBoolean("nobell", true).apply() }
    if (!hide) Card { Head(g("نذكّرك قبل لقائك", "نذكّركِ قبل لقائكِ"), "يصلك التذكير ولو كان التطبيق مغلقًا، وكلمة شيخك ووِردك الجديد", "bell", true); Two({ m -> Btn("ذكّرني", Look.Go, small = true, modifier = m, act = ask) }, { m -> Btn("ليس الآن", Look.Soft, small = true, modifier = m) { hide = true; Api.plain.edit().putBoolean("nobell", true).apply() } }) } }
fun share(c: Context, text: String) = c.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), null))
fun whatsapp(c: Context, phone: String, text: String = "") { runCatching { c.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://wa.me/${phone.replace(Regex("^(\\+|00)"), "").replace(Regex("^0"), "962")}${if (text.isEmpty()) "" else "?text=" + Uri.encode(text)}"))) }.onFailure { App.tell("لا تطبيق يفتحه على جهازك.", true) } }
fun copy(c: Context, t: String) { c.getSystemService(android.content.ClipboardManager::class.java).setPrimaryClip(android.content.ClipData.newPlainText("", t)); App.tell("نُسخت الرسالة.") }
