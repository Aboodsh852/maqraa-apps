package org.alerteqaa.maqraa

import android.Manifest
import android.content.Context
import android.content.Intent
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
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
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
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** The same addresses as the site, so a notice opens the very screen it speaks of. */
object Nav {
    val stack = mutableStateListOf("/app"); val here get() = stack.last(); var page by mutableIntStateOf(0); var link by mutableStateOf(""); var straight = ""
    val TABS = mapOf("student" to listOf(Tab("/app", "day", "اليوم"), Tab("/app/times", "calendar", "مواعيدي"), Tab("/app/mushaf", "mushaf", "المصحف"), Tab("/app/turns", "voice", "تلاواتي")),
        "supervisor" to listOf(Tab("/app", "day", "يومي"), Tab("/app/calendar", "calendar", "التقويم"), Tab("/app/students", "people", "طلابي"), Tab("/app/plan", "spark", "الأوراد")),
        "admin" to listOf(Tab("/app", "grid", "نظرة"), Tab("/app/requests", "inbox", "الطلبات"), Tab("/app/calendar", "calendar", "المواعيد"), Tab("/app/people", "people", "الناس")))
    fun reset() { stack.clear(); stack += "/app" }
    fun go(raw: String) { val h = raw.substringBefore('?').ifEmpty { "/app" }; if (h == here) return; if (TABS[App.me?.role].orEmpty().any { it.href == h }) { stack.clear(); if (h != "/app") stack += "/app"; stack += h } else stack += h }
    fun back() { if (stack.size > 1) stack.removeAt(stack.size - 1) }
    /** From a notice, or a link of the site opened on the phone. */
    fun open(u: Uri) { val p = if (u.scheme == "maqraa") u.path ?: "/app" else u.path ?: "/app"; val f = u.fragment ?: ""; if (p == "/app/activate" || p == "/app/follow" || p == "/app/verify" || p == "/app/join") { link = "$p#$f" } else if (p.startsWith("/app")) { link = ""; go(p) } }
}
class Tab(val href: String, val icon: String, val label: String)

class MainActivity : ComponentActivity() {
    override fun onCreate(b: Bundle?) {
        installSplashScreen().setKeepOnScreenCondition { !App.ready }; super.onCreate(b)
        enableEdgeToEdge(SystemBarStyle.light(AColor.TRANSPARENT, AColor.TRANSPARENT), SystemBarStyle.light(AColor.TRANSPARENT, AColor.TRANSPARENT))
        if (b == null) intent?.data?.let(Nav::open)
        if (!App.ready) App.scope.launch { App.boot() }
        setContent { MaqraaTheme { CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) { Surface(Modifier.fillMaxSize(), color = Ground, contentColor = Purple) { Root() } } } }
    }
    override fun onNewIntent(i: Intent) { super.onNewIntent(i); i.data?.let(Nav::open) }
}

@Composable
fun Root() {
    LaunchedEffect(Unit) { while (true) { delay(15_000); App.tick = System.currentTimeMillis() } }
    val c = LocalContext.current
    DisposableEffect(Unit) { val m = c.getSystemService(ConnectivityManager::class.java); val cb = object : ConnectivityManager.NetworkCallback() { override fun onAvailable(n: Network) { App.scope.launch { if (App.offline && App.me != null) App.refresh(App.home) } } }; runCatching { m.registerDefaultNetworkCallback(cb) }; onDispose { runCatching { m.unregisterNetworkCallback(cb) } } }
    Box(Modifier.fillMaxSize()) {
        val link = Nav.link
        when {
            !App.ready -> Box(Modifier.fillMaxSize(), Alignment.Center) { CircularProgressIndicator() }
            link.isNotEmpty() -> { BackHandler { Nav.link = "" }; val (p, f) = link.split('#', limit = 2); when (p) { "/app/activate" -> ActivateScreen(f); "/app/follow" -> FollowScreen(f); "/app/verify" -> VerifyScreen(f); else -> JoinScreen() } }
            App.me == null -> LoginScreen()
            Nav.here.startsWith("/app/live/") -> key(Nav.here) { RoomScreen(Nav.here.removePrefix("/app/live/")) }
            else -> Shell()
        }
        Box(Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 74.dp)) { Toast() }
    }
}

@OptIn(ExperimentalMaterial3Api::class) @Composable
private fun Shell() {
    val me = App.me ?: return; val c = LocalContext.current; val home = query(App.home, if (me.admin) 45_000 else 40_000); val notices = query("/notices", 120_000); val d = home.data; val now = App.tick
    LaunchedEffect(d) { if (d != null && !me.admin) Remind.plan(c, d, me.role) }
    LaunchedEffect(me.code) { Notify.schedule(c); Push.on() }
    LaunchedEffect(notices.data) { notices.data?.get("notices")?.list?.firstOrNull()?.let { Api.plain.edit().putLong("noticed", it["at"].n).apply() } }
    val here = Nav.here; BackHandler(Nav.stack.size > 1) { Nav.back() }; LaunchedEffect(here) { if (Recite.key.startsWith("page").not() && Recite.key.isNotEmpty()) Recite.stop() }
    var finding by remember { mutableStateOf(false) }; val tabs = Nav.TABS[me.role]!!; val root = tabs.any { it.href == here }
    val near = if (me.admin) null else d?.get("halaqat")?.list?.filter { h -> h["liveAt"].yes || (h["next"].yes && !(if (me.student) h["excused"].list.any { it.n == h["next"].n } else d["excuses"].list.any { it["halaqa"].s == h["id"].s && it["at"].n == h["next"].n })) }?.minByOrNull { if (it["liveAt"].yes) 0 else it["next"].n }
    Scaffold(containerColor = Ground, contentColor = Purple,
        topBar = { TopAppBar({ Txt(titleOf(here, me), T.titleLarge) }, navigationIcon = { if (!root) IconButton({ Nav.back() }) { Icon("back", 23.dp, about = "رجوع") } }, colors = TopAppBarDefaults.topAppBarColors(containerColor = Ground, titleContentColor = Purple, navigationIconContentColor = Purple), actions = {
            if (root) IconButton({ finding = true }) { Icon("search", 22.dp, Purple, about = "ابحث") }
            val n = notices.data?.get("unread")?.i ?: 0; if (here != "/app/notices") IconButton({ Nav.go("/app/notices") }) { BadgedBox({ if (n > 0) Badge(containerColor = Green, contentColor = Color.White) { Txt(if (n > 9) "٩+" else ar(n), T.labelSmall) } }) { Icon("bell", 23.dp, Purple, about = "الإشعارات") } }
            if (root) Box(Modifier.padding(horizontal = 9.dp).clip(CircleShape).clickable { Nav.go("/app/me") }) { Ava(me.name, me.f, 38.dp) } }) },
        bottomBar = { NavigationBar(containerColor = Color.White, tonalElevation = 0.dp, modifier = Modifier.shadow(18.dp, spotColor = Purple)) {
            tabs.forEachIndexed { i, t -> if (i == 2 && near != null) NavigationBarItem(false, { Nav.go("/app/live/${near["id"].s}") }, { Box(Modifier.size(46.dp).clip(CircleShape).background(if (near["liveAt"].yes) GreenFill else PurpleFill), Alignment.Center) { Icon(if (near["liveAt"].yes) "live" else "mic", 23.dp, Color.White) } }, label = { Txt(if (near["liveAt"].yes) g("ادخل", "ادخلي") else "اللقاء", T.labelSmall) }, colors = NavigationBarItemDefaults.colors(indicatorColor = Color.Transparent))
                val on = here == t.href; val badge = if (t.href == "/app/requests") d?.get("counts")?.get("requests")?.i ?: 0 else if (me.sheikh && t.href == "/app") d?.get("halaqat")?.list?.count { it["swap"].yes && !it["swap"].no } ?: 0 else 0
                NavigationBarItem(on, { Nav.go(t.href) }, { BadgedBox({ if (badge > 0) Badge(containerColor = Green, contentColor = Color.White) { Txt(ar(badge), T.labelSmall) } }) { Icon(t.icon, 23.dp, weight = if (on) 2.2f else 1.8f) } }, label = { Txt(if (t.href == "/app/students") g("طلابي", "طالباتي") else t.label, T.labelSmall, lines = 1) }, colors = NavigationBarItemDefaults.colors(selectedIconColor = Purple, selectedTextColor = Purple, indicatorColor = Tint2, unselectedIconColor = Purple, unselectedTextColor = Purple)) } } }
    ) { pad -> Column(Modifier.fillMaxSize().padding(pad)) {
        if (App.offline) Row(Modifier.fillMaxWidth().background(Tint2).padding(14.dp, 7.dp), Arrangement.spacedBy(9.dp), Alignment.CenterVertically) { Icon("bell-off", 17.dp); Txt("بلا اتصال. ترى آخر ما حُفظ على جهازك.", T.bodySmall) }
        AnimatedContent(here, transitionSpec = { (fadeIn() + slideInVertically { it / 22 }) togetherWith fadeOut() }, label = "") { Box(Modifier.fillMaxSize()) { Screen(it, me, home, notices) } }
    } }
    if (finding) FindSheet(d) { finding = false }
}
private fun titleOf(h: String, me: Me) = when { h == "/app" -> "المقرأة"; h == "/app/times" -> "مواعيدي"; h.endsWith("/mushaf") -> "المصحف"; h == "/app/turns" -> "تلاواتي"; h == "/app/train" -> "تدريب اليوم"; h == "/app/review" -> "مراجعة اليوم"; h == "/app/practice" -> "مدرّب الحفظ"; h == "/app/words" -> "كلماتي"; h == "/app/quiz" -> "اختبر نفسك"; h == "/app/notebook" -> "دفتري"; h.endsWith("/month") -> "تقرير الشهر"; h == "/app/calendar" -> if (me.admin) "المواعيد" else "التقويم"; h == "/app/students" -> g("طلابي", "طالباتي"); h == "/app/plan" -> "الأوراد"; h == "/app/hours" -> "أوقاتي وإجازاتي"; h == "/app/isnad" -> "الختمات والإجازات"; h == "/app/questions" -> g("أسئلة طلابك", "أسئلة طالباتك"); h == "/app/log" -> "سجلّ اللقاءات"; h == "/app/lessons" -> "الفوائد"; h == "/app/announce" -> "الرسائل"; h == "/app/requests" -> "الطلبات"; h == "/app/people" -> "الناس"; h == "/app/report" -> "تقرير المقرأة"; h == "/app/automation" -> "العمل التلقائي"; h == "/app/notices" -> "الإشعارات"; h == "/app/me" -> "حسابي"; h.startsWith("/app/cert/") -> "شهادة إتمام"; h.startsWith("/app/ijazah/") -> "الإجازة"; else -> "" }

@Composable
fun Screen(h: String, me: Me, home: Query, notices: Query) {
    val id = h.split('/').getOrElse(3) { "" }
    when {
        h == "/app/notices" -> NoticesScreen(notices); h == "/app/me" -> MeScreen(); h.startsWith("/app/cert/") -> CertScreen(id); h.startsWith("/app/ijazah/") -> IjazahScreen(id)
        me.student -> when (h) { "/app/times" -> TimesScreen(home); "/app/mushaf" -> MushafScreen(); "/app/turns" -> TurnsScreen(home); "/app/train" -> TrainScreen(home); "/app/review" -> ReviewScreen(); "/app/practice" -> PracticeScreen(home); "/app/words" -> WordsScreen(); "/app/quiz" -> QuizScreen(); "/app/notebook" -> NotebookScreen(home); "/app/month" -> MonthScreen("/student/month"); else -> StudentToday(home) }
        me.sheikh -> when { h == "/app/calendar" -> SheikhCalendar(home); h == "/app/students" -> StudentsScreen(home); h == "/app/plan" -> PlanScreen(); h == "/app/hours" -> HoursScreen(); h == "/app/isnad" -> IsnadScreen(); h == "/app/questions" -> QuestionsScreen(); h == "/app/log" -> LogScreen(); h == "/app/lessons" -> LessonsScreen(home); h == "/app/announce" -> AnnounceScreen(home); h == "/app/mushaf" -> MushafScreen(); h.endsWith("/mushaf") -> MushafScreen(id); h.endsWith("/month") -> MonthScreen("/supervisor/students/$id/month"); h.startsWith("/app/students/") -> StudentScreen(id); else -> SheikhToday(home) }
        else -> when { h == "/app/requests" -> RequestsScreen(); h == "/app/calendar" -> AdminCalendar(); h == "/app/people" -> PeopleScreen(); h == "/app/report" -> ReportScreen(); h == "/app/announce" -> AnnounceScreen(home); h == "/app/automation" -> AutomationScreen(); h.endsWith("/month") -> MonthScreen("/admin/people/$id/month"); h.startsWith("/app/people/") -> PersonScreen(id); else -> AdminToday(home) }
    }
}

/** A screen of cards: pulled down, it asks again. */
@OptIn(ExperimentalMaterial3Api::class) @Composable
fun PageOf(vararg load: () -> Unit, content: LazyListScope.() -> Unit) {
    var turning by remember { mutableStateOf(false) }; LaunchedEffect(turning) { if (turning) { delay(900); turning = false } }
    PullToRefreshBox(turning, { turning = true; load.forEach { it() } }, Modifier.fillMaxSize()) { LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(14.dp, 8.dp, 14.dp, 30.dp), verticalArrangement = Arrangement.spacedBy(14.dp), content = content) }
}
fun LazyListScope.one(content: @Composable () -> Unit) = item { content() }
/** Asks for what is needed at the moment it is needed, then goes on either way. */
@Composable fun asking(vararg p: String, then: (Boolean) -> Unit): () -> Unit { val c = LocalContext.current; val l = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { r -> then(r.values.all { it }) }; return { if (p.all { c.checkSelfPermission(it) == android.content.pm.PackageManager.PERMISSION_GRANTED }) then(true) else l.launch(arrayOf(*p)) } }
/** «يصلك التذكير على هاتفك»: asked once, beside the first meeting, never as a wall. */
@Composable fun BellAsk() { val c = LocalContext.current; var hide by remember { mutableStateOf(Notify.allowed(c) || Api.plain.getBoolean("nobell", false)) }; val ask = asking(*(if (Build.VERSION.SDK_INT >= 33) arrayOf(Manifest.permission.POST_NOTIFICATIONS) else emptyArray())) { ok -> hide = true; if (ok) { Push.on(); App.tell("يصلك التذكير على هاتفك.") } else Api.plain.edit().putBoolean("nobell", true).apply() }
    if (!hide) Card { Head(g("نذكّرك قبل لقائك", "نذكّركِ قبل لقائكِ"), "يصلك التذكير ولو كان التطبيق مغلقًا، وكلمة شيخك ووِردك الجديد", "bell", true); Two({ m -> Btn("ذكّرني", Look.Go, small = true, modifier = m, act = ask) }, { m -> Btn("ليس الآن", Look.Soft, small = true, modifier = m) { hide = true; Api.plain.edit().putBoolean("nobell", true).apply() } }) } }
fun share(c: Context, text: String) = c.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), null))
fun whatsapp(c: Context, phone: String, text: String = "") { runCatching { c.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://wa.me/${phone.replace(Regex("^(\\+|00)"), "").replace(Regex("^0"), "962")}${if (text.isEmpty()) "" else "?text=" + Uri.encode(text)}"))) }.onFailure { App.tell("لا تطبيق يفتحه على جهازك.", true) } }
fun copy(c: Context, t: String) { c.getSystemService(android.content.ClipboardManager::class.java).setPrimaryClip(android.content.ClipData.newPlainText("", t)); App.tell("نُسخت الرسالة.") }
