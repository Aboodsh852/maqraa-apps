import ActivityKit
import AppIntents
import EventKit
import UIKit
import WidgetKit

// What the maqraa shows outside its own window: on the home screen and the locked one, in the island, under the icon,
// in the phone's calendar, and when Siri is asked. The widgets themselves are in ios/Widgets, and know only the card written here.
enum Outside {
    /// From the last known home page: called whenever it changes.
    static func keep(_ home: J, _ me: Me) {
        if Thread.isMainThread { MainActor.assumeIsolated { tell(home, me) } } else { Task { @MainActor in tell(home, me) } }
    }
    @MainActor static func tell(_ home: J, _ me: Me) {
        let now: Int = nowMs()
        let pairs: [J] = home["halaqat"].list
        let sorry: [J] = me.student ? excused(pairs) : home["excuses"].list
        let met: [J] = me.student ? [] : home["met"].list
        let far: Int = now + (me.admin ? 3 : 28) * DAY // the manager's home holds every pair of the maqraa
        let ahead: [Meet] = agenda(pairs, now - 3 * HOUR, far, now, met, sorry).filter { $0.open }

        var mine = ""
        if me.student, let x = wird(pairs) { mine = spanText(x) }
        var c = OutCard()
        c.role = me.role
        c.female = me.f
        c.wird = mine
        for m in ahead.prefix(12) { c.meets.append(brief(m, me, mine)) }
        c.day = amman(now)
        c.run = home["run"].i
        if me.student {
            let steps = stepsOf(home, Store.shared.kept("/student/progress"))
            c.done = steps.filter { $0.done }.count
            c.all = steps.count
        } else {
            let start: Int = midnight(now)
            let day: [Meet] = agenda(pairs, start, start + DAY, now, met, sorry).filter { $0.state != "off" }
            c.done = day.filter { $0.state == "done" || $0.state == "away" }.count
            c.all = day.count
        }
        khatma(&c)
        if c != OutStore.read() { OutStore.write(c); WidgetCenter.shared.reloadAllTimelines() }

        hold(me)
        if me.admin { return }
        Dates.sync(ahead, me)
        Island.tend(ahead.first, me, c.meets.first?.wird ?? "")
    }
    /// The khatma has moved: the widgets are told of it.
    static func refresh() {
        Task { @MainActor in
            guard var c = OutStore.read(), c.day == amman(nowMs()) else { return }
            let old: OutCard = c
            khatma(&c)
            if c != old { OutStore.write(c); WidgetCenter.shared.reloadAllTimelines() }
        }
    }
    /// No one is signed in: nothing of him stays outside.
    static func clear() {
        OutStore.write(nil)
        WidgetCenter.shared.reloadAllTimelines()
        Dates.drop()
        Task { @MainActor in UIApplication.shared.shortcutItems = []; Island.end() }
    }

    @MainActor private static func khatma(_ c: inout OutCard) {
        guard c.role != "admin", let k = Khatmas.shared.now else { c.khatma = -1; c.pages = 0; return }
        c.khatma = min(100, k.read * 100 / 604)
        c.pages = k.done ? 0 : k.due(c.day)
    }
    private static func excused(_ pairs: [J]) -> [J] {
        var out: [J] = []
        for h in pairs { for t in h["excused"].list { out.append(J(["halaqa": h["id"].s, "at": t.i] as [String: Any])) } }
        return out
    }
    /// What the student is memorising now.
    static func wird(_ pairs: [J]) -> Span? { pairs.filter { $0["kind"].s != "tafsir" }.compactMap { $0["portion"].span }.first }
    private static func brief(_ m: Meet, _ me: Me, _ mine: String) -> OutMeet {
        let theirs: String = m.h["portion"].span.map { spanText($0) } ?? ""
        return OutMeet(id: m.h["id"].s, at: m.at, minutes: long(m), who: me.student ? m.h["supervisor"].s : m.who, wird: me.student ? mine : theirs)
    }
    static func long(_ m: Meet) -> Int { let n = m.h["duration"].i; return n > 0 ? n : 30 }
    static func date(_ ms: Int) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }

    // ───── Coming in from outside ─────
    /// maqraa://open/app/session → /app/session. What is not of the maqraa is nothing.
    static func path(from u: URL) -> String? {
        guard u.scheme?.lowercased() == "maqraa" else { return nil }
        let host: String = u.host(percentEncoded: false) ?? "", rest: String = u.path(percentEncoded: false)
        let whole: String = host.isEmpty || host == "open" ? rest : "/" + host + rest
        if whole.isEmpty || whole == "/" { return "/app" }
        return whole == "/app" || whole.hasPrefix("/app/") ? whole : nil
    }
    /// A touch held under the icon: each is named by the very screen it opens.
    static func quick(_ type: String) -> String? { type.hasPrefix("/app") ? type : nil }
    /// Held under the icon: straight to what is needed most.
    @MainActor private static func hold(_ me: Me) {
        let l: [(String, String, String)]
        if me.student {
            l = [("/app/live", "ادخل لقائي", "dot.radiowaves.left.and.right"), ("/app/session", "جلسة اليوم", "play"), ("/app/recite", "سمّع لي", "mic"), ("/app/mushaf", "المصحف", "book")]
        } else if me.sheikh {
            l = [("/app/live", "ابدأ اللقاء", "dot.radiowaves.left.and.right"), ("/app/deck", "ما ينتظرني", "bolt"), ("/app/calendar", "التقويم", "calendar"), ("/app/students", me.f ? "طالباتي" : "طلابي", "person.2")]
        } else {
            l = [("/app/deck", "ما ينتظرني", "bolt"), ("/app/requests", "الطلبات", "tray"), ("/app/report", "نبض المقرأة", "chart.bar"), ("/app/people", "الناس", "person.2")]
        }
        let app = UIApplication.shared
        let old: [String] = (app.shortcutItems ?? []).map { $0.type + $0.localizedTitle }
        let new: [String] = l.map { $0.0 + $0.1 }
        if old == new { return }
        app.shortcutItems = l.map { x in
            UIApplicationShortcutItem(type: x.0, localizedTitle: x.1, localizedSubtitle: nil, icon: UIApplicationShortcutIcon(systemImageName: x.2), userInfo: nil)
        }
    }
}

// ───── The nearest meeting, on the locked screen and in the island ─────
/// It begins three quarters of an hour before the meeting, if the app is open then, and goes when the meeting is over.
@MainActor private enum Island {
    private static let name = "island"
    static func tend(_ next: Meet?, _ me: Me, _ wird: String) {
        let now: Int = nowMs()
        guard let m = next, m.at - now <= 45 * MIN else { end(); return }
        let id: String = m.h["id"].s
        end(except: id)
        let live: Bool = m.state == "live"
        let phase: MeetAttributes.Phase = live ? .open : (now < m.at ? .soon : .due)
        let state = MeetAttributes.ContentState(phase: phase, at: Outside.date(m.at), wird: wird)
        let over: Int = m.at + Outside.long(m) * MIN
        // When this moment comes and the app has said nothing new, the phone itself goes on to what follows (LiveNow).
        let old: Int = phase == .soon ? m.at : (live ? max(over, now + 30 * MIN) : over)
        let content = ActivityContent(state: state, staleDate: Outside.date(old))
        if let a = Activity<MeetAttributes>.activities.first(where: { $0.attributes.id == id }) {
            let worn: Bool = live && (a.content.staleDate ?? Date.distantPast) < Outside.date(now + 5 * MIN)
            if a.content.state != state || worn { Task { await a.update(content) } }
            return
        }
        // Once for each meeting: whoever wiped it away does not see it again.
        let mark: String = id + String(m.at), kept = UserDefaults.standard
        guard kept.string(forKey: name) != mark, UIApplication.shared.applicationState == .active, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let whose = MeetAttributes(id: id, who: me.student ? m.h["supervisor"].s : m.who, student: me.student, female: me.f)
        do { _ = try Activity<MeetAttributes>.request(attributes: whose, content: content, pushType: nil); kept.set(mark, forKey: name) } catch {}
    }
    static func end(except id: String = "") {
        for a in Activity<MeetAttributes>.activities where a.attributes.id != id { Task { await a.end(nil, dismissalPolicy: .immediate) } }
    }
}

// ───── The phone's own calendar, kept true by itself ─────
/// One calendar, ours by name. What is new enters it, what was moved or called off leaves it, and no other calendar is ever touched.
enum Dates {
    private static let name = "مقرأة الارتقاء"
    private static let line = DispatchQueue(label: "org.alerteqaa.maqraa.dates")
    private static let store = EKEventStore()
    /// What was last written, so that the same page coming again costs nothing. Read and written on the line alone.
    private static var last: String?
    static var on: Bool { get { UserDefaults.standard.bool(forKey: "dates") } set { UserDefaults.standard.set(newValue, forKey: "dates") } }
    private static var may: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    static func ask() async -> Bool {
        if may { return true }
        let ok: Bool = (try? await store.requestFullAccessToEvents()) ?? false
        if ok { line.async { store.reset(); last = nil } }
        return ok
    }
    static func sync(_ l: [Meet], _ me: Me) {
        guard on, may else { return }
        let from: Int = nowMs() - HOUR
        let rows: [Row] = l.filter { $0.at > from }.map { row($0, me) }
        line.async { write(rows) }
    }
    static func drop() {
        line.async {
            last = nil
            guard may, let ours = find() else { return }
            try? store.removeCalendar(ours, commit: true)
            UserDefaults.standard.removeObject(forKey: "datesId")
        }
    }

    private struct Row { let title: String, at: Int, end: Int, notes: String, link: String; var key: String { Dates.key(title, at) } }
    private static func key(_ title: String, _ at: Int) -> String { String(at) + "|" + title }
    private static func row(_ m: Meet, _ me: Me) -> Row {
        let link: String = "https://" + Api.host + "/app/live/" + m.h["id"].s
        let wird: String = m.h["portion"].span.map { "الوِرد: " + spanText($0) + "\n" } ?? ""
        let title: String = me.student ? "لقاؤك مع " + m.h["supervisor"].s : "لقاء " + m.who
        return Row(title: title, at: m.at, end: m.at + Outside.long(m) * MIN, notes: wird + link, link: link)
    }

    private static func write(_ rows: [Row]) {
        let mark: String = rows.map { $0.key + $0.notes + String($0.end) }.joined(separator: "\n")
        if mark == last { return }
        guard let ours = find() ?? (rows.isEmpty ? nil : make()) else { return }
        let from = Date(timeIntervalSinceNow: -3600), to = Date(timeIntervalSinceNow: 60 * 86_400)
        let all: [EKEvent] = store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: [ours]))
        let mine: [EKEvent] = all.filter { $0.startDate > from && !$0.hasRecurrenceRules && ($0.notes ?? "").contains("/app/live/") }
        var want: [String: Row] = [:]
        for r in rows { want[r.key] = r }
        do {
            for e in mine {
                let at: Int = Int((e.startDate.timeIntervalSince1970 * 1000).rounded())
                guard let r = want.removeValue(forKey: key(e.title ?? "", at)) else { try store.remove(e, span: .thisEvent, commit: false); continue }
                let end: Date = Outside.date(r.end)
                if e.notes == r.notes && e.endDate == end { continue }
                e.notes = r.notes
                e.endDate = end
                try store.save(e, span: .thisEvent, commit: false)
            }
            for r in want.values { try store.save(event(r, ours), span: .thisEvent, commit: false) }
            try store.commit()
            last = mark
        } catch { store.reset() }
    }
    private static func event(_ r: Row, _ ours: EKCalendar) -> EKEvent {
        let e = EKEvent(eventStore: store)
        e.calendar = ours
        e.title = r.title
        e.startDate = Outside.date(r.at)
        e.endDate = Outside.date(r.end)
        e.timeZone = TimeZone(identifier: "Asia/Amman")
        e.notes = r.notes
        e.url = URL(string: r.link)
        return e
    }

    private static func find() -> EKCalendar? {
        if let id = UserDefaults.standard.string(forKey: "datesId"), let c = store.calendar(withIdentifier: id) { return c }
        return store.calendars(for: .event).first { $0.title == name && $0.allowsContentModifications }
    }
    private static func make() -> EKCalendar? {
        for home in homes() {
            let c = EKCalendar(for: .event, eventStore: store)
            c.title = name
            c.cgColor = UIColor(red: 74.0 / 255, green: 62.0 / 255, blue: 151.0 / 255, alpha: 1).cgColor
            c.source = home
            do { try store.saveCalendar(c, commit: true) } catch { continue } // some accounts allow no new calendar
            UserDefaults.standard.set(c.calendarIdentifier, forKey: "datesId")
            return c
        }
        return nil
    }
    /// Where a calendar of ours may live: in iCloud, on the phone alone, or beside the one he uses.
    private static func homes() -> [EKSource] {
        let all: [EKSource] = store.sources
        var out: [EKSource] = []
        out += all.filter { $0.sourceType == .calDAV && $0.title == "iCloud" }
        out += all.filter { $0.sourceType == .local }
        if let s = store.defaultCalendarForNewEvents?.source { out.append(s) }
        out += all.filter { $0.sourceType == .calDAV || $0.sourceType == .exchange }
        var seen: Set<String> = []
        return out.filter { seen.insert($0.sourceIdentifier).inserted }
    }
}

// ───── Asked of Siri, or put on a button of his own in Shortcuts ─────
struct EnterMeetIntent: AppIntent {
    static var title: LocalizedStringResource = "ادخل لقائي"
    static var description = IntentDescription("يفتح أقرب لقاءٍ لك.")
    static var openAppWhenRun: Bool = true
    @MainActor func perform() async throws -> some IntentResult { AppDelegate.lead("/app/live"); return .result() }
}
struct DaySessionIntent: AppIntent {
    static var title: LocalizedStringResource = "جلسة اليوم"
    static var description = IntentDescription("كلماتك ومراجعتك ووِردك، خطوةً خطوة.")
    static var openAppWhenRun: Bool = true
    @MainActor func perform() async throws -> some IntentResult { AppDelegate.lead("/app/session"); return .result() }
}
struct ReciteToPhoneIntent: AppIntent {
    static var title: LocalizedStringResource = "سمّع لي"
    static var description = IntentDescription("تقرأ من حفظك، ويتابعك هاتفك.")
    static var openAppWhenRun: Bool = true
    @MainActor func perform() async throws -> some IntentResult { AppDelegate.lead("/app/recite"); return .result() }
}
struct PlayWirdIntent: AppIntent {
    static var title: LocalizedStringResource = "شغّل وِردي"
    static var description = IntentDescription("تسمع وِردك بصوت القارئ الذي اخترته.")
    static var openAppWhenRun: Bool = true
    @MainActor func perform() async throws -> some IntentResult {
        AppDelegate.lead("/app")
        let s = Store.shared
        var turns = 0
        while turns < 60, !s.ready || (s.me != nil && s.kept(s.home) == nil) { try? await Task.sleep(nanoseconds: 250_000_000); turns += 1 } // the app may be waking from nothing
        guard let me = s.me, me.student, let d = s.kept(s.home) else { return .result() }
        if let x = Outside.wird(d["halaqat"].list) { Recite.shared.play(x, "wird") } else { s.tell("لا وِرد لك بعد", true) }
        return .result()
    }
}
struct MaqraaShortcuts: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor = .purple
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: EnterMeetIntent(),
            phrases: ["ادخل لقائي في \(.applicationName)", "افتح لقائي في \(.applicationName)", "ابدأ لقائي في \(.applicationName)"],
            shortTitle: "ادخل لقائي", systemImageName: "waveform"
        )
        AppShortcut(
            intent: DaySessionIntent(),
            phrases: ["جلسة اليوم في \(.applicationName)", "ابدأ جلسة اليوم في \(.applicationName)", "ابدأ يومي في \(.applicationName)"],
            shortTitle: "جلسة اليوم", systemImageName: "play.circle"
        )
        AppShortcut(
            intent: ReciteToPhoneIntent(),
            phrases: ["سمع لي في \(.applicationName)", "سمّع لي في \(.applicationName)", "استمع إلى حفظي في \(.applicationName)"],
            shortTitle: "سمّع لي", systemImageName: "mic"
        )
        AppShortcut(
            intent: PlayWirdIntent(),
            phrases: ["شغل وردي في \(.applicationName)", "شغّل وِردي في \(.applicationName)", "أسمعني وردي في \(.applicationName)"],
            shortTitle: "شغّل وِردي", systemImageName: "headphones"
        )
    }
}
