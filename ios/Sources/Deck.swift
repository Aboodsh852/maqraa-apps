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
    var x = Decision("sw" + id, "swap", h["student"]["name"].s, f, fem(f, "يطلب موعدًا آخر", "تطلب موعدًا آخر"), timesText(s["times"].times))
    var t: String = "بدل: " + timesText(h["times"].times)
    if s["note"].yes { t += "\n«" + s["note"].s + "»" }
    x.body = t
    x.yes = fem(f, "اعتمده", "اعتمديه")
    x.act = { _ in try await Api.post("/supervisor/swaps/\(id)", ["ok": true]) }
    x.no = "لا يناسبني"
    x.deny = { try await Api.post("/supervisor/swaps/\(id)", ["ok": false]) }
    return x
}
@MainActor private func rateDecision(_ m: Meet, _ turn: String, _ f: Bool, _ now: Int) -> Decision {
    var x = Decision("ra" + turn, "star", m.h["student"]["name"].s, f, "بلا تقدير", fem(f, "كيف كانت قراءته؟", "كيف كانت قراءتها؟"))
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
    let his: [String: String] = ["new": "أوّل وِردٍ له", "again": "قدّرتَ له «يعيد»، فيعيد وِرده", "forward": "قرأ وِرده، وهذا ما يليه بقدره"]
    let hers: [String: String] = ["new": "أوّل وِردٍ لها", "again": "قدّرتِ لها «تعيد»، فتعيد وِردها", "forward": "قرأت وِردها، وهذا ما يليه بقدرها"]
    let sorts: [String: String] = f ? hers : his
    var x = Decision("pl" + halaqa, "mushaf", s["name"].s, f, sorts[why] ?? fem(f, "وِرده القادم", "وِردها القادم"), spanText(next))
    if k.review, let rev { x.body = "ومراجعة: " + spanText(rev) } else if let r = RATING[s["last"]["rating"].i] { x.body = "آخر تقدير: " + r }
    x.yes = fem(f, "اعتمده", "اعتمديه")
    let one: [String: Any?] = ["halaqa": halaqa, "from": next.from, "to": next.to, "review": k.review ? rev : nil]
    x.act = { _ in try await Api.post("/supervisor/plans", ["list": [one]]) }
    x.href = "/app/plan"
    x.safe = true
    return x
}
@MainActor private func askDecision(_ q: J, _ f: Bool, _ now: Int) -> Decision {
    let id: String = q["id"].s
    var sort: String = fem(f, "يسألك", "تسألك")
    if q["s"].yes { sort += " عن " + SURAHS[q["s"].i - 1] + " " + ar(q["a"].i) }
    var x = Decision("qu" + id, "talk", q["student"].s, f, sort, q["body"].s)
    x.body = whenText(q["at"].i, now)
    x.yes = fem(f, "أرسل الجواب", "أرسلي الجواب")
    x.act = { t in try await Api.post("/supervisor/questions/\(id)/answer", ["answer": t]) }
    x.writes = "جوابك، بقلمك أو بصوتك"
    x.ready = ["سؤالٌ حسن، نناقشه في لقائنا القادم إن شاء الله.", "نعم، وهو الصواب.", fem(f, "أعد قراءة الموضع، ثم أخبرني بما فهمت.", "أعيدي قراءة الموضع، ثم أخبريني بما فهمتِ.")]
    return x
}
@MainActor private func missedDecision(_ h: J, _ f: Bool) -> Decision {
    let id: String = h["id"].s
    var x = Decision("mi" + id, "heart", h["student"]["name"].s, f, fem(f, "غاب لقاءين متتاليين", "غابت لقاءين متتاليين"), fem(f, "أرسل له كلمةً تعيده؟", "أرسلي لها كلمةً تعيدها؟"))
    x.yes = fem(f, "أرسلها", "أرسليها")
    x.act = { t in try await Api.post("/announcements", ["audience": "halaqa", "halaqa": id, "title": fem(f, "افتقدناك", "افتقدناكِ"), "body": t]) }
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
    let f: Bool = r["gender"].s == "f"
    let head: String = audience(r["gender"].s, r["child"].yes) + fem(f, "، يريد ", "، تريد ") + kind(r["kind"].s).label
    let note: String = r["note"].yes ? "«" + r["note"].s + "»" : ""
    let alone: Bool = r["child"].yes && !r["solo_ok"].yes
    let lacks: String = fem(f, "ينقصه إذن وليّ أمره باللقاء الفرديّ", "ينقصها إذن وليّ أمرها باللقاء الفرديّ")
    var title: String = alone ? lacks : fem(f, "لا شيخ خاليًا في وقته الآن", "لا شيخة خاليةً في وقتها الآن")
    var about: String = note
    var place: [String: Any?] = [:]
    let s: J = r["suggest"]
    if !s.no {
        title = timesText(s["times"].times)
        about = s["fit"].yes ? fem(f, "يناسب وقته", "يناسب وقتها") : fem(f, "أقرب ما وُجد له", "أقرب ما وُجد لها")
        about += "، مع " + s["name"].s
        about += "، " + minutes(s["duration"].i)
        if !note.isEmpty { about += "\n" + note }
        place["place"] = placeOf(s, r["kind"].s)
    }
    let body: [String: Any?] = place
    var x = Decision("rq" + id, "inbox", r["name"].s, f, head, title)
    x.body = about
    x.yes = s.no ? fem(f, "اقبله، ويُوضع لاحقًا", "اقبلها، وتُوضع لاحقًا") : fem(f, "اقبله بهذا", "اقبلها بهذا")
    x.act = { _ in let made = try await Api.post("/admin/requests/\(id)/accept", body); mail(made) }
    x.no = fem(f, "اعتذر عنه", "اعتذر عنها")
    x.deny = { try await Api.post("/admin/requests/\(id)/decline") }
    x.href = "/app/requests"
    x.safe = s["fit"].yes
    return x
}
@MainActor private func wantDecision(_ w: J) -> Decision? {
    let s: J = w["suggest"]
    if s.no { return nil }
    let id: String = w["id"].s, f: Bool = w["gender"].s == "f"
    let sort: String = fem(f, "يريد ", "تريد ") + kind(w["kind"].s).label + fem(f, " مع شيخه الحاليّ", " مع معلّمتها")
    var x = Decision("wa" + id, "plus", w["name"].s, f, sort, timesText(s["times"].times))
    x.body = "مع " + s["name"].s
    x.yes = fem(f, "ضعه معه", "ضعها معها")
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
    let id: String = u["id"].s, f: Bool = u["gender"].s == "f"
    var x = Decision("un" + id, "people", u["name"].s, f, fem(f, "بلا شيخ", "بلا شيخة"), timesText(m["times"].times))
    x.body = "عند " + m["name"].s + fem(f, "، وعنده ", "، وعندها ") + studentsText(m["students"].i, f)
    x.yes = fem(f, "ضعه عنده", "ضعها عندها")
    let body: [String: Any?] = ["student": id, "supervisor": m["id"].s, "kind": "hifz", "duration": m["lesson"].i, "times": m["times"].times]
    x.act = { _ in try await Api.post("/admin/halaqat", body) }
    x.href = "/app/people/" + id
    x.safe = m["fit"].yes
    return x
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
    /// How many decisions he has ever taken here: the swipe is explained for the first three alone.
    var hints: Int = UserDefaults.standard.integer(forKey: "deckhints")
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
        if hints < 3 { hints += 1; UserDefaults.standard.set(hints, forKey: "deckhints") }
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
    private var waits: Low { var x = Low(); x.high = 30; x.tall = 92; return x }
    private var bad: Low { Low(say: "تعذّر الاتصال", line: sayCode("offline"), failed: true).button(g("أعد المحاولة", "أعيدي المحاولة"), "refresh") { turn += 1 } }
    var body: some View {
        ZStack {
            if p.failed { Page(sky: bad) { EmptyView() } }
            else if !p.ready { Page(sky: waits) { Wait() } }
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
/// On a little phone the face and the words are smaller, so that the decision itself is seen whole.
@MainActor private var tiny: Bool { UIScreen.main.bounds.height < 700 }
/// The white page itself is the decision: its sky counts them, and behind its shoulders the next one's are seen.
private struct DeckTable: View {
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.colorScheme) private var scheme
    @State private var slide = LowSlide()
    struct Laid: Identifiable { let i: Int; let q: Decision; var id: String { q.key } }
    let p: DeckPile
    private let wear = Wear(href: "/app/deck", root: false, alone: true)
    private var hour: SkyHour { _ = Store.shared.tick; return SkyHour.now(scheme == .dark) }
    private var gone: Int { p.total - p.all.count }
    private var laid: [Laid] {
        var out: [Laid] = []
        for (i, q) in p.all.prefix(2).enumerated() { out.insert(Laid(i: i, q: q), at: 0) }
        return out
    }
    private var low: Low {
        let from: Int = max(0, gone - 9), to: Int = min(p.total, from + 16)
        var l: [[Stick]] = []
        for i in from..<max(from, to) {
            let b: Stick = i < gone ? Stick(.done, 14) : i == gone ? Stick(.lit, 26) : Stick(.rest, 12)
            l.append(seatOf(b))
        }
        var x: Low = Low().groups(l)
        x.tall = tiny ? 72 : 92; x.tally = ar(gone + 1) + " من " + ar(p.total)
        return x
    }
    var body: some View {
        GeometryReader { g in
            let x: Low = low, m: LowPlan = LowPlan.of(g.size, g.safeAreaInsets, type, x, lowNote(Store.shared.home)), top: CGFloat = max(0, m.S - m.T), high: CGFloat = max(200, g.size.height - top + m.B)
            table(m, high, g.safeAreaInsets.bottom > 100).padding(.top, top)
                .frame(width: m.W, height: g.size.height, alignment: .top)
                .background(alignment: .top) { LowBack(p: m, hour: hour, slide: slide).frame(width: m.W, height: m.H, alignment: .top).ignoresSafeArea() }
                .overlay(alignment: .top) { above(m, x).frame(width: m.W, height: m.H, alignment: .top).ignoresSafeArea() }
                .onChange(of: m.W, initial: true) { _, w in p.width = w }
        }.onAppear { Sight.shared.sky(wear.href, true, "") }
    }
    private func above(_ m: LowPlan, _ x: Low) -> some View {
        ZStack(alignment: .top) {
            if m.living, let v = x.living { v.frame(width: m.col, height: m.high).padding(.top, m.livingTop) }
            LowBar(p: m, low: x, name: titleOf(wear.href), note: m.noteHigh > 0 ? lowNote(Store.shared.home) : "", wear: wear, slide: slide, asking: false)
        }
    }
    /// Right is right and left is left here, though the page reads from the right.
    private func table(_ m: LowPlan, _ high: CGFloat, _ typing: Bool) -> some View {
        ZStack(alignment: .top) { ForEach(laid) { x in DeckCard(p: p, q: x.q, i: x.i, m: m, high: high, typing: typing) } }
            .frame(width: m.W, height: high, alignment: .top).environment(\.layoutDirection, .leftToRight)
    }
}
private struct DeckCard: View {
    let p: DeckPile, q: Decision, i: Int, m: LowPlan, high: CGFloat
    /// The keyboard takes half the screen: only the field and its button stay over it.
    let typing: Bool
    @GestureState private var held = false
    /// The nearer the first is to leaving, the nearer the one behind it comes, and the clearer.
    private var near: CGFloat { min(1, abs(p.x) / 700) }
    private var depth: CGFloat { i == 0 ? 0 : 1 - near }
    private var turned: Double { i == 0 ? Double(p.x) / 70 : 0 }
    var body: some View {
        face
            .environment(\.layoutDirection, .rightToLeft)
            .scaleEffect(1 - depth * 0.1, anchor: .top)
            .rotationEffect(.degrees(turned), anchor: .bottom)
            .offset(x: i == 0 ? p.x : 0, y: -13 * depth)
            .zIndex(Double(3 - i)).allowsHitTesting(i == 0).accessibilityHidden(i != 0)
            .simultaneousGesture(pull, including: i == 0 ? .all : .subviews)
            .onChange(of: held) { _, on in if !on { p.released() } }
    }
    private var pull: some Gesture {
        DragGesture(minimumDistance: 14, coordinateSpace: .global)
            .updating($held) { _, s, _ in s = true }
            .onChanged { v in p.moved(v.translation) }
            .onEnded { v in p.dropped(v.translation.width) }
    }
    private var shown: Double { i == 0 ? 1 : Double(near) }
    private var face: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 18) { who; matter; DeckWords(p: p, q: q, front: i == 0) }.padding(.top, tiny ? 42 : 56).padding(.bottom, 22).frame(width: m.col).frame(maxWidth: .infinity)
            }.scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden).scrollDisabled(p.way == 1).scrollDismissesKeyboard(.interactively)
                .overlay(alignment: .bottom) { LinearGradient(colors: [SheetPaper.opacity(0), SheetPaper], startPoint: .top, endPoint: .bottom).frame(height: 20).allowsHitTesting(false) } // it goes under the foot, and is not cut there
            DeckActs(p: p, q: q, front: i == 0, typing: typing).frame(width: m.col).padding(.top, 6).padding(.bottom, max(12, m.B))
        }
        .opacity(shown).frame(width: m.W, height: high).clipShape(Seam(d: m.D))
        .background { SheetBack(d: m.D).opacity(1 - 0.55 * Double(depth)) }
        .overlay(alignment: .top) { ZStack { SeatFace(name: q.who, f: q.f, sign: q.icon, size: tiny ? 72 : 92) }.opacity(shown).alignmentGuide(.top) { (d: ViewDimensions) -> CGFloat in d.height / 2 } }
    }
    private var who: some View { VStack(spacing: 1) { Words(q.who, tiny ? 22 : 28, .bold, center: true).accessibilityAddTraits(.isHeader); Words(q.sort, 15, .regular, center: true) }.accessibilityElement(children: .combine) }
    private var matter: some View {
        VStack(spacing: 6) {
            Words(q.title, q.title.count > 60 ? 20 : tiny ? 22 : 26, .bold, center: true)
            if !q.body.isEmpty { Words(q.body, 15.5, .regular, center: true) }
            if !q.href.isEmpty { InkLink("التفاصيل", "next") { p.touched { Store.shared.go(q.href) } } }
        }.frame(maxWidth: .infinity)
    }
}
/// What he writes, or how he rates: above the foot, so that the foot keeps its place.
private struct DeckWords: View {
    let p: DeckPile, q: Decision, front: Bool
    private var rest: Bool { !front || p.resting }
    private var words: String { front ? p.words : q.ready.first ?? "" }
    private func write(_ t: String) { if front { p.words = t } }
    private func brief(_ t: String) -> String { t.count > 26 ? String(t.prefix(26)) + "…" : t }
    var body: some View {
        if !q.writes.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Field(q.writes, Binding<String>(get: { words }, set: { write($0) }), max: 600, lines: 3)
                if q.ready.count > 1 { Wrap { ForEach(q.ready, id: \.self) { t in Chip(brief(t), words == t) { write(t) } } } }
            }
        }
        if !q.choices.isEmpty {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible())], spacing: 9) { ForEach(q.choices) { c in Btn(c.t, .soft, on: rest) { p.touched { p.run(c.job) } } } }
        }
    }
}
/// Always in the same place: the deed, what puts it off, and what does all that is safe at once.
private struct DeckActs: View {
    @Environment(\.dynamicTypeSize) private var type
    let p: DeckPile, q: Decision, front: Bool, typing: Bool
    /// The swipe is explained for the first three alone, and where there is room for it.
    private var told: Bool { p.hints < 3 && !typing && !(tiny && type > .xLarge) }
    /// What is said of the first card is not said of the one behind it.
    private var rest: Bool { !front || p.resting }
    private var busy: Bool { front && p.busy }
    private var sure: Bool { front && p.sure }
    private var written: Bool { q.writes.isEmpty || !(front ? p.words : q.ready.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var safe: Int { p.all.filter { $0.safe }.count }
    var body: some View {
        VStack(spacing: 10) {
            if p.bulk >= 0 { VStack(spacing: 8) { Words("ننفّذ… " + ar(p.bulk) + " من " + ar(p.many), 15, .semibold); Meter(Double(p.bulk) / Double(max(1, p.many))) }.padding(.vertical, 12) }
            else {
                if told { Words(g("اسحب البطاقة يمينًا لتعتمد، ويسارًا لتؤجّل", "اسحبي البطاقة يمينًا لتعتمدي، ويسارًا لتؤجّلي"), 13, .regular, center: true) }
                if q.choices.isEmpty && q.act != nil { SeamBtn(busy ? "لحظة…" : q.yes, "check", wide: true) { p.touched { p.yes(q) } }.disabled(!(rest && written)).opacity(rest && written ? 1 : 0.6) }
                if !typing {
                    HStack(spacing: 10) {
                        Btn("لاحقًا", .line, small: true, on: rest) { p.touched { p.postpone() } }
                        if q.deny != nil { Btn(sure ? g("أكّد: ", "أكّدي: ") + q.no : q.no, sure ? .main : .line, small: true, on: rest) { p.touched { p.no(q) } } }
                    }
                }
                if safe > 2 && !typing { InkLink(g("نفّذ", "نفّذي") + " المقترح كلّه، " + count(safe, "قرار", "قراران", "قرارات", "قرارًا"), "bolt", on: rest) { p.touched { p.sweep() } } }
            }
        }.frame(maxWidth: .infinity)
    }
}
private struct DeckEnd: View {
    let p: DeckPile
    let post: () -> Void
    private var title: String {
        if p.total == 0 { return "لا شيء ينتظرك" }
        if p.did == 0 { return g("تركتها لوقتٍ آخر", "تركتِها لوقتٍ آخر") }
        return g("أنجزتَ ", "أنجزتِ ") + manyOf(p.did, "قرارًا واحدًا", "قرارين", "قرارات", "قرارًا")
    }
    private var sub: String {
        if p.did == 0 { return "حين يجدّ ما يحتاج قرارك تجده هنا" }
        var t: String = "في " + stopwatch(max(0, p.ended - p.began))
        if p.later > 0 { t += "، وبقي " + ar(p.later) + " لوقتٍ آخر" } else { t += "، ولم يبق شيء" }
        return t
    }
    private var home: String { Store.shared.me?.admin == true ? "إلى نظرتي" : "إلى يومي" }
    private var sky: Low {
        let x = Low(say: title, line: sub)
        if p.mail.isEmpty { return x.button(home, "check") { Store.shared.stepBack() } }
        return x.button("أرسل " + count(p.mail.count, "الدعوة", "الدعوتين", "دعوات", "دعوة"), "send", act: post)
    }
    var body: some View {
        Page(sky: sky) {
            VStack(spacing: 16) { Joy { DoneMark(120).frame(width: 190, height: 190) }; if !p.mail.isEmpty { InkLink(home) { Store.shared.stepBack() } } }.frame(maxWidth: .infinity).padding(.top, 10)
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
