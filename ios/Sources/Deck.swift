import SwiftUI

// ───── «أنجزها»: everything waiting for a decision, one card at a time, the best answer already chosen ─────
/// `yes` is the suggested answer; `choices` when there are several; `writes` when it wants words. `safe`: may be done with all the others in one touch.
struct Decision: Identifiable {
    struct Choice: Identifiable { let t: String; let job: () async throws -> Void; var id: String { t } }
    let key: String, icon: String, who: String
    let f: Bool
    let sort: String, title: String
    var body: String = ""
    var yes: String = ""
    var act: ((String) async throws -> Void)?
    var no: String = ""
    var deny: (() async throws -> Void)?
    var choices: [Choice] = []
    var writes: String = ""
    var ready: [String] = []
    var href: String = ""
    var safe: Bool = false
    var id: String { key }
    init(_ key: String, _ icon: String, _ who: String, _ f: Bool, _ sort: String, _ title: String) {
        self.key = key; self.icon = icon; self.who = who; self.f = f; self.sort = sort; self.title = title
    }
}
struct Letter { let name: String; let f: Bool; let phone: String; let text: String }
/// The invitation of someone just accepted or added, ready to be sent.
func inviteLetter(_ x: J) -> Letter { Letter(name: x["name"].s, f: x["gender"].s == "f", phone: x["phone"].s, text: inviteText(x)) }

// ───── What waits for the sheikh ─────
@MainActor func sheikhDecisions(_ d: J, _ plans: J?, _ asks: J?, _ now: Int) -> [Decision] {
    var out: [Decision] = []
    let pairs: [J] = d["halaqat"].list
    let f: Bool = Store.shared.me?.f == true
    for h in pairs where !h["swap"].no { out.append(swapDecision(h, f)) }
    let past: [Meet] = agenda(pairs, now - 3 * DAY, now, now, d["met"].list, d["excuses"].list)
    for x in past { if let t = x.met?["unrated"].s, !t.isEmpty { out.append(rateDecision(x, t, f, now)) } }
    let students: [J] = plans?["students"].list ?? []
    for s in students { if let x = planDecision(s, f) { out.append(x) } }
    let questions: [J] = asks?["questions"].list ?? []
    for q in questions where q["answer"].no { out.append(askDecision(q, f, now)) }
    for h in pairs where h["missed"].i >= 2 && !h["student"].no { out.append(missedDecision(h, f)) }
    return out
}
@MainActor private func swapDecision(_ h: J, _ f: Bool) -> Decision {
    let s: J = h["swap"], id: String = s["id"].s
    var x = Decision("sw" + id, "swap", h["student"]["name"].s, f, "يطلب موعدًا آخر", timesText(s["times"].times))
    var t: String = "بدل: " + timesText(h["times"].times)
    if s["note"].yes { t += "\n«" + s["note"].s + "»" }
    x.body = t
    x.yes = "اعتمده"
    x.act = { _ in try await Api.post("/supervisor/swaps/\(id)", ["ok": true]) }
    x.no = "لا يناسبني"
    x.deny = { try await Api.post("/supervisor/swaps/\(id)", ["ok": false]) }
    return x
}
@MainActor private func rateDecision(_ m: Meet, _ turn: String, _ f: Bool, _ now: Int) -> Decision {
    var x = Decision("ra" + turn, "star", m.h["student"]["name"].s, f, "بلا تقدير", "كيف كانت قراءته؟")
    x.body = "لقاء " + whenText(m.at, now)
    for (n, label) in RATES { x.choices.append(Decision.Choice(t: label, job: { try await Api.post("/supervisor/turns/\(turn)", ["rating": n]) })) }
    return x
}
@MainActor private func planDecision(_ s: J, _ f: Bool) -> Decision? {
    guard let next = s["next"].span else { return nil }
    let was: Span? = s["nowReview"].span
    let rev: Span? = s["review"].span ?? was
    let why: String = s["why"].s
    if why == "unread" && next == s["now"].span && rev == was { return nil }
    let k: Kind = kind(s["kind"].s), halaqa: String = s["halaqa"].s
    let sorts: [String: String] = ["new": "أوّل وِردٍ له", "again": "قدّرتَ له «يعيد»، فيعيد وِرده", "forward": "قرأ وِرده، وهذا ما يليه بقدره"]
    var x = Decision("pl" + halaqa, "mushaf", s["name"].s, f, sorts[why] ?? "وِرده القادم", spanText(next))
    if k.review, let rev { x.body = "ومراجعة: " + spanText(rev) } else if let r = RATING[s["last"]["rating"].i] { x.body = "آخر تقدير: " + r }
    x.yes = "اعتمده"
    let one: [String: Any?] = ["halaqa": halaqa, "from": next.from, "to": next.to, "review": k.review ? rev : nil]
    x.act = { _ in try await Api.post("/supervisor/plans", ["list": [one]]) }
    x.href = "/app/plan"
    x.safe = true
    return x
}
@MainActor private func askDecision(_ q: J, _ f: Bool, _ now: Int) -> Decision {
    let id: String = q["id"].s
    var sort: String = "يسألك"
    if q["s"].yes { sort += " عن " + SURAHS[q["s"].i - 1] + " " + ar(q["a"].i) }
    var x = Decision("qu" + id, "talk", q["student"].s, f, sort, q["body"].s)
    x.body = whenText(q["at"].i, now)
    x.yes = "أرسل الجواب"
    x.act = { t in try await Api.post("/supervisor/questions/\(id)/answer", ["answer": t]) }
    x.writes = "جوابك، بقلمك أو بصوتك"
    x.ready = ["سؤالٌ حسن، نناقشه في لقائنا القادم إن شاء الله.", "نعم، وهو الصواب.", "أعد قراءة الموضع، ثم أخبرني بما فهمت."]
    return x
}
@MainActor private func missedDecision(_ h: J, _ f: Bool) -> Decision {
    let id: String = h["id"].s
    var x = Decision("mi" + id, "heart", h["student"]["name"].s, f, "غاب لقاءين متتاليين", "أرسل له كلمةً تعيده؟")
    x.yes = "أرسلها"
    x.act = { t in try await Api.post("/announcements", ["audience": "halaqa", "halaqa": id, "title": "افتقدناك", "body": t]) }
    x.writes = "كلمتك"
    let him: String = "السلام عليكم، افتقدناك في لقاءاتنا، ونسأل الله أن تكون بخير. ننتظرك في موعدك القادم."
    let her: String = "السلام عليكم، افتقدناكِ في لقاءاتنا، ونسأل الله أن تكوني بخير. ننتظركِ في موعدكِ القادم."
    x.ready = [f ? her : him]
    return x
}

// ───── What waits for the manager ─────
/// `mail` collects the invitations to be sent when he is done. `found`: whom a student without a sheikh may be given.
@MainActor func adminDecisions(_ d: J, _ reqs: J?, _ wants: J?, _ found: [String: J], _ mail: @escaping (J) -> Void) -> [Decision] {
    var out: [Decision] = []
    let asked: [J] = reqs?["requests"].list ?? []
    for r in asked { out.append(requestDecision(r, mail)) }
    let wanted: [J] = wants?["wants"].list ?? []
    for w in wanted { if let x = wantDecision(w) { out.append(x) } }
    for u in d["unplaced"].list { if let m = found[u["id"].s] { out.append(unplacedDecision(u, m)) } }
    return out
}
@MainActor private func placeOf(_ s: J, _ kind: String) -> [String: Any?] {
    ["supervisor": s["supervisor"].s, "kind": kind, "duration": s["duration"].i, "times": s["times"].times]
}
@MainActor private func requestDecision(_ r: J, _ mail: @escaping (J) -> Void) -> Decision {
    let id: String = r["id"].s
    let head: String = audience(r["gender"].s, r["child"].yes) + "، يريد " + kind(r["kind"].s).label
    let note: String = r["note"].yes ? "«" + r["note"].s + "»" : ""
    let alone: Bool = r["child"].yes && !r["solo_ok"].yes
    var title: String = alone ? "ينقصه إذن وليّ أمره باللقاء الفرديّ" : "لا شيخ خاليًا في وقته الآن"
    var about: String = note
    var place: [String: Any?] = [:]
    let s: J = r["suggest"]
    if !s.no {
        title = timesText(s["times"].times)
        about = s["fit"].yes ? "يناسب وقته" : "أقرب ما وُجد له"
        about += "، مع " + s["name"].s
        about += "، " + minutes(s["duration"].i)
        if !note.isEmpty { about += "\n" + note }
        place["place"] = placeOf(s, r["kind"].s)
    }
    let body: [String: Any?] = place
    var x = Decision("rq" + id, "inbox", r["name"].s, r["gender"].s == "f", head, title)
    x.body = about
    x.yes = s.no ? "اقبله، ويُوضع لاحقًا" : "اقبله بهذا"
    x.act = { _ in let made = try await Api.post("/admin/requests/\(id)/accept", body); mail(made) }
    x.no = "اعتذر عنه"
    x.deny = { try await Api.post("/admin/requests/\(id)/decline") }
    x.href = "/app/requests"
    x.safe = s["fit"].yes
    return x
}
@MainActor private func wantDecision(_ w: J) -> Decision? {
    let s: J = w["suggest"]
    if s.no { return nil }
    let id: String = w["id"].s
    let sort: String = "يريد " + kind(w["kind"].s).label + " مع شيخه الحاليّ"
    var x = Decision("wa" + id, "plus", w["name"].s, w["gender"].s == "f", sort, timesText(s["times"].times))
    x.body = "مع " + s["name"].s
    x.yes = "ضعه معه"
    var place: [String: Any?] = placeOf(s, w["kind"].s)
    place["student"] = w["student"].s
    let body: [String: Any?] = place
    x.act = { _ in
        try await Api.post("/admin/halaqat", body)
        try await Api.post("/admin/wants/\(id)", ["ok": true])
    }
    x.no = "اعتذر"
    x.deny = { try await Api.post("/admin/wants/\(id)", ["ok": false]) }
    x.safe = s["fit"].yes
    return x
}
@MainActor private func unplacedDecision(_ u: J, _ m: J) -> Decision {
    let id: String = u["id"].s
    var x = Decision("un" + id, "people", u["name"].s, u["gender"].s == "f", "بلا شيخ", timesText(m["times"].times))
    x.body = "عند " + m["name"].s + "، وعنده " + studentsText(m["students"].i)
    x.yes = "ضعه عنده"
    let body: [String: Any?] = ["student": id, "supervisor": m["id"].s, "kind": "hifz", "duration": m["lesson"].i, "times": m["times"].times]
    x.act = { _ in try await Api.post("/admin/halaqat", body) }
    x.href = "/app/people/" + id
    x.safe = m["fit"].yes
    return x
}

// ───── The door to it, on the first page ─────
struct DeckBanner: View {
    let n: Int, sub: String
    init(_ n: Int, _ sub: String) { self.n = n; self.sub = sub }
    var body: some View { if n > 0 { TapCard(pad: 15, act: { Store.shared.go("/app/deck") }) { row } } }
    private var row: some View {
        HStack(spacing: 14) {
            two
            VStack(alignment: .leading, spacing: 1) { Txt(count(n, "قرارٌ جاهز", "قراران جاهزان", "قرارات جاهزة", "قرارًا جاهزًا"), .title); Txt(sub, .caption) }.frame(maxWidth: .infinity, alignment: .leading)
            Icon("next", 18, Green, weight: 2.4).frame(width: 40, height: 40).background(Wash, in: Circle())
        }
    }
    /// Two cards, one behind the other: their places are the same whichever way the page reads.
    private var two: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Tint2).frame(width: 42, height: 50).rotationEffect(.degrees(-9)).offset(x: 9)
            Txt(ar(n), .headline, .white, lines: 1).minimumScaleFactor(0.6).frame(width: 44, height: 52).background(GreenFill, in: shape).soft(14, a: 0.3, blur: 9, y: 4).offset(y: 6)
        }.frame(width: 58, height: 58, alignment: .topLeading).environment(\.layoutDirection, .leftToRight)
    }
}

// ───── The cards on the table ─────
/// What is left of them, and what became of those that are gone.
@MainActor @Observable private final class DeckPile {
    var all: [Decision] = []
    var total = 0
    var did = 0
    var later = 0
    var began = 0
    var ended = 0
    var ready = false
    var failed = false
    var busy = false
    var words = ""
    var sure = false
    var mail: [J] = []
    /// How many of the safe ones are done, while they are being done together; -1 at rest.
    var bulk = -1
    var many = 0
    /// Where the finger has taken the first card, and which way it went: 0 not yet known, 1 sideways, 2 along the card.
    var x: CGFloat = 0
    var way = 0
    var width: CGFloat = 360
    /// A finger that dragged the card did not press the button it began on.
    var pulled = false
    private var sheikh: Bool { Store.shared.me?.sheikh == true }
    private var urls: [String] { sheikh ? ["/supervisor/plans", "/supervisor/questions"] : ["/admin/requests", "/admin/wants"] }
    var resting: Bool { !busy && bulk < 0 }

    func gather() async {
        if ready { return }
        failed = false
        let s = Store.shared
        if s.kept(s.home) == nil { await s.load(s.home) }
        guard let d = s.kept(s.home) else { failed = true; return }
        for u in urls where s.data[u] == nil { await s.load(u) }
        let one: J? = s.data[urls[0]], two: J? = s.data[urls[1]]
        if sheikh { all = sheikhDecisions(d, one, two, nowMs()) } else {
            let found: [String: J] = await matches(d["unplaced"].list)
            if Task.isCancelled || ready { return }
            all = adminDecisions(d, one, two, found) { [weak self] made in self?.mail.append(made) }
        }
        total = all.count; began = nowMs(); lay(); ready = true
    }
    /// Whom each student without a sheikh may be given: the first who is of the right kind and has room.
    private func matches(_ l: [J]) async -> [String: J] {
        var out: [String: J] = [:]
        for u in l.prefix(8) {
            let id: String = u["id"].s
            guard let r = try? await Api.get("/admin/match?student=\(id)&kind=hifz"), r["guardian"].yes else { continue }
            let fit: [J] = r["sheikhs"].list.filter { !$0["other"].yes && !$0["times"].list.isEmpty }
            if let m = fit.first { out[id] = m }
        }
        return out
    }
    /// The next card is dealt with its own words ready.
    private func lay() { words = all.first?.ready.first ?? ""; sure = false; x = 0; way = 0 }
    private func over() {
        if !all.isEmpty { return }
        ended = nowMs(); refresh()
    }
    func refresh() { let s = Store.shared; for u in [s.home] + urls { s.refresh(u) } }

    func yes(_ q: Decision) { guard let act = q.act else { return }; let t: String = words; run { try await act(t) } }
    func no(_ q: Decision) { guard let deny = q.deny else { return }; if sure { run(deny) } else { sure = true } }
    func run(_ job: @escaping () async throws -> Void) {
        if !resting { return }
        busy = true
        Task {
            do { try await job(); did += 1; await away(1500) } catch { Store.shared.fail(error); back() }
            busy = false
        }
    }
    func postpone() {
        if !resting { return }
        busy = true; later += 1
        Task { await away(-1500); busy = false }
    }
    private func away(_ to: CGFloat) async {
        guard let key = all.first?.key else { return }
        withAnimation(.easeIn(duration: 0.23)) { x = to }
        try? await Task.sleep(for: .milliseconds(240))
        all.removeAll { $0.key == key }
        lay(); over()
    }
    func back() { way = 0; withAnimation(.spring(duration: 0.42, bounce: 0.35)) { x = 0 } }
    func touched(_ act: () -> Void) { if !pulled { act() } }
    func moved(_ t: CGSize) {
        if !resting { return }
        if way == 0 { way = abs(t.width) > abs(t.height) ? 1 : 2 }
        if way == 1 { pulled = true; x = t.width }
    }
    /// The finger left, or the phone took it away: a card that was not decided goes back to its place.
    func released() {
        if pulled { Task { try? await Task.sleep(for: .milliseconds(150)); pulled = false } }
        if !resting { return }
        if x == 0 { way = 0 } else { back() }
    }
    /// To the right it is accepted, to the left it waits.
    func dropped(_ to: CGFloat) {
        guard resting, way == 1, let q = all.first else { return }
        let far: CGFloat = width * 0.32
        if to > far && q.act != nil && q.writes.isEmpty && q.choices.isEmpty { yes(q) } else if to < -far { postpone() } else { back() }
    }
    /// All that is safe, one after another; what fails stays on the table.
    func sweep() {
        let l: [Decision] = all.filter { $0.safe }
        if !resting || l.isEmpty { return }
        many = l.count; bulk = 0
        Task {
            for q in l {
                do { try await q.act?(""); did += 1; all.removeAll { $0.key == q.key } } catch { let t: String = q.who + ": " + say(error); Store.shared.tell(t, true) }
                bulk += 1
            }
            bulk = -1; lay(); over()
        }
    }
}

struct DeckScreen: View {
    @State private var p = DeckPile()
    @State private var turn = 0
    @State private var post = false
    var body: some View {
        ZStack {
            if p.failed { Page { Card { Nothing("refresh", sayCode("offline")); Btn("أعد المحاولة", .soft) { turn += 1 } } } }
            else if !p.ready { Page { Wait() } }
            else if p.all.isEmpty { DeckEnd(p: p) { post = true } }
            else { DeckTable(p: p) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).foregroundStyle(Purple)
        .task(id: turn) { await p.gather() }
        .onDisappear { if p.did > 0 { p.refresh() } }
        .sheet(isPresented: $post, onDismiss: sent) { Courier(title: "أرسل دعواتهم", letters: p.mail.map { inviteLetter($0) }, close: { post = false }) }
    }
    private func sent() { p.mail = []; Store.shared.stepBack() }
}
private struct DeckTable: View {
    struct Laid: Identifiable { let i: Int; let q: Decision; var id: String { q.key } }
    let p: DeckPile
    private var laid: [Laid] {
        var out: [Laid] = []
        for (i, q) in p.all.prefix(3).enumerated() { out.insert(Laid(i: i, q: q), at: 0) }
        return out
    }
    var body: some View {
        VStack(spacing: 13) {
            progress
            together
            GeometryReader { b in table(b.size) }
            Txt("اسحب البطاقة يمينًا لتعتمد، ويسارًا لتؤجّل", .tiny, center: true)
        }.padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 8).frame(maxWidth: 720)
    }
    private var progress: some View {
        let gone: Int = p.total - p.all.count
        return HStack(spacing: 11) { Meter(Double(gone) / Double(max(1, p.total))); Txt(ar(gone + 1) + " من " + ar(p.total), .small).fixedSize() }
    }
    @ViewBuilder private var together: some View {
        let safe: Int = p.all.filter { $0.safe }.count
        if p.bulk >= 0 { Card { Txt("ننفّذ… " + ar(p.bulk) + " من " + ar(p.many), .medium); Meter(Double(p.bulk) / Double(max(1, p.many))) } }
        else if safe > 2 { Btn("نفّذ المقترح كلّه، " + count(safe, "قرار", "قراران", "قرارات", "قرارًا"), .soft, icon: "bolt", small: true, on: !p.busy) { p.sweep() } }
    }
    /// Right is right and left is left here, though the page reads from the right.
    private func table(_ size: CGSize) -> some View {
        ZStack(alignment: .top) { ForEach(laid) { x in DeckCard(p: p, q: x.q, i: x.i, size: size) } }
            .frame(width: size.width, height: size.height, alignment: .top)
            .environment(\.layoutDirection, .leftToRight)
            .onAppear { p.width = size.width }
    }
}
private struct DeckCard: View {
    let p: DeckPile, q: Decision, i: Int, size: CGSize
    @GestureState private var held = false
    /// The nearer the first card is to leaving, the nearer those behind it come.
    private var near: CGFloat { min(1, abs(p.x) / 700) }
    private var depth: CGFloat { i == 0 ? 0 : CGFloat(i) - near }
    private var turned: Double { i == 0 ? Double(p.x) / 60 : 0 }
    private var tall: CGFloat { size.height * 0.94 }
    private var pale: Double { i < 2 ? 1 : 0.7 + 0.3 * Double(near) }
    /// The next one's buttons are in their place already, and come to light as the first card leaves.
    private var shown: Double { i == 0 ? 1 : (i == 1 ? Double(near) : 0) }
    var body: some View {
        face
            .frame(width: size.width, height: tall)
            .environment(\.layoutDirection, .rightToLeft)
            .scaleEffect(1 - depth * 0.05)
            .rotationEffect(.degrees(turned))
            .offset(x: i == 0 ? p.x : 0, y: depth * 27)
            .opacity(pale)
            .zIndex(Double(3 - i))
            .allowsHitTesting(i == 0)
            .simultaneousGesture(pull, including: i == 0 ? .all : .subviews)
            .onChange(of: held) { _, on in if !on { p.released() } }
    }
    private var pull: some Gesture {
        DragGesture(minimumDistance: 14, coordinateSpace: .global)
            .updating($held) { _, s, _ in s = true }
            .onChanged { v in p.moved(v.translation) }
            .onEnded { v in p.dropped(v.translation.width) }
    }
    private var face: some View {
        let shape = RoundedRectangle(cornerRadius: 34, style: .continuous)
        return ScrollView {
            VStack(spacing: 14) {
                portrait
                VStack(spacing: 1) { Txt(q.who, .headlineM, center: true); Txt(q.sort, center: true) }
                matter
                DeckActs(p: p, q: q, front: i == 0).opacity(shown).accessibilityHidden(i != 0)
            }.padding(22).frame(maxWidth: .infinity, minHeight: tall)
        }
        .scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden).scrollDisabled(p.way == 1).scrollDismissesKeyboard(.interactively)
        .background(Paper).clipShape(shape).overlay { shape.stroke(Hair, lineWidth: 1) }.soft(34, a: 0.2)
    }
    private var portrait: some View {
        Ava(q.who, q.f, 92).overlay(alignment: .bottomLeading) {
            Icon(q.icon, 18, Green).frame(width: 30, height: 30).background(Wash, in: Circle()).padding(3).background(Paper, in: Circle())
        }
    }
    private var matter: some View {
        Button { p.touched { if !q.href.isEmpty { buzz(); Store.shared.go(q.href) } } } label: {
            VStack(spacing: 5) { Txt(q.title, .headline, center: true); if !q.body.isEmpty { Txt(q.body, center: true) } }
                .padding(18).frame(maxWidth: .infinity).background(Tint, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        }.buttonStyle(.plain)
    }
}
private struct DeckActs: View {
    let p: DeckPile, q: Decision, front: Bool
    /// What is said of the first card is not said of the one behind it.
    private var rest: Bool { !front || p.resting }
    private var busy: Bool { front && p.busy }
    private var sure: Bool { front && p.sure }
    private var words: String { front ? p.words : q.ready.first ?? "" }
    private var written: Bool { q.writes.isEmpty || !words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var body: some View {
        VStack(spacing: 13) {
            if !q.writes.isEmpty { writing }
            if !q.choices.isEmpty { choices } else if q.act != nil { Btn(busy ? "لحظة…" : q.yes, .go, icon: "check", on: rest && written) { p.touched { p.yes(q) } } }
            HStack(spacing: 9) {
                Btn("لاحقًا", .light, small: true, on: rest) { p.touched { p.postpone() } }
                if q.deny != nil { Btn(sure ? "أكّد: " + q.no : q.no, sure ? .main : .light, small: true, on: rest) { p.touched { p.no(q) } } }
            }
        }
    }
    private func write(_ t: String) { if front { p.words = t } }
    @ViewBuilder private var writing: some View {
        Field(q.writes, Binding<String>(get: { words }, set: { write($0) }), max: 600, lines: 3)
        if q.ready.count > 1 { Wrap { ForEach(q.ready, id: \.self) { t in Chip(brief(t), words == t) { write(t) } } } }
    }
    private func brief(_ t: String) -> String { t.count > 26 ? String(t.prefix(26)) + "…" : t }
    private var choices: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible())], spacing: 9) {
            ForEach(q.choices) { c in Btn(c.t, c.t == RATING[4] ? .go : .soft, on: rest) { p.touched { p.run(c.job) } } }
        }
    }
}
private struct DeckEnd: View {
    let p: DeckPile
    let post: () -> Void
    private var title: String {
        if p.total == 0 { return "لا شيء ينتظرك" }
        if p.did == 0 { return "تركتها لوقتٍ آخر" }
        return "أنجزت " + count(p.did, "قرارًا واحدًا", "قرارين", "قرارات", "قرارًا")
    }
    private var sub: String {
        if p.did == 0 { return "حين يجدّ ما يحتاج قرارك تجده هنا." }
        var t: String = "في " + stopwatch(max(0, p.ended - p.began))
        if p.later > 0 { t += "، وبقي " + ar(p.later) + " لوقتٍ آخر" } else { t += "، ولم يبق شيء" }
        return t
    }
    private var home: String { Store.shared.me?.admin == true ? "إلى نظرتي" : "إلى يومي" }
    var body: some View {
        Page {
            Hero {
                VStack(spacing: 12) {
                    Joy { DoneMark(108).frame(width: 180, height: 180) }
                    Txt(title, .headlineM, center: true)
                    Txt(sub, center: true)
                    if !p.mail.isEmpty { Btn("أرسل " + count(p.mail.count, "الدعوة", "الدعوتين", "دعوات", "دعوة"), .go, icon: "send", act: post) }
                    Btn(home, p.mail.isEmpty ? .go : .light) { Store.shared.stepBack() }
                }.frame(maxWidth: .infinity)
            }.padding(.top, 18)
        }
    }
}

// ───── Letters one after another ─────
/// A touch opens WhatsApp with the words written, and back here the next one is ready. It is the inside of a sheet.
struct Courier: View {
    let title: String
    let letters: [Letter]
    let close: () -> Void
    @State private var i = 0
    var body: some View {
        SheetBox(title, "تُكتب الرسالة عنك، وتضغط أنت «إرسال» في واتساب") {
            if letters.count > 1 { progress }
            if i < letters.count { page(letters[i]) } else { end }
        }.interactiveDismissDisabled(i < letters.count)
    }
    private var progress: some View {
        let n: Int = min(letters.count, i + 1)
        return HStack(spacing: 11) { Meter(Double(i) / Double(letters.count)); Txt(ar(n) + " من " + ar(letters.count), .small).fixedSize() }
    }
    @ViewBuilder private var end: some View {
        VStack(spacing: 10) { Joy { DoneMark(84).frame(width: 130, height: 130) }; Txt("فُتحت لك كلّها", .title, center: true) }.frame(maxWidth: .infinity)
        Btn("تمّ", .go, act: close)
    }
    private func next() { withAnimation(.easeOut(duration: 0.2)) { i += 1 } }
    private func send(_ x: Letter) { if x.phone.isEmpty { share(x.text) } else { whatsapp(x.phone, x.text) }; next() }
    @ViewBuilder private func page(_ x: Letter) -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 24, bottomLeadingRadius: 24, bottomTrailingRadius: 8, topTrailingRadius: 24, style: .continuous)
        let label: String = x.phone.isEmpty ? "أرسلها" : "أرسلها إلى " + callName(x.name) + " على واتساب"
        Line(x.name, x.phone.isEmpty ? "لا رقم له، فاختر كيف ترسلها" : x.phone, ava: x.name, f: x.f)
        Txt(x.text).padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Wash, in: shape)
        Btn(label, .go, icon: "send") { send(x) }
        HStack(spacing: 9) { Btn("انسخها", .soft, icon: "copy", small: true) { copyText(x.text) }; Btn("تخطَّه", .soft, small: true) { next() } }
    }
}
