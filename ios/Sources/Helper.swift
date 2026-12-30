import SwiftUI
import UIKit

// ───── «قل ما تريد»: a sentence, said or written, becomes one thing to confirm ─────
/// `act` changes something and always waits for a touch; without it the deed only answers, or opens `href`.
struct Deed {
    /// Another way to it: another hour, another door.
    struct Way: Identifiable {
        let t: String
        var href: String = ""
        var job: () async throws -> Void = {}
        var id: String { t }
    }
    let icon: String, title: String
    let lines: [String]
    let yes: String, href: String, done: String
    let trouble: Bool
    let more: [Way]
    let act: (() async throws -> Void)?
    init(_ icon: String, _ title: String, _ lines: [String] = [], yes: String = "", href: String = "", done: String = "", trouble: Bool = false, more: [Way] = [], act: (() async throws -> Void)? = nil) {
        self.icon = icon; self.title = title; self.lines = lines; self.yes = yes; self.href = href
        self.done = done; self.trouble = trouble; self.more = more; self.act = act
    }
}
@MainActor func deedOf(_ w: Wish, _ d: J?, _ raw: String) async throws -> Deed? {
    guard let me = Store.shared.me else { return nil }
    let k = DeedClerk(w: w, d: d, raw: raw, me: me)
    if let x = k.common() { return x }
    if me.student { return try await k.student() }
    if me.sheikh { return try await k.sheikh() }
    return k.manager()
}

/// Whoever makes the deed ready: he reads the wish beside the home page, and asks the server only for what is free.
@MainActor private struct DeedClerk {
    let w: Wish, d: J?, raw: String, me: Me
    let now: Int = nowMs()
    private var m0: Int { midnight(now) }
    private var pairs: [J] { d?["halaqat"].list ?? [] }
    private func reload() { Store.shared.refresh(Store.shared.home, "/notices") }
    private func no(_ t: String, _ l: [String] = []) -> Deed { Deed("bell-off", t, l, trouble: true) }

    private func meets(_ h: [J], _ days: Int = 21) -> [Meet] {
        var sorry: [J] = d?["excuses"].list ?? []
        if me.student {
            sorry = []
            for x in h { for t in x["excused"].list { sorry.append(J(["halaqa": x["id"].s, "at": t.i] as [String: Any])) } }
        }
        return agenda(h, now - 30 * MIN, now + days * DAY, now, [], sorry).filter { $0.open }
    }
    /// The meeting he means: the nearest, or the one on the day he named. «انقله إلى الغد» names where it goes, not where it is.
    private func pickMeet(_ l: [Meet]) -> Meet? {
        let goes: Bool = w.kind == "move" && w.last < 0 && (raw.contains("إلى") || raw.contains("الى"))
        if w.day < 0 || goes { return l.first }
        let a: Int = m0 + w.day * DAY
        return l.first { $0.at >= a && $0.at < a + DAY }
    }
    /// The three free times nearest to the one chosen.
    private func others(_ free: [Int], _ to: Int) -> [Int] {
        let l: [Int] = free.filter { $0 != to }.sorted { abs($0 - to) < abs($1 - to) }
        return Array(l.prefix(3))
    }
    /// The portion he memorises, before the lesson he studies.
    private var wird: Span? {
        let mine: [Span] = pairs.filter { $0["kind"].s != "tafsir" }.compactMap { $0["portion"].span }
        if let x = mine.first { return x }
        return pairs.compactMap { $0["portion"].span }.first
    }

    // ───── What everyone may ask ─────
    func common() -> Deed? {
        switch w.kind {
        case "night": return night()
        case "me": return Deed("me", "حسابي وإعداداتي", yes: "افتحها", href: "/app/me")
        case "notices": return Deed("bell", "الإشعارات", yes: "افتحها", href: "/app/notices")
        case "remind": return remind()
        case "open": return leaf()
        case "listen": return listen()
        default: return nil
        }
    }
    private func night() -> Deed {
        let dark: Bool = frontController()?.traitCollection.userInterfaceStyle == .dark
        return Deed(dark ? "day" : "moon", dark ? "الوضع الفاتح" : "الوضع الليليّ", yes: "بدّله") { Shade.shared.mode = dark ? 0 : 2 }
    }
    private func remind() -> Deed {
        let m: Int = w.minute >= 0 ? w.minute : 1200
        let pupil: Bool = me.student
        let about: String = pupil ? "بوِردك ومراجعتك، ولو كان التطبيق مغلقًا" : "بما ينتظرك في المقرأة"
        let title: String = pupil ? "وِردك اليوم" : "المقرأة اليوم"
        let body: String = pupil ? "دقائق قليلة تحفظ ما حفظت." : "نظرةٌ سريعة تكفي."
        return Deed("bell", "أذكّرك كلّ يومٍ " + minutesClock(m), [about], yes: "ذكّرني", done: "سأذكّرك كلّ يومٍ إن شاء الله.") {
            let may: Bool = await Notify.allowed()
            if !may { _ = await Notify.ask() }
            Daily.set("day", m, title, body, "/app")
        }
    }
    private func leaf() -> Deed {
        let page: Int = w.page
        if page == 0 { return Deed("mushaf", "المصحف", yes: "افتحه", href: "/app/mushaf") }
        let place: String = SURAHS[surahOf(page)] + "، الجزء " + ar(juzOf(page))
        var title: String = "صفحة " + ar(page)
        var more: [Deed.Way] = []
        if let x = w.span {
            title = spanText(x)
            more.append(Deed.Way(t: "اسمعها", job: { Recite.shared.play(x, "helper" + x.id) }))
            if me.student && Ear.shared.able { more.append(Deed.Way(t: "سمّعها", href: "/app/recite", job: { Store.shared.span = x })) }
        }
        return Deed("mushaf", title, [place], yes: "افتحها", href: "/app/mushaf", more: more) { Store.shared.page = page }
    }
    private func listen() -> Deed {
        guard let x = w.span ?? wird else { return no("لا وِرد لك بعد", ["سمِّ السورة التي تريد سماعها."]) }
        let voice: String = "بصوت " + Recite.voices[Recite.shared.voice].1
        return Deed("sound", spanText(x), [voice], yes: "شغّلها") { Recite.shared.play(x, "helper" + x.id) }
    }

    // ───── The student ─────
    func student() async throws -> Deed? {
        switch w.kind {
        case "when": return myNext()
        case "enter": return myDoor()
        case "excuse": return excuse()
        case "move": return try await move()
        case "trip": return trip()
        case "wird": return myWird()
        case "done": return read()
        case "ask": return question()
        default: return studentPage()
        }
    }
    private func rank(_ h: J) -> Int {
        if h["liveAt"].yes { return 0 }
        return h["next"].yes ? h["next"].i : Int.max
    }
    private var near: J? { pairs.min { rank($0) < rank($1) } }
    private func myNext() -> Deed {
        guard let x = pickMeet(meets(pairs, 14)) else {
            return Deed("calendar", w.day >= 0 ? "لا لقاء لك في هذا اليوم" : "لا لقاء قريبًا", yes: "مواعيدي", href: "/app/times")
        }
        let who: String = "مع " + x.h["supervisor"].s
        let what: String = kind(x.h["kind"].s).label
        var lines: [String] = [who + "، " + what]
        let soon: String = until(x.at, now)
        if !soon.isEmpty { lines.append(soon) }
        return Deed("calendar", whenText(x.at, now), lines, yes: "مواعيدي كلّها", href: "/app/times")
    }
    private func myDoor() -> Deed {
        guard let h = near else { return no("لا لقاء لك بعد") }
        let live: Bool = h["liveAt"].yes
        var line: String = "مع " + h["supervisor"].s
        if live { line = "شيخك ينتظرك" } else if h["next"].yes { line = "موعده " + whenText(h["next"].i, now) }
        return Deed("live", live ? "لقاؤك مفتوحٌ الآن" : "باب لقائك", [line], yes: g("ادخل", "ادخلي"), href: "/app/live/" + h["id"].s)
    }
    private func excuse() -> Deed {
        guard let x = pickMeet(meets(pairs)) else { return no("لا لقاء لك في هذا اليوم") }
        let path: String = "/student/halaqat/" + x.h["id"].s + "/excuse", at: Int = x.at
        let who: String = "مع " + x.h["supervisor"].s + ". ولك أن تحجز بديلًا بعده"
        return Deed("calendar", "أعتذر عنك", [whenText(at, now), who], yes: "أرسل الاعتذار", done: "وصل اعتذارك شيخك. ولك أن تحجز بديلًا.") {
            try await Api.post(path, ["at": at, "reason": ""])
            reload()
        }
    }
    private func book(_ base: String, _ at: Int, _ from: Int) async throws {
        try await Api.post(base + "/book", ["at": at, "instead": from])
        reload()
    }
    private func move() async throws -> Deed {
        guard let x = pickMeet(meets(pairs)) else { return no("لا لقاء قريبًا تنقله") }
        let from: Int = x.at
        if from - now < 2 * HOUR { return no("بقي على موعده أقلّ من ساعتين", ["لا يُنقل الآن. قل «أعتذر عن لقاء اليوم»، ثم احجز بديلًا."]) }
        let base: String = "/student/halaqat/" + x.h["id"].s
        let r: J = try await Api.get(base + "/free")
        if !r["selfbook"].yes { return no("الحجز عند " + g("شيخك", "معلّمتك") + " باليد", ["راسله من «دفتري»."]) }
        let free: [Int] = r["soon"].list.map { $0.i }
        guard let to = nearest(free, w, now) else {
            let none: Bool = free.isEmpty
            let title: String = none ? "لا وقت خاليًا في الأسبوعين القادمين" : "لا وقت خاليًا ممّا طلبت"
            let lines: [String] = none ? [] : ["وهذه أقرب الأوقات الخالية:"]
            return Deed("swap", title, lines, trouble: true, more: hours(Array(free.prefix(4)), base, from))
        }
        let line: String = "بدل " + whenText(from, now) + "، مع " + x.h["supervisor"].s
        let title: String = "أنقل لقاءك إلى " + whenText(to, now)
        let ways: [Deed.Way] = hours(others(free, to), base, from)
        return Deed("swap", title, [line], yes: "انقله", done: "نُقل لقاؤك، ووصل الخبر.", more: ways) {
            try await book(base, to, from)
        }
    }
    private func hours(_ l: [Int], _ base: String, _ from: Int) -> [Deed.Way] {
        var out: [Deed.Way] = []
        for t in l { out.append(Deed.Way(t: whenText(t, now), job: { try await book(base, t, from) })) }
        return out
    }
    private func trip() -> Deed {
        let first: Int = max(0, w.day), last: Int = w.last >= 0 ? w.last : first + 6
        let a: Int = m0 + first * DAY, b: Int = m0 + last * DAY + DAY
        var n = 0
        for x in pairs { n += meetingsCount(x, max(now, a), b, x["excused"].list.map { $0.i }) }
        var line: String = "لا لقاء لك في هذه المدّة، ويسكت تذكير المراجعة"
        if n > 0 { line = "أعتذر عنك في " + count(n, "لقاءٍ واحد", "لقاءين", "لقاءات", "لقاءً") + "، ويسكت تذكير المراجعة" }
        let title: String = "تغيب من " + day(a, now) + " إلى " + day(b - 1, now)
        return Deed("calendar", title, [line], yes: "سجّل الغياب", done: "سُجّل غيابك، ووصل الخبر.") {
            try await Api.post("/student/trips", ["from": a, "to": b, "reason": "سفر"])
            reload()
        }
    }
    private func myWird() -> Deed {
        guard let x = wird else { return no("وِردك يضعه لك " + g("شيخك", "معلّمتك") + " في أوّل لقاء") }
        var lines: [String] = []
        if let r = near?["review"].span { lines.append("ومراجعتك: " + spanText(r)) }
        let hear = Deed.Way(t: "اسمعه", job: { Recite.shared.play(x, "wird") })
        let see = Deed.Way(t: "اقرأه في المصحف", href: "/app/mushaf", job: { Store.shared.page = pageOf(x.from) })
        return Deed("mushaf", spanText(x), lines, yes: "احفظه", href: "/app/practice", more: [hear, see])
    }
    private func read() -> Deed? {
        let l: [J] = pairs.filter { $0["kind"].s != "tafsir" && $0["portion"].span != nil }
        guard let h = l.first, let x = h["portion"].span else { return nil }
        let key: String = "wird:" + h["id"].s
        return Deed("check", "قرأتَ " + spanText(x), ["يراه شيخك"], yes: "علّمه", done: "بارك الله فيك.") {
            try await Api.post("/student/ticks", ["key": key, "on": true])
            reload()
        }
    }
    private func question() -> Deed? {
        guard let h = near else { return nil }
        if w.text.count < 3 { return Deed("talk", "سؤالٌ لشيخك", yes: "اكتبه", href: "/app/notebook") }
        let id: String = h["id"].s, text: String = w.text
        let title: String = "سؤالٌ إلى " + h["supervisor"].s, line: String = "«" + text + "»"
        return Deed("talk", title, [line], yes: "أرسله") {
            let r = try await Api.post("/student/questions", ["halaqa": id, "body": text])
            if r["full"].yes { Store.shared.tell("لك عشرة أسئلةٍ تنتظر الجواب. انتظر أجوبتها أوّلًا.", true) } else { Store.shared.tell("وصل سؤالك.") }
        }
    }
    private func studentPage() -> Deed? {
        let x: Span? = w.span
        let name: String = x.map { spanText($0) } ?? ""
        switch w.kind {
        case "recite":
            let title: String = name.isEmpty ? "تسميع وِردك" : "تسميع " + name
            return Deed("mic", title, ["تُستر الآيات، وتنكشف كلمةً كلمةً وأنت تقرأ"], yes: "ابدأ", href: "/app/recite") { Store.shared.span = x }
        case "quiz":
            let title: String = name.isEmpty ? "اختبارٌ من محفوظك" : "اختبارٌ في " + name
            return Deed("spark", title, ["خمسة مواضع"], yes: "ابدأ", href: "/app/quiz") { Store.shared.span = x }
        case "practice":
            let title: String = name.isEmpty ? "مدرّب الحفظ" : "احفظ " + name
            return Deed("phones", title, ["آيةً آية، بالتكرار والستر"], yes: "ابدأ", href: "/app/practice") { Store.shared.span = x }
        case "review": return Deed("swap", "مراجعة اليوم", yes: "افتحها", href: "/app/review")
        case "words": return Deed("ear", "كلماتك", yes: "افتحها", href: "/app/words")
        case "session": return Deed("play", "جلسة اليوم", ["خطوةً خطوة، ولا تختار شيئًا"], yes: "ابدأ", href: "/app/session")
        case "khatma": return Deed("mushaf", "ختمة التلاوة", yes: "افتحها", href: "/app/khatma")
        case "report": return Deed("table", "تقرير الشهر", yes: "افتحه", href: "/app/month")
        default: return nil
        }
    }

    // ───── The sheikh: with one student, or with them all ─────
    func sheikh() async throws -> Deed? {
        let him: J? = pairs.first { $0["student"]["id"].s == w.who }
        if !w.who.isEmpty, let h = him {
            let made: Deed? = try await one(h, h["student"]["name"].s)
            if let made { return made }
        }
        if let x = withAll() { return x }
        return sheikhPage()
    }
    private func base(_ h: J) -> String { "/supervisor/halaqat/" + h["id"].s }
    private func portion(_ h: J) -> [String] {
        guard let x = h["portion"].span else { return [] }
        return ["وِرده: " + spanText(x)]
    }
    private func one(_ h: J, _ name: String) async throws -> Deed? {
        switch w.kind {
        case "when": return hisNext(h, name)
        case "enter": return door(h)
        case "cancel": return cancel(h, name)
        case "move", "extra": return try await place(h, name)
        case "portion": return newPortion(h, name)
        case "task": return task(h, name)
        case "tell": return tell("ل" + name, "ل" + name, "halaqa", h["id"].s)
        case "person": return file(h, name)
        default: return nil
        }
    }
    private func hisNext(_ h: J, _ name: String) -> Deed {
        var title: String = "لا لقاء قريبًا مع " + name
        if let x = pickMeet(meets([h])) { title = name + "، " + whenText(x.at, now) }
        return Deed("calendar", title, portion(h), yes: "ملفّه", href: "/app/students/" + w.who)
    }
    private func door(_ h: J) -> Deed {
        let title: String = "لقاء " + h["student"]["name"].s, href: String = "/app/live/" + h["id"].s
        return Deed("live", title, portion(h), yes: g("ابدأ اللقاء", "ابدئي اللقاء"), href: href)
    }
    private func cancel(_ h: J, _ name: String) -> Deed {
        guard let x = pickMeet(meets([h])) else { return no("لا لقاء مع " + name + " في هذا اليوم") }
        let path: String = base(h) + (x.extra ? "/change/undo" : "/change"), at: Int = x.at
        return Deed("close", "ألغي لقاء " + name, [whenText(at, now), "يصله الخبر، وله أن يحجز بدلًا منه"], yes: "ألغِه", done: "أُلغي اللقاء، ووصله الخبر.") {
            try await Api.post(path, ["at": at])
            reload()
        }
    }
    /// Moved from one time to another; added, when there was none before.
    private func put(_ base: String, _ from: Int?, _ to: Int) async throws {
        if let from { try await Api.post(base + "/change", ["at": from, "to": to, "note": ""]) } else { try await Api.post(base + "/extra", ["at": to, "note": ""]) }
        reload()
    }
    private func place(_ h: J, _ name: String) async throws -> Deed {
        var from: Int?
        if w.kind == "move" {
            guard let x = pickMeet(meets([h])) else { return no("لا لقاء قريبًا مع " + name) }
            from = x.at
        }
        let path: String = base(h), was: Int? = from
        let r: J = try await Api.get(path + "/free")
        let free: [Int] = r["soon"].list.map { $0.i }
        guard let to = nearest(free, w, now) ?? free.first else { return no("لا وقت خاليًا في الأسبوعين القادمين") }
        var ways: [Deed.Way] = []
        for t in others(free, to) { ways.append(Deed.Way(t: whenText(t, now), job: { try await put(path, was, t) })) }
        if let was {
            let title: String = "أنقل لقاء " + name + " إلى " + whenText(to, now)
            return Deed("swap", title, ["بدل " + whenText(was, now), "ويصله الخبر"], yes: "انقله", done: "نُقل اللقاء، ووصله الخبر.", more: ways) { try await put(path, was, to) }
        }
        let title: String = "لقاءٌ زائد مع " + name + "، " + whenText(to, now)
        return Deed("plus", title, ["ويصله الخبر"], yes: "أضفه", done: "أُضيف اللقاء، ووصله الخبر.", more: ways) { try await put(path, nil, to) }
    }
    private func newPortion(_ h: J, _ name: String) -> Deed? {
        guard let x = w.span else { return nil }
        let review: Span? = h["review"].span
        var lines: [String] = []
        if let was = h["portion"].span { lines.append("بدل " + spanText(was)) }
        if let review { lines.append("ومراجعته كما هي: " + spanText(review)) }
        let path: String = "/supervisor/students/" + w.who + "/portion"
        let body: [String: Any?] = ["halaqa": h["id"].s, "from": x.from, "to": x.to, "review": review]
        let title: String = "وِرد " + name + ": " + spanText(x)
        return Deed("mushaf", title, lines, yes: "احفظ الوِرد", done: "حُفظ الوِرد.") {
            try await Api.post(path, body)
            reload()
        }
    }
    private func task(_ h: J, _ name: String) -> Deed {
        let title: String = "مهمّةٌ ل" + name
        if w.text.count < 2 { return Deed("list", title, yes: "اكتبها", href: "/app/students/" + w.who) }
        let daily: Bool = raw.contains("كل يوم") || raw.contains("كلّ يوم") || raw.contains("يوميا")
        let path: String = base(h) + "/tasks", text: String = String(w.text.prefix(120))
        return Deed("list", title, ["«" + w.text + "»", daily ? "كلّ يوم" : "مرّةً واحدة"], yes: "أرسلها", done: "وصلته المهمّة.") {
            try await Api.post(path, ["title": text, "daily": daily])
        }
    }
    /// A letter to one of them, or to them all: written here, or its page is opened.
    private func tell(_ empty: String, _ full: String, _ audience: String, _ halaqa: String?) -> Deed {
        let text: String = w.text
        if text.count < 2 { return Deed("horn", "رسالةٌ " + empty, yes: "اكتبها", href: "/app/announce") }
        let from: String = me.admin ? "من إدارة المقرأة" : "من شيخك"
        let body: [String: Any?] = ["audience": audience, "title": from, "body": text, "halaqa": halaqa]
        return Deed("horn", "رسالةٌ " + full, ["«" + text + "»"], yes: "أرسلها", done: "وصلت.") { try await Api.post("/announcements", body) }
    }
    private func file(_ h: J, _ name: String) -> Deed {
        let lines: [String] = [timesText(h["times"].times)] + portion(h)
        let live = Deed.Way(t: "ابدأ لقاءه", href: "/app/live/" + h["id"].s)
        return Deed("people", name, lines, yes: "افتح ملفّه", href: "/app/students/" + w.who, more: [live])
    }
    private func withAll() -> Deed? {
        switch w.kind {
        case "when": return coming()
        case "enter":
            guard let h = meets(pairs, 2).first?.h else { return no("لا لقاء قريبًا") }
            return door(h)
        case "rest": return rest()
        case "leave": return away()
        case "tell": return tell("لطلابك", "إلى طلابك كلّهم", "mine", nil)
        default: return nil
        }
    }
    private func coming() -> Deed {
        var l: [Meet] = meets(pairs, 14)
        if w.day >= 0 {
            let a: Int = m0 + w.day * DAY
            l = l.filter { $0.at >= a && $0.at < a + DAY }
        }
        var lines: [String] = []
        for x in l.prefix(4) { let name: String = x.h["student"]["name"].s; lines.append(name + "، " + whenText(x.at, now)) }
        var title: String = "لا لقاءات"
        if let first = lines.first { title = w.day >= 0 ? meetingsText(l.count) : "التالي: " + first }
        return Deed("calendar", title, lines, yes: "التقويم", href: "/app/calendar")
    }
    private func rest() -> Deed {
        let today: [Meet] = agenda(pairs, m0, m0 + DAY, now, d?["met"].list ?? [], d?["excuses"].list ?? [])
        let l: [Meet] = today.filter { $0.state == "next" || $0.state == "late" }
        guard let first = l.first?.at else { return no("لا لقاءات باقية اليوم") }
        let names: [String] = l.map { $0.h["student"]["name"].s }
        let who: String = meetingsText(l.count) + ": " + names.joined(separator: "، ")
        let from: Int = min(first, now) - MIN, to: Int = m0 + DAY
        let lines: [String] = [who, "يصلهم الخبر، ولهم أن يحجزوا بديلًا"]
        return Deed("bell-off", "أعتذر عن بقيّة اليوم", lines, yes: "أخبرهم واعتذر", done: "اعتُذر عن بقيّة اليوم، ووصلهم الخبر.") {
            try await Api.post("/supervisor/leaves", ["from": from, "to": to, "note": ""])
            reload()
        }
    }
    private func away() -> Deed {
        let first: Int = max(0, w.day), last: Int = max(w.last, first)
        let a: Int = m0 + first * DAY, b: Int = m0 + last * DAY + DAY
        var n = 0
        for x in pairs { n += meetingsCount(x, max(now, a), b, []) }
        var line: String = "لا لقاءات فيها"
        if n > 0 { line = "تسقط " + count(n, "لقاءٌ واحد", "لقاءان", "لقاءات", "لقاءً") + "، ويُخبر أصحابها ويعوّضون" }
        let title: String = "إجازة من " + day(a, now) + " إلى " + day(b - 1, now)
        return Deed("calendar", title, [line], yes: "سجّلها وأخبرهم", done: "سُجّلت إجازتك، ووصل الخبر.") {
            try await Api.post("/supervisor/leaves", ["from": a, "to": b, "note": ""])
            reload()
        }
    }
    private var deck: Deed { Deed("bolt", "ما ينتظر قرارك", ["بطاقةً بطاقة، والمقترح جاهز"], yes: "أنجزها", href: "/app/deck") }
    private func sheikhPage() -> Deed? {
        switch w.kind {
        case "deck": return deck
        case "plans": return Deed("spark", "الأوراد", yes: "افتحها", href: "/app/plan")
        case "hours": return Deed("clock", "أوقاتي وإجازاتي", yes: "افتحها", href: "/app/hours")
        case "questions": return Deed("talk", "أسئلة طلابك", yes: "افتحها", href: "/app/questions")
        case "log": return Deed("table", "سجلّ اللقاءات", yes: "افتحه", href: "/app/log")
        default: return nil
        }
    }

    // ───── The manager ─────
    func manager() -> Deed? {
        switch w.kind {
        case "closure": return closure()
        case "tell":
            let to: String = ["students": "الطلاب", "supervisors": "المشايخ"][w.who] ?? "الجميع"
            return tell("إلى " + to, "إلى " + to, w.who.isEmpty ? "all" : w.who, nil)
        case "person": return Deed("people", "ملفّه", yes: "افتحه", href: "/app/people/" + w.who)
        case "add":
            let names: String = w.text
            let title: String = "إضافة " + (names.isEmpty ? "طلابٍ جدد" : names)
            return Deed("plus", title, ["الصق أسماءً وأرقامًا، وتُجهَّز دعواتهم معًا"], yes: "افتحها", href: "/app/people") { Store.shared.text = "+" + names }
        case "reports": return Deed("table", "تقارير الشهر للأهل", ["تُكتب كلّها، وترسلها واحدًا بعد واحد"], yes: "جهّزها", href: "/app/report") { Store.shared.text = "reports" }
        default: return managerPage()
        }
    }
    private func closure() -> Deed {
        let first: Int = max(1, w.day), last: Int = max(w.last, first)
        let a: Int = m0 + first * DAY, b: Int = m0 + last * DAY + DAY
        let title: String = "إجازة المقرأة من " + day(a, now) + " إلى " + day(b - 1, now)
        return Deed("calendar", title, ["تسقط لقاءات المشايخ كلّهم فيها، ويصل الخبر أصحابها"], yes: "سجّلها وأخبرهم", done: "سُجّلت، ووصل الخبر أصحابها.") {
            try await Api.post("/admin/closures", ["title": "إجازة المقرأة", "from": a, "to": b])
            reload()
        }
    }
    private func managerPage() -> Deed? {
        switch w.kind {
        case "deck": return deck
        case "requests": return Deed("inbox", "الطلبات", yes: "افتحها", href: "/app/requests")
        case "report": return Deed("chart", "نبض المقرأة", ["الحضور والمقاعد وما يحتاج نظرك"], yes: "افتحه", href: "/app/report")
        case "invites": return Deed("key", "من لم يفعّل حسابه", yes: "افتحهم", href: "/app/people")
        case "calendar": return Deed("calendar", "المواعيد", yes: "افتحها", href: "/app/calendar")
        case "automation": return Deed("bolt", "العمل التلقائي", yes: "افتحه", href: "/app/automation")
        case "people": return Deed("people", "الناس", yes: "افتحهم", href: "/app/people")
        default: return nil
        }
    }
}

// ───── The sheet itself ─────
/// A page, a person or a surah that bears the name written; `key` is the name as it is compared.
private struct HelperHit: Identifiable {
    let id: String, label: String, sub: String, icon: String, href: String
    let page: Int
    let key: String
    init(_ label: String, _ sub: String, _ icon: String, _ href: String, _ page: Int = 0) {
        id = href + String(page) + label
        self.label = label; self.sub = sub; self.icon = icon; self.href = href; self.page = page; key = fold(label)
    }
}
/// Said or written: a deed to confirm, and beneath it whatever bears that name. It is the inside of a sheet.
struct HelperSheet: View {
    @State private var t: String = HelperSheet.asked()
    @State private var deed: Deed?
    @State private var think = false
    /// He has stopped, and what he said was looked at.
    @State private var settled = false
    @State private var index: [HelperHit] = []
    @State private var w = Work()
    @Environment(\.dismiss) private var dismiss
    private static func asked() -> String {
        let x: String = Store.shared.text
        if x.hasPrefix("?") { return String(x.dropFirst()) }
        #if DEBUG
        return ProcessInfo.processInfo.environment["MQ_ASK"] ?? ""
        #else
        return ""
        #endif
    }
    private var me: Me? { Store.shared.me }
    private var home: J? { Store.shared.kept(Store.shared.home) }
    private var pupils: [J] { me?.sheikh == true ? (home?["halaqat"].list ?? []).filter { !$0["student"].no } : [] }
    private static let lists: [String] = ["/admin/people?role=student", "/admin/people?role=supervisor"]
    private var people: [J] {
        var out: [J] = []
        if me?.admin == true { for u in HelperSheet.lists { out += Store.shared.data[u]?["people"].list ?? [] } }
        return out
    }
    private var names: [(String, String)] {
        if me?.admin == true { return people.map { ($0["id"].s, $0["name"].s) } }
        return pupils.map { ($0["student"]["id"].s, $0["student"]["name"].s) }
    }
    private var said: String { t.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var sub: String { Ear.shared.able ? "تكلّم أو اكتب، وأنا أجهّزه لك وتؤكّده بلمسة" : "اكتبه كما تقوله، وأنا أجهّزه لك وتؤكّده بلمسة" }
    private var label: String { me?.admin == true ? "اسمٌ أو طلب" : me?.sheikh == true ? "طالبٌ أو سورةٌ أو طلب" : "سورةٌ أو طلب" }
    var body: some View {
        SheetBox("قل ما تريد", sub) {
            if Ear.shared.able { HelperMic(begin: { t = "" }, said: { t = $0 }) }
            Field(label, $t, say: false)
            answer
            if said.isEmpty { samples } else { found }
        }
        .task { if Store.shared.text.hasPrefix("?") { Store.shared.text = "" }; await gather() }
        .task(id: t + "|" + String(names.count)) { await look() }
        .onDisappear { if Ear.shared.on { Ear.shared.stop() } }
    }
    @ViewBuilder private var answer: some View {
        if think { HStack(spacing: 10) { Wave(n: 7) { 0.5 }.frame(width: 40, height: 22); Txt("لحظة…", .small) } }
        if let x = deed { DeedCard(x: x, w: w, leave: leave) }
    }
    /// While he is still speaking we wait a little longer.
    private func look() async {
        deed = nil; think = false; settled = false
        let raw: String = t
        guard let me, said.count >= 2 else { return }
        try? await Task.sleep(for: .milliseconds(Ear.shared.on ? 700 : 260))
        if Task.isCancelled { return }
        let now: Int = nowMs()
        let minute: Int = ((now + Zone.offset) % DAY + DAY) % DAY / MIN
        if let x = wish(raw, me.role, names, today: weekDay(now), now: minute) {
            think = true
            let made: Deed? = await make(x, raw)
            if Task.isCancelled { return }
            think = false
            withAnimation(.easeOut(duration: 0.25)) { deed = made }
        }
        settled = true
    }
    private func make(_ x: Wish, _ raw: String) async -> Deed? {
        do { return try await deedOf(x, home, raw) } catch is CancellationError { return nil } catch { return Deed("bell-off", "تعذّر الآن", [say(error)], trouble: true) }
    }
    /// A meeting opens over the whole screen, so this sheet must be gone before it.
    private func leave(_ href: String) {
        dismiss()
        if href.isEmpty { return }
        if !href.hasPrefix("/app/live") { Store.shared.visit(href); return }
        Task { try? await Task.sleep(for: .milliseconds(420)); Store.shared.visit(href) }
    }

    // ───── What may be said ─────
    @ViewBuilder private var samples: some View {
        Txt("جرّب أن تقول", .small)
        Wrap { ForEach(examples, id: \.self) { s in Chip(s) { t = s } } }
    }
    private var examples: [String] {
        if me?.student == true {
            return [g("انقل لقائي إلى الغد", "انقلي لقائي إلى الغد"), "أعتذر عن لقاء اليوم", "شغّل وِردي", "سمّع لي وِردي", "متى لقائي القادم؟", "سأسافر من الخميس إلى السبت", "ذكّرني كلّ يوم الساعة ٨ مساءً", "اختبرني في سورة الملك"]
        }
        if me?.admin == true {
            return ["اقبل الطلبات", "تقارير الشهر للأهل", "من غاب هذا الشهر؟", "إجازة المقرأة من الخميس إلى السبت", "أضف طلابًا", "أرسل للمشايخ نرجو الدخول قبل الموعد"]
        }
        var n: String = "يوسف"
        if let x = names.first { n = callName(x.1) }
        var l: [String] = []
        l.append("ابدأ لقاء " + n)
        l.append("انقل لقاء " + n + " إلى الغد")
        l.append("وِرد " + n + " سورة الملك من ١ إلى ١٠")
        l.append("مهمّة ل" + n + " كرّر الوِرد عشر مرّات")
        l += ["تعذّر عليّ بقيّة اليوم", "إجازة من الخميس إلى السبت", "ما ينتظرني؟", "أرسل لطلابي راجعوا أورادكم"]
        return l
    }

    // ───── What bears that name ─────
    private var hits: [HelperHit] {
        let k: String = fold(t)
        if k.count < 2 { return [] }
        return Array(index.filter { $0.key.contains(k) }.prefix(8))
    }
    @ViewBuilder private var found: some View {
        let l: [HelperHit] = hits
        if !l.isEmpty { VStack(spacing: 0) { ForEach(l) { h in if h.id != l[0].id { Sep() }; row(h) } } }
        else if settled && deed == nil && said.count > 2 && !Ear.shared.on { Warn("لم أفهمها. قلها بكلماتٍ أخرى، أو جرّب واحدةً من الأمثلة.") }
    }
    private func row(_ h: HelperHit) -> some View {
        Line(h.label, h.sub, h.icon, ava: h.icon.isEmpty ? h.label : "", act: { if h.page > 0 { Store.shared.page = h.page }; leave(h.href) })
    }
    private func gather() async {
        index = everything()
        guard me?.admin == true else { return }
        for u in HelperSheet.lists { await Store.shared.load(u) }
        index = everything()
    }
    private func everything() -> [HelperHit] {
        var l: [HelperHit] = tools
        l.append(HelperHit("حسابي", "", "me", "/app/me"))
        for h in pupils { l.append(HelperHit(h["student"]["name"].s, timesText(h["times"].times), "", "/app/students/" + h["student"]["id"].s)) }
        for p in people { l.append(HelperHit(p["name"].s, p["places"].s, "", "/app/people/" + p["id"].s)) }
        if me?.admin == true { return l }
        for i in 0..<SURAHS.count { l.append(HelperHit("سورة " + SURAHS[i], "صفحة " + ar(SURAH_PAGE[i]), "mushaf", "/app/mushaf", SURAH_PAGE[i])) }
        return l
    }
    private var tools: [HelperHit] {
        var l: [(String, String, String)] = [("/app/deck", "bolt", "ما ينتظر قرارك")]
        if me?.student == true {
            l = [("/app/session", "play", "جلسة اليوم"), ("/app/recite", "mic", "المُسمِّع"), ("/app/path", "path", "مسيرتي"), ("/app/khatma", "mushaf", "ختمة التلاوة"), ("/app/words", "ear", "كلماتي")]
            l += [("/app/review", "swap", "مراجعة اليوم"), ("/app/practice", "phones", "مدرّب الحفظ"), ("/app/quiz", "spark", "اختبر نفسك"), ("/app/challenge", "tiles", "تحدّي الحفظ"), ("/app/notebook", "bookmark", "دفتري وأسئلتي"), ("/app/month", "table", "تقرير الشهر")]
        } else { l += me?.admin == true ? ADMIN_TOOLS : SHEIKH_TOOLS }
        return l.map { HelperHit($0.2, "", $0.1, $0.0) }
    }
}
/// The big microphone, the voice on both its sides.
private struct HelperMic: View {
    let begin: () -> Void, said: (String) -> Void
    var body: some View {
        let on: Bool = Ear.shared.on
        VStack(spacing: 9) {
            HStack(spacing: 12) {
                Wave(on: on, n: 15) { Ear.shared.level }.frame(height: 44).frame(maxWidth: .infinity)
                button(on)
                Wave(on: on, color: Purple, n: 15) { Ear.shared.level }.frame(height: 44).frame(maxWidth: .infinity)
            }
            if on { Txt("أسمعك…", .small, Green) }
        }.frame(maxWidth: .infinity)
    }
    private func button(_ on: Bool) -> some View {
        let fill: LinearGradient = on ? GreenFill : PurpleFill
        return Button(action: press) {
            Icon(on ? "stop" : "mic", 32, .white).frame(width: 78, height: 78).background(fill, in: Circle()).soft(39, on ? Leafy : Tones.ink, a: 0.5, blur: 18, y: 8).contentShape(Circle())
        }.buttonStyle(.plain).accessibilityLabel(on ? "أوقف الاستماع" : "تكلّم")
    }
    private func press() {
        buzz()
        let ear = Ear.shared
        if ear.on { ear.stop(); return }
        ear.ask { ok in if ok { listen() } else { refused() } }
    }
    private func refused() { let why: String = Ear.shared.trouble; Store.shared.tell(why.isEmpty ? "اسمح بالميكروفون لتتكلّم." : why, true) }
    private func listen() { begin(); Ear.shared.start { x, _ in said(x) } }
}
private struct DeedCard: View {
    let x: Deed
    let w: Work
    /// Closes the sheet, then opens what was asked for.
    let leave: (String) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            head
            if !x.yes.isEmpty { Btn(w.busy ? "لحظة…" : x.yes, .go, icon: x.done.isEmpty ? "" : "check", on: !w.busy, act: finish) }
            if !x.more.isEmpty { Wrap { ForEach(x.more) { m in Chip(m.t) { other(m) } } } }
        }
        .padding(17).frame(maxWidth: .infinity, alignment: .leading).background(x.trouble ? Tint : Wash, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
    private var head: some View {
        HStack(spacing: 12) {
            Icon(x.icon, 24, x.trouble ? Purple : Green).frame(width: 48, height: 48).background(Paper, in: Circle())
            VStack(alignment: .leading, spacing: 2) { Txt(x.title, .title); ForEach(Array(x.lines.enumerated()), id: \.offset) { l in Txt(l.element) } }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func finish() {
        let act = x.act, href: String = x.href
        Ear.shared.stop()
        w.run(x.done, then: { leave(href) }) { if let act { try await act() } }
    }
    private func other(_ m: Deed.Way) {
        var done: String = x.done
        if done.isEmpty && x.trouble { done = "تمّ، ووصل الخبر." }
        Ear.shared.stop()
        w.run(done, then: { leave(m.href) }) { try await m.job() }
    }
}
