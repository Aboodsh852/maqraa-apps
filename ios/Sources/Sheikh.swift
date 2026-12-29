import SwiftUI

let SHEIKH_TOOLS: [(String, String, String)] = [("/app/hours", "clock", "أوقاتي وإجازاتي"), ("/app/questions", "talk", "الأسئلة"), ("/app/log", "table", "سجلّ اللقاءات"), ("/app/lessons", "bookmark", "الفوائد"), ("/app/announce", "horn", "رسالةٌ لهم"), ("/app/isnad", "star", "الختمات والإجازات"), ("/app/mushaf", "mushaf", "المصحف")]
private struct Col<C: View>: View { @ViewBuilder var content: () -> C; var body: some View { VStack(alignment: .leading, spacing: 15) { content() } } }
@MainActor private var iAmF: Bool { Store.shared.me?.f == true }
@MainActor private func homeAgain() { Store.shared.refresh(Store.shared.home) }

// ───── The sheikh's day ─────
struct SheikhToday: View {
    private let waiting = "/supervisor/waiting", plans = "/supervisor/plans", asks = "/supervisor/questions"
    var body: some View {
        Page(Store.shared.home, waiting, plans, asks) { Load(Store.shared.home) { d in SheikhDay(d: d) } }
            .task { await Store.shared.load(plans); await Store.shared.load(asks) }
            .task { while !Task.isCancelled { await Store.shared.load(waiting); try? await Task.sleep(for: .seconds(20)) } }
    }
}
private struct SheikhDay: View {
    let d: J
    @State private var open: Meet?
    @State private var off = false
    private var now: Int { Store.shared.tick }
    private var start: Int { midnight(now) }
    private var pairs: [J] { d["halaqat"].list }
    private var today: [Meet] { agenda(pairs, start, start + DAY, now, d["met"].list, d["excuses"].list) }
    private var later: [Meet] { agenda(pairs, start + DAY, start + 15 * DAY, now, [], d["excuses"].list).filter { $0.state == "next" } }
    private var here: Set<String> { Set((Store.shared.data["/supervisor/waiting"]?["next"].list ?? []).filter { $0["here"].yes }.map { $0["halaqa"].s }) }
    var body: some View {
        Col { if pairs.isEmpty { empty; BellAsk() } else { full } }
            .sheet(item: $open) { MeetSheet(x: $0, saved: homeAgain) }
            .sheet(isPresented: $off) { DayOffSheet(rest: today.filter { $0.state == "next" || $0.state == "late" }) }
    }
    private var empty: some View {
        Card {
            Nothing("people", g("لم يُسنَد إليك طالبٌ بعد", "لم تُسنَد إليك طالبةٌ بعد"), "يظهر هنا بموعده حين تضعه الإدارة معك.")
            if d["hours"].i == 0 { Btn(g("حدّد أوقاتك", "حدّدي أوقاتك"), icon: "clock") { Store.shared.go("/app/hours") } }
        }
    }
    @ViewBuilder private var full: some View {
        if let x = upNext(today) ?? later.first { NextMeeting(x: x, now: now, waits: here.contains(x.h["id"].s)) { open = x } }
        banner
        line
        if d["hours"].i == 0 { Card(pad: 14) { Line("حدّد أوقاتك", "فيحجز طلابك البديل بأنفسهم", "clock", act: { Store.shared.go("/app/hours") }) } }
        BellAsk()
        MoreLine()
    }
    /// What waits for his decision, the answers already chosen.
    private var banner: some View {
        let l: [Decision] = sheikhDecisions(d, Store.shared.data["/supervisor/plans"], Store.shared.data["/supervisor/questions"], now)
        let kinds: [(String, String)] = [("pl", "أوراد"), ("qu", "أسئلة"), ("sw", "مواعيد"), ("ra", "تقدير"), ("mi", "غياب")]
        var names: [String] = []
        for k in kinds where l.contains(where: { $0.key.hasPrefix(k.0) }) { names.append(k.1) }
        return DeckBanner(l.count, names.joined(separator: "، ") + ". تنتهي في دقيقة")
    }
    private func sub(_ x: Meet) -> String {
        if here.contains(x.h["id"].s) { return "ينتظر عند الباب" }
        if x.state == "sorry" && !x.reason.isEmpty { return x.reason }
        return x.h["portion"].span.map(spanText) ?? "بلا وِرد"
    }
    private var line: some View {
        let l = today, none = l.isEmpty, n = now
        let left: Int = l.filter { $0.open }.count
        var about: String = "انتهت كلّها، تقبّل الله منك"
        if none { about = "وهذه أقربها" } else if left > 0 { about = "بقي " + meetingsText(left) }
        let many = l.filter { $0.state == "next" || $0.state == "late" }.count > 1
        return Card {
            Head(none ? "لا لقاءات اليوم" : "يومك", about, "day")
            Agenda(none ? Array(later.prefix(4)) : l, sub: { sub($0) }, name: { none ? $0.who + "، " + day($0.at, n) : $0.who }, f: iAmF, pick: { open = $0 })
            if many { LinkBtn("تعذّر عليّ بقيّة اليوم", "bell-off") { off = true } }
        }
    }
}
/// The next one to come: the two of them on their rugs, and between them his name and what he will read.
private struct NextMeeting: View {
    let x: Meet, now: Int, waits: Bool
    let details: () -> Void
    private var live: Bool { x.state == "live" }
    private var top: String {
        if live { return "لقاؤك الجاري" }
        if x.state == "late" { return "حان لقاؤه" }
        let left: Int = (x.at - now + MIN / 2) / MIN
        return left < 60 ? "بعد " + minutes(max(1, left)) : "التالي"
    }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 34, style: .continuous)
        VStack(spacing: 0) {
            Seats(f: iAmF, .rest) { midst }.padding(.horizontal, 6)
            VStack(spacing: 9) { words }.padding(.horizontal, 20)
        }
        .padding(.bottom, 18).frame(maxWidth: .infinity).foregroundStyle(Purple)
        .background { shape.fill(HeroFill) }.overlay { shape.strokeBorder(Hair, lineWidth: 1).allowsHitTesting(false) }.soft(34, a: 0.2)
    }
    @ViewBuilder private var midst: some View {
        Txt(top, .tiny, Green, center: true)
        Txt(callName(x.who), .headlineM, center: true, lines: 1).minimumScaleFactor(0.6)
        if let s = x.h["portion"].span { Txt(spanText(s), .tiny, center: true, lines: 2) }
    }
    @ViewBuilder private var words: some View {
        if waits { Pill("عند الباب الآن، ينتظرك", Leafy, .white, icon: "live") }
        Txt(whenText(x.at, now) + "، " + minutes(x.h["duration"].i), .title, center: true)
        Btn(live ? "عُد إلى اللقاء" : g("ابدأ اللقاء", "ابدئي اللقاء"), .go, icon: "live") { Store.shared.go("/app/live/" + x.h["id"].s) }
        LinkBtn("خطّته وتفاصيله", "list", Purple, act: details)
    }
}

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

private struct DayOffSheet: View {
    let rest: [Meet]
    @State private var why = ""
    @State private var w = Work()
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        SheetBox("تعتذر عن بقيّة اليوم؟", "يصل الخبر كلَّ من بقي، ولهم أن يحجزوا بديلًا") {
            Txt(rest.map { $0.who }.joined(separator: "، "), .small)
            Field("كلمةٌ لهم (إن شئت)", $why)
            Btn("أخبرهم واعتذر", on: !w.busy, act: send)
        }
    }
    private func send() {
        let body: [String: Any?] = ["from": min(rest.first?.at ?? nowMs(), nowMs()) - MIN, "to": midnight(nowMs()) + DAY, "note": why]
        w.run("اعتُذر عن بقيّة اليوم، ووصلهم الخبر.", then: { dismiss(); homeAgain() }) { try await Api.post("/supervisor/leaves", body) }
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
        Field("كلمةٌ له (إن شئت)", $note)
        Btn(to.map { "انقله إلى \(whenText($0, now))" } ?? "اختر وقتًا", .go, on: to != nil && !w.busy, act: doMove)
    }
    private func doMove() { let b = base, body: [String: Any?] = ["at": x.at, "to": to, "note": note]; run("نُقل اللقاء، ووصله الخبر.") { try await Api.post("\(b)/change", body) } }
    @ViewBuilder private var ready: some View {
        if x.open {
            if let s = h["portion"].span { Line(spanText(s), h["review"].span.map { "ومراجعة: \(spanText($0))" } ?? "", "mushaf", true) }
            Wrap {
                Pill(RATING[h["rating"].i].map { "آخر تقدير: \($0)" } ?? "أوّل لقاءٍ له")
                Pill(h["practised"].yes ? "تدرّب \(ar(h["practised"].i)) من سبعة أيام" : "لم يتدرّب هذا الأسبوع")
                if h["openMarks"].yes { Pill(count(h["openMarks"].i, "كلمةٌ لم تثبت بعد", "كلمتان لم تثبتا بعد", "كلمات لم تثبت بعد", "كلمةً لم تثبت بعد")) }
            }
            plan
            Btn(x.state == "live" ? "عُد إلى اللقاء" : g("ابدأ اللقاء", "ابدئي اللقاء"), .go, icon: "live") { leave("/app/live/\(h["id"].s)") }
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
        if outside { Btn("جرى خارج المقرأة؟ اكتبه", .soft, icon: "edit") { held = true } }
        if x.state == "next" || x.state == "late" {
            HStack(spacing: 9) { Btn("انقله", .soft, icon: "calendar", small: true) { moving = true }; Btn("ألغِه", .soft, icon: "close", small: true, on: !w.busy, act: cancel) }
        }
    }
    private var first: Int { x.was ?? x.at }
    @ViewBuilder private var more: some View {
        if (x.was != nil || x.state == "off") && first > now - HOUR { Btn("أعده إلى موعده", .soft, icon: "refresh", small: true, on: !w.busy, act: undo) }
        if !h["student"].no { LinkBtn("ملفّه", "people") { leave("/app/students/\(h["student"]["id"].s)") } }
    }
    private func undo() { let b = base, at = first; run("عاد اللقاء إلى موعده.") { try await Api.post("\(b)/change/undo", ["at": at]) } }
    private func cancel() {
        let b = base, at = x.at, extra = x.extra
        asking = Asking("إلغاء هذا اللقاء وحده؟", "يصله الخبر، وله أن يحجز بدلًا منه.", "ألغِه") { run("أُلغي اللقاء، ووصله الخبر.") { try await Api.post(extra ? "\(b)/change/undo" : "\(b)/change", ["at": at]) } }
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

// ───── The calendar: a day at a time, four weeks ahead ─────
struct WeekView: View {
    let pairs: [J], hours: [J], leaves: [J]
    let lesson: Int
    let met: [J], sorry: [J]
    let sub: (Meet) -> String
    var f = false
    let pick: (Meet) -> Void
    var free: ((Int) -> Void)?
    @State private var week = 0
    @State private var at = 0
    var body: some View {
        let now = Store.shared.tick, start = midnight(now) + week * 7 * DAY
        let all = agenda(pairs, start, start + 7 * DAY, now, met, sorry)
        Col {
            DayStrip(week: $week, at: $at, has: { x in all.contains { $0.at >= x && $0.at < x + DAY && $0.state != "off" } })
            card(start + at * DAY, all, now)
        }
    }
    private func card(_ d: Int, _ all: [Meet], _ now: Int) -> some View {
        let list = all.filter { $0.at >= d && $0.at < d + DAY }
        let rest = leaves.contains { d + DAY / 2 >= $0["from"].i && d + DAY / 2 < $0["to"].i }
        let open = free == nil ? [] : freeOn(d, hours, all, lesson, now, leaves)
        return Card {
            if rest { Warn("يومُ إجازة، لا لقاءات فيه.", "calendar") }
            if list.isEmpty { Nothing("calendar", "لا لقاءات يوم \(DAYS[weekDay(d, AMMAN)])") } else { Agenda(list, sub: sub, f: f, pick: pick) }
            if !open.isEmpty { Txt("أوقاتٌ خالية", .small); Tiles(open.map { ($0, clock($0)) }, 3, on: { _ in false }, pick: { free?($0) }) }
        }
    }
}
private struct FreeTime: Identifiable { let id: Int }
struct SheikhCalendar: View {
    @State private var open: Meet?
    @State private var extra: FreeTime?
    private let hoursUrl = "/supervisor/hours"
    private func saved() { Store.shared.refresh(Store.shared.home, hoursUrl) }
    var body: some View {
        Page(Store.shared.home, hoursUrl) {
            if Zone.abroad { Warn("الأوقات بتوقيت عمّان.", "clock") }
            Load(Store.shared.home) { d in Load(hoursUrl) { h in week(d, h) } }
            Btn("أوقاتي وإجازاتي", .soft, icon: "clock") { Store.shared.go("/app/hours") }
        }
        .sheet(item: $open) { MeetSheet(x: $0, saved: saved) }
        .sheet(item: $extra) { ExtraSheet(pairs: Store.shared.data[Store.shared.home]?["halaqat"].list ?? [], at: $0.id, saved: saved) }
    }
    private func week(_ d: J, _ h: J) -> some View {
        WeekView(pairs: d["halaqat"].list, hours: h["hours"].list, leaves: h["leaves"].list, lesson: h["lesson"].i, met: d["met"].list, sorry: d["excuses"].list, sub: { $0.h["portion"].span.map(spanText) ?? "بلا وِرد" }, f: iAmF, pick: { open = $0 }, free: { extra = FreeTime(id: $0) })
    }
}

// ───── The students ─────
struct StudentsScreen: View {
    @State private var find = ""
    var body: some View { Page(Store.shared.home) { Load(Store.shared.home) { d in list(d["halaqat"].list.filter { !$0["student"].no }.sorted { $0["student"]["name"].s < $1["student"]["name"].s }) } } }
    private func list(_ all: [J]) -> some View {
        let k = Quran.plain(find.trimmingCharacters(in: .whitespaces)), l = k.isEmpty ? all : all.filter { Quran.plain($0["student"]["name"].s).contains(k) }
        return Col {
            if all.count > 8 { Field("ابحث بالاسم", $find) }
            if l.isEmpty && !k.isEmpty { Card { Nothing("people", "لا أحد بهذا الاسم") } }
            else if l.isEmpty { Card { Nothing("people", g("لا طلاب بعد", "لا طالبات بعد"), "يظهرون هنا حين تضعهم الإدارة معك.") } }
            ForEach(l.map { Item($0) }) { StudentRow(h: $0.j) }
        }
    }
}
private struct StudentRow: View {
    let h: J
    private var about: String {
        let next: String = h["next"].yes ? whenText(h["next"].i) : "بلا موعد", wird: String = h["portion"].span.map(spanText) ?? "بلا وِرد", p = h["practised"].i
        return next + "\n" + wird + (p > 0 ? "، تدرّب \(ar(p)) من ٧" : "")
    }
    var body: some View {
        let n = h["student"]["name"].s, id = h["student"]["id"].s
        Card(pad: 12) { Line(n, about, ava: n, f: iAmF, act: { Store.shared.go("/app/students/\(id)") }) { Rate(h["rating"].i) } }
    }
}
struct StudentScreen: View {
    let id: String
    @State private var which = ""
    private var url: String { "/supervisor/students/\(id)" }
    var body: some View { Page(url) { Load(url) { d in content(d) } } }
    private func content(_ d: J) -> some View {
        let places = d["places"].list, p = places.first { $0["halaqa"].s == which } ?? places.first ?? J(nil), hid = p["halaqa"].s
        return Col {
            HStack(spacing: 13) { Ava(d["name"].s, d["gender"].s == "f", 62); VStack(alignment: .leading) { Txt(d["name"].s, .headline); Txt(kind(p["kind"].s).label) }; Spacer() }
            if places.count > 1 { Side { ForEach(places.map { Item($0, "halaqa") }) { x in Chip(kind(x.j["kind"].s).label, x.id == hid) { which = x.id } } } }
            StudentPlace(id: id, d: d, p: p).id(hid)
            StudentFacts(id: id, d: d, p: p)
        }
    }
}
private enum StudentSheet: String, Identifiable { case wird, goal, times, extra, task; var id: String { rawValue } }
private struct StudentPlace: View {
    let id: String, d: J, p: J
    @State private var sheet: StudentSheet?
    @State private var memo: String
    @State private var w = Work()
    init(id: String, d: J, p: J) { self.id = id; self.d = d; self.p = p; _memo = State(initialValue: p["memo"].s) }
    private var hid: String { p["halaqa"].s }
    private var lesson: Bool { p["kind"].s == "tafsir" }
    private func saved() { Store.shared.refresh("/supervisor/students/\(id)", Store.shared.home) }
    var body: some View { Col { wird; times; between; note }.sheet(item: $sheet) { which($0) } }
    @ViewBuilder private func which(_ s: StudentSheet) -> some View {
        switch s {
        case .wird: WirdSheet(title: lesson ? "الدرس القادم" : "الوِرد القادم", sub: d["name"].s, span: p["portion"].span, review: p["review"].span, withReview: kind(p["kind"].s).review, label: "احفظ الوِرد", done: saveWird)
        case .goal: GoalSheet(halaqa: hid, goal: p["goal"].orNil, week: p["times"].list.count, saved: saved)
        case .times: StudentTimesSheet(halaqa: hid, name: d["name"].s, p: p, saved: saved)
        case .extra: ExtraSheet(pairs: [J(["id": hid, "student": ["name": d["name"].s]] as [String: Any])], saved: saved)
        case .task: TaskSheet(halaqa: hid, saved: saved)
        }
    }
    private func saveWird(_ v: Span, _ r: Span?) { let i = id, body: [String: Any?] = ["halaqa": hid, "from": v.from, "to": v.to, "review": r]; w.run("حُفظ الوِرد.", then: saved) { try await Api.post("/supervisor/students/\(i)/portion", body) } }
    private var wird: some View {
        Hero {
            Txt(lesson ? "الدرس القادم" : "الوِرد القادم", .small)
            Txt(p["portion"].span.map(spanText) ?? "لم يُحدَّد بعد", .headline)
            if let r = p["review"].span { Txt("ومراجعة: \(spanText(r))") }
            HStack(spacing: 9) { Btn(p["portion"].no ? "حدّده" : "غيّره", .light, icon: "edit", small: true) { sheet = .wird }; Btn(p["goal"].no ? "ضع هدفًا" : "الهدف", .light, icon: "flag", small: true) { sheet = .goal } }
            if let x = p["goal"].orNil { GoalView(x) }
        }
    }
    private var times: some View {
        Card {
            Head("المواعيد", "\(timesText(p["times"].times))، \(minutes(p["duration"].i))", "calendar")
            if p["next"].yes { Txt("القادم \(whenText(p["next"].i))", .medium) }
            HStack(spacing: 9) { Btn("غيّر المواعيد", .soft, icon: "edit", small: true) { sheet = .times }; Btn("لقاءٌ زائد", .soft, icon: "plus", small: true) { sheet = .extra } }
        }
    }
    private var between: some View {
        let did = d["week"].list.filter { $0["on"].yes }.count
        let about = did > 0 ? "عمل في \(count(did, "يومٍ واحد", "يومين", "أيّام", "يومًا")) من آخر سبعة" : "لا علامة في آخر سبعة أيّام"
        return Card {
            Head("بين اللقاءين", about, "check", true)
            WeekDots(d["week"].list)
            Rows(p["tasks"].list) { t in Line(t["title"].s, taskState(t)) { LinkBtn("أنهِها", on: !w.busy) { endTask(t["id"].s) } } }
            Btn("مهمّةٌ جديدة", .soft, icon: "plus", small: true) { sheet = .task }
        }
    }
    private func endTask(_ i: String) { w.run("انتهت المهمّة.", then: saved) { try await Api.post("/supervisor/tasks/\(i)/end") } }
    private func taskState(_ t: J) -> String { if t["daily"].yes { return "كلّ يوم، علّمها \(ar(t["n"].i))" }; return t["n"].yes ? "أتمّها" : "لم تتمّ بعد" }
    private var note: some View {
        Card {
            Head("ملاحظتي لنفسي", "لا يراها غيرك، وتظهر لك في اللقاء", "lock")
            Field("مثل: يسرع في أواخر الآيات", $memo, max: 2000, lines: 3)
            if memo != p["memo"].s { Btn("احفظها", small: true, on: !w.busy, act: saveMemo) }
        }
    }
    private func saveMemo() { let t = memo, h = hid; w.run("حُفظت.", then: saved) { try await Api.post("/supervisor/halaqat/\(h)/memo", ["memo": t]) } }
}
private struct StudentFacts: View {
    let id: String, d: J, p: J
    var body: some View {
        Col {
            Tools([("/app/students/\(id)/mushaf", "map", "مصحفه"), ("/app/students/\(id)/month", "table", "تقرير الشهر")])
            if p["kind"].s != "tafsir" { WholeCard(halaqa: p["halaqa"].s, name: d["name"].s).id(p["halaqa"].s) }
            quizzes
            skills
            Came(d["meetings"].list)
            ForEach(d["turns"].list.map { Item($0) }) { TurnCard($0.j) }
            Btn("شارك تقريره", .line, icon: "send") { share(report) }
        }
    }
    @ViewBuilder private var quizzes: some View {
        let l = Array(d["quizzes"].list.enumerated())
        if !l.isEmpty {
            Card {
                Head("اختبارات حفظه", "\(ar(d["words"]["fixed"].i)) من أخطائه ثبت صوابها، وبقي \(ar(d["words"]["open"].i))", "spark")
                Side { ForEach(l, id: \.offset) { x in quiz(x.element) } }
            }
        }
    }
    private func quiz(_ z: J) -> some View {
        VStack { Txt("\(ar(z["good"].i))/\(ar(z["total"].i))", .title); Txt(day(z["at"].i), .tiny) }
            .padding(.horizontal, 14).padding(.vertical, 9).background(z["good"].i == z["total"].i ? Wash : Tint, in: RoundedRectangle(cornerRadius: 16))
    }
    @ViewBuilder private var skills: some View {
        let l = d["kinds"].list, top = max(1, l.map { $0["n"].i }.max() ?? 1)
        if !d["skills"].list.isEmpty { Card { Head("مهاراته", "من تقييمك، والأضعف أوّلًا", "star", true); Skills(d["skills"].list) } }
        if !l.isEmpty {
            Card {
                Head("أكثر ما يتكرّر", "من ملاحظاتك على تلاوته", "ear")
                ForEach(l.map { Item($0, "kind") }) { k in Txt("\(markLabel(k.id))، \(ar(k.j["n"].i))", .small); Meter(Double(k.j["n"].i) / Double(top), green: false) }
            }
        }
    }
    private var report: String {
        let m = d["meetings"].list
        var t = "\(d["name"].s) في مقرأة الارتقاء\nحضر \(ar(m.filter { $0["present"].yes }.count)) من آخر \(ar(m.count)) لقاءات."
        if let s = p["portion"].span { t += "\nوِرده القادم: \(spanText(s))" }
        if let n = d["turns"].list.first?["note"].s, !n.isEmpty { t += "\nكلمة شيخه: \(n)" }
        return t
    }
}
/// The next portion, and what is reviewed with it.
private struct WirdSheet: View {
    let title, sub: String
    let withReview: Bool
    let label: String
    let done: (Span, Span?) -> Void
    @State private var v: Span
    @State private var r: Span?
    @Environment(\.dismiss) private var dismiss
    init(title: String, sub: String, span: Span?, review: Span?, withReview: Bool, label: String, done: @escaping (Span, Span?) -> Void) {
        self.title = title; self.sub = sub; self.withReview = withReview; self.label = label; self.done = done
        _v = State(initialValue: span ?? Span(1, 1, 1, 7)); _r = State(initialValue: review)
    }
    var body: some View {
        SheetBox(title, sub) {
            SpanPick(v, set: { v = $0 })
            if withReview {
                Check("ومعه مراجعة", on: r != nil, set: { r = $0 ? Span(1, 1, 1, 7) : nil })
                if let x = r { SpanPick(x, set: { r = $0 }) }
            }
            Btn(label, .go, icon: "check") { done(v, withReview ? r : nil); dismiss() }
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
        VStack(spacing: 0) { if !list.isEmpty { Card { Head("أتمّ عندك", "المس ما أتمّه لتكتب له شهادة", "star", true); Wrap { ForEach(list) { chip($0) } } } } }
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
    private let why = ["new": "لم يبدأ بعد: اختر أوّل وِردٍ له", "unread": "وِرده القادم جاهز", "again": "قدّرتَ له «يعيد»، فيعيد وِرده", "forward": "قرأ وِرده، وهذا ما يليه بقدره", "sealed": "بلغ آخر المصحف: اختر له بداية"]
    private func next(_ s: J) -> Span? { changed[s["halaqa"].s]?.next ?? s["next"].span }
    private func rev(_ s: J) -> Span? { if let c = changed[s["halaqa"].s] { return c.review }; return s["review"].span ?? s["nowReview"].span }
    private func news(_ s: J) -> Bool { guard let n = next(s) else { return false }; return !(s["why"].s == "unread" && n == s["now"].span && rev(s) == s["nowReview"].span) }
    var body: some View {
        Page(url) { Load(url) { d in content(d["students"].list) } }.sheet(item: $edit) { editor($0) }
    }
    private func editor(_ x: Item) -> some View {
        let k = kind(x.j["kind"].s)
        return WirdSheet(title: "وِرد \(x.j["name"].s)", sub: k.label, span: next(x.j) ?? x.j["now"].span, review: rev(x.j), withReview: k.review, label: "هذا وِرده") { v, r in changed[x.id] = Choice(next: v, review: r); off.remove(x.id) }
    }
    private func content(_ l: [J]) -> some View {
        let ready = l.filter { news($0) && !off.contains($0["halaqa"].s) }, sorted = l.filter { news($0) } + l.filter { !news($0) }
        return Col {
            if l.isEmpty { Card { Nothing("people", g("لا طلاب معك بعد", "لا طالبات معك بعد")) } }
            else if ready.isEmpty { Txt("كلّها في مكانها.", .small) }
            else { Btn("اعتمد \(count(ready.count, "وِردًا واحدًا", "وِردين", "أوراد", "وِردًا"))", .go, icon: "check", on: !w.busy) { save(ready) } }
            if !l.isEmpty { alone(l) }
            ForEach(sorted.map { Item($0, "halaqa") }) { card($0, !alike(l)) }
        }
    }
    /// One switch for all, until he wishes to choose for each.
    private func alike(_ l: [J]) -> Bool { let n = l.filter { $0["auto"].yes }.count; return !each && (n == 0 || n == l.count) }
    private func alone(_ l: [J]) -> some View {
        Card(pad: 14) {
            Switch("توضع الأوراد وحدها", "بعد كلّ لقاء، بقدر كلّ طالب. ولك أن تغيّرها", on: !l.contains { !$0["auto"].yes }, enabled: !w.busy, set: { all(l, $0) })
            if alike(l) && l.count > 1 { LinkBtn("اختر لكلّ طالبٍ وحده") { each = true } }
        }
    }
    private func all(_ l: [J], _ on: Bool) {
        let ids: [String] = l.filter { $0["auto"].yes != on }.map { $0["halaqa"].s }
        w.run("حُفظ.", then: { Store.shared.refresh(url) }) { for id in ids { try await Api.post("/supervisor/halaqat/\(id)/auto", ["on": on]) } }
    }
    private func card(_ x: Item, _ apart: Bool) -> some View {
        let s = x.j, name = s["name"].s, k = kind(s["kind"].s), id = x.id, own = s["auto"].yes
        let about = k.label + (s["last"].no ? "" : "، آخر لقاءٍ \(day(s["last"]["at"].i))")
        return Card {
            Line(name, about, ava: name, f: iAmF, act: { Store.shared.go("/app/students/\(s["id"].s)") }) { Rate(s["last"]["rating"].i) }
            Button { edit = x } label: { portion(s, k) }.buttonStyle(.plain)
            if news(s) || apart { HStack { if news(s) { Check("اعتمده", on: !off.contains(id), set: { take(id, $0) }) } else { Spacer() }; if apart { Chip("تلقائيّ", own, icon: "swap") { if !w.busy { auto(id, !own) } } } } }
        }
    }
    private func take(_ id: String, _ on: Bool) { if on { off.remove(id) } else { off.insert(id) } }
    private func auto(_ id: String, _ on: Bool) { w.run("", then: { Store.shared.refresh(url) }) { try await Api.post("/supervisor/halaqat/\(id)/auto", ["on": on]) } }
    private func portion(_ s: J, _ k: Kind) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Txt(changed[s["halaqa"].s] != nil ? "اخترتَه بنفسك" : why[s["why"].s] ?? "", .caption)
                Txt(next(s).map(spanText) ?? "اختر الوِرد", .title)
                if k.review, let r = rev(s) { Txt("ومراجعة: \(spanText(r))") }
            }
            Spacer()
            Icon("edit", 20)
        }.padding(14).background(Tint, in: RoundedRectangle(cornerRadius: 18))
    }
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
        Page(url) {
            Warn("اكتبها بتوقيت عمّان. منها تُقترح مواعيد الطلاب، ومنها يحجزون البديل.", "clock")
            Load(url) { d in content(d).onAppear { fill(d) } }
        }
        .ask($asking)
        .sheet(isPresented: $leaving) { LeaveSheet(saved: again) }
    }
    private func content(_ d: J) -> some View {
        Col {
            windows
            settings
            if bad { Warn("وقتان متداخلان في يومٍ واحد، أو نهايةٌ قبل بدايتها.") }
            Btn("احفظ أوقاتي", .go, icon: "check", on: !bad && !w.busy && list != nil, act: save)
            leaves(d)
        }
    }
    private func fill(_ d: J) { if list != nil { return }; list = d["hours"].list.map { Win(d: $0["d"].i, a: $0["a"].i, b: $0["b"].i) }; len = d["lesson"].i; selfbook = d["selfbook"].yes }
    private var windows: some View {
        Card {
            if let f = model { LinkBtn("اجعل الأيّام كلّها مثل \(DAYS[f])", "copy") { copy(f) }; Sep() }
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
        HStack { Txt(DAYS[i] + (mine.isEmpty ? "، لا أستقبل" : ""), .medium); Spacer(); LinkBtn(mine.isEmpty ? "أضف وقتًا" : "وقتٌ آخر", "plus") { add(i, mine.last) } }
        ForEach(mine) { window($0) }
    }
    private func window(_ x: Win) -> some View {
        HStack(spacing: 9) {
            TimeField(x.a) { change(x.id, a: $0) }
            Txt("إلى")
            TimeField(x.b) { change(x.id, b: $0 == 0 ? 1440 : $0) }
            Spacer()
            Round("close", "احذف هذا الوقت", fill: Tint, size: 38) { list?.removeAll { $0.id == x.id } }
        }
    }
    private func add(_ d: Int, _ last: Win?) {
        let f = list?.first, a: Int = last.map { min(1320, $0.b + 60) } ?? f?.a ?? 1020, b: Int = last != nil ? a + 60 : f?.b ?? a + 180
        list?.append(Win(d: d, a: a, b: min(1440, b)))
    }
    private func change(_ id: UUID, a: Int? = nil, b: Int? = nil) { guard var l = list, let i = l.firstIndex(where: { $0.id == id }) else { return }; if let a { l[i].a = a }; if let b { l[i].b = b }; list = l }
    private var settings: some View {
        Card {
            Txt("طول اللقاء المعتاد", .medium)
            Seg(LENGTHS.map { ($0, "\(ar($0)) د") }, len) { len = $0 }
            Switch("يحجز الطالب بنفسه", "ينقل لقاءه إلى وقتٍ خالٍ عندك، أو يحجز بدلًا ممّا سقط، ويصلك الخبر.", on: selfbook, set: { selfbook = $0 })
        }
    }
    private func save() {
        let h: [[String: Any?]] = (list ?? []).map { ["d": $0.d, "a": $0.a, "b": $0.b] }, body: [String: Any?] = ["hours": h, "lesson": len, "selfbook": selfbook]
        w.run("حُفظت أوقاتك.", then: again) { try await Api.post("/supervisor/hours", body) }
    }
    private func leaves(_ d: J) -> some View {
        Card {
            Head("إجازاتي", "تسقط لقاءاتها، ويُخبر أصحابها ويعوّضون", "calendar", true)
            Rows(d["leaves"].list) { x in Line(dates(x), x["note"].s) { if x["shared"].yes { Pill("للمقرأة كلّها") } else { LinkBtn("ألغِها") { drop(x["id"].s) } } } }
            Btn("سجّل إجازة", .soft, icon: "plus", small: true) { leaving = true }
        }
    }
    private func dates(_ x: J) -> String { day(x["from"].i) + (x["to"].i - x["from"].i > DAY ? " إلى \(day(x["to"].i - 1))" : "") }
    private func drop(_ id: String) { asking = Asking("إلغاء هذه الإجازة؟", "تعود لقاءاتها إلى مواعيدها ويُخبر أصحابها.", "ألغِها") { w.run("عادت لقاءاتك إلى مواعيدها.", then: again) { try await Api.post("/supervisor/leaves/\(id)/remove") } } }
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
    var body: some View {
        Page(url) { Btn("سندك", .soft, icon: "edit") { sanad = true }; Load(url) { d in list(d) } }
            .sheet(isPresented: $sanad) { SanadSheet(text: Store.shared.data[url]?["sanad"].s ?? "") { Store.shared.refresh(url) } }
            .sheet(item: $give) { x in GiveSheet(s: x.j, noSanad: Store.shared.data[url]?["sanad"].yes != true) }
    }
    private func list(_ d: J) -> some View {
        Col {
            if d["students"].list.isEmpty { Card { Nothing("star", "لا أحد يعرض عليك ختمته بعد") } }
            ForEach(d["students"].list.map { Item($0) }) { x in IsnadCard(s: x.j, done: d["given"].list.first { $0["studentId"].s == x.id }) { give = x } }
        }
    }
}
private struct IsnadCard: View {
    let s: J, done: J?
    let give: () -> Void
    private var p: Int { s["ayat"].i >= 6236 ? 100 : min(99, Int(s["share"].f * 100)) }
    private var place: String { if p == 100 { return "أتمّ الختمة" }; guard let l = s["last"].orNil else { return "لم يبدأ ختمته بعد" }; return "وقف عند \(SURAHS[l["s"].i - 1]) \(ar(l["a"].i))" }
    private var pace: String {
        let now = s["pace"].yes ? "\(count(s["pace"].i, "آيةٌ", "آيتان", "آيات", "آية")) في الأسبوع" : "لا عرض في الأسابيع الستّة الأخيرة"
        return now + (s["eta"].yes ? "، ويتمّ بهذا القدر في \(monthYear(Int(s["eta"].f)))" : "")
    }
    var body: some View {
        let n = s["name"].s
        Card {
            Line(n, place, ava: n, f: iAmF, act: { Store.shared.go("/app/students/\(s["id"].s)") }) { Txt("\(ar(p))٪", .title, Green) }
            Meter(Double(p) / 100)
            if let done { Btn("إجازته، \(day(done["at"].i))", .soft, icon: "star", small: true) { Store.shared.go("/app/ijazah/\(done["id"].s)") } }
            else if p == 100 { Btn(g("اكتب إجازته", "اكتبي إجازتها"), .go, icon: "star", small: true, act: give) }
            else { Txt(pace, .caption) }
        }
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
    var body: some View { Page(url) { Load(url) { d in list(d["questions"].list) } }.sheet(item: $open) { AnswerSheet(x: $0.j) } }
    private func list(_ l: [J]) -> some View { Col { if l.isEmpty { Card { Nothing("talk", "لا أسئلة", "ما يسأله طلابك بين اللقاءات يصلك هنا.") } }; ForEach(l.map { Item($0) }) { card($0) } } }
    private func card(_ q: Item) -> some View {
        let x = q.j, n = x["student"].s, done = x["answer"].yes
        let place = x["s"].yes ? "، \(SURAHS[x["s"].i - 1]) \(ar(x["a"].i))" : ""
        return Card {
            Line(n, "\(day(x["at"].i))، \(x["halaqa"].s)\(place)", ava: n, f: iAmF)
            Txt(x["body"].s, .medium)
            if done { Note(x["answer"].s) }
            Btn(done ? "عدّل الجواب" : g("أجبه", "أجيبيها"), done ? .soft : .main, small: true) { open = q }
        }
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
    private struct DayOf: Identifiable { let id: String; var list: [J] }
    private let url = "/supervisor/log"
    @State private var rest: [J] = []
    @State private var more: Bool?
    @State private var w = Work()
    var body: some View { Page(url) { Load(url) { d in content(d) } } }
    private func grouped(_ l: [J]) -> [DayOf] {
        var out: [DayOf] = []
        for x in l { let k = day(x["at"].i); if out.last?.id == k { out[out.count - 1].list.append(x) } else { out.append(DayOf(id: k, list: [x])) } }
        return out
    }
    private func content(_ d: J) -> some View {
        let l = d["log"].list + rest, s = d["sum"], days = grouped(l), last = l.last?["at"].i ?? 0
        return Col {
            if l.isEmpty { Card { Nothing("table", "لا لقاءات بعد", "يُكتب هنا كلّ لقاءٍ بعد ختمه.") } } else {
                Sum([(ar(s["meetings"].i), "لقاءً هذا الشهر"), (ar(Double(s["spent"].i / 360_000) / 10), "ساعة"), ("\(ar(pct(s["came"].i, s["meetings"].i)))٪", "الحضور")])
            }
            ForEach(days) { x in Card { Txt(x.id, .title); Rows(x.list) { LogRow(m: $0) } } }
            if more ?? d["more"].yes { Btn("ما قبلها", .soft, on: !w.busy) { older(last) } }
        }
    }
    private func older(_ at: Int) { w.run { let r = try await Api.get("/supervisor/log?before=\(at)"); await add(r) } }
    @MainActor private func add(_ r: J) { rest += r["log"].list; more = r["more"].yes }
}
private struct LogRow: View {
    let m: J
    var body: some View {
        let n = m["student"]["name"].s, id = m["student"]["id"].s
        VStack(alignment: .leading, spacing: 7) {
            Line(n, "\(clock(m["at"].i))، \(ar(m["minutes"].i)) د، \(kind(m["kind"].s).label)", ava: n, f: iAmF, act: { Store.shared.go("/app/students/\(id)") }) { if !m["present"].yes { Pill(m["excuse"].no ? "غاب" : "اعتذر") } }
            ForEach(m["turns"].list.map { Item($0) }) { turn($0.j) }
        }.padding(.bottom, 10)
    }
    @ViewBuilder private func turn(_ t: J) -> some View {
        HStack { Txt(t["span"].span.map(spanText) ?? "", .small); Spacer(); Rate(t["rating"].i) }
        Details(t["detail"])
        if t["note"].yes { Note(t["note"].s) }
    }
}
struct LessonsScreen: View {
    private let url = "/supervisor/lessons"
    @State private var writing = false
    @State private var asking: Asking?
    @State private var w = Work()
    private var to: [(String, String)] { (Store.shared.data[Store.shared.home]?["halaqat"].list ?? []).filter { !$0["student"].no }.map { ($0["id"].s, $0["student"]["name"].s) } }
    var body: some View {
        Page(url) { Btn("اكتب فائدة", icon: "plus", on: !to.isEmpty) { writing = true }; Load(url) { d in list(d["lessons"].list) } }
            .ask($asking)
            .sheet(isPresented: $writing) { LessonSheet(to: to, span: nil, saved: { Store.shared.refresh(url) }) }
    }
    private func list(_ l: [J]) -> some View { Col { if l.isEmpty { Card { Nothing("bookmark", "لا فوائد بعد", "اكتب فائدةً مرّةً، واختر من تصله من طلابك.") } }; ForEach(l.map { Item($0) }) { x in LessonCard(x.j, listen: false, remove: { drop(x) }) } } }
    private func drop(_ x: Item) { asking = Asking("حذف «\(x.j["title"].s)»؟", "تُحذف من دفاترهم.", "احذفها") { w.run("حُذفت.", then: { Store.shared.refresh(url) }) { try await Api.post("/supervisor/lessons/\(x.id)/remove") } } }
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
    private var pairs: [(String, String)] { (Store.shared.data[Store.shared.home]?["halaqat"].list ?? []).filter { !$0["student"].no }.map { ($0["id"].s, $0["student"]["name"].s) } }
    private var who: [(String, String)] { admin ? [("all", "الجميع"), ("students", "الطلاب"), ("supervisors", "المشايخ"), ("halaqa", "طالبٌ وشيخه")] : [("mine", g("طلابي كلّهم", "طالباتي كلّهنّ")), ("halaqa", g("طالبٌ وحده", "طالبةٌ وحدها"))] }
    private var ready: [(String, String)] { admin ? [("بدء التسجيل", "فُتح باب الانضمام. من عرف راغبًا فليدلّه."), ("تذكيرٌ بالموعد", "نرجو الدخول قبل الموعد بخمس دقائق.")] : [("استعدّ للقاء", "راجع وِردك قبل موعدك بارك الله فيك."), ("أحسنت", "سُررت بقراءتك. ثبّت ما أخذت قبل لقائنا القادم.")] }
    var body: some View { Page(url) { form; Card { Head("ما أُرسل", "", "horn"); Load(url) { d in sent(d["announcements"].list) } } } }
    private var form: some View {
        Card {
            Tiles(who, 2, on: { $0 == audience }, pick: { to = $0 })
            if audience == "halaqa" { Pick("الطالب", pairs, h) { h = $0 } }
            Field("العنوان", $t, max: 120)
            Field("الرسالة", $b, max: 600, lines: 4)
            Wrap { ForEach(ready, id: \.0) { x in Chip(x.0) { t = x.0; b = x.1 } } }
            Btn("أرسلها", .go, icon: "send", on: t.trimmingCharacters(in: .whitespaces).count > 1 && (audience != "halaqa" || !h.isEmpty) && !w.busy, act: send)
        }
    }
    @ViewBuilder private func sent(_ l: [J]) -> some View {
        if l.isEmpty { Nothing("horn", "لم تُرسل شيئًا بعد") } else {
            Rows(l) { a in Line(a["title"].s, "\(a["body"].s)\n\(whenText(a["at"].i))") { if a["sent"].yes { Txt("\(ar(a["seen"].i))/\(ar(a["sent"].i))\nقرؤوها", .tiny, center: true) } } }
        }
    }
    private func send() {
        let body: [String: Any?] = ["audience": audience, "title": t, "body": b, "halaqa": audience == "halaqa" ? h : nil]
        w.run("", then: { t = ""; b = ""; Store.shared.refresh(url) }) { let r = try await Api.post("/announcements", body); await Store.shared.tell("وصلت \(ar(r["sent"].i)).") }
    }
}
