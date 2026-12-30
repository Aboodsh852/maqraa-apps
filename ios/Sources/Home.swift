import SwiftUI

// ───── The first page of each: a sky that says what is now, and a page of four things at most ─────
struct HomeScreen: View {
    var body: some View { if let me = Store.shared.me { if me.student { StudentHome() } else if me.sheikh { SheikhHome() } else { AdminHome() } } }
}
@MainActor private var greeting: String {
    let n: String = Store.shared.me?.name ?? ""
    if n.isEmpty { return "السلام عليكم" }
    return n.hasPrefix("ال") ? "السلام عليكم، " + n : "السلام عليكم يا " + callName(n)
}
/// Nothing is known yet, or nothing came.
@MainActor private func blank(_ url: String, _ again: @escaping () -> Void) -> SkySay {
    var x = SkySay()
    guard let e = Store.shared.errors[url] else { x.busy = true; x.title = "المقرأة"; return x }
    x.line = "تعذّر الاتصال"; x.sub = say(e); x.go = g("أعد المحاولة", "أعيدي المحاولة"); x.icon = "refresh"; x.act = again
    return x
}
/// How long until it: a number, and what it counts. One and two are said, not written. The days are those of his own clock, though he be abroad.
func untilParts(_ at: Int, _ now: Int) -> (n: String, unit: String) {
    func said(_ n: Int, _ one: String, _ two: String, _ few: String, _ many: String) -> (n: String, unit: String) {
        if n <= 0 { return ("لحظات", "") }
        if n == 1 { return (one, "") }
        if n == 2 { return (two, "") }
        return (ar(n), (3...10).contains(n) ? few : many)
    }
    let m: Int = max(0, (at - now + MIN / 2) / MIN)
    if m < 60 { return said(m, "دقيقة", "دقيقتين", "دقائق", "دقيقة") }
    if m < 1440 { return said((m + 30) / 60, "ساعة", "ساعتين", "ساعات", "ساعة") }
    return said(max(1, dayIndex(at) - dayIndex(now)), "يوم", "يومين", "أيّام", "يومًا")
}
/// The meeting is open now. A page kept on the phone since long is not believed.
func openNow(_ h: J, _ now: Int) -> Bool { let at: Int = h["liveAt"].i; return at > 0 && now - at < 3 * HOUR }
/// When he meets next, as the server said it. If that has gone by since the page was kept, then as his times say: an app opened with no network never waits for yesterday's meeting.
func nextAt(_ h: J, _ now: Int) -> Int {
    let at: Int = h["next"].i, long: Int = max(15, h["duration"].i) * MIN
    if at == 0 || at + long > now { return at }
    let l: [Meet] = agenda([h], now, now + 15 * DAY, now).filter { $0.state == "next" }
    return l.first?.at ?? 0
}
private func untilMid(_ at: Int, _ now: Int) -> SkyMid { let x = untilParts(at, now); return .count("بعد", x.n, x.unit) }
private func untilSaid(_ at: Int, _ now: Int) -> String { let x = untilParts(at, now); return x.unit.isEmpty ? "بعد " + x.n : "بعد " + x.n + " " + x.unit }

/// The phone is asked at once for its reminders; where it was refused before, his settings are shown to him.
@MainActor private func ringMe(_ then: @escaping (Bool) -> Void) {
    Task {
        let ok: Bool = await Notify.ask()
        UserDefaults.standard.set(true, forKey: "nobell"); then(ok)
        if ok { Push.on(); Store.shared.tell("يصلك التذكير على هاتفك.") } else { Store.shared.go("/app/alerts") }
    }
}
@MainActor private var bellUnasked: Bool { !UserDefaults.standard.bool(forKey: "nobell") }

/// «٢ من ٤»
private func shareOf(_ l: [FirstStep]) -> String { let n: Int = l.filter { $0.done }.count; return ar(n) + " من " + ar(l.count) }

// ───── The pieces of the page ─────
/// The name of a section; at its end, on the same line, one quiet word.
struct Heading: View {
    let t: String, end: String, act: (() -> Void)?
    init(_ t: String, _ end: String = "", act: (() -> Void)? = nil) { self.t = t; self.end = end; self.act = act }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Words(t, 19, .bold).accessibilityAddTraits(.isHeader); Spacer(minLength: 0)
            if let act, !end.isEmpty { Button { buzz(); act() } label: { Words(end, 14, .medium).padding(.vertical, 13).padding(.horizontal, 12).contentShape(Rectangle()) }.buttonStyle(Sunk()).padding(.vertical, -13).padding(.horizontal, -12) }
            else if !end.isEmpty { Words(end, 14, .medium) }
        }
    }
}
/// With no network: what is seen is the last that was kept.
private struct OfflineNote: View {
    var body: some View {
        if Store.shared.offline {
            HStack(spacing: 9) { Icon("bell-off", 17); Words("بلا اتصال. ترى آخر ما حُفظ على جهازك.", 13, .regular) }.padding(.horizontal, 14).padding(.vertical, 7).background(Tint, in: Capsule())
        }
    }
}
/// Quran words are never seen half behind the floating bar: they wait until their whole height stands above it.
struct AboveDock: ViewModifier {
    let top: CGFloat
    @State private var seen = false
    func body(content: Content) -> some View {
        content.opacity(seen ? 1 : 0).animation(.easeOut(duration: 0.2), value: seen)
            .background { GeometryReader { b in Color.clear.onChange(of: b.frame(in: .global).maxY < top - 8, initial: true) { _, v in seen = v } } }
    }
}

/// One place on the thread of the day.
struct Knot: Identifiable { let id: String, icon: String, t: String, done: Bool; let act: () -> Void }
/// The day as a thread of the voice's ticks: what is done is small and settled, what is now is large, what comes waits.
struct DayThread: View {
    let l: [Knot], p: SkyPlan
    private var at: Int { l.firstIndex { !$0.done } ?? -1 }
    private var seat: CGFloat { p.col / CGFloat(max(1, l.count)) }
    /// Where many stand on a narrow phone, what is now is a little smaller, and touches no one.
    private var big: CGFloat { seat < 50 ? 46 : 56 }
    /// Every step is named wherever all the names have room, in one size for all; else only what is now, and the rest are read aloud.
    private var size: CGFloat? {
        let room: CGFloat = seat - 3, now: Int = at, sizes: [CGFloat] = [13 * p.grow, 12.5 * p.grow, 12 * p.grow, 12]
        for z in sizes {
            var good = true
            for (i, x) in l.enumerated() {
                let face: Plex = i == now ? .bold : .medium
                if wideOf(x.t, face, z) > room { good = false; break }
            }
            if good { return z }
        }
        return nil
    }
    var body: some View { if p.big { rows } else { row(size) } }
    private func row(_ z: CGFloat?) -> some View {
        HStack(alignment: .top, spacing: 0) { ForEach(Array(l.enumerated()), id: \.element.id) { i, x in place(i, x, z) } }
            .background(alignment: .top) { ticks.frame(height: 56) }
    }
    private func place(_ i: Int, _ x: Knot, _ z: CGFloat?) -> some View {
        let now: Bool = i == at, face: Plex = now ? .bold : .medium
        return Button { buzz(); x.act() } label: {
            VStack(spacing: 4) {
                KnotDot(x: x, now: now, big: big).frame(width: 56, height: 56)
                Text(z != nil || now ? x.t : " ").font(.custom(face.rawValue, fixedSize: z ?? 13)).foregroundStyle(Purple).lineLimit(1).fixedSize().frame(height: 20)
            }.frame(width: seat).contentShape(Rectangle())
        }.buttonStyle(Sunk(to: 0.93)).accessibilityLabel(told(x, now))
    }
    private func told(_ x: Knot, _ now: Bool) -> String { x.t + (x.done ? "، تمّ" : now ? "، الآن" : "") }
    private var rows: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(l.enumerated()), id: \.element.id) { i, x in
                Button { buzz(); x.act() } label: { HStack(spacing: 14) { KnotDot(x: x, now: i == at, big: 56).frame(width: 56, height: 56); Words(x.t, 16, i == at ? .bold : .medium); Spacer(minLength: 0) }.contentShape(Rectangle()) }
                    .buttonStyle(Sunk(to: 0.97)).accessibilityLabel(told(x, i == at))
            }
        }
    }
    private var ticks: some View {
        let done: [Bool] = l.map { $0.done }, now: Int = at, wide: Double = Double(big) / 2
        return Canvas { c, z in threadOf(c, z, done, now, wide) }.environment(\.layoutDirection, .leftToRight).allowsHitTesting(false).accessibilityHidden(true)
    }
}
/// The ticks rise around what is now, as a voice does, and leave room for each place. The day runs from the right.
private func threadOf(_ c: GraphicsContext, _ z: CGSize, _ done: [Bool], _ at: Int, _ wide: Double) {
    let n: Int = Int(z.width / 6.6), many: Double = Double(max(1, done.count)), w: Double = Double(z.width)
    if n < 1 { return }
    let now: Double = at < 0 ? 1.1 : (Double(at) + 0.5) / many, pen = StrokeStyle(lineWidth: 2.4, lineCap: .round)
    for i in 0...n {
        let x: Double = Double(i) * w / Double(n), u: Double = 1 - x / w
        var held = false
        for j in done.indices {
            let r: Double = done[j] ? 16.5 : j == at ? wide : 20, mid: Double = (Double(j) + 0.5) / many
            if abs(u - mid) * w < r + 5 { held = true }
        }
        if held { continue }
        let far: Double = (max(abs(u - now) * w, 30) - 30) / 34, h: Double = 7 + 15 * exp(-far * far)
        var q = Path()
        q.move(to: CGPoint(x: x, y: 28 - h / 2)); q.addLine(to: CGPoint(x: x, y: 28 + h / 2))
        c.stroke(q, with: .color(u <= now ? LitTick : Tint2), style: pen)
    }
}
private struct KnotDot: View {
    let x: Knot, now: Bool, big: CGFloat
    var body: some View {
        if x.done { Icon("check", 17, OnDone, weight: 3).frame(width: 33, height: 33).background(Green, in: Circle()) }
        else if now { Icon(x.icon, 26, .white, weight: 2).frame(width: big, height: big).background { Circle().fill(PurpleFill).shadow(color: Below.opacity(0.28), radius: 9, y: 8) } }
        else { Icon(x.icon, 20).frame(width: 40, height: 40).background(Tint, in: Circle()) }
    }
}

/// His portion: its name large, its first words as the mushaf prints them, and three things to do with it.
private struct WirdPart: View {
    let h: J, p: SkyPlan, read: () -> Void
    @State private var words: [Word] = []
    @State private var failed = false
    private var s: Store { Store.shared }
    private var lesson: Bool { h["kind"].s == "tafsir" }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Words(lesson ? "درسك القادم" : "وِردك", 15, .semibold)
            if let x = h["portion"].span { filled(x) } else { Words(g("يضعه شيخك في أوّل لقاء", "تضعه معلّمتك في أوّل لقاء"), 22, .bold).accessibilityAddTraits(.isHeader) }
        }
    }
    private func filled(_ x: Span) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Words(spanText(x), 28, .bold, lines: 2).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Button { buzz(); read() } label: { leaf }.buttonStyle(Sunk(to: 0.985)).padding(.top, 12).accessibilityLabel(aloud(x))
            acts(x).padding(.top, p.big ? 14 : -30)
        }.task(id: String(x.from.code) + (s.offline ? "-" : "")) { await open(x) } // what the network kept from him comes as soon as it is back
    }
    private func aloud(_ x: Span) -> String {
        let t: String = words.filter { !$0.end }.map { $0.text }.joined(separator: " ")
        return g("اقرأ ", "اقرئي ") + spanText(x) + (t.isEmpty ? "" : ". " + t)
    }
    private func open(_ x: Span) async {
        if let w = words.first, w.code != x.from.code { words = [] }
        do { let l: [Word] = try await Quran.words(Span(x.from, x.from)); if !Task.isCancelled { words = l; failed = l.isEmpty } } catch { failed = !Task.isCancelled && words.isEmpty }
    }
    private var leaf: some View {
        let f = fitting(words, 24, p.col - 28)
        return ZStack {
            if failed { Words("تظهر آياته حين يتّصل هاتفك", 14, .medium, center: true) } else if !words.isEmpty { VerseLine(l: f.words, more: f.more, size: 24).modifier(AboveDock(top: p.over)) }
        }
        .frame(maxWidth: .infinity).frame(height: 42).padding(.top, 22).padding(.horizontal, 14).padding(.bottom, p.big ? 22 : 50)
        .background(Tint, in: RoundedRectangle(cornerRadius: 30, style: .continuous)).contentShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
    }
    @ViewBuilder private func acts(_ x: Span) -> some View {
        let r = Recite.shared, key: String = lesson ? "lesson" : "wird", mine: Bool = r.key == key, on: Bool = mine && r.playing, all: Int = max(1, x.count)
        let reads = RoundAct(icon: "mushaf", t: g("اقرأ", "اقرئي"), main: true, part: -1, beside: p.big, act: read)
        let hears = RoundAct(icon: on ? "pause" : "sound", t: on ? g("أوقف", "أوقفي") : g("اسمع", "اسمعي"), main: false, part: mine ? Double(r.at + 1) / Double(all) : -1, beside: p.big) { r.play(x, key) }
        if p.big { VStack(alignment: .leading, spacing: 12) { reads; hears; third(x) } }
        else { HStack(alignment: .top, spacing: 34) { reads; hears; third(x) }.frame(maxWidth: .infinity) }
    }
    private func third(_ x: Span) -> RoundAct {
        if lesson || !Ear.shared.able { return RoundAct(icon: "page", t: "المصحف", main: false, part: -1, beside: p.big) { s.page = pageOf(x.from); s.go("/app/mushaf") } }
        return RoundAct(icon: "mic", t: g("سمّع", "سمّعي"), main: false, part: -1, beside: p.big) {
            if x != Outside.wird(s.kept(s.home)?["halaqat"].list ?? []) { s.span = x } // what he sees is what he recites, though he has more than one portion
            s.go("/app/recite")
        }
    }
}
/// `part`: how much of it was heard, below nothing when it is silent.
private struct RoundAct: View {
    let icon: String, t: String, main: Bool, part: Double, beside: Bool, act: () -> Void
    private var circle: some View {
        Icon(icon, 24, main ? .white : Purple, weight: 1.9).frame(width: 60, height: 60)
            .background { if main { Circle().fill(PurpleFill).shadow(color: Below.opacity(0.24), radius: 9, y: 8) } else { Circle().fill(SheetPaper).shadow(color: Below.opacity(0.17), radius: 9, y: 8) } }
            .overlay { if part >= 0 { Ring(part, 68, 3) } }
    }
    var body: some View {
        Button { buzz(); act() } label: {
            Group { if beside { HStack(spacing: 14) { circle; Words(t, 16, .semibold); Spacer(minLength: 0) } } else { VStack(spacing: 7) { circle; Words(t, 14, .semibold, lines: 1).fixedSize() }.frame(width: 62) } }.contentShape(Rectangle())
        }.buttonStyle(Sunk(to: 0.92)).accessibilityLabel(t)
    }
}

/// One quiet line: a face or a sign, and a few words. The whole of it is one touch.
private struct QuietLine<V: View>: View {
    let ava: String, icon: String, act: () -> Void, words: V
    init(ava: String = "", icon: String = "", act: @escaping () -> Void, @ViewBuilder words: () -> V) { self.ava = ava; self.icon = icon; self.act = act; self.words = words() }
    var body: some View {
        Button { buzz(); act() } label: {
            HStack(spacing: 14) {
                if !ava.isEmpty { Ava(ava, Store.shared.me?.f ?? false, 46) } else { Icon(icon, 20, Green, weight: 2).frame(width: 46, height: 46).background(Wash, in: Circle()) }
                VStack(alignment: .leading, spacing: 0) { words }.frame(maxWidth: .infinity, alignment: .leading)
            }.contentShape(Rectangle())
        }.buttonStyle(Sunk(to: 0.98))
    }
}
/// «من محفوظك»: a verse he read well, whole, another each day. Touched, it is heard.
private struct Keepsake: View {
    let r: Ref, p: SkyPlan
    @State private var words: [Word] = []
    private var on: Bool { Recite.shared.key == "mine" && Recite.shared.playing }
    var body: some View {
        ZStack {
            if words.isEmpty { Color.clear.frame(height: 1) }
            else {
                QuietLine(icon: on ? "pause" : "play", act: { Recite.shared.play(Span(r, r), "mine") }) {
                    Words("من محفوظك", 13, .semibold)
                    VerseWhole(words, 23, line: 2, center: false).modifier(AboveDock(top: p.over))
                }.accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton).accessibilityLabel("من محفوظك: " + words.map { $0.text }.joined(separator: " ")).accessibilityHint(g("المس لتسمعها", "المسي لتسمعيها")).accessibilityAction { Recite.shared.play(Span(r, r), "mine") }
            }
        }.task(id: r) { words = (try? await Quran.words(Span(r, r))) ?? [] }
    }
}
/// A verse of a few words out of what was read well: a new one each day, and the same one all day.
func keepsakeOf(_ l: [Span], _ day: Int, _ size: (Ref) -> Int) -> Ref? {
    var all = Set<Int>()
    for x in l where x.to.index >= x.from.index && x.count < 700 { for i in x.from.index...x.to.index { all.insert(i) } }
    let v: [Int] = all.sorted(); if v.isEmpty { return nil }
    let from: Int = (day * 7919) % v.count
    for k in 0..<min(v.count, 600) {
        let r: Ref = refAt(v[(from + k) % v.count])
        if (3...12).contains(size(r)) { return r }
    }
    return nil
}

/// What was a card of its own is now a word and its sign.
struct Entry: Identifiable { let id: String, icon: String; let act: () -> Void; init(_ id: String, _ icon: String, act: @escaping () -> Void) { self.id = id; self.icon = icon; self.act = act } }
struct SmallDoors: View {
    let l: [Entry]
    var body: some View {
        if !l.isEmpty {
            Flow(gap: 22, line: 0) {
                ForEach(l.prefix(2)) { x in Button { buzz(); x.act() } label: { HStack(spacing: 7) { Icon(x.icon, 17, weight: 1.9); Words(x.id, 14, .semibold) }.frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(Sunk()) }
            }
        }
    }
}
/// «ما ينتظر قرارك»: its number, and what it is made of.
private struct DecideStrip: View {
    let n: Int, parts: String
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        return Button { buzz(); Store.shared.go("/app/deck") } label: {
            HStack(spacing: 16) {
                Text(ar(n)).font(.custom(Plex.semibold.rawValue, fixedSize: 50)).foregroundStyle(.white).lineLimit(1).seated(60).frame(minWidth: 40)
                VStack(alignment: .leading, spacing: 0) { Words("ما ينتظر قرارك", 18, .bold, .white); Words(parts, 14, .regular, .white) }.frame(maxWidth: .infinity, alignment: .leading)
                Icon("next", 20, .white, weight: 2.4).frame(width: 40, height: 40).background(.white.opacity(0.16), in: Circle())
            }
            .padding(.leading, 22).padding(.trailing, 18).padding(.vertical, 12).frame(minHeight: 92)
            .background { ground.clipShape(shape).background { shape.fill(Tones.ink).shadow(color: Below.opacity(0.26), radius: 13, y: 14) } }.contentShape(shape)
        }.buttonStyle(Sunk(to: 0.98))
    }
    /// A gradient is not mirrored: the light falls from the right above, where the line begins.
    private var ground: some View {
        ZStack {
            LinearGradient(colors: [rgbOf(0x4A3E97), rgbOf(0x5B4DB1)], startPoint: UnitPoint(x: 0, y: 0.4), endPoint: UnitPoint(x: 1, y: 0.6))
            RadialGradient(colors: [rgbOf(0x7C6FD2), rgbOf(0x7C6FD2, 0)], center: UnitPoint(x: 1, y: 0), startRadius: 0, endRadius: 215)
        }
    }
}
/// «وِردان وسؤالٌ وموعد»: each kind by its number, said as one says it.
private func partsText(_ l: [(Int, [String])], _ glue: String) -> String {
    let there: [(Int, [String])] = l.filter { $0.0 > 0 }
    var out: [String] = []
    for (i, x) in there.enumerated() {
        var t: String = count(x.0, x.1[0], x.1[1], x.1[2], x.1[3])
        if x.0 == 1 && glue == " و" && i < there.count - 1 { t += "\u{064C}" }
        out.append(t)
    }
    return out.joined(separator: glue)
}
/// Side by side in a wide window, one under the other on a phone.
private struct TwoSides<A: View, B: View>: View {
    let p: SkyPlan, a: A, b: B
    init(_ p: SkyPlan, @ViewBuilder _ a: () -> A, @ViewBuilder rest b: () -> B) { self.p = p; self.a = a(); self.b = b() }
    var body: some View {
        if p.columns { HStack(alignment: .top, spacing: 44) { VStack(alignment: .leading, spacing: 34) { a }.frame(width: p.col, alignment: .leading); VStack(alignment: .leading, spacing: 34) { b }.frame(width: p.col, alignment: .leading) } }
        else { VStack(alignment: .leading, spacing: 34) { a; b }.frame(maxWidth: .infinity, alignment: .leading) }
    }
}

// ───── The student ─────
struct StudentHome: View {
    private let home = "/student/home", progress = "/student/progress", turns = "/student/turns"
    @State private var chosen = ""
    @State private var reading: Item?
    @State private var book: Booking?
    @State private var up: Up?
    @State private var bell = false
    @State private var begun = UserDefaults.standard.bool(forKey: "started")
    @State private var gem: Ref?
    /// His phone may not ring yet, and he was never asked.
    @State private var silent = false
    @State private var w = Work()
    @Environment(\.scenePhase) private var phase
    private enum Up: String, Identifiable { case pairs, first, word; var id: String { rawValue } }
    private var s: Store { Store.shared }
    private var now: Int { s.tick }
    private var easy: Bool { Ease.shared.on }
    private var d: J? { s.kept(home) }
    private func rank(_ h: J) -> Int {
        if openNow(h, now) { return 0 }
        let at: Int = nextAt(h, now)
        return at > 0 ? at : Int.max
    }
    private func sorry(_ h: J, _ at: Int) -> Bool { at > 0 && h["excused"].list.contains { $0.i == at } }
    /// Those that are open, or begin within three quarters of an hour.
    private var calls: String {
        let l: [J] = pairs.filter { (h: J) -> Bool in
            if openNow(h, now) { return true }
            let at: Int = nextAt(h, now)
            return at > 0 && at - now < 45 * MIN && !sorry(h, at)
        }
        return l.map { $0["id"].s }.joined(separator: ",")
    }
    /// The nearest first.
    private var pairs: [J] { (d?["halaqat"].list ?? []).sorted { rank($0) < rank($1) } }
    private var pair: J? { pairs.first { $0["id"].s == chosen } ?? pairs.first }
    private var steps: [Step] { d.map { stepsOf($0, s.kept(progress)) } ?? [] }
    private var firsts: [FirstStep] { s.me.map { firstSteps($0, d, bell: bell) } ?? [] }
    var body: some View {
        HomeFrame(sky, hello: greeting, again: { await ask() }) { p in page(p) }
            .task { await ask() }
            .onChange(of: phase) { old, new in if new == .active && old != .active { Task { await more() } } }
            .onChange(of: calls) { _, v in if !v.isEmpty { chosen = "" } } // a meeting that opens is seen, whichever of his sheikhs he was looking at
            .onChange(of: firsts.allSatisfy { $0.done }, initial: true) { _, all in if all && d != nil && !pairs.isEmpty && !begun { close() } }
            .sheet(item: $reading) { x in ReadSheet(h: x.j) { on in tick("wird:" + x.id, on) } }
            .sheet(item: $book) { x in BookSheet(h: x.h, at: x.at) }
            .sheet(item: $up) { x in sheet(x) }
    }
    private func ask() async {
        for u in [home, progress, turns] where s.data[u] == nil { if let k = s.kept(u) { s.data[u] = k } } // the last that was kept, until the new comes
        Takes.shared.load(); await rings()
        await s.load(home); await more()
    }
    private func rings() async { bell = await Notify.allowed(); silent = !bell && bellUnasked }
    /// What stands beside his meetings: it is asked for again whenever he comes back to the app.
    private func more() async {
        await rings(); await s.load(progress); await s.load(turns)
        let l: [Span] = (s.kept(turns)?["turns"].list ?? []).filter { $0["rating"].i >= 3 && $0["kind"].s != "tafsir" }.compactMap { $0["span"].span }, day: Int = amman(nowMs())
        let one: Ref? = await Task.detached(priority: .utility) { () -> Ref? in keepsakeOf(l, day) { Seeker.size($0) } }.value
        if let r = one, let w = try? await Quran.words(Span(r, r)), !w.isEmpty { gem = r } else { gem = nil } // nothing stands where it cannot be shown
        let mine: [Span] = pairs.flatMap { (h: J) -> [Span] in [h["portion"].span, h["review"].span].compactMap { $0 } }
        Task { await Shelf.shared.keep(mine) } // it may take long, and no one waits for it
    }
    private func close() { begun = true; UserDefaults.standard.set(true, forKey: "started"); up = nil }
    private func tick(_ k: String, _ on: Bool) { w.run(then: { s.refresh(home) }) { try await Api.post("/student/ticks", ["key": k, "on": on]) } }
    private func back(_ h: J, _ at: Int) {
        let id: String = h["id"].s
        w.run("سُحب اعتذارك، وننتظرك.", then: { s.refresh(home) }) { try await Api.post("/student/halaqat/\(id)/excuse", ["at": at, "undo": true]) }
    }
    private func walk(_ f: FirstStep) { if f.id == "bell" && bellUnasked { ringMe { bell = $0; silent = false } } else { s.go(f.href) } }

    // ───── The sky: the first true thing ─────
    private var sky: SkySay {
        guard d != nil else { return blank(home) { Task { await ask() } } }
        guard let h = pair else { return newcomer }
        var x = SkySay()
        let at: Int = nextAt(h, now), id: String = h["id"].s, who: String = h["supervisor"].s, with: String = who.isEmpty ? "" : "مع " + who
        x.meet = id; x.sub = with; x.many = pairs.count > 1; x.turn = { up = .pairs }
        if x.many { x.brief = kind(h["kind"].s).label }
        if openNow(h, now) {
            x.line = g("شيخك ينتظرك", "معلّمتك تنتظرك"); x.sub = "اللقاء مفتوح" + (with.isEmpty ? "" : "، " + with); x.mid = .word("الآن"); x.calls = true; x.live = true
            x.go = g("ادخل اللقاء", "ادخلي اللقاء"); x.icon = "live"; x.act = { s.go("/app/live/" + id) }; x.seen = g("شيخك في اللقاء ينتظرك الآن", "معلّمتك في اللقاء تنتظرك الآن")
            return x
        }
        if sorry(h, at) { return excused(x, h, at) }
        if at > 0 {
            x.open = { book = Booking(h: h, at: at) }; x.ease = x.open; x.hint = g("تنقله أو تعتذر عنه", "تنقلينه أو تعتذرين عنه")
            x.link = g("انقله أو اعتذر", "انقليه أو اعتذري"); x.linkIcon = "swap"
        }
        if at > 0 && at - now < 45 * MIN {
            let come: Bool = at - now < MIN / 2
            x.line = come ? "حان موعدك" : whenText(at, now); x.mid = come ? .word("الآن") : untilMid(at, now)
            if come { x.sub = g("يدخل شيخك بعد قليل", "تدخل معلّمتك بعد قليل") } else { x.title = "لقاؤك " + whenText(at, now) }
            x.go = g("ادخل وانتظر", "ادخلي وانتظري"); x.icon = "live"; x.act = { s.go("/app/live/" + id) }; x.seen = g("أنت وشيخك، ", "أنتِ ومعلّمتك، ") + (come ? "الآن" : untilSaid(at, now))
            return x
        }
        if at > 0 { x.line = whenText(at, now); x.title = "لقاؤك " + whenText(at, now); x.mid = untilMid(at, now); x.seen = g("أنت وشيخك، ", "أنتِ ومعلّمتك، ") + untilSaid(at, now); moved(&x, h, at, with) }
        else { x.line = "يُحدَّد موعدك قريبًا"; x.mid = .word("قريبًا"); x.seen = g("أنت وشيخك", "أنتِ ومعلّمتك") }
        ready(&x, at)
        return x
    }
    private func moved(_ x: inout SkySay, _ h: J, _ at: Int, _ with: String) {
        let m: J = h["moved"], to: Int = m["to"].i
        if m.no || (to > 0 && to != at) { return }
        let was: String = "نُقل عن " + whenText(m["at"].i, now)
        x.sub = was + (with.isEmpty ? "" : "، " + with)
        if x.brief.isEmpty { x.brief = was }
    }
    /// He is excused from it: he may come after all, or choose another time when one is owed to him.
    private func excused(_ was: SkySay, _ h: J, _ at: Int) -> SkySay {
        var x: SkySay = was
        x.meet = ""; x.line = g("اعتذرتَ عن لقائك", "اعتذرتِ عن لقائك"); x.sub = whenText(at, now); x.guest = false; x.seen = g("شيخك وحده، ومكانك خالٍ", "معلّمتك وحدها، ومكانك خالٍ")
        x.mid = at - now < MIN / 2 ? .word("الآن") : untilMid(at, now)
        let come: () -> Void = { back(h, at) }
        if h["owed"].i > 0 {
            x.go = g("احجز بديلًا", "احجزي بديلًا"); x.icon = "calendar"; x.act = { book = Booking(h: h, at: nil) }; x.open = x.act; x.hint = g("تختار وقتًا آخر", "تختارين وقتًا آخر")
            x.link = "سأحضر"; x.linkIcon = "check"; x.ease = come
        } else { x.go = "سأحضر"; x.icon = "check"; x.act = come }
        return x
    }
    /// The meeting is far: the button leads through the day, then to the mushaf.
    private func ready(_ x: inout SkySay, _ at: Int) {
        let l: [Knot] = knots
        guard let next = l.first(where: { !$0.done }) else { x.go = g("افتح المصحف", "افتحي المصحف"); x.icon = "mushaf"; x.act = { s.go("/app/mushaf") }; return }
        x.icon = "play"
        if next.id == "phone" { x.act = next.act } else { x.act = { s.step = ""; s.go("/app/session") } }
        if at > 0 && at - now < 12 * HOUR { x.go = g("استعدّ للقاء", "استعدّي للقاء") }
        else { x.go = l.contains { $0.done } ? g("أكمل يومك", "أكملي يومك") : g("ابدأ يومك", "ابدئي يومك") }
    }
    private var newcomer: SkySay {
        var x = SkySay()
        x.line = g("نختار لك شيخًا", "نختار لكِ معلّمة"); x.sub = "يصلك الخبر هنا حين يتمّ"; x.mid = .word("قريبًا"); x.rugs = .noSheikh; x.seen = g("أنت على بساطك، وبساط شيخك ينتظره", "أنتِ على بساطك، وبساط معلّمتك ينتظرها")
        if let f = firsts.first(where: { !$0.done }) { x.go = f.full; x.icon = f.icon; x.act = { walk(f) } } else { x.go = g("افتح المصحف", "افتحي المصحف"); x.icon = "mushaf"; x.act = { s.go("/app/mushaf") } }
        return x
    }

    // ───── The page ─────
    @ViewBuilder private func page(_ p: SkyPlan) -> some View {
        if d == nil { if s.errors[home] == nil { Wait() } else { HandySection(p) } }
        else if let h = pair {
            if easy { plain(h, p) } else { full(h, p) }
        } else {
            TwoSides(p) { OfflineNote(); firstThread(p).enter(0) } rest: {
                HandySection(p, title: g("ابدأ من الآن", "ابدئي من الآن")).enter(1)
                QuietLine(ava: "المقرأة", act: { s.go("/app/ready") }) { Words("المقرأة", 13, .semibold); Words("لقاؤك الأوّل تعارفٌ وقراءةٌ يسيرة.", 16, .regular) }.enter(2)
            }
        }
    }
    private func full(_ h: J, _ p: SkyPlan) -> some View {
        TwoSides(p) { OfflineNote(); threadPart(p).enter(0); WirdPart(h: h, p: p) { reading = Item(h) }.enter(1) } rest: { HandySection(p).enter(2); quiet(h, p).enter(3); SmallDoors(l: entries(h)).padding(.top, -16).enter(4) }
    }
    private func plain(_ h: J, _ p: SkyPlan) -> some View {
        TwoSides(p) { OfflineNote(); WirdPart(h: h, p: p) { reading = Item(h) }.enter(0); trial.enter(1); todo.enter(2) } rest: { everything.enter(3); quiet(h, p).enter(4); SmallDoors(l: entries(h)).padding(.top, -16).enter(5) }
    }
    /// Within a day of the meeting, the phone that was never tried stands at the head of the day. Until the first steps are over it is one of them.
    private var untried: Bool {
        let l: [Int] = pairs.map { nextAt($0, now) }.filter { $0 > now }
        guard begun, let next = l.min() else { return false }
        return next - now <= DAY && !Readiness.fine(now)
    }
    private var knots: [Knot] {
        var l: [Knot] = untried ? [Knot(id: "phone", icon: "phones", t: "هاتفك", done: false) { s.go("/app/ready") }] : []
        for x in steps { l.append(Knot(id: x.key, icon: x.icon, t: x.t, done: x.done) { s.step = x.key; s.go("/app/session") }) }
        return l
    }
    @ViewBuilder private func threadPart(_ p: SkyPlan) -> some View {
        let l: [Knot] = knots
        if l.isEmpty { if !begun { firstThread(p) } }
        else { VStack(alignment: .leading, spacing: 12) { Heading("يومك", spent(l)); DayThread(l: l, p: p) } }
    }
    private func spent(_ l: [Knot]) -> String {
        if !l.contains(where: { !$0.done }) { return "تقبّل الله منك" }
        var m: Int = untried ? 1 : 0
        for x in steps where !x.done { m += x.minutes }
        return "نحو " + minutes(max(1, m))
    }
    private func firstThread(_ p: SkyPlan) -> some View {
        let l: [FirstStep] = firsts
        return VStack(alignment: .leading, spacing: 12) {
            Heading("خطواتك الأولى", shareOf(l))
            DayThread(l: l.map { (x: FirstStep) -> Knot in Knot(id: x.id, icon: x.icon, t: x.t, done: x.done) { walk(x) } }, p: p)
        }
    }
    /// What is said of his meetings, then his sheikh's word of this week, then a verse he keeps.
    @ViewBuilder private func quiet(_ h: J, _ p: SkyPlan) -> some View {
        let last: J = d?["last"] ?? J(nil), l: [String] = news(h)
        if !l.isEmpty { QuietLine(icon: "bell", act: { s.go("/app/times") }) { Words(l.joined(separator: "\n"), 16, .medium, lines: 5) } }
        else if (last["note"].yes || last["rating"].yes) && last["at"].i > now - 7 * DAY {
            QuietLine(ava: sheikhOf(last), act: { up = .word }) { Words(sheikhOf(last), 13, .semibold, lines: 1); Words(wordOf(last), 16, .regular, lines: 3) }
        }
        else if let r = gem, !easy { Keepsake(r: r, p: p) }
    }
    private func sheikhOf(_ last: J) -> String {
        let n: String = pairs.first { $0["kind"].s == last["kind"].s }?["supervisor"].s ?? ""
        return n.isEmpty ? g("شيخك", "معلّمتك") : n
    }
    /// What he wrote, or what he thought of it when he wrote nothing.
    private func wordOf(_ x: J) -> String {
        if x["note"].yes { return x["note"].s }
        let t: String = x["span"].span.map { spanText($0) + "، " } ?? ""
        return t + "تقديرك «" + (RATING[x["rating"].i] ?? "") + "»"
    }
    /// What changed in his meetings, and must be known: a leave, a meeting cancelled, a word sent with a move. Those of the meeting he sees come first.
    private func news(_ h: J) -> [String] {
        var out: [String] = []
        func add(_ t: String) { if !out.contains(t) { out.append(t) } }
        for x in [h] + pairs {
            if !x["leave"].no && x["leave"]["to"].i > now { add(leaveText(x["leave"], now)) }
            let m: J = x["moved"], to: Int = m["to"].i
            if m["note"].yes && (to == 0 || to > now) { add("نُقل لقاؤك: " + m["note"].s) }
            for o in x["off"].list where o["at"].i > now - HOUR { add("أُلغي لقاء " + whenText(o["at"].i, now) + (o["note"].yes ? ": " + o["note"].s : "")) }
        }
        return Array(out.prefix(3))
    }
    private func entries(_ h: J) -> [Entry] {
        var l: [Entry] = []
        let mine: Bool = sorry(h, nextAt(h, now)) // the button of the sky books it already
        if let o = pairs.first(where: { $0["owed"].i > 0 && !(mine && $0["id"].s == h["id"].s) }) { l.append(Entry(owedText(o["owed"].i), "calendar") { book = Booking(h: o, at: nil) }) }
        if !begun { let f: [FirstStep] = firsts; l.append(Entry("خطواتك الأولى: " + shareOf(f), "path") { up = .first }) }
        else if silent { l.append(Entry(g("فعّل التذكير", "فعّلي التذكير"), "bell") { ringMe { bell = $0; silent = false } }) }
        if let k = Khatmas.shared.now { l.append(Entry(k.done ? g("ختمتَ القرآن", "ختمتِ القرآن") : "ختمتك: الجزء " + ar(juzOf(min(604, k.at))), "mushaf") { s.go("/app/khatma") }) }
        let v = pactOf(d?["week"].list ?? [])
        if v.days > 0 { l.append(Entry("عهدك: " + ar(min(v.n, v.days)) + " من " + ar(v.days), "flag") { s.go("/app/path") }) }
        return l
    }
    private func owedText(_ n: Int) -> String {
        count(n, g("لك لقاءٌ تعوّضه", "لكِ لقاءٌ تعوّضينه"), g("لك لقاءان تعوّضهما", "لكِ لقاءان تعوّضينهما"), g("لقاءات تعوّضها", "لقاءات تعوّضينها"), g("لقاءً تعوّضه", "لقاءً تعوّضينه"))
    }

    // ───── «الوضع الميسّر»: what is read, what is asked, and one door to the rest ─────
    @ViewBuilder private var trial: some View {
        if untried { Line(g("جرّب هاتفك قبل اللقاء", "جرّبي هاتفك قبل اللقاء"), "الشبكة والمايك والسمّاعة", "phones", true, act: { s.go("/app/ready") }) }
    }
    @ViewBuilder private var todo: some View {
        let l: [Item] = pairs.flatMap { $0["tasks"].list }.map { Item($0) }, n: Int = l.filter { $0.j["done"].yes }.count
        if !l.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Heading(g("ما طلبه شيخك", "ما طلبته معلّمتك"), ar(n) + " من " + ar(l.count))
                ForEach(l) { x in Check(x.j["title"].s, x.j["daily"].yes ? "كلّ يوم" : "", on: x.j["done"].yes, set: { on in tick("task:" + x.id, on) }) }
            }
        }
    }
    private var everything: some View { Line("كلّ الأدوات", "كلّ ما في المقرأة، مرتّبًا", "list", true, act: { s.go("/app/more") }) }

    @ViewBuilder private func sheet(_ x: Up) -> some View {
        switch x {
        case .pairs: SheetBox("لقاءاتك", g("المس أحدها ليظهر في صفحتك، ومعه وِرده", "المسي أحدها ليظهر في صفحتك، ومعه وِرده")) { ForEach(pairs.map { Item($0) }) { y in one(y.j) } }
        case .first: FirstSheet(l: firsts, hide: { close() })
        case .word: lastWord(d?["last"] ?? J(nil))
        }
    }
    private func one(_ h: J) -> some View {
        let k: Kind = kind(h["kind"].s), here: Bool = h["id"].s == pair?["id"].s
        let at: Int = nextAt(h, now), who: String = h["supervisor"].s
        let when: String = openNow(h, now) ? "مفتوحٌ الآن" : at > 0 ? whenText(at, now) : "يُحدَّد موعده قريبًا"
        return Line(k.label + (who.isEmpty ? "" : "، مع " + who), when, k.icon, here, act: { chosen = h["id"].s; up = nil }) { if here { Icon("check", 20, Green, weight: 2.6) } }
    }
    private func lastWord(_ x: J) -> some View {
        SheetBox(g("كلمة شيخك", "كلمة معلّمتك"), sheikhOf(x) + "، " + day(x["at"].i, now)) {
            if let t = x["span"].span { HStack(spacing: 10) { Txt(spanText(t), .medium).frame(maxWidth: .infinity, alignment: .leading); Rate(x["rating"].i) } } else { Rate(x["rating"].i) }
            if x["note"].yes { Note(x["note"].s) }
            Btn("تلاواتك كلّها", .soft, icon: "voice") { up = nil; s.go("/app/turns") }
        }
    }
}

// ───── The sheikh ─────
struct SheikhHome: View {
    private let waiting = "/supervisor/waiting", plans = "/supervisor/plans", asks = "/supervisor/questions"
    @State private var open: Meet?
    @State private var whole = false
    @State private var off = false
    @State private var first = false
    @State private var bell = false
    @State private var silent = false
    @Environment(\.scenePhase) private var phase
    @State private var begun = UserDefaults.standard.bool(forKey: "started")
    private var s: Store { Store.shared }
    private var f: Bool { s.me?.f == true }
    private var now: Int { s.tick }
    private var start: Int { midnight(now) }
    private var d: J? { s.kept(s.home) }
    private var pairs: [J] { d?["halaqat"].list ?? [] }
    private var today: [Meet] { agenda(pairs, start, start + DAY, now, d?["met"].list ?? [], d?["excuses"].list ?? []) }
    private var later: [Meet] { agenda(pairs, start + DAY, start + 15 * DAY, now, [], d?["excuses"].list ?? []).filter { $0.state == "next" } }
    /// A meeting that began before midnight, and still goes on after it.
    private var tail: [Meet] {
        if now - start > 2 * HOUR { return [] }
        return agenda(pairs, start - 2 * HOUR, start, now, d?["met"].list ?? [], d?["excuses"].list ?? []).filter { $0.open }
    }
    private var here: Set<String> { Set((s.data[waiting]?["next"].list ?? []).filter { $0["here"].yes }.map { $0["halaqa"].s }) }
    private var firsts: [FirstStep] { s.me.map { firstSteps($0, d, bell: bell) } ?? [] }
    private func homeAgain() { s.refresh(s.home) }
    var body: some View {
        HomeFrame(sky, hello: greeting, again: { await ask() }) { p in page(p) }
            .task { await ask() }
            .task { while !Task.isCancelled { await s.load(waiting); try? await Task.sleep(for: .seconds(20)) } }
            .onChange(of: phase) { old, new in if new == .active && old != .active { Task { await more() } } }
            .onChange(of: firsts.allSatisfy { $0.done }, initial: true) { _, all in if all && d != nil && !begun { close() } }
            .sheet(item: $open) { x in MeetSheet(x: x, saved: homeAgain) }
            .sheet(isPresented: $whole) { DaySheet(l: today, left: today.filter { $0.open }.count, rest: rest, f: f, sub: { sub($0) }, pick: { open = $0 }, off: { off = true }) }
            .sheet(isPresented: $off) { DayOffSheet(rest: today.filter { $0.state == "next" || $0.state == "late" }) }
            .sheet(isPresented: $first) { FirstSheet(l: firsts, hide: { close() }) }
    }
    private func ask() async { await s.load(s.home); await more() }
    private func more() async { bell = await Notify.allowed(); silent = !bell && bellUnasked; await s.load(waiting); await s.load(plans); await s.load(asks) }
    private func close() { begun = true; first = false; UserDefaults.standard.set(true, forKey: "started") }

    // ───── The sky ─────
    private var sky: SkySay {
        guard d != nil else { return blank(s.home) { Task { await ask() } } }
        if pairs.isEmpty { return empty }
        if let x = foremost(tail + today) {
            if x.state == "live" { return running(x) }
            if here.contains(x.h["id"].s) { return door(x) }
            return x.state == "late" || x.at - now < MIN / 2 ? late(x) : coming(x)
        }
        return over
    }
    /// The one the sky speaks of: the meeting that runs, else whoever stands at the door, else the next.
    private func foremost(_ l: [Meet]) -> Meet? {
        let doors: Set<String> = here
        if let x = l.first(where: { $0.state == "live" }) { return x }
        return l.first(where: { $0.open && doors.contains($0.h["id"].s) }) ?? upNext(l)
    }
    private func wird(_ x: Meet) -> String { (x.h["portion"].span.map { spanText($0) + "، " } ?? "") + minutes(x.h["duration"].i) }
    private func begin(_ x: inout SkySay, _ m: Meet, _ t: String) {
        let id: String = m.h["id"].s
        x.meet = id; x.go = t; x.icon = "live"; x.act = { s.go("/app/live/" + id) }; x.open = { open = m }; x.hint = plan
        x.link = g("خطّته", "خطّتها"); x.linkIcon = "list"; x.ease = x.open; x.brief = m.h["portion"].span.map { spanText($0) } ?? ""
        x.title = callName(m.who) + "، " + String(clock(m.at).split(separator: " ").first ?? "")
    }
    private var plan: String { g("خطّته وتفاصيله", "خطّتها وتفاصيلها") }
    private var starts: String { g("ابدأ اللقاء", "ابدئي اللقاء") }
    private func door(_ m: Meet) -> SkySay {
        var x = SkySay()
        let n: String = callName(m.who), c: [Substring] = clock(m.at).split(separator: " ")
        x.line = n + " عند الباب"; x.sub = wird(m); x.mid = .clock(g("موعده", "موعدها"), String(c.first ?? ""), String(c.last ?? "")); x.seen = n + g(" ينتظرك عند الباب", " تنتظرك عند الباب")
        begin(&x, m, starts); x.live = true
        return x
    }
    private func running(_ m: Meet) -> SkySay {
        var x = SkySay()
        x.line = "لقاؤك مع " + callName(m.who); x.sub = wird(m); x.mid = .word("الآن"); x.seen = x.line + " جارٍ الآن"
        begin(&x, m, g("عُد إلى اللقاء", "عودي إلى اللقاء")); x.live = true
        return x
    }
    private func late(_ m: Meet) -> SkySay {
        var x = SkySay()
        let past: Int = (now - m.at) / MIN
        x.line = "حان لقاء " + callName(m.who); x.sub = past >= 3 ? "مضى " + minutes(past) : wird(m); x.mid = .word("الآن"); x.seen = x.line
        begin(&x, m, starts)
        return x
    }
    private func coming(_ m: Meet) -> SkySay {
        var x = SkySay()
        x.line = callName(m.who) + "، " + clock(m.at); x.sub = wird(m); x.mid = untilMid(m.at, now); x.seen = g("أنت و", "أنتِ و") + callName(m.who) + "، " + untilSaid(m.at, now)
        begin(&x, m, starts)
        if m.at - now >= 45 * MIN { x.meet = ""; x.link = ""; x.go = g("انظر خطّته", "انظري خطّتها"); x.icon = "list"; x.act = { open = m } }
        return x
    }
    /// Today is over, or had nothing: the first of what comes.
    private var over: SkySay {
        var x = SkySay()
        x.act = { s.go("/app/calendar") }; x.icon = "calendar"
        guard let m = later.first else {
            x.line = "لا لقاءات قريبة"; x.sub = "تظهر هنا حين تُحدَّد المواعيد"; x.go = g("افتح التقويم", "افتحي التقويم"); x.seen = g("أنت على بساطك", "أنتِ على بساطك"); x.guest = false
            return x
        }
        if m.at - now < 45 * MIN { return coming(m) } // it begins soon, though it be past midnight
        let next: Bool = midnight(m.at) == start + DAY
        x.line = whenText(m.at, now); x.sub = g("أوّلها ", "أولاها ") + callName(m.who); x.mid = untilMid(m.at, now); x.open = { open = m }; x.hint = plan; x.seen = "أوّل لقاءٍ لك " + untilSaid(m.at, now)
        x.go = next ? g("انظر يوم غد", "انظري يوم غد") : g("انظر التقويم", "انظري التقويم")
        return x
    }
    private var empty: SkySay {
        var x = SkySay()
        x.line = g("لم يُسنَد إليك طالبٌ بعد", "لم تُسنَد إليك طالبةٌ بعد"); x.sub = g("يظهر هنا بموعده", "تظهر هنا بموعدها"); x.mid = .word("قريبًا"); x.rugs = .noStudent; x.seen = g("أنت على بساطك، وبساط الطالب ينتظره", "أنتِ على بساطك، وبساط الطالبة ينتظرها")
        if d?["hours"].i == 0 { x.go = g("حدّد أوقاتك", "حدّدي أوقاتك"); x.icon = "clock"; x.act = { s.go("/app/hours") } } else { x.go = g("افتح المصحف", "افتحي المصحف"); x.icon = "mushaf"; x.act = { s.go("/app/mushaf") } }
        return x
    }

    // ───── The page ─────
    @ViewBuilder private func page(_ p: SkyPlan) -> some View {
        if d == nil { if s.errors[s.home] == nil { Wait() } else { HandySection(p) } }
        else {
            VStack(alignment: .leading, spacing: 34) {
                OfflineNote()
                if !pairs.isEmpty { hoursPart(p).enter(0) }
                TwoSides(p) { strip.enter(1); faces(p).enter(2) } rest: {
                    HandySection(p, badge: { (k: String) -> Int in k == "/app/questions" ? d?["asks"].i ?? 0 : 0 }).enter(3)
                    SmallDoors(l: entries).padding(.top, -16).enter(4)
                }
            }
        }
    }
    private func hoursPart(_ p: SkyPlan) -> some View {
        let l: [Meet] = today, left: Int = l.filter { $0.open }.count, wide: CGFloat = p.columns ? p.col * 2 + 44 : p.col
        var hold: (() -> Void)?
        if rest > 1 { hold = { off = true } }
        return VStack(alignment: .leading, spacing: 10) {
            Heading("يومك", l.isEmpty ? "" : left > 0 ? "بقي " + meetingsText(left) : "تقبّل الله منك") { whole = true }
            if l.isEmpty { Words("لا لقاءات اليوم", 16, .regular) }
            else if p.big { Agenda(l, sub: { sub($0) }, f: f, pick: { open = $0 }) }
            else { HourLine(l: l, now: now, next: foremost(l)?.id ?? "", room: wide, doors: here, f: f, hold: hold) { open = $0 }.id(start) }
        }
    }
    private var rest: Int { today.filter { $0.state == "next" || $0.state == "late" }.count }
    private func sub(_ x: Meet) -> String {
        if here.contains(x.h["id"].s) { return g("ينتظر عند الباب", "تنتظر عند الباب") }
        if x.state == "sorry" && !x.reason.isEmpty { return x.reason }
        return x.h["portion"].span.map { spanText($0) } ?? "بلا وِرد"
    }
    @ViewBuilder private var strip: some View {
        let l: [Decision] = d.map { sheikhDecisions($0, s.data[plans], s.data[asks], now) } ?? []
        if !l.isEmpty { DecideStrip(n: l.count, parts: parts(l) + (l.count <= 6 ? ". دقيقةٌ تكفي" : "")) }
    }
    private func parts(_ l: [Decision]) -> String {
        func n(_ k: String) -> Int { l.filter { $0.key.hasPrefix(k) }.count }
        var out: [(Int, [String])] = []
        out.append((n("pl"), ["وِرد", "وِردان", "أوراد", "وِردًا"])); out.append((n("qu"), ["سؤال", "سؤالان", "أسئلة", "سؤالًا"])); out.append((n("sw"), ["موعد", "موعدان", "مواعيد", "موعدًا"]))
        out.append((n("ra"), ["تقدير", "تقديران", "تقديرات", "تقديرًا"])); out.append((n("mi"), ["غائب", "غائبان", "غائبين", "غائبًا"]))
        return partsText(out, " و")
    }
    /// The most pressing first, and each once though he has two meetings.
    private var needy: [Item] {
        func weight(_ h: J) -> Int { (h["missed"].i > 0 ? 8 : 0) + (h["rating"].i == 1 ? 4 : 0) + (h["openMarks"].i > 2 ? 2 : 0) }
        let l: [J] = pairs.filter { !$0["student"].no && !needOf($0).isEmpty }
        var seen = Set<String>(), out: [Item] = []
        for w in [14, 12, 10, 8, 6, 4, 2, 0] { for h in l where weight(h) == w && seen.insert(h["student"]["id"].s).inserted { out.append(Item(h)) } }
        return out
    }
    /// Those who need him, by the same rule as the list of students.
    @ViewBuilder private func faces(_ p: SkyPlan) -> some View {
        let l: [Item] = needy
        if !l.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Heading(g("من يحتاجك", "من تحتاجك"), g("كلّهم", "كلّهنّ")) { s.text = "=need"; s.go("/app/students") }
                if p.big { ForEach(l.prefix(3)) { x in Line(x.j["student"]["name"].s, needOf(x.j), ava: x.j["student"]["name"].s, f: f, act: { s.go("/app/students/" + x.j["student"]["id"].s) }) } }
                else if l.count > 2 { HStack(alignment: .top, spacing: 0) { ForEach(l.prefix(3)) { x in face(x.j).frame(maxWidth: .infinity) } } }
                else { HStack(alignment: .top, spacing: 18) { ForEach(l) { x in face(x.j).frame(width: 106) } } }
            }
        }
    }
    private func face(_ h: J) -> some View {
        let n: String = h["student"]["name"].s
        return Button { buzz(); s.go("/app/students/" + h["student"]["id"].s) } label: {
            VStack(spacing: 0) { Ava(n, f, 66).padding(.bottom, 9); Words(callName(n), 16, .semibold, lines: 1).minimumScaleFactor(0.5); Words(needOf(h), 13, .regular, lines: 2, center: true).minimumScaleFactor(0.85) }.padding(.horizontal, 3).contentShape(Rectangle())
        }.buttonStyle(Sunk())
    }
    private var entries: [Entry] {
        var l: [Entry] = []
        if d?["hours"].i == 0 && begun && !pairs.isEmpty { l.append(Entry(g("حدّد أوقاتك", "حدّدي أوقاتك"), "clock") { s.go("/app/hours") }) }
        if !begun { let x: [FirstStep] = firsts; l.append(Entry("خطواتك الأولى: " + shareOf(x), "path") { first = true }) }
        else if silent { l.append(Entry(g("فعّل التذكير", "فعّلي التذكير"), "bell") { ringMe { bell = $0; silent = false } }) }
        if untried { l.append(Entry(g("جرّب هاتفك", "جرّبي هاتفك"), "phones") { s.go("/app/ready") }) }
        if let d { let n: Int = sheikhMsgs(d).count; if n > 0 { l.append(Entry(count(n, "رسالةٌ جاهزة", "رسالتان جاهزتان", "رسائل جاهزة", "رسالةً جاهزة"), "send") { s.go("/app/letters") }) } }
        return l
    }
    private var untried: Bool {
        let l: [Int] = pairs.map { nextAt($0, now) }.filter { $0 > now }
        guard begun, let next = l.min() else { return false }
        return next - now <= DAY && !Readiness.fine(now)
    }
}
/// His whole day, one under the other, with the full names; and what may be done with what is left of it.
private struct DaySheet: View {
    let l: [Meet], left: Int, rest: Int, f: Bool
    let sub: (Meet) -> String, pick: (Meet) -> Void, off: () -> Void
    @Environment(\.dismiss) private var dismiss
    /// One sheet is gone before the next comes.
    private func leave(_ then: @escaping () -> Void) { dismiss(); Task { try? await Task.sleep(for: .milliseconds(420)); then() } }
    private var about: String { l.isEmpty ? "لا لقاءات اليوم" : left > 0 ? "بقي " + meetingsText(left) : "انتهت كلّها، تقبّل الله منك" }
    var body: some View {
        SheetBox("يومك", about, tall: l.count > 4) {
            if !l.isEmpty { Agenda(l, sub: sub, f: f, pick: { m in leave { pick(m) } }) }
            if rest > 1 { Btn("تعذّر عليّ بقيّة اليوم", .soft, icon: "bell-off", small: true) { leave(off) } }
            Btn("التقويم", .soft, icon: "calendar", small: true) { leave { Store.shared.go("/app/calendar") } }
        }
    }
}
/// Today as a line of hours: a tick for every five minutes, and each student a bead at his time. It runs from the right.
private struct HourLine: View {
    let l: [Meet], now: Int, next: String, room: CGFloat, doors: Set<String>, f: Bool, hold: (() -> Void)?, pick: (Meet) -> Void
    init(l: [Meet], now: Int, next: String, room: CGFloat, doors: Set<String>, f: Bool, hold: (() -> Void)?, pick: @escaping (Meet) -> Void) { self.l = l; self.now = now; self.next = next; self.room = room; self.doors = doors; self.f = f; self.hold = hold; self.pick = pick }
    private func m(_ at: Int) -> Int { (at - midnight(now)) / MIN }
    private var from: Int { (l.map { m($0.at) }.min() ?? 0) / 60 }
    private var to: Int { max(from + 1, (l.map { m($0.at) }.max() ?? 60) / 60 + 1) }
    /// The nearest two that do not begin together.
    private var least: Int {
        let t: [Int] = Array(Set(l.map { m($0.at) })).sorted(); var out = 60
        for i in 1..<max(1, t.count) { out = min(out, t[i] - t[i - 1]) }
        return max(5, out)
    }
    /// An hour is never so narrow that two names meet.
    private var hour: CGFloat {
        let even: CGFloat = (room - 36) / CGFloat(to - from), names: CGFloat = 3000 / CGFloat(least)
        return max(even, max(100, min(330, names)))
    }
    private var width: CGFloat { 36 + hour * CGFloat(to - from) }
    private func lead(_ minute: Int) -> CGFloat { 18 + hour * CGFloat(minute - from * 60) / 60 }
    private func size(_ x: Meet) -> CGFloat { x.id == next ? 54 : x.state == "next" || x.state == "late" ? 40 : 32 }
    private func aside(_ i: Int) -> CGFloat { var n = 0; for j in 0..<i where l[j].at == l[i].at { n += 1 }; return CGFloat(n) * 10 }
    var body: some View {
        if width > room + 1 {
            ScrollViewReader { r in ScrollView(.horizontal, showsIndicators: false) { line }.scrollClipDisabled().onAppear { r.scrollTo("h\(seen)", anchor: .center) } }
        } else { line }
    }
    /// It opens on now.
    private var seen: Int { let t: Int = l.first { $0.id == next }.map { m($0.at) / 60 } ?? m(now) / 60; return min(to, max(from, t)) }
    private var line: some View {
        ZStack(alignment: .topLeading) {
            ticks
            ForEach(from...to, id: \.self) { h in Words(ar(h % 12 == 0 ? 12 : h % 12), 13, .semibold, lines: 1).minimumScaleFactor(0.6).frame(width: 30, height: 20).offset(x: lead(h * 60) - 15).accessibilityHidden(true) }
            HStack(spacing: 0) { ForEach(from...to, id: \.self) { h in Color.clear.frame(width: h == to ? 36 : hour, height: 1).id("h\(h)") } }.accessibilityHidden(true)
            ForEach(Array(l.enumerated()), id: \.element.id) { i, x in bead(x, aside(i) > 0).offset(x: lead(m(x.at)) + aside(i) - 34, y: 16).zIndex(x.id == next ? 90 : 60 - Double(aside(i))) }
        }.frame(width: width, height: 106, alignment: .topLeading)
    }
    private var ticks: some View {
        var held: [(CGFloat, CGFloat)] = []
        for (i, x) in l.enumerated() { held.append((lead(m(x.at)) + aside(i), size(x) / 2 + 5)) }
        let n: Int = (to - from) * 12, w: CGFloat = width, step: CGFloat = hour / 12, past: Double = Double(m(now) - from * 60) / 5
        let free: [(CGFloat, CGFloat)] = held
        return Canvas { c, _ in
            for i in 0...n {
                let x: CGFloat = 18 + step * CGFloat(i), big: Bool = i % 12 == 0, half: CGFloat = big ? 10 : 5
                if free.contains(where: { abs($0.0 - x) < $0.1 }) { continue }
                var q = Path()
                q.move(to: CGPoint(x: w - x, y: 44 - half)); q.addLine(to: CGPoint(x: w - x, y: 44 + half))
                c.stroke(q, with: .color(Double(i) <= past ? LitTick : Tint2), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            }
        }
        .frame(width: w, height: 74).environment(\.layoutDirection, .leftToRight).contentShape(Rectangle()).onTapGesture {}.onLongPressGesture(minimumDuration: 0.5) { if let hold { buzz(); hold() } }.accessibilityHidden(true)
    }
    /// `behind`: it begins with another, and its name would be written over his.
    private func bead(_ x: Meet, _ behind: Bool) -> some View {
        Button { buzz(); pick(x) } label: {
            VStack(spacing: 3) { ball(x).frame(height: 56); Words(behind ? " " : callName(x.who), 13, x.id == next ? .bold : .medium, lines: 1).minimumScaleFactor(0.5).frame(width: max(44, min(68, hour * CGFloat(least) / 60))) }.frame(width: 68).contentShape(Rectangle())
        }.buttonStyle(Sunk(to: 0.92)).accessibilityLabel(x.who + "، " + clock(x.at) + "، " + told(x))
    }
    private func told(_ x: Meet) -> String {
        if x.open && doors.contains(x.h["id"].s) { return "عند الباب" }
        switch x.state { case "live": return "جارٍ الآن"; case "done": return "تمّ"; case "late": return "حان وقته"; case "away": return f ? "غابت" : "غاب"; case "sorry": return f ? "اعتذرت" : "اعتذر"; case "missed": return "لم يُعقد"; case "off": return "أُلغي"; default: return "قادم" }
    }
    @ViewBuilder private func ball(_ x: Meet) -> some View {
        let t: String = initial(x.who)
        if x.id == next { letter(t, 22, .white).frame(width: 54, height: 54).background { Circle().fill(PurpleFill).shadow(color: Below.opacity(0.34), radius: 9, y: 9) } }
        else if x.state == "done" { Icon("check", 17, OnDone, weight: 3).frame(width: 32, height: 32).background(Green, in: Circle()) }
        else if x.state == "next" || x.state == "late" { letter(t, 16, Purple).frame(width: 40, height: 40).background(Tint2, in: Circle()).overlay { if x.state == "late" { Circle().strokeBorder(Purple, lineWidth: 2) } } }
        else { letter(t, 14, Purple.opacity(0.5)).frame(width: 32, height: 32).background(Tint, in: Circle()) }
    }
    private func letter(_ t: String, _ z: CGFloat, _ c: Color) -> some View { Text(t).font(.custom(Plex.bold.rawValue, fixedSize: z)).foregroundStyle(c) }
}

// ───── The manager ─────
private struct Want: Identifiable { let id: Int, title: String, sub: String, icon: String, href: String }
/// Whose meeting it is: his own page, or the board when it is of no one yet.
private func personOf(_ x: Meet) -> String { let id: String = x.h["student"]["id"].s; return id.isEmpty ? "/app/board" : "/app/people/" + id }
struct AdminHome: View {
    private let requests = "/admin/requests", wants = "/admin/wants", report = "/admin/report?days=30"
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var type
    @State private var asked = false
    @State private var all = false
    @State private var first = false
    @State private var bell = false
    @State private var silent = false
    @State private var pulse: Int?
    @State private var begun = UserDefaults.standard.bool(forKey: "started")
    private var s: Store { Store.shared }
    /// The last answer is no longer fresh, or no other can come.
    private var stale: Bool { s.offline || s.tick - s.answered(s.home) > 5 * MIN }
    /// The figures are read at the hour they came: what is old is never told as if it were now.
    private var now: Int { let was: Int = s.answered(s.home); return stale && was > 0 ? was : s.tick }
    private var start: Int { midnight(now) }
    private var d: J? { s.kept(s.home) }
    private var today: [Meet] { agenda(d?["halaqat"].list ?? [], start, start + DAY, now, d?["met"].list ?? [], d?["excuses"].list ?? []) }
    private var firsts: [FirstStep] { s.me.map { firstSteps($0, d, bell: bell) } ?? [] }
    private var hello: String { "السلام عليكم، " + DAYS[weekDay(s.tick)] + " " + hijri(s.tick) }
    var body: some View {
        HomeFrame(sky, hello: hello, again: { await ask() }) { p in page(p) }
            .task { await ask() }
            .onChange(of: phase) { old, new in if new == .active && old != .active { asked = false; Task { await ask() } } }
            .onChange(of: firsts.allSatisfy { $0.done }, initial: true) { _, all in if all && d != nil && !begun { close() } }
            .sheet(isPresented: $first) { FirstSheet(l: firsts, hide: { close() }) }
    }
    private func ask() async {
        await s.load(s.home); asked = true
        bell = await Notify.allowed(); silent = !bell && bellUnasked
        await s.load(requests); await s.load(wants); await s.load(report)
        if let r = s.data[report] { pulse = pulseOf(r, nil).score }
    }
    private func close() { begun = true; first = false; UserDefaults.standard.set(true, forKey: "started") }

    // ───── The sentence comes from the figures, and never says that all is well on figures it does not have ─────
    private struct Sum_ { var on: [Meet] = [], live: [Meet] = [], done: [Meet] = [], late: [Meet] = [], missed: [Meet] = [], next: [Meet] = [] }
    private func sum(_ l: [Meet]) -> Sum_ {
        var x = Sum_()
        for m in l where m.state != "off" && m.state != "sorry" {
            x.on.append(m)
            if m.state == "live" { x.live.append(m) } else if m.state == "done" || m.state == "away" { x.done.append(m) } else if m.state == "missed" { x.missed.append(m) }
            else if m.state == "late" && now - m.at > 5 * MIN { x.late.append(m) } else { x.next.append(m) }
        }
        return x
    }
    private func three(_ a: Int, _ x: String, _ b: Int, _ y: String, _ c: Int, _ z: String) -> [Figure] { [Figure(n: ar(a), t: x), Figure(n: ar(b), t: y), Figure(n: ar(c), t: z)] }
    private func meetWord(_ n: Int) -> String { n == 1 ? "لقاءٌ" : n == 2 ? "لقاءان" : (3...10).contains(n % 100) ? "لقاءات" : "لقاءً" }
    /// «١٢ لقاءً اليوم»: one and two are said without their number.
    private func numbered(_ r: DayRound, _ n: Int) -> String { n < 3 ? r.under : r.n + " " + r.under }
    private var sky: SkySay {
        guard d != nil else { var x = blank(s.home) { Task { await ask() } }; x.mid = .round(DayRound()); return x }
        let x: Sum_ = sum(today), n: Int = x.on.count, old: Bool = stale
        var y = SkySay()
        // the new answer is on its way: nothing is said until it comes, or fails
        if old && (!asked || (!s.offline && s.errors[s.home] == nil)) { y.busy = true; y.title = "المقرأة"; y.mid = .round(DayRound()); return y }
        var r = DayRound(n: ar(n), under: meetWord(n) + " اليوم", done: Double(x.done.count) / Double(max(1, n)), live: Double(x.live.count) / Double(max(1, n)))
        var many: Int = n
        r.three = three(x.live.count, "تجري الآن", x.done.count, "تمّت", x.next.count, "قادمة")
        y.go = "لوحة اليوم"; y.icon = "table"; y.act = { s.go("/app/board") }
        if n == 0 { many = quiet(&y, &r) } else if !old { figures(&y, &r, x) }
        if old {
            let was: Int = s.answered(s.home)
            y.line = was == 0 ? "تعذّر الاتصال" : "آخر ما وصلنا " + (midnight(was) == midnight(s.tick) ? clock(was) : whenText(was, s.tick))
            y.go = g("أعد المحاولة", "أعيدي المحاولة"); y.icon = "refresh"; y.act = { Task { await ask() } }
        }
        y.mid = .round(r)
        if type.isAccessibilitySize && many > 0 { y.sub = numbered(r, many) } // the ring leaves the sky, its number stays
        let told: [String] = r.three.map { (f: Figure) -> String in f.n + " " + f.t }
        y.seen = numbered(r, many)
        if !told.isEmpty { y.seen += ": " + told.joined(separator: "، ") }
        return y
    }
    private func figures(_ y: inout SkySay, _ r: inout DayRound, _ x: Sum_) {
        let late: Int = x.late.count, missed: Int = x.missed.count, live: Int = x.live.count, done: Int = x.done.count
        let unseen: [Meet] = x.missed.filter { !Today.has("seen:" + $0.id) }
        if late > 0 {
            y.line = count(late, "لقاءٌ تأخّر", "لقاءان تأخّرا", "لقاءات تأخّرت", "لقاءً تأخّر")
            r.three = three(late, "تأخّر", live, "تجري الآن", done, "تمّت"); look(&y, x.late, [])
        } else if !unseen.isEmpty {
            y.line = count(unseen.count, "لقاءٌ لم يُعقد", "لقاءان لم يُعقدا", "لقاءات لم تُعقد", "لقاءً لم يُعقد")
            r.three = three(missed, "لم يُعقد", live, "تجري الآن", done, "تمّت"); look(&y, unseen, x.missed)
        } else if live + x.next.count == 0 {
            let away: Int = x.done.filter { $0.state == "away" }.count
            y.line = "انتهت لقاءات اليوم"; r.done = 1; r.three = three(done - away, "تمّت", away, "غاب", missed, "لم يُعقد")
        } else if live + done == 0 { y.line = (missed == 0 ? "أوّلها " : "التالي ") + clock(x.next.first?.at ?? now) }
        else { y.line = "اليوم يسير كما ينبغي" }
    }
    /// One leads to its student, more lead to the board. What was not held is looked at once a day.
    private func look(_ y: inout SkySay, _ l: [Meet], _ lost: [Meet]) {
        let one: Bool = l.count == 1, to: String = one ? personOf(l[0]) : "/app/board"
        y.go = one ? g("انظر فيه", "انظري فيه") : g("انظر فيها", "انظري فيها"); y.icon = "eye"
        y.act = { for m in lost { Today.put("seen:" + m.id) }; s.go(to) }
    }
    /// Nothing today: the ring rests, and holds the number of the next day that has any. How many they are.
    private func quiet(_ y: inout SkySay, _ r: inout DayRound) -> Int {
        let l: [Meet] = agenda(d?["halaqat"].list ?? [], start + DAY, start + 15 * DAY, now, [], d?["excuses"].list ?? []).filter { $0.state == "next" }
        y.line = "لا لقاءات اليوم"; y.go = g("افتح التقويم", "افتحي التقويم"); y.icon = "calendar"; y.act = { s.go("/app/calendar") }
        r = DayRound(n: "٠", under: "لا مواعيد قريبة")
        guard let m = l.first else { return 0 }
        let from: Int = midnight(m.at), n: Int = l.filter { midnight($0.at) == from }.count, on: String = day(m.at, now)
        r = DayRound(n: ar(n), under: meetWord(n) + (DAYS.contains(on) ? " يوم " : " ") + on)
        return n
    }

    // ───── The page ─────
    @ViewBuilder private func page(_ p: SkyPlan) -> some View {
        if d == nil { if s.errors[s.home] == nil { Wait() } else { HandySection(p) } }
        else {
            TwoSides(p) { board(p).enter(0) } rest: { strip.enter(1); looks.enter(2); HandySection(p).enter(3); SmallDoors(l: entries).padding(.top, -16).enter(4); foot.enter(5) }
        }
    }
    /// How the maqraa itself is: how many read in it, and its pulse.
    @ViewBuilder private var foot: some View {
        let n: Int = d?["counts"]["students"].i ?? 0
        if n > 0 || pulse != nil { PulseLine(n: n, score: pulse) }
    }
    @ViewBuilder private func board(_ p: SkyPlan) -> some View {
        let l: [Meet] = today.filter { $0.state != "off" && $0.state != "sorry" }
        VStack(alignment: .leading, spacing: 12) {
            Heading("لوحة اليوم", "كلّها") { s.go("/app/board") }
            if l.isEmpty { Words("لا لقاءات اليوم", 16, .regular) }
            else if p.big { Agenda(brief(l), sub: { $0.h["supervisor"].yes ? $0.h["supervisor"].s : "بلا شيخ" }, pick: { x in s.go(personOf(x)) }) }
            else { Button { buzz(); s.go("/app/board") } label: { MiniBoard(l: l, now: now, w: p.col, grow: min(1.2, p.grow)).contentShape(Rectangle()) }.buttonStyle(Sunk(to: 0.985)).accessibilityLabel(MiniBoard.told(l)) }
        }
    }
    /// Four of those that are not over, or of all when all are.
    private func brief(_ l: [Meet]) -> [Meet] { let on: [Meet] = l.filter { $0.open }; return Array((on.isEmpty ? l : on).prefix(4)) }
    @ViewBuilder private var strip: some View {
        let ask: Int = s.data[requests]?["requests"].list.count ?? 0, alone: Int = d?["unplaced"].list.count ?? 0
        let more: Int = (s.data[wants]?["wants"].list ?? []).filter { !$0["suggest"].no }.count
        let l: [(Int, [String])] = [(ask, ["طلب", "طلبان", "طلبات", "طلبًا"]), (alone, ["طالبٌ بلا شيخ", "طالبان بلا شيخ", "طلابٍ بلا شيخ", "طالبًا بلا شيخ"]), (more, ["طلب شيخٍ آخر", "طلبا شيخٍ آخر", "طلبات شيخٍ آخر", "طلبَ شيخٍ آخر"])]
        if ask + alone + more > 0 { DecideStrip(n: ask + alone + more, parts: partsText(l, "، و")) }
    }
    @ViewBuilder private var looks: some View {
        let l: [Want] = needs
        if !l.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                if l.count > 3 { Heading(g("انظر في هذه", "انظري في هذه"), all ? "أقلّ" : "كلّها " + ar(l.count)) { withAnimation(.easeOut(duration: 0.3)) { all.toggle() } } } else { Heading(g("انظر في هذه", "انظري في هذه")) }
                VStack(spacing: 0) { ForEach(all ? l : Array(l.prefix(3))) { x in if x.id > 0 { Sep() }; row(x) } }
            }
        }
    }
    private func row(_ x: Want) -> some View {
        Button { buzz(); if let q = x.href.split(separator: "?").dropFirst().first { s.text = "=" + String(q) }; s.go(x.href) } label: {
            HStack(spacing: 14) {
                Icon(x.icon, 21).frame(width: 42, height: 42).background(Tint, in: Circle())
                VStack(alignment: .leading, spacing: 0) { Words(x.title, 16, .semibold); if !x.sub.isEmpty { Words(x.sub, 13.5, .regular) } }.frame(maxWidth: .infinity, alignment: .leading)
                Icon("next", 17)
            }.padding(.vertical, 8).frame(minHeight: 64).contentShape(Rectangle())
        }.buttonStyle(Sunk(to: 0.98))
    }
    private var needs: [Want] {
        guard let d else { return [] }
        var out: [Want] = []
        func add(_ t: String, _ sub: String, _ icon: String, _ href: String) { out.append(Want(id: out.count, title: t, sub: sub, icon: icon, href: href)) }
        let c: J = d["counts"], late: Int = c["supervisors"].i - c["ready"].i, inv: Int = c["invited"].i, alone: Int = d["unplaced"].list.count
        for x in today where x.state == "late" && now - x.at > 5 * MIN { add("لم يُفتح لقاء " + x.who, x.h["supervisor"].s + "، مضى " + minutes((now - x.at) / MIN), "clock", personOf(x)) }
        if alone > 0 { add(count(alone, "طالبٌ بلا شيخ", "طالبان بلا شيخ", "طلابٌ بلا شيخ", "طالبًا بلا شيخ"), g("اختر لهم من «الناس»", "اختاري لهم من «الناس»"), "people", "/app/people?alone") }
        for h in d["halaqat"].list where !h["student"].no && h["times"].list.isEmpty && h["next"].no { add(h["student"]["name"].s + " بلا موعد", "مع " + h["supervisor"].s, "calendar", "/app/people/" + h["student"]["id"].s) }
        if late > 0 { add(count(late, "شيخٌ لم يحدّد أوقاته", "شيخان لم يحدّدا أوقاتهما", "مشايخ لم يحدّدوا أوقاتهم", "شيخًا لم يحدّدوا أوقاتهم"), "بأوقاتهم تُقترح المواعيد", "clock", "/app/people") }
        if inv > 0 { add(count(inv, "حسابٌ لم يُفعَّل", "حسابان لم يُفعَّلا", "حسابات لم تُفعَّل", "حسابًا لم يُفعَّل"), g("أعد إرسال رابط الدعوة", "أعيدي إرسال رابط الدعوة"), "key", "/app/people?new") }
        for x in d["leaves"].list { let one: Bool = x["id"].yes; add(x["name"].s + (one ? " في إجازة" : ""), "من " + day(x["from"].i) + " إلى " + day(x["to"].i - 1), "calendar", one ? "/app/people/" + x["id"].s : "/app/calendar") }
        return out
    }
    private var entries: [Entry] {
        var l: [Entry] = []
        if !begun { let x: [FirstStep] = firsts; l.append(Entry("خطواتك الأولى: " + shareOf(x), "path") { first = true }) }
        else if silent { l.append(Entry(g("فعّل التذكير", "فعّلي التذكير"), "bell") { ringMe { bell = $0; silent = false } }) }
        l.append(Entry("رسائل اليوم جاهزة", "send") { s.go("/app/letters") })
        return l
    }
}
/// One quiet line at the foot of his page, opening the pulse.
private struct PulseLine: View {
    let n: Int, score: Int?
    private var text: String {
        var t: String = n > 0 ? studentsText(n) : ""
        if let k = score { t += (n > 0 ? "، ونبض المقرأة " : "نبض المقرأة ") + ar(k) + " من " + ar(100) }
        return t
    }
    var body: some View {
        Button { buzz(); Store.shared.go("/app/report") } label: {
            HStack(spacing: 14) {
                Ring(Double(score ?? 0) / 100, 46, 4) { Icon("chart", 19, weight: 1.9) }
                Words(text, 16, .regular).frame(maxWidth: .infinity, alignment: .leading)
                Icon("next", 17, weight: 2)
            }.contentShape(Rectangle())
        }.buttonStyle(Sunk(to: 0.98)).accessibilityLabel(text).accessibilityHint("نبض المقرأة")
    }
}
private let HONOURS: Set<String> = ["شيخ", "شيخة", "الشيخ", "الشيخة", "معلّم", "معلّمة", "المعلّم", "المعلّمة", "الأستاذ", "الأستاذة", "الدكتور", "الدكتورة"]
private let JOINTS: Set<String> = ["عبد", "أبو", "ابو", "أبي", "أم", "ام", "بن", "ابن", "بنت", "آل"]
/// A name in a narrow seat, and never with dots: whole words are left out from its end until it fits. What is left is still a name, and still tells him from the others, though it must then be written smaller.
func shortName(_ name: String, _ others: [String], _ fits: (String) -> Bool) -> String {
    let w: [String] = name.split(separator: " ").map(String.init)
    guard let one = w.first else { return name }
    func head(_ n: Int) -> String { w.prefix(n).joined(separator: " ") }
    func twin(_ n: Int) -> Bool { let t: String = head(n); return others.contains(where: { (o: String) -> Bool in o != name && (o == t || o.hasPrefix(t + " ")) }) }
    let call: Int = callName(name).split(separator: " ").count, least: Int = min(w.count, max(call, HONOURS.contains(one) ? 2 : 1))
    var n: Int = w.count
    while n > least && (!fits(head(n)) || JOINTS.contains(w[n - 1])) { n -= 1 }
    while n < w.count && (JOINTS.contains(w[n - 1]) || twin(n)) { n += 1 }
    return head(n)
}
/// The day's board in small: each sheikh a line of dots, each meeting a bead in its hour, and now a line across them.
private struct MiniBoard: View {
    let l: [Meet], now: Int, w: CGFloat, grow: CGFloat
    struct Row: Identifiable { let id: String, name: String; var l: [Meet] }
    private let side: CGFloat = 92, ball: CGFloat = 28
    private var track: CGFloat { max(60, w - side) }
    private func m(_ at: Int) -> Int { (at - midnight(now)) / MIN }
    /// The hours that are shown: all of the day, or those around now when it is long.
    private var span: (from: Int, to: Int) {
        let t: [Int] = l.map { m($0.at) }, most: Int = max(3, Int(track / 48))
        let a: Int = (t.min() ?? 0) / 60, b: Int = (t.max() ?? 0) / 60 + 1
        if b - a <= most { return (a, b) }
        let from: Int = min(max(a, m(now) / 60 - 1), b - most)
        return (from, from + most)
    }
    /// Each sheikh once, though another bears his name. Those whose meeting goes on or is late come first.
    static func rows(_ l: [Meet]) -> [Row] {
        var out: [Row] = []
        for x in l {
            let name: String = x.h["supervisor"].yes ? x.h["supervisor"].s : "بلا شيخ", own: String = x.h["supervisorId"].s, id: String = own.isEmpty ? name : own
            if let i = out.firstIndex(where: { $0.id == id }) { out[i].l.append(x) } else { out.append(Row(id: id, name: name, l: [x])) }
        }
        func hot(_ r: Row) -> Bool { r.l.contains { $0.state == "live" || $0.state == "late" } }
        return out.filter { hot($0) } + out.filter { !hot($0) }
    }
    static func told(_ l: [Meet]) -> String {
        let t: [String] = rows(l).prefix(4).map { (r: Row) -> String in r.name + " " + meetingsText(r.l.count) }
        return "لوحة اليوم: " + t.joined(separator: "، ")
    }
    var body: some View {
        let all: [Row] = MiniBoard.rows(l), shown: [Row] = Array(all.prefix(4)), tall: CGFloat = CGFloat(shown.count) * 46, h = span, names: [String] = all.map { $0.name }
        VStack(alignment: .leading, spacing: 0) {
            hours(h.from, h.to).frame(height: 24).padding(.leading, side)
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) { ForEach(shown) { r in row(r, names, h.from, h.to) } }
                if m(now) > h.from * 60 && m(now) < h.to * 60 { nowLine(tall).offset(x: side + lead(m(now), h.from, h.to) - 1) }
            }
            if all.count > 4 { Words("وغيرهم " + ar(all.count - 4), 13, .medium).padding(.top, 4) }
        }.accessibilityHidden(true)
    }
    private func lead(_ minute: Int, _ from: Int, _ to: Int) -> CGFloat { 14 + (track - 28) * CGFloat(minute - from * 60) / CGFloat((to - from) * 60) }
    private func hours(_ from: Int, _ to: Int) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(from...to), id: \.self) { h in Words(ar(h % 12 == 0 ? 12 : h % 12), 13, .semibold, lines: 1).minimumScaleFactor(0.6).frame(width: 28, height: 20).offset(x: lead(h * 60, from, to) - 14) }
        }.frame(width: track, alignment: .topLeading)
    }
    private func nowLine(_ tall: CGFloat) -> some View {
        Canvas { c, z in
            var q = Path(); q.move(to: CGPoint(x: 1, y: 1)); q.addLine(to: CGPoint(x: 1, y: z.height))
            c.stroke(q, with: .color(LitTick), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 6]))
        }.frame(width: 2, height: tall).allowsHitTesting(false)
    }
    private func row(_ r: Row, _ names: [String], _ from: Int, _ to: Int) -> some View {
        let z: CGFloat = 14 * grow, name: String = shortName(r.name, names) { wideOf($0, .semibold, z) <= side - 8 }
        let seen: [Meet] = r.l.filter { m($0.at) >= from * 60 && m($0.at) <= to * 60 }
        return HStack(spacing: 0) {
            Text(name).font(.custom(Plex.semibold.rawValue, fixedSize: z)).foregroundStyle(Purple).lineLimit(1).minimumScaleFactor(0.5).frame(width: side - 6, alignment: .leading).padding(.trailing, 6)
            ZStack(alignment: .leading) {
                Dots_().frame(width: track - 16, height: 3).padding(.leading, 8)
                ForEach(seen) { x in bead(x).offset(x: lead(m(x.at), from, to) - ball / 2) }
            }.frame(width: track, height: 46, alignment: .leading)
        }.frame(height: 46)
    }
    private func bead(_ x: Meet) -> some View {
        let rim: CGFloat = 4, live: Bool = x.state == "live", done: Bool = x.state == "done", late: Bool = x.state == "late", fill: Color = live ? Green : done ? Wash : x.state == "next" || late ? Tint2 : Tint
        return ZStack {
            Circle().fill(fill)
            if live { Icon("voice", ball * 0.54, OnDone, weight: 2.4) } else if done { Icon("check", ball * 0.46, Green, weight: 3.4) }
            if late { Circle().strokeBorder(Purple, lineWidth: 2) }
        }.frame(width: ball, height: ball).padding(rim).background(SheetPaper, in: Circle()).padding(-rim)
    }
}
private struct Dots_: View {
    var body: some View {
        Canvas { c, z in
            var q = Path(); q.move(to: CGPoint(x: 1.2, y: z.height / 2)); q.addLine(to: CGPoint(x: z.width - 1.2, y: z.height / 2))
            c.stroke(q, with: .color(Tint2), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, dash: [0.1, 6.6]))
        }
    }
}
