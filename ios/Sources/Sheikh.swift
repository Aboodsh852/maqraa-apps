import SwiftUI

@MainActor private var iAmF: Bool { Store.shared.me?.f == true }
@MainActor private func homeAgain() { Store.shared.refresh(Store.shared.home) }

/// The half hour shared out before it begins: one bar, then its parts. `spent`: the minute they are in, while they meet.
struct PlanView: View {
    let l: [Part], spent: Int
    init(_ l: [Part], spent: Int = -1) { self.l = l; self.spent = spent }
    private static let inks: [Color] = [Tones.leaf, Tones.lilac, Leafy, Tones.violet, Tones.ink]
    private var whole: Int { var n = 0; for x in l { n += x.minutes }; return max(1, n) }
    /// The part they are in now; -1 before it begins, and after its end.
    private var at: Int {
        var past = 0
        for (i, x) in l.enumerated() { if spent >= past && spent < past + x.minutes { return i }; past += x.minutes }
        return -1
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) { bar.padding(.bottom, 4); ForEach(Array(l.enumerated()), id: \.offset) { x in row(x.offset, x.element) } }
    }
    private var bar: some View {
        let gaps: CGFloat = CGFloat(max(0, l.count - 1)) * 2, sum: CGFloat = CGFloat(whole)
        return GeometryReader { b in
            let room: CGFloat = max(0, b.size.width - gaps)
            HStack(spacing: 2) { ForEach(Array(l.enumerated()), id: \.offset) { x in PlanView.inks[x.offset % 5].frame(width: room * CGFloat(x.element.minutes) / sum) } }
        }.frame(height: 13).clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous)).accessibilityHidden(true)
    }
    private func row(_ i: Int, _ x: Part) -> some View {
        let on: Bool = i == at, fill: Color = on ? Wash : Color.clear
        return HStack(spacing: 11) {
            Circle().fill(PlanView.inks[i % 5]).frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 0) { Txt(x.t, .small); if !x.sub.isEmpty { Txt(x.sub, .caption) } }.frame(maxWidth: .infinity, alignment: .leading)
            Txt(ar(x.minutes) + " د", .label)
        }.padding(.vertical, 4).padding(.horizontal, on ? 9 : 0).background(fill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
func planFor(_ h: J) -> [Part] {
    let x: Span? = h["portion"].span
    return planOf(kind: h["kind"].s, minutes: h["duration"].i, portion: x, review: h["review"].span, open: h["openMarks"].i, first: h["lastAt"].no && x == nil)
}

struct DayOffSheet: View {
    let rest: [Meet]
    @State private var why = ""
    @State private var w = Work()
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        SheetBox(g("تعتذر عن بقيّة اليوم؟", "تعتذرين عن بقيّة اليوم؟"), g("يصل الخبر كلَّ من بقي، ولهم أن يحجزوا بديلًا", "يصل الخبر كلَّ من بقيت، ولهنّ أن يحجزن بديلًا")) {
            Txt(rest.map { $0.who }.joined(separator: "، "), .small)
            Field(g("كلمةٌ لهم (إن شئت)", "كلمةٌ لهنّ (إن شئتِ)"), $why)
            Btn(g("أخبرهم واعتذر", "أخبريهنّ واعتذري"), on: !w.busy, act: send)
        }
    }
    private func send() {
        let body: [String: Any?] = ["from": min(rest.first?.at ?? nowMs(), nowMs()) - MIN, "to": midnight(nowMs()) + DAY, "note": why]
        w.run(g("اعتُذر عن بقيّة اليوم، ووصلهم الخبر.", "اعتُذر عن بقيّة اليوم، ووصلهنّ الخبر."), then: { dismiss(); homeAgain() }) { try await Api.post("/supervisor/leaves", body) }
    }
}

// ───── A meeting its sheikh touched: open it, move it, cancel it, bring it back, or rate what was left unrated ─────
struct MeetSheet: View {
    let x: Meet
    let saved: () -> Void
    @State private var moving = false
    @State private var held = false
    @State private var to: Int?
    @State private var note = ""
    @State private var asking: Asking?
    @State private var w = Work()
    @Environment(\.dismiss) private var dismiss
    private var h: J { x.h }
    private var base: String { "/supervisor/halaqat/\(h["id"].s)" }
    private var now: Int { Store.shared.tick }
    private func run(_ t: String, _ job: @escaping () async throws -> Void) { w.run(t, then: { saved(); dismiss() }, job) }
    private func leave(_ href: String) { dismiss(); Task { try? await Task.sleep(for: .milliseconds(400)); Store.shared.go(href) } }
    var body: some View {
        SheetBox(x.who, "\(whenText(x.at, now))، \(minutes(h["duration"].i))") {
            if !x.reason.isEmpty { Note(x.reason) }
            if moving { move } else { ready; unrated; acts; more }
        }
        .ask($asking)
        .sheet(isPresented: $held) { HeldSheet(x: x) { saved(); dismiss() } }
    }
    @ViewBuilder private var move: some View {
        Load("\(base)/free") { d in DatesPick(d["soon"].list.map { $0.i }, to, set: { to = $0 }) }
        Field(g("كلمةٌ له (إن شئت)", "كلمةٌ لها (إن شئتِ)"), $note)
        Btn(to.map { g("انقله إلى ", "انقليه إلى ") + whenText($0, now) } ?? g("اختر وقتًا", "اختاري وقتًا"), .go, on: to != nil && !w.busy, act: doMove)
    }
    private func doMove() { let b = base, body: [String: Any?] = ["at": x.at, "to": to, "note": note]; run(g("نُقل اللقاء، ووصله الخبر.", "نُقل اللقاء، ووصلها الخبر.")) { try await Api.post("\(b)/change", body) } }
    @ViewBuilder private var ready: some View {
        if x.open {
            if let s = h["portion"].span { Line(spanText(s), h["review"].span.map { "ومراجعة: \(spanText($0))" } ?? "", "mushaf", true) }
            Wrap {
                Pill(RATING[h["rating"].i].map { "آخر تقدير: \($0)" } ?? g("أوّل لقاءٍ له", "أوّل لقاءٍ لها"))
                Pill(h["practised"].yes ? g("تدرّب ", "تدرّبت ") + ar(h["practised"].i) + " من سبعة أيام" : g("لم يتدرّب هذا الأسبوع", "لم تتدرّب هذا الأسبوع"))
                if h["openMarks"].yes { Pill(count(h["openMarks"].i, "كلمةٌ لم تثبت بعد", "كلمتان لم تثبتا بعد", "كلمات لم تثبت بعد", "كلمةً لم تثبت بعد")) }
            }
            plan
            Btn(x.state == "live" ? g("عُد إلى اللقاء", "عودي إلى اللقاء") : g("ابدأ اللقاء", "ابدئي اللقاء"), .go, icon: "live") { leave("/app/live/\(h["id"].s)") }
        }
    }
    private var plan: some View {
        VStack(alignment: .leading, spacing: 8) { Txt("خطّةٌ مقترحة للقاء", .medium); PlanView(planFor(h)) }
            .padding(15).frame(maxWidth: .infinity, alignment: .leading).background(Tint, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
    @ViewBuilder private var unrated: some View {
        if let t = x.met?["unrated"].s, !t.isEmpty {
            Txt("انتهى اللقاء بلا تقدير. كيف كانت القراءة؟", .small)
            Tiles(RATES, 4, on: { _ in false }, pick: { r in run("حُفظ التقدير.") { try await Api.post("/supervisor/turns/\(t)", ["rating": r]) } })
        }
    }
    private var outside: Bool { ["missed", "late", "sorry", "off"].contains(x.state) && x.at < now - 5 * MIN && x.at > now - 13 * DAY }
    @ViewBuilder private var acts: some View {
        if outside { Btn(g("جرى خارج المقرأة؟ اكتبه", "جرى خارج المقرأة؟ اكتبيه"), .soft, icon: "edit") { held = true } }
        if x.state == "next" || x.state == "late" {
            HStack(spacing: 9) { Btn(g("انقله", "انقليه"), .soft, icon: "calendar", small: true) { moving = true }; Btn(g("ألغِه", "ألغيه"), .soft, icon: "close", small: true, on: !w.busy, act: cancel) }
        }
    }
    private var first: Int { x.was ?? x.at }
    @ViewBuilder private var more: some View {
        if (x.was != nil || x.state == "off") && first > now - HOUR { Btn(g("أعده إلى موعده", "أعيديه إلى موعده"), .soft, icon: "refresh", small: true, on: !w.busy, act: undo) }
        if !h["student"].no { LinkBtn(g("ملفّه", "ملفّها"), "people") { leave("/app/students/\(h["student"]["id"].s)") } }
    }
    private func undo() { let b = base, at = first; run("عاد اللقاء إلى موعده.") { try await Api.post("\(b)/change/undo", ["at": at]) } }
    private func cancel() {
        let b = base, at = x.at, extra = x.extra
        asking = Asking("إلغاء هذا اللقاء وحده؟", g("يصله الخبر، وله أن يحجز بدلًا منه.", "يصلها الخبر، ولها أن تحجز بدلًا منه."), g("ألغِه", "ألغيه")) { run(g("أُلغي اللقاء، ووصله الخبر.", "أُلغي اللقاء، ووصلها الخبر.")) { try await Api.post(extra ? "\(b)/change/undo" : "\(b)/change", ["at": at]) } }
    }
}
/// A meeting that took place by phone or face to face: written here, so it is not lost from the record.
private struct HeldSheet: View {
    let x: Meet
    let saved: () -> Void
    @State private var long: Int
    @State private var s: Span
    @State private var r = 0
    @State private var note = ""
    @State private var w = Work()
    init(x: Meet, saved: @escaping () -> Void) {
        self.x = x; self.saved = saved
        _long = State(initialValue: x.h["duration"].i); _s = State(initialValue: x.h["portion"].span ?? Span(1, 1, 1, 7))
    }
    private var lengths: [(Int, String)] { Set([15, 30, 45, 60, x.h["duration"].i]).sorted().map { ($0, ar($0)) } }
    var body: some View {
        SheetBox("لقاءٌ جرى خارج المقرأة", "\(x.who)، \(whenText(x.at))") {
            Txt("كم دقيقة؟", .small)
            Seg(lengths, long) { long = $0 }
            Txt("ما قُرئ", .small)
            SpanPick(s, set: { s = $0 })
            Txt("التقدير (إن شئت)", .small)
            Tiles(RATES, 4, on: { $0 == r }, pick: { r = r == $0 ? 0 : $0 })
            Field("كلمةٌ للطالب (إن شئت)", $note, max: 500)
            Btn("اكتبه في السجلّ", .go, on: !w.busy, act: save)
        }
    }
    private func save() {
        let next: Span? = x.h["kind"].s == "tafsir" ? nil : r == 1 ? s : nextSpan(s), at = min(x.at, nowMs() - long * MIN), id = x.h["id"].s
        let body: [String: Any?] = ["at": at, "minutes": long, "span": s, "rating": r > 0 ? r : nil, "note": note, "next": next]
        w.run("كُتب اللقاء في السجلّ.", then: saved) { try await Api.post("/supervisor/halaqat/\(id)/held", body) }
    }
}
struct ExtraSheet: View {
    let pairs: [J], at: Int?
    let saved: () -> Void
    @State private var who: String
    @State private var to: Int?
    @State private var note = ""
    @State private var w = Work()
    @Environment(\.dismiss) private var dismiss
    init(pairs: [J], at: Int? = nil, saved: @escaping () -> Void) {
        self.pairs = pairs; self.at = at; self.saved = saved
        _who = State(initialValue: pairs.count == 1 ? pairs[0]["id"].s : ""); _to = State(initialValue: at)
    }
    private var label: String { who.isEmpty ? "اختر الطالب" : to.map { "أضف لقاء \(whenText($0))" } ?? "اختر وقتًا" }
    var body: some View {
        SheetBox("لقاءٌ زائد", at.map { whenText($0) } ?? "تعويضًا أو استعدادًا") {
            if pairs.count > 1 { Wrap { ForEach(pairs.map { Item($0) }) { p in Chip(p.j["student"]["name"].s, who == p.id) { who = p.id } } } }
            if at == nil && !who.isEmpty { Load("/supervisor/halaqat/\(who)/free") { d in DatesPick(d["soon"].list.map { $0.i }, to, set: { to = $0 }) } }
            Field("كلمةٌ له (إن شئت)", $note)
            Btn(label, .go, on: !who.isEmpty && to != nil && !w.busy, act: add)
        }
    }
    private func add() { let id = who, body: [String: Any?] = ["at": to, "note": note]; w.run("أُضيف اللقاء، ووصله الخبر.", then: { saved(); dismiss() }) { try await Api.post("/supervisor/halaqat/\(id)/extra", body) } }
}

// ───── The calendar: a week in the sky, a day of it on the page, four weeks ahead ─────
/// «اليوم», «غدًا», «يوم الأحد».
@MainActor func dayWord(_ d: Int) -> String {
    let i: Int = (midnight(d) - midnight(Store.shared.tick)) / DAY
    return i == 0 ? "اليوم" : i == 1 ? "غدًا" : "يوم " + DAYS[weekDay(d, AMMAN)]
}
/// The seven days of a week and how many meetings each has.
@MainActor func weekDays(_ week: Int, _ all: [Meet]) -> [WeekDay] {
    weekOf(midnight(Store.shared.tick) + week * 7 * DAY) { d in all.filter { $0.at >= d && $0.at < d + DAY && $0.state != "off" }.count }
}
/// The meetings of one day under its name, and the hours that are still free in it.
struct DayPart: View {
    let day: Int, list: [Meet], sub: (Meet) -> String, f: Bool, end: String, go: () -> Void, pick: (Meet) -> Void
    var under = ""
    var open: [Int] = []
    var free: (Int) -> Void = { _ in }
    private var title: String {
        let n: Int = list.filter { $0.state != "off" }.count
        return n == 0 ? "لا لقاءات " + dayWord(day) : manyOf(n, "لقاءٌ واحد", "لقاءان", "لقاءات", "لقاءً") + " " + dayWord(day)
    }
    /// «مساءً» is said only when a morning hour is among them.
    private func hour(_ at: Int) -> String {
        let mixed: Bool = open.contains { ($0 - day) / MIN < 720 }, t: String = clock(at)
        return mixed ? t : String(t.prefix { $0 != " " })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Heading(title, end, act: go)
            if !under.isEmpty { Words(under, 14, .regular) }
            if !list.isEmpty { Agenda(list, sub: sub, f: f, pick: pick) }
        }
        if !open.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) { Heading("أوقاتٌ خالية"); Words(g("المس وقتًا لتضيف فيه لقاءً", "المسي وقتًا لتضيفي فيه لقاءً"), 14, .regular) }
                Wrap { ForEach(open, id: \.self) { t in Button { buzz(); free(t) } label: { Words(hour(t), 15, .semibold, lines: 1).padding(.horizontal, 17).frame(height: 44).background(Tint, in: Capsule()).contentShape(Capsule()) }.buttonStyle(Sunk()).accessibilityLabel(clock(t)) } }
            }
        }
        if list.isEmpty && open.isEmpty { Blank("calendar") }
    }
}
private struct FreeTime: Identifiable { let id: Int }
struct SheikhCalendar: View {
    @State private var week = 0
    @State private var at = 0
    @State private var open: Meet?
    @State private var extra: FreeTime?
    @State private var off = false
    private let hoursUrl = "/supervisor/hours"
    private var s: Store { Store.shared }
    private var now: Int { s.tick }
    private var start: Int { midnight(now) + week * 7 * DAY }
    private func meets(_ d: J) -> [Meet] { agenda(d["halaqat"].list, start, start + 7 * DAY, now, d["met"].list, d["excuses"].list) }
    /// What remains of today.
    private var rest: [Meet] {
        guard let d = s.data[s.home] else { return [] }
        let from: Int = midnight(now)
        return agenda(d["halaqat"].list, from, from + DAY, now, d["met"].list, d["excuses"].list).filter { $0.state == "next" || $0.state == "late" }
    }
    private func away(_ h: J?, _ d: Int) -> Bool { (h?["leaves"].list ?? []).contains { d + DAY / 2 >= $0["from"].i && d + DAY / 2 < $0["to"].i } }
    private func saved() { s.refresh(s.home, hoursUrl) }
    private func turn(_ w: Int) { if w >= 0 && w <= 3 { withAnimation(.easeOut(duration: 0.2)) { week = w } } }
    var body: some View {
        Page(s.home, hoursUrl, sky: lowOf(s.home, high: 82) { sky($0) }) {
            Load(s.home) { d in day(d, s.kept(hoursUrl) ?? J(nil)) }
        }
        .task { await s.load(hoursUrl) }
        .sheet(isPresented: $off) { DayOffSheet(rest: rest) }
        .sheet(item: $open) { MeetSheet(x: $0, saved: saved) }
        .sheet(item: $extra) { ExtraSheet(pairs: s.data[s.home]?["halaqat"].list ?? [], at: $0.id, saved: saved) }
    }
    private func sky(_ d: J) -> Low {
        let l: [WeekDay] = weekDays(week, meets(d))
        var x = Low()
        if away(s.kept(hoursUrl), start + at * DAY) { x.say = "يومُ إجازة"; x.line = g("لا لقاءات لك فيه", "لا لقاءات لكِ فيه") }
        return x.live(82, must: true) { Week(l, at, swipe: { turn(week + $0) }) { at = $0 } }.weeks(week) { turn($0) }
    }
    @ViewBuilder private func day(_ d: J, _ h: J) -> some View {
        let day: Int = start + at * DAY, all: [Meet] = meets(d), list: [Meet] = all.filter { $0.at >= day && $0.at < day + DAY }
        let open: [Int] = h.no ? [] : freeOn(day, h["hours"].list, all, h["lesson"].i, now, h["leaves"].list)
        DayPart(day: day, list: list, sub: { $0.h["portion"].span.map(spanText) ?? "بلا وِرد" }, f: iAmF, end: "أوقاتي وإجازاتي", go: { s.go("/app/hours") }, pick: { self.open = $0 }, under: Zone.abroad ? "الأوقات بتوقيت عمّان" : "", open: open, free: { extra = FreeTime(id: $0) })
        if rest.count > 1 { InkLink(g("تعذّر عليّ بقيّة اليوم", "تعذّرت عليّ بقيّة اليوم"), "bell-off") { off = true } }
    }
}

// ───── The students ─────
struct StudentScreen: View {
    let id: String
    @State private var which = ""
    private var url: String { "/supervisor/students/\(id)" }
    /// Of him what the first page already knows, so that his face is there at once.
    private var known: J? { Store.shared.kept(Store.shared.home)?["halaqat"].list.first { $0["student"]["id"].s == id }?["student"] }
    private func places(_ d: J) -> [J] { d["places"].list }
    private func place(_ d: J) -> J { places(d).first { $0["halaqa"].s == which } ?? places(d).first ?? J(nil) }
    var body: some View { Page(url, sky: sky) { Load(url) { d in content(d) } } }
    private var sky: Low {
        guard let d = Store.shared.kept(url) else {
            if Store.shared.errors[url] != nil || known == nil { return lowOf(url) { _ in Low() } }
            return Low().person(known?["name"].s ?? "", iAmF, " ")
        }
        let p: J = place(d), last: String = d["turns"].list.first.flatMap { RATING[$0["rating"].i] } ?? ""
        let line: String = kind(p["kind"].s).label + (last.isEmpty ? "" : "، وآخر تقديرٍ «" + last + "»")
        return Low().person(d["name"].s, d["gender"].s == "f", line).end("send", g("شارك تقريره", "شاركي تقريرها")) { share(report(d, p)) }
    }
    @ViewBuilder private func content(_ d: J) -> some View {
        let p: J = place(d), hid: String = p["halaqa"].s
        if places(d).count > 1 { Seg(places(d).map { ($0["halaqa"].s, kind($0["kind"].s).label) }, hid) { which = $0 } }
        StudentPlace(id: id, d: d, p: p).id(hid)
        StudentFacts(id: id, d: d, p: p)
    }
    private func report(_ d: J, _ p: J) -> String {
        let m = d["meetings"].list
        var t = "\(d["name"].s) في مقرأة الارتقاء\n\(g("حضر", "حضرت")) \(ar(m.filter { $0["present"].yes }.count)) من آخر \(ar(m.count)) لقاءات."
        if let s = p["portion"].span { t += "\n" + g("وِرده القادم: ", "وِردها القادم: ") + spanText(s) }
        if let n = d["turns"].list.first?["note"].s, !n.isEmpty { t += "\n" + g("كلمة شيخه: ", "كلمة معلّمتها: ") + n }
        return t
    }
}
private enum StudentSheet: String, Identifiable { case wird, goal, times, extra, task, memo; var id: String { rawValue } }
private struct StudentPlace: View {
    let id: String, d: J, p: J
    @State private var sheet: StudentSheet?
    @State private var w = Work()
    init(id: String, d: J, p: J) { self.id = id; self.d = d; self.p = p }
    private var hid: String { p["halaqa"].s }
    private var lesson: Bool { p["kind"].s == "tafsir" }
    private func saved() { Store.shared.refresh("/supervisor/students/\(id)", Store.shared.home) }
    var body: some View { VStack(alignment: .leading, spacing: 30) { wird; times; between; note }.sheet(item: $sheet) { which($0) } }
    @ViewBuilder private func which(_ s: StudentSheet) -> some View {
        switch s {
        case .wird: WirdSheet(title: lesson ? "الدرس القادم" : "الوِرد القادم", sub: d["name"].s, span: p["portion"].span, review: p["review"].span, withReview: kind(p["kind"].s).review, label: g("احفظ الوِرد", "احفظي الوِرد"), done: saveWird)
        case .goal: GoalSheet(halaqa: hid, goal: p["goal"].orNil, week: p["times"].list.count, saved: saved)
        case .times: StudentTimesSheet(halaqa: hid, name: d["name"].s, p: p, saved: saved)
        case .extra: ExtraSheet(pairs: [J(["id": hid, "student": ["name": d["name"].s]] as [String: Any])], saved: saved)
        case .task: TaskSheet(halaqa: hid, saved: saved)
        case .memo: MemoSheet(halaqa: hid, memo: p["memo"].s, saved: saved)
        }
    }
    private func saveWird(_ v: Span, _ r: Span?) { let i = id, body: [String: Any?] = ["halaqa": hid, "from": v.from, "to": v.to, "review": r]; w.run("حُفظ الوِرد.", then: saved) { try await Api.post("/supervisor/students/\(i)/portion", body) } }
    /// As «وِردك» on the student's own first page: a small word over a large one.
    private var wird: some View {
        let span: Span? = p["portion"].span, has: Bool = !p["goal"].no
        var ways: [Entry] = []
        if !has { ways.append(Entry(g("ضع هدفًا", "ضعي هدفًا"), "flag") { sheet = .goal }) }
        ways.append(Entry(g("مصحفه", "مصحفها"), "map") { Store.shared.go("/app/students/\(id)/mushaf") })
        ways.append(Entry("تقرير الشهر", "table") { Store.shared.go("/app/students/\(id)/month") })
        return VStack(alignment: .leading, spacing: 0) {
            Words(lesson ? g("درسه القادم", "درسها القادم") : g("وِرده القادم", "وِردها القادم"), 15, .semibold)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Words(span.map(spanText) ?? "لم يُحدَّد بعد", 28, .bold, lines: 2).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader).frame(maxWidth: .infinity, alignment: .leading)
                quiet(span == nil ? g("حدّده", "حدّديه") : g("غيّره", "غيّريه")) { sheet = .wird }
            }
            if let r = p["review"].span { Words("ومراجعة: " + spanText(r), 14, .regular) }
            if let x = p["goal"].orNil { Button { buzz(); sheet = .goal } label: { GoalView(x).contentShape(Rectangle()) }.buttonStyle(Sunk(to: 0.98)).padding(.top, 16).accessibilityHint(g("المس لتغيّره", "المسي لتغيّريه")) }
            Ways(l: ways).padding(.top, 8)
        }
    }
    private func quiet(_ t: String, _ act: @escaping () -> Void) -> some View { Button { buzz(); act() } label: { Words(t, 14, .medium, lines: 1).fixedSize().padding(.vertical, 13).padding(.horizontal, 12).contentShape(Rectangle()) }.buttonStyle(Sunk()).padding(.vertical, -13).padding(.horizontal, -12) }
    /// Never one that has gone by, though the page was kept since yesterday.
    private var soon: Int { nextAt(p, Store.shared.tick) }
    private var times: some View {
        VStack(alignment: .leading, spacing: 2) {
            Heading(g("مواعيده", "مواعيدها"), g("غيّرها", "غيّريها")) { sheet = .times }
            Words(timesText(p["times"].times), 16.5, .semibold).padding(.top, 6)
            Words(minutes(p["duration"].i) + (soon > 0 ? "، والقادم " + whenText(soon) : ""), 14, .regular)
            InkLink("لقاءٌ زائد", "plus") { sheet = .extra }
        }
    }
    private var between: some View {
        let did: Int = d["week"].list.filter { $0["on"].yes }.count
        return VStack(alignment: .leading, spacing: 14) {
            Heading("بين اللقاءين", "مهمّةٌ جديدة") { sheet = .task }
            WeekDots(d["week"].list)
            Words(did > 0 ? g("عمل في ", "عملت في ") + count(did, "يومٍ واحد", "يومين", "أيّام", "يومًا") + " من آخر سبعة" : "لا علامة في آخر سبعة أيّام", 14, .regular)
            if !p["tasks"].list.isEmpty { Rows(p["tasks"].list) { t in Line(t["title"].s, taskState(t)) { LinkBtn(g("أنهِها", "أنهيها"), on: !w.busy) { endTask(t["id"].s) } } } }
        }
    }
    private func endTask(_ i: String) { w.run("انتهت المهمّة.", then: saved) { try await Api.post("/supervisor/tasks/\(i)/end") } }
    private func taskState(_ t: J) -> String { if t["daily"].yes { return g("كلّ يوم، علّمها ", "كلّ يوم، علّمتها ") + ar(t["n"].i) }; return t["n"].yes ? g("أتمّها", "أتمّتها") : "لم تتمّ بعد" }
    private var note: some View { Line("ملاحظتي لنفسي", p["memo"].yes ? p["memo"].s : g("لا يراها غيرك، وتظهر لك في اللقاء", "لا يراها غيرك، وتظهر لكِ في اللقاء"), "lock", act: { sheet = .memo }) }
}
private struct MemoSheet: View {
    let halaqa: String
    let saved: () -> Void
    @State private var memo: String
    @State private var w = Work()
    @Environment(\.dismiss) private var dismiss
    init(halaqa: String, memo: String, saved: @escaping () -> Void) { self.halaqa = halaqa; self.saved = saved; _memo = State(initialValue: memo) }
    var body: some View {
        SheetBox("ملاحظتي لنفسي", g("لا يراها غيرك، وتظهر لك في اللقاء", "لا يراها غيرك، وتظهر لكِ في اللقاء")) { Field(g("مثل: يسرع في أواخر الآيات", "مثل: تسرع في أواخر الآيات"), $memo, max: 2000, lines: 4); Btn(g("احفظها", "احفظيها"), .go, icon: "check", on: !w.busy, act: save) }
    }
    private func save() { let t = memo, h = halaqa; w.run("حُفظت.", then: { saved(); dismiss() }) { try await Api.post("/supervisor/halaqat/\(h)/memo", ["memo": t]) } }
}
private struct StudentFacts: View {
    let id: String, d: J, p: J
    var body: some View {
        if p["kind"].s != "tafsir" { WholeCard(halaqa: p["halaqa"].s, name: d["name"].s).id(p["halaqa"].s) }
        quizzes
        if !d["skills"].list.isEmpty { VStack(alignment: .leading, spacing: 4) { Heading(g("مهاراته", "مهاراتها"), "من تقييمك"); Skills(d["skills"].list) } }
        MirrorCard(d["turns"].list)
        Came(d["meetings"].list)
        if !d["turns"].list.isEmpty { VStack(alignment: .leading, spacing: 4) { Heading(g("تلاواته", "تلاواتها")); TurnList(d["turns"].list) } }
    }
    @ViewBuilder private var quizzes: some View {
        let l = Array(d["quizzes"].list.enumerated())
        if !l.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Heading(g("اختبارات حفظه", "اختبارات حفظها"))
                Words(g("ثبت من أخطائه ", "ثبت من أخطائها ") + ar(d["words"]["fixed"].i) + "، وبقي " + ar(d["words"]["open"].i), 14, .regular)
                Side { ForEach(l, id: \.offset) { x in quiz(x.element) } }
            }
        }
    }
    private func quiz(_ z: J) -> some View {
        VStack(spacing: 0) { Words(ar(z["good"].i) + "/" + ar(z["total"].i), 19, .bold); Words(day(z["at"].i), 13, .regular) }
            .padding(.horizontal, 16).padding(.vertical, 9).background(z["good"].i == z["total"].i ? Wash : Tint, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
/// The next portion, and what is reviewed with it. `why`: how it was suggested; `file`: the way to his own page.
private struct WirdSheet: View {
    let title, sub: String
    let withReview: Bool
    let label: String, why: String, file: String
    let done: (Span, Span?) -> Void
    @State private var v: Span
    @State private var r: Span?
    @Environment(\.dismiss) private var dismiss
    init(title: String, sub: String, span: Span?, review: Span?, withReview: Bool, label: String, why: String = "", file: String = "", done: @escaping (Span, Span?) -> Void) {
        self.title = title; self.sub = sub; self.withReview = withReview; self.label = label; self.why = why; self.file = file; self.done = done
        _v = State(initialValue: span ?? Span(1, 1, 1, 7)); _r = State(initialValue: review)
    }
    var body: some View {
        SheetBox(title, sub) {
            if !why.isEmpty { Txt(why) }
            SpanPick(v, set: { v = $0 })
            if withReview {
                Check("ومعه مراجعة", on: r != nil, set: { r = $0 ? Span(1, 1, 1, 7) : nil })
                if let x = r { SpanPick(x, set: { r = $0 }) }
            }
            Btn(label, .go, icon: "check") { done(v, withReview ? r : nil); dismiss() }
            if !file.isEmpty { Btn(g("ملفّه", "ملفّها"), .soft, icon: "people") { dismiss(); let h = file; Task { try? await Task.sleep(for: .milliseconds(400)); Store.shared.go(h) } } }
        }
    }
}
private struct StudentTimesSheet: View {
    let halaqa, name: String
    let saved: () -> Void
    @State private var v: [Time]
    @State private var len: Int
    @State private var w = Work()
    @Environment(\.dismiss) private var dismiss
    init(halaqa: String, name: String, p: J, saved: @escaping () -> Void) {
        self.halaqa = halaqa; self.name = name; self.saved = saved
        _v = State(initialValue: p["times"].times); _len = State(initialValue: p["duration"].i)
    }
    var body: some View {
        SheetBox("مواعيد \(name)", "كلّ أسبوع، بتوقيت الأردن") {
            Seg(LENGTHS.map { ($0, "\(ar($0)) د") }, len) { len = $0 }
            Load("/supervisor/halaqat/\(halaqa)/free?len=\(len)") { d in TimesPick(d["weekly"].times, v, any: true, set: { v = $0 }) }
            Btn(v.isEmpty ? "احفظ بلا مواعيد" : "اعتمد: \(timesText(v))", .go, on: !w.busy, act: save)
        }
    }
    private func save() { let h = halaqa, body: [String: Any?] = ["times": v, "duration": len]; w.run("حُفظت مواعيده، ووصله الخبر.", then: { saved(); dismiss() }) { try await Api.post("/supervisor/halaqat/\(h)/times", body) } }
}
private struct TaskSheet: View {
    let halaqa: String
    let saved: () -> Void
    @State private var t = ""
    @State private var daily = true
    @State private var w = Work()
    @Environment(\.dismiss) private var dismiss
    private let ready = ["كرّر الوِرد عشر مرّاتٍ نظرًا", "اقرأه في صلاتك", "اسمعه بصوت قارئٍ متقن", "اكتب الآيات بخطّك", "راجع كلماتك التي أخطأت فيها"]
    var body: some View {
        SheetBox("مهمّةٌ بين اللقاءين", "تظهر في يومه، ويعلّمها فتراها") {
            Wrap { ForEach(ready, id: \.self) { x in Chip(x, t == x) { t = x } } }
            Field("المهمّة", $t, max: 120)
            Seg([(true, "كلّ يوم"), (false, "مرّةً واحدة")], daily) { daily = $0 }
            Btn("أرسلها", .go, icon: "send", on: t.trimmingCharacters(in: .whitespaces).count > 1 && !w.busy, act: send)
        }
    }
    private func send() { let h = halaqa, body: [String: Any?] = ["title": t, "daily": daily]; w.run("وصلته المهمّة.", then: { saved(); dismiss() }) { try await Api.post("/supervisor/halaqat/\(h)/tasks", body) } }
}
/// The surahs and parts finished with this sheikh; one touch writes the certificate.
struct WholeCard: View {
    fileprivate struct Piece: Identifiable, Hashable { let part: String, n: Int; var id: String { "\(part)\(n)" }; var title: String { part == "juz" ? "الجزء \(ar(n))" : "سورة \(SURAHS[n - 1])" } }
    let halaqa, name: String
    @State private var give: Piece?
    @State private var note = ""
    @State private var w = Work()
    init(halaqa: String, name: String) { self.halaqa = halaqa; self.name = name }
    private var url: String { "/supervisor/halaqat/\(halaqa)/whole" }
    private var d: J { Store.shared.data[url] ?? J(nil) }
    private func cert(_ x: Piece) -> String? { d["certs"].list.first { $0["part"].s == x.part && $0["n"].i == x.n }?["id"].s }
    private var list: [Piece] {
        let juz: [Piece] = d["juz"].list.map { Piece(part: "juz", n: $0.i) }
        let surahs: [Piece] = d["surahs"].list.map { Piece(part: "surah", n: $0.i) }
        let all: [Piece] = juz + surahs
        return Array((all.filter { cert($0) == nil } + all.filter { cert($0) != nil }).prefix(18))
    }
    var body: some View {
        ZStack { if !list.isEmpty { VStack(alignment: .leading, spacing: 10) { Heading(g("أتمّ عندك", "أتمّت عندكِ")); Words(g("المس ما أتمّه لتكتب له شهادة", "المسي ما أتمّته لتكتبي لها شهادة"), 14, .regular); Wrap { ForEach(list) { chip($0) } } } } else { Color.clear.frame(height: 0) } }
            .task { await Store.shared.load(url) }
            .sheet(item: $give) { x in
                SheetBox("شهادةٌ بإتمام \(x.title)", "ل\(name)، وتبقى برقمٍ يُتحقَّق منها به") { Field("كلمةٌ تُكتب فيها (إن شئت)", $note, max: 300); Btn("اكتبها", .go, icon: "star", on: !w.busy) { write(x) } }
            }
    }
    private func chip(_ x: Piece) -> some View { let c = cert(x); return Chip(x.title, c != nil, icon: c != nil ? "check" : "") { if let c { Store.shared.go("/app/cert/\(c)") } else { note = ""; give = x } } }
    private func write(_ x: Piece) { let h = halaqa, body: [String: Any?] = ["part": x.part, "n": x.n, "note": note]; w.run { let r = try await Api.post("/supervisor/halaqat/\(h)/cert", body); await finish(r["id"].s) } }
    @MainActor private func finish(_ id: String) async { give = nil; await Store.shared.load(url); Store.shared.go("/app/cert/\(id)") }
}
struct GoalSheet: View {
    private struct Ready: Identifiable { let name: String, x: Int, y: Int; var id: String { name } }
    let halaqa: String, goal: J?, week: Int
    let saved: () -> Void
    @State private var a: Int
    @State private var b: Int
    @State private var by: Int?
    @State private var w = Work()
    @Environment(\.dismiss) private var dismiss
    private let ready = [Ready(name: "جزء عمّ", x: 78, y: 114), Ready(name: "جزء تبارك", x: 67, y: 77), Ready(name: "البقرة", x: 2, y: 2), Ready(name: "المفصّل", x: 50, y: 114), Ready(name: "المصحف كلّه", x: 1, y: 114)]
    init(halaqa: String, goal: J?, week: Int, saved: @escaping () -> Void) {
        self.halaqa = halaqa; self.goal = goal; self.week = week; self.saved = saved
        let u = goal?["by"].i ?? 0
        _a = State(initialValue: goal?["from"]["s"].i ?? 78); _b = State(initialValue: goal?["to"]["s"].i ?? 114); _by = State(initialValue: u > 0 ? u : nil)
    }
    private var span: Span { let lo = min(a, b), hi = max(a, b); return Span(lo, 1, hi, AYAT[hi - 1]) }
    private var all: [(Int, String)] { SURAHS.enumerated().map { ($0.offset + 1, "\(ar($0.offset + 1)) · \($0.element)") } }
    private var need: String? {
        guard let by, week > 0, by > Store.shared.tick else { return nil }
        let n = max(1, Int(Double(by - Store.shared.tick) / Double(7 * DAY) * Double(week)))
        let done = goal?.span == span ? goal?["done"].i ?? 0 : 0, left = max(0, span.count - done)
        return "يلزمه \(ar((left + n - 1) / n)) آية في كل لقاء، في \(ar(n)) لقاءً حتى موعده."
    }
    var body: some View {
        SheetBox("الهدف", "يراه الطالب، ويُحسب ما قُطع منه من نفسه") {
            Wrap { ForEach(ready) { r in Chip(r.name, a == r.x && b == r.y) { a = r.x; b = r.y } } }
            Pick("من سورة", all, a) { a = $0 }
            Pick("إلى سورة", all, b) { b = $0 }
            DateField("يتمّه قبل (إن شئت)", by) { by = $0 + 12 * HOUR }
            if let need { Note(need) }
            Btn("\(spanText(span))، \(ar(span.count)) آية", .go, on: !w.busy) { save(["span": span, "by": by], "حُفظ الهدف، ووصله الخبر.") }
            if goal != nil { Btn("أزل الهدف", .soft, on: !w.busy) { save([:], "أُزيل الهدف.") } }
        }
    }
    private func save(_ body: [String: Any?], _ t: String) { let h = halaqa; w.run(t, then: { saved(); dismiss() }) { try await Api.post("/supervisor/halaqat/\(h)/goal", body) } }
}

// ───── The portions: each student's next one is suggested from where they stopped ─────
struct PlanScreen: View {
    private struct Choice { let next: Span; let review: Span? }
    private let url = "/supervisor/plans"
    @State private var changed: [String: Choice] = [:]
    @State private var off: Set<String> = []
    @State private var each = false
    @State private var edit: Item?
    @State private var w = Work()
    private var why: [String: String] {
        ["new": g("لم يبدأ بعد: اختر أوّل وِردٍ له", "لم تبدأ بعد: اختاري أوّل وِردٍ لها"), "unread": g("وِرده القادم جاهز", "وِردها القادم جاهز"), "again": g("قدّرتَ له «يعيد»، فيعيد وِرده", "قدّرتِ لها «يعيد»، فتعيد وِردها"), "forward": g("قرأ وِرده، وهذا ما يليه بقدره", "قرأت وِردها، وهذا ما يليه بقدرها"), "sealed": g("بلغ آخر المصحف: اختر له بداية", "بلغت آخر المصحف: اختاري لها بداية")]
    }
    private func next(_ s: J) -> Span? { changed[s["halaqa"].s]?.next ?? s["next"].span }
    private func rev(_ s: J) -> Span? { if let c = changed[s["halaqa"].s] { return c.review }; return s["review"].span ?? s["nowReview"].span }
    private func news(_ s: J) -> Bool { guard let n = next(s) else { return false }; return !(s["why"].s == "unread" && n == s["now"].span && rev(s) == s["nowReview"].span) }
    private func ready(_ l: [J]) -> [J] { l.filter { news($0) && !off.contains($0["halaqa"].s) } }
    var body: some View {
        Page(url, sky: lowOf(url, tall: 58) { sky($0["students"].list) }) { Load(url) { d in content(d["students"].list) } }.sheet(item: $edit) { editor($0) }
    }
    /// How many portions are ready, and one touch that sends them all.
    private func sky(_ l: [J]) -> Low {
        if l.isEmpty { return Low(say: g("لا طلاب معك بعد", "لا طالبات معك بعد"), line: "تظهر هنا أورادهم حين تضعهم الإدارة معك") }
        let go: [J] = ready(l), n: Int = l.filter { news($0) }.count
        if n == 0 { return Low(say: "كلّها في مكانها", line: g("ما يليها يُقترح بعد كلّ لقاء، والمس وِردًا لتغيّره", "ما يليها يُقترح بعد كلّ لقاء، والمسي وِردًا لتغيّريه")) }
        let x = Low(say: manyOf(n, "وِردٌ واحدٌ جاهز", "وِردان جاهزان", "أورادٍ جاهزة", "وِردًا جاهزًا"), line: g("ما يلي كلَّ طالبٍ بقدره، والمس وِردًا لتغيّره", "ما يلي كلَّ طالبةٍ بقدرها، والمسي وِردًا لتغيّريه"))
        return x.button(go.isEmpty ? g("اختر ما تعتمده", "اختاري ما تعتمدينه") : g("اعتمد ", "اعتمدي ") + count(go.count, "وِردًا واحدًا", "وِردين", "أوراد", "وِردًا"), "check", on: !go.isEmpty && !w.busy) { save(go) }
    }
    private func editor(_ x: Item) -> some View {
        let k: Kind = kind(x.j["kind"].s), name: String = x.j["name"].s, last: String = x.j["last"].no ? "" : "، آخر لقاءٍ " + day(x.j["last"]["at"].i)
        let sub: String = k.label + last, reason: String = why[x.j["why"].s] ?? "", file: String = "/app/students/" + x.j["id"].s, span: Span? = next(x.j) ?? x.j["now"].span
        return WirdSheet(title: "وِرد " + name, sub: sub, span: span, review: rev(x.j), withReview: k.review, label: g("هذا وِرده", "هذا وِردها"), why: reason, file: file) { v, r in changed[x.id] = Choice(next: v, review: r); off.remove(x.id) }
    }
    @ViewBuilder private func content(_ l: [J]) -> some View {
        let sorted: [Item] = (l.filter { news($0) } + l.filter { !news($0) }).map { Item($0, "halaqa") }
        if l.isEmpty { Blank("people") } else {
            Ruled(sorted) { row($0, !alike(l)) }
            alone(l)
        }
    }
    /// One switch for all, until he wishes to choose for each.
    private func alike(_ l: [J]) -> Bool { let n = l.filter { $0["auto"].yes }.count; return !each && (n == 0 || n == l.count) }
    private func alone(_ l: [J]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Switch("توضع الأوراد وحدها", g("بعد كلّ لقاء، ولك أن تغيّرها", "بعد كلّ لقاء، ولكِ أن تغيّريها"), on: !l.contains { !$0["auto"].yes }, enabled: !w.busy, set: { all(l, $0) })
            if alike(l) && l.count > 1 { InkLink(g("اختر لكلّ طالبٍ وحده", "اختاري لكلّ طالبةٍ وحدها")) { each = true } }
        }
    }
    private func all(_ l: [J], _ on: Bool) {
        let ids: [String] = l.filter { $0["auto"].yes != on }.map { $0["halaqa"].s }
        w.run("حُفظ.", then: { Store.shared.refresh(url) }) { for id in ids { try await Api.post("/supervisor/halaqat/\(id)/auto", ["on": on]) } }
    }
    /// His face, who he is and how he last read, the portion large, and what is reviewed with it. Touched, it is changed; the tick at the end takes it out or in.
    private func row(_ x: Item, _ apart: Bool) -> some View {
        let s: J = x.j, k: Kind = kind(s["kind"].s), id: String = x.id, own: Bool = s["auto"].yes, take: Bool = !off.contains(id), name: String = s["name"].s
        let about: String = name + (RATING[s["last"]["rating"].i].map { "، " + $0 } ?? ""), span: String = next(s).map(spanText) ?? g("اختر أوّل وِردٍ له", "اختاري أوّل وِردٍ لها")
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 14) {
                Button { buzz(); edit = x } label: {
                    HStack(spacing: 14) {
                        Ava(name, iAmF)
                        VStack(alignment: .leading, spacing: 0) {
                            Words(about, 14, .regular); Words(span, 21, .bold)
                            if k.review, let r = rev(s) { Words("ومراجعة: " + spanText(r), 14, .regular) }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.contentShape(Rectangle())
                }.buttonStyle(Sunk(to: 0.98)).accessibilityHint(g("المس لتغيّره", "المسي لتغيّريه"))
                if news(s) { Button { buzz(); if take { off.insert(id) } else { off.remove(id) } } label: { Tick(take, 32).frame(width: 48, height: 48).contentShape(Rectangle()) }.buttonStyle(Sunk()).padding(.trailing, -8).accessibilityLabel("يُعتمد وِرد " + name).accessibilityAddTraits(take ? .isSelected : []) }
            }
            if apart { Chip("يوضع وحده", own, icon: "swap") { if !w.busy { auto(id, !own) } }.padding(.leading, 60) }
        }.padding(.vertical, 12)
    }
    private func auto(_ id: String, _ on: Bool) { w.run("", then: { Store.shared.refresh(url) }) { try await Api.post("/supervisor/halaqat/\(id)/auto", ["on": on]) } }
    private func save(_ l: [J]) {
        var body: [[String: Any?]] = []
        for s in l.prefix(30) { if let n = next(s) { body.append(["halaqa": s["halaqa"].s, "from": n.from, "to": n.to, "review": kind(s["kind"].s).review ? rev(s) : nil]) } }
        let list = body
        w.run("اعتُمدت الأوراد ووصلت أصحابها.", then: { changed = [:]; Store.shared.refresh(url, Store.shared.home) }) { try await Api.post("/supervisor/plans", ["list": list]) }
    }
}

// ───── When he receives, for how long, and when he is away ─────
struct HoursScreen: View {
    private struct Win: Identifiable, Hashable { let id = UUID(); let d: Int; var a: Int; var b: Int }
    private let url = "/supervisor/hours"
    @State private var list: [Win]?
    @State private var len = 30
    @State private var selfbook = true
    @State private var leaving = false
    @State private var asking: Asking?
    @State private var w = Work()
    private var bad: Bool { let l = list ?? []; return l.contains { a in a.b <= a.a || l.contains { $0.id != a.id && $0.d == a.d && a.a < $0.b && $0.a < a.b } } }
    private func again() { Store.shared.refresh(url, Store.shared.home) }
    var body: some View {
        Page(url, sky: Low()) { Load(url) { d in content(d).onAppear { fill(d) } } }
            .ask($asking)
            .sheet(isPresented: $leaving) { LeaveSheet(saved: again) }
    }
    private func content(_ d: J) -> some View {
        VStack(alignment: .leading, spacing: 30) {
            windows
            settings
            if bad { Warn("وقتان متداخلان في يومٍ واحد، أو نهايةٌ قبل بدايتها.", "clock") }
            WorkDeed(g("احفظ أوقاتي", "احفظي أوقاتي"), on: !bad && !w.busy && list != nil, act: save)
            leaves(d)
        }
    }
    private func fill(_ d: J) { if list != nil { return }; list = d["hours"].list.map { Win(d: $0["d"].i, a: $0["a"].i, b: $0["b"].i) }; len = d["lesson"].i; selfbook = d["selfbook"].yes }
    private var windows: some View {
        VStack(alignment: .leading, spacing: 4) {
            Heading("أوقاتي", "بتوقيت عمّان")
            Words(g("منها تُقترح مواعيد الطلاب، ومنها يحجزون البديل", "منها تُقترح مواعيد الطالبات، ومنها يحجزن البديل"), 14, .regular)
            if let f = model { InkLink(g("اجعل الأيّام كلّها مثل ", "اجعلي الأيّام كلّها مثل ") + DAYS[f], "copy") { copy(f) } }
            ForEach(0..<7, id: \.self) { i in dayRow(i) }
        }
    }
    private func hours(_ i: Int) -> [[Int]] { (list ?? []).filter { $0.d == i }.map { [$0.a, $0.b] }.sorted { $0[0] < $1[0] } }
    /// The first day he receives on, when the others are not like it.
    private var model: Int? { guard let f = (0..<7).first(where: { !hours($0).isEmpty }) else { return nil }; let h = hours(f); return (0..<7).contains { hours($0) != h } ? f : nil }
    private func copy(_ f: Int) { let h = hours(f); list = (0..<7).flatMap { i in h.map { Win(d: i, a: $0[0], b: $0[1]) } } }
    @ViewBuilder private func dayRow(_ i: Int) -> some View {
        let mine = (list ?? []).filter { $0.d == i }.sorted { $0.a < $1.a }
        if i > 0 { Sep() }
        HStack { VStack(alignment: .leading, spacing: 0) { Words(DAYS[i], 16.5, .semibold); if mine.isEmpty { Words("لا أستقبل", 14, .regular) } }.frame(maxWidth: .infinity, alignment: .leading); InkLink(mine.isEmpty ? g("أضف وقتًا", "أضيفي وقتًا") : "وقتٌ آخر", "plus") { add(i, mine.last) } }.frame(minHeight: 58)
        ForEach(mine) { window($0) }
    }
    private func window(_ x: Win) -> some View {
        HStack(spacing: 9) {
            TimeField(x.a) { change(x.id, a: $0) }
            Txt("إلى")
            TimeField(x.b) { change(x.id, b: $0 == 0 ? 1440 : $0) }
            Spacer()
            Round("close", "احذف هذا الوقت", fill: Tint, size: 40) { list?.removeAll { $0.id == x.id } }
        }.padding(.bottom, 10)
    }
    private func add(_ d: Int, _ last: Win?) {
        let f = list?.first, a: Int = last.map { min(1320, $0.b + 60) } ?? f?.a ?? 1020, b: Int = last != nil ? a + 60 : f?.b ?? a + 180
        list?.append(Win(d: d, a: a, b: min(1440, b)))
    }
    private func change(_ id: UUID, a: Int? = nil, b: Int? = nil) { guard var l = list, let i = l.firstIndex(where: { $0.id == id }) else { return }; if let a { l[i].a = a }; if let b { l[i].b = b }; list = l }
    private var settings: some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading("طول اللقاء المعتاد")
            Seg(LENGTHS.map { ($0, "\(ar($0)) د") }, len) { len = $0 }
            Switch(g("يحجز الطالب بنفسه", "تحجز الطالبة بنفسها"), g("ينقل لقاءه إلى وقتٍ خالٍ عندك، أو يحجز بدلًا ممّا سقط، ويصلك الخبر", "تنقل لقاءها إلى وقتٍ خالٍ عندك، أو تحجز بدلًا ممّا سقط، ويصلك الخبر"), on: selfbook, set: { selfbook = $0 })
        }
    }
    private func save() {
        let h: [[String: Any?]] = (list ?? []).map { ["d": $0.d, "a": $0.a, "b": $0.b] }, body: [String: Any?] = ["hours": h, "lesson": len, "selfbook": selfbook]
        w.run("حُفظت أوقاتك.", then: again) { try await Api.post("/supervisor/hours", body) }
    }
    private func leaves(_ d: J) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Heading("إجازاتي", g("سجّل إجازة", "سجّلي إجازة")) { leaving = true }
            Words(g("تسقط لقاءاتها، ويُخبر أصحابها ويعوّضون", "تسقط لقاءاتها، وتُخبر صاحباتها ويعوّضن"), 14, .regular)
            Rows(d["leaves"].list) { x in Line(dates(x), x["note"].s) { if x["shared"].yes { Words("للمقرأة كلّها", 13.5, .semibold) } else { LinkBtn(g("ألغِها", "ألغيها")) { drop(x["id"].s) } } } }
        }
    }
    private func dates(_ x: J) -> String { day(x["from"].i) + (x["to"].i - x["from"].i > DAY ? " إلى \(day(x["to"].i - 1))" : "") }
    private func drop(_ id: String) { asking = Asking("إلغاء هذه الإجازة؟", "تعود لقاءاتها إلى مواعيدها ويُخبر أصحابها.", g("ألغِها", "ألغيها")) { w.run("عادت لقاءاتك إلى مواعيدها.", then: again) { try await Api.post("/supervisor/leaves/\(id)/remove") } } }
}
private struct LeaveSheet: View {
    let saved: () -> Void
    @State private var a = midnight(nowMs()) + DAY
    @State private var b = midnight(nowMs()) + DAY
    @State private var note = ""
    @State private var w = Work()
    @Environment(\.dismiss) private var dismiss
    init(saved: @escaping () -> Void) { self.saved = saved }
    var body: some View {
        SheetBox("إجازة", "تسقط لقاءاتها، ويصل الخبر أصحابها") {
            HStack(spacing: 9) { DateField("من", a) { a = $0; if b < $0 { b = $0 } }; DateField("إلى", b) { b = $0 } }
            Field("كلمةٌ لطلابك (إن شئت)", $note)
            Btn("سجّلها وأخبرهم", .go, on: b >= a && !w.busy, act: send)
        }
    }
    private func send() { let body: [String: Any?] = ["from": a, "to": b + DAY, "note": note]; w.run("سُجّلت إجازتك، ووصل الخبر.", then: { saved(); dismiss() }) { try await Api.post("/supervisor/leaves", body) } }
}

// ───── The isnad: each reading of the whole mushaf, and the ijazah at its end ─────
struct IsnadScreen: View {
    private let url = "/supervisor/isnad"
    @State private var sanad = false
    @State private var give: Item?
    private var sky: Low {
        let x: Low = lowOf(url) { d in d["students"].list.isEmpty ? Low(say: g("لا أحد يعرض عليك ختمته بعد", "لا أحد تعرض عليك ختمتها بعد"), line: "تظهر هنا الختمات وما بقي منها") : Low() }
        return x.failed || x.busy ? x : x.end("edit", "سندك") { sanad = true }
    }
    var body: some View {
        Page(url, sky: sky) { Load(url) { d in list(d) } }
            .sheet(isPresented: $sanad) { SanadSheet(text: Store.shared.data[url]?["sanad"].s ?? "") { Store.shared.refresh(url) } }
            .sheet(item: $give) { x in GiveSheet(s: x.j, noSanad: Store.shared.data[url]?["sanad"].yes != true) }
    }
    @ViewBuilder private func list(_ d: J) -> some View {
        if d["students"].list.isEmpty { Blank("star", g("اكتب سندك", "اكتبي سندك"), "edit") { sanad = true } }
        else { Ruled(d["students"].list.map { Item($0) }) { x in IsnadRow(s: x.j, done: d["given"].list.first { $0["studentId"].s == x.id }) { give = x } } }
    }
}
private struct IsnadRow: View {
    let s: J, done: J?
    let give: () -> Void
    private var p: Int { s["ayat"].i >= 6236 ? 100 : min(99, Int(s["share"].f * 100)) }
    private var place: String { if p == 100 { return g("أتمّ الختمة", "أتمّت الختمة") }; guard let l = s["last"].orNil else { return g("لم يبدأ ختمته بعد", "لم تبدأ ختمتها بعد") }; return g("وقف عند ", "وقفت عند ") + "\(SURAHS[l["s"].i - 1]) \(ar(l["a"].i))" }
    private var pace: String {
        let now = s["pace"].yes ? "\(count(s["pace"].i, "آيةٌ", "آيتان", "آيات", "آية")) في الأسبوع" : "لا عرض في الأسابيع الستّة الأخيرة"
        return now + (s["eta"].yes ? g("، ويتمّ بهذا القدر في ", "، وتتمّ بهذا القدر في ") + monthYear(Int(s["eta"].f)) : "")
    }
    var body: some View {
        let n = s["name"].s
        VStack(alignment: .leading, spacing: 8) {
            Line(n, place, ava: n, f: iAmF, act: { Store.shared.go("/app/students/\(s["id"].s)") }) { Words(percent(p), 19, .bold, lines: 1).fixedSize() }
            Meter(Double(p) / 100)
            if let done { InkLink(g("إجازته، ", "إجازتها، ") + day(done["at"].i), "star") { Store.shared.go("/app/ijazah/\(done["id"].s)") } }
            else if p == 100 { Btn(g("اكتب إجازته", "اكتبي إجازتها"), icon: "star", act: give) }
            else { Words(pace, 14, .regular) }
        }.padding(.bottom, 16)
    }
}
private struct SanadSheet: View {
    let saved: () -> Void
    @State private var text: String
    @State private var w = Work()
    @Environment(\.dismiss) private var dismiss
    init(text: String, saved: @escaping () -> Void) { self.saved = saved; _text = State(initialValue: text) }
    var body: some View {
        SheetBox("سندك", "يُكتب مرّةً، ويُطبع في كل إجازةٍ تكتبها") {
            Field("من شيخك إلى من فوقه، كلّ شيخٍ في سطر", $text, max: 3000, lines: 8)
            Btn("احفظ", .go, on: !w.busy) { let t = text; w.run("حُفظ سندك.", then: { saved(); dismiss() }) { try await Api.post("/supervisor/sanad", ["sanad": t]) } }
        }
    }
}
private struct GiveSheet: View {
    let s: J, noSanad: Bool
    @State private var r = "رواية حفص عن عاصم من طريق الشاطبيّة"
    @State private var note = ""
    @State private var w = Work()
    @Environment(\.dismiss) private var dismiss
    private let all = ["رواية حفص عن عاصم من طريق الشاطبيّة", "رواية شعبة عن عاصم", "رواية ورش عن نافع", "رواية قالون عن نافع"]
    init(s: J, noSanad: Bool) { self.s = s; self.noSanad = noSanad }
    var body: some View {
        SheetBox("إجازة \(s["name"].s)", "ما يُكتب في الإجازة لا يُبدَّل بعدها") {
            Field("الرواية", $r, max: 120)
            Wrap { ForEach(all, id: \.self) { x in Chip(x, x == r) { r = x } } }
            Field("كلمةٌ له (إن شئت)", $note, max: 600, lines: 3)
            if noSanad { Warn("لم تكتب سندك بعد، فتخرج الإجازة بلا سند. اكتبه من زرّ «سندك» أوّلًا.") }
            Btn("اكتبها", .go, icon: "star", on: r.trimmingCharacters(in: .whitespaces).count > 2 && !w.busy, act: write)
        }
    }
    private func write() { let id = s["id"].s, body: [String: Any?] = ["halaqa": s["halaqa"].s, "riwayah": r, "note": note]; w.run { let x = try await Api.post("/supervisor/students/\(id)/ijazah", body); await finish(x["id"].s) } }
    @MainActor private func finish(_ id: String) async { dismiss(); await Store.shared.load("/supervisor/isnad"); Store.shared.go("/app/ijazah/\(id)") }
}

// ───── Questions, the record, benefits and messages ─────
struct QuestionsScreen: View {
    private let url = "/supervisor/questions"
    @State private var open: Item?
    var body: some View { Page(url, sky: lowOf(url) { sky($0["questions"].list) }) { Load(url) { d in list(d["questions"].list) } }.sheet(item: $open) { AnswerSheet(x: $0.j) } }
    private func sky(_ l: [J]) -> Low {
        let n: Int = l.filter { !$0["answer"].yes }.count
        if l.isEmpty { return Low(say: "لا أسئلة", line: g("ما يسأله طلابك بين اللقاءات يصلك هنا", "ما تسأله طالباتك بين اللقاءات يصلك هنا")) }
        return Low(say: n == 0 ? "لا سؤال ينتظرك" : manyOf(n, "سؤالٌ ينتظر جوابك", "سؤالان ينتظران جوابك", "أسئلةٍ تنتظر جوابك", "سؤالًا ينتظر جوابك"), line: g("الجواب بينك وبين صاحبه وحدكما", "الجواب بينكِ وبين صاحبته وحدكما"))
    }
    @ViewBuilder private func list(_ l: [J]) -> some View { if l.isEmpty { Blank("talk") } else { Ruled((l.filter { !$0["answer"].yes } + l.filter { $0["answer"].yes }).map { Item($0) }) { row($0) } } }
    private func row(_ q: Item) -> some View {
        let x: J = q.j, n: String = x["student"].s, done: Bool = x["answer"].yes
        let place: String = x["s"].yes ? "، \(SURAHS[x["s"].i - 1]) \(ar(x["a"].i))" : ""
        return VStack(alignment: .leading, spacing: 8) {
            Line(n, "\(day(x["at"].i))، \(x["halaqa"].s)\(place)", ava: n, f: iAmF)
            Words(x["body"].s, 16.5, .semibold)
            if done { Quote(x["answer"].s); InkLink(g("عدّل الجواب", "عدّلي الجواب"), "edit") { open = q } } else { Btn(g("أجبه", "أجيبيها"), small: true) { open = q } }
        }.padding(.vertical, 12)
    }
}
private struct AnswerSheet: View {
    let x: J
    @State private var a: String
    @State private var w = Work()
    @Environment(\.dismiss) private var dismiss
    init(x: J) { self.x = x; _a = State(initialValue: x["answer"].s) }
    var body: some View {
        SheetBox("جواب \(x["student"].s)") {
            Txt(x["body"].s, .medium)
            if x["s"].yes { Passage(Span(x["s"].i, x["a"].i, x["s"].i, x["a"].i), 26) }
            Field("جوابك", $a, max: 1500, lines: 5)
            Btn("أرسل الجواب", .go, icon: "send", on: !a.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !w.busy, act: send)
        }
    }
    private func send() { let id = x["id"].s, t = a; w.run("وصل جوابك.", then: { dismiss(); Store.shared.refresh("/supervisor/questions", Store.shared.home) }) { try await Api.post("/supervisor/questions/\(id)/answer", ["answer": t]) } }
}
struct LogScreen: View {
    private struct DayOf: Identifiable { let id: String; var list: [Item] }
    private let url = "/supervisor/log"
    @State private var rest: [J] = []
    @State private var more: Bool?
    @State private var w = Work()
    var body: some View { Page(url, sky: lowOf(url, high: 30) { sky($0) }) { Load(url) { d in content(d) } } }
    /// How many this month; and when the last thirty days are all here, a tick for each of them, as high as it was full.
    private func sky(_ d: J) -> Low {
        let l: [J] = d["log"].list + rest, n: Int = d["sum"]["meetings"].i, today: Int = amman(Store.shared.tick)
        if l.isEmpty { return Low(say: "لا لقاءات بعد", line: "يُكتب هنا كلّ لقاءٍ بعد ختمه") }
        let x = Low(say: n == 0 ? "لا لقاءات هذا الشهر" : count(n, "لقاءٌ هذا الشهر", "لقاءان هذا الشهر", "لقاءاتٍ هذا الشهر", "لقاءً هذا الشهر"), line: "وما قُرئ في كلٍّ منها")
        let whole: Bool = !(more ?? d["more"].yes) || amman(l.last?["at"].i ?? 0) <= today - 29
        if !whole { return x }
        var by: [Int: Int] = [:]
        for m in l { by[amman(m["at"].i), default: 0] += 1 }
        let top: Int = max(1, by.values.max() ?? 1)
        return x.ticks((0..<30).map { (i: Int) -> Stick in let k: Int = by[today - 29 + i] ?? 0; return k == 0 ? Stick() : Stick(.done, 12 + 18 * CGFloat(k) / CGFloat(top)) }, "في " + count(by.keys.filter { $0 > today - 30 }.count, "يومٍ واحد", "يومين", "أيّام", "يومًا") + " من ثلاثين")
    }
    private func grouped(_ l: [J]) -> [DayOf] {
        var out: [DayOf] = []
        for x in l { let k = dayHead(x["at"].i); if out.last?.id == k { out[out.count - 1].list.append(Item(x)) } else { out.append(DayOf(id: k, list: [Item(x)])) } }
        return out
    }
    @ViewBuilder private func content(_ d: J) -> some View {
        let l: [J] = d["log"].list + rest, s: J = d["sum"], n: Int = s["meetings"].i
        if l.isEmpty { Blank("table") } else {
            if n > 0 { Nums([(ar(Double(s["spent"].i / 360_000) / 10), "ساعة"), (percent(pct(s["came"].i, n)), "الحضور")]) }
            ForEach(grouped(l)) { x in VStack(alignment: .leading, spacing: 4) { Heading(x.id); Ruled(x.list) { LogRow(m: $0.j) } } }
            if more ?? d["more"].yes { InkLink("ما قبلها", "down", on: !w.busy) { older(l.last?["at"].i ?? 0) } }
        }
    }
    private func older(_ at: Int) { w.run { let r = try await Api.get("/supervisor/log?before=\(at)"); await add(r) } }
    @MainActor private func add(_ r: J) { rest += r["log"].list; more = r["more"].yes }
}
private struct LogRow: View {
    let m: J
    var body: some View {
        let n = m["student"]["name"].s, id = m["student"]["id"].s, f: Bool = iAmF, turns: [Item] = m["turns"].list.map { Item($0) }
        VStack(alignment: .leading, spacing: 7) {
            Line(n, "\(clock(m["at"].i))، \(ar(m["minutes"].i)) د، \(kind(m["kind"].s).label)", ava: n, f: f, act: { Store.shared.go("/app/students/\(id)") }) { if !m["present"].yes { Words(m["excuse"].no ? (f ? "غابت" : "غاب") : (f ? "اعتذرت" : "اعتذر"), 13.5, .semibold) } }
            ForEach(turns) { turn($0.j) }
        }.padding(.bottom, turns.isEmpty ? 0 : 12)
    }
    @ViewBuilder private func turn(_ t: J) -> some View {
        HStack { Words(t["span"].span.map(spanText) ?? "", 15, .semibold).frame(maxWidth: .infinity, alignment: .leading); Rate(t["rating"].i) }
        Details(t["detail"])
        if t["note"].yes { Quote(t["note"].s) }
    }
}
struct LessonsScreen: View {
    private let url = "/supervisor/lessons"
    @State private var writing = false
    @State private var asking: Asking?
    @State private var w = Work()
    private var to: [(String, String)] { (Store.shared.kept(Store.shared.home)?["halaqat"].list ?? []).filter { !$0["student"].no }.map { ($0["id"].s, $0["student"]["name"].s) } }
    private var sky: Low {
        let x: Low = lowOf(url) { d in d["lessons"].list.isEmpty ? Low(say: "لا فوائد بعد", line: g("اكتب فائدةً مرّةً، واختر من تصله من طلابك", "اكتبي فائدةً مرّةً، واختاري من تصلها من طالباتك")) : Low() }
        return x.failed || x.busy ? x : x.end("plus", g("اكتب فائدة", "اكتبي فائدة"), on: !to.isEmpty) { writing = true }
    }
    var body: some View {
        Page(url, sky: sky) { Load(url) { d in list(d["lessons"].list) } }
            .ask($asking)
            .sheet(isPresented: $writing) { LessonSheet(to: to, span: nil, saved: { Store.shared.refresh(url) }) }
    }
    @ViewBuilder private func list(_ l: [J]) -> some View {
        if l.isEmpty { Blank("bookmark", to.isEmpty ? "" : g("اكتب فائدة", "اكتبي فائدة"), "plus") { writing = true } } else { ForEach(l.map { Item($0) }) { x in LessonCard(x.j, listen: false, remove: { drop(x) }) } }
    }
    private func drop(_ x: Item) { asking = Asking("حذف «\(x.j["title"].s)»؟", g("تُحذف من دفاترهم.", "تُحذف من دفاترهنّ."), g("احذفها", "احذفيها")) { w.run("حُذفت.", then: { Store.shared.refresh(url) }) { try await Api.post("/supervisor/lessons/\(x.id)/remove") } } }
}
struct AnnounceScreen: View {
    private let url = "/announcements"
    @State private var to = ""
    @State private var h = ""
    @State private var t = ""
    @State private var b = ""
    @State private var w = Work()
    private var admin: Bool { Store.shared.me?.admin == true }
    private var audience: String { to.isEmpty ? (admin ? "all" : "mine") : to }
    private var pairs: [(String, String)] { (Store.shared.kept(Store.shared.home)?["halaqat"].list ?? []).filter { !$0["student"].no }.map { ($0["id"].s, $0["student"]["name"].s) } }
    private var who: [(String, String)] { admin ? [("all", "الجميع"), ("students", "الطلاب"), ("supervisors", "المشايخ"), ("halaqa", "طالبٌ وشيخه")] : [("mine", g("طلابي كلّهم", "طالباتي كلّهنّ")), ("halaqa", g("طالبٌ وحده", "طالبةٌ وحدها"))] }
    private var ready: [(String, String)] { admin ? [("بدء التسجيل", "فُتح باب الانضمام. من عرف راغبًا فليدلّه."), ("تذكيرٌ بالموعد", "نرجو الدخول قبل الموعد بخمس دقائق.")] : [("استعدّ للقاء", "راجع وِردك قبل موعدك بارك الله فيك."), ("أحسنت", "سُررت بقراءتك. ثبّت ما أخذت قبل لقائنا القادم.")] }
    var body: some View {
        Page(url, sky: Low()) {
            form
            VStack(alignment: .leading, spacing: 4) { Heading("ما أُرسل"); Load(url) { d in sent(d["announcements"].list) } }
        }
    }
    private var form: some View {
        VStack(alignment: .leading, spacing: 14) {
            Tiles(who, 2, on: { $0 == audience }, pick: { to = $0 })
            if audience == "halaqa" { Pick("الطالب", pairs, h) { h = $0 } }
            Field("العنوان", $t, max: 120)
            Field("الرسالة", $b, max: 600, lines: 4)
            Wrap { ForEach(ready, id: \.0) { x in Chip(x.0) { t = x.0; b = x.1 } } }
            Btn(g("أرسلها", "أرسليها"), .go, icon: "send", on: t.trimmingCharacters(in: .whitespaces).count > 1 && (audience != "halaqa" || !h.isEmpty) && !w.busy, act: send)
        }
    }
    @ViewBuilder private func sent(_ l: [J]) -> some View {
        if l.isEmpty { Words("لم تُرسل شيئًا بعد", 15, .regular).padding(.top, 6) } else {
            Rows(l) { a in Line(a["title"].s, "\(a["body"].s)\n\(whenText(a["at"].i))") { if a["sent"].yes { VStack(spacing: 0) { Words(ar(a["seen"].i) + "/" + ar(a["sent"].i), 15, .semibold, lines: 1); Words("قرؤوها", 13, .regular, lines: 1) }.fixedSize() } } }
        }
    }
    private func send() {
        let body: [String: Any?] = ["audience": audience, "title": t, "body": b, "halaqa": audience == "halaqa" ? h : nil]
        w.run("", then: { t = ""; b = ""; Store.shared.refresh(url) }) { let r = try await Api.post("/announcements", body); await Store.shared.tell("وصلت \(ar(r["sent"].i)).") }
    }
}
