import BackgroundTasks
import FirebaseMessaging
import SwiftUI
import UserNotifications

@main struct MaqraaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene { WindowGroup { Root().environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "ar")).tint(Purple).preferredColorScheme(.light) } }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, MessagingDelegate {
    /// A tap that opened the app from nothing waits here until it is known who is signed in.
    @MainActor static var waiting: String?
    func application(_ app: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let c = UNUserNotificationCenter.current(); c.delegate = self
        c.setNotificationCategories([UNNotificationCategory(identifier: "meet", actions: [UNNotificationAction(identifier: "enter", title: "ادخل اللقاء", options: [.foreground])], intentIdentifiers: [])])
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Notify.task, using: nil) { t in
            Notify.schedule(); let work = Task { await Notify.look(); t.setTaskCompleted(success: !Task.isCancelled) }; t.expirationHandler = { work.cancel() }
        }
        Look_.dress(); Push.start(self); return true
    }
    func application(_ app: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken t: Data) { if Push.able { Messaging.messaging().apnsToken = t } }
    func application(_ app: UIApplication, didReceiveRemoteNotification i: [AnyHashable: Any]) async -> UIBackgroundFetchResult { await Notify.look(); return .newData }
    func messaging(_ m: Messaging, didReceiveRegistrationToken t: String?) { if let t { Task { if await Notify.allowed() { await Push.send(token: t) } } } }
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions {
        if let id = n.request.content.userInfo["id"] as? String { _ = Notify.fresh(id) }
        let href = n.request.content.userInfo["u"] as? String ?? ""
        return await MainActor.run { let s = Store.shared; if s.me != nil { s.refresh("/notices", s.home) }; return s.live.map { href == "/app/live/" + $0 } == true ? [] : [.banner, .list, .sound] }
    }
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse) async {
        let href = r.notification.request.content.userInfo["u"] as? String ?? "/app/notices"
        await MainActor.run { let s = Store.shared; if s.ready && s.me != nil { s.link = ""; s.go(href) } else { Self.waiting = href } }
    }
}

/// The phone's own bars in the logo's two colours and the app's own letters.
@MainActor private enum Look_ {
    static func dress() {
        let ink = UIColor(Purple), green = UIColor(Green)
        func face(_ size: CGFloat) -> UIFont { UIFont(name: "IBMPlexSansArabic-SemiBold", size: size) ?? .systemFont(ofSize: size, weight: .semibold) }
        let n = UINavigationBarAppearance(); n.configureWithOpaqueBackground(); n.backgroundColor = UIColor(Ground); n.shadowColor = .clear; n.titleTextAttributes = [.foregroundColor: ink, .font: face(18)]
        UINavigationBar.appearance().standardAppearance = n; UINavigationBar.appearance().scrollEdgeAppearance = n; UINavigationBar.appearance().compactAppearance = n
        let t = UITabBarAppearance(); t.configureWithOpaqueBackground(); t.backgroundColor = .white; t.shadowColor = UIColor(Hair)
        for i in [t.stackedLayoutAppearance, t.inlineLayoutAppearance, t.compactInlineLayoutAppearance] {
            i.normal.iconColor = ink; i.normal.titleTextAttributes = [.foregroundColor: ink, .font: face(11)]
            i.selected.iconColor = green; i.selected.titleTextAttributes = [.foregroundColor: green, .font: face(11)]
            for s in [i.normal, i.selected] { s.badgeBackgroundColor = green; s.badgeTextAttributes = [.foregroundColor: UIColor.white, .font: face(11)] }
        }
        UITabBar.appearance().standardAppearance = t; UITabBar.appearance().scrollEdgeAppearance = t
    }
}

struct Root: View {
    @Environment(\.scenePhase) private var phase
    private var s: Store { Store.shared }
    var body: some View {
        ZStack {
            Ground.ignoresSafeArea()
            if !s.ready { ProgressView().tint(Purple).controlSize(.large) } else if !s.link.isEmpty { gate } else if s.me == nil { LoginScreen() } else { Shell() }
        }
        .foregroundStyle(Purple).overlay(alignment: .bottom) { ToastView().padding(.bottom, s.me == nil ? 10 : 62) }
        .task { if !s.ready { await s.boot() }; await Studio.pose(); arrive() }
        .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(15)); s.tick = nowMs() } }
        .onChange(of: s.me?.code) { arrive() }
        .onOpenURL { u in if u.scheme == "maqraa" { let p = u.path(); s.link = ""; if s.me != nil { s.go(p.isEmpty ? "/app" : p) } else { AppDelegate.waiting = p } } else { s.open(u); if s.me == nil && s.link.isEmpty { AppDelegate.waiting = u.path() } } }
        .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { a in if let u = a.webpageURL { s.open(u) } }
        .onChange(of: phase) { _, p in if p == .background { Notify.schedule() } else if p == .active { s.tick = nowMs() } }
    }
    private func arrive() { guard s.me != nil, s.ready else { return }; Push.on(); if let h = AppDelegate.waiting { AppDelegate.waiting = nil; s.go(h) } }
    @ViewBuilder private var gate: some View {
        let p = s.link.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).map(String.init), f = p.count > 1 ? p[1] : ""
        switch p[0] { case "/app/activate": ActivateScreen(token: f).id(f); case "/app/follow": FollowScreen(token: f).id(f); case "/app/verify": VerifyScreen(ref: f).id(f); default: JoinScreen() }
    }
}

private struct Live_: Identifiable { let id: String }
private struct Shell: View {
    @Environment(\.scenePhase) private var phase
    @State private var finding = false
    private var s: Store { Store.shared }
    private var role: String { s.me?.role ?? "student" }
    private var tabs: [Tab] { TABS[role] ?? [] }
    var body: some View {
        TabView(selection: Binding(get: { s.tab }, set: { t in if t == s.tab { s.paths[t] = [] }; s.tab = t; if !Recite.shared.key.hasPrefix("page") { Recite.shared.stop() } })) {
            ForEach(tabs) { t in stack(t).tabItem { Label { Text(t.href == "/app/students" ? g("طلابي", "طالباتي") : t.label) } icon: { Image(uiImage: TabIcon.of(t.icon)) } }.tag(t.href).badge(badge(t.href)) }
        }
        .tint(Green)
        .task(id: "\(s.me?.code ?? "")\(phase == .active)") { while !Task.isCancelled && phase == .active { await s.load(s.home); if s.me == nil { return }; plan(); await s.load("/notices"); if let d = s.data["/notices"] { Notify.saw(d) }; try? await Task.sleep(for: .seconds(s.me?.admin == true ? 45 : 40)) } }
        .fullScreenCover(item: Binding<Live_?>(get: { s.live.map { Live_(id: $0) } }, set: { s.live = $0?.id })) { x in RoomScreen(id: x.id).id(x.id).environment(\.layoutDirection, .rightToLeft).foregroundStyle(Purple).overlay(alignment: .bottom) { ToastView().padding(.bottom, 90) } }
        .sheet(isPresented: $finding) { FindSheet() }
    }
    private func plan() { if role != "admin", let d = s.data[s.home] { Remind.plan(home: d, role: role) } }
    private func badge(_ h: String) -> Text? { let n = waiting(h); return n > 0 ? Text(ar(n)) : nil }
    private func waiting(_ h: String) -> Int { let d = s.data[s.home]; if h == "/app/requests" { return d?["counts"]["requests"].i ?? 0 }; if role == "supervisor" && h == "/app" { return d?["halaqat"].list.filter { !$0["swap"].no }.count ?? 0 }; return 0 }
    private func stack(_ t: Tab) -> some View {
        NavigationStack(path: Binding(get: { s.paths[t.href] ?? [] }, set: { s.paths[t.href] = $0 })) {
            Screen(href: t.href).navigationTitle(titleOf(t.href)).toolbar { tools(root: true) }.modifier(Dress(near: near)).navigationDestination(for: String.self) { h in Screen(href: h).navigationTitle(titleOf(h)).toolbar { tools(root: false) }.modifier(Dress(near: near)) }
        }.tint(Purple)
    }
    @ToolbarContentBuilder private func tools(root: Bool) -> some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if root { Button { finding = true } label: { Icon("search", 22) }.accessibilityLabel("ابحث") }
            let n = s.data["/notices"]?["unread"].i ?? 0
            Button { if s.paths[s.tab]?.last != "/app/notices" { s.go("/app/notices") } } label: { Icon("bell", 23).overlay(alignment: .topTrailing) { if n > 0 { Txt(n > 9 ? "٩+" : ar(n), .tiny, .white, lines: 1).fixedSize().padding(.horizontal, 5).background(Green, in: Capsule()).offset(x: 7, y: -7) } } }.accessibilityLabel(n > 0 ? "الإشعارات، \(ar(n)) لم تُقرأ" : "الإشعارات")
            if root, let me = s.me { Button { s.go("/app/me") } label: { Ava(me.name, me.f, 34) }.accessibilityLabel("حسابي") }
        }
    }
    /// The meeting that is open now, or the nearest within an hour that nobody was excused from.
    private var near: J? {
        guard role != "admin", let d = s.data[s.home] else { return nil }
        let l = d["halaqat"].list.filter { h in let at = h["next"].i; if h["liveAt"].yes { return true }; if at == 0 || at - s.tick > 60 * MIN { return false }; return role == "student" ? !h["excused"].list.contains { $0.i == at } : !d["excuses"].list.contains { $0["halaqa"].s == h["id"].s && $0["at"].i == at } }
        return l.min { ($0["liveAt"].yes ? 0 : $0["next"].i) < ($1["liveAt"].yes ? 0 : $1["next"].i) }
    }
}
/// What every screen wears: the offline line above, and the meeting's button at the thumb.
private struct Dress: ViewModifier {
    let near: J?
    func body(content: Content) -> some View {
        content.navigationBarTitleDisplayMode(.inline).toolbarBackground(Ground, for: .navigationBar).background(Ground)
            .safeAreaInset(edge: .top, spacing: 0) { if Store.shared.offline { HStack(spacing: 9) { Icon("bell-off", 17); Txt("بلا اتصال. ترى آخر ما حُفظ على جهازك.", .caption, Purple) }.padding(.horizontal, 14).padding(.vertical, 7).frame(maxWidth: .infinity, alignment: .leading).background(Tint2) } }
            .safeAreaInset(edge: .bottom, spacing: 0) { if let h = near { button(h) } }
    }
    private func button(_ h: J) -> some View {
        let live = h["liveAt"].yes, who = Store.shared.me?.student == true ? h["supervisor"].s : h["student"]["name"].s
        return Button { buzz(); Store.shared.go("/app/live/" + h["id"].s) } label: {
            HStack(spacing: 12) { Icon(live ? "live" : "mic", 23, .white); VStack(alignment: .leading, spacing: 0) { Txt(live ? g("ادخل اللقاء الآن", "ادخلي اللقاء الآن") : "اللقاء \(until(h["next"].i, Store.shared.tick))", .medium, .white, lines: 1); Txt("مع \(who)", .caption, .white, lines: 1) }.frame(maxWidth: .infinity, alignment: .leading); Icon("next", 18, .white) }
                .padding(.horizontal, 18).padding(.vertical, 10).background { RoundedRectangle(cornerRadius: 22, style: .continuous).fill(live ? GreenFill : PurpleFill).shadow(color: (live ? Green : Purple).opacity(0.3), radius: 10, y: 6) }
        }.buttonStyle(.plain).padding(.horizontal, 14).padding(.vertical, 8)
    }
}
/// The site's own drawings as images, which is what a tab bar takes.
@MainActor private enum TabIcon {
    private static var made: [String: UIImage] = [:]
    static func of(_ n: String) -> UIImage { if let i = made[n] { return i }; let r = ImageRenderer(content: Icon(n, 26, .black, weight: 1.9)); r.scale = 3; let i = (r.uiImage ?? UIImage()).withRenderingMode(.alwaysTemplate); made[n] = i; return i }
}

private let TITLES: [String: String] = ["/app": "المقرأة", "/app/times": "مواعيدي", "/app/mushaf": "المصحف", "/app/turns": "تلاواتي", "/app/train": "تدريب اليوم", "/app/review": "مراجعة اليوم", "/app/practice": "مدرّب الحفظ", "/app/words": "كلماتي", "/app/quiz": "اختبر نفسك", "/app/notebook": "دفتري", "/app/plan": "الأوراد", "/app/hours": "أوقاتي وإجازاتي", "/app/isnad": "الختمات والإجازات", "/app/log": "سجلّ اللقاءات", "/app/lessons": "الفوائد", "/app/announce": "الرسائل", "/app/requests": "الطلبات", "/app/people": "الناس", "/app/report": "تقرير المقرأة", "/app/automation": "العمل التلقائي", "/app/notices": "الإشعارات", "/app/me": "حسابي"]
@MainActor private func titleOf(_ h: String) -> String {
    if let t = TITLES[h] { return t }
    switch h { case "/app/calendar": return Store.shared.me?.admin == true ? "المواعيد" : "التقويم"; case "/app/students": return g("طلابي", "طالباتي"); case "/app/questions": return g("أسئلة طلابك", "أسئلة طالباتك"); default: break }
    if h.hasSuffix("/mushaf") { return "المصحف" }; if h.hasSuffix("/month") { return "تقرير الشهر" }; if h.hasPrefix("/app/cert/") { return "شهادة إتمام" }; if h.hasPrefix("/app/ijazah/") { return "الإجازة" }; return ""
}

struct Screen: View {
    let href: String
    private var id: String { let p = href.split(separator: "/"); return p.count > 2 ? String(p[2]) : "" }
    var body: some View {
        if href == "/app/notices" { NoticesScreen() } else if href == "/app/me" { MeScreen() } else if href.hasPrefix("/app/cert/") { CertScreen(id: id) } else if href.hasPrefix("/app/ijazah/") { IjazahScreen(id: id) }
        else { switch Store.shared.me?.role { case "student": student; case "supervisor": sheikh; case "admin": admin; default: EmptyView() } }
    }
    @ViewBuilder private var student: some View {
        switch href { case "/app/times": TimesScreen(); case "/app/mushaf": MushafScreen(); case "/app/turns": TurnsScreen(); case "/app/train": TrainScreen(); case "/app/review": ReviewScreen(); default: study }
    }
    @ViewBuilder private var study: some View {
        switch href { case "/app/practice": PracticeScreen(); case "/app/words": WordsScreen(); case "/app/quiz": QuizScreen(); case "/app/notebook": NotebookScreen(); case "/app/month": MonthScreen(path: "/student/month"); default: StudentToday() }
    }
    @ViewBuilder private var sheikh: some View {
        switch href { case "/app/calendar": SheikhCalendar(); case "/app/students": StudentsScreen(); case "/app/plan": PlanScreen(); case "/app/hours": HoursScreen(); case "/app/isnad": IsnadScreen(); case "/app/questions": QuestionsScreen(); default: more }
    }
    @ViewBuilder private var more: some View {
        switch href { case "/app/log": LogScreen(); case "/app/lessons": LessonsScreen(); case "/app/announce": AnnounceScreen(); case "/app/mushaf": MushafScreen(); case "/app": SheikhToday(); default: file }
    }
    @ViewBuilder private var file: some View { if href.hasSuffix("/mushaf") { MushafScreen(student: id) } else if href.hasSuffix("/month") { MonthScreen(path: "/supervisor/students/\(id)/month") } else if href.hasPrefix("/app/students/") { StudentScreen(id: id) } else { SheikhToday() } }
    @ViewBuilder private var admin: some View {
        switch href { case "/app/requests": RequestsScreen(); case "/app/calendar": AdminCalendar(); case "/app/people": PeopleScreen(); case "/app/report": ReportScreen(); case "/app/announce": AnnounceScreen(); case "/app/automation": AutomationScreen(); case "/app": AdminToday(); default: person }
    }
    @ViewBuilder private var person: some View { if href.hasSuffix("/month") { MonthScreen(path: "/admin/people/\(id)/month") } else if href.hasPrefix("/app/people/") { PersonScreen(id: id) } else { AdminToday() } }
}
