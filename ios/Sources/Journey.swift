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
/// A card that is itself a button.
struct TapCard<C: View>: View {
    let pad: CGFloat
    let act: () -> Void
    let content: C
    init(pad: CGFloat = 18, act: @escaping () -> Void, @ViewBuilder content: () -> C) { self.pad = pad; self.act = act; self.content = content() }
    var body: some View { Button { buzz(); act() } label: { Card(pad: pad) { content } }.buttonStyle(TapCardStyle()) }
}
private struct TapCardStyle: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.scaleEffect(c.isPressed ? 0.975 : 1).animation(.spring(duration: 0.25, bounce: 0.35), value: c.isPressed)
    }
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

struct DayPath: View {
    let d: J, p: J?
    var body: some View {
        let l: [Step] = stepsOf(d, p)
        if !l.isEmpty { DayPathCard(l: l, run: d["run"].i) }
    }
}
private struct DayPathCard: View {
    let l: [Step], run: Int
    private var n: Int { l.filter { $0.done }.count }
    private var at: Int { l.firstIndex { !$0.done } ?? -1 }
    private var left: Int {
        var m = 0
        for x in l where !x.done { m += x.minutes }
        return max(1, m)
    }
    private func open(_ key: String) { Store.shared.step = key; Store.shared.go("/app/session") }
    var body: some View {
        Card {
            top
            HStack(alignment: .top, spacing: 0) { ForEach(Array(l.enumerated()), id: \.offset) { x in cell(x.offset, x.element) } }.padding(.top, 5)
            if at >= 0 { go(l[at]) }
        }
    }
    private var top: some View {
        let all: Bool = at < 0
        let sub: String = all ? "تقبّل الله منك، وغدًا نكمل" : "نحو " + minutes(left) + "، خطوةً خطوة"
        return HStack(spacing: 14) {
            Ring(Double(n) / Double(max(1, l.count)), 62, 7) { inside(all) }
            VStack(alignment: .leading, spacing: 1) { Txt(all ? "أتممت يومك" : "يومك مع القرآن", .title); Txt(sub, .caption) }.frame(maxWidth: .infinity, alignment: .leading)
            if run > 1 { flame }
        }
    }
    @ViewBuilder private func inside(_ all: Bool) -> some View {
        if all { Icon("check", 24, Green, weight: 2.8) } else { Txt(ar(n) + "/" + ar(l.count), .small) }
    }
    private var flame: some View {
        Button { buzz(); Store.shared.go("/app/path") } label: {
            HStack(spacing: 5) { Icon("flame", 17, Green, weight: 2); Txt(ar(run), .small, Green) }
                .padding(.horizontal, 11).padding(.vertical, 6).background(Wash, in: Capsule())
        }.buttonStyle(.plain).accessibilityLabel("مسيرتي")
    }
    private func cell(_ i: Int, _ s: Step) -> some View {
        var before: Color = .clear
        var after: Color = .clear
        if i > 0 { before = l[i - 1].done ? Leafy : Tint2 }
        if i < l.count - 1 { after = s.done ? Leafy : Tint2 }
        let link = StepLink(before: before, after: after)
        return Button { buzz(); open(s.key) } label: {
            VStack(spacing: 5) {
                StepDot(s: s, here: i == at).frame(maxWidth: .infinity).background { link }
                Txt(s.t, .tiny, center: true, lines: 1).minimumScaleFactor(0.75)
            }.frame(maxWidth: .infinity).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private func go(_ x: Step) -> some View {
        let name: String = n == 0 ? g("ابدأ جلسة اليوم", "ابدئي جلسة اليوم") : g("أكمل: ", "أكملي: ") + x.t
        return Btn(name, .go, icon: "play") { open(x.key) }
    }
}
private struct StepLink: View {
    let before: Color, after: Color
    var body: some View { HStack(spacing: 0) { Rectangle().fill(before); Rectangle().fill(after) }.frame(height: 3) }
}
private struct StepDot: View {
    let s: Step, here: Bool
    private var fill: AnyShapeStyle {
        if s.done { return AnyShapeStyle(GreenFill) }
        return here ? AnyShapeStyle(PurpleFill) : AnyShapeStyle(Tint)
    }
    var body: some View {
        let lit: Bool = s.done || here
        ZStack {
            Circle().fill(Paper)
            Circle().fill(fill).padding(2)
            Icon(s.done ? "check" : s.icon, 22, lit ? .white : Purple, weight: s.done ? 2.8 : 1.9)
        }.frame(width: 50, height: 50)
    }
}

// ───── One thing after another, with nothing to choose: the phone knows what comes next ─────
struct SessionScreen: View {
    var body: some View {
        Load(Store.shared.home) { d in SessionRun(d: d) }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).foregroundStyle(Purple)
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
    var body: some View {
        ZStack {
            if !ready { Page { Wait() } } else if at < l.count { stage(l[at]) } else { SessionDone(run: d["run"].i, spent: spent) }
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
    private func stage(_ s: Step) -> some View {
        VStack(spacing: 0) {
            SessionMarks(l: l, at: at)
            head(s)
            ZStack { SessionStage(key: s.key, d: d).id(at).transition(glide) }.frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
            foot
        }
    }
    private var glide: AnyTransition {
        let come: AnyTransition = AnyTransition.offset(x: -70).combined(with: .opacity)
        let leave: AnyTransition = AnyTransition.offset(x: 70).combined(with: .opacity)
        return .asymmetric(insertion: come, removal: leave)
    }
    private func head(_ s: Step) -> some View {
        let title: String = ar(at + 1) + " من " + ar(l.count) + ": " + s.t
        return HStack(spacing: 11) {
            Ico(s.icon, true, 42)
            VStack(alignment: .leading, spacing: 1) { Txt(title, .medium); Txt(s.sub, .caption, lines: 1) }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.horizontal, 16).padding(.vertical, 6)
    }
    private var foot: some View {
        var name: String = "أتممتُها"
        if at < l.count - 1 { name += "، ثم " + l[at + 1].t }
        return HStack(spacing: 9) {
            Btn("لاحقًا", .soft, wide: false, small: true) { next(false) }
            Btn(name, .go, icon: "check", small: true) { next(true) }
        }.padding(.horizontal, 14).padding(.vertical, 11).background(Paper)
    }
}
private struct SessionMarks: View {
    let l: [Step], at: Int
    private func ink(_ i: Int, _ s: Step) -> Color {
        if i < at || s.done { return Leafy }
        return i == at ? Solid : Tint2
    }
    var body: some View {
        HStack(spacing: 6) { ForEach(Array(l.enumerated()), id: \.offset) { x in Capsule().fill(ink(x.offset, x.element)).frame(height: 6) } }
            .padding(.horizontal, 16).padding(.vertical, 4)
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
    var body: some View { Page { if let x { Hero { Txt(spanText(x), .headline); Listen(x, "tafsir"); Passage(x, 30) } } } }
}
private struct SessionTasks: View {
    let d: J
    @State private var w = Work()
    private var l: [Item] { d["halaqat"].list.flatMap { $0["tasks"].list }.map { Item($0) } }
    var body: some View {
        Page(Store.shared.home) { Card { Head("مهامّ شيخك", "علّم ما أتممته، ويراه", "list", true); ForEach(l) { x in row(x) } } }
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
    let run: Int, spent: Int
    private var line: String {
        var t: String = "في " + minutes(spent)
        if run > 1 { t += "، و" + count(run, "يومٌ", "يومان متواصلان", "أيّامٍ متواصلة", "يومًا متواصلًا") + " مع القرآن" }
        return t
    }
    var body: some View {
        Page {
            Hero {
                VStack(spacing: 12) {
                    Joy { DoneMark(112).frame(width: 190, height: 190) }
                    Txt("أتممت جلسة اليوم", .headlineM, center: true)
                    Txt(line, .large, center: true)
                    Btn("إلى يومي", .go) { Store.shared.stepBack() }
                    Btn("مسيرتي", .light, icon: "path") { Store.shared.stepBack(); Store.shared.go("/app/path") }
                }.frame(maxWidth: .infinity)
            }.padding(.top, 26)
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
struct KhatmaCard: View {
    var body: some View { if let k = Khatmas.shared.now { TapCard(act: { Store.shared.go("/app/khatma") }) { row(k) } } }
    private func about(_ k: Khatma) -> String {
        if k.done { return "ختمتَ القرآن، تقبّل الله منك" }
        let due: Int = k.due(amman(nowMs()))
        if due == 0 { return "قرأت نصيب اليوم، تقبّل الله" }
        return "اليوم " + pagesText(due) + "، من صفحة " + ar(k.at)
    }
    private func row(_ k: Khatma) -> some View {
        HStack(spacing: 14) {
            Ring(Double(k.read) / 604, 60, 7, Purple) { Txt(ar(k.read * 100 / 604) + "٪", .tiny) }
            VStack(alignment: .leading, spacing: 1) { Txt("ختمة التلاوة", .medium); Txt(about(k), .caption) }.frame(maxWidth: .infinity, alignment: .leading)
            Icon("next", 17)
        }
    }
}
struct KhatmaScreen: View {
    var body: some View {
        Page { if let k = Khatmas.shared.now { if k.done { KhatmaEnd(k: k) } else { KhatmaGoing(k: k) } } else { KhatmaPlan() } }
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
        t += " كلّ يوم، وتختم " + fullDate(nowMs() + (days - 1) * DAY)
        t += ". وإن فاتك يومٌ وُزّع ما فيه على ما بقي."
        return t
    }
    var body: some View {
        Hero {
            Art("n-mushaf").frame(width: 150, height: 150).frame(maxWidth: .infinity)
            Txt("في كم تختم؟", .headline)
            Tiles(all, 3, on: { $0 == days }, pick: { days = $0 })
            Note(note)
            if here > 1 { Seg([(true, "من الفاتحة"), (false, "من صفحة " + ar(here))], fresh) { fresh = $0 } }
            reminder
            Btn("ابدأ الختمة", .go, icon: "play", act: start)
        }
    }
    @ViewBuilder private var reminder: some View {
        Switch("ذكّرني كلّ يوم", bell >= 0 ? minutesClock(bell) : "في وقتٍ تختاره", on: bell >= 0, set: { on in bell = on ? 1200 : -1; if on { wantBell() } })
        if bell >= 0 { TimeField(bell) { bell = $0 } }
    }
    private func start() {
        let page: Int = fresh ? 1 : here
        Khatmas.shared.save(Khatma(start: amman(nowMs()), days: days, at: page, log: [:], minute: bell, round: 1))
    }
}
private struct KhatmaGoing: View {
    let k: Khatma
    @State private var asking: Asking?
    private var d: Int { amman(nowMs()) }
    var body: some View { VStack(alignment: .leading, spacing: 15) { today; pace; bell }.ask($asking) }
    private var today: some View {
        let due: Int = k.due(d), full: Bool = due == 0
        return Deep {
            HStack(spacing: 17) {
                Ring(Double(k.read) / 604, 104, 10, Tones.mint, light: true) { VStack(spacing: 0) { CountUp(k.read * 100 / 604, .headline, .white, end: "٪"); Txt("ختمت", .tiny) } }
                VStack(alignment: .leading, spacing: 3) {
                    Txt(full ? "أتممت نصيب اليوم" : "نصيبك اليوم", .small)
                    Txt(full ? "تقبّل الله منك" : pagesText(due), .headlineM)
                    if !full { Txt(place) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            Btn(full ? "زد إن شئت" : "اقرأ الآن", full ? .light : .go, icon: "mushaf", act: read)
        }
    }
    private var place: String { "من " + SURAHS[surahOf(k.at)] + "، صفحة " + ar(k.at) }
    private func read() { Store.shared.page = min(604, k.at); Store.shared.go("/app/mushaf") }
    private var pace: some View {
        let off: Int = k.ahead(d), behind: Bool = off < -1
        return Card {
            Head(state(off), ending, behind ? "clock" : "check", !behind)
            Bars(fortnight, height: 96)
            Txt("ما قرأته في آخر أسبوعين، بالصفحات", .caption)
        }
    }
    private func state(_ off: Int) -> String {
        if off > 1 { return "متقدّمٌ " + pagesText(off) }
        if off < -1 { return "متأخّرٌ " + pagesText(-off) + "، ووُزّعت" }
        return "على طريقك تمامًا"
    }
    private var ending: String {
        let last: Int = (k.start + k.days - 1) * DAY + 9 * HOUR
        return "تختم " + fullDate(last) + "، وبقي " + pagesText(k.left)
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
    private var bell: some View {
        Card {
            Switch("ذكّرني كلّ يوم", k.minute >= 0 ? minutesClock(k.minute) : "بنصيبك من الختمة", on: k.minute >= 0, set: { on in ring(on ? 1200 : -1); if on { wantBell() } })
            if k.minute >= 0 { TimeField(k.minute) { ring($0) } }
            Sep()
            LinkBtn("أنهِ هذه الختمة", "close", Purple, act: end)
        }
    }
    private func ring(_ m: Int) { var x: Khatma = k; x.minute = m; Khatmas.shared.save(x) }
    private func end() { asking = Asking("إنهاء الختمة؟", "يُنسى موضعك فيها، ولا يتأثّر ما قرأته على شيخك.", "أنهِها") { Khatmas.shared.save(nil) } }
}
private struct KhatmaEnd: View {
    let k: Khatma
    private var line: String {
        let last: Int = k.log.keys.max() ?? amman(nowMs())
        return "في " + count(max(1, k.day(last)), "يومٍ واحد", "يومين", "أيّام", "يومًا") + ". تقبّل الله منك، وجعله شاهدًا لك."
    }
    var body: some View {
        Hero {
            VStack(spacing: 11) {
                Joy { Ring(1, 140, 12) { Icon("mushaf", 52, Green) }.padding(20) }
                Txt("ختمتَ القرآن", .headlineM, center: true)
                Txt(line, center: true)
                Btn("ختمةٌ جديدة", .go) { Khatmas.shared.save(nil) }
            }.frame(maxWidth: .infinity)
        }
    }
}

// ───── The road so far ─────
struct PathScreen: View {
    private let daysUrl = "/student/days", bookUrl = "/student/mushaf"
    @State private var asked = false
    private var ready: Bool { asked || (Store.shared.data[daysUrl] != nil && Store.shared.data[bookUrl] != nil) }
    var body: some View {
        Page(Store.shared.home, daysUrl, bookUrl) {
            Load(Store.shared.home) { d in
                if ready { PathBody(d: d, q: Store.shared.data[daysUrl], m: Store.shared.data[bookUrl]) } else { Wait() }
            }
        }
        .task { await Store.shared.load(daysUrl); await Store.shared.load(bookUrl); asked = true }
    }
}
private struct PathBody: View {
    let d: J
    let days: [Int]
    let met: Set<Int>
    let today: Int
    let turns: [J]
    @State private var card = false
    init(d: J, q: J?, m: J?) {
        self.d = d
        let l: [J] = q?["days"].list ?? []
        days = l.map { $0["day"].i }
        met = Set(l.filter { $0["met"].yes }.map { $0["day"].i })
        let t: Int = q?["today"].i ?? 0
        today = t > 0 ? t : amman(nowMs())
        turns = m?["turns"].list ?? []
    }
    private var run: Int { d["run"].i }
    private var came: Int { max(met.count, d["meetings"].list.filter { $0["present"].yes }.count) }
    private var pages: Int {
        var all = Set<Int>()
        for t in turns where t["kind"].s != "tafsir" { if let x = t["span"].span { all.formUnion(x.pages) } }
        return all.count
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            flame
            facts
            PactCard(week: d["week"].list)
            SeasonLine()
            if !days.isEmpty { Card { Head("ستّة أشهر", "كلّ مربّعٍ يوم، والأخضر الداكن يوم لقاء", "map", true); YearDots(days: Set(days), met: met, today: today) } }
            PathStations(l: stationsOf(turns: turns, days: days, run: run, came: came))
            if let h = d["halaqat"].list.first(where: { !$0["goal"].no }) { Card { GoalView(h["goal"]) } }
            MarksCard(l: d["marks"].list)
            Came(d["meetings"].list, "حضورك")
            Btn("اصنع بطاقةً وشاركها", .soft, icon: "send") { card = true }
        }.sheet(isPresented: $card) { PathPicture(d: d, days: days, turns: turns) }
    }
    private var flame: some View {
        let top: Int = max(run, best(days))
        var line: String = "ابدأها اليوم، ولو بآية"
        if run > 0 || !days.isEmpty { line = "وأطول ما بلغت " + count(top, "يومٌ واحد", "يومان", "أيّام", "يومًا") }
        return Deep {
            HStack(spacing: 16) {
                Icon("flame", 44, Tones.pale, weight: 1.7).frame(width: 84, height: 84).background(Color.white.opacity(0.14), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Txt("أيّامٌ متواصلة", .small)
                    if run == 0 { Txt("ابدأ اليوم", .headlineM, .white) } else { CountUp(run, .display, .white) }
                    Txt(line, .caption)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
    private var facts: some View {
        let fine: Int = turns.filter { $0["rating"].i == 4 }.count
        var l: [Fact] = []
        l.append(Fact(ar(days.count), "يوم عمل", "day", true))
        l.append(Fact(ar(came), "لقاءً", "live"))
        l.append(Fact(ar(pages), "صفحة", "page", true))
        l.append(Fact(ar(fine), "ممتاز", "star"))
        return Facts(l)
    }
}
private struct PathStations: View {
    let l: [Station]
    private var got: Int { l.filter { $0.share >= 1 }.count }
    private var next: Int { l.firstIndex { $0.share < 1 } ?? -1 }
    var body: some View {
        Card {
            Head("محطّات الطريق", ar(got) + " من " + ar(l.count) + " بلغتها", "path", true)
            VStack(spacing: 0) { ForEach(Array(l.enumerated()), id: \.offset) { x in StationRow(s: x.element, here: x.offset == next, last: x.offset == l.count - 1) } }
        }
    }
}
private struct StationRow: View {
    let s: Station, here: Bool, last: Bool
    private var got: Bool { s.share >= 1 }
    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            VStack(spacing: 3) { mark; if !last { Capsule().fill(got ? Leafy : Tint2).frame(width: 3).frame(maxHeight: .infinity) } }.frame(width: 46)
            VStack(alignment: .leading, spacing: 4) {
                Txt(s.t, .medium, got ? Green : Purple)
                Txt(s.sub, .caption)
                if !got && (here || s.share > 0.15) { Meter(s.share) }
            }.padding(.bottom, 15).frame(maxWidth: .infinity, alignment: .leading)
        }.fixedSize(horizontal: false, vertical: true)
    }
    private var mark: some View {
        let fill: AnyShapeStyle = got ? AnyShapeStyle(GreenFill) : AnyShapeStyle(Tint)
        return Icon(got ? "check" : s.icon, 21, got ? .white : Purple, weight: got ? 2.7 : 1.8).frame(width: 44, height: 44).background(fill, in: Circle())
    }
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
