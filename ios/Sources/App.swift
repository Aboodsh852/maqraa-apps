import BackgroundTasks
import FirebaseMessaging
import SwiftUI
import UserNotifications

@main struct MaqraaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene { WindowGroup { Root().environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "ar")).tint(Purple) } }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, MessagingDelegate {
    /// A tap that opened the app from nothing waits here until it is known who is signed in.
    @MainActor static var waiting: String?
    /// To the screen a notice, a widget or the icon speaks of.
    @MainActor static func lead(_ h: String) { let s = Store.shared; if s.ready && s.me != nil { s.visit(h) } else { waiting = h } }
    func application(_ app: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let c = UNUserNotificationCenter.current(); c.delegate = self
        c.setNotificationCategories([UNNotificationCategory(identifier: "meet", actions: [UNNotificationAction(identifier: "enter", title: "ادخل اللقاء", options: [.foreground]), UNNotificationAction(identifier: "move", title: "انقله أو اعتذر", options: [.foreground])], intentIdentifiers: [])])
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Notify.task, using: nil) { t in
            Notify.schedule(); let work = Task { await Notify.look(); t.setTaskCompleted(success: !Task.isCancelled) }; t.expirationHandler = { work.cancel() }
        }
        Push.start(self); return true
    }
    /// Held under the icon: «ادخل لقائي», «جلسة اليوم»… Here when the app was asleep, in Doors when it is awake.
    func application(_ app: UIApplication, configurationForConnecting n: UISceneSession, options o: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let x = o.shortcutItem, let h = Outside.quick(x.type) { Self.waiting = h }
        let c = UISceneConfiguration(name: n.configuration.name, sessionRole: n.role); c.delegateClass = Doors.self; return c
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
        let href = r.notification.request.content.userInfo["u"] as? String ?? "/app/notices", move = r.actionIdentifier == "move"
        await MainActor.run { AppDelegate.lead(move ? (Keychain.get("me")?.contains("student") == true ? "/app/times" : "/app/calendar") : href) }
    }
}
/// What the phone hands to a window that is already open.
final class Doors: NSObject, UIWindowSceneDelegate {
    func windowScene(_ w: UIWindowScene, performActionFor x: UIApplicationShortcutItem, completionHandler done: @escaping (Bool) -> Void) {
        let h = Outside.quick(x.type); if let h { AppDelegate.lead(h) }; done(h != nil)
    }
}

// ───── What one screen leaves for the next. A class keeps its fields where it is born, so these stand beside the Store ─────
@MainActor @Observable final class Errand {
    static let shared = Errand()
    var span: Span?
    var step = ""
    var text = ""
    var asked = false
    var spot: Ref3?
}
extension Store {
    /// The passage the trainer, the self-test or the follower is asked for.
    var span: Span? { get { Errand.shared.span } set { Errand.shared.span = newValue } }
    /// The step of the day's session to begin with.
    var step: String { get { Errand.shared.step } set { Errand.shared.step = newValue } }
    /// Words left for a screen: «+names» to add, «reports», or «?a sentence» for the helper.
    var text: String { get { Errand.shared.text } set { Errand.shared.text = newValue } }
    /// A word looked for: the mushaf marks its line.
    var spot: Ref3? { get { Errand.shared.spot } set { Errand.shared.spot = newValue } }
    /// «اطلب»: the helper is open.
    var asked: Bool { get { Errand.shared.asked } set { Errand.shared.asked = newValue } }

    var here: String { paths[tab]?.last ?? tab }
    func stepBack() { if paths[tab]?.isEmpty == false { paths[tab]?.removeLast() } }
    /// «/app/live» alone means the nearest meeting: a widget or the icon does not know which.
    func whole(_ h: String) -> String {
        if h.isEmpty { return "/app" }
        guard h == "/app/live" else { return h }
        guard let m = me, !m.admin, let d = kept(home) else { return "/app" }
        let pairs: [J] = d["halaqat"].list, now = nowMs()
        if let x = pairs.first(where: { openNow($0, now) }) { return "/app/live/" + x["id"].s }
        var sorry: [J] = d["excuses"].list
        if m.student { sorry = []; for x in pairs { for t in x["excused"].list { sorry.append(J(["halaqa": x["id"].s, "at": t.i] as [String: Any])) } } }
        let l: [Meet] = agenda(pairs, now - 30 * MIN, now + DAY, now, d["met"].list, sorry)
        guard let next = l.first(where: { $0.open }), next.at - now < HOUR else { return "/app" }
        return "/app/live/" + next.h["id"].s
    }
    func visit(_ raw: String) { link = ""; let h = whole(raw); if h != here { go(h) } }
    /// Signing out by one's own hand also forgets what this phone kept for him alone.
    func goodbye() async {
        await signOut(); Takes.shared.forget(); Flags.shared.clear(); UserDefaults.standard.removeObject(forKey: "pact"); UserDefaults.standard.removeObject(forKey: "found")
        UserDefaults.standard.removeObject(forKey: "recited"); Handy.forget()
        Khatmas.shared.save(nil); Daily.set("day", nil, "", "", ""); Dates.on = false; Dates.drop(); Outside.clear()
    }
}

struct Root: View {
    @Environment(\.scenePhase) private var phase
    @State private var welcomed = Studio.demo || UserDefaults.standard.bool(forKey: "welcomed")
    private var s: Store { Store.shared }
    var body: some View {
        inside.frame(maxWidth: .infinity, maxHeight: .infinity).background { Air() }.foregroundStyle(Purple)
            .overlay(alignment: .bottom) { ToastView().padding(.bottom, s.me == nil || !s.link.isEmpty ? 10 : 92) }
            .task { if !s.ready { await s.boot() }; await Studio.pose(); arrive() }
            .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(15)); s.tick = nowMs() } }
            .onChange(of: s.me?.code) { old, new in if old != nil && new == nil { Outside.clear() }; arrive() }
            .onOpenURL { come($0) }
            .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { a in if let u = a.webpageURL { s.open(u) } }
            .onChange(of: phase) { _, p in if p == .background { Notify.schedule() } else if p == .active { s.tick = nowMs() } }
            .preferredColorScheme(Shade.shared.scheme).dynamicTypeSize(Ease.shared.least...)
    }
    @ViewBuilder private var inside: some View {
        if !s.ready { Wave(n: 13) { 0.5 }.frame(width: 120, height: 56) }
        else if !s.link.isEmpty { gate }
        else if s.me != nil { Shell() }
        else if welcomed { LoginScreen() }
        else { Welcome { UserDefaults.standard.set(true, forKey: "welcomed"); withAnimation { welcomed = true } } }
    }
    private func arrive() { guard s.me != nil, s.ready else { return }; Push.on(); if let h = AppDelegate.waiting { AppDelegate.waiting = nil; s.visit(h) } }
    private func come(_ u: URL) {
        if u.scheme == "maqraa" { AppDelegate.lead(Outside.path(from: u) ?? u.path()); return }
        s.open(u); if s.me == nil && s.link.isEmpty { AppDelegate.waiting = u.path() }
    }
    @ViewBuilder private var gate: some View {
        let p = s.link.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).map(String.init), f = p.count > 1 ? p[1] : ""
        switch p[0] { case "/app/activate": ActivateScreen(token: f).id(f); case "/app/follow": FollowScreen(token: f).id(f); case "/app/verify": VerifyScreen(ref: f).id(f); default: JoinScreen() }
    }
}

// ───── Four doors, each keeping its own way; the page's name above, the floating bar below ─────
/// Screens with work of their own at the foot: the bar steps aside.
func standsAlone(_ h: String) -> Bool { h == "/app/session" || h == "/app/recite" || h == "/app/deck" || h == "/app/season" || h == "/app/challenge" }
/// The two that are drawn by themselves from head to foot.
private func bare(_ h: String) -> Bool { h == "/app" || h == "/app/challenge" }
/// Where the text or the voice is the whole screen no sky is drawn: a sky over the Quran would be a picture beside it. These keep a slim bar with their name.
func skyless(_ h: String) -> Bool { h == "/app/live" || h == "/app/recite" || h == "/app/season" || h.hasSuffix("/mushaf") || h.hasPrefix("/app/cert/") || h.hasPrefix("/app/ijazah/") }
private struct LiveDoor: Identifiable { let id: String }
private struct Shell: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var scheme
    private var s: Store { Store.shared }
    private var tabs: [Tab] { TABS[s.me?.role ?? ""] ?? [] }
    /// Each home page that arrives is a new one, whoever asked for it.
    private var stamp: ObjectIdentifier? { guard let v = s.data[s.home]?.v else { return nil }; return ObjectIdentifier(v as AnyObject) }
    var body: some View {
        ZStack { doors; Footing(tabs: tabs, near: hushed ? nil : near) }
            .onChange(of: overSky, initial: true) { _, on in ClockInk.shared.set(on ? .lightContent : nil) }
            .onDisappear { ClockInk.shared.set(nil) }
            .task(id: "\(s.me?.code ?? "")\(phase == .active)") { await watch() }
            .onChange(of: stamp, initial: true) { keep() }
            .fullScreenCover(item: Binding<LiveDoor?>(get: { s.live.map { LiveDoor(id: $0) } }, set: { s.live = $0?.id })) { x in room(x.id) }
            .sheet(isPresented: Binding<Bool>(get: { s.asked }, set: { s.asked = $0 })) { HelperSheet() }
    }
    private var atHome: Bool { s.tab == "/app" && (s.paths["/app"] ?? []).isEmpty }
    /// At home the sky's own button leads to the meeting: while it is in sight the bar's middle stays «اطلب», so that one thing is green.
    private var hushed: Bool {
        if atHome { return Sight.shared.button && (near.map { $0["id"].s == Sight.shared.meet } ?? true) }
        let shown: String = Sight.shared.doors[s.here] ?? ""
        return !shown.isEmpty && near.map { $0["id"].s == shown } == true
    }
    /// By day the clock above is written in white over a sky, and the phone's way over every page that has risen to it.
    private var overSky: Bool {
        if !s.ready || scheme != .light || s.live != nil || phase == .background { return false }
        if atHome { return Sight.shared.light }
        if s.here == "/app/challenge" { return Sight.shared.elsewhere }
        return !skyless(s.here) && Sight.shared.skies[s.here] != false // every inner page begins with its sky
    }
    private var doors: some View {
        TabView(selection: Binding<String>(get: { s.tab }, set: { s.tab = $0 })) {
            ForEach(tabs) { t in door(t).toolbar(.hidden, for: .tabBar).tag(t.href) }
        }
    }
    private func door(_ t: Tab) -> some View {
        NavigationStack(path: Binding<[String]>(get: { s.paths[t.href] ?? [] }, set: { s.paths[t.href] = $0 })) {
            Screen(href: t.href).modifier(Dress(href: t.href, root: true))
                .navigationDestination(for: String.self) { h in Screen(href: h).modifier(Dress(href: h, root: false)) }
        }
    }
    private func room(_ id: String) -> some View {
        RoomScreen(id: id).id(id).environment(\.boxed, true).environment(\.layoutDirection, .rightToLeft).foregroundStyle(Purple).preferredColorScheme(Shade.shared.scheme)
    }
    private func watch() async {
        if s.data[s.home] == nil, let k = s.kept(s.home) { s.data[s.home] = k } // the last page shows at once
        while !Task.isCancelled && phase == .active {
            await s.load(s.home); if s.me == nil { return }
            await s.load("/notices"); if let d = s.data["/notices"] { Notify.saw(d) }
            try? await Task.sleep(for: .seconds(s.me?.admin == true ? 45 : 40))
        }
    }
    /// From the last home page: the phone's own reminders, the widgets, the icon and the calendar.
    private func keep() { guard let me = s.me, let d = s.data[s.home] else { return }; if !me.admin { Remind.plan(home: d, role: me.role) }; Outside.keep(d, me) }
    /// The meeting that is open now, or begins within three quarters of an hour, and that nobody was excused from.
    private var near: J? {
        guard let me = s.me, !me.admin, let d = s.data[s.home] else { return nil }
        let l: [J] = d["halaqat"].list.filter { soon($0, d, me) }
        return l.min { rank($0) < rank($1) }
    }
    private func rank(_ h: J) -> Int { openNow(h, s.tick) ? 0 : nextAt(h, s.tick) }
    private func soon(_ h: J, _ d: J, _ me: Me) -> Bool {
        if openNow(h, s.tick) { return true }
        let at: Int = nextAt(h, s.tick); if at == 0 || at - s.tick >= 45 * MIN { return false }
        if me.student { return !h["excused"].list.contains { $0.i == at } }
        let id = h["id"].s; return !d["excuses"].list.contains { $0["halaqa"].s == id && $0["at"].i == at }
    }
}

/// What every page wears. Most have a low sky of their own, and need only be told where they stand; the others have their name above, the maqraa's air behind, and room left for the bar at their foot.
private struct Dress: ViewModifier {
    let href: String, root: Bool
    private var playing: Bool { Recite.shared.mini && href != "/app/recite" }
    private var foot: CGFloat { standsAlone(href) ? 28 : playing ? 176 : 106 }
    func body(content: Content) -> some View {
        if skyless(href) { dressed(content) } else { alone(content) }
    }
    /// The day's session holds pages inside it, and they draw no sky.
    private var stands: Wear? { bare(href) || href == "/app/session" ? nil : Wear(href: href, root: root, alone: standsAlone(href)) }
    private func alone(_ content: Content) -> some View {
        content.environment(\.wear, stands).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { if root { SwipeBack().frame(width: 0, height: 0) } }.background { SheetFoot.ignoresSafeArea() }
            .toolbar(.hidden, for: .navigationBar).toolbar(.hidden, for: .tabBar)
    }
    private func dressed(_ content: Content) -> some View {
        content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .safeAreaInset(edge: .top, spacing: 0) { VStack(spacing: 0) { Head_(href: href, root: root); OfflineLine() }.background { HeadAir() } }
            .safeAreaInset(edge: .bottom, spacing: 0) { if standsAlone(href) && playing { Color.clear.frame(height: 74) } } // the player floats there
            .background { if root { SwipeBack().frame(width: 0, height: 0) } }
            .background { Air() }
            .environment(\.foot, foot).environment(\.boxed, true).environment(\.wear, nil)
            .toolbar(.hidden, for: .navigationBar).toolbar(.hidden, for: .tabBar)
    }
}
/// The lavender that Air lets down from above, by day and by night.
private let Dawn = Color(uiColor: UIColor(dynamicProvider: { (t: UITraitCollection) -> UIColor in
    t.userInterfaceStyle == .dark ? UIColor(red: 43 / 255, green: 33 / 255, blue: 96 / 255, alpha: 1) : UIColor(red: 230 / 255, green: 222 / 255, blue: 252 / 255, alpha: 1)
}))
/// The page's own air again, behind its name: what scrolls passes under it and dissolves, and no seam is seen. The same light as Air, measured from the top of the whole page.
private struct HeadAir: View {
    private func light(_ z: CGSize) -> RadialGradient {
        let y: CGFloat = -0.04 * UIScreen.main.bounds.height / max(1, z.height)
        return RadialGradient(colors: [Dawn, Dawn.opacity(0)], center: UnitPoint(x: 0.1, y: y), startRadius: 0, endRadius: max(1, z.width) * 1.15)
    }
    var body: some View {
        GeometryReader { b in ZStack { Ground; light(b.size) } }
            .mask { VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 8) } }
            .padding(.bottom, -8).ignoresSafeArea(edges: .top).allowsHitTesting(false).accessibilityHidden(true)
    }
}
private struct OfflineLine: View {
    var body: some View {
        ZStack { if Store.shared.offline { line.transition(.opacity) } }.animation(.easeOut(duration: 0.25), value: Store.shared.offline)
    }
    private var line: some View {
        HStack(spacing: 9) { Icon("bell-off", 17); Txt("بلا اتصال. ترى آخر ما حُفظ على جهازك.", .caption, Purple) }
            .padding(.horizontal, 14).padding(.vertical, 7).frame(maxWidth: .infinity, alignment: .leading).background(Tint2, in: Capsule()).padding(.horizontal, 14).padding(.vertical, 3)
    }
}
/// The top of a page that has no sky: its name.
private struct Head_: View {
    let href: String, root: Bool
    private var s: Store { Store.shared }
    private var name: String { s.me?.name ?? "" }
    private var unread: Int { s.data["/notices"]?["unread"].i ?? 0 }
    var body: some View {
        HStack(spacing: 10) {
            if root { face } else { Round("back", "رجوع") { if s.here == href { s.stepBack() } } } // two quick touches go back once
            Txt(titleOf(href), .headline, lines: 1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, alignment: .leading)
            if root { bell }
        }.padding(.horizontal, 16).padding(.vertical, 7)
    }
    private var face: some View {
        Button { buzz(); s.go("/app/me") } label: { Ava(name, s.me?.f ?? false, 48).overlay { Circle().strokeBorder(Paper, lineWidth: 2) } }.buttonStyle(.plain).accessibilityLabel("حسابي")
    }
    private var bell: some View { Round("bell", "الإشعارات") { s.go("/app/notices") }.overlay(alignment: .topLeading) { if unread > 0 { count_.allowsHitTesting(false) } } }
    private var count_: some View {
        Txt(unread > 9 ? "٩+" : ar(unread), .tiny, .white, lines: 1).fixedSize().padding(.horizontal, 4).frame(minWidth: 19, minHeight: 19).background(Leafy, in: Capsule()).padding(1.5).background(Paper, in: Capsule())
            .accessibilityLabel("\(ar(unread)) لم تُقرأ")
    }
}

/// The foot of the app, the same under every page: the player when something is heard, and the bar.
private struct Footing: View {
    let tabs: [Tab], near: J?
    private var here: String { Store.shared.here }
    private var alone: Bool { standsAlone(here) }
    var body: some View {
        GeometryReader { g in
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                if here != "/app/recite" && here != "/app/challenge" { MiniPlayer().padding(.bottom, here == "/app/session" ? 90 : 0) } // over the session's two buttons
                if !alone { Dock(tabs: tabs, near: near).transition(.move(edge: .bottom).combined(with: .opacity)) }
            }
            .padding(.bottom, g.safeAreaInsets.bottom > 0 ? -6 : 8).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background { if !alone { fade } }.ignoresSafeArea(.keyboard, edges: .bottom).animation(.spring(duration: 0.4, bounce: 0.1), value: alone)
    }
    /// The page grows faint before it goes under the bar.
    private var fade: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0); LinearGradient(stops: [.init(color: SheetFoot.opacity(0), location: 0), .init(color: SheetFoot, location: 0.6)], startPoint: .top, endPoint: .bottom).frame(height: 100)
        }.ignoresSafeArea(edges: .bottom).allowsHitTesting(false)
    }
}
/// Four doors and, between them, the one thing most needed now: the meeting when it is near, otherwise «اطلب».
private struct Dock: View {
    let tabs: [Tab], near: J?
    private var s: Store { Store.shared }
    private var live: Bool { near.map { openNow($0, s.tick) } == true }
    /// By night the white pages are deeper than the cards of the others, and the bar with them.
    private var home: Bool { !skyless(s.here) }
    private let dusk = Color(.sRGB, red: 0.17, green: 0.13, blue: 0.38)
    var body: some View {
        ZStack(alignment: .top) { bar.padding(.top, 13); centre }
            .padding(.horizontal, 16).padding(.top, 8).frame(maxWidth: 600).dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
    private var bar: some View {
        HStack(spacing: 0) { ForEach(Array(tabs.enumerated()), id: \.element.id) { i, t in if i == 2 { Color.clear.frame(width: 74, height: 1) }; door(t) } }
            .padding(.horizontal, 9).frame(height: 70)
            .background { Capsule().fill(home ? SheetPaper : Paper).shadow(color: dusk.opacity(0.26), radius: 11, y: 11) }.overlay { Capsule().strokeBorder(Hair, lineWidth: 1).allowsHitTesting(false) }
    }
    private func door(_ t: Tab) -> some View {
        let on = s.tab == t.href, n = waiting(t.href)
        return Button { buzz(); if !on { s.tab = t.href } else if s.here == t.href { Sight.shared.again += 1 } else { s.paths[t.href] = [] } } label: {
            VStack(spacing: 2) {
                ZStack { Capsule().fill(Tint2).scaleEffect(on ? 1 : 0.2).opacity(on ? 1 : 0); Icon(t.icon, 23, Purple, weight: on ? 2.25 : 1.75) }.frame(width: 46, height: 30)
                    .overlay(alignment: .topTrailing) { if n > 0 { Txt(ar(n), .tiny, .white, lines: 1).minimumScaleFactor(0.7).frame(width: 17, height: 17).background(Leafy, in: Circle()) } }
                Txt(t.href == "/app/students" ? g("طلابي", "طالباتي") : t.label, .tiny, Purple, lines: 1).minimumScaleFactor(0.7)
            }.frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        }.buttonStyle(.plain).animation(.spring(duration: 0.35, bounce: 0.3), value: on).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func waiting(_ h: String) -> Int {
        let d = s.data[s.home]
        if h == "/app/requests" { return d?["counts"]["requests"].i ?? 0 }
        if h == "/app" && s.me?.sheikh == true { return d?["halaqat"].list.filter { !$0["swap"].no }.count ?? 0 }
        return 0
    }
    private var sign: String { live ? "live" : near != nil ? "mic" : "voice" }
    private var word: String { live ? g("ادخل", "ادخلي") : near != nil ? "اللقاء" : "اطلب" }
    private var centre: some View {
        Button { buzz(); if let h = near { s.go("/app/live/" + h["id"].s) } else { s.asked = true } } label: { VStack(spacing: 1) { bead; Txt(word, .tiny, Purple, lines: 1).minimumScaleFactor(0.7).frame(width: 72) }.contentShape(Rectangle()) }
            .buttonStyle(DockPress()).accessibilityLabel(near != nil ? (live ? g("ادخل اللقاء", "ادخلي اللقاء") : "اللقاء") : g("قل ما تريد", "قولي ما تريدين"))
    }
    private var bead: some View {
        ZStack {
            if near != nil { Breath(color: live ? Leafy : Solid) }
            Circle().fill(live ? GreenFill : PurpleFill).shadow(color: (live ? Leafy : Solid).opacity(0.5), radius: 8, y: 7)
            Circle().strokeBorder(home ? SheetPaper : Paper, lineWidth: 3); Icon(sign, 26, .white, weight: 2.1)
        }.frame(width: 58, height: 58)
    }
}
private struct DockPress: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.scaleEffect(c.isPressed ? 0.92 : 1).animation(.spring(duration: 0.25, bounce: 0.4), value: c.isPressed) } }
/// The meeting is near: its button breathes.
private struct Breath: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    let color: Color
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calm)) { t in ring(calm ? 0.5 : (t.date.timeIntervalSinceReferenceDate * 0.55).truncatingRemainder(dividingBy: 1)) }.allowsHitTesting(false)
    }
    private func ring(_ v: Double) -> some View { Circle().fill(color.opacity((1 - v) * 0.32)).scaleEffect(1 + v * 0.42) }
}
/// With the phone's own bar hidden, its swipe from the edge falls asleep: this keeps it awake, one for each door's root.
private struct SwipeBack: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Finder { Finder() }
    func updateUIViewController(_ c: Finder, context: Context) {}
    final class Finder: UIViewController, UIGestureRecognizerDelegate {
        override func viewWillAppear(_ a: Bool) { super.viewWillAppear(a); wake() }
        override func viewDidAppear(_ a: Bool) { super.viewDidAppear(a); wake() }
        private func wake() { guard let g = navigationController?.interactivePopGestureRecognizer else { return }; g.isEnabled = true; g.delegate = self }
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { (navigationController?.viewControllers.count ?? 0) > 1 }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy o: UIGestureRecognizer) -> Bool { o is UIPanGestureRecognizer }
    }
}

private let TITLES: [String: String] = ["/app": "المقرأة", "/app/times": "مواعيدي", "/app/mushaf": "المصحف", "/app/turns": "تلاواتي", "/app/train": "تدريب اليوم", "/app/review": "مراجعة اليوم", "/app/practice": "مدرّب الحفظ", "/app/words": "كلماتي", "/app/quiz": "اختبر نفسك", "/app/notebook": "دفتري", "/app/session": "جلسة اليوم", "/app/recite": "المُسمِّع", "/app/khatma": "ختمة التلاوة", "/app/path": "مسيرتي", "/app/deck": "ما ينتظر قرارك",
    "/app/plan": "الأوراد", "/app/hours": "أوقاتي وإجازاتي", "/app/isnad": "الختمات والإجازات", "/app/log": "سجلّ اللقاءات", "/app/lessons": "الفوائد", "/app/announce": "الرسائل", "/app/requests": "الطلبات", "/app/people": "الناس", "/app/report": "نبض المقرأة", "/app/automation": "العمل التلقائي", "/app/notices": "الإشعارات", "/app/me": "حسابي", "/app/more": "كلّ الأدوات", "/app/mirror": "مرآة التلاوة", "/app/voice": "سجّل واسمع نفسك", "/app/letters": "رسائل جاهزة", "/app/alerts": "إعدادات الإشعارات", "/app/find": "ابحث في القرآن", "/app/ready": "هل هاتفي جاهز؟", "/app/season": "حصاد الشهر", "/app/board": "لوحة اليوم", "/app/challenge": "تحدّي الحفظ"]
@MainActor func titleOf(_ h: String) -> String {
    if let t = TITLES[h] { return t }
    switch h { case "/app/calendar": return Store.shared.me?.admin == true ? "المواعيد" : "التقويم"; case "/app/students": return g("طلابي", "طالباتي"); case "/app/questions": return g("أسئلة طلابك", "أسئلة طالباتك"); default: break }
    if h.hasSuffix("/mushaf") { return "المصحف" }; if h.hasSuffix("/month") { return "تقرير الشهر" }
    if h.hasPrefix("/app/students/") { return g("ملفّ الطالب", "ملفّ الطالبة") }; if h.hasPrefix("/app/people/") { return "الملفّ" }
    if h.hasPrefix("/app/cert/") { return "شهادة إتمام" }; if h.hasPrefix("/app/ijazah/") { return "الإجازة" }; return ""
}

struct Screen: View {
    let href: String
    private var id: String { let p = href.split(separator: "/"); return p.count > 2 ? String(p[2]) : "" }
    private var me: Me? { Store.shared.me }
    var body: some View {
        if bare(href) { own } else if href == "/app/notices" { NoticesScreen() } else if href == "/app/me" { MeScreen() } else if href == "/app/more" { MoreScreen() } else if href == "/app/alerts" { AlertsScreen() } else if href.hasPrefix("/app/cert/") { CertScreen(id: id) } else if href.hasPrefix("/app/ijazah/") { IjazahScreen(id: id) }
        else if href == "/app/find" { FindScreen() } else if href == "/app/ready" && me?.admin == false { ReadyScreen() } else if href == "/app/season" && me?.admin == false { SeasonScreen() }
        else if href == "/app/live" { Nearest() } else if href == "/app/khatma" && me?.admin == false { KhatmaScreen() } else if href == "/app/deck" && me?.student == false { DeckScreen() } else if href == "/app/letters" && me?.student == false { LettersScreen() }
        else { switch me?.role { case "student": student; case "supervisor": sheikh; case "admin": admin; default: EmptyView() } }
    }
    @ViewBuilder private var own: some View { if href == "/app" { HomeScreen() } else if me?.admin == false { ChallengeScreen() } else { Astray() } }
    @ViewBuilder private var student: some View {
        switch href { case "/app/times": TimesScreen(); case "/app/mushaf": MushafScreen(); case "/app/turns": TurnsScreen(); case "/app/train": TrainScreen(); case "/app/review": ReviewScreen(); default: study }
    }
    @ViewBuilder private var study: some View {
        switch href { case "/app/practice": PracticeScreen(); case "/app/words": WordsScreen(); case "/app/quiz": QuizScreen(); case "/app/notebook": NotebookScreen(); case "/app/month": MonthScreen(path: "/student/month"); default: road }
    }
    @ViewBuilder private var road: some View {
        switch href { case "/app/session": SessionScreen(); case "/app/recite": TasmeeScreen(); case "/app/path": PathScreen(); case "/app/mirror": MirrorScreen(); case "/app/voice": VoiceScreen(); default: Astray() }
    }
    @ViewBuilder private var sheikh: some View {
        switch href { case "/app/calendar": SheikhCalendar(); case "/app/students": StudentsScreen(); case "/app/plan": PlanScreen(); case "/app/hours": HoursScreen(); case "/app/isnad": IsnadScreen(); case "/app/questions": QuestionsScreen(); default: more }
    }
    @ViewBuilder private var more: some View {
        switch href { case "/app/log": LogScreen(); case "/app/lessons": LessonsScreen(); case "/app/announce": AnnounceScreen(); case "/app/mushaf": MushafScreen(); default: file }
    }
    @ViewBuilder private var file: some View { if href.hasSuffix("/mushaf") { MushafScreen(student: id) } else if href.hasSuffix("/month") { MonthScreen(path: "/supervisor/students/\(id)/month") } else if href.hasPrefix("/app/students/") { StudentScreen(id: id) } else { Astray() } }
    @ViewBuilder private var admin: some View {
        switch href { case "/app/requests": RequestsScreen(); case "/app/calendar": AdminCalendar(); case "/app/people": PeopleScreen(); case "/app/report": ReportScreen(); case "/app/announce": AnnounceScreen(); case "/app/automation": AutomationScreen(); case "/app/board": BoardScreen(); case "/app/mushaf": MushafScreen(); default: person }
    }
    @ViewBuilder private var person: some View { if href.hasSuffix("/month") { MonthScreen(path: "/admin/people/\(id)/month") } else if href.hasPrefix("/app/people/") { PersonScreen(id: id) } else { Astray() } }
}
/// An address that is not of his screens.
private struct Astray: View {
    private func home() { let s = Store.shared; s.paths[s.tab] = []; s.tab = "/app"; s.paths["/app"] = [] }
    var body: some View { Page(sky: Low(say: "لم نجد هذه الصفحة", line: "لعلّها لحسابٍ آخر، أو أُزيلت").button("إلى صفحتي الأولى", "day", act: home)) { Blank("search") } }
}
/// Someone asked for «the meeting» without saying which: the page steps back and the nearest opens in its place.
private struct Nearest: View { var body: some View { Color.clear.task { try? await Task.sleep(for: .milliseconds(450)); let s = Store.shared; if s.here == "/app/live" { s.stepBack(); s.visit("/app/live") } } } }
