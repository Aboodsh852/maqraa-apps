import EventKitUI
import SwiftUI

@MainActor private var homeUrl: String { "/student/home" }
@MainActor private func reloadHome() { Store.shared.refresh("/student/home") }
@MainActor private func pairs() -> [J] { Store.shared.data[homeUrl]?["halaqat"].list ?? Store.shared.kept(homeUrl)?["halaqat"].list ?? [] }
/// The portion he is memorising: a tafsir lesson is prepared, not recited.
@MainActor private func wirdNow() -> Span? { pairs().filter { $0["kind"].s != "tafsir" }.compactMap { $0["portion"].span }.first }
private func one(_ s: Int, _ a: Int) -> Span { Span(s, a, s, a) }

// ───── Today ─────
/// The shell asks for this page again every forty seconds.
struct StudentToday: View { var body: some View { Page("/student/home", "/student/progress") { Load("/student/home") { TodayBody(d: $0) } } } }
private struct TodayBody: View {
    let d: J
    @State private var chosen = ""; @State private var read = false; @State private var book: Booking?; @State private var held: Item?; @State private var w = Work()
    private func rank(_ h: J) -> Int { h["liveAt"].yes ? 0 : h["next"].yes ? h["next"].i : Int.max }
    private var l: [J] { d["halaqat"].list.sorted { rank($0) < rank($1) } }
    private var h: J? { l.first { $0["id"].s == chosen } ?? l.first }
    private var progress: J? { Store.shared.kept("/student/progress") }
    private var due: Int { progress?["hifz"]["queue"].list.count ?? 0 }
    private var words: Int { d["words"].i }
    var body: some View {
        VStack(spacing: 15) { if let h { full(h) } else { empty } }
            .task { await Store.shared.load("/student/progress") }
            .sheet(isPresented: $read) { if let h, let s = h["portion"].span { ReadSheet(s: s) { tick("wird:\(h["id"].s)", true) } } }
            .sheet(item: $book) { BookSheet(h: $0.h, at: $0.at) }
            .sheet(item: $held) { HeldWord(m: $0.j) }
    }
    @ViewBuilder private var empty: some View {
        Hero { Seats(f: Store.shared.me?.f ?? false, .rest, host: false) { Txt("قريبًا", .title) }; Txt("نختار لك شيخًا وموعدًا يناسب ما كتبته في طلبك", .headline); Txt("يصلك الخبر هنا حين يتمّ. وحتى ذلك، ابدأ من الآن:") }
        Tools([("/app/mushaf", "mushaf", "اقرأ في المصحف"), ("/app/practice", "phones", "مدرّب الحفظ"), ("/app/review", "swap", "محفوظك السابق"), ("/app/quiz", "spark", "اختبر نفسك")]); BellAsk()
    }
    @ViewBuilder private func full(_ h: J) -> some View {
        if l.count > 1 { Side { ForEach(l.map { Item($0) }) { x in Chip(kind(x.j["kind"].s).label, x.id == h["id"].s, icon: kind(x.j["kind"].s).icon) { chosen = x.id } } } }
        NextCard(h: h, move: { book = Booking(h: h, at: h["next"].i) }, owed: { book = Booking(h: h, at: nil) }, back: { unexcuse(h) })
        DayPath(d: d, p: progress)
        WirdCard(h: h) { read = true }
        facts; KhatmaCard(); todo; further(h)
    }
    @ViewBuilder private func further(_ h: J) -> some View {
        if !h["goal"].no { Card { GoalView(h["goal"]) } }
        BellAsk(); marks; last
        Tools(tools) { $0 == "/app/train" ? due + words : 0 }
        Came(d["meetings"].list, "حضورك")
    }
    /// The days without a break, what he has by heart, and how often he came.
    private var facts: some View {
        let run = d["run"].i, came: [J] = d["meetings"].list, was = came.filter { $0["present"].yes }.count
        let days = (3...10).contains(run) ? "أيّام متواصلة" : "يوم متواصل", pages = progress?["hifz"]["pages"].i ?? 0, share = ar(pct(was, max(1, came.count))) + "٪"
        let a = Fact(ar(max(0, run)), days, "flame", true, act: { Store.shared.go("/app/path") })
        let b = Fact(ar(pages), "صفحة تحفظها", "mushaf", act: { Store.shared.go("/app/turns") })
        let c = Fact(share, "حضورك", "check", true, act: { Store.shared.go("/app/month") })
        return Facts([a, b, c])
    }
    private var tools: [(String, String, String)] {
        let all: [(String, String, String)] = [("/app/path", "path", "مسيرتي"), ("/app/khatma", "mushaf", "ختمة التلاوة"), ("/app/train", "phones", "تدريب اليوم"), ("/app/quiz", "spark", "اختبر نفسك"), ("/app/notebook", "bookmark", "دفتري وأسئلتي"), ("/app/month", "table", "تقرير الشهر")]
        return Ear.shared.able ? [("/app/recite", "mic", "المُسمِّع")] + all : all
    }
    private func unexcuse(_ h: J) { w.run("سُحب اعتذارك، وننتظرك.", then: reloadHome) { try await Api.post("/student/halaqat/\(h["id"].s)/excuse", ["at": h["next"].i, "undo": true]) } }
    private func tick(_ k: String, _ on: Bool) { w.run(then: reloadHome) { try await Api.post("/student/ticks", ["key": k, "on": on]) } }
    private struct Todo: Identifiable { let id, title: String; let on: Bool }
    private var todos: [Todo] {
        var out: [Todo] = []
        for x in l { if let s = x["portion"].span { out.append(Todo(id: "wird:\(x["id"].s)", title: (x["kind"].s == "tafsir" ? "اقرأ آيات الدرس: " : "اقرأ وِردك: ") + spanText(s), on: x["read"].yes)) }
            for k in x["tasks"].list { out.append(Todo(id: "task:\(k["id"].s)", title: k["title"].s + (k["daily"].yes ? "، كلّ يوم" : ""), on: k["done"].yes)) } }
        return out
    }
    @ViewBuilder private var todo: some View {
        let t = todos, n = t.filter { $0.on }.count
        if !t.isEmpty { Card { Head(n == t.count ? "أتممت ما طلبه شيخك" : "ما طلبه شيخك", "علّم ما أتممته، ويراه", "list", true) { Txt("\(ar(n))/\(ar(t.count))", .title) }
            ForEach(t) { x in Check(x.title, on: x.on, set: { tick(x.id, $0) }) }; WeekDots(d["week"].list) } }
    }
    @ViewBuilder private var marks: some View {
        if !d["marks"].list.isEmpty { Card { Head("كلماتٌ تراجعها", "تُطوى الكلمة إذا قرأتها صحيحةً في ثلاثة أيام", "ear", true); Side { ForEach(d["marks"].list.map { Item($0) }) { m in Button { held = m } label: { MarkBox(m: m.j, size: 33) }.buttonStyle(.plain) } } } }
    }
    @ViewBuilder private var last: some View {
        let x = d["last"]; if x["note"].yes || x["rating"].yes { Card { Head(g("كلمة شيخك", "كلمة معلّمتك"), day(x["at"].i), "talk") { Rate(x["rating"].i) }; if x["note"].yes { Note(x["note"].s) } } }
    }
}
private struct Booking: Identifiable { let h: J; let at: Int?; var id: String { h["id"].s + "\(at ?? 0)" } }
private struct ReadSheet: View {
    let s: Span, done: () -> Void; @Environment(\.dismiss) private var dismiss
    var body: some View { SheetBox(spanText(s)) { Listen(s, "wird"); Passage(s, 30); Btn("قرأتُه", .go, icon: "check") { done(); dismiss() } } }
}
private struct HeldWord: View {
    let m: J; @Environment(\.dismiss) private var dismiss
    var body: some View {
        SheetBox(markLabel(m["kind"].s), "من ملاحظات \(g("شيخك", "معلّمتك")) على تلاوتك") { WordAt(m["s"].i, m["a"].i, m["w"].i, 58).frame(maxWidth: .infinity); Note(markAbout(m["kind"].s)); Listen(one(m["s"].i, m["a"].i), "word", "اسمع آيتها بصوتٍ متقن"); Btn("تدرّب على كلماتك", .go, icon: "ear") { dismiss(); Store.shared.go("/app/words") } }
    }
}
private struct WirdCard: View {
    let h: J, read: () -> Void; @State private var words: [Word] = []
    var body: some View {
        Hero { if let s = h["portion"].span { filled(s).task(id: s) { words = Array(((try? await Quran.words(Span(s.from, s.from))) ?? []).prefix(14)) } } else { Txt("وِردك يضعه لك \(g("شيخك", "معلّمتك")) في أوّل لقاء", .title); Btn("افتح المصحف", icon: "mushaf") { Store.shared.go("/app/mushaf") } } }
    }
    private func filled(_ s: Span) -> some View {
        VStack(alignment: .leading, spacing: 13) { Pill(h["kind"].s == "tafsir" ? "درسك القادم" : "وِردك", Wash, Green); Txt(spanText(s), .headline); if let r = h["review"].span { Txt("ومراجعتك: \(spanText(r))", .small) }
            if words.isEmpty { Color.clear.frame(height: 60) } else { Glyphs(words, 33) }
            HStack(spacing: 9) { Btn(g("اقرأه", "اقرئيه"), icon: "mushaf", act: read); second(s) }; links(s) }
    }
    private func inMushaf(_ s: Span) { Store.shared.page = pageOf(s.from); Store.shared.go("/app/mushaf") }
    /// What he sees on the card is what he recites, though he has more than one portion.
    private func recite(_ s: Span) { if s != wirdNow() { Store.shared.span = s }; Store.shared.go("/app/recite") }
    @ViewBuilder private func second(_ s: Span) -> some View {
        if Ear.shared.able && h["kind"].s != "tafsir" { Btn("سمّعه", .light, icon: "mic") { recite(s) } } else { Btn("في المصحف", .light, icon: "page") { inMushaf(s) } }
    }
    private func links(_ s: Span) -> some View {
        Side { Listen(s, "wird"); if h["kind"].s != "tafsir" { Chip("تدرّب على حفظه", icon: "phones") { Store.shared.go("/app/practice") } }; TwinLink(s, chip: true); Chip("في المصحف", icon: "page") { inMushaf(s) } }
    }
}
/// The meeting to come: the two of them on their rugs, the voice waiting between them, and the time in its midst.
private struct NextCard: View {
    let h: J, move: () -> Void, owed: () -> Void, back: () -> Void
    private var now: Int { Store.shared.tick }
    private var at: Int { h["next"].i }
    private var live: Bool { h["liveAt"].yes }
    private var sorry: Bool { h["excused"].list.contains { $0.i == at } }
    private var near: Bool { at > 0 && at - now < 45 * MIN }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 34, style: .continuous)
        VStack(spacing: 0) {
            Seats(f: Store.shared.me?.f ?? false, .rest) { midst }.padding(.horizontal, 6)
            VStack(spacing: 9) { words; changes; actions }.padding(.horizontal, 20)
        }
        .padding(.bottom, 18).frame(maxWidth: .infinity).foregroundStyle(Purple)
        .background { shape.fill(HeroFill) }.overlay { shape.strokeBorder(Hair, lineWidth: 1).allowsHitTesting(false) }.soft(34, a: 0.2)
    }
    @ViewBuilder private var midst: some View {
        if live { Pill("الآن", Leafy, .white, icon: "live"); Txt(g("شيخك ينتظرك", "معلّمتك تنتظرك"), .medium, center: true) }
        else if at == 0 { Txt("يُحدَّد موعدك قريبًا", .medium, center: true) }
        else { Txt("بعد", .small); number(left.0); if !left.1.isEmpty { Txt(left.1, .small) } }
    }
    private func number(_ t: String) -> some View { Text(t).font(.custom("IBMPlexSansArabic-Bold", size: 40, relativeTo: .largeTitle)).foregroundStyle(Green).lineLimit(1).minimumScaleFactor(0.6) }
    /// How long until it: a number, and what it counts.
    private var left: (String, String) {
        let m = max(0, (at - now + MIN / 2) / MIN)
        if m < 60 { return spell(m, "دقيقة", "دقيقتين", "دقائق") }
        if m < 1440 { return spell((m + 30) / 60, "ساعة", "ساعتين", "ساعات") }
        return spell(max(1, (midnight(at) - midnight(now)) / DAY), "يوم", "يومين", "أيّام")
    }
    /// One and two are said, not written.
    private func spell(_ n: Int, _ one: String, _ two: String, _ few: String) -> (String, String) {
        if n == 0 { return ("لحظات", "") }; if n == 1 { return (one, "") }; if n == 2 { return (two, "") }
        return (ar(n), (3...10).contains(n) ? few : one)
    }
    private var title: String { live ? "لقاؤك مفتوح" : at > 0 ? whenText(at, now) : "نختار لك وقتًا" }
    private var whom: String { let m = minutes(h["duration"].i); return h["supervisor"].yes ? "مع " + h["supervisor"].s + "، " + m : m }
    private var words: some View { VStack(spacing: 2) { Txt(title, .headline, center: true); Txt(whom, center: true) } }
    private func tail(_ j: J) -> String { j["note"].yes ? ". " + j["note"].s : "" }
    @ViewBuilder private var changes: some View {
        if !h["moved"].no { Txt("نُقل عن " + whenText(h["moved"]["at"].i, now) + tail(h["moved"]), .caption, center: true) }
        ForEach(h["off"].list.map { Item($0, "at") }) { x in Txt("أُلغي لقاء " + whenText(x.j["at"].i, now) + tail(x.j), .caption, center: true) }
        if !h["leave"].no { Txt(leaveText(h["leave"], now), .caption, center: true) }
    }
    @ViewBuilder private var actions: some View {
        if live || (near && !sorry) { Btn(live ? g("ادخل اللقاء", "ادخلي اللقاء") : g("ادخل وانتظر شيخك", "ادخلي وانتظري معلّمتك"), .go, icon: "live") { Store.shared.go("/app/live/\(h["id"].s)") } }
        if h["owed"].i > 0 { Btn(count(h["owed"].i, "لك لقاءٌ تعوّضه، احجزه", "لك لقاءان تعوّضهما، احجز", "لك لقاءات تعوّضها، احجز", "لك لقاءً تعوّضه، احجز"), .soft, icon: "calendar", small: true, act: owed) }
        if at > 0 && !live { if sorry { HStack(spacing: 8) { Txt("اعتذرتَ عن هذا اللقاء", .small); LinkBtn("سأحضر", act: back) } } else { LinkBtn(g("انقله أو اعتذر", "انقليه أو اعتذري"), "swap", Purple, act: move) } }
    }
}
@MainActor private func leaveText(_ l: J, _ now: Int) -> String { "\(l["all"].yes ? "المقرأة في إجازة" : g("شيخك في إجازة", "معلّمتك في إجازة")) من \(day(l["from"].i, now)) إلى \(day(l["to"].i - 1, now))\(l["note"].yes ? ". \(l["note"].s)" : "")" }

/// Moving a meeting, making one up, or being excused: three touches, no waiting for an answer.
private struct BookSheet: View {
    let h: J, at: Int?
    @State private var sorry: Bool; @State private var to: Int?; @State private var why = ""; @State private var w = Work(); @Environment(\.dismiss) private var dismiss
    init(h: J, at: Int?) { self.h = h; self.at = at; _sorry = State(initialValue: at != nil && at! - nowMs() < 2 * HOUR) }
    private var base: String { "/student/halaqat/\(h["id"].s)" }
    private var tight: Bool { at.map { $0 - Store.shared.tick < 2 * HOUR } ?? false }
    var body: some View {
        SheetBox(at.map { whenText($0) } ?? "احجز لقاءً بديلًا", "\(h["name"].s)، مع \(h["supervisor"].s)") {
            if at != nil { Seg([(false, g("انقله", "انقليه")), (true, g("اعتذر عنه", "اعتذري عنه"))], sorry) { sorry = $0 } }
            if sorry { excuse } else if tight { Warn("بقي على موعده أقلّ من ساعتين، فلا يُنقل. اعتذر عنه، ثم احجز بديلًا.") } else { Load(base + "/free") { move($0) } }
        }
    }
    @ViewBuilder private var excuse: some View {
        Tiles(["سفر", "مرض", "عملٌ أو دراسة", "ظرفٌ عائليّ"].map { ($0, $0) }, 2, on: { $0 == why }, pick: { why = why == $0 ? "" : $0 }); Field("أو اكتبه (إن شئت)", $why)
        Btn("أرسل الاعتذار", icon: "send", on: !w.busy) { w.run("وصل اعتذارك شيخك. ولك أن تحجز بديلًا.", then: close) { try await Api.post(base + "/excuse", ["at": at, "reason": why]) } }
    }
    private func close() { reloadHome(); dismiss() }
    private var label: String { to.map { "\(at != nil ? "انقله إلى" : "احجز") \(whenText($0))" } ?? "اختر وقتًا" }
    @ViewBuilder private func move(_ d: J) -> some View {
        if d["selfbook"].yes { VStack(alignment: .leading, spacing: 13) { DatesPick(d["soon"].list.map { $0.i }, to) { to = $0 }; Btn(label, .go, on: to != nil && !w.busy, act: save) } } else { Warn("الحجز عند \(g("شيخك", "معلّمتك")) باليد. راسله من «دفتري»، أو اطلب تغيير موعدك.") }
    }
    private func save() { w.run(at != nil ? "نُقل لقاؤك، ووصل الخبر." : "حُجز لقاؤك، ووصل الخبر.", then: close) { do { try await Api.post(base + "/book", ["at": to, "instead": at]) } catch { Store.shared.refresh(base + "/free"); throw error } } }
}

// ───── Times ─────
struct TimesScreen: View { var body: some View { Page("/student/home") { Load("/student/home") { TimesBody(d: $0) } } } }
private struct TimesBody: View {
    let d: J
    @State private var book: Booking?; @State private var swap: Item?; @State private var trip = false; @State private var want = false; @State private var whole = false; @State private var event: Item?; @State private var w = Work()
    private var all: [J] { d["halaqat"].list }
    private var now: Int { Store.shared.tick }
    private var list: [Meet] {
        let sorry = all.flatMap { h in h["excused"].list.map { J(["halaqa": h["id"].s, "at": $0.i] as [String: Any]) } }
        return agenda(all, now - 30 * MIN, now + 28 * DAY, now, [], sorry).filter { $0.state != "missed" && $0.state != "done" }
    }
    var body: some View {
        VStack(spacing: 14) { if all.isEmpty { Card { Nothing("calendar", "ننتظر أن تُحدَّد مواعيدك", "تظهر هنا حين تضعك الإدارة مع شيخك.") } } else { if Zone.abroad { Warn("الأوقات هنا بتوقيت بلدك.", "clock") }; trips; owed; coming(list); ForEach(all.map { Item($0) }) { weekly($0) }; more } }
            .sheet(item: $book) { BookSheet(h: $0.h, at: $0.at) }.sheet(item: $swap) { SwapSheet(h: $0.j) }.sheet(isPresented: $trip) { TripSheet(pairs: all) }
            .sheet(isPresented: $want) { WantSheet(have: have) }.sheet(item: $event) { EventSheet(h: $0.j).ignoresSafeArea() }
    }
    private var have: [String] { (all + d["wants"].list).map { $0["kind"].s } }
    private var trips: some View { ForEach(d["trips"].list.map { Item($0) }) { t in Card { Head("\(t.j["reason"].s)، حتى \(day(t.j["to"].i - 1, now))", "اعتذرنا عنك في لقاءات هذه المدّة", "calendar") { Btn(t.j["from"].i > now ? "ألغِه" : "عدتُ", .soft, wide: false, small: true, on: !w.busy) { home(t.id) } } } } }
    private func home(_ id: String) { w.run(then: reloadHome) { let r = try await Api.post("/student/trips/\(id)/remove"); let n = r["lost"].i; Store.shared.tell(n > 0 ? "عادت مواعيدك، إلا \(count(n, "لقاءً حُجز وقته", "لقاءين حُجز وقتهما", "لقاءات حُجز وقتها", "لقاءً حُجز وقتها")) لغيرك." : "عادت مواعيدك كما كانت، أهلًا بعودتك.") } }
    private var owed: some View { ForEach(all.filter { $0["owed"].i > 0 }.map { Item($0) }) { h in Deep { Txt(count(h.j["owed"].i, "لك لقاءٌ تعوّضه", "لك لقاءان تعوّضهما", "لك لقاءات تعوّضها", "لك لقاءً تعوّضه"), .title); Btn("احجز وقتًا خاليًا عند \(h.j["supervisor"].s)", .light, icon: "calendar", small: true) { book = Booking(h: h.j, at: nil) } } } }
    private func coming(_ l: [Meet]) -> some View {
        Card { Head("القادم", "المس لقاءً لتنقله أو تعتذر عنه", "calendar"); if l.isEmpty { Nothing("calendar", "لا مواعيد قريبة") }
            ForEach(whole ? l : Array(l.prefix(8))) { x in row(x); Sep() }
            if !whole && l.count > 8 { Btn("\(ar(l.count - 8)) بعدها، إلى أربعة أسابيع", .soft, small: true) { whole = true } } }
    }
    private func sub(_ x: Meet) -> String {
        var t = all.count > 1 ? "\(kind(x.h["kind"].s).label)، " : ""
        if x.state == "off" { t += "أُلغي" + (x.reason.isEmpty ? "" : ": \(x.reason)") } else if x.state == "sorry" { t += "اعتذرتَ عنه" } else if let was = x.was { t += "منقولٌ عن \(whenText(was, now))" } else if x.extra { t += "لقاءٌ زائد" } else { let u = until(x.at, now); t += u.isEmpty ? minutes(x.h["duration"].i) : u }
        return t
    }
    private func row(_ x: Meet) -> some View {
        HStack(spacing: 12) { VStack(spacing: 0) { Txt(short(DAYS[weekDay(x.at)]), .tiny, lines: 1); Txt(dateNo(x.at), .title) }.frame(width: 56).padding(.vertical, 6).background(x.open ? Tint2 : Tint, in: .rect(cornerRadius: 15)); VStack(alignment: .leading) { Txt(clock(x.at), .medium); Txt(sub(x), .caption) }; Spacer(minLength: 4); action(x) }
    }
    @ViewBuilder private func action(_ x: Meet) -> some View {
        if x.state == "live" || x.state == "late" || (x.state == "next" && x.at - now < 30 * MIN) { Btn(g("ادخل", "ادخلي"), .go, wide: false, small: true) { Store.shared.go("/app/live/\(x.h["id"].s)") } } else if x.state == "next" { Btn(g("غيّره", "غيّريه"), .soft, wide: false, small: true) { book = Booking(h: x.h, at: x.at) } } else if x.state == "sorry" { LinkBtn("سأحضر", on: !w.busy) { undo(x) } }
    }
    private func undo(_ x: Meet) { w.run("سُحب اعتذارك، وننتظرك.", then: reloadHome) { try await Api.post("/student/halaqat/\(x.h["id"].s)/excuse", ["at": x.at, "undo": true]) } }
    private func weekly(_ x: Item) -> some View {
        let h = x.j, t = h["times"].times
        return Hero { Txt("\(kind(h["kind"].s).label)، مع \(h["supervisor"].s)", .small); Txt(timesText(toHere(t)), .headline); Txt("كلّ أسبوع، \(minutes(h["duration"].i))\(Zone.abroad ? ". وفي عمّان: \(timesText(t))" : "")"); if !h["leave"].no { Warn(leaveText(h["leave"], now), "calendar") }
            if h["swap"].no { Btn(g("اطلب موعدًا آخر", "اطلبي موعدًا آخر"), .light, icon: "swap", small: true) { swap = x } } else { Warn("طلبك ينتظر \(g("شيخك", "معلّمتك")): \(timesText(toHere(h["swap"]["times"].times)))", "clock"); LinkBtn("اسحبه", on: !w.busy) { w.run("سُحب طلبك.", then: reloadHome) { try await Api.post("/student/halaqat/\(x.id)/swap", ["undo": true]) } } }
            if !t.isEmpty { Btn(g("أضفها إلى تقويم هاتفك", "أضيفيها إلى تقويم هاتفك"), .light, icon: "save", small: true) { event = x } } }
    }
    private var more: some View {
        Card(pad: 14) { Line(g("ستغيب مدّة؟", "ستغيبين مدّة؟"), "نعتذر عنك في لقاءاتها كلّها بلمسة", "calendar", act: { trip = true })
            ForEach(d["wants"].list.map { Item($0) }) { x in Sep(); Line("طلبت \(kind(x.j["kind"].s).label)", "ننظر لك في شيخٍ وموعد", "clock") { LinkBtn("اسحبه", on: !w.busy) { w.run("سُحب طلبك.", then: reloadHome) { try await Api.post("/student/wants/\(x.id)/remove") } } } }
            if Set(have).count < 3 { Sep(); Line(g("تريد شيخًا في اختصاصٍ آخر؟", "تريدين شيخةً في اختصاصٍ آخر؟"), "التفسير أو الإسناد أو الحفظ، مع شيخك", "plus", true, act: { want = true }) } }
    }
}
private struct SwapSheet: View {
    let h: J; @State private var v: [Time] = []; @State private var note = ""; @State private var w = Work(); @Environment(\.dismiss) private var dismiss
    var body: some View {
        SheetBox(g("اطلب موعدًا آخر", "اطلبي موعدًا آخر"), "موعدك الآن: \(timesText(toHere(h["times"].times)))\(Zone.abroad ? "، بتوقيت بلدك" : "")") {
            Load("/student/halaqat/\(h["id"].s)/free") { d in VStack(alignment: .leading, spacing: 12) { TimesPick(byTime(toHere(d["weekly"].times)), v) { v = $0 } } }
            if !v.isEmpty && v.count < h["times"].times.count { Warn("موعدك الآن \(count(h["times"].times.count, "مرّةٌ", "مرّتان", "مرّات", "مرّةً")) في الأسبوع، واخترت أقلّ.") }
            Field("السبب (إن شئت)", $note); Btn("أرسل الطلب", .go, on: !v.isEmpty && !w.busy, act: send) }
    }
    private func send() { let t = toAmman(v); w.run(g("وصل طلبك شيخك.", "وصل طلبك معلّمتك."), then: { reloadHome(); dismiss() }) { try await Api.post("/student/halaqat/\(h["id"].s)/swap", ["times": t, "note": note]) } }
}
private struct TripSheet: View {
    let pairs: [J]; @State private var a = midnight(nowMs()) + DAY; @State private var b = midnight(nowMs()) + 7 * DAY; @State private var why = ""; @State private var w = Work(); @Environment(\.dismiss) private var dismiss
    private var good: Bool { b >= a && b + DAY - a <= 60 * DAY && b + DAY > nowMs() }
    private var n: Int { good ? pairs.reduce(0) { $0 + meetingsCount($1, max(nowMs(), a), b + DAY, $1["excused"].list.map { $0.i }) } : 0 }
    private var line: String { !good ? "اختر مدّةً لا تزيد على ستّين يومًا" : n > 0 ? "يُعتذر عن \(count(n, "لقاءٍ واحد", "لقاءين", "لقاءات", "لقاءً"))" : "لا لقاء لك في هذه المدّة" }
    var body: some View {
        SheetBox(g("ستغيب مدّة؟", "ستغيبين مدّة؟"), "نعتذر عنك في لقاءاتها كلّها، ويسكت تذكير المراجعة حتى تعود") { DateField("من", a) { a = $0; if b < $0 { b = $0 } }; DateField("إلى", b) { b = $0 }
            Tiles(["سفر", "مرض", "امتحانات", "ظرفٌ عائليّ"].map { ($0, $0) }, 2, on: { $0 == why }, pick: { why = why == $0 ? "" : $0 }); Txt(line, .small); Btn("سجّل الغياب", .go, on: good && !w.busy, act: save) }
    }
    private func save() { let r: String? = why.isEmpty ? nil : why; w.run("سُجّل غيابك، ووصل الخبر.", then: { reloadHome(); dismiss() }) { try await Api.post("/student/trips", ["from": a, "to": b + DAY, "reason": r]) } }
}
private struct WantSheet: View {
    let have: [String]; @State private var k = ""; @State private var note = ""; @State private var w = Work(); @Environment(\.dismiss) private var dismiss
    var body: some View {
        SheetBox(g("شيخٌ في اختصاصٍ آخر", "شيخةٌ في اختصاصٍ آخر"), "مع شيخك الحاليّ، وفي وقتٍ لا يتعارض معه") {
            ForEach(KINDS.filter { !have.contains($0.key) }, id: \.key) { x in Line(x.label, x.about, x.icon, k == x.key, act: { k = x.key }) { if k == x.key { Icon("check", 21, Green, weight: 2.6) } } }
            Field("ما يناسبك من الوقت (إن شئت)", $note); Btn("أرسل الطلب", .go, on: !k.isEmpty && !w.busy) { w.run("وصل طلبك الإدارة، ويصلك الخبر حين يُحدَّد شيخك وموعده.", then: { reloadHome(); dismiss() }) { try await Api.post("/student/wants", ["kind": k, "note": note]) } } }
    }
}
/// The phone's own «new event» page, already filled. It needs no permission: nothing is read, and he saves it himself.
private struct EventSheet: UIViewControllerRepresentable {
    let h: J; @Environment(\.dismiss) private var dismiss
    func makeCoordinator() -> Hand { Hand { dismiss() } }
    final class Hand: NSObject, EKEventEditViewDelegate { let done: () -> Void; init(_ d: @escaping () -> Void) { done = d }; func eventEditViewController(_ c: EKEventEditViewController, didCompleteWith a: EKEventEditViewAction) { done() } }
    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let c = EKEventEditViewController(), store = EKEventStore(), e = EKEvent(eventStore: store), t = h["times"].times, start = h["next"].yes ? h["next"].i : nowMs()
        // One hour on several days is one repeating event; when the hours differ, the nearest day alone.
        let days = Set(t.map { $0.m }).count == 1 ? Set(t.map { $0.d }) : [weekDay(start, AMMAN)]
        e.title = "\(h["name"].s) — مقرأة الارتقاء"; e.notes = "مع \(h["supervisor"].s)"; e.timeZone = TimeZone(identifier: "Asia/Amman"); e.url = URL(string: "https://maqraa.alerteqaa.org/app/live/\(h["id"].s)")
        e.startDate = Date(timeIntervalSince1970: Double(start) / 1000); e.endDate = e.startDate.addingTimeInterval(Double(h["duration"].i * 60)); e.addAlarm(EKAlarm(relativeOffset: -600))
        e.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, daysOfTheWeek: days.sorted().compactMap { EKWeekday(rawValue: $0 + 1).map { EKRecurrenceDayOfWeek($0) } }, daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil, end: nil))
        c.eventStore = store; c.event = e; c.editViewDelegate = context.coordinator; return c
    }
    func updateUIViewController(_ c: EKEventEditViewController, context: Context) {}
}

// ───── What was read to the sheikh ─────
struct TurnsScreen: View {
    @State private var rest: [J] = []; @State private var more: Bool?; @State private var w = Work()
    var body: some View { Page("/student/turns", "/student/progress", "/student/mushaf") { Load("/student/turns") { d in VStack(spacing: 14) { papers; content(d, d["turns"].list + rest) } } } .task { Store.shared.refresh("/student/ijazat", "/student/certs", "/student/progress", "/student/mushaf") } }
    private func kept(_ u: String) -> J { Store.shared.data[u] ?? J(nil) }
    @ViewBuilder private var papers: some View {
        ForEach(kept("/student/ijazat")["ijazat"].list.map { Item($0) }) { i in Deep { Txt("إجازتك ب\(i.j["riwayah"].s)", .title); Txt("من \(i.j["supervisor"].s)، \(day(i.j["at"].i))"); Btn("افتحها", .light, icon: "star", small: true) { Store.shared.go("/app/ijazah/\(i.id)") } } }
        let c = kept("/student/certs")["certs"].list; if !c.isEmpty { Side { ForEach(c.map { Item($0) }) { x in Chip(x.j["name"].s, icon: "star") { Store.shared.go("/app/cert/\(x.id)") } } } }
    }
    @ViewBuilder private func content(_ d: J, _ l: [J]) -> some View {
        if l.isEmpty { Card { Nothing("voice", "لم تقرأ على شيخك بعد", "تظهر هنا تلاواتك بعد أوّل لقاءٍ لك.") } } else { khatma; map; skills; ForEach(l.map { Item($0) }) { TurnCard($0.j) }
            if more ?? d["more"].yes { Btn("ما قبلها", .soft, on: !w.busy) { older(l.last?["at"].i ?? 0) } } }
    }
    private func older(_ at: Int) { w.run { let r = try await Api.get("/student/turns?before=\(at)"); rest += r["turns"].list; more = r["more"].yes } }
    @ViewBuilder private var khatma: some View {
        let k = kept("/student/progress")["ijazah"]; if k["ayat"].yes { Hero { Txt("ختمة الإجازة", .small); Txt("\(ar(k["ayat"].i)) من ٦٢٣٦ آية", .headline); Meter(k["share"].f); if !k["last"].no { Txt("وقفت عند \(SURAHS[k["last"]["s"].i - 1]) \(ar(k["last"]["a"].i))") } } }
    }
    @ViewBuilder private var map: some View { let b = kept("/student/mushaf"); if !b.no { Card { Head("خريطتك في المصحف", "المس صفحةً لتفتحها", "map", true); MapGrid(b["turns"].list, pairs().compactMap { $0["portion"].span }.first) { p in Store.shared.page = p; Store.shared.go("/app/mushaf") } } } }
    @ViewBuilder private var skills: some View { let s = kept("/student/progress")["skills"].list; if !s.isEmpty { Card { Head("مهاراتك", "من تقييم شيخك، والأولى بعنايتك أوّلًا", "star", true); Skills(s) } } }
}

// ───── Training between meetings ─────
struct TrainScreen: View {
    var body: some View { Page("/student/progress", "/student/words") { Load("/student/progress") { p in Load("/student/words") { x in content(p, x["due"].list.count + x["more"].i, p["hifz"]["queue"].list) } } } }
    private func content(_ p: J, _ words: Int, _ q: [J]) -> some View { VStack(spacing: 14) { top(words, q.count); must(words, q); extra } }
    private func top(_ words: Int, _ n: Int) -> some View {
        Deep { if words + n > 0 { Txt("أمامك اليوم", .small); Txt("نحو \(count(max(1, (words + 1) / 2 + n * 4), "دقيقةٍ واحدة", "دقيقتين", "دقائق", "دقيقة"))", .headlineM); Btn("ابدأ بـ«\(words > 0 ? "كلماتي" : "مراجعة اليوم")»", .go, icon: "play") { Store.shared.go(words > 0 ? "/app/words" : "/app/review") } } else { Txt("أتممت ما عليك اليوم", .headline); Txt("بارك الله في حفظك. وإن شئت فزد ممّا يلي.") } }
    }
    private func must(_ words: Int, _ q: [J]) -> some View {
        Card(pad: 14) { Line("كلماتي", words > 0 ? "\(count(words, "كلمةٌ تقرؤها", "كلمتان تقرؤهما", "كلمات تقرؤها", "كلمةً تقرؤها")) صحيحةً، تثبت في ثلاثة أيام" : "لا كلمات عليك اليوم", words > 0 ? "ear" : "check", words == 0, act: { Store.shared.go("/app/words") }) { if words > 0 { Pill(ar(words), Solid, .white) } }; Sep()
            Line("مراجعة اليوم", q.first?["span"].span.map(spanText) ?? "راجعت ما حان وقته، أو سجّل محفوظك السابق", q.isEmpty ? "check" : "swap", q.isEmpty, act: { Store.shared.go("/app/review") }) { if !q.isEmpty { Pill(ar(q.count), Solid, .white) } } }
    }
    private var extra: some View {
        let s = wirdNow()
        return Card(pad: 14) { Line(s != nil ? "احفظ وِردك" : "مدرّب الحفظ", (s.map { spanText($0) + "، " } ?? "") + "آيةً آية، بالتكرار والستر", "phones", true, act: { Store.shared.go("/app/practice") }); Sep(); Line("اختبر نفسك", "خمسة مواضع من محفوظك", "spark", true, act: { Store.shared.go("/app/quiz") }) }
    }
}
private func pagesOf(_ x: J) -> String { x["from"].i == x["to"].i ? "صفحة \(ar(x["from"].i))" : "الصفحات \(ar(x["from"].i))–\(ar(x["to"].i))" }
struct ReviewScreen: View {
    @State private var open: Item?; @State private var known = false
    var body: some View {
        Page("/student/progress") { Load("/student/progress") { d in VStack(spacing: 14) { if d["hifz"]["pages"].i == 0 { Card { Nothing("mushaf", "لا محفوظ بعد", "بعد أوّل تسميعٍ لك ترتّب المقرأة مراجعتك هنا. وإن كنت تحفظ من قبل فأضف محفوظك.") } } else { queue(d["hifz"]); today(d["today"].list) } } }; Btn("أضف محفوظك السابق", .soft, icon: "plus") { known = true } }
            .sheet(isPresented: $known) { KnownSheet { Store.shared.refresh("/student/progress") } }.sheet(item: $open) { ReviewSheet(x: $0.j) }
    }
    private func sub(_ x: J) -> String { pagesOf(x) + (x["weak"].yes ? "، تحتاج عناية" : x["late"].i > 1 ? "، تأخّرت \(count(x["late"].i, "يومًا", "يومين", "أيام", "يومًا"))" : "") }
    @ViewBuilder private func queue(_ h: J) -> some View {
        Txt("في حفظك \(pagesText(h["pages"].i))", .small).frame(maxWidth: .infinity, alignment: .leading)
        if h["queue"].list.isEmpty { Hero { Nothing("check", "راجعت كلّ ما عليك اليوم", h["next"].yes ? "أقرب مراجعةٍ \(day(h["next"].i))." : "") } }
        ForEach(h["queue"].list.map { Item($0, "from") }) { x in Card(pad: 14) { Line(x.j["span"].span.map(spanText) ?? "", sub(x.j), "swap", act: { open = x }) } }
    }
    @ViewBuilder private func today(_ t: [J]) -> some View { if !t.isEmpty { Card { Txt("ما راجعته اليوم", .title); Wrap { ForEach(Array(t.enumerated()), id: \.offset) { x in Pill(pagesOf(x.element) + (x.element["firm"].yes ? "" : "، تعود غدًا"), x.element["firm"].yes ? Wash : Tint) } } } } }
}
private struct ReviewSheet: View {
    let x: J; @State private var show = false; @State private var w = Work(); @Environment(\.dismiss) private var dismiss
    private var s: Span { x["span"].span ?? Span(1, 1, 1, 7) }
    var body: some View {
        SheetBox(spanText(s), pagesOf(x)) { if show { Listen(s, "rev"); Passage(s, 27) } else { Txt("سمّعها لنفسك من حفظك أوّلًا، ثم افتحها لتتحقّق.", .large); Btn("أرني الآيات", .soft, icon: "eye") { show = true } }
            HStack(spacing: 9) { Btn("ثابتة", .go, icon: "check", on: !w.busy) { done(true) }; Btn("تحتاج إعادة", .soft, on: !w.busy) { done(false) } } }
    }
    private func done(_ firm: Bool) { w.run(firm ? "ثبّتها الله. يبعد موعدها القادم." : "لا بأس، تعود إليك غدًا.", then: { Recite.shared.stop(); Store.shared.refresh("/student/progress"); dismiss() }) { try await Api.post("/student/reviews", ["from": x["from"].i, "to": x["to"].i, "firm": firm]) } }
}

/// Choosing a passage: shared by the trainer and the self-test.
private struct PassageSheet: View {
    let title, sub, go: String; @State var v: Span; let back: String?; let pick: (Span?) -> Void; @Environment(\.dismiss) private var dismiss
    var body: some View { SheetBox(title, sub) { SpanPick(v) { v = $0 }; Btn(go, .go) { pick(v); dismiss() }; if let back { Btn(back, .soft) { pick(nil); dismiss() } } } }
}
/// Verse by verse: heard again and again, then covered and said from memory, then joined to what came before it.
struct PracticeScreen: View {
    private struct Aya: Identifiable { let id: Int; let words: [Word] }
    @State private var own: Span?; @State private var picking = false; @State private var ayat: [Aya] = []; @State private var done: Set<Int> = []; @State private var at = 0; @State private var link = false; @State private var cover = 0; @State private var seen = 0; @State private var times = max(1, UserDefaults.standard.integer(forKey: "times"))
    private var x: Span? { own ?? wirdNow() }
    private func key(_ s: Span) -> String { "practice:\(s.id)" }
    var body: some View {
        Page("/student/home") { HStack { Txt(x.map(spanText) ?? "اختر ما تحفظه", .title); Spacer(); Btn("مقطعٌ آخر", .soft, icon: "edit", wide: false, small: true) { picking = true } }
            if x == nil { Card { Nothing("mushaf", "اختر ما تحفظه", "من زرّ «مقطعٌ آخر»، أو انتظر وِردك من شيخك.") } } else if ayat.isEmpty { Wait() } else { board } }
            .onAppear { if let s = Store.shared.span { own = s; Store.shared.span = nil } }
            .task { if Store.shared.data[homeUrl] == nil { await Store.shared.load(homeUrl) } }.task(id: x) { await load() }
            .sheet(isPresented: $picking) { PassageSheet(title: "ماذا تحفظ؟", sub: "", go: "ابدأ بها", v: x ?? Span(78, 1, 78, 10), back: own != nil && wirdNow() != nil ? "عُد إلى وِردي" : nil) { own = $0 } }
    }
    private func load() async {
        ayat = []; guard let s = x, let w = try? await Quran.words(s) else { return }
        var out: [Aya] = []; for q in w { let c = q.s * 1000 + q.a; if out.last?.id == c { out[out.count - 1] = Aya(id: c, words: out[out.count - 1].words + [q]) } else { out.append(Aya(id: c, words: [q])) } }
        done = Set(UserDefaults.standard.array(forKey: key(s)) as? [Int] ?? []); let d = done; at = out.firstIndex { !d.contains($0.id) } ?? 0; link = false; cover = 0; seen = 0; ayat = out
    }
    private var i: Int { min(max(at, 0), ayat.count - 1) }
    private var shown: [Aya] { link ? Array(ayat[max(0, i - 2)...i]) : [ayat[i]] }
    private var list: [Word] { shown.flatMap { $0.words } }
    private var hidden: Set<Int> {
        if cover == 0 { return [] }; var out = Set<Int>(), n = 0
        for a in shown { for (k, q) in a.words.enumerated() { if !q.end && n >= seen && !(cover == 1 && k == 0) { out.insert(n) }; n += 1 } }; return out
    }
    private func move(_ n: Int) { Recite.shared.stop(); at = n; link = false; cover = 0; seen = 0 }
    private func reveal() { if cover == 0 { cover = 2; seen = 0 } else if let n = hidden.min() { seen = n + 1; if hidden.isEmpty { seen = list.count } }; UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    @ViewBuilder private var board: some View { dots; text; hear; Btn(link ? "ربطتُها، التالية" : i > 0 ? "حفظتُها، ثم أربطها" : "حفظتُها، التالية", .go, icon: "check", act: keep) }
    private var dots: some View { Side { ForEach(Array(ayat.enumerated()), id: \.element.id) { p in dot(p.offset, p.element) } } }
    private func dot(_ n: Int, _ a: Aya) -> some View { let on = n == i, fill: Color = on ? Solid : done.contains(a.id) ? Wash : Paper; return Button { buzz(); move(n) } label: { Txt(ar(a.id % 1000), .small, on ? .white : Purple).frame(width: 42, height: 42).background(fill, in: Circle()) }.buttonStyle(.plain) }
    private var tip: String { cover == 0 ? "اسمعها وردّدها، ثم استرها وقلها" : hidden.isEmpty ? "أقلتها كلّها من حفظك؟" : "قلها من حفظك، والمس لتكشف كلمةً كلمة" }
    private var text: some View {
        let c = ayat[i].id
        return Hero { Txt(link ? "اربطها بما قبلها" : "\(SURAHS[c / 1000 - 1])، الآية \(ar(c % 1000))", .medium); Glyphs(list, 33, hidden: hidden).contentShape(.rect).onTapGesture(perform: reveal); Seg([(0, "ظاهرة"), (1, "أوّلها فقط"), (2, "مستورة")], cover) { cover = $0; seen = 0 }; Txt(tip, .caption); TwinLink(one(c / 1000, c % 1000)) }
    }
    private var hear: some View {
        let c = ayat[i].id, r = Recite.shared, on = r.key == "practice"
        return Card { Seg([1, 3, 5, 10].map { ($0, "\(ar($0))×") }, times) { times = $0; UserDefaults.standard.set($0, forKey: "times"); r.stop() }; Btn(on ? "المرّة \(ar(r.at + 1)) من \(ar(times))" : "اسمعها مكرّرة", .soft, icon: on ? "pause" : "sound") { r.play(one(c / 1000, c % 1000), "practice", times: times) } }
    }
    private func keep() {
        done.insert(ayat[i].id); if let s = x { UserDefaults.standard.set(Array(done), forKey: key(s)) }
        if !link && i > 0 { Recite.shared.stop(); link = true; cover = 2; seen = 0; return }
        if let n = ayat.indices.first(where: { $0 > i && !done.contains(ayat[$0].id) }) { move(n); return }
        link = false; cover = 0; if ayat.allSatisfy({ done.contains($0.id) }) { Store.shared.tell("أتممت وِردك حفظًا، ثبّته الله.") }
    }
}

private struct CleanDays: View { let n: Int; var size: CGFloat = 11; var body: some View { HStack(spacing: 5) { ForEach(0..<3, id: \.self) { Circle().fill($0 < n ? Green : Tint2).frame(width: size, height: size) } } } }
/// Every slip comes back until it is read right on three separate days.
struct WordsScreen: View {
    @State private var round: [J]?; @State private var at = 0; @State private var good = 0; @State private var show = false; @State private var words: [Word] = []; @State private var w = Work()
    private var m: J? { guard let r = round, at < r.count else { return nil }; return r[at] }
    var body: some View {
        Page("/student/words") { Load("/student/words") { d in VStack(spacing: 14) { if let m { board(m) } else { end(d) } }.onAppear { if round == nil { round = d["due"].list } } } }
            .task(id: m?["id"].s ?? "") { words = []; if let m { words = (try? await Quran.words(one(m["s"].i, m["a"].i))) ?? [] } }
    }
    /// Of a long verse, what surrounds the word is enough.
    private func part(_ m: J) -> [Word] { guard words.count > 26, let i = words.firstIndex(where: { $0.w == m["w"].i }) else { return words }; return Array(words[max(0, i - 12)..<min(words.count, i + 12)]) }
    @ViewBuilder private func board(_ m: J) -> some View {
        let p = part(m), hid: Set<Int> = show ? [] : Set(p.indices.filter { p[$0].w == m["w"].i && !p[$0].end }), v = one(m["s"].i, m["a"].i)
        Meter(Double(at) / Double(max(1, round?.count ?? 1)))
        Hero { HStack { Pill(markLabel(m["kind"].s)); Spacer(); Txt("\(SURAHS[m["s"].i - 1]) \(ar(m["a"].i))", .small) }; if p.isEmpty { Color.clear.frame(height: 90) } else { Glyphs(p, 32, hidden: hid) }
            Txt(show ? "أقرأتها صحيحة؟" : g("اقرأ الآية بصوتك، ثم اكشف الكلمة", "اقرئي الآية بصوتك، ثم اكشفي الكلمة"), .small); HStack { CleanDays(n: m["clean"].i); Txt("أيّامٌ صحيحة", .caption) }; Listen(v, "word", "اسمع الآية") }
        if show { HStack(spacing: 9) { Btn("قرأتُها صحيحة", .go, icon: "check", on: !w.busy) { answer(m, true) }; Btn("أعيدها غدًا", .light, on: !w.busy) { answer(m, false) } }; Note(markAbout(m["kind"].s)); TwinLink(v) } else { Btn(g("اكشفها", "اكشفيها"), icon: "eye") { show = true } }
    }
    private func answer(_ m: J, _ ok: Bool) { w.run { let r = try await Api.post("/student/words/\(m["id"].s)", ["ok": ok]); if ok { good += 1 }; if r["done"].yes { Store.shared.tell("ثبتت هذه الكلمة، الحمد لله.") }; Recite.shared.stop(); show = false; at += 1; if at >= (round?.count ?? 0) { await Store.shared.load("/student/words"); reloadHome() } } }
    @ViewBuilder private func end(_ d: J) -> some View {
        let n = round?.count ?? 0
        Hero { Nothing("check", n == 0 ? "لا كلمات عليك اليوم" : good == n ? "قرأتها كلّها صحيحة" : "قرأت \(ar(good)) من \(ar(n)) صحيحة", "ما يقف عنده شيخك يعود إليك حتى يثبت في ثلاثة أيامٍ متفرّقة."); if n > 0 && !d["due"].list.isEmpty { Btn("التي بعدها", .go) { round = d["due"].list; at = 0; good = 0 } } }
        if !d["later"].list.isEmpty { Card { Head("في الطريق إلى الثبات", "كلّ دائرةٍ يومٌ قرأتها فيه صحيحة", "clock"); Wrap { ForEach(d["later"].list.map { Item($0) }) { k in VStack(spacing: 4) { MarkBox(m: k.j, size: 30); CleanDays(n: k.j["clean"].i, size: 7) } } } } }
    }
}

struct QuizScreen: View {
    @State private var own: Span?; @State private var list: [Span]?; @State private var done: [Int] = []; @State private var open = false; @State private var picking = false; @State private var bad = ""; @State private var turn = 0
    var body: some View {
        Page { HStack { Txt(own.map(spanText) ?? "من محفوظك", .title); Spacer(); Btn("مقطعٌ بعينه", .soft, icon: "edit", wide: false, small: true) { picking = true } }
            if !bad.isEmpty { Card { Nothing("refresh", bad); Btn("أعد المحاولة", .soft) { turn += 1 } } } else if let l = list { if l.isEmpty { Card { Nothing("mushaf", "لا محفوظ نختبرك فيه بعد", "اختر مقطعًا تحفظه من «مقطعٌ بعينه»، أو أضف محفوظك السابق في «مراجعة اليوم».") } } else if done.count < l.count { question(l[done.count], l.count) } else { result(l) } } else { Wait() } }
            .onAppear { if let s = Store.shared.span { own = s; Store.shared.span = nil } }
            .task(id: "\(turn)\(own?.id ?? "")") { await start() }
            .sheet(isPresented: $picking) { PassageSheet(title: "في أيّ مقطعٍ تُختبر؟", sub: "خمسة مواضع من داخله", go: "ابدأ", v: own ?? Span(78, 1, 78, 40), back: own != nil ? "من محفوظي كلّه" : nil) { own = $0; turn += 1 } }
    }
    private func start() async { list = nil; done = []; open = false; bad = ""; if let s = own { list = quizFrom(s, 5); return }; do { list = try await Api.get("/student/quiz")["places"].list.compactMap { $0.span } } catch is CancellationError {} catch { bad = say(error) } }
    @ViewBuilder private func question(_ x: Span, _ n: Int) -> some View {
        Meter(Double(done.count) / Double(n))
        Hero { Txt("السؤال \(ar(done.count + 1)) من \(ar(n))", .small); Txt(g("اقرأ من حفظك من قوله تعالى", "اقرئي من حفظك من قوله تعالى"), .title); OpeningWords(x.from); if open { Sep(); Txt(spanText(x), .small); Listen(x, "quiz"); Passage(x, 27) } }
        if open { HStack(spacing: 8) { Btn("أتممتُه", .go, small: true) { grade(x, 2) }; Btn("تعثّرت", .light, small: true) { grade(x, 1) }; Btn("لم أذكره", .light, small: true) { grade(x, 0) } } } else { Btn(g("اكشف وتحقّق", "اكشفي وتحقّقي"), icon: "eye") { open = true } }
    }
    /// What he did not remember comes back in tomorrow's review.
    private func grade(_ x: Span, _ r: Int) { Recite.shared.stop(); done.append(r); open = false; if r == 0 { let p = pageOf(x.from); Task { _ = try? await Api.post("/student/reviews", ["from": p, "to": p, "firm": false]) } } }
    private func result(_ l: [Span]) -> some View {
        let s = done.filter { $0 == 2 }.count
        return Hero { Txt("\(ar(s)) من \(ar(l.count))", .display); Txt(s == l.count ? "محفوظٌ متين، ثبّته الله" : s * 2 >= l.count ? "حسن، وما تعثّر يقوى بالمراجعة" : "لا بأس، المراجعة طريق الثبات", .title)
            ForEach(Array(l.enumerated()), id: \.offset) { p in resultRow(p.element, done[p.offset]) }; Btn("أسئلةٌ أخرى", .go) { turn += 1 } }
    }
    private func resultRow(_ x: Span, _ r: Int) -> some View { Line(spanText(Span(x.from, x.from)), (QUIZ_GRADE[r] ?? "") + (r == 0 ? "، تعود غدًا" : ""), r == 2 ? "check" : "swap", r == 2) }
}

// ───── His notebook: his sheikh's notes, and his questions with their answers ─────
struct NotebookScreen: View {
    @State private var asks = false; @State private var open = false
    var body: some View {
        Page("/student/notebook") { Seg([(false, "فوائد الدروس"), (true, "أسئلتي")], asks) { asks = $0 }; Btn(g("اسأل شيخك", "اسألي معلّمتك"), icon: "talk", on: !pairs().isEmpty) { open = true }; Load("/student/notebook") { d in VStack(spacing: 14) { if asks { questions(d["questions"].list) } else { lessons(d["lessons"].list) } } } }
            .task { if Store.shared.data[homeUrl] == nil { await Store.shared.load(homeUrl) } }
            .sheet(isPresented: $open) { QuestionSheet(to: pairs()) { asks = true } }
    }
    @ViewBuilder private func lessons(_ l: [J]) -> some View { if l.isEmpty { Card { Nothing("bookmark", "لا فوائد بعد", "ما يكتبه شيخك من فوائد الدرس يبقى لك هنا.") } }; ForEach(l.map { Item($0) }) { LessonCard($0.j, listen: true) } }
    @ViewBuilder private func questions(_ l: [J]) -> some View { if l.isEmpty { Card { Nothing("talk", "لم تسأل بعد", "سؤالك وجوابه بينك وبين شيخك وحدكما.") } }; ForEach(l.map { Item($0) }) { question($0.j) } }
    private func question(_ x: J) -> some View { Card { Txt("\(day(x["at"].i))، \(x["halaqa"].s)\(x["s"].yes ? "، \(SURAHS[x["s"].i - 1]) \(ar(x["a"].i))" : "")", .caption); Txt(x["body"].s, .medium); if x["answer"].yes { Note(x["answer"].s) } else { Pill("ينتظر الجواب") } } }
}
private struct QuestionSheet: View {
    let to: [J], sent: () -> Void; @State private var who = ""; @State private var text = ""; @State private var s = 0; @State private var a = 1; @State private var w = Work(); @Environment(\.dismiss) private var dismiss
    private var chosen: String { who.isEmpty ? to.first?["id"].s ?? "" : who }
    private var surahs: [(Int, String)] { [(0, "سؤالٌ عامّ")] + (1...114).map { ($0, SURAHS[$0 - 1]) } }
    var body: some View {
        SheetBox(g("اسأل شيخك", "اسألي معلّمتك"), "بينكما وحدكما") { if to.count > 1 { Tiles(to.map { ($0["id"].s, $0["supervisor"].s) }, 2, on: { $0 == chosen }, pick: { who = $0 }) }; Field("سؤالك", $text, max: 600, lines: 4); Pick("عن سورة", surahs, s) { s = $0; a = 1 }
            if s > 0 { Pick("الآية", (1...AYAT[s - 1]).map { ($0, ar($0)) }, a) { a = $0 } }; Btn("أرسل السؤال", .go, icon: "send", on: !w.busy && text.trimmingCharacters(in: .whitespacesAndNewlines).count > 2, act: send) }
    }
    private func send() {
        let id = chosen, sura: Int? = s > 0 ? s : nil, aya: Int? = s > 0 ? a : nil
        w.run { let r = try await Api.post("/student/questions", ["halaqa": id, "body": text, "s": sura, "a": aya]); await Store.shared.load("/student/notebook"); if r["full"].yes { Store.shared.tell("لك عشرة أسئلةٍ تنتظر الجواب. انتظر أجوبتها أوّلًا.", true) } else { Store.shared.tell(g("وصل سؤالك شيخك.", "وصل سؤالك معلّمتك.")); sent(); dismiss() } }
    }
}
