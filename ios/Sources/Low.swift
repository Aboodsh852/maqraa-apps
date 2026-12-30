import SwiftUI
import UIKit

// ───── «سماءٌ خفيضة وصفحة»: over every inner page a low sky says its one truth; what sits on the seam changes the page or does its one deed; the page is type and air ─────
/// Where a page stands: its address, whether it is the first of its tab, and whether the floating bar steps aside. A page inside another, or one whose own words are the whole of it, has none and draws no sky.
struct Wear: Equatable { let href: String, root: Bool, alone: Bool }
private struct WearKey: EnvironmentKey { static let defaultValue: Wear? = nil }
private struct BoxedKey: EnvironmentKey { static let defaultValue: Bool = false }
private struct ToldKey: EnvironmentKey { static let defaultValue: Bool = false }
/// A step of the day's session. The bar says which it is and where it stands among the others; the sky and the page under it are the step's own.
struct Course: Equatable {
    let title: String, tally: String
    /// Of each step: 0 is to come, 1 is now, 2 is over.
    let steps: [Int]
    /// How high the session's two buttons stand, from the edge of the phone.
    var foot: CGFloat = 0
}
private struct CourseKey: EnvironmentKey { static let defaultValue: Course? = nil }
extension EnvironmentValues {
    var wear: Wear? { get { self[WearKey.self] } set { self[WearKey.self] = newValue } }
    /// The gate, the meeting room, the mushaf and the papers keep their boxes: there is no white page under them.
    var boxed: Bool { get { self[BoxedKey.self] } set { self[BoxedKey.self] = newValue } }
    var course: Course? { get { self[CourseKey.self] } set { self[CourseKey.self] = newValue } }
    /// The sky has already said that nothing came: the page does not say it again.
    var told: Bool { get { self[ToldKey.self] } set { self[ToldKey.self] = newValue } }
}

/// A quiet circle at the end of the bar.
struct LowEnd: Identifiable { let icon: String, about: String, on: Bool; let act: () -> Void; var id: String { icon + about } }
/// The one the page is about: the face on the seam, the name under it, and one line.
struct Who { let name: String, f: Bool, line: String, sign: String }
/// What a low sky says. Nothing in it is guessed: with nothing given it is quiet, and says the page's name alone.
struct Low {
    /// The name in the bar, when it is not the page's own; and what stands in its place once the sky is rolled away.
    var title = "", then = ""
    var say = "", line = "", link = "", linkIcon = ""
    /// A share or a score, large at the end; and how it is read aloud.
    var number = "", heard = ""
    var ease: () -> Void = {}
    /// The living line, and how high it is. `must`: it is also what one chooses with, so it stays in the largest text.
    var living: AnyView?
    var high: CGFloat = 0
    var must = false
    /// What sits on the seam, half in the sky and half on the page. `stays`: it stops under the bar while the page rolls.
    var seat: AnyView?
    var tall: CGFloat = 0
    var stays = false
    var who: Who?
    var ends: [LowEnd] = [], arrows: [LowEnd] = []
    /// A word at the end of the bar: «١ من ٩».
    var tally = ""
    /// The address whose answer it speaks of: with no network it says how old that is.
    var from = ""
    /// What it says lives on this phone, and no network makes it old.
    var own = false
    /// The meeting its button opens: while that is in sight the bar's middle stays quiet, so that one thing is green.
    var meet = ""
    var busy = false, failed = false
}
@MainActor extension Low {
    /// A line of the voice's ticks, one for each thing counted. `heard`: the same in words.
    func ticks(_ l: [Stick], _ heard: String = "") -> Low { l.isEmpty ? self : groups([l], heard) }
    /// Ticks in equal seats, a seat for each thing.
    func groups(_ l: [[Stick]], _ heard: String = "") -> Low {
        if l.isEmpty { return self }
        return live(30) { Sticks(l: l).accessibilityElement().accessibilityLabel(heard).accessibilityHidden(heard.isEmpty) }
    }
    func live<V: View>(_ high: CGFloat, must: Bool = false, @ViewBuilder _ v: () -> V) -> Low { var x = self; x.living = AnyView(v()); x.high = high; x.must = must; return x }
    func sit<V: View>(_ tall: CGFloat, stays: Bool = false, @ViewBuilder _ v: () -> V) -> Low { var x = self; x.seat = AnyView(v()); x.tall = tall; x.stays = stays; return x }
    /// The green button: only for the one clear deed of the page.
    func button(_ t: String, _ icon: String, live: Bool = false, on: Bool = true, act: @escaping () -> Void) -> Low { sit(58) { LowDeed(t: t, icon: icon, live: live, on: on, act: act) } }
    /// Two to four choices that change the whole page.
    func choose<X: Hashable>(_ l: [(X, String)], _ v: X, stays: Bool = false, pick: @escaping (X) -> Void) -> Low { sit(48, stays: stays) { SeatSeg(list: l, value: v, pick: pick) } }
    func person(_ name: String, _ f: Bool, _ line: String, sign: String = "") -> Low {
        var x = sit(92) { SeatFace(name: name, f: f, sign: sign) }
        x.who = Who(name: name, f: f, line: line, sign: sign); x.then = name; return x
    }
    func end(_ icon: String, _ about: String, on: Bool = true, act: @escaping () -> Void) -> Low { var x = self; x.ends.append(LowEnd(icon: icon, about: about, on: on, act: act)); return x }
    /// Two arrows in one pill: the week or the month before, and the one after.
    func turns(_ back: LowEnd, _ next: LowEnd) -> Low { var x = self; x.arrows = [back, next]; return x }
    /// The weeks one can walk through, this one first.
    func weeks(_ at: Int, last: Int = 3, _ set: @escaping (Int) -> Void) -> Low {
        turns(LowEnd(icon: "back", about: "الأسبوع السابق", on: at > 0) { set(at - 1) }, LowEnd(icon: "next", about: "الأسبوع التالي", on: at < last) { set(at + 1) })
    }
}
/// The sky of a page that stands on one answer: its own words when that came, the name alone before it, and if nothing came, why, and a way to ask again.
@MainActor func lowOf(_ url: String, high: CGFloat = 0, tall: CGFloat = 0, _ make: (J) -> Low) -> Low {
    let s = Store.shared
    if let d = s.kept(url) { var x: Low = make(d); if x.from.isEmpty { x.from = url }; return x }
    var x = Low()
    if let e = s.errors[url] {
        x.say = "تعذّر الاتصال"; x.line = say(e); x.failed = true
        return x.button(g("أعد المحاولة", "أعيدي المحاولة"), "refresh") { s.refresh(url) }
    }
    x.busy = true; x.high = high; x.tall = tall
    return x
}
/// «٩٤٪» with its sign on the left of the number, as it is written in Arabic, though no letter stands beside it.
func percent(_ n: Int) -> String { "\u{200F}" + ar(n) + "٪\u{200F}" }
private let few: [String] = ["ثلاثة", "أربعة", "خمسة", "ستّة", "سبعة", "ثمانية", "تسعة", "عشرة"], fewHers: [String] = ["ثلاث", "أربع", "خمس", "ستّ", "سبع", "ثماني", "تسع", "عشر"]
/// «ستّة أورادٍ جاهزة»: a number said as one says it, in a sentence. `f`: what is counted is feminine.
func manyOf(_ n: Int, _ one: String, _ two: String, _ some: String, _ all: String, f: Bool = false) -> String {
    if n == 1 { return one }
    if n == 2 { return two }
    if n >= 3 && n <= 10 { return (f ? fewHers[n - 3] : few[n - 3]) + " " + some }
    return ar(n) + " " + ((3...10).contains(n % 100) ? some : all)
}
/// The counted word alone, its number being drawn over it.
func wordOf(_ n: Int, _ one: String, _ two: String, _ some: String, _ all: String) -> String { n == 1 ? one : n == 2 ? two : (3...10).contains(n % 100) ? some : all }
/// «من سبع»: a number of things that are feminine, said alone.
func hersOf(_ n: Int) -> String { n == 1 ? "واحدة" : n == 2 ? "اثنتين" : n >= 3 && n <= 10 ? fewHers[n - 3] : ar(n) }
func hisOf(_ n: Int) -> String { n == 1 ? "واحد" : n == 2 ? "اثنين" : n >= 3 && n <= 10 ? few[n - 3] : ar(n) }
/// «خمسةٌ ينتظرون»: the number itself is who.
func theseOf(_ n: Int, _ one: String, _ two: String, _ some: String, _ all: String, f: Bool = false) -> String {
    if n == 1 { return one }
    if n == 2 { return two }
    if n > 10 || n < 1 { return ar(n) + " " + all }
    let word: String = f ? fewHers[n - 3] : few[n - 3]
    return (f && n == 8 ? "ثمانٍ" : word + "\u{064C}") + " " + some
}

/// Every measure of a low sky, from the window and from what is written in it.
struct LowPlan: Equatable {
    var W: CGFloat = 390, H: CGFloat = 844, T: CGFloat = 59, B: CGFloat = 34
    var small = false, wide = false, big = false
    var grow: CGFloat = 1
    var side: CGFloat = 18, barTop: CGFloat = 61, barHigh: CGFloat = 46
    /// The column of the words and of the page, and the margin on each side of it.
    var col: CGFloat = 342, edge: CGFloat = 24
    var top: CGFloat = 112, title: CGFloat = 28, titleHigh: CGFloat = 0, lines = 1
    var sub: CGFloat = 15, subHigh: CGFloat = 0, linkHigh: CGFloat = 0, linkSize: CGFloat = 14, rows = 1
    var under = "", beside = false
    var number: CGFloat = 54, aside = false, numberHigh: CGFloat = 0
    var noteHigh: CGFloat = 0
    var living = false, livingTop: CGFloat = 0, high: CGFloat = 0
    /// The line has left the sky and stands on the page: the words are large and the phone is small.
    var out = false
    /// Half of what sits on the seam, the peak of the page, the depth of its shoulders, and the height the light is spread over.
    var half: CGFloat = 0, S: CGFloat = 163, D: CGFloat = 33, L: CGFloat = 316
    /// How far the page has rolled when what sits on the seam comes to rest under the bar.
    var rest: CGFloat { max(0, S - half - barTop - barHigh - 4) }
    /// How much of the light is seen: only the upper sky, down to where the page begins.
    var part: CGFloat { min(1, (S + D) / max(1, L)) }
    /// A low sky is never more than a third of the screen and a little.
    private var over: Bool { S > 0.35 * H + 1 }

    /// `drop`: how much lower the words begin, when the bar has something at its foot.
    @MainActor static func of(_ z: CGSize, _ safe: EdgeInsets, _ type: DynamicTypeSize, _ low: Low, _ note: String, drop: CGFloat = 0) -> LowPlan {
        var p = LowPlan()
        p.W = max(280, z.width); p.T = safe.top; p.B = safe.bottom > 100 ? 34 : safe.bottom // more than that is the keyboard
        p.H = max(320, z.height + safe.top + safe.bottom)
        if UIDevice.current.userInterfaceIdiom == .phone { p.H = max(p.H, UIScreen.main.bounds.height) }
        p.wide = p.W >= 600; p.small = !p.wide && p.H < 700
        p.grow = SkyPlan.growth(type); p.big = type.isAccessibilitySize
        p.side = p.wide ? 32 : p.small ? 16 : 18; p.barTop = p.T + (p.wide ? 8 : 2); p.barHigh = p.small ? 44 : 46
        p.col = p.wide ? min(680, p.W - 64) : p.W - 48; p.edge = (p.W - p.col) / 2; p.D = min(48, 0.085 * p.W)
        p.half = low.tall / 2
        p.living = low.high > 0 && (low.must || !p.big)
        let must: Bool = low.failed || !note.isEmpty // it is said here or nowhere
        var spoken: CGFloat = p.lay(low, note, drop, line: true, whole: true)
        // What does not fit gives way in this order: the line goes down to the page, the sentence is smaller, the living line is not drawn.
        if p.over && !must && !low.line.isEmpty { spoken = p.lay(low, note, drop, line: false, whole: true) }
        if p.over { spoken = p.lay(low, note, drop, line: must || low.line.isEmpty, whole: false) }
        if p.over && p.living && !low.must { p.living = false; p.seat(low, spoken) }
        // White words stand only on the deep part of the light; the ticks may reach a little lower, the numbers under them may not.
        let line: CGFloat = p.living ? (p.livingTop + p.high) / (low.high > 30 ? 0.375 : 0.42) : 0
        p.L = max((p.S + p.D) / 0.62, max(spoken / 0.37, line))
        return p
    }
    /// Measures everything once, and says where the words end.
    private mutating func lay(_ low: Low, _ note: String, _ drop: CGFloat, line: Bool, whole: Bool) -> CGFloat {
        var end: CGFloat = barTop + barHigh + drop
        out = !line && !low.line.isEmpty
        if low.busy || !low.say.isEmpty { words(low, note, drop, whole); end = top + titleHigh + subHigh + linkHigh + numberHigh }
        else if !note.isEmpty { noteHigh = 18 * min(grow, 1.3); end += noteHigh }
        seat(low, end)
        return end
    }
    private mutating func seat(_ low: Low, _ from: CGFloat) {
        var end: CGFloat = from
        if living { livingTop = end + 9; high = low.high; end = livingTop + high }
        S = end + (half > 0 ? 10 + half : 17)
    }
    /// A sentence wider than its place shrinks a little, then takes two lines. A link stands beside the line when both have room.
    private mutating func words(_ low: Low, _ note: String, _ drop: CGFloat, _ whole: Bool) {
        let full: CGFloat = wide ? 32 : small ? 25 : 28, base: CGFloat = whole ? full : full * 0.786
        numberHigh = 0; linkHigh = 0; rows = 1; beside = false
        top = T + drop + (wide ? 64 : small ? 50 : 53); number = (small ? 48 : 54) * min(grow, 1.3)
        let tail: CGFloat = low.number.isEmpty ? 0 : wideOf(low.number, .semibold, number) + 4
        aside = tail > 0 && !big
        if tail > 0 && big { numberHigh = number * 1.15 }
        let room: CGFloat = col - (aside ? tail + 14 : 0)
        title = base * grow
        let long: CGFloat = wideOf(low.say, .bold, title)
        if long > room { title = max(title * 22 / 28, title * room / long * 0.985) }
        let now: CGFloat = long * title / (base * grow)
        lines = now > room ? min(3, Int((now * 1.08 / room).rounded(.up))) : 1
        titleHigh = lines == 1 ? title * 1.357 : title * 1.5 * CGFloat(lines)
        under = low.failed || note.isEmpty ? (out ? "" : low.line) : note
        sub = (wide ? 17 : 15) * grow; linkSize = 14 * min(grow, 1.4)
        let mark: CGFloat = under == note && !note.isEmpty ? sub * 1.1 + 7 : 0, one: CGFloat = sub * 1.4
        if low.busy { subHigh = one; return }
        let across: CGFloat = under.isEmpty ? 0 : wideOf(under, .medium, sub) + mark
        rows = across > room ? min(4, Int((across * 1.08 / room).rounded(.up))) : 1
        subHigh = under.isEmpty ? 0 : rows == 1 ? one : sub * 1.5 * CGFloat(rows)
        if low.link.isEmpty { return }
        let link: CGFloat = wideOf(low.link, .semibold, linkSize) + linkSize * 1.15 + 6
        beside = under.isEmpty || across + 18 + link <= room
        if beside { subHigh = max(subHigh, one) } else { linkHigh = 26 * min(grow, 1.4) }
    }
}

/// How far the page was pushed, told only to those who need it.
@MainActor @Observable final class LowSlide {
    private(set) var pull: CGFloat = 0
    /// 0 the sky under the bar, 1 the page.
    private(set) var paper: CGFloat = 0
    private(set) var solid = false
    /// The words of the sky are gone.
    private(set) var mute = false
    /// What sat on the seam rests under the bar.
    private(set) var held = false
    /// Pulled past ninety: ask again.
    private(set) var pulls = 0
    @ObservationIgnored private var ready = true
    func put(_ y: CGFloat, _ p: LowPlan, _ stays: Bool) {
        let s: CGFloat = max(0, y), up: CGFloat = max(0, -y), edge: CGFloat = max(4, p.S - p.T - 60), q: CGFloat = min(1, max(0, (s - edge) / 24))
        if up != pull { pull = up }
        if q != paper { paper = q }
        let a: Bool = q > 0.5, b: Bool = s >= 60, c: Bool = stays && s > p.rest
        if a != solid { solid = a }
        if b != mute { mute = b }
        if c != held { held = c }
        if up > 90 && ready { ready = false; pulls += 1 } else if up < 8 && !ready { ready = true }
    }
}

// ───── The frame of an inner page ─────
struct LowPage<C: View>: View {
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.colorScheme) private var scheme
    @Environment(\.course) private var course
    @State private var slide = LowSlide()
    @State private var asking = false
    let urls: [String], low: Low, wear: Wear, content: C
    private var s: Store { Store.shared }
    /// Read with every quarter of a minute, so that the colour turns with the hour while the page is open.
    private var hour: SkyHour { _ = s.tick; return SkyHour.now(scheme == .dark) }
    private var name: String { course?.title ?? (low.title.isEmpty ? titleOf(wear.href) : low.title) }
    /// With no network: that it is so, and when what is seen was kept. A page that asks the server nothing has nothing to say of it.
    private var note: String {
        let url: String = low.from.isEmpty ? urls.first ?? "" : low.from
        return low.own || url.isEmpty ? "" : lowNote(url, low.failed)
    }
    var body: some View {
        GeometryReader { g in
            let p: LowPlan = LowPlan.of(g.size, g.safeAreaInsets, type, low, note, drop: course == nil ? 0 : 9)
            scroll(p)
                .background(alignment: .top) { LowBack(p: p, hour: hour, slide: slide).frame(width: p.W, height: p.H, alignment: .top).ignoresSafeArea() }
                .overlay(alignment: .top) {
                    LowBar(p: p, low: low, name: name, note: p.noteHigh > 0 ? note : "", wear: wear, slide: slide, asking: asking)
                        .frame(width: p.W, height: p.H, alignment: .top).ignoresSafeArea().accessibilitySortPriority(9)
                }
        }
        .onChange(of: slide.pulls) { ask() }
        .onChange(of: slide.solid, initial: true) { tell() }.onChange(of: low.meet) { tell() }.onAppear { tell() }
    }
    /// The clock above is white over the sky, and the phone's own over the page.
    private func tell() { Sight.shared.sky(wear.href, !slide.solid, low.meet) }
    private func ask() {
        if asking || urls.isEmpty { return }
        asking = true; buzz()
        Task {
            let from: Int = nowMs()
            for u in urls { await s.load(u) }
            try? await Task.sleep(for: .milliseconds(max(0, 700 - nowMs() + from))); asking = false
        }
    }
    private func scroll(_ p: LowPlan) -> some View {
        ScrollViewReader { r in
            ScrollView {
                VStack(spacing: 0) {
                    LowFront(p: p, low: low, slide: slide).frame(width: p.W, height: p.S, alignment: .top).id("top")
                    sheet(p)
                    if Studio.demo { Color.clear.frame(height: 1).id("end") }
                }
                .frame(width: p.W).background { meter(p) }
            }
            .scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively).ignoresSafeArea(.container, edges: .vertical)
            .task { await pose(r) }
            .onChange(of: Sight.shared.again) { if wear.root && s.here == wear.href { withAnimation(.easeOut(duration: 0.35)) { r.scrollTo("top", anchor: .top) } } }
        }
    }
    private func meter(_ p: LowPlan) -> some View {
        GeometryReader { b in
            Color.clear.onChange(of: b.frame(in: .scrollView(axis: .vertical)).minY, initial: true) { _, y in slide.put(-y, p, low.stays) }
                .onChange(of: p) { slide.put(-b.frame(in: .scrollView(axis: .vertical)).minY, p, low.stays) }
        }
    }
    private func foot(_ p: LowPlan) -> CGFloat {
        if let c = course { return max(c.foot, p.B) + 26 + (Recite.shared.mini ? 74 : 0) }
        let bar: CGFloat = wear.alone ? p.B + 28 : max(8, p.B - 6) + 122
        return bar + (Recite.shared.mini ? 74 : 0)
    }
    private func sheet(_ p: LowPlan) -> some View {
        let head: CGFloat = low.who != nil ? p.half + 11 : p.half > 0 ? p.half + 20 : 32
        return VStack(alignment: .leading, spacing: 30) { if let w = low.who { LowWho(w: w) }; if p.out { Words(low.line, 15, .medium) }; content }
            .environment(\.gap, 30).environment(\.told, low.failed)
            .padding(.top, head).padding(.bottom, foot(p)).frame(width: p.col, alignment: .topLeading)
            .frame(width: p.W).frame(minHeight: max(0, p.H - p.S), alignment: .top)
            .background { SheetBack(d: p.D) }
            .overlay(alignment: .top) { seat(p).alignmentGuide(.top) { (d: ViewDimensions) -> CGFloat in d.height / 2 } }
            .modifier(Settle())
    }
    /// It rolls with the page; where it stays, it comes to rest under the bar and the page goes on beneath it.
    private func seat(_ p: LowPlan) -> some View {
        let stop: CGFloat = low.stays ? p.barTop + p.barHigh + 4 : -100_000
        return ZStack { if let v = low.seat { v.frame(maxWidth: p.col).padding(.horizontal, p.edge) } }
            .visualEffect { c, g in c.offset(y: max(0, stop - g.frame(in: .scrollView(axis: .vertical)).minY)) }
            .accessibilitySortPriority(6)
    }
    /// The pictures GitHub takes of the page further down.
    private func pose(_ r: ScrollViewProxy) async {
        let to: String = Studio.look("MQ_DOWN"); if to.isEmpty { return }
        try? await Task.sleep(for: .seconds(5)); r.scrollTo(to == "end" ? "end" : "sheet", anchor: to == "end" ? .bottom : .top)
    }
}
/// «بلا اتصال، وهذا آخر ما حُفظ ٥:٥٠»
@MainActor func lowNote(_ url: String, _ failed: Bool = false) -> String {
    let s = Store.shared
    if !s.offline || failed { return "" }
    let at: Int = url.isEmpty ? 0 : s.answered(url)
    if at == 0 { return "بلا اتصال" }
    let d: String = day(at, s.tick), t: String = d == "اليوم" ? String(clock(at).prefix { $0 != " " }) : d
    return "بلا اتصال، وهذا آخر ما حُفظ " + t
}
/// The page rises a little into its place the first time it is seen.
struct Settle: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var low = true
    func body(content: Content) -> some View {
        content.offset(y: low && !calm ? 16 : 0).onAppear { if low { withAnimation(Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.42)) { low = false } } }
    }
}
/// The name of the one the page is about, and one line, in the middle under the face.
private struct LowWho: View {
    let w: Who
    var body: some View {
        VStack(spacing: 2) { Words(w.name, 28, .bold, center: true).accessibilityAddTraits(.isHeader); if !w.line.isEmpty { Words(w.line, 15, .regular, center: true) } }
            .frame(maxWidth: .infinity).padding(.bottom, -4).accessibilityElement(children: .combine)
    }
}

/// The light of the sky: the home's own in its upper part alone, so that its foot is still deep; and three rings of light that rise from under the page.
struct LowBack: View {
    let p: LowPlan, hour: SkyHour, slide: LowSlide
    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                ZStack { LinearGradient(stops: hour.upper(p.part), startPoint: .top, endPoint: .bottom).id(hour).transition(.opacity) }
                    .animation(.easeInOut(duration: 1.2), value: hour)
                rings
            }.frame(width: p.W, height: p.S + p.D + slide.pull, alignment: .top).clipped()
            SheetFoot
        }.frame(width: p.W, height: p.H, alignment: .top).clipped().accessibilityHidden(true)
    }
    private var rings: some View {
        let k: CGFloat = min(p.W, 560) / 390, y: CGFloat = p.S + 66, l: [Double] = hour == .night ? [0.05, 0.04, 0.03] : [0.07, 0.05, 0.04]
        return Canvas { g, z in
            let far: [CGFloat] = [140, 215, 300]
            for i in 0..<3 {
                let r: CGFloat = far[i] * k
                g.fill(Path(ellipseIn: CGRect(x: z.width / 2 - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(l[i])))
            }
        }.frame(width: p.W, height: p.S + p.D)
    }
}
/// How far something that began at the top of the page has gone up with it, and what is left of it on the way.
private func risen(_ g: GeometryProxy) -> CGFloat { max(0, -g.frame(in: .scrollView(axis: .vertical)).minY) }
private func fading(_ g: GeometryProxy) -> Double { Double(max(0, 1 - risen(g) / 70)) }
/// The sentence, its line and the living line. They climb at half the page's speed, and are gone at seventy.
struct LowFront: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    let p: LowPlan, low: Low, slide: LowSlide
    var body: some View {
        let slow: CGFloat = calm ? 0 : 0.5
        ZStack(alignment: .top) {
            if low.busy || !low.say.isEmpty { LowWords(p: p, low: low).padding(.top, p.top) }
            if p.living, let v = low.living { v.frame(width: p.col, height: p.high).padding(.top, p.livingTop).accessibilitySortPriority(7) }
            if !Studio.look("MQ_DOWN").isEmpty { mark }
        }
        .frame(width: p.W, height: p.S, alignment: .top)
        .allowsHitTesting(!slide.mute).accessibilityHidden(slide.mute)
        .visualEffect { c, g in c.offset(y: risen(g) * slow).opacity(fading(g)) }
    }
    private var mark: some View { VStack(spacing: 0) { Color.clear.frame(width: 1, height: max(1, p.S - p.T - 40)); Color.clear.frame(width: 1, height: 1).id("sheet") }.allowsHitTesting(false).accessibilityHidden(true) }
}
/// The words themselves: used also where the sky does not roll.
struct LowWords: View {
    let p: LowPlan, low: Low
    private var whole: String { [low.say, low.heard.isEmpty ? low.number : low.heard, p.under].filter { !$0.isEmpty }.joined(separator: "، ") }
    private var noted: Bool { !low.failed && p.under != low.line }
    var body: some View {
        Group { if low.busy { bars } else { speech } }.frame(width: p.col, alignment: .leading)
    }
    private var bars: some View {
        VStack(alignment: .leading, spacing: 13) { Capsule().fill(.white.opacity(0.16)).frame(width: 200, height: 26); Capsule().fill(.white.opacity(0.16)).frame(width: 130, height: 14) }
            .padding(.top, 6).accessibilityElement().accessibilityLabel("لحظة…")
    }
    private var speech: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 0) { sentence; second }.frame(maxWidth: .infinity, alignment: .leading)
                if p.aside { number }
            }
            if !p.aside && !low.number.isEmpty { number.frame(height: p.numberHigh) }
        }
    }
    private var sentence: some View {
        Text(low.say).font(.custom(Plex.bold.rawValue, fixedSize: p.title)).foregroundStyle(.white).lineLimit(p.lines).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
            .seated(p.titleHigh).contentTransition(.opacity).animation(.easeInOut(duration: 0.25), value: low.say)
            .accessibilityLabel(whole).accessibilityAddTraits(.isHeader).accessibilitySortPriority(8)
    }
    private var number: some View {
        Text(low.number).font(.custom(Plex.semibold.rawValue, fixedSize: p.number)).foregroundStyle(.white).lineLimit(1).fixedSize()
            .seated(p.number * 1.04).contentTransition(.opacity).animation(.easeInOut(duration: 0.25), value: low.number).accessibilityHidden(true)
    }
    @ViewBuilder private var second: some View {
        if p.beside { HStack(spacing: 18) { if !p.under.isEmpty { under }; link }.frame(height: p.subHigh) }
        else { if !p.under.isEmpty { under.frame(height: p.subHigh) }; if !low.link.isEmpty { link.frame(height: p.linkHigh) } }
    }
    private var under: some View {
        HStack(spacing: 7) {
            if noted { Icon("bell-off", p.sub * 1.07, .white, weight: 2) }
            Text(p.under).font(.custom(Plex.medium.rawValue, fixedSize: p.sub)).lineLimit(p.rows).minimumScaleFactor(0.8).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }.foregroundStyle(.white).accessibilityHidden(true)
    }
    /// Small to the eye, and wide enough for the finger.
    private var link: some View {
        Button { buzz(); low.ease() } label: {
            HStack(spacing: 6) { if !low.linkIcon.isEmpty { Icon(low.linkIcon, p.linkSize * 1.15, .white, weight: 2.1) }; Text(low.link).font(.custom(Plex.semibold.rawValue, fixedSize: p.linkSize)).foregroundStyle(.white).lineLimit(1) }
                .frame(height: max(24, p.linkSize * 1.5)).padding(.vertical, 10).padding(.horizontal, 6).contentShape(Rectangle())
        }.buttonStyle(Sunk()).padding(.vertical, -10).padding(.horizontal, -6).accessibilitySortPriority(7)
    }
}

/// Above everything: his face or the way back, the page's name, and what its end offers. Over the page it takes the page's own paper.
struct LowBar: View {
    @Environment(\.course) private var course
    let p: LowPlan, low: Low, name: String, note: String, wear: Wear, slide: LowSlide, asking: Bool
    private var s: Store { Store.shared }
    private var solid: Bool { slide.solid }
    private var ink: Color { solid ? Purple : .white }
    private var unread: Int { s.data["/notices"]?["unread"].i ?? 0 }
    private var size: CGFloat { 18 * min(1.3, p.grow) }
    private var shown: String { solid && !low.then.isEmpty && course == nil ? low.then : name }
    private var tally: String { course?.tally ?? low.tally }
    var body: some View {
        HStack(spacing: 11) { lead; names; ends }
            .padding(.horizontal, p.side).frame(height: p.barHigh).padding(.top, p.barTop).padding(.bottom, 8 + p.noteHigh)
            .background(alignment: .top) { paper.opacity(Double(slide.paper)).allowsHitTesting(solid).accessibilityHidden(true) }
            .overlay(alignment: .top) { if let c = course { Paces(l: c.steps, paper: solid).padding(.horizontal, p.edge).padding(.top, p.barTop + p.barHigh + 2 + p.noteHigh) } }
            .animation(.easeOut(duration: 0.18), value: solid).accessibilityElement(children: .contain)
    }
    /// Whole, so that no word of the page is half seen behind the name, and soft at its edge. It reaches lower when something rests under it.
    private var paper: some View {
        let more: CGFloat = (slide.held ? p.half * 2 + 6 : 0) + (course == nil ? 0 : 8)
        return VStack(spacing: 0) { SheetPaper; LinearGradient(colors: [SheetPaper, SheetPaper.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 14) }
            .frame(height: p.barTop + p.barHigh + 14 + p.noteHigh + more)
    }
    @ViewBuilder private var lead: some View {
        if wear.root { face } else { LowCircle(icon: "back", about: "رجوع", solid: solid) { if s.here == wear.href { s.stepBack() } } } // two quick touches go back once
    }
    private var face: some View {
        let fill = LinearGradient(colors: solid ? [Tint, Tint2] : [.white, rgbOf(0xE4DCFB)], startPoint: UnitPoint(x: 0, y: 0), endPoint: UnitPoint(x: 1, y: 1))
        return Button { buzz(); s.go("/app/me") } label: {
            Text(initial(s.me?.name ?? "")).font(.custom(Plex.bold.rawValue, fixedSize: 18)).foregroundStyle(solid ? Purple : Tones.ink).frame(width: 42, height: 42).background(fill, in: Circle()).padding(3).contentShape(Circle())
        }.buttonStyle(Sunk(to: 0.92)).padding(-3).accessibilityLabel("حسابي")
    }
    private var names: some View {
        Text(shown).font(.custom(Plex.semibold.rawValue, fixedSize: size)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6)
            .accessibilityAddTraits(.isHeader).frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .bottomLeading) { if !note.isEmpty { line.offset(y: 21).fixedSize() } }
            .allowsHitTesting(false) // a finger that begins here scrolls the page
    }
    private var line: some View { HStack(spacing: 6) { Icon("bell-off", 14, ink, weight: 2); Text(note).font(.custom(Plex.medium.rawValue, fixedSize: 12.5 * min(1.3, p.grow))).foregroundStyle(ink).lineLimit(1) } }
    @ViewBuilder private var ends: some View {
        if asking { ProgressView().tint(ink).controlSize(.small) }
        if !tally.isEmpty { Text(tally).font(.custom(Plex.semibold.rawValue, fixedSize: 15 * min(1.3, p.grow))).foregroundStyle(ink).lineLimit(1).fixedSize() }
        ForEach(low.ends) { x in LowCircle(icon: x.icon, about: x.about, solid: solid, on: x.on, act: x.act) }
        if !low.arrows.isEmpty { pill }
        if wear.root { bell }
    }
    private var pill: some View {
        HStack(spacing: 0) {
            ForEach(low.arrows) { x in
                Button { buzz(); x.act() } label: { Icon(x.icon, 20, ink, weight: 2.1).opacity(x.on ? 1 : 0.4).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(Sunk(to: 0.9)).disabled(!x.on).accessibilityLabel(x.about)
            }
        }.background { Capsule().fill(solid ? Tint : .white.opacity(0.16)) }
    }
    private var bell: some View {
        LowCircle(icon: "bell", about: unread > 0 ? "الإشعارات، \(ar(unread)) لم تُقرأ" : "الإشعارات", solid: solid) { s.go("/app/notices") }.overlay(alignment: .topTrailing) { if unread > 0 { count_ } }
    }
    private var count_: some View {
        Text(unread > 9 ? "٩+" : ar(unread)).font(.custom(Plex.semibold.rawValue, fixedSize: 11)).foregroundStyle(.white).padding(.horizontal, 4).frame(minWidth: 18, minHeight: 18).frame(height: 18).background(Leafy, in: Capsule()).offset(x: 2, y: -2).allowsHitTesting(false).accessibilityHidden(true)
    }
}
/// The steps of the session as short strokes, one for each: over the sky, or on the page.
struct Paces: View {
    @Environment(\.colorScheme) private var scheme
    let l: [Int], paper: Bool
    private func ink(_ n: Int) -> Color {
        if n == 2 { return paper ? LitTick : rgbOf(scheme == .dark ? 0x97D77B : 0x86CE68) }
        if n == 1 { return paper ? Purple : .white }
        return paper ? Tint2 : .white.opacity(0.3)
    }
    var body: some View {
        HStack(spacing: 5) { ForEach(Array(l.enumerated()), id: \.offset) { x in Capsule().fill(ink(x.element)).frame(height: 3) } }.accessibilityHidden(true).allowsHitTesting(false)
    }
}
struct LowCircle: View {
    let icon: String, about: String, solid: Bool, on: Bool, act: () -> Void
    init(icon: String, about: String, solid: Bool, on: Bool = true, act: @escaping () -> Void) { self.icon = icon; self.about = about; self.solid = solid; self.on = on; self.act = act }
    var body: some View {
        Button { buzz(); act() } label: { Icon(icon, 21, solid ? Purple : .white, weight: 1.9).opacity(on ? 1 : 0.4).frame(width: 44, height: 44).background { Circle().fill(solid ? Tint : .white.opacity(0.16)) }.contentShape(Circle()) }
            .buttonStyle(Sunk(to: 0.92)).disabled(!on).accessibilityLabel(about)
    }
}

/// The same words where a page stands inside another and has no sky of its own: a violet strip at its head, and under it what would have sat on the seam.
struct LowStrip: View {
    @Environment(\.dynamicTypeSize) private var type
    let low: Low
    /// What only tells how things stand was said by the page around it: what one chooses with, asks for, or must know, is not left out.
    private var empty: Bool { low.living != nil ? !low.must && low.ends.isEmpty && low.seat == nil : low.say.isEmpty && low.ends.isEmpty }
    var body: some View {
        if !empty && !low.busy { strip }
        if let v = low.seat { v.frame(maxWidth: .infinity) }
    }
    private var strip: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 0) { Words(low.say, 20, .bold, .white); if !low.line.isEmpty { Words(low.line, 14, .medium, .white) } }.frame(maxWidth: .infinity, alignment: .leading)
                if !low.number.isEmpty { Words(low.number, 30, .semibold, .white) }
                ForEach(low.ends) { x in LowCircle(icon: x.icon, about: x.about, solid: false, on: x.on, act: x.act) }
            }
            if let v = low.living, low.must || !type.isAccessibilitySize { v.frame(height: low.high) }
        }.padding(.horizontal, 18).padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading).background(DeepFill, in: shape)
    }
}

// ───── What may sit on the seam ─────
private struct LowDeed: View {
    let t: String, icon: String, live: Bool, on: Bool, act: () -> Void
    var body: some View { SeamBtn(t, icon, live: live, act: act).disabled(!on).opacity(on ? 1 : 0.75) }
}
/// The chooser: paper that floats, and the violet seat of what is chosen.
struct SeatSeg<X: Hashable>: View {
    let list: [(X, String)], value: X, pick: (X) -> Void
    private var at: Int? { list.firstIndex { $0.0 == value } }
    var body: some View {
        HStack(spacing: 0) {
            ForEach(list, id: \.0) { k, t in
                Button { buzz(); pick(k) } label: { word(t, k == value) }.buttonStyle(.plain).accessibilityAddTraits(k == value ? .isSelected : [])
            }
        }
        .background { if let i = at { place(i) } }.padding(4).frame(height: 48)
        .background { Capsule().fill(SheetPaper).shadow(color: Below.opacity(0.22), radius: 11, y: 9) }
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: value)
    }
    private func word(_ t: String, _ on: Bool) -> some View {
        Text(t).font(.custom((on ? Plex.semibold : Plex.medium).rawValue, size: 15, relativeTo: .subheadline)).foregroundStyle(on ? .white : Purple).lineLimit(1).minimumScaleFactor(0.6)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge).padding(.horizontal, 5).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
    }
    private func place(_ i: Int) -> some View {
        GeometryReader { b in
            let w: CGFloat = b.size.width / CGFloat(max(1, list.count))
            Capsule().fill(PurpleFill).frame(width: w).offset(x: w * CGFloat(i))
        }
    }
}
/// The search: words, and a microphone at their end.
struct SeatFind: View {
    @Binding var text: String
    let prompt: String, mic: (() -> Void)?
    @FocusState private var focused: Bool
    init(_ text: Binding<String>, _ prompt: String, mic: (() -> Void)? = nil) { _text = text; self.prompt = prompt; self.mic = mic }
    var body: some View {
        HStack(spacing: 10) {
            Icon("search", 21, weight: 2)
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Purple.opacity(0.75))).font(.custom(Plex.regular.rawValue, size: 15.5, relativeTo: .body)).foregroundStyle(Purple).autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.search).focused($focused).accessibilityLabel(prompt)
            tail
        }
        .padding(.leading, 18).padding(.trailing, 6).frame(minHeight: 52)
        .background { Capsule().fill(SheetPaper).shadow(color: Below.opacity(0.22), radius: 11, y: 9) }.contentShape(Capsule()).onTapGesture { focused = true }
    }
    @ViewBuilder private var tail: some View {
        if !text.isEmpty { Button { text = "" } label: { Icon("close", 19).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("امسحه") }
        else if let mic { Button { buzz(); focused = false; mic() } label: { Icon("mic", 21).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(g("قل ما تريد", "قولي ما تريدين")) }
        else if Ear.shared.able { Dictate($text) }
    }
}
/// A search lower in the page: the same, in the page's own tray.
struct PageFind: View {
    @Binding var text: String
    let prompt: String
    @FocusState private var focused: Bool
    init(_ text: Binding<String>, _ prompt: String) { _text = text; self.prompt = prompt }
    var body: some View {
        HStack(spacing: 10) {
            Icon("search", 19, weight: 2)
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Purple.opacity(0.75))).font(.custom(Plex.regular.rawValue, size: 15.5, relativeTo: .body)).foregroundStyle(Purple).autocorrectionDisabled().submitLabel(.search).focused($focused).accessibilityLabel(prompt)
            if !text.isEmpty { Button { text = "" } label: { Icon("close", 18).frame(width: 40, height: 40).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("امسحه") }
        }.padding(.leading, 16).padding(.trailing, 6).frame(minHeight: 48).background(Tint, in: Capsule()).contentShape(Capsule()).onTapGesture { focused = true }
    }
}
/// The face within an edge of paper. `sign`: what kind of thing is asked about him.
struct SeatFace: View {
    let name: String, f: Bool, sign: String
    var size: CGFloat = 92
    var body: some View {
        Ava(name, f, size - 8).padding(4).background { Circle().fill(SheetPaper).shadow(color: Below.opacity(0.2), radius: 11, y: 9) }
            .overlay(alignment: .bottomTrailing) {
                if !sign.isEmpty { Icon(sign, 18, Green, weight: 2.1).frame(width: 32, height: 32).background(Wash, in: Circle()).padding(3).background(SheetPaper, in: Circle()).offset(x: 6, y: 2) }
            }.accessibilityHidden(true)
    }
}

// ───── The living lines ─────
/// One tick: how high it stands, and what it says. At rest, marked in white, or done in green.
struct Stick: Equatable {
    enum Say { case rest, lit, done }
    let say: Say, high: CGFloat
    init(_ say: Say = .rest, _ high: CGFloat = 8) { self.say = say; self.high = high }
}
/// The same tick so many times: a seat of them.
func seatOf(_ b: Stick, _ n: Int = 5) -> [Stick] { Array(repeating: b, count: n) }
struct Sticks: View {
    @Environment(\.colorScheme) private var scheme
    let l: [[Stick]]
    /// One group alone stands in the middle of its seat; otherwise it runs from the start.
    var seated = false
    var body: some View {
        let night: Bool = scheme == .dark, one: Bool = l.count == 1 && !seated
        Canvas { c, z in beatsOf(c, z, l, night, one) }.environment(\.layoutDirection, .leftToRight).frame(height: 30).modifier(Birth()).allowsHitTesting(false)
    }
}
/// The first of them stands at the right, where the line begins.
private func beatsOf(_ c: GraphicsContext, _ z: CGSize, _ l: [[Stick]], _ night: Bool, _ one: Bool) {
    let w: CGFloat = z.width, y: CGFloat = z.height / 2, seat: CGFloat = w / CGFloat(max(1, l.count))
    let green: Color = rgbOf(night ? 0x97D77B : 0x86CE68), rest: Color = .white.opacity(night ? 0.3 : 0.42)
    for (i, g) in l.enumerated() where !g.isEmpty {
        let between: CGFloat = CGFloat(max(1, g.count - 1)), free: CGFloat = one ? w - 2.8 : max(seat * 0.45, seat - 13), most: CGFloat = one ? (g.count >= 20 ? 40 : 14) : 8
        let gap: CGFloat = min(most, free / between), fat: CGFloat = min(2.8, max(1, gap * 0.6))
        let from: CGFloat = one ? 1.4 : seat * CGFloat(i) + (seat - gap * CGFloat(g.count - 1)) / 2
        for (k, b) in g.enumerated() {
            let x: CGFloat = w - from - gap * CGFloat(k), h: CGFloat = max(0, b.high - fat) / 2
            var q = Path()
            q.move(to: CGPoint(x: x, y: y - h)); q.addLine(to: CGPoint(x: x, y: y + h))
            c.stroke(q, with: .color(b.say == .done ? green : b.say == .lit ? .white : rest), style: StrokeStyle(lineWidth: fat, lineCap: .round))
        }
    }
}
/// Born once, from where the line begins.
struct Birth: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var x: CGFloat = 0
    func body(content: Content) -> some View {
        content.mask { Rectangle().padding(-6).scaleEffect(x: calm ? 1 : x, y: 1, anchor: UnitPoint(x: 1, y: 0.5)) }
            .onAppear { if x < 1 { withAnimation(.easeOut(duration: 0.5)) { x = 1 } } }
    }
}
/// The numeral under a tick: white on the sky, or ink in a white circle when it is the chosen one.
struct UnderTick: View {
    let t: String, on: Bool
    var body: some View {
        Text(t).font(.custom(Plex.semibold.rawValue, fixedSize: 13.5)).foregroundStyle(on ? Tones.ink : .white).lineLimit(1).fixedSize().frame(width: 30, height: 30).background { if on { Circle().fill(.white) } }
    }
}

/// One day of seven: its name, and how many meetings it has.
struct WeekDay: Identifiable, Equatable { let at: Int, name: String, n: Int; var id: Int { at } }
/// Seven days from `from`, by Amman's clock, and what stands in each.
func weekOf(_ from: Int, names: [String] = [], _ n: (Int) -> Int) -> [WeekDay] {
    var out: [WeekDay] = []
    for i in 0..<7 {
        let d: Int = from + i * DAY
        out.append(WeekDay(at: d, name: i < names.count ? names[i] : short(DAYS[weekDay(d, AMMAN)]), n: n(d)))
    }
    return out
}
/// The week in the sky: under each day a tick for every meeting. When a day has more than five, a tick stands for two or three, so that none has more than five.
struct Week: View {
    @Environment(\.colorScheme) private var scheme
    let l: [WeekDay], at: Int, swipe: (Int) -> Void, pick: (Int) -> Void
    init(_ l: [WeekDay], _ at: Int, swipe: @escaping (Int) -> Void = { _ in }, pick: @escaping (Int) -> Void) { self.l = l; self.at = at; self.swipe = swipe; self.pick = pick }
    private var per: Int { max(1, ((l.map { $0.n }.max() ?? 0) + 4) / 5) }
    var body: some View {
        HStack(spacing: 0) { ForEach(Array(l.enumerated()), id: \.element.id) { i, x in day(i, x) } }
            .padding(.horizontal, -12).frame(height: 82).contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 24, coordinateSpace: .global).onEnded { v in turn(v.translation) })
    }
    /// A finger that went along the week, not down the page: to the right comes the next.
    private func turn(_ t: CGSize) { if abs(t.width) > 56 && abs(t.width) > abs(t.height) * 1.8 { swipe(t.width > 0 ? 1 : -1) } }
    private func day(_ i: Int, _ x: WeekDay) -> some View {
        let on: Bool = i == at, no: String = dateNo(x.at, TimeZone(secondsFromGMT: AMMAN / 1000) ?? .current)
        return Button { buzz(); pick(i) } label: {
            VStack(spacing: 0) {
                Text(x.name).font(.custom((on ? Plex.bold : Plex.medium).rawValue, fixedSize: 13)).lineLimit(1).minimumScaleFactor(0.7).seated(18)
                Text(no).font(.custom(Plex.semibold.rawValue, fixedSize: 21)).foregroundStyle(on ? Tones.ink : .white).frame(width: 42, height: 42)
                    .background { if on { Circle().fill(.white).background { Circle().fill(.white.opacity(0.14)).padding(-7) } } }.padding(.top, 4)
                strokes(x.n, on).frame(height: 13).padding(.top, 5)
            }.foregroundStyle(.white).frame(maxWidth: .infinity).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("\(x.name) \(no)، \(meetingsText(x.n))").accessibilityAddTraits(on ? .isSelected : [])
    }
    private func strokes(_ n: Int, _ on: Bool) -> some View {
        let k: Int = (n + per - 1) / per, green: Color = rgbOf(scheme == .dark ? 0x97D77B : 0x86CE68)
        return HStack(spacing: 4) { ForEach(0..<k, id: \.self) { _ in Capsule().fill(on ? green : .white).frame(width: 2.8, height: on ? 13 : 11) } }
    }
}

// ───── Small pieces of the page ─────
/// Somebody's own words: a green line at their start, and no box.
struct Quote: View {
    let t: String
    init(_ t: String) { self.t = t }
    var body: some View {
        Text(t).font(.custom(Plex.regular.rawValue, size: 15.5, relativeTo: .body)).lineSpacing(3).foregroundStyle(Purple).fixedSize(horizontal: false, vertical: true)
            .padding(.leading, 17).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .leading) { Capsule().fill(rgbOf(0x78C45C)).frame(width: 3) }
    }
}
/// What is counted, side by side: large numbers over their words. What is nothing is not said, and there are three; four in the month.
struct Nums: View {
    let l: [(String, String)]
    init(_ l: [(String, String)], most: Int = 3) { self.l = Array(l.filter { $0.0 != "٠" && !$0.0.isEmpty }.prefix(most)) }
    var body: some View {
        if !l.isEmpty {
            HStack(alignment: .top, spacing: 6) {
                ForEach(l, id: \.1) { x in
                    VStack(spacing: 0) { Words(x.0, 32, .semibold, lines: 1).minimumScaleFactor(0.5); Words(x.1, 14, .regular, lines: 1).minimumScaleFactor(0.6) }.frame(maxWidth: .infinity).accessibilityElement(children: .combine)
                }
            }
        }
    }
}
/// Words that sift a list: the chosen one bold over a green line.
struct Filters: View {
    let l: [(String, String)], value: String, pick: (String) -> Void
    init(_ l: [(String, String)], _ value: String, pick: @escaping (String) -> Void) { self.l = l; self.value = value; self.pick = pick }
    var body: some View { Glide { HStack(spacing: 20) { ForEach(l, id: \.0) { x in word(x.0, x.1) } } }.scrollClipDisabled() }
    private func word(_ k: String, _ t: String) -> some View {
        let on: Bool = k == value
        return Button { buzz(); pick(k) } label: {
            Words(t, 15, on ? .bold : .medium, lines: 1).frame(minHeight: 44).overlay(alignment: .bottom) { if on { Capsule().fill(rgbOf(0x78C45C)).frame(height: 3).padding(.bottom, 4) } }.contentShape(Rectangle())
        }.buttonStyle(Sunk()).accessibilityAddTraits(on ? .isSelected : [])
    }
}
/// A quiet deed in ink: a sign and its word, wide enough for a finger.
struct InkLink: View {
    let t: String, icon: String, on: Bool, act: () -> Void
    init(_ t: String, _ icon: String = "", on: Bool = true, act: @escaping () -> Void) { self.t = t; self.icon = icon; self.on = on; self.act = act }
    var body: some View {
        Button { buzz(); act() } label: { HStack(spacing: 9) { if !icon.isEmpty { Icon(icon, 18, weight: 1.9) }; Words(t, 15, .semibold) }.opacity(on ? 1 : 0.5).frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(Sunk()).disabled(!on)
    }
}
/// Several of them, on as many lines as they need.
struct Ways: View {
    let l: [Entry]
    var body: some View { if !l.isEmpty { Flow(gap: 26, line: 0) { ForEach(l) { x in InkLink(x.id, x.icon, act: x.act) } }.frame(maxWidth: .infinity, alignment: .leading) } }
}
/// The deed at the end of a work, green and as wide as the page. When the work is long it does not wait below the fold: it floats over the bar until its own place comes.
struct WorkDeed: View {
    @Environment(\.wear) private var wear
    @Environment(\.course) private var course
    let t: String, icon: String, on: Bool, act: () -> Void
    init(_ t: String, _ icon: String = "check", on: Bool = true, act: @escaping () -> Void) { self.t = t; self.icon = icon; self.on = on; self.act = act }
    /// On a little phone it would lie over the very words he reads: there it waits in its own place.
    private var floats: Bool { UIScreen.main.bounds.height >= 700 }
    /// Over the bar or the session's two buttons, and over the small player when something is heard.
    private var foot: CGFloat {
        if wear == nil { return 14 }
        let sound: CGFloat = Recite.shared.mini ? 74 : 0
        if let c = course { return c.foot + 12 + sound }
        return (wear?.alone == true ? 44 : 122) + sound
    }
    var body: some View {
        let under: CGFloat = foot, up: Bool = floats
        SeamBtn(t, icon, wide: true, act: act).disabled(!on).opacity(on ? 1 : 0.6).visualEffect { c, g in c.offset(y: up ? lift(g, under) : 0) }.zIndex(2)
    }
}
private func lift(_ g: GeometryProxy, _ foot: CGFloat) -> CGFloat {
    let b: CGRect = g.bounds(of: .scrollView(axis: .vertical)) ?? .zero
    return b.height > 200 ? min(0, b.maxY - foot - g.size.height) : 0
}
/// Rows of one thing after another, a hair between them.
struct Ruled<X: Identifiable, R: View>: View {
    let l: [X], row: (X) -> R
    init(_ l: [X], @ViewBuilder row: @escaping (X) -> R) { self.l = l; self.row = row }
    var body: some View {
        LazyVStack(spacing: 0) { ForEach(Array(l.enumerated()), id: \.element.id) { i, x in VStack(spacing: 0) { if i > 0 { Sep() }; row(x) }.frame(maxWidth: .infinity, alignment: .leading) } }
    }
}
/// The number of a day over its name, or an hour over its part: what leads a row of dates.
struct Lead: View {
    let top: String, under: String, large: Bool
    init(_ top: String, _ under: String, large: Bool = true) { self.top = top; self.under = under; self.large = large }
    var body: some View {
        VStack(spacing: 0) { Words(top, large ? 22 : 17, large ? .semibold : .bold, lines: 1).minimumScaleFactor(0.6); if !under.isEmpty { Words(under, 13, .regular, lines: 1).minimumScaleFactor(0.6) } }.frame(width: 50)
    }
}
/// A row whose beginning is not a sign: a day, an hour, a face with its week.
struct LeadRow<A: View, E: View>: View {
    let title: String, sub: String, more: String, act: (() -> Void)?, lead: A, end: E
    /// `more`: what must be done about it, said louder than the line over it.
    init(_ title: String, _ sub: String = "", more: String = "", act: (() -> Void)? = nil, @ViewBuilder lead: () -> A, @ViewBuilder end: () -> E) { self.title = title; self.sub = sub; self.more = more; self.act = act; self.lead = lead(); self.end = end() }
    private var row: some View {
        HStack(spacing: 14) {
            lead
            VStack(alignment: .leading, spacing: 0) { Words(title, 16.5, .semibold); if !sub.isEmpty { Words(sub, 14, .regular) }; if !more.isEmpty { Words(more, 14, .semibold) } }.frame(maxWidth: .infinity, alignment: .leading)
            end
        }.padding(.vertical, 8).frame(minHeight: 66).contentShape(Rectangle())
    }
    var body: some View { if let act { Button { buzz(); act() } label: { row }.buttonStyle(Sunk(to: 0.98)) } else { row } }
}
extension LeadRow where E == EmptyView {
    init(_ title: String, _ sub: String = "", more: String = "", act: (() -> Void)? = nil, @ViewBuilder lead: () -> A) { self.init(title, sub, more: more, act: act, lead: lead) { EmptyView() } }
}
/// A face, and around its upper half the seven days: those he practised are lit, from the start.
struct RingFace: View {
    let name: String, f: Bool, days: Int
    var body: some View {
        let n: Int = days
        Canvas { c, z in
            for g in 0..<7 {
                for j in -1...1 {
                    let a: Double = ((Double(g) + 0.5) * 180 / 7 + Double(j) * 6.4) * Double.pi / 180, x: Double = cos(a), y: Double = -sin(a), mx: Double = Double(z.width) / 2
                    var q = Path()
                    q.move(to: CGPoint(x: mx + x * 27, y: 34 + y * 27)); q.addLine(to: CGPoint(x: mx + x * 31, y: 34 + y * 31))
                    c.stroke(q, with: .color(g < n ? LitTick : Tint2), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                }
            }
        }.frame(width: 64, height: 58).environment(\.layoutDirection, .leftToRight).overlay(alignment: .top) { Ava(name, f, 44).padding(.top, 12) }.accessibilityHidden(true)
    }
}
/// A share as a line: what it is, how much of it, and its number.
struct ShareLine: View {
    let t: String, n: Int
    init(_ t: String, _ n: Int) { self.t = t; self.n = n }
    var body: some View { HStack(spacing: 14) { Words(t, 15, .medium).frame(width: 112, alignment: .leading); Meter(Double(n) / 100); Words(percent(n), 16, .semibold, lines: 1).fixedSize().frame(minWidth: 44, alignment: .trailing) }.frame(minHeight: 42).accessibilityElement(children: .ignore).accessibilityLabel(t + " " + ar(n) + "٪") }
}
