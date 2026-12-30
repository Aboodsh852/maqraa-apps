import SwiftUI
import UIKit

// ───── Small things these pages share ─────
/// The drawings' own lights: the same by day and by night.
enum Tones {
    private static func of(_ v: UInt32) -> Color {
        let r = Double(v >> 16 & 255) / 255
        let g = Double(v >> 8 & 255) / 255
        let b = Double(v & 255) / 255
        return Color(.sRGB, red: r, green: g, blue: b)
    }
    static let mint: Color = of(0x93D477)
    static let pale: Color = of(0xB7E3A2)
    static let leaf: Color = of(0xB7DDA6)
    static let lilac: Color = of(0xC9BDF2)
    static let violet: Color = of(0x8E81DA)
    static let ink: Color = of(0x4A3E97)
    static let sprout: Color = of(0xB4DBA3)
    static let moss: Color = of(0x3F7A2E)
}
/// Whatever is in front now: the sheet above, if one is open.
@MainActor func frontController() -> UIViewController? {
    let scenes: [UIWindowScene] = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    var c: UIViewController? = scenes.compactMap { $0.keyWindow }.first?.rootViewController
    while let n = c?.presentedViewController { c = n }
    return c
}
/// A daily reminder rings only when the phone may ring: asked at the moment he asks for one.
@MainActor func wantBell() { Task { if await Notify.allowed() { return }; _ = await Notify.ask() } }

// ───── What was done today by the student's own hand, kept on the phone and forgotten tomorrow ─────
@MainActor @Observable private final class TodayTurn {
    static let shared = TodayTurn()
    var n = 0
}
@MainActor enum Today {
    private static let name = "today"
    private static func all() -> Set<String> {
        let day: String = "d" + String(amman(nowMs()))
        let kept: [String] = UserDefaults.standard.stringArray(forKey: name) ?? []
        if kept.contains(day) { return Set(kept) }
        return Set([day])
    }
    static func has(_ k: String) -> Bool { _ = TodayTurn.shared.n; return all().contains(k) }
    static func put(_ k: String) { keep(k); TodayTurn.shared.n += 1 }
    /// Kept without waking the screens: it is said while one of them is being drawn.
    fileprivate static func keep(_ k: String) {
        var l: Set<String> = all()
        if l.contains(k) { return }
        l.insert(k)
        UserDefaults.standard.set(Array(l), forKey: name)
    }
}

// ───── The day as one path ─────
struct Step: Identifiable {
    let key: String, t: String, sub: String, icon: String
    let done: Bool
    let minutes: Int
    let end: String
    var id: String { key }
    init(_ key: String, _ t: String, _ sub: String, _ icon: String, _ done: Bool, _ minutes: Int, _ end: String = "") {
        self.key = key; self.t = t; self.sub = sub; self.icon = icon; self.done = done; self.minutes = minutes; self.end = end
    }
}
/// What the day asks of him, in the order that serves memory: what slipped, what is due, the new, then from memory.
@MainActor func stepsOf(_ d: J, _ p: J?) -> [Step] {
    var out: [Step] = []
    let pairs: [J] = d["halaqat"].list
    let words: Int = d["words"].i
    let due: [J] = p?["hifz"]["queue"].list ?? []
    if words > 0 { Today.keep("has:words") }
    if !due.isEmpty { Today.keep("has:review") }
    if words > 0 || Today.has("has:words") {
        let sub: String = words > 0 ? count(words, "كلمةٌ تثبّتها", "كلمتان", "كلمات", "كلمةً") : "ثبتت لليوم"
        out.append(Step("words", "كلماتك", sub, "ear", words == 0, (words + 1) / 2))
    }
    if !due.isEmpty || Today.has("has:review") {
        var sub: String = "تمّت لليوم"
        if let x = due.first?["span"].span { sub = spanText(x) }
        out.append(Step("review", "المراجعة", sub, "swap", due.isEmpty, due.count * 4))
    }
    out += wirdSteps(pairs)
    let tasks: [J] = pairs.flatMap { $0["tasks"].list }
    if !tasks.isEmpty {
        let left: Int = tasks.filter { !$0["done"].yes }.count
        let sub: String = left == 0 ? "أتممتها" : count(left, "مهمّةٌ باقية", "مهمّتان", "مهامّ", "مهمّة")
        out.append(Step("tasks", "المهامّ", sub, "list", left == 0, left * 2))
    }
    return out
}
@MainActor private func wirdSteps(_ pairs: [J]) -> [Step] {
    var out: [Step] = []
    let mine: [J] = pairs.filter { $0["kind"].s != "tafsir" && $0["portion"].span != nil }
    if let h = mine.first, let x = h["portion"].span {
        out.append(Step("wird", "الوِرد", spanText(x), "mushaf", h["read"].yes, max(4, x.count), "wird:" + h["id"].s))
        if Ear.shared.able { out.append(Step("tasmee", "التسميع", "تُسمِعه هاتفك من حفظك", "mic", Today.has("said"), 3)) }
    }
    let lessons: [J] = pairs.filter { $0["kind"].s == "tafsir" && $0["portion"].span != nil }
    if let h = lessons.first, let x = h["portion"].span {
        out.append(Step("tafsir", "الدرس", spanText(x), "talk", h["read"].yes, 4, "wird:" + h["id"].s))
    }
    return out
}

// ───── One thing after another, with nothing to choose: the phone knows what comes next ─────
struct SessionScreen: View {
    private var home: String { Store.shared.home }
    var body: some View {
        ZStack {
            if let d = Store.shared.kept(home) { SessionRun(d: d).task { await Store.shared.load(home) } }
            else { Page(home, sky: lowOf(home) { _ in Low() }) { Load(home) { _ in Wait() } }.environment(\.wear, Wear(href: "/app/session", root: false, alone: true)) }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).foregroundStyle(Purple)
    }
}
private struct SessionRun: View {
    let d: J
    @State private var l: [Step] = []
    @State private var at = 0
    @State private var ready = false
    @State private var began = nowMs()
    @State private var spent = 1
    private let progress = "/student/progress"
    private let here = Wear(href: "/app/session", root: false, alone: true)
    var body: some View {
        ZStack {
            if !ready { Page(sky: Low(busy: true)) { Wait() }.environment(\.wear, here) } else if at < l.count { stage(l[at]) } else { SessionDone(run: d["run"].i, spent: spent, l: l).environment(\.wear, here) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task { await open() }
    }
    private func open() async {
        if ready { return }
        let s = Store.shared
        if s.kept(progress) == nil { await s.load(progress) } else { s.refresh(progress) }
        if ready { return }
        let list: [Step] = stepsOf(d, s.kept(progress))
        let asked: Int? = list.firstIndex { $0.key == s.step }
        let first: Int = list.firstIndex { !$0.done } ?? 0
        l = list; at = asked ?? first; s.step = ""; ready = true
    }
    private func next(_ mark: Bool) {
        guard at < l.count else { return }
        let x: Step = l[at], s = Store.shared
        Recite.shared.stop(); Ear.shared.stop()
        if mark {
            if !x.end.isEmpty { tick(x.end) }
            Today.put("did:" + x.key)
            if x.key == "tasmee" { Today.put("said") }
        }
        s.refresh(s.home, progress)
        if at == l.count - 1 { spent = max(1, (nowMs() - began) / MIN) }
        withAnimation(.easeInOut(duration: 0.3)) { at += 1 }
    }
    private func tick(_ key: String) {
        let body: [String: Any?] = ["key": key, "on": true]
        Task { _ = try? await Api.post("/student/ticks", body); await Store.shared.load(Store.shared.home) }
    }
    /// The sky says the step, and where it stands among the others; the step's own page works under it.
    private func stage(_ s: Step) -> some View {
        StillSky(sky(s), here) { p in
            VStack(spacing: 0) {
                ZStack { SessionStage(key: s.key, d: d).id(at).transition(glide) }.frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
                foot(p.B)
            }
        }
    }
    private func sky(_ s: Step) -> Low {
        var beats: [[Stick]] = []
        for (i, x) in l.enumerated() {
            let b: Stick = i == at ? Stick(.lit, 26) : x.done || i < at ? Stick(.done, 18) : Stick(.rest, 10)
            beats.append(seatOf(b))
        }
        let n: String = ar(at + 1), all: String = ar(l.count)
        return Low(say: s.t, line: s.sub, number: "\(n)/\(all)", heard: "\(n) من \(all)").groups(beats)
    }
    private var glide: AnyTransition {
        let come: AnyTransition = AnyTransition.offset(x: -70).combined(with: .opacity)
        let leave: AnyTransition = AnyTransition.offset(x: 70).combined(with: .opacity)
        return .asymmetric(insertion: come, removal: leave)
    }
    private func foot(_ edge: CGFloat) -> some View {
        var name: String = "أتممتُها"
        if at < l.count - 1 { name += "، ثم " + l[at + 1].t }
        return HStack(spacing: 9) {
            Btn("لاحقًا", .soft, wide: false) { next(false) }
            Btn(name, icon: "check") { next(true) }
        }.padding(.horizontal, 20).padding(.top, 10).padding(.bottom, max(10, edge)).frame(maxWidth: 720).frame(maxWidth: .infinity).background { SheetPaper.overlay(alignment: .top) { Rectangle().fill(Hair).frame(height: 1) } }
    }
}
private struct SessionStage: View {
    let key: String, d: J
    var body: some View {
        switch key {
        case "words": WordsScreen()
        case "review": ReviewScreen()
        case "wird": PracticeScreen()
        case "tasmee": TasmeeScreen()
        case "tafsir": SessionVerses(d: d)
        case "tasks": SessionTasks(d: d)
        default: Color.clear
        }
    }
}
private struct SessionVerses: View {
    let d: J
    private var x: Span? {
        let l: [J] = d["halaqat"].list.filter { $0["kind"].s == "tafsir" }
        return l.compactMap { $0["portion"].span }.first
    }
    var body: some View { Page { if let x { Listen(x, "tafsir"); Passage(x, 30) } } }
}
private struct SessionTasks: View {
    let d: J
    @State private var w = Work()
    private var l: [Item] { d["halaqat"].list.flatMap { $0["tasks"].list }.map { Item($0) } }
    var body: some View {
        Page(Store.shared.home) { VStack(alignment: .leading, spacing: 4) { Heading(g("مهامّ شيخك", "مهامّ معلّمتك")); Words(g("علّم ما أتممته، ويراه", "علّمي ما أتممتِه، وتراه"), 14, .regular); Ruled(l) { x in row(x) } } }
    }
    private func row(_ x: Item) -> some View {
        Check(x.j["title"].s, x.j["daily"].yes ? "كلّ يوم" : "", on: x.j["done"].yes, set: { on in tick(x.id, on) })
    }
    private func tick(_ id: String, _ on: Bool) {
        let body: [String: Any?] = ["key": "task:" + id, "on": on]
        w.run("", then: { Store.shared.refresh(Store.shared.home) }) { try await Api.post("/student/ticks", body) }
    }
}
private struct SessionDone: View {
    let run: Int, spent: Int, l: [Step]
    private var line: String {
        var t: String = "في " + minutes(spent)
        if run > 1 { t += "، و" + count(run, "يومٌ", "يومان متواصلان", "أيّامٍ متواصلة", "يومًا متواصلًا") + " مع القرآن" }
        return t
    }
    var body: some View {
        Page(sky: Low(say: g("أتممت جلسة اليوم", "أتممتِ جلسة اليوم"), line: line).groups(l.map { _ in seatOf(Stick(.done, 20)) }).button("إلى يومي", "check") { Store.shared.stepBack() }) {
            VStack(spacing: 18) {
                Joy { DoneMark(120).frame(width: 190, height: 190) }
                InkLink("مسيرتي", "path") { Store.shared.stepBack(); Store.shared.go("/app/path") }
            }.frame(maxWidth: .infinity).padding(.top, 10)
        }
    }
}

// ───── A reading of the whole mushaf ─────
@MainActor @Observable final class Khatmas {
    static let shared = Khatmas()
    var now: Khatma?
    init() { now = Khatma(text: UserDefaults.standard.string(forKey: "khatma")) }
    func save(_ k: Khatma?) {
        now = k
        var minute: Int?
        if let k {
            UserDefaults.standard.set(k.text, forKey: "khatma")
            if k.minute >= 0 && !k.done { minute = k.minute }
        } else { UserDefaults.standard.removeObject(forKey: "khatma") }
        Daily.set("khatma", minute, "وِرد ختمتك", "بضع صفحاتٍ تبقيك على طريقك.", "/app/khatma")
        Outside.refresh()
    }
    func read(_ page: Int) {
        guard let k = now, page >= k.at else { return }
        save(k.to(page + 1, amman(nowMs())))
    }
}
struct KhatmaScreen: View {
    @State private var asking: Asking?
    private var d: Int { amman(nowMs()) }
    private var k: Khatma? { Khatmas.shared.now }
    var body: some View {
        Page(sky: sky) { if let k { if k.done { KhatmaEnd() } else { KhatmaGoing(k: k) { asking = Asking("إنهاء الختمة؟", "يُنسى موضعك فيها، ولا يتأثّر ما قرأته على شيخك.", "أنهِها") { Khatmas.shared.save(nil) } } } } else { KhatmaPlan() } }.ask($asking)
    }
    /// How much is left of today's share, how much of the whole is read, and a tick for each ten pages.
    private var sky: Low {
        guard let k else { return Low(say: g("في كم تختم؟", "في كم تختمين؟"), line: "يُقسَّم المصحف على أيّامك، وإن فاتك يومٌ وُزّع على ما بقي") }
        if k.done {
            let last: Int = k.log.keys.max() ?? d
            let x = Low(say: g("ختمتَ القرآن", "ختمتِ القرآن"), line: "في " + count(max(1, k.day(last)), "يومٍ واحد", "يومين", "أيّام", "يومًا") + ". تقبّل الله منك", number: percent(100), heard: "كلّه")
            return x.ticks(Array(repeating: Stick(.done, 18), count: 61)).button("ختمةٌ جديدة", "refresh") { Khatmas.shared.save(nil) }
        }
        let due: Int = k.due(d), share: Int = k.read * 100 / 604, at: Int = min(60, k.at / 10)
        let place: String = "من " + SURAHS[surahOf(k.at)] + "، صفحة " + ar(k.at)
        var x = Low(say: due == 0 ? g("أتممت نصيب اليوم", "أتممتِ نصيب اليوم") : count(due, "صفحةٌ اليوم", "صفحتان اليوم", "صفحاتٍ اليوم", "صفحةً اليوم"), line: due == 0 ? "تقبّل الله منك" : place)
        x.number = percent(share); x.heard = "قرأت " + ar(share) + "٪ من المصحف"
        let beats: [Stick] = (0..<61).map { (i: Int) -> Stick in i == at ? Stick(.lit, 30) : i < at ? Stick(.done, 18) : Stick(.rest, 9) }
        let page: Int = min(604, k.at)
        return x.ticks(beats).button(due == 0 ? g("زد إن شئت", "زيدي إن شئتِ") : g("اقرأ الآن", "اقرئي الآن"), "mushaf") { Store.shared.page = page; Store.shared.go("/app/mushaf") }
    }
}
private struct KhatmaPlan: View {
    @State private var days = 30
    @State private var fresh = true
    @State private var bell = -1
    private let all: [(Int, String)] = [(30, "شهر"), (60, "شهران"), (90, "ثلاثة أشهر"), (180, "ستّة أشهر"), (365, "سنة"), (7, "أسبوع")]
    private var here: Int { min(604, max(1, UserDefaults.standard.integer(forKey: "page"))) }
    private var note: String {
        let left: Int = fresh ? 604 : 605 - here
        var t: String = "نحو " + pagesText((left + days - 1) / days)
        t += g(" كلّ يوم، وتختم ", " كلّ يوم، وتختمين ") + fullDate(nowMs() + (days - 1) * DAY) + "."
        return t
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Tiles(all, 3, on: { $0 == days }, pick: { days = $0 })
            Words(note, 16.5, .semibold)
            if here > 1 { Seg([(true, "من الفاتحة"), (false, "من صفحة " + ar(here))], fresh) { fresh = $0 } }
            VStack(alignment: .leading, spacing: 4) {
                Switch("ذكّرني كلّ يوم", bell >= 0 ? minutesClock(bell) : "في وقتٍ تختاره", on: bell >= 0, set: { on in bell = on ? 1200 : -1; if on { wantBell() } })
                if bell >= 0 { TimeField(bell) { bell = $0 } }
            }
        }
        WorkDeed(g("ابدأ الختمة", "ابدئي الختمة"), "play", act: start)
    }
    private func start() {
        let page: Int = fresh ? 1 : here
        Khatmas.shared.save(Khatma(start: amman(nowMs()), days: days, at: page, log: [:], minute: bell, round: 1))
    }
}
private struct KhatmaGoing: View {
    let k: Khatma, end: () -> Void
    @State private var hour = false
    private var d: Int { amman(nowMs()) }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Heading(state(k.ahead(d)))
            Words(ending, 14, .regular).padding(.top, -8)
            Bars(fortnight, height: 96)
            Words("صفحاتك في آخر أسبوعين", 14, .regular)
        }
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Button { if k.minute >= 0 { buzz(); withAnimation { hour.toggle() } } } label: { VStack(alignment: .leading, spacing: 0) { Words("ذكّرني كلّ يوم", 16.5, .semibold); Words(k.minute >= 0 ? minutesClock(k.minute) : "بنصيبك من الختمة", 14, .regular) }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityHint(k.minute >= 0 ? g("المس لتغيّر الوقت", "المسي لتغيّري الوقت") : "")
                Toggle("ذكّرني كلّ يوم", isOn: Binding<Bool>(get: { k.minute >= 0 }, set: { on in ring(on ? 1200 : -1); if on { wantBell() } })).labelsHidden().tint(Leafy)
            }.padding(.vertical, 8).frame(minHeight: 66)
            if hour && k.minute >= 0 { TimeField(k.minute) { ring($0) }.padding(.bottom, 12) }
            Sep()
            Line(g("أنهِ هذه الختمة", "أنهي هذه الختمة"), act: end)
        }
    }
    private func state(_ off: Int) -> String {
        if off > 1 { return "متقدّمٌ " + pagesText(off) }
        if off < -1 { return "متأخّرٌ " + pagesText(-off) + "، ووُزّعت" }
        return "على طريقك تمامًا"
    }
    private var ending: String {
        let last: Int = (k.start + k.days - 1) * DAY + 9 * HOUR
        return g("تختم ", "تختمين ") + fullDate(last) + "، وبقي " + pagesText(k.left)
    }
    private var fortnight: [(String, Int)] {
        let now: Int = d, utc: TimeZone = TimeZone(secondsFromGMT: 0) ?? .current
        var out: [(String, Int)] = []
        for b in stride(from: 13, through: 0, by: -1) {
            let x: Int = now - b
            out.append((dateNo(x * DAY, utc), k.today(x)))
        }
        return out
    }
    private func ring(_ m: Int) { var x: Khatma = k; x.minute = m; Khatmas.shared.save(x) }
}
private struct KhatmaEnd: View {
    var body: some View {
        VStack(spacing: 14) { Joy { Ring(1, 150, 12) { Icon("mushaf", 54, Green) }.padding(20) }; Words("جعله الله شاهدًا لك", 16.5, .semibold, center: true) }.frame(maxWidth: .infinity).padding(.top, 10)
    }
}

// ───── The road so far ─────
struct PathScreen: View {
    private let daysUrl = "/student/days", bookUrl = "/student/mushaf"
    @State private var card = false
    @State private var asked = false
    private var s: Store { Store.shared }
    private var days: J? { s.kept(daysUrl) }
    private var turns: [J] { s.kept(bookUrl)?["turns"].list ?? [] }
    private func list(_ q: J?) -> [Int] { (q?["days"].list ?? []).map { $0["day"].i } }
    var body: some View {
        Page(s.home, daysUrl, bookUrl, sky: lowOf(daysUrl, high: 30) { sky($0) }) {
            Load(s.home) { d in if asked || (days != nil && s.kept(bookUrl) != nil) { PathBody(d: d, q: days, turns: turns) } else { Wait() } }
        }
        .task { await s.load(daysUrl); await s.load(bookUrl); asked = true }
        .sheet(isPresented: $card) { PathPicture(d: s.kept(s.home) ?? J(nil), days: list(days), turns: turns) }
    }
    /// The longest he went on without a break, and how far he is now.
    private func road(_ top: Int) -> String {
        let run: Int = s.kept(s.home)?["run"].i ?? 0
        if run > 1 && run >= top { return "من ثلاثين، ومتواصلٌ منها الآن " + count(run, "يومٌ واحد", "يومان", "أيّام", "يومًا") }
        return "من ثلاثين، وأطول تواصلٍ " + count(top, "يومٌ واحد", "يومان", "أيّام", "يومًا") + (run > 1 ? "، ومعك الآن " + ar(run) : "")
    }
    /// The last thirty days, from the right to today: tall where he met his sheikh.
    private func sky(_ q: J) -> Low {
        let l: [J] = q["days"].list, today: Int = q["today"].i > 0 ? q["today"].i : amman(nowMs())
        let on: Set<Int> = Set(l.map { $0["day"].i }.filter { $0 > today - 30 }), met: Set<Int> = Set(l.filter { $0["met"].yes }.map { $0["day"].i }), top: Int = best(l.map { $0["day"].i })
        var x = Low()
        if on.isEmpty { x.say = g("ابدأ اليوم، ولو بآية", "ابدئي اليوم، ولو بآية"); x.line = top > 0 ? "أطول تواصلٍ لك " + manyOf(top, "يومٌ واحد", "يومان", "أيّام", "يومًا") : "يُكتب هنا كلّ يومٍ عملت فيه" }
        else { x.say = count(on.count, "يومٌ مع القرآن", "يومان مع القرآن", "أيّامٍ مع القرآن", "يومًا مع القرآن"); x.line = road(top) }
        let beats: [Stick] = (0..<30).map { (i: Int) -> Stick in let d: Int = today - 29 + i; return met.contains(d) ? Stick(.done, 30) : on.contains(d) ? Stick(.done, 19) : Stick(.rest, 8) }
        return x.ticks(beats).end("send", g("اصنع بطاقةً وشاركها", "اصنعي بطاقةً وشاركيها")) { card = true }
    }
}
private struct PathBody: View {
    let d: J
    let days: [Int]
    let met: Set<Int>
    let today: Int
    let turns: [J]
    @State private var year = false
    init(d: J, q: J?, turns: [J]) {
        self.d = d; self.turns = turns
        let l: [J] = q?["days"].list ?? []
        days = l.map { $0["day"].i }
        met = Set(l.filter { $0["met"].yes }.map { $0["day"].i })
        let t: Int = q?["today"].i ?? 0
        today = t > 0 ? t : amman(nowMs())
    }
    private var came: Int { max(met.count, d["meetings"].list.filter { $0["present"].yes }.count) }
    private var pages: Int {
        var all = Set<Int>()
        for t in turns where t["kind"].s != "tafsir" { if let x = t["span"].span { all.formUnion(x.pages) } }
        return all.count
    }
    var body: some View {
        PactCard(week: d["week"].list)
        nums
        PathStations(l: stationsOf(turns: turns, days: days, run: d["run"].i, came: came), run: max(d["run"].i, best(days)), came: came, pages: pages, fine: fine)
        VStack(alignment: .leading, spacing: 0) {
            SeasonLine()
            if !days.isEmpty {
                Sep(); Line("ستّة أشهر، يومًا يومًا", act: { withAnimation(.easeOut(duration: 0.25)) { year.toggle() } }) { Icon("down", 17).rotationEffect(.degrees(year ? 180 : 0)) }
                if year { YearDots(days: Set(days), met: met, today: today); Words("كلّ مربّعٍ يوم، والأخضر الداكن يوم لقاء", 14, .regular).padding(.top, 8) }
            }
        }
        if let h = d["halaqat"].list.first(where: { !$0["goal"].no }) { GoalView(h["goal"]) }
        MarksCard(l: d["marks"].list)
        Came(d["meetings"].list, "حضورك")
    }
    private var fine: Int { turns.filter { $0["rating"].i == 4 }.count }
    private var nums: some View {
        Nums([(ar(came), wordOf(came, "لقاء", "لقاءان", "لقاءات", "لقاءً")), (ar(pages), wordOf(pages, "صفحة", "صفحتان", "صفحات", "صفحة")), (ar(fine), "ممتاز")])
    }
}
/// The road: the two places last reached, the next, and the one after it. All of them in a sheet.
private struct PathStations: View {
    @Environment(\.dynamicTypeSize) private var type
    let l: [Station], run: Int, came: Int, pages: Int, fine: Int
    @State private var all = false
    private var got: Int { l.filter { $0.share >= 1 }.count }
    /// A few words for each on the line: what it is, and how many it asks for.
    private var names: [(String, Int, Int, String)] {
        [("أوّل لقاء", came, 1, ""), ("أوّل سورة", 0, 1, ""), ("٧ أيّام", run, 7, " أيّام"), ("١٠ صفحات", pages, 10, " صفحات"), ("٥ ممتاز", fine, 5, " ممتاز"), ("جزءٌ كامل", pages, 20, " صفحة"), ("٣٠ يومًا", run, 30, " يومًا"), ("٢٠ لقاءً", came, 20, " لقاءً"), ("٥ أجزاء", pages, 100, " صفحة"), ("نصف القرآن", pages, 302, " صفحة"), ("القرآن كلّه", pages, 604, " صفحة")]
    }
    private var shown: [Int] {
        let done: [Int] = l.indices.filter { l[$0].share >= 1 }, left: [Int] = l.indices.filter { l[$0].share < 1 }
        let a: [Int] = Array(done.suffix(2)), b: [Int] = Array(left.prefix(4 - a.count))
        return a + b
    }
    private func label(_ i: Int, _ next: Bool) -> String {
        if i >= names.count { return l[i].t }
        let n: (String, Int, Int, String) = names[i]
        if !next || n.2 <= 1 || n.1 <= 0 { return n.0 }
        let unit: String = n.2 < 100 ? n.3 : ""
        return "\(ar(n.1)) من \(ar(n.2))\(unit)"
    }
    private var next: Int { l.firstIndex { $0.share < 1 } ?? -1 }
    private var knots: [Knot] {
        return shown.map { (i: Int) -> Knot in Knot(id: "st\(i)", icon: l[i].icon, t: label(i, i == next), done: l[i].share >= 1) { all = true } }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Heading("محطّات الطريق", ar(got) + " من " + ar(l.count)) { all = true }
            GeometryReader { b in DayThread(l: knots, p: plan(b.size.width)) }.frame(height: type.isAccessibilitySize ? CGFloat(knots.count) * 62 : 80)
        }
        .sheet(isPresented: $all) {
            SheetBox("محطّات الطريق", ar(got) + " من " + ar(l.count) + g(" بلغتها", " بلغتِها"), tall: true) {
                VStack(spacing: 0) { ForEach(Array(l.enumerated()), id: \.offset) { x in StationRow(s: x.element, here: x.offset == next, last: x.offset == l.count - 1) } }
            }
        }
    }
    /// The thread is the home's own: it asks only how wide it is, and how large the words are.
    private func plan(_ w: CGFloat) -> SkyPlan { var p = SkyPlan(); p.col = w; p.grow = SkyPlan.growth(type); p.big = type.isAccessibilitySize; return p }
}
private struct StationRow: View {
    let s: Station, here: Bool, last: Bool
    private var got: Bool { s.share >= 1 }
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 3) { mark; if !last { Capsule().fill(got ? Green : Tint2).frame(width: 3).frame(maxHeight: .infinity) } }.frame(width: 46)
            VStack(alignment: .leading, spacing: 4) {
                Words(s.t, 16.5, .semibold)
                Words(s.sub, 14, .regular)
                if !got && (here || s.share > 0.15) { Meter(s.share) }
            }.padding(.bottom, 15).frame(maxWidth: .infinity, alignment: .leading)
        }.fixedSize(horizontal: false, vertical: true).accessibilityElement(children: .combine)
    }
    private var mark: some View { Icon(got ? "check" : s.icon, 21, got ? OnDone : Purple, weight: got ? 2.7 : 1.8).frame(width: 44, height: 44).background(got ? Green : Tint, in: Circle()) }
}
/// Twenty-six weeks, a square for each day.
struct YearDots: View {
    let days: Set<Int>, met: Set<Int>, today: Int
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let soft: Color = scheme == .dark ? Tones.moss : Tones.sprout
        let end: Int = today + 6 - ((today + 4) % 7 + 7) % 7
        Canvas { c, size in
            let s: CGFloat = size.width / 26
            for w in 0..<26 {
                for r in 0..<7 {
                    let x: Int = end - w * 7 - (6 - r)
                    if x > today { continue }
                    var ink: Color = Tint
                    if met.contains(x) { ink = Leafy } else if days.contains(x) { ink = soft }
                    let box = CGRect(x: CGFloat(w) * s + s * 0.09, y: CGFloat(r) * s + s * 0.09, width: s * 0.82, height: s * 0.82)
                    c.fill(Path(roundedRect: box, cornerRadius: s * 0.24), with: .color(ink))
                }
            }
        }
        .aspectRatio(26.0 / 7.0, contentMode: .fit).frame(maxWidth: .infinity).environment(\.layoutDirection, .leftToRight).accessibilityHidden(true)
    }
}

/// A picture of the month, made here and shared by whoever wishes.
private struct PathPicture: View {
    let d: J, days: [Int], turns: [J]
    private var month: [J] {
        let from: Int = nowMs() - 30 * DAY
        return turns.filter { $0["at"].i > from && $0["kind"].s != "tafsir" }
    }
    private var facts: [(String, String)] {
        let since: Int = amman(nowMs()) - 30
        let worked: Int = days.filter { $0 > since }.count
        let long: Int = max(d["run"].i, best(days))
        var ayat = 0
        for t in month { if let x = t["span"].span { ayat += x.count } }
        return [(ar(worked), "يوم عمل"), (ar(ayat), "آية"), (ar(long), "أطول تواصل")]
    }
    private var last: String {
        guard let x = month.first?["span"].span else { return "" }
        return "آخر ما قرأ: " + spanText(x)
    }
    private func paper(_ round: CGFloat) -> MonthPicture { MonthPicture(name: Store.shared.me?.name ?? "", facts: facts, last: last, round: round) }
    var body: some View {
        SheetBox("بطاقة مسيرتك", "صورةٌ تُرسلها لأهلك أو لشيخك") { paper(26); Btn("شاركها", .go, icon: "send", act: send) }
    }
    private func send() {
        let r = ImageRenderer(content: paper(0).frame(width: 380).environment(\.layoutDirection, .rightToLeft))
        r.scale = 3
        guard let i = r.uiImage, let top = frontController() else { Store.shared.tell("تعذّرت المشاركة.", true); return }
        let a = UIActivityViewController(activityItems: [i], applicationActivities: nil)
        if Bundle.main.object(forInfoDictionaryKey: "NSPhotoLibraryAddUsageDescription") == nil { a.excludedActivityTypes = [.saveToCameraRoll] } // the phone closes an app that saves a picture without saying why
        a.popoverPresentationController?.sourceView = top.view
        a.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
        top.present(a, animated: true)
    }
}
private struct MonthPicture: View {
    let name: String, facts: [(String, String)], last: String, round: CGFloat
    var body: some View {
        VStack(spacing: 12) {
            Txt("مقرأة الارتقاء", .small, Tones.pale)
            Txt(name, .headlineM, .white, center: true)
            Txt("ثلاثون يومًا مع القرآن", .large, .white)
            HStack(alignment: .top, spacing: 0) { ForEach(facts, id: \.1) { x in fact(x.0, x.1) } }
            if !last.isEmpty { Txt(last, .small, .white, center: true) }
        }
        .padding(.horizontal, 22).padding(.vertical, 24).frame(maxWidth: .infinity)
        .background { DeepBack() }
        .clipShape(RoundedRectangle(cornerRadius: round, style: .continuous))
    }
    private func fact(_ n: String, _ t: String) -> some View {
        VStack(spacing: 0) { Txt(n, .display, .white, lines: 1).minimumScaleFactor(0.6); Txt(t, .tiny, .white, center: true) }.frame(maxWidth: .infinity)
    }
}
