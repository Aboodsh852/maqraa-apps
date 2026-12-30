import EventKitUI
import SwiftUI

@MainActor private var homeUrl: String { "/student/home" }
@MainActor private func reloadHome() { Store.shared.refresh("/student/home") }
@MainActor private func pairs() -> [J] { Store.shared.data[homeUrl]?["halaqat"].list ?? Store.shared.kept(homeUrl)?["halaqat"].list ?? [] }
/// The portion he is memorising: a tafsir lesson is prepared, not recited.
@MainActor private func wirdNow() -> Span? { pairs().filter { $0["kind"].s != "tafsir" }.compactMap { $0["portion"].span }.first }
private func one(_ s: Int, _ a: Int) -> Span { Span(s, a, s, a) }

struct Booking: Identifiable { let h: J; let at: Int?; var id: String { h["id"].s + "\(at ?? 0)" } }
/// The portion, whole, and all that can be done with it: heard, learnt, told from what resembles it, tried, and ticked.
struct ReadSheet: View {
    let h: J, done: (Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    private var lesson: Bool { h["kind"].s == "tafsir" }
    private func leave(_ href: String, _ x: Span?) { dismiss(); Task { try? await Task.sleep(for: .milliseconds(400)); if let x { Store.shared.span = x }; Store.shared.go(href) } }
    var body: some View {
        let x: Span = h["portion"].span ?? Span(1, 1, 1, 7)
        SheetBox(spanText(x), Shelf.shared.has(x) ? g("صوته محفوظٌ على هاتفك، تسمعه بلا إنترنت", "صوته محفوظٌ على هاتفك، تسمعينه بلا إنترنت") : "") {
            Side { Listen(x, lesson ? "lesson" : "wird"); if !lesson { Chip(g("تدرّب على حفظه", "تدرّبي على حفظه"), icon: "phones") { leave("/app/practice", x) }; Chip(g("تحدَّ حفظك", "تحدَّي حفظكِ"), icon: "tiles") { leave("/app/challenge", x) } }; Chip("في المصحف", icon: "page") { Store.shared.page = pageOf(x.from); leave("/app/mushaf", nil) }; TwinLink(x, chip: true) }
            Passage(x, 30)
            if h["read"].yes { Check(g("قرأتَه اليوم", "قرأتِه اليوم"), g("يراه شيخك", "تراه معلّمتك"), on: true, set: { _ in done(false); dismiss() }) } else { Btn("قرأتُه", .go, icon: "check") { done(true); dismiss() } }
            if let r = h["review"].span { Line("ومراجعتك: " + spanText(r), "في «مراجعة اليوم»", "swap", act: { leave("/app/review", nil) }) }
        }
    }
}
/// The words his sheikh marked, each with what it needs.
struct MarksCard: View {
    let l: [J]
    @State private var held: Item?
    var body: some View {
        if !l.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 0) { Heading(g("كلماتٌ تراجعها", "كلماتٌ تراجعينها")); Words(g("تُطوى الكلمة إذا قرأتها صحيحةً في ثلاثة أيّام", "تُطوى الكلمة إذا قرأتِها صحيحةً في ثلاثة أيّام"), 14, .regular) }
                Side { ForEach(l.map { Item($0) }) { m in Button { buzz(); held = m } label: { MarkBox(m: m.j, size: 33).padding(.trailing, 16).contentShape(Rectangle()) }.buttonStyle(.plain) } }
            }
                .sheet(item: $held) { HeldWord(m: $0.j) }
        }
    }
}
private struct HeldWord: View {
    let m: J; @Environment(\.dismiss) private var dismiss
    var body: some View {
        SheetBox(markLabel(m["kind"].s), "من ملاحظات \(g("شيخك", "معلّمتك")) على تلاوتك") { WordAt(m["s"].i, m["a"].i, m["w"].i, 58).frame(maxWidth: .infinity); Note(markAbout(m["kind"].s)); Listen(one(m["s"].i, m["a"].i), "word", "اسمع آيتها بصوتٍ متقن"); Btn("تدرّب على كلماتك", .go, icon: "ear") { dismiss(); Store.shared.go("/app/words") } }
    }
}
@MainActor func leaveText(_ l: J, _ now: Int) -> String { "\(l["all"].yes ? "المقرأة في إجازة" : g("شيخك في إجازة", "معلّمتك في إجازة")) من \(day(l["from"].i, now)) إلى \(day(l["to"].i - 1, now))\(l["note"].yes ? ". \(l["note"].s)" : "")" }

/// Moving a meeting, making one up, or being excused: three touches, no waiting for an answer.
struct BookSheet: View {
    let h: J, at: Int?
    @State private var sorry: Bool; @State private var to: Int?; @State private var why = ""; @State private var w = Work(); @Environment(\.dismiss) private var dismiss
    init(h: J, at: Int?) { self.h = h; self.at = at; _sorry = State(initialValue: at != nil && at! - nowMs() < 2 * HOUR) }
    private var base: String { "/student/halaqat/\(h["id"].s)" }
    private var about: String { let who: String = h["supervisor"].s; return h["name"].s + (who.isEmpty ? "" : "، مع " + who) + "، " + minutes(h["duration"].i) }
    private var tight: Bool { at.map { $0 - Store.shared.tick < 2 * HOUR } ?? false }
    var body: some View {
        SheetBox(at.map { whenText($0) } ?? g("احجز لقاءً بديلًا", "احجزي لقاءً بديلًا"), about) {
            if !h["moved"].no, at == h["next"].i { Txt("نُقل عن " + whenText(h["moved"]["at"].i), .caption); if h["moved"]["note"].yes { Note(h["moved"]["note"].s) } }
            if at != nil { Seg([(false, g("انقله", "انقليه")), (true, g("اعتذر عنه", "اعتذري عنه"))], sorry) { sorry = $0 } }
            if sorry { excuse } else if tight { Warn(g("بقي على موعده أقلّ من ساعتين، فلا يُنقل. اعتذر عنه، ثم احجز بديلًا.", "بقي على موعده أقلّ من ساعتين، فلا يُنقل. اعتذري عنه، ثم احجزي بديلًا.")) } else { Load(base + "/free") { move($0) } }
        }
    }
    @ViewBuilder private var excuse: some View {
        Tiles(["سفر", "مرض", "عملٌ أو دراسة", "ظرفٌ عائليّ"].map { ($0, $0) }, 2, on: { $0 == why }, pick: { why = why == $0 ? "" : $0 }); Field(g("أو اكتبه (إن شئت)", "أو اكتبيه (إن شئتِ)"), $why)
        Btn(g("أرسل الاعتذار", "أرسلي الاعتذار"), icon: "send", on: !w.busy) { w.run(g("وصل اعتذارك شيخك. ولك أن تحجز بديلًا.", "وصل اعتذارك معلّمتك. ولكِ أن تحجزي بديلًا."), then: close) { try await Api.post(base + "/excuse", ["at": at, "reason": why]) } }
    }
    private func close() { reloadHome(); dismiss() }
    private var label: String {
        guard let to else { return g("اختر وقتًا", "اختاري وقتًا") }
        return (at != nil ? g("انقله إلى ", "انقليه إلى ") : g("احجز ", "احجزي ")) + whenText(to)
    }
    @ViewBuilder private func move(_ d: J) -> some View {
        if d["selfbook"].yes { VStack(alignment: .leading, spacing: 13) { DatesPick(d["soon"].list.map { $0.i }, to) { to = $0 }; Btn(label, .go, on: to != nil && !w.busy, act: save) } } else { Warn(g("الحجز عند شيخك باليد. راسله من «دفتري»، أو اطلب تغيير موعدك.", "الحجز عند معلّمتك باليد. راسليها من «دفتري»، أو اطلبي تغيير موعدك.")) }
    }
    private func save() { w.run(at != nil ? "نُقل لقاؤك، ووصل الخبر." : "حُجز لقاؤك، ووصل الخبر.", then: close) { do { try await Api.post(base + "/book", ["at": to, "instead": at]) } catch { Store.shared.refresh(base + "/free"); throw error } } }
}

// ───── Times ─────
struct TimesScreen: View {
    private struct WeekOf: Identifiable { let id: Int, title: String; var list: [Meet] }
    private let url = "/student/home"
    @State private var book: Booking?
    @State private var swap: Item?
    @State private var event: Item?
    @State private var each: Item?
    @State private var trip = false
    @State private var want = false
    @State private var whole = false
    @State private var w = Work()
    private var now: Int { Store.shared.tick }
    var body: some View {
        Page(url, sky: lowOf(url, high: 30) { sky($0) }) { Load(url) { d in content(d) } }
            .sheet(item: $book) { BookSheet(h: $0.h, at: $0.at) }.sheet(item: $swap) { SwapSheet(h: $0.j) }.sheet(isPresented: $trip) { TripSheet(pairs: pairs()) }
            .sheet(isPresented: $want) { WantSheet(have: kinds(Store.shared.kept(url) ?? J(nil))) }.sheet(item: $event) { EventSheet(h: $0.j).ignoresSafeArea() }
            .sheet(item: $each) { x in WeeklySheet(h: x.j, now: now, swap: { later { swap = x } }, event: { later { event = x } }, undo: { unswap(x) }) }
    }
    private func kinds(_ d: J) -> [String] { (d["halaqat"].list + d["wants"].list).map { $0["kind"].s } }
    /// One sheet must be gone before the next one comes.
    private func later(_ then: @escaping @MainActor () -> Void) { each = nil; Task { @MainActor in try? await Task.sleep(for: .milliseconds(600)); then() } }
    private func list(_ d: J) -> [Meet] {
        let all: [J] = d["halaqat"].list
        var sorry: [J] = []
        for h in all { for t in h["excused"].list { sorry.append(J(["halaqa": h["id"].s, "at": t.i] as [String: Any])) } }
        return agenda(all, now - 30 * MIN, now + 28 * DAY, now, [], sorry).filter { $0.state != "missed" && $0.state != "done" }
    }
    /// It is open, late, or half an hour away: he may go in.
    private func near(_ x: Meet) -> Bool { x.state == "live" || x.state == "late" || (x.state == "next" && x.at - now < 30 * MIN) }

    // The sky: when he meets next, and the one thing to do about it
    private func sky(_ d: J) -> Low {
        let all: [J] = d["halaqat"].list
        if all.isEmpty { return Low(say: "ننتظر أن تُحدَّد مواعيدك", line: "تظهر هنا حين تضعك الإدارة مع " + g("شيخك", "معلّمتك")) }
        let l: [Meet] = list(d), first: Meet? = l.first { $0.open }
        if let x = first, near(x) {
            var s: Low = said(x, l); s.meet = x.h["id"].s
            return s.button(g("ادخل اللقاء", "ادخلي اللقاء"), "mic", live: x.state == "live") { Store.shared.go("/app/live/" + x.h["id"].s) }
        }
        if let t = away(d) { return resting(t) }
        var s: Low = first.map { said($0, l) } ?? Low(say: "لا لقاءات قريبة", line: "لا موعد لك في أربعة أسابيع")
        if let h = all.first(where: { $0["owed"].i > 0 }) {
            s.line = owedText(h)
            return s.button(g("احجز لقاء التعويض", "احجزي لقاء التعويض"), "calendar") { book = Booking(h: h, at: nil) }
        }
        return s
    }
    private func said(_ x: Meet, _ l: [Meet]) -> Low {
        var s = Low(say: whenText(x.at, now), line: kind(x.h["kind"].s).label + turned(x))
        if x.state == "next" { s.link = g("انقله أو اعتذر", "انقليه أو اعتذري"); s.linkIcon = "swap"; s.ease = { book = Booking(h: x.h, at: x.at) } }
        return s.ticks(days(l, x), "في أربعة أسابيع " + meetingsText(l.filter { $0.open }.count))
    }
    /// Four weeks, a tick for each day: tall where he meets, and green where the nearest is.
    private func days(_ l: [Meet], _ next: Meet) -> [Stick] {
        let from: Int = dayIndex(now), mine: Int = dayIndex(next.at), met: Set<Int> = Set(l.filter { $0.open }.map { dayIndex($0.at) })
        return (0..<28).map { (i: Int) -> Stick in
            let d: Int = from + i
            return d == mine || (i == 0 && mine < from) ? Stick(.done, 30) : met.contains(d) ? Stick(.lit, 24) : Stick()
        }
    }
    private func away(_ d: J) -> Item? { d["trips"].list.first { $0["from"].i <= now && $0["to"].i > now }.map { Item($0) } }
    private func resting(_ t: Item) -> Low {
        var s = Low(say: "في إجازةٍ حتى " + day(t.j["to"].i - 1, now), line: g("اعتذرنا عنك في لقاءاتها", "اعتذرنا عنكِ في لقاءاتها"), link: "عدتُ", linkIcon: "check")
        s.ease = { home(t.id) }
        return s
    }
    private func owedText(_ h: J) -> String { "لك " + count(h["owed"].i, "لقاءٌ تعوّضه", "لقاءان تعوّضهما", "لقاءاتٍ تعوّضها", "لقاءً تعوّضه") }
    private func turned(_ x: Meet) -> String { x.was.map { "، منقولٌ عن " + whenText($0, now) } ?? (x.extra ? "، لقاءٌ زائد" : "") }

    // The page
    @ViewBuilder private func content(_ d: J) -> some View {
        let all: [J] = d["halaqat"].list
        if all.isEmpty { Blank("calendar") } else {
            coming(list(d), d)
            owed(all)
            weekly(all)
            more(d)
        }
    }
    /// What the sky does not say: a second sheikh to whom he owes a meeting.
    @ViewBuilder private func owed(_ all: [J]) -> some View {
        let l: [Item] = all.filter { $0["owed"].i > 0 }.dropFirst().map { Item($0) }
        if !l.isEmpty { Ruled(l) { h in Line(owedText(h.j), "مع " + h.j["supervisor"].s, "calendar", act: { book = Booking(h: h.j, at: nil) }) { Words("احجز", 14, .semibold) } } }
    }
    private func weeks(_ l: [Meet]) -> [WeekOf] {
        let from: Int = floorDiv(dayIndex(now) + 4, 7)
        var out: [WeekOf] = []
        for x in l {
            let k: Int = min(2, max(0, floorDiv(dayIndex(x.at) + 4, 7) - from))
            if out.last?.id == k { out[out.count - 1].list.append(x) } else { out.append(WeekOf(id: k, title: k == 0 ? "وبعده" : k == 1 ? "الأسبوع القادم" : "بعده", list: [x])) }
        }
        return out
    }
    @ViewBuilder private func coming(_ l: [Meet], _ d: J) -> some View {
        let said: Meet? = away(d) == nil ? l.first { $0.open } : nil
        let rest: [Meet] = l.filter { $0.id != said?.id }, shown: [Meet] = whole ? rest : Array(rest.prefix(8)), parts: [WeekOf] = weeks(shown)
        let abroad: String = Zone.abroad ? "، بتوقيت بلدك" : "", all: String = meetingsText(l.filter { $0.open }.count) + " في أربعة أسابيع" + abroad
        ForEach(parts) { p in
            VStack(alignment: .leading, spacing: 4) {
                Heading(p.title, p.id == parts.first?.id ? all : "")
                Ruled(p.list) { row($0, p.id) }
            }
        }
        if rest.count > shown.count { InkLink(ar(rest.count - shown.count) + " بعدها", "down") { whole = true }.padding(.top, -14) }
    }
    private func sub(_ x: Meet) -> String {
        let t: String = kind(x.h["kind"].s).label
        if x.state == "off" { return t + "، أُلغي" + (x.reason.isEmpty ? "" : ": " + x.reason) }
        if x.state == "sorry" { return t + g("، اعتذرتَ عنه", "، اعتذرتِ عنه") }
        return t + (x.was != nil || x.extra ? turned(x) : "، " + minutes(x.h["duration"].i))
    }
    private func row(_ x: Meet, _ week: Int) -> some View {
        let d: String = day(x.at, now), when: String = week == 0 && (d == "اليوم" || d == "غدًا") ? d + " " + clock(x.at) : clock(x.at), go: Bool = near(x)
        var act: (() -> Void)?
        if go { act = { Store.shared.go("/app/live/" + x.h["id"].s) } } else if x.state == "next" { act = { book = Booking(h: x.h, at: x.at) } }
        return LeadRow(when, sub(x), act: act) { Lead(dateNo(x.at), short(DAYS[weekDay(x.at)])).opacity(x.open ? 1 : 0.6) } end: {
            if go { Words(g("ادخل", "ادخلي"), 14, .semibold) } else if x.state == "sorry" { LinkBtn("سأحضر", on: !w.busy) { undo(x) } }
        }.accessibilityHint(x.state == "next" && !go ? g("المس لتنقله أو تعتذر عنه", "المسي لتنقليه أو تعتذري عنه") : "")
    }
    private func undo(_ x: Meet) { w.run("سُحب اعتذارك، وننتظرك.", then: reloadHome) { try await Api.post("/student/halaqat/\(x.h["id"].s)/excuse", ["at": x.at, "undo": true]) } }
    private func weekly(_ all: [J]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Heading("كلّ أسبوع")
            Ruled(all.map { Item($0) }) { x in
                let h: J = x.j, t: [Time] = h["times"].times
                LeadRow(t.isEmpty ? "لم يُحدَّد موعده بعد" : timesText(toHere(t)), kind(h["kind"].s).label + (h["supervisor"].yes ? "، مع " + h["supervisor"].s : ""), more: waits(h), act: { each = x }) { Ava(h["supervisor"].s, Store.shared.me?.f ?? false) } end: { Icon("next", 17) }
            }
        }
    }
    private func waits(_ h: J) -> String { !h["swap"].no ? "طلبك ينتظر " + g("شيخك", "معلّمتك") : !h["leave"].no ? leaveText(h["leave"], now) : "" }
    private func unswap(_ x: Item) { w.run("سُحب طلبك.", then: { each = nil; reloadHome() }) { try await Api.post("/student/halaqat/\(x.id)/swap", ["undo": true]) } }
    private func more(_ d: J) -> some View {
        let here: String = away(d)?.id ?? "", trips: [Item] = d["trips"].list.map { Item($0) }.filter { $0.id != here }
        return VStack(spacing: 0) {
            Line(g("ستغيب مدّة؟", "ستغيبين مدّة؟"), "نعتذر عنك في لقاءاتها كلّها بلمسة", act: { trip = true })
            ForEach(trips) { t in Sep(); Line(t.j["reason"].s.isEmpty ? "غيابٌ مسجَّل" : t.j["reason"].s, "من " + day(t.j["from"].i, now) + " إلى " + day(t.j["to"].i - 1, now)) { LinkBtn(t.j["from"].i > now ? "ألغِه" : "عدتُ", on: !w.busy) { home(t.id) } } }
            ForEach(d["wants"].list.map { Item($0) }) { x in Sep(); Line("طلبت " + kind(x.j["kind"].s).label, g("ننظر لك في شيخٍ وموعد", "ننظر لكِ في شيخةٍ وموعد")) { LinkBtn("اسحبه", on: !w.busy) { unwant(x) } } }
            if Set(kinds(d)).count < 3 { Sep(); Line(g("شيخٌ في اختصاصٍ آخر", "شيخةٌ في اختصاصٍ آخر"), "التفسير أو الإسناد أو الحفظ، مع " + g("شيخك", "معلّمتك"), act: { want = true }) }
        }
    }
    private func unwant(_ x: Item) { w.run("سُحب طلبك.", then: reloadHome) { try await Api.post("/student/wants/\(x.id)/remove") } }
    private func home(_ id: String) {
        w.run(then: reloadHome) {
            let r = try await Api.post("/student/trips/\(id)/remove"), n: Int = r["lost"].i
            let lost: String = count(n, "لقاءً حُجز وقته", "لقاءين حُجز وقتهما", "لقاءات حُجز وقتها", "لقاءً حُجز وقتها")
            await Store.shared.tell(n > 0 ? "عادت مواعيدك، إلا " + lost + " لغيرك." : "عادت مواعيدك كما كانت، أهلًا بعودتك.")
        }
    }
}
/// What he agreed with one of his sheikhs for every week, and what may be done about it.
private struct WeeklySheet: View {
    let h: J, now: Int, swap: () -> Void, event: () -> Void, undo: () -> Void
    private var t: [Time] { h["times"].times }
    private var title: String { t.isEmpty ? "لم يُحدَّد موعده بعد" : timesText(toHere(t)) }
    private var about: String { let who: String = h["supervisor"].yes ? "، مع " + h["supervisor"].s : ""; return "كلّ أسبوع، " + minutes(h["duration"].i) + who }
    var body: some View {
        SheetBox(title, about) {
            if Zone.abroad && !t.isEmpty { Txt("بتوقيت بلدك. وفي عمّان: " + timesText(t)) }
            if !h["leave"].no { Warn(leaveText(h["leave"], now), "calendar") }
            if h["swap"].no { Btn(g("اطلب موعدًا آخر", "اطلبي موعدًا آخر"), .soft, icon: "swap", act: swap) }
            else { Warn("طلبك ينتظر " + g("شيخك", "معلّمتك") + ": " + timesText(toHere(h["swap"]["times"].times)), "clock"); LinkBtn("اسحبه", act: undo) }
            if !t.isEmpty { Btn(g("أضفها إلى تقويم هاتفك", "أضيفيها إلى تقويم هاتفك"), .soft, icon: "save", act: event) }
        }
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
        let c = EKEventEditViewController(), store = EKEventStore(), e = EKEvent(eventStore: store), t = h["times"].times, soon = nextAt(h, nowMs()), start = soon > 0 ? soon : nowMs()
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
    private let url = "/student/turns", bookUrl = "/student/mushaf"
    @State private var rest: [J] = []
    @State private var more: Bool?
    @State private var chosen: Int?
    @State private var w = Work()
    private func kept(_ u: String) -> J { Store.shared.kept(u) ?? J(nil) }
    var body: some View {
        let h = Heard(kept(bookUrl)["turns"].list), wird: Span? = pairs().compactMap { $0["portion"].span }.first
        let juz: Int = chosen ?? h.first(wird)
        Page(url, "/student/progress", bookUrl, sky: lowOf(url, high: 62) { sky($0, h, juz) }) { Load(url) { d in content(d, eachOnce(d["turns"].list + rest), h, juz, wird) } }
            .task { Store.shared.refresh("/student/ijazat", "/student/certs", "/student/progress", bookUrl) }
    }
    /// How much of the mushaf was heard, and its thirty parts as one line that also chooses among them.
    private func sky(_ d: J, _ h: Heard, _ juz: Int) -> Low {
        if d["turns"].list.isEmpty { return Low(say: g("لم تقرأ على شيخك بعد", "لم تقرئي على معلّمتك بعد"), line: g("تظهر هنا تلاواتك بعد أوّل لقاءٍ لك", "تظهر هنا تلاواتكِ بعد أوّل لقاءٍ لكِ")) }
        var x = Low()
        if kept(bookUrl).no { if Store.shared.errors[bookUrl] == nil { x.busy = true; x.high = 62 }; return x }
        x.say = pagesText(h.read.count) + g(" مع شيخك", " مع معلّمتك"); x.line = g("من ٦٠٤ صفحات. مرّر على الأجزاء", "من ٦٠٤ صفحات. مرّري على الأجزاء")
        return x.live(62) { JuzLine(share: (1...30).map { h.share($0) }, at: juz) { chosen = $0 } }
    }
    @ViewBuilder private func content(_ d: J, _ l: [J], _ h: Heard, _ juz: Int, _ wird: Span?) -> some View {
        if l.isEmpty { Blank("voice"); papers } else {
            if !kept(bookUrl).no { map(h, juz, wird) }
            khatma
            skills
            papers
            VStack(alignment: .leading, spacing: 4) {
                Heading("تلاواتك")
                TurnList(l)
                if more ?? d["more"].yes { InkLink("ما قبلها", "down", on: !w.busy) { older(l.last?["at"].i ?? 0) } }
            }
        }
    }
    private func older(_ at: Int) { w.run { let r = try await Api.get("/student/turns?before=\(at)"); rest += r["turns"].list; more = r["more"].yes } }
    private func map(_ h: Heard, _ juz: Int, _ wird: Span?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 10) { Words("الجزء " + ar(juz), 22, .bold, lines: 1).accessibilityAddTraits(.isHeader); Words(h.said(juz), 14, .regular, lines: 1).minimumScaleFactor(0.8) }.frame(maxWidth: .infinity, alignment: .leading)
                Round("back", "الجزء السابق", on: juz > 1, fill: Tint) { chosen = juz - 1 }
                Round("next", "الجزء التالي", on: juz < 30, fill: Tint) { chosen = juz + 1 }
            }
            JuzLeaves(h: h, juz: juz, wird: wird) { p in Store.shared.page = p; Store.shared.go("/app/mushaf") }
        }
    }
    @ViewBuilder private var khatma: some View {
        let k = kept("/student/progress")["ijazah"]
        if k["ayat"].yes {
            VStack(alignment: .leading, spacing: 10) {
                Heading("ختمة الإجازة", ar(k["ayat"].i) + " من ٦٢٣٦ آية"); Meter(k["share"].f)
                if !k["last"].no { Words(g("وقفت عند ", "وقفتِ عند ") + SURAHS[k["last"]["s"].i - 1] + " " + ar(k["last"]["a"].i), 14, .regular) }
            }
        }
    }
    @ViewBuilder private var skills: some View {
        let s: [J] = kept("/student/progress")["skills"].list
        if !s.isEmpty { VStack(alignment: .leading, spacing: 4) { Heading("مهاراتك", g("من تقييم شيخك", "من تقييم معلّمتك")); Skills(s) } }
    }
    @ViewBuilder private var papers: some View {
        let a: [Item] = kept("/student/ijazat")["ijazat"].list.map { Item($0) }, c: [Item] = kept("/student/certs")["certs"].list.map { Item($0) }
        if !a.isEmpty || !c.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Heading("شهاداتك")
                Ruled(a) { i in Line("إجازتك ب" + i.j["riwayah"].s, "من " + i.j["supervisor"].s + "، " + day(i.j["at"].i), "star", true, act: { Store.shared.go("/app/ijazah/" + i.id) }) }
                if !a.isEmpty && !c.isEmpty { Sep() }
                Ruled(c) { x in Line(x.j["name"].s, "شهادة إتمام", "star", act: { Store.shared.go("/app/cert/" + x.id) }) }
            }
        }
    }
}
/// What was read of the mushaf to the sheikh: each page with the last rating it had.
struct Heard {
    let read: [Int: Int]
    init(_ turns: [J]) {
        var m: [Int: Int] = [:]
        for t in turns.reversed() { if let s = t["span"].span { for p in s.pages { m[p] = t["rating"].i > 0 ? t["rating"].i : m[p] ?? 3 } } }
        read = m
    }
    static func pages(_ j: Int) -> [Int] { Array(JUZ_PAGE[j - 1]...(j == 30 ? 604 : JUZ_PAGE[j] - 1)) }
    func had(_ j: Int) -> Int { Heard.pages(j).filter { read[$0] != nil }.count }
    func share(_ j: Int) -> Double { Double(had(j)) / Double(Heard.pages(j).count) }
    /// The part his portion is in; else the last he reached.
    func first(_ wird: Span?) -> Int { wird.map { juzOf(pageOf($0.from)) } ?? read.keys.max().map { juzOf($0) } ?? 30 }
    func said(_ j: Int) -> String { let n: Int = had(j), all: Int = Heard.pages(j).count; return n == 0 ? "لم يُقرأ بعد" : n == all ? "قُرئ كلّه" : ar(n) + " من " + pagesText(all) }
}
/// The thirty parts as thirty ticks. A finger along it chooses, one light tap for each; down the page it only scrolls. What the page writes from the right is measured here from the left.
private struct JuzLine: View {
    let share: [Double], at: Int, set: (Int) -> Void
    private var beats: [Stick] {
        var out: [Stick] = []
        for i in 0..<30 { let v: Double = share[i]; out.append(i + 1 == at ? Stick(.lit, 30) : v > 0 ? Stick(.done, 9 + 20 * CGFloat(v)) : Stick(.rest, 9)) }
        return out
    }
    private var marks: [Int] { [1, 5, 10, 15, 20, 25, 30].filter { abs($0 - at) > 1 } + [at] }
    private var told: String { let v: Double = share[at - 1]; return ar(at) + (v == 0 ? "، لم يُقرأ بعد" : v >= 1 ? "، قُرئ كلّه" : "، قُرئ منه") }
    private func spot(_ k: Int, _ w: CGFloat) -> CGFloat { w - 1.4 - (w - 2.8) * CGFloat(k - 1) / 29 }
    private func of(_ x: CGFloat, _ w: CGFloat) -> Int { min(30, max(1, 1 + Int(((1 - x / max(1, w)) * 29).rounded()))) }
    private func go(_ k: Int) { if k != at && k >= 1 && k <= 30 { UISelectionFeedbackGenerator().selectionChanged(); set(k) } }
    var body: some View {
        GeometryReader { b in
            let w: CGFloat = b.size.width
            ZStack(alignment: .topLeading) {
                Sticks(l: [beats]).frame(width: w, height: 30)
                ForEach(marks, id: \.self) { k in UnderTick(t: ar(k), on: k == at).position(x: spot(k, w), y: 47) }
            }
            .frame(width: w, height: 62).contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { p in go(of(p.x, w)) }
            .simultaneousGesture(DragGesture(minimumDistance: 8, coordinateSpace: .local).onChanged { v in if abs(v.translation.width) > abs(v.translation.height) * 1.4 { go(of(v.location.x, w)) } })
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement().accessibilityLabel("الجزء").accessibilityValue(told)
        .accessibilityAdjustableAction { way in switch way { case .increment: go(at + 1); case .decrement: go(at - 1); @unknown default: break } }
    }
}
/// The pages of one part, bound at one side like leaves; a touch opens the page.
private struct JuzLeaves: View {
    let h: Heard, juz: Int, wird: Span?, open: (Int) -> Void
    private let pale: Color = dual(0xB7DDA6, 0x3F7A2E)
    private let shape = UnevenRoundedRectangle(topLeadingRadius: 14, bottomLeadingRadius: 14, bottomTrailingRadius: 8, topTrailingRadius: 8, style: .continuous)
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 7), spacing: 7) { ForEach(Heard.pages(juz), id: \.self) { leaf($0) } }
            HStack(spacing: 20) { if wird != nil { key("الوِرد", Solid) }; key("أُتقن", Wash, ring: true); key("يُراجَع", pale) }
        }
    }
    /// The mark of the legend is a small leaf, not a dot.
    private func key(_ t: String, _ fill: Color, ring: Bool = false) -> some View {
        let mark = RoundedRectangle(cornerRadius: 3.5, style: .continuous)
        return HStack(spacing: 7) {
            mark.fill(fill).overlay { if ring { mark.strokeBorder(Leafy, lineWidth: 2) } }.frame(width: 13, height: 13)
            Words(t, 13, .regular, lines: 1)
        }.accessibilityElement(children: .combine)
    }
    private func leaf(_ p: Int) -> some View {
        let mine: Bool = wird?.pages.contains(p) == true, r: Int = h.read[p] ?? 0, state: String = mine ? "وِردك" : r == 0 ? "" : r >= 3 ? "أُتقنت" : "تُراجَع"
        return Button { buzz(); open(p) } label: {
            Text(ar(p)).font(.custom(Plex.semibold.rawValue, fixedSize: 14)).foregroundStyle(mine ? .white : Purple).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity).frame(height: 46)
                .background { if mine { shape.fill(PurpleFill) } else if r >= 3 { shape.fill(Wash).overlay { shape.strokeBorder(Leafy, lineWidth: 2.6) } } else { shape.fill(r == 0 ? Tint : pale) } }.contentShape(Rectangle())
        }.buttonStyle(Sunk()).accessibilityLabel("صفحة " + ar(p) + (state.isEmpty ? "" : "، " + state))
    }
}

// ───── Training between meetings ─────
struct TrainScreen: View {
    private let url = "/student/progress", wordsUrl = "/student/words"
    var body: some View {
        Page(url, wordsUrl, sky: sky) {
            Load(url) { p in Load(wordsUrl) { x in rows(wordsIn(x), p["hifz"]["queue"].list) } }
            extra
        }
    }
    private func wordsIn(_ x: J) -> Int { x["due"].list.count + x["more"].i }
    /// How long it takes, and where it begins. Nothing is said before both have come.
    private var sky: Low {
        lowOf(url, tall: 58) { p in
            lowOf(wordsUrl, tall: 58) { x in say(wordsIn(x), p["hifz"]["queue"].list.count) }
        }
    }
    private func say(_ words: Int, _ n: Int) -> Low {
        if words + n == 0 { return Low(say: g("أتممت ما عليك اليوم", "أتممتِ ما عليكِ اليوم"), line: g("بارك الله في حفظك. وإن شئت فزد ممّا يلي", "بارك الله في حفظكِ. وإن شئتِ فزيدي ممّا يلي")) }
        var l: [String] = []
        if words > 0 { l.append(count(words, "كلمةٌ تثبّتها", "كلمتان", "كلمات", "كلمةً")) }
        if n > 0 { l.append(count(n, "موضعٌ للمراجعة", "موضعان للمراجعة", "مواضع للمراجعة", "موضعًا للمراجعة")) }
        let x = Low(say: "نحو " + count(max(1, (words + 1) / 2 + n * 4), "دقيقةٍ واحدة", "دقيقتين", "دقائق", "دقيقة"), line: l.joined(separator: "، و"))
        return x.button(words > 0 ? g("ابدأ بكلماتي", "ابدئي بكلماتي") : g("ابدأ بالمراجعة", "ابدئي بالمراجعة"), "play") { Store.shared.go(words > 0 ? "/app/words" : "/app/review") }
    }
    private func rows(_ words: Int, _ q: [J]) -> some View {
        VStack(spacing: 0) {
            Line("كلماتي", words > 0 ? "تثبت الكلمة إذا قرأتها صحيحةً في ثلاثة أيّام" : "لا كلمات عليك اليوم", words > 0 ? "ear" : "check", words == 0, act: { Store.shared.go("/app/words") }) { if words > 0 { Words(ar(words), 17, .bold) } }
            Sep()
            Line("مراجعة اليوم", q.first?["span"].span.map(spanText) ?? "راجعت ما حان وقته، أو سجّل محفوظك السابق", q.isEmpty ? "check" : "swap", q.isEmpty, act: { Store.shared.go("/app/review") }) { if !q.isEmpty { Words(ar(q.count), 17, .bold) } }
        }
    }
    private var extra: some View {
        let s: Span? = wirdNow(), mine: String = s.map { spanText($0) + "، " } ?? ""
        return VStack(alignment: .leading, spacing: 4) {
            Heading("وإن شئت زيادة")
            Line(s != nil ? g("احفظ وِردك", "احفظي وِردك") : "مدرّب الحفظ", mine + "آيةً آية، بالتكرار والستر", "phones", act: { Store.shared.go("/app/practice") }); Sep()
            Line(g("اختبر نفسك", "اختبري نفسكِ"), "خمسة مواضع من محفوظك", "spark", act: { Store.shared.go("/app/quiz") }); Sep()
            Line("تحدّي الحفظ", g("رتّب الآية، وأكملها، واعرف ما يليها", "رتّبي الآية، وأكمليها، واعرفي ما يليها"), "tiles", act: { Store.shared.go("/app/challenge") })
        }
    }
}
private func pagesOf(_ x: J) -> String { x["from"].i == x["to"].i ? "صفحة \(ar(x["from"].i))" : "الصفحات \(ar(x["from"].i))–\(ar(x["to"].i))" }
struct ReviewScreen: View {
    private let url = "/student/progress"
    @State private var open: Item?
    @State private var known = false
    var body: some View {
        Page(url, sky: lowOf(url, high: 30) { sky($0) }) {
            Load(url) { d in
                if d["hifz"]["pages"].i == 0 { Blank("mushaf", g("أضف محفوظك السابق", "أضيفي محفوظك السابق"), "plus") { known = true } }
                else { queue(d["hifz"]["queue"].list); today(d["today"].list) }
            }
        }
        .sheet(isPresented: $known) { KnownSheet { Store.shared.refresh(url) } }.sheet(item: $open) { ReviewSheet(x: $0.j) }
    }
    /// How many places are due; five ticks for each, green for what was read today.
    private func sky(_ d: J) -> Low {
        let h: J = d["hifz"], due: [J] = h["queue"].list, did: Int = d["today"].list.count
        if h["pages"].i == 0 { return Low(say: "لا محفوظ بعد", line: "ترتّب المقرأة مراجعتك بعد أوّل تسميعٍ لك") }
        var x = Low()
        let all: String = "في حفظك " + pagesText(h["pages"].i)
        if due.isEmpty { x.say = g("راجعت ما عليك", "راجعتِ ما عليكِ"); x.line = h["next"].yes ? "أقرب مراجعةٍ " + day(h["next"].i) : all }
        else { x.say = manyOf(due.count, "موضعٌ واحد اليوم", "موضعان اليوم", "مواضع اليوم", "موضعًا اليوم"); x.line = all }
        var l: [[Stick]] = Array(repeating: seatOf(Stick(.done, 18)), count: min(did, 8))
        for i in 0..<min(due.count, 12) { l.append(seatOf(i == 0 ? Stick(.lit, 24) : Stick(.rest, 12))) }
        let told: String = did > 0 ? "راجعت اليوم " + count(did, "موضعًا واحدًا", "موضعين", "مواضع", "موضعًا") : ""
        return x.groups(l, told).end("plus", g("أضف محفوظك السابق", "أضيفي محفوظك السابق")) { known = true }
    }
    private func sub(_ x: J) -> String { pagesOf(x) + (x["weak"].yes ? "، تحتاج عناية" : x["late"].i > 1 ? "، تأخّرت \(count(x["late"].i, "يومًا", "يومين", "أيام", "يومًا"))" : "") }
    @ViewBuilder private func queue(_ l: [J]) -> some View {
        if l.isEmpty { Blank("check") } else { Ruled(l.map { Item($0, "from") }) { x in Line(x.j["span"].span.map(spanText) ?? "", sub(x.j), act: { open = x }) } }
    }
    @ViewBuilder private func today(_ t: [J]) -> some View {
        if !t.isEmpty { VStack(alignment: .leading, spacing: 10) { Heading("ما راجعته اليوم"); Wrap { ForEach(Array(t.enumerated()), id: \.offset) { x in Pill(pagesOf(x.element) + (x.element["firm"].yes ? "" : "، تعود غدًا"), x.element["firm"].yes ? Wash : Tint) } } } }
    }
}
private struct ReviewSheet: View {
    let x: J; @State private var show = false; @State private var w = Work(); @Environment(\.dismiss) private var dismiss
    private var s: Span { x["span"].span ?? Span(1, 1, 1, 7) }
    var body: some View {
        SheetBox(spanText(s), pagesOf(x)) { if show { Listen(s, "rev"); Passage(s, 27) } else { Txt(g("سمّعها لنفسك من حفظك أوّلًا، ثم افتحها لتتحقّق.", "سمّعيها لنفسكِ من حفظكِ أوّلًا، ثم افتحيها لتتحقّقي."), .large); Btn(g("أرني الآيات", "أريني الآيات"), .soft, icon: "eye") { show = true } }
            Btn("ثابتة", .go, icon: "check", on: !w.busy) { done(true) }; Btn("تحتاج إعادة", .soft, on: !w.busy) { done(false) } }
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
    @State private var own: Span?
    @State private var picking = false
    @State private var ayat: [Aya] = []
    @State private var done: Set<Int> = []
    @State private var at = 0
    @State private var link = false
    @State private var cover = 0
    @State private var seen = 0
    @State private var bad = false
    @State private var turn = 0
    @State private var times = UserDefaults.standard.object(forKey: "times") as? Int ?? 3
    private var x: Span? { own ?? wirdNow() }
    private func key(_ s: Span) -> String { "practice:\(s.id)" }
    var body: some View {
        Page("/student/home", sky: sky) { if ayat.isEmpty { if x == nil { Blank("mushaf") } else if !bad { Wait() } } else { board } }
            .onAppear { if let s = Store.shared.span { own = s; Store.shared.span = nil } }
            .task { if Store.shared.data[homeUrl] == nil { await Store.shared.load(homeUrl) } }.task(id: "\(x?.id ?? "")\(turn)") { await load() }
            .sheet(isPresented: $picking) { PassageSheet(title: "ماذا تحفظ؟", sub: "", go: g("ابدأ بها", "ابدئي بها"), v: x ?? Span(78, 1, 78, 10), back: own != nil && wirdNow() != nil ? g("عُد إلى وِردي", "عودي إلى وِردي") : nil) { own = $0 } }
    }
    /// How much of the passage he knows, and its verses as one line: a verse in each seat, and its number under it is touched to go to it.
    private var sky: Low {
        guard let s = x else { return Low(say: g("اختر ما تحفظه", "اختاري ما تحفظينه"), line: g("أو انتظر وِردك من شيخك", "أو انتظري وِردك من معلّمتك")).button(g("اختر مقطعًا", "اختاري مقطعًا"), "edit") { picking = true } }
        if bad { return Low(say: "تعذّر الاتصال", line: "لم تصل آياتها إلى هاتفك", failed: true).button(g("أعد المحاولة", "أعيدي المحاولة"), "refresh") { turn += 1 } }
        var l = Low(line: link ? g("اربطها بما قبلها", "اربطيها بما قبلها") : spanText(s))
        l = l.end("edit", "مقطعٌ آخر") { picking = true }
        if ayat.isEmpty { l.busy = true; l.high = 62; return l }
        l.say = known
        let seats: [AyahLine.Seat] = ayat.map { a in AyahLine.Seat(id: a.id, ticks: min(9, max(2, a.words.filter { !$0.end }.count / 2)), done: done.contains(a.id)) }
        return l.live(62, must: true) { AyahLine(l: seats, at: i) { move($0) } }
    }
    private var known: String {
        let n: Int = ayat.filter { done.contains($0.id) }.count, all: Int = ayat.count
        if n == 0 { return manyOf(all, g("آيةٌ تحفظها", "آيةٌ تحفظينها"), g("آيتان تحفظهما", "آيتان تحفظينهما"), g("آياتٍ تحفظها", "آياتٍ تحفظينها"), g("آيةً تحفظها", "آيةً تحفظينها"), f: true) }
        if n == all { return g("حفظتَها كلّها", "حفظتِها كلّها") }
        return g("حفظتَ ", "حفظتِ ") + manyOf(n, "آيةً", "آيتين", "آيات", "آيةً", f: true) + " من " + hersOf(all)
    }
    private func load() async {
        ayat = []; bad = false; guard let s = x else { return }
        guard let w = try? await Quran.words(s), !w.isEmpty else { bad = !Task.isCancelled; return }
        var out: [Aya] = []; for q in w { let c = q.s * 1000 + q.a; if out.last?.id == c { out[out.count - 1] = Aya(id: c, words: out[out.count - 1].words + [q]) } else { out.append(Aya(id: c, words: [q])) } }
        done = Set(UserDefaults.standard.array(forKey: key(s)) as? [Int] ?? []); let d = done; at = out.firstIndex { !d.contains($0.id) } ?? 0; link = false; cover = 0; seen = 0; ayat = out
    }
    private var i: Int { min(max(at, 0), max(0, ayat.count - 1)) }
    private var shown: [Aya] { link ? Array(ayat[max(0, i - 2)...i]) : [ayat[i]] }
    private var list: [Word] { shown.flatMap { $0.words } }
    private var hidden: Set<Int> {
        if cover == 0 { return [] }; var out = Set<Int>(), n = 0
        for a in shown { for (k, q) in a.words.enumerated() { if !q.end && n >= seen && !(cover == 1 && k == 0) { out.insert(n) }; n += 1 } }; return out
    }
    private func move(_ n: Int) { Recite.shared.stop(); at = n; link = false; cover = 0; seen = 0 }
    private func reveal() { if cover == 0 { cover = 2; seen = 0 } else if let n = hidden.min() { seen = n + 1; if hidden.isEmpty { seen = list.count } }; UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    /// In the order of the work: the verse, what covers it, its voice, and only then the deed.
    private var board: some View {
        let c: Int = ayat[i].id
        return VStack(spacing: 22) {
            VerseWhole(list, 31, line: 4, hidden: hidden).frame(maxWidth: .infinity).contentShape(Rectangle()).onTapGesture(perform: reveal).accessibilityAction(named: "اكشف كلمة") { reveal() }
            Seg([(0, "ظاهرة"), (1, "أوّلها فقط"), (2, "مستورة")], cover) { cover = $0; seen = 0 }
            hear(c)
            WorkDeed(link ? "ربطتُها، التالية" : i > 0 ? "حفظتُها، ثم أربطها" : "حفظتُها، التالية", act: keep)
            TwinLink(one(c / 1000, c % 1000), verse: true)
        }
    }
    private var tip: String {
        if cover == 0 { return g("اسمعها وردّدها، ثم استرها", "اسمعيها وردّديها، ثم استريها") }
        return hidden.isEmpty ? g("أقلتها كلّها من حفظك؟", "أقلتِها كلّها من حفظكِ؟") : g("قلها من حفظك، والمس لتكشف كلمةً كلمة", "قوليها من حفظكِ، والمسي لتكشفي كلمةً كلمة")
    }
    private func hear(_ c: Int) -> some View {
        let r = Recite.shared, on: Bool = r.key == "practice"
        return HStack(spacing: 14) {
            Button { buzz(); r.play(one(c / 1000, c % 1000), "practice", times: times) } label: {
                Icon(on ? "pause" : "sound", 25, .white, weight: 2).frame(width: 56, height: 56).background { Circle().fill(PurpleFill).shadow(color: Below.opacity(0.24), radius: 9, y: 8) }.contentShape(Circle())
            }.buttonStyle(Sunk(to: 0.92)).accessibilityLabel(on ? "أوقفها" : g("اسمعها مكرّرة", "اسمعيها مكرّرة"))
            VStack(alignment: .leading, spacing: 2) {
                Words(on ? "المرّة \(ar(r.at + 1)) من \(ar(times))" : tip, 15, .semibold)
                HStack(spacing: 4) { Words(g("كرّرها", "كرّريها"), 14, .regular).padding(.trailing, 6); ForEach([1, 3, 5, 10], id: \.self) { n in many(n) } }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func many(_ n: Int) -> some View {
        let on: Bool = n == times
        return Button { buzz(); times = n; UserDefaults.standard.set(n, forKey: "times"); Recite.shared.stop() } label: {
            Words(ar(n), 14, on ? .bold : .medium, lines: 1).frame(width: 36, height: 30).background(on ? Tint2 : .clear, in: Capsule()).padding(.vertical, 7).contentShape(Rectangle())
        }.buttonStyle(.plain).padding(.vertical, -7).accessibilityLabel("كرّرها " + ar(n)).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func keep() {
        done.insert(ayat[i].id); if let s = x { UserDefaults.standard.set(Array(done), forKey: key(s)) }
        if !link && i > 0 { Recite.shared.stop(); link = true; cover = 2; seen = 0; return }
        if let n = ayat.indices.first(where: { $0 > i && !done.contains(ayat[$0].id) }) { move(n); return }
        link = false; cover = 0; if ayat.allSatisfy({ done.contains($0.id) }) { Store.shared.tell(g("أتممت وِردك حفظًا، ثبّته الله.", "أتممتِ وِردكِ حفظًا، ثبّته الله.")) }
    }
}
/// The verses of a passage as seats of ticks: green when memorised, white where he stands. The number under each is its button. No seat is narrower than a finger: past seven the line slides.
private struct AyahLine: View {
    struct Seat: Identifiable { let id: Int, ticks: Int, done: Bool }
    let l: [Seat], at: Int, pick: (Int) -> Void
    private func beats(_ s: Seat, _ on: Bool) -> [Stick] {
        let tall: [CGFloat] = [26, 21, 29, 17, 28, 23]
        return (0..<s.ticks).map { (k: Int) -> Stick in on ? Stick(.lit, tall[k % 6]) : s.done ? Stick(.done, 17) : Stick(.rest, 9) }
    }
    var body: some View {
        GeometryReader { b in
            let seat: CGFloat = max(46, b.size.width / CGFloat(max(1, l.count)))
            ScrollViewReader { r in
                Glide { HStack(spacing: 0) { ForEach(Array(l.enumerated()), id: \.element.id) { i, s in place(i, s).frame(width: min(seat, 120)) } } }.scrollDisabled(seat * CGFloat(l.count) <= b.size.width + 1).onChange(of: at, initial: true) { _, i in if i < l.count { r.scrollTo(l[i].id, anchor: .center) } }
            }
        }
    }
    private func place(_ i: Int, _ s: Seat) -> some View {
        let on: Bool = i == at, no: Int = s.id % 1000
        return Button { buzz(); pick(i) } label: { VStack(spacing: 2) { Sticks(l: [beats(s, on)], seated: true); UnderTick(t: ar(no), on: on) }.contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityLabel("الآية " + ar(no) + (s.done ? "، محفوظة" : "")).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Every slip comes back until it is read right on three separate days.
struct WordsScreen: View {
    private let url = "/student/words"
    @State private var round: [J]?
    @State private var at = 0
    @State private var right: Set<Int> = []
    @State private var show = false
    @State private var words: [Word] = []
    @State private var w = Work()
    private var m: J? { guard let r = round, at < r.count else { return nil }; return r[at] }
    var body: some View {
        Page(url, sky: lowOf(url, high: 30) { sky($0) }) { Load(url) { d in VStack(alignment: .leading, spacing: 22) { if let m { board(m) } else { end(d) } }.onAppear { if round == nil { round = d["due"].list } } } }
            .task(id: m?["id"].s ?? "") { words = []; if let m { words = (try? await Quran.words(one(m["s"].i, m["a"].i))) ?? [] } }
    }
    /// Three ticks for each word, one for every day it was read right.
    private func sky(_ d: J) -> Low {
        let l: [J] = round ?? d["due"].list, left: Int = l.count - min(at, l.count), why: String = "ما يقف عنده " + g("شيخك", "معلّمتك") + " يعود إليك حتى يثبت"
        if l.isEmpty { return Low(say: "لا كلمات عليك اليوم", line: why).groups(d["later"].list.prefix(12).map { three($0["clean"].i, false) }) }
        let good: String = right.count == l.count ? g("قرأتها كلّها صحيحة", "قرأتِها كلّها صحيحة") : g("قرأت ", "قرأتِ ") + "\(ar(right.count)) من \(ar(l.count)) صحيحة"
        let say: String = left > 0 ? count(left, g("كلمةٌ تثبّتها", "كلمةٌ تثبّتينها"), g("كلمتان تثبّتهما", "كلمتان تثبّتينهما"), g("كلمات تثبّتها", "كلمات تثبّتينها"), g("كلمةً تثبّتها", "كلمةً تثبّتينها")) : good
        var beats: [[Stick]] = []
        for (i, x) in l.prefix(14).enumerated() { beats.append(three(x["clean"].i + (right.contains(i) ? 1 : 0), i == at)) }
        return Low(say: say, line: left > 0 ? "تثبت الكلمة إذا قرأتها صحيحةً في ثلاثة أيّام" : why).groups(beats, "ثلاثة أيّامٍ لكلّ كلمة")
    }
    private func three(_ n: Int, _ on: Bool) -> [Stick] { (0..<3).map { (k: Int) -> Stick in k < n ? Stick(.done, on ? 26 : 18) : on ? Stick(.lit, 26) : Stick(.rest, 10) } }
    /// Of a long verse, what surrounds the word is enough.
    private func part(_ m: J) -> [Word] { guard words.count > 26, let i = words.firstIndex(where: { $0.w == m["w"].i }) else { return words }; return Array(words[max(0, i - 12)..<min(words.count, i + 12)]) }
    @ViewBuilder private func board(_ m: J) -> some View {
        let p: [Word] = part(m), hid: Set<Int> = show ? [] : Set(p.indices.filter { p[$0].w == m["w"].i && !p[$0].end }), v: Span = one(m["s"].i, m["a"].i)
        Heading(SURAHS[m["s"].i - 1] + " " + ar(m["a"].i), markLabel(m["kind"].s))
        if p.isEmpty { Color.clear.frame(height: 90) } else { Glyphs(p, 32, hidden: hid) }
        Listen(v, "word", g("اسمع الآية", "اسمعي الآية"))
        Words(show ? "أقرأتها صحيحة؟" : g("اقرأ الآية بصوتك، ثم اكشف الكلمة", "اقرئي الآية بصوتك، ثم اكشفي الكلمة"), 15, .semibold)
        if show {
            WorkDeed("قرأتُها صحيحة", on: !w.busy) { answer(m, true) }
            Btn("أعيدها غدًا", .soft, on: !w.busy) { answer(m, false) }
            Quote(markAbout(m["kind"].s)); TwinLink(v, verse: true)
        } else { Btn(g("اكشفها", "اكشفيها"), icon: "eye") { show = true } }
    }
    private func answer(_ m: J, _ ok: Bool) {
        w.run {
            let r = try await Api.post("/student/words/\(m["id"].s)", ["ok": ok])
            if ok { right.insert(at) }
            if r["done"].yes { Store.shared.tell("ثبتت هذه الكلمة، الحمد لله.") }
            Recite.shared.stop(); show = false; at += 1
            if at >= (round?.count ?? 0) { await Store.shared.load(url); reloadHome() }
        }
    }
    @ViewBuilder private func end(_ d: J) -> some View {
        let n: Int = round?.count ?? 0
        Blank("check")
        if n > 0 && !d["due"].list.isEmpty { Btn("التي بعدها", .soft) { round = d["due"].list; at = 0; right = [] } }
        if !d["later"].list.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Heading("في الطريق إلى الثبات"); Wrap { ForEach(d["later"].list.map { Item($0) }) { k in VStack(spacing: 4) { MarkBox(m: k.j, size: 30); CleanDays(n: k.j["clean"].i, size: 7) }.padding(.trailing, 10) } }
                Words("كلّ دائرةٍ يومٌ قرأتها فيه صحيحة", 14, .regular)
            }
        }
    }
}
private struct CleanDays: View { let n: Int; var size: CGFloat = 11; var body: some View { HStack(spacing: 5) { ForEach(0..<3, id: \.self) { Circle().fill($0 < n ? Green : Tint2).frame(width: size, height: size) } } } }

struct QuizScreen: View {
    @State private var own: Span?
    @State private var list: [Span]?
    @State private var done: [Int] = []
    @State private var open = false
    @State private var picking = false
    @State private var bad = ""
    @State private var turn = 0
    var body: some View {
        Page(sky: sky) {
            if let l = list { if l.isEmpty { Blank("mushaf") } else if done.count < l.count { question(l[done.count]) } else { result(l) } } else if bad.isEmpty { Wait() }
        }
        .onAppear { if let s = Store.shared.span { own = s; Store.shared.span = nil } }
        .task(id: "\(turn)\(own?.id ?? "")") { await start() }
        .sheet(isPresented: $picking) { PassageSheet(title: "في أيّ مقطعٍ تُختبر؟", sub: "خمسة مواضع من داخله", go: g("ابدأ", "ابدئي"), v: own ?? Span(78, 1, 78, 40), back: own != nil ? "من محفوظي كلّه" : nil) { own = $0; turn += 1 } }
    }
    /// Five ticks for each question: green when he knew it, white where he is.
    private var sky: Low {
        if !bad.isEmpty { return Low(say: "تعذّر الاتصال", line: bad, failed: true).button(g("أعد المحاولة", "أعيدي المحاولة"), "refresh") { turn += 1 } }
        var x: Low = Low(line: own.map(spanText) ?? "من محفوظك").end("edit", "مقطعٌ بعينه") { picking = true }
        guard let l = list else { x.busy = true; x.high = 30; return x }
        if l.isEmpty { x.say = "لا محفوظ نختبرك فيه بعد"; x.line = g("اختر مقطعًا تحفظه، أو أضف محفوظك السابق في المراجعة", "اختاري مقطعًا تحفظينه، أو أضيفي محفوظك السابق في المراجعة"); return x.button(g("اختر مقطعًا", "اختاري مقطعًا"), "edit") { picking = true } }
        let n: Int = done.count, good: Int = done.filter { $0 == 2 }.count
        var beats: [[Stick]] = []
        for i in 0..<l.count { beats.append(seatOf(i < n ? graded(done[i]) : i == n ? Stick(.lit, 26) : Stick(.rest, 12))) }
        if n < l.count { x.say = "السؤال " + ar(n + 1) + " من " + ar(l.count); return x.groups(beats) }
        x.say = ar(good) + " من " + ar(l.count); x.line = good == l.count ? "محفوظٌ متين، ثبّته الله" : good * 2 >= l.count ? "حسن، وما تعثّر يقوى بالمراجعة" : "لا بأس، المراجعة طريق الثبات"
        return x.groups(beats).button("أسئلةٌ أخرى", "refresh") { turn += 1 }
    }
    private func graded(_ r: Int) -> Stick { r == 2 ? Stick(.done, 20) : r == 1 ? Stick(.done, 10) : Stick(.rest, 8) }
    private func start() async { list = nil; done = []; open = false; bad = ""; if let s = own { list = quizFrom(s, 5); return }; do { list = try await Api.get("/student/quiz")["places"].list.compactMap { $0.span } } catch is CancellationError {} catch { bad = say(error) } }
    private func question(_ x: Span) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            Words(g("اقرأ من حفظك من قوله تعالى", "اقرئي من حفظك من قوله تعالى"), 19, .bold).accessibilityAddTraits(.isHeader)
            OpeningWords(x.from)
            if open {
                HStack { Words(spanText(x), 15, .semibold).frame(maxWidth: .infinity, alignment: .leading); Listen(x, "quiz") }
                Passage(x, 27)
                WorkDeed("أتممتُه") { grade(x, 2) }
                HStack(spacing: 9) { Btn("تعثّرت", .soft) { grade(x, 1) }; Btn("لم أذكره", .soft) { grade(x, 0) } }
            } else { Btn(g("اكشف وتحقّق", "اكشفي وتحقّقي"), icon: "eye") { open = true } }
        }
    }
    /// What he did not remember comes back in tomorrow's review.
    private func grade(_ x: Span, _ r: Int) { Recite.shared.stop(); done.append(r); open = false; if r == 0 { let p = pageOf(x.from); Task { _ = try? await Api.post("/student/reviews", ["from": p, "to": p, "firm": false]) } } }
    private func result(_ l: [Span]) -> some View {
        VStack(spacing: 0) { ForEach(Array(l.enumerated()), id: \.offset) { p in if p.offset > 0 { Sep() }; resultRow(p.element, done[p.offset]) } }
    }
    private func resultRow(_ x: Span, _ r: Int) -> some View { Line(spanText(Span(x.from, x.from)), (QUIZ_GRADE[r] ?? "") + (r == 0 ? "، تعود غدًا" : ""), r == 2 ? "check" : "swap", r == 2) }
}

// ───── His notebook: his sheikh's notes, and his questions with their answers ─────
struct NotebookScreen: View {
    private let url = "/student/notebook"
    @State private var asks = false
    @State private var open = false
    var body: some View {
        Page(url, sky: sky) { Load(url) { d in if asks { questions(d["questions"].list) } else { lessons(d["lessons"].list) } } }
            .task { if Store.shared.data[homeUrl] == nil { await Store.shared.load(homeUrl) } }
            .sheet(isPresented: $open) { QuestionSheet(to: pairs()) { asks = true } }
    }
    private var sky: Low {
        let x: Low = lowOf(url, tall: 48) { d in asks ? asked(d["questions"].list) : written(d["lessons"].list) }
        if x.busy || x.failed { return x }
        return x.choose([(false, "الفوائد"), (true, "أسئلتي")], asks) { asks = $0 }.end("plus", g("اسأل شيخك", "اسألي معلّمتك"), on: !pairs().isEmpty) { open = true }
    }
    private func written(_ l: [J]) -> Low {
        Low(say: l.isEmpty ? "لا فوائد بعد" : manyOf(l.count, "فائدةٌ واحدة", "فائدتان", "فوائد في دفترك", "فائدةً في دفترك", f: true), line: g("ما يكتبه شيخك من فوائد الدرس يبقى لك هنا", "ما تكتبه معلّمتك من فوائد الدرس يبقى لكِ هنا"))
    }
    private func asked(_ l: [J]) -> Low {
        let n: Int = l.filter { !$0["answer"].yes }.count
        let say: String = l.isEmpty ? g("لم تسأل بعد", "لم تسألي بعد") : n == 0 ? g("أُجيبت أسئلتك كلّها", "أُجيبت أسئلتكِ كلّها") : manyOf(n, "سؤالٌ ينتظر الجواب", "سؤالان ينتظران الجواب", "أسئلةٍ تنتظر الجواب", "سؤالًا ينتظر الجواب")
        return Low(say: say, line: g("بينك وبين شيخك وحدكما", "بينكِ وبين معلّمتك وحدكما"))
    }
    @ViewBuilder private func lessons(_ l: [J]) -> some View { if l.isEmpty { Blank("bookmark") } else { ForEach(l.map { Item($0) }) { LessonCard($0.j, listen: true) } } }
    @ViewBuilder private func questions(_ l: [J]) -> some View { if l.isEmpty { Blank("talk") } else { ForEach(l.map { Item($0) }) { question($0.j) } } }
    private func question(_ x: J) -> some View {
        let place: String = x["s"].yes ? "، " + SURAHS[x["s"].i - 1] + " " + ar(x["a"].i) : ""
        return VStack(alignment: .leading, spacing: 9) {
            VStack(alignment: .leading, spacing: 0) { Words(x["body"].s, 16.5, .semibold); Words(day(x["at"].i) + "، " + x["halaqa"].s + place, 14, .regular) }
            if x["answer"].yes { Quote(x["answer"].s) } else { Words("ينتظر الجواب", 13.5, .semibold) }
        }
    }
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
