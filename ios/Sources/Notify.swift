import BackgroundTasks
import FirebaseCore
import FirebaseMessaging
import UIKit
import UserNotifications

// Three roads to the phone, so a reminder is never lost:
// 1. the meeting's own alarm, set on the phone from the last known times, which rings with no network at all;
// 2. instant push, once GoogleService-Info.plist is in the app;
// 3. a quiet look at the server whenever the system allows it, for whatever push did not bring.
enum Notify {
    static let task = "org.alerteqaa.maqraa.look"
    private static var center: UNUserNotificationCenter { .current() }
    private static let keep = UserDefaults.standard
    /// Also forgets every reminder of the account that signed out.
    static func clear() { center.removeAllDeliveredNotifications(); center.setBadgeCount(0); if Keychain.get("cookie") == nil { center.removeAllPendingNotificationRequests(); keep.removeObject(forKey: "noticed"); keep.removeObject(forKey: "seen"); keep.removeObject(forKey: Daily.shelf) } }
    static func allowed() async -> Bool { let s = await center.notificationSettings().authorizationStatus; return s == .authorized || s == .provisional || s == .ephemeral }
    static func ask() async -> Bool {
        if await center.notificationSettings().authorizationStatus == .denied { await MainActor.run { if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) } }; return false }
        let ok = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        if ok { await MainActor.run { Push.on() } }; return ok
    }
    static func content(_ title: String, _ body: String, _ href: String, meet: Bool) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent(); c.title = title; c.body = body; c.sound = .default; c.userInfo = ["u": href]; c.threadIdentifier = meet ? "meet" : "news"; if href.hasPrefix("/app/live/") { c.categoryIdentifier = "meet" }; return c
    }
    static func show(_ id: String, _ title: String, _ body: String, _ href: String, meet: Bool = false) { center.add(UNNotificationRequest(identifier: id, content: content(title, body, href, meet: meet), trigger: nil)) }
    /// Shown once, whichever road brought it first.
    static func fresh(_ id: String) -> Bool { var l = keep.stringArray(forKey: "seen") ?? []; if l.contains(id) { return false }; l.append(id); keep.set(Array(l.suffix(150)), forKey: "seen"); return true }
    static func saw(_ d: J) { if let t = d["notices"].list.first?["at"].i { keep.set(max(t, keep.integer(forKey: "noticed")), forKey: "noticed") } else if keep.integer(forKey: "noticed") == 0 { keep.set(nowMs(), forKey: "noticed") }; center.setBadgeCount(d["unread"].i) }
    static func look() async {
        guard Api.cookie != nil, let d = try? await Api.get("/notices") else { return }
        let last = keep.integer(forKey: "noticed")
        let new: [J] = last > 0 && !Push.live ? d["notices"].list.filter { !$0["read"].yes && $0["at"].i > last } : []
        var held = false
        if !new.isEmpty {
            let p = try? await Api.get("/push"), mute: [String] = p?["mute"].list.map { $0.s } ?? []
            let t = Calendar.current.dateComponents([.hour, .minute], from: Date()), m = (t.hour ?? 12) * 60 + (t.minute ?? 0), night = m >= 1350 || m < 390
            for n in new.reversed() {
                let kind = n["kind"].s, meet = kind == "halaqa"
                if mute.contains(kind) { continue }
                if night && !meet { held = true; continue } // left for the morning
                if fresh(n["id"].s) { show(n["id"].s, n["title"].s, n["body"].s, n["href"].s, meet: meet) }
            }
        }
        if !held { saw(d) }
        let kept: Any? = Keychain.get("me").flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) }
        let u = J(kept), role = u["role"].s
        if role == "student" || role == "supervisor", let h = try? await Api.get("/\(role)/home") {
            await Remind.plan(home: h, role: role)
            await Outside.tell(h, Me(name: u["name"].s, role: role, gender: u["gender"].s, code: u["code"].s, child: u["child"].yes)) // the widgets, the island and the calendar with it
        }
    }
    static func schedule() { let r = BGAppRefreshTaskRequest(identifier: task); r.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60); try? BGTaskScheduler.shared.submit(r) }
}

/// The meeting's reminders on the phone itself: before it by what its owner chose, and at its hour.
enum Remind {
    static var lead: Int { get { let v = UserDefaults.standard.integer(forKey: "lead"); return v == 0 ? 30 : v } set { UserDefaults.standard.set(newValue, forKey: "lead") } }
    @MainActor static func plan(home: J, role: String) {
        let now = nowMs(), pairs = home["halaqat"].list, before = lead
        let sorry = role == "student" ? pairs.flatMap { h in h["excused"].list.map { J(["halaqa": h["id"].s, "at": $0.i] as [String: Any]) } } : home["excuses"].list
        let next = agenda(pairs, now, now + 15 * DAY, now, [], sorry).filter { $0.state == "next" }.prefix(12); var list: [UNNotificationRequest] = []
        for m in next {
            let who = role == "student" ? m.h["supervisor"].s : m.h["student"]["name"].s, href = "/app/live/" + m.h["id"].s, wird = m.h["portion"].span.map { "\nالوِرد: " + spanText($0) } ?? ""
            for (at, id, title, body) in [(m.at - before * MIN, "a", "لقاؤك بعد \(count(before, "دقيقة", "دقيقتين", "دقائق", "دقيقة"))", "مع \(who)\(wird)"), (m.at, "b", "حان وقت لقائك", "مع \(who)")] where at > now + 2000 {
                let c = Notify.content(title, body, href, meet: true); c.interruptionLevel = .active
                list.append(UNNotificationRequest(identifier: "al-\(m.id)-\(id)", content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: Double(at - now) / 1000, repeats: false)))
            }
        }
        let center = UNUserNotificationCenter.current(), new = list
        center.getPendingNotificationRequests { old in center.removePendingNotificationRequests(withIdentifiers: old.map(\.identifier).filter { $0.hasPrefix("al-") }); for r in new { center.add(r) } }
    }
}

/// What he asked to be told every day, at the hour he chose: the phone repeats it by itself, open or closed.
enum Daily {
    static let shelf = "daily"
    private static var all: [String: Int] { UserDefaults.standard.dictionary(forKey: shelf) as? [String: Int] ?? [:] }
    /// The minute of the day, below zero when it was not asked for.
    static func minute(_ id: String) -> Int { all[id] ?? -1 }
    static func set(_ id: String, _ minute: Int?, _ title: String, _ body: String, _ href: String) {
        var l: [String: Int] = all; l[id] = minute; UserDefaults.standard.set(l, forKey: shelf)
        let center = UNUserNotificationCenter.current(), name = "dy-" + id
        guard let m = minute else { center.removePendingNotificationRequests(withIdentifiers: [name]); return }
        var at = DateComponents(); at.hour = m / 60 % 24; at.minute = m % 60
        // One of the same name takes the place of the last.
        center.add(UNNotificationRequest(identifier: name, content: Notify.content(title, body, href, meet: false), trigger: UNCalendarNotificationTrigger(dateMatching: at, repeats: true)))
    }
}

/// Instant push. The phone's address goes to the server with the session, and leaves with it.
enum Push {
    static let able = Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist") != nil
    static var live: Bool { get { UserDefaults.standard.bool(forKey: "push") } set { UserDefaults.standard.set(newValue, forKey: "push") } }
    @MainActor static func start(_ d: MessagingDelegate) { if able && FirebaseApp.app() == nil { FirebaseApp.configure(); Messaging.messaging().delegate = d } }
    @MainActor static func on() { guard able, Api.cookie != nil else { return }; Task { if await Notify.allowed() { UIApplication.shared.registerForRemoteNotifications(); if let t = Messaging.messaging().fcmToken { await send(token: t) } } } }
    static func send(token: String) async { guard Api.cookie != nil else { return }; live = (try? await Api.post("/push/app", ["platform": "ios", "token": token])) != nil }
    static func off() async { if live { _ = try? await Api.post("/push/app/off") }; live = false }
}
