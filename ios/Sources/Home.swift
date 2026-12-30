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
/// How long until it: a number, and what it counts. One and two are said, not written.
func untilParts(_ at: Int, _ now: Int) -> (n: String, unit: String) {
    func said(_ n: Int, _ one: String, _ two: String, _ few: String) -> (n: String, unit: String) {
        if n <= 0 { return ("لحظات", "") }
        if n == 1 { return (one, "") }
        if n == 2 { return (two, "") }
        return (ar(n), (3...10).contains(n % 100) ? few : one)
    }
    let m: Int = max(0, (at - now + MIN / 2) / MIN)
    if m < 60 { return said(m, "دقيقة", "دقيقتين", "دقائق") }
    if m < 1440 { return said((m + 30) / 60, "ساعة", "ساعتين", "ساعات") }
    return said(max(1, (midnight(at) - midnight(now)) / DAY), "يوم", "يومين", "أيّام")
}
private func untilMid(_ at: Int, _ now: Int) -> SkyMid { let x = untilParts(at, now); return .count("بعد", x.n, x.unit) }
private func untilSaid(_ at: Int, _ now: Int) -> String { let x = untilParts(at, now); return x.unit.isEmpty ? "بعد " + x.n : "بعد " + x.n + " " + x.unit }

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
    /// When there are many on a narrow phone only the word of what is now is seen; all are read aloud.
    private var tight: Bool { p.col / CGFloat(max(1, l.count)) < 53 }
    var body: some View { if p.big { rows } else { row } }
    private var row: some View {
        HStack(alignment: .top, spacing: 0) { ForEach(Array(l.enumerated()), id: \.element.id) { i, x in seat(i, x) } }
            .background(alignment: .top) { ticks.frame(height: 56) }
    }
    private func seat(_ i: Int, _ x: Knot) -> some View {
        let now: Bool = i == at
        return Button { buzz(); x.act() } label: {
            VStack(spacing: 4) {
                KnotDot(x: x, now: now).frame(height: 56)
                if tight { Words(now ? x.t : " ", 13, .bold, lines: 1).fixedSize() } else { Words(x.t, 13, now ? .bold : .medium, lines: 1).minimumScaleFactor(0.7) }
            }.frame(maxWidth: .infinity).contentShape(Rectangle())
        }.buttonStyle(Sunk(to: 0.93)).frame(maxWidth: .infinity).accessibilityLabel(told(x, now))
    }
    private func told(_ x: Knot, _ now: Bool) -> String { x.t + (x.done ? "، تمّ" : now ? "، الآن" : "") }
    private var rows: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(l.enumerated()), id: \.element.id) { i, x in
                Button { buzz(); x.act() } label: { HStack(spacing: 14) { KnotDot(x: x, now: i == at).frame(width: 56, height: 56); Words(x.t, 16, i == at ? .bold : .medium); Spacer(minLength: 0) }.contentShape(Rectangle()) }
                    .buttonStyle(Sunk(to: 0.97)).accessibilityLabel(told(x, i == at))
            }
        }
    }
    private var ticks: some View {
        let done: [Bool] = l.map { $0.done }, now: Int = at
        return Canvas { c, z in threadOf(c, z, done, now) }.environment(\.layoutDirection, .leftToRight).allowsHitTesting(false).accessibilityHidden(true)
    }
}
/// The ticks rise around what is now, as a voice does, and leave room for each place. The day runs from the right.
private func threadOf(_ c: GraphicsContext, _ z: CGSize, _ done: [Bool], _ at: Int) {
    let n: Int = Int(z.width / 6.6), many: Double = Double(max(1, done.count)), w: Double = Double(z.width)
    if n < 1 { return }
    let now: Double = at < 0 ? 1.1 : (Double(at) + 0.5) / many, pen = StrokeStyle(lineWidth: 2.4, lineCap: .round)
    for i in 0...n {
        let x: Double = Double(i) * w / Double(n), u: Double = 1 - x / w
        var held = false
        for j in done.indices {
            let r: Double = done[j] ? 16.5 : j == at ? 28 : 20, mid: Double = (Double(j) + 0.5) / many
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
    let x: Knot, now: Bool
    var body: some View {
        if x.done { Icon("check", 17, OnDone, weight: 3).frame(width: 33, height: 33).background(Green, in: Circle()) }
        else if now { Icon(x.icon, 26, .white, weight: 2).frame(width: 56, height: 56).background { Circle().fill(PurpleFill).shadow(color: Below.opacity(0.28), radius: 9, y: 8) } }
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
            Button { buzz(); read() } label: { leaf }.buttonStyle(Sunk(to: 0.985)).padding(.top, 12).accessibilityLabel(g("اقرأ ", "اقرئي ") + spanText(x))
            acts(x).padding(.top, p.big ? 14 : -30)
        }.task(id: x.from) { await open(x) }
    }
    private func open(_ x: Span) async {
        failed = false; words = []
        do { words = try await Quran.words(Span(x.from, x.from)) } catch { failed = !Task.isCancelled }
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
                ForEach(l) { x in Button { buzz(); x.act() } label: { HStack(spacing: 7) { Icon(x.icon, 17, weight: 1.9); Words(x.id, 14, .semibold) }.frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(Sunk()) }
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
                Words(ar(n), 50, .semibold, .white, lines: 1).minimumScaleFactor(0.5).frame(height: 60).frame(minWidth: 40)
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
/// «وِردان وسؤالٌ وموعد»: each kind by its number.
private func partsText(_ l: [(Int, String, String, String, String)], _ and: String) -> String {
    var out: [String] = []
    for x in l where x.0 > 0 { out.append(count(x.0, x.1, x.2, x.3, x.4)) }
    return out.joined(separator: and)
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
    @State private var w = Work()
    private enum Up: String, Identifiable { case pairs, first, word; var id: String { rawValue } }
    private var s: Store { Store.shared }
    private var now: Int { s.tick }
    private var easy: Bool { Ease.shared.on }
    private var d: J? { s.kept(home) }
    private func rank(_ h: J) -> Int { h["liveAt"].yes ? 0 : h["next"].yes ? h["next"].i : Int.max }
    /// The nearest first.
    private var pairs: [J] { (d?["halaqat"].list ?? []).sorted { rank($0) < rank($1) } }
    private var pair: J? { pairs.first { $0["id"].s == chosen } ?? pairs.first }
    private var steps: [Step] { d.map { stepsOf($0, s.kept(progress)) } ?? [] }
    private var firsts: [FirstStep] { s.me.map { firstSteps($0, d, bell: bell) } ?? [] }
    var body: some View {
        HomeFrame(sky, hello: greeting, again: { await ask() }) { p in page(p) }
            .task { await ask() }
            .onChange(of: firsts.allSatisfy { $0.done }, initial: true) { _, all in if all && d != nil && !pairs.isEmpty && !begun { close() } }
            .sheet(item: $reading) { x in ReadSheet(h: x.j) { on in tick("wird:" + x.id, on) } }
            .sheet(item: $book) { x in BookSheet(h: x.h, at: x.at) }
            .sheet(item: $up) { x in sheet(x) }
    }
    private func ask() async {
        for u in [home, progress, turns] where s.data[u] == nil { if let k = s.kept(u) { s.data[u] = k } } // the last that was kept, until the new comes
        Takes.shared.load(); bell = await Notify.allowed()
        await s.load(home); await s.load(progress); await s.load(turns)
        let l: [Span] = (s.kept(turns)?["turns"].list ?? []).filter { $0["rating"].i >= 3 && $0["kind"].s != "tafsir" }.compactMap { $0["span"].span }, day: Int = amman(nowMs())
        let one: Ref? = await Task.detached(priority: .utility) { () -> Ref? in keepsakeOf(l, day) { Seeker.size($0) } }.value
        if let r = one, let w = try? await Quran.words(Span(r, r)), !w.isEmpty { gem = r } else { gem = nil } // nothing stands where it cannot be shown
        let mine: [Span] = pairs.flatMap { (h: J) -> [Span] in [h["portion"].span, h["review"].span].compactMap { $0 } }
        Task { await Shelf.shared.keep(mine) } // it may take long, and no one waits for it
    }
    private func close() { begun = true; UserDefaults.standard.set(true, forKey: "started"); up = nil }
    private func tick(_ k: String, _ on: Bool) { w.run(then: { s.refresh(home) }) { try await Api.post("/student/ticks", ["key": k, "on": on]) } }
    private func back(_ h: J) {
        let id: String = h["id"].s, at: Int = h["next"].i
        w.run("سُحب اعتذارك، وننتظرك.", then: { s.refresh(home) }) { try await Api.post("/student/halaqat/\(id)/excuse", ["at": at, "undo": true]) }
    }

    // ───── The sky: the first true thing ─────
    private var sky: SkySay {
        guard d != nil else { return blank(home) { Task { await ask() } } }
        guard let h = pair else { return newcomer }
        var x = SkySay()
        let at: Int = h["next"].i, id: String = h["id"].s, who: String = h["supervisor"].s, with: String = who.isEmpty ? "" : "مع " + who
        let sorry: Bool = at > 0 && h["excused"].list.contains { $0.i == at }
        x.meet = id; x.sub = with; x.many = pairs.count > 1; x.turn = { up = .pairs }
        if h["liveAt"].yes {
            x.line = g("شيخك ينتظرك", "معلّمتك تنتظرك"); x.sub = "اللقاء مفتوح" + (with.isEmpty ? "" : "، " + with); x.mid = .word("الآن"); x.calls = true; x.live = true
            x.go = g("ادخل اللقاء", "ادخلي اللقاء"); x.icon = "live"; x.act = { s.go("/app/live/" + id) }; x.seen = g("شيخك في اللقاء ينتظرك الآن", "معلّمتك في اللقاء تنتظرك الآن")
            return x
        }
        if sorry { return excused(x, h) }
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
        if at > 0 { x.line = whenText(at, now); x.title = "لقاؤك " + whenText(at, now); x.mid = untilMid(at, now); x.seen = g("أنت وشيخك، ", "أنتِ ومعلّمتك، ") + untilSaid(at, now); moved(&x, h, with) }
        else { x.line = "يُحدَّد موعدك قريبًا"; x.mid = .word("قريبًا"); x.seen = g("أنت وشيخك", "أنتِ ومعلّمتك") }
        ready(&x, at)
        return x
    }
    private func moved(_ x: inout SkySay, _ h: J, _ with: String) {
        if h["moved"].no { return }
        x.sub = "نُقل عن " + whenText(h["moved"]["at"].i, now) + (with.isEmpty ? "" : "، " + with)
    }
    /// He is excused from it: he may come after all, or choose another time when one is owed to him.
    private func excused(_ was: SkySay, _ h: J) -> SkySay {
        var x: SkySay = was
        x.meet = ""; x.line = g("اعتذرتَ عن لقائك", "اعتذرتِ عن لقائك"); x.sub = whenText(h["next"].i, now); x.guest = false; x.seen = g("شيخك وحده، ومكانك خالٍ", "معلّمتك وحدها، ومكانك خالٍ")
        let come: () -> Void = { back(h) }
        if h["owed"].i > 0 {
            x.go = g("احجز بديلًا", "احجزي بديلًا"); x.icon = "calendar"; x.act = { book = Booking(h: h, at: nil) }; x.open = x.act; x.hint = "تختار وقتًا آخر"
            x.link = "سأحضر"; x.linkIcon = "undo"; x.ease = come
        } else { x.go = "سأحضر"; x.icon = "undo"; x.act = come }
        return x
    }
    /// The meeting is far: the button leads through the day, then to the mushaf.
    private func ready(_ x: inout SkySay, _ at: Int) {
        let l: [Step] = steps
        if !l.contains(where: { !$0.done }) { x.go = g("افتح المصحف", "افتحي المصحف"); x.icon = "mushaf"; x.act = { s.go("/app/mushaf") }; return }
        x.icon = "play"; x.act = { s.step = ""; s.go("/app/session") }
        if at > 0 && at - now < 12 * HOUR { x.go = g("استعدّ للقاء", "استعدّي للقاء") }
        else { x.go = l.contains { $0.done } ? g("أكمل يومك", "أكملي يومك") : g("ابدأ يومك", "ابدئي يومك") }
    }
    private var newcomer: SkySay {
        var x = SkySay()
        x.line = g("نختار لك شيخًا", "نختار لكِ معلّمة"); x.sub = "يصلك الخبر هنا حين يتمّ"; x.mid = .word("قريبًا"); x.rugs = .noSheikh; x.seen = g("أنت على بساطك، وبساط شيخك ينتظره", "أنتِ على بساطك، وبساط معلّمتك ينتظرها")
        if let f = firsts.first(where: { !$0.done }) { x.go = f.full; x.icon = f.icon; x.act = { s.go(f.href) } } else { x.go = g("افتح المصحف", "افتحي المصحف"); x.icon = "mushaf"; x.act = { s.go("/app/mushaf") } }
        return x
    }

    // ───── The page ─────
    @ViewBuilder private func page(_ p: SkyPlan) -> some View {
        if d == nil { if s.errors[home] == nil { Wait() } else { HandySection(p) } }
        else if let h = pair {
            if easy { TwoSides(p) { WirdPart(h: h, p: p) { reading = Item(h) }.enter(0); todo.enter(1) } rest: { quiet(h, p).enter(2); everything.enter(3) } }
            else { TwoSides(p) { threadPart(p).enter(0); WirdPart(h: h, p: p) { reading = Item(h) }.enter(1) } rest: { HandySection(p).enter(2); quiet(h, p).enter(3); SmallDoors(l: entries(h)).padding(.top, -16).enter(4) } }
        } else {
            TwoSides(p) { firstThread(p).enter(0) } rest: {
                HandySection(p, title: g("ابدأ من الآن", "ابدئي من الآن"), first: ["/app/mushaf", "/app/practice", "/app/find", "/app/challenge"]).enter(1)
                QuietLine(ava: "المقرأة", act: { s.go("/app/ready") }) { Words("المقرأة", 13, .semibold); Words("لقاؤك الأوّل تعارفٌ وقراءةٌ يسيرة.", 16, .regular) }.enter(2)
            }
        }
    }
    /// Within a day of the meeting, the phone that was never tried stands at the head of the day.
    private var untried: Bool {
        let l: [Int] = pairs.map { $0["next"].i }.filter { $0 > now }
        guard let next = l.min() else { return false }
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
            DayThread(l: l.map { (x: FirstStep) -> Knot in Knot(id: x.id, icon: x.icon, t: x.t, done: x.done) { s.go(x.href) } }, p: p)
        }
    }
    /// What is said of his meetings, then his sheikh's word of this week, then a verse he keeps.
    @ViewBuilder private func quiet(_ h: J, _ p: SkyPlan) -> some View {
        let last: J = d?["last"] ?? J(nil)
        if let t = news(h) { QuietLine(icon: "bell", act: { s.go("/app/times") }) { Words(t, 16, .medium, lines: 4) } }
        else if last["note"].yes && last["at"].i > now - 7 * DAY {
            QuietLine(ava: sheikhOf(last), act: { up = .word }) { Words(sheikhOf(last), 13, .semibold, lines: 1); Words(last["note"].s, 16, .regular, lines: 3) }
        }
        else if let r = gem, !easy { Keepsake(r: r, p: p) }
    }
    private func sheikhOf(_ last: J) -> String {
        let n: String = pairs.first { $0["kind"].s == last["kind"].s }?["supervisor"].s ?? ""
        return n.isEmpty ? g("شيخك", "معلّمتك") : n
    }
    private func news(_ h: J) -> String? {
        for x in [h] + pairs {
            if !x["leave"].no { return leaveText(x["leave"], now) }
            if let o = x["off"].list.first { return "أُلغي لقاء " + whenText(o["at"].i, now) + (o["note"].yes ? ". " + o["note"].s : "") }
        }
        return nil
    }
    private func entries(_ h: J) -> [Entry] {
        var l: [Entry] = []
        if let o = ([h] + pairs).first(where: { $0["owed"].i > 0 }) { l.append(Entry(count(o["owed"].i, g("لك لقاءٌ تعوّضه", "لكِ لقاءٌ تعوّضينه"), g("لك لقاءان تعوّضهما", "لكِ لقاءان تعوّضينهما"), g("لقاءات تعوّضها", "لقاءات تعوّضينها"), g("لقاءً تعوّضه", "لقاءً تعوّضينه")), "calendar") { book = Booking(h: o, at: nil) }) }
        if !begun && !knots.isEmpty { let f: [FirstStep] = firsts; l.append(Entry("خطواتك الأولى: " + shareOf(f), "path") { up = .first }) }
        if let k = Khatmas.shared.now { l.append(Entry(k.done ? "ختمتَ القرآن" : "ختمتك: الجزء " + ar(juzOf(min(604, k.at))), "mushaf") { s.go("/app/khatma") }) }
        let v = pactOf(d?["week"].list ?? [])
        if v.days > 0 { l.append(Entry("عهدك: " + ar(min(v.n, v.days)) + " من " + ar(v.days), "flag") { s.go("/app/path") }) }
        return Array(l.prefix(2))
    }

    // ───── «الوضع الميسّر»: what is read, what is asked, and one door to the rest ─────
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
        case .pairs: SheetBox("لقاءاتك", g("المس لقاءً لتراه في صفحتك", "المسي لقاءً لتريه في صفحتك")) { ForEach(pairs.map { Item($0) }) { y in one(y.j) } }
        case .first: FirstSheet(l: firsts, hide: { close() })
        case .word: lastWord(d?["last"] ?? J(nil))
        }
    }
    private func one(_ h: J) -> some View {
        let k: Kind = kind(h["kind"].s), here: Bool = h["id"].s == pair?["id"].s
        let when: String = h["liveAt"].yes ? "مفتوحٌ الآن" : h["next"].yes ? whenText(h["next"].i, now) : "يُحدَّد موعده قريبًا"
        return Line(k.label + "، مع " + h["supervisor"].s, when, k.icon, here, act: { chosen = h["id"].s; up = nil }) { if here { Icon("check", 20, Green, weight: 2.6) } }
    }
    private func lastWord(_ x: J) -> some View {
        SheetBox(g("كلمة شيخك", "كلمة معلّمتك"), sheikhOf(x) + "، " + day(x["at"].i, now)) {
            Note(x["note"].s); Rate(x["rating"].i)
            Btn("تلاواتك كلّها", .soft, icon: "voice") { up = nil; s.go("/app/turns") }
        }
    }
}

// ───── The sheikh ─────
struct SheikhHome: View {
    private let waiting = "/supervisor/waiting", plans = "/supervisor/plans", asks = "/supervisor/questions"
    @State private var open: Meet?
    @State private var off = false
    @State private var first = false
    @State private var bell = false
    @State private var begun = UserDefaults.standard.bool(forKey: "started")
    private var s: Store { Store.shared }
    private var f: Bool { s.me?.f == true }
    private var now: Int { s.tick }
    private var start: Int { midnight(now) }
    private var d: J? { s.kept(s.home) }
    private var pairs: [J] { d?["halaqat"].list ?? [] }
    private var today: [Meet] { agenda(pairs, start, start + DAY, now, d?["met"].list ?? [], d?["excuses"].list ?? []) }
    private var later: [Meet] { agenda(pairs, start + DAY, start + 15 * DAY, now, [], d?["excuses"].list ?? []).filter { $0.state == "next" } }
    private var here: Set<String> { Set((s.data[waiting]?["next"].list ?? []).filter { $0["here"].yes }.map { $0["halaqa"].s }) }
    private var firsts: [FirstStep] { s.me.map { firstSteps($0, d, bell: bell) } ?? [] }
    private func homeAgain() { s.refresh(s.home) }
    var body: some View {
        HomeFrame(sky, hello: greeting, again: { await ask() }) { p in page(p) }
            .task { await ask() }
            .task { while !Task.isCancelled { await s.load(waiting); try? await Task.sleep(for: .seconds(20)) } }
            .onChange(of: firsts.allSatisfy { $0.done }, initial: true) { _, all in if all && d != nil && !begun { close() } }
            .sheet(item: $open) { x in MeetSheet(x: x, saved: homeAgain) }
            .sheet(isPresented: $off) { DayOffSheet(rest: today.filter { $0.state == "next" || $0.state == "late" }) }
            .sheet(isPresented: $first) { FirstSheet(l: firsts, hide: { close() }) }
    }
    private func ask() async { bell = await Notify.allowed(); await s.load(s.home); await s.load(plans); await s.load(asks) }
    private func close() { begun = true; first = false; UserDefaults.standard.set(true, forKey: "started") }

    // ───── The sky ─────
    private var sky: SkySay {
        guard d != nil else { return blank(s.home) { Task { await ask() } } }
        if pairs.isEmpty { return empty }
        let l: [Meet] = today, doors: Set<String> = here
        if let x = l.first(where: { $0.state == "live" }) { return running(x) }
        if let x = l.first(where: { $0.open && doors.contains($0.h["id"].s) }) { return door(x) }
        if let x = upNext(l) { return x.state == "late" || x.at - now < MIN / 2 ? late(x) : coming(x) }
        return over
    }
    private func wird(_ x: Meet) -> String { (x.h["portion"].span.map { spanText($0) + "، " } ?? "") + minutes(x.h["duration"].i) }
    private func begin(_ x: inout SkySay, _ m: Meet, _ t: String) { let id: String = m.h["id"].s; x.meet = id; x.go = t; x.icon = "live"; x.act = { s.go("/app/live/" + id) }; x.open = { open = m }; x.hint = "خطّته وتفاصيله" }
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
        x.line = "حان لقاء " + callName(m.who); x.sub = past > 3 ? "مضى " + minutes(past) : wird(m); x.mid = .word("الآن"); x.seen = x.line
        begin(&x, m, starts)
        return x
    }
    private func coming(_ m: Meet) -> SkySay {
        var x = SkySay()
        x.line = callName(m.who) + "، " + clock(m.at); x.sub = wird(m); x.mid = untilMid(m.at, now); x.seen = g("أنت و", "أنتِ و") + callName(m.who) + "، " + untilSaid(m.at, now)
        begin(&x, m, starts)
        if m.at - now >= 45 * MIN { x.meet = ""; x.go = g("انظر خطّته", "انظري خطّتها"); x.icon = "list"; x.act = { open = m } }
        return x
    }
    /// Today is over, or had nothing: the first of what comes.
    private var over: SkySay {
        var x = SkySay()
        x.act = { s.go("/app/calendar") }; x.icon = "calendar"
        guard let m = later.first else {
            x.line = "لا لقاءات قريبة"; x.sub = "تظهر هنا حين تُحدَّد المواعيد"; x.go = g("افتح التقويم", "افتحي التقويم"); x.seen = g("أنت على بساطك", "أنتِ على بساطك"); x.rugs = .noStudent
            return x
        }
        let next: Bool = midnight(m.at) == start + DAY
        x.line = whenText(m.at, now); x.sub = g("أوّلها ", "أولاها ") + callName(m.who); x.mid = untilMid(m.at, now); x.open = { open = m }; x.hint = "خطّته وتفاصيله"; x.seen = "أوّل لقاءٍ لك " + untilSaid(m.at, now)
        x.go = next ? g("انظر يوم غد", "انظري يوم غد") : g("انظر التقويم", "انظري التقويم")
        return x
    }
    private var empty: SkySay {
        var x = SkySay()
        x.line = g("لم يُسنَد إليك طالبٌ بعد", "لم تُسنَد إليك طالبةٌ بعد"); x.sub = g("يظهر هنا بموعده", "تظهر هنا بموعدها"); x.rugs = .noStudent; x.seen = g("أنت على بساطك، وبساط الطالب ينتظره", "أنتِ على بساطك، وبساط الطالبة ينتظرها")
        if d?["hours"].i == 0 { x.go = g("حدّد أوقاتك", "حدّدي أوقاتك"); x.icon = "clock"; x.act = { s.go("/app/hours") } } else { x.go = g("افتح المصحف", "افتحي المصحف"); x.icon = "mushaf"; x.act = { s.go("/app/mushaf") } }
        return x
    }

    // ───── The page ─────
    @ViewBuilder private func page(_ p: SkyPlan) -> some View {
        if d == nil { if s.errors[s.home] == nil { Wait() } else { HandySection(p) } }
        else {
            VStack(alignment: .leading, spacing: 34) {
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
            Heading("يومك", l.isEmpty ? "" : left > 0 ? "بقي " + meetingsText(left) : "انتهت كلّها")
            if l.isEmpty { Words("لا لقاءات اليوم", 16, .regular) }
            else if p.big { Agenda(l, sub: { sub($0) }, f: f, pick: { open = $0 }) }
            else { HourLine(l: l, now: now, next: upNext(l)?.id ?? "", room: wide, hold: hold) { open = $0 }.id(start) }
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
        if !l.isEmpty { DecideStrip(n: l.count, parts: parts(l)) }
    }
    private func parts(_ l: [Decision]) -> String {
        func n(_ k: String) -> Int { l.filter { $0.key.hasPrefix(k) }.count }
        var out: [(Int, String, String, String, String)] = []
        out.append((n("pl"), "وِردٌ", "وِردان", "أوراد", "وِردًا")); out.append((n("qu"), "سؤالٌ", "سؤالان", "أسئلة", "سؤالًا")); out.append((n("sw"), "موعدٌ", "موعدان", "مواعيد", "موعدًا"))
        out.append((n("ra"), "تقديرٌ", "تقديران", "تقديرات", "تقديرًا")); out.append((n("mi"), "غيابٌ", "غيابان", "غيابات", "غيابًا"))
        return partsText(out, " و") + ". دقيقةٌ تكفي"
    }
    /// Those who need him, by the same rule as the list of students.
    @ViewBuilder private func faces(_ p: SkyPlan) -> some View {
        let l: [Item] = pairs.filter { !$0["student"].no && !needOf($0).isEmpty }.map { Item($0) }
        if !l.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Heading(g("من يحتاجك", "من تحتاجك"), g("كلّهم", "كلّهنّ")) { s.text = "=need"; s.go("/app/students") }
                if p.big { ForEach(l.prefix(3)) { x in Line(x.j["student"]["name"].s, needOf(x.j), ava: x.j["student"]["name"].s, f: f, act: { s.go("/app/students/" + x.j["student"]["id"].s) }) } }
                else { HStack(alignment: .top, spacing: 0) { ForEach(l.prefix(3)) { x in face(x.j).frame(maxWidth: .infinity) } } }
            }
        }
    }
    private func face(_ h: J) -> some View {
        let n: String = h["student"]["name"].s
        return Button { buzz(); s.go("/app/students/" + h["student"]["id"].s) } label: {
            VStack(spacing: 0) { Ava(n, f, 66).padding(.bottom, 9); Words(callName(n), 16, .semibold, lines: 1).minimumScaleFactor(0.7); Words(needOf(h), 13, .regular, lines: 2, center: true).minimumScaleFactor(0.85) }.padding(.horizontal, 3).contentShape(Rectangle())
        }.buttonStyle(Sunk())
    }
    private var entries: [Entry] {
        var l: [Entry] = []
        if d?["hours"].i == 0 && begun && !pairs.isEmpty { l.append(Entry(g("حدّد أوقاتك", "حدّدي أوقاتك"), "clock") { s.go("/app/hours") }) }
        if let d { let n: Int = sheikhMsgs(d).count; if n > 0 { l.append(Entry(count(n, "رسالةٌ جاهزة", "رسالتان جاهزتان", "رسائل جاهزة", "رسالةً جاهزة"), "send") { s.go("/app/letters") }) } }
        if !begun { let x: [FirstStep] = firsts; l.append(Entry("خطواتك الأولى: " + shareOf(x), "path") { first = true }) }
        else if untried { l.append(Entry("هل هاتفي جاهز؟", "phones") { s.go("/app/ready") }) }
        if rest > 1 { l.append(Entry("تعذّر عليّ بقيّة اليوم", "bell-off") { off = true }) }
        return l
    }
    private var untried: Bool {
        let l: [Int] = pairs.map { $0["next"].i }.filter { $0 > now }
        guard let next = l.min() else { return false }
        return next - now <= DAY && !Readiness.fine(now)
    }
}
/// Today as a line of hours: a tick for every five minutes, and each student a bead at his time. It runs from the right.
private struct HourLine: View {
    let l: [Meet], now: Int, next: String, room: CGFloat, hold: (() -> Void)?, pick: (Meet) -> Void
    init(l: [Meet], now: Int, next: String, room: CGFloat, hold: (() -> Void)?, pick: @escaping (Meet) -> Void) { self.l = l; self.now = now; self.next = next; self.room = room; self.hold = hold; self.pick = pick }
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
            ForEach(Array(l.enumerated()), id: \.element.id) { i, x in bead(x).offset(x: lead(m(x.at)) + aside(i) - 34, y: 16).zIndex(x.id == next ? 90 : 60 - Double(aside(i))) }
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
    private func bead(_ x: Meet) -> some View {
        Button { buzz(); pick(x) } label: {
            VStack(spacing: 3) { ball(x).frame(height: 56); Words(callName(x.who), 13, x.id == next ? .bold : .medium, lines: 1).minimumScaleFactor(0.7).frame(width: max(44, min(68, hour * CGFloat(least) / 60))) }.frame(width: 68).contentShape(Rectangle())
        }.buttonStyle(Sunk(to: 0.92)).accessibilityLabel(x.who + "، " + clock(x.at) + "، " + told(x))
    }
    private func told(_ x: Meet) -> String {
        switch x.state { case "live": return "الآن"; case "done": return "تمّ"; case "late": return "حان وقته"; case "away": return "غاب"; case "sorry": return "اعتذر"; case "missed": return "لم يُعقد"; case "off": return "أُلغي"; default: return "قادم" }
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
struct AdminHome: View {
    private let requests = "/admin/requests", wants = "/admin/wants"
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var type
    @State private var asked = false
    @State private var all = false
    @State private var first = false
    @State private var bell = false
    @State private var begun = UserDefaults.standard.bool(forKey: "started")
    private var s: Store { Store.shared }
    private var now: Int { s.tick }
    private var start: Int { midnight(now) }
    private var d: J? { s.kept(s.home) }
    private var today: [Meet] { agenda(d?["halaqat"].list ?? [], start, start + DAY, now, d?["met"].list ?? [], d?["excuses"].list ?? []) }
    private var firsts: [FirstStep] { s.me.map { firstSteps($0, d, bell: bell) } ?? [] }
    private var hello: String { "السلام عليكم، " + DAYS[weekDay(now)] + " " + hijri(now) }
    var body: some View {
        HomeFrame(sky, hello: hello, again: { await ask() }) { p in page(p) }
            .task { await ask() }
            .onChange(of: phase) { old, new in if new == .active && old != .active { asked = false; Task { await ask() } } }
            .onChange(of: firsts.allSatisfy { $0.done }, initial: true) { _, all in if all && d != nil && !begun { close() } }
            .sheet(isPresented: $first) { FirstSheet(l: firsts, hide: { close() }) }
    }
    private func ask() async { await s.load(s.home); asked = true; bell = await Notify.allowed(); await s.load(requests); await s.load(wants) }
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
    private func meetWord(_ n: Int) -> String { n == 1 ? "لقاء" : n == 2 ? "لقاءان" : (3...10).contains(n % 100) ? "لقاءات" : "لقاءً" }
    private var sky: SkySay {
        guard d != nil else { return blank(s.home) { Task { await ask() } } }
        let x: Sum_ = sum(today), n: Int = x.on.count, old: Int = s.answered(s.home)
        let fresh: Bool = !s.offline && s.errors[s.home] == nil && now - old < 5 * MIN
        var r = DayRound(n: ar(n), under: meetWord(n) + " اليوم", done: Double(x.done.count) / Double(max(1, n)), live: Double(x.live.count) / Double(max(1, n)))
        r.three = three(x.live.count, "تجري الآن", x.done.count, "تمّت", x.next.count, "قادمة")
        var y = SkySay()
        y.go = "لوحة اليوم"; y.icon = "table"; y.act = { s.go("/app/board") }
        if !fresh && !asked { y.busy = true; y.go = ""; y.title = "المقرأة" }
        else if !fresh {
            y.line = old == 0 ? "تعذّر الاتصال" : "آخر ما وصلنا " + (midnight(old) == start ? clock(old) : whenText(old, now))
            y.go = g("أعد المحاولة", "أعيدي المحاولة"); y.icon = "refresh"; y.act = { Task { await ask() } }
        }
        else if n == 0 { quiet(&y, &r) }
        else { figures(&y, &r, x) }
        y.mid = .round(r)
        if type.isAccessibilitySize { y.sub = r.n + " " + r.under } // the ring leaves the sky, its number stays
        let told: [String] = r.three.map { (f: Figure) -> String in f.n + " " + f.t }
        y.seen = r.n + " " + r.under
        if !told.isEmpty { y.seen += ": " + told.joined(separator: "، ") }
        return y
    }
    private func figures(_ y: inout SkySay, _ r: inout DayRound, _ x: Sum_) {
        let late: Int = x.late.count, missed: Int = x.missed.count, live: Int = x.live.count, done: Int = x.done.count
        if late > 0 {
            y.line = count(late, "لقاءٌ تأخّر", "لقاءان تأخّرا", "لقاءات تأخّرت", "لقاءً تأخّر")
            r.three = three(late, "تأخّر", live, "تجري الآن", done, "تمّت"); look(&y, x.late)
        } else if x.missed.contains(where: { !Today.has("seen:" + $0.id) }) {
            y.line = count(missed, "لقاءٌ لم يُعقد", "لقاءان لم يُعقدا", "لقاءات لم تُعقد", "لقاءً لم يُعقد")
            r.three = three(missed, "لم يُعقد", live, "تجري الآن", done, "تمّت"); look(&y, x.missed)
        } else if live + x.next.count == 0 {
            let away: Int = x.done.filter { $0.state == "away" }.count
            y.line = "انتهت لقاءات اليوم"; r.done = 1; r.three = three(done - away, "تمّت", away, "غاب", missed, "لم يُعقد")
        } else if live + done == 0 { y.line = (missed == 0 ? "أوّلها " : "التالي ") + clock(x.next.first?.at ?? now) }
        else { y.line = "اليوم يسير كما ينبغي" }
    }
    /// One leads to its student, more lead to the board. What was not held is looked at once a day.
    private func look(_ y: inout SkySay, _ l: [Meet]) {
        let one: Bool = l.count == 1, who: String = l.first?.h["student"]["id"].s ?? ""
        y.go = one ? g("انظر فيه", "انظري فيه") : g("انظر فيها", "انظري فيها"); y.icon = "eye"
        y.act = { for m in l where m.state == "missed" { Today.put("seen:" + m.id) }; s.go(one && !who.isEmpty ? "/app/people/" + who : "/app/board") }
    }
    /// Nothing today: the ring rests, and holds the number of the next day that has any.
    private func quiet(_ y: inout SkySay, _ r: inout DayRound) {
        let l: [Meet] = agenda(d?["halaqat"].list ?? [], start + DAY, start + 8 * DAY, now, [], d?["excuses"].list ?? []).filter { $0.state == "next" }
        y.line = "لا لقاءات اليوم"; y.go = g("افتح التقويم", "افتحي التقويم"); y.icon = "calendar"; y.act = { s.go("/app/calendar") }
        r = DayRound(n: "٠", under: "لا مواعيد قريبة")
        guard let m = l.first else { return }
        let from: Int = midnight(m.at), n: Int = l.filter { midnight($0.at) == from }.count
        r = DayRound(n: ar(n), under: meetWord(n) + (from == start + DAY ? " غدًا" : " يوم " + DAYS[weekDay(m.at)]))
    }

    // ───── The page ─────
    @ViewBuilder private func page(_ p: SkyPlan) -> some View {
        if d == nil { if s.errors[s.home] == nil { Wait() } else { HandySection(p) } }
        else {
            TwoSides(p) { board(p).enter(0) } rest: { strip.enter(1); looks.enter(2); HandySection(p).enter(3); SmallDoors(l: entries).padding(.top, -16).enter(4) }
        }
    }
    @ViewBuilder private func board(_ p: SkyPlan) -> some View {
        let l: [Meet] = today.filter { $0.state != "off" }
        VStack(alignment: .leading, spacing: 12) {
            Heading("لوحة اليوم", "كلّها") { s.go("/app/board") }
            if l.isEmpty { Words("لا لقاءات اليوم", 16, .regular) }
            else if p.big { Agenda(Array(l.filter { $0.open }.prefix(4)), sub: { $0.h["supervisor"].s }, pick: { x in s.go("/app/people/" + x.h["student"]["id"].s) }) }
            else { Button { buzz(); s.go("/app/board") } label: { MiniBoard(l: l, now: now, w: p.col).contentShape(Rectangle()) }.buttonStyle(Sunk(to: 0.985)).accessibilityLabel("لوحة اليوم، " + meetingsText(l.count)) }
        }
    }
    @ViewBuilder private var strip: some View {
        let ask: Int = s.data[requests]?["requests"].list.count ?? 0, alone: Int = d?["unplaced"].list.count ?? 0
        let more: Int = (s.data[wants]?["wants"].list ?? []).filter { !$0["suggest"].no }.count
        let l: [(Int, String, String, String, String)] = [(ask, "طلبٌ", "طلبان", "طلبات", "طلبًا"), (alone, "طالبٌ بلا شيخ", "طالبان بلا شيخ", "طلابٍ بلا شيخ", "طالبًا بلا شيخ"), (more, "طالبٌ يريد شيخًا آخر", "طالبان يريدان شيخًا آخر", "طلابٍ يريدون شيخًا آخر", "طالبًا يريدون شيخًا آخر")]
        if ask + alone + more > 0 { DecideStrip(n: ask + alone + more, parts: partsText(l, "، و")) }
    }
    @ViewBuilder private var looks: some View {
        let l: [Want] = needs
        if !l.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                if l.count > 3 && !all { Heading(g("انظر في هذه", "انظري في هذه"), "كلّها " + ar(l.count)) { withAnimation(.easeOut(duration: 0.3)) { all = true } } } else { Heading(g("انظر في هذه", "انظري في هذه")) }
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
        for x in today where x.state == "late" && now - x.at > 5 * MIN { add("لم يُفتح لقاء " + x.who, x.h["supervisor"].s + "، مضى " + minutes((now - x.at) / MIN), "clock", "/app/people/" + x.h["student"]["id"].s) }
        if alone > 0 { add(count(alone, "طالبٌ بلا شيخ", "طالبان بلا شيخ", "طلابٌ بلا شيخ", "طالبًا بلا شيخ"), "اختر لهم من «الناس»", "people", "/app/people?alone") }
        for h in d["halaqat"].list where !h["student"].no && h["times"].list.isEmpty && h["next"].no { add(h["student"]["name"].s + " بلا موعد", "مع " + h["supervisor"].s, "calendar", "/app/people/" + h["student"]["id"].s) }
        if late > 0 { add(count(late, "شيخٌ لم يحدّد أوقاته", "شيخان لم يحدّدا أوقاتهما", "مشايخ لم يحدّدوا أوقاتهم", "شيخًا لم يحدّدوا أوقاتهم"), "بأوقاتهم تُقترح المواعيد", "clock", "/app/people") }
        if inv > 0 { add(count(inv, "حسابٌ لم يُفعَّل", "حسابان لم يُفعَّلا", "حسابات لم تُفعَّل", "حسابًا لم يُفعَّل"), "أعد إرسال رابط الدعوة", "key", "/app/people?new") }
        for x in d["leaves"].list { let one: Bool = x["id"].yes; add(x["name"].s + (one ? " في إجازة" : ""), "من " + day(x["from"].i) + " إلى " + day(x["to"].i - 1), "calendar", one ? "/app/people/" + x["id"].s : "/app/calendar") }
        return out
    }
    private var entries: [Entry] {
        var l: [Entry] = [Entry("رسائل جاهزة", "send") { s.go("/app/letters") }]
        if !begun { let x: [FirstStep] = firsts; l.append(Entry("خطواتك الأولى: " + shareOf(x), "path") { first = true }) }
        return l
    }
}
/// The day's board in small: each sheikh a line of dots, each meeting a bead in its hour, and now a line across them.
private struct MiniBoard: View {
    let l: [Meet], now: Int, w: CGFloat
    private struct Row: Identifiable { let id: String, l: [Meet] }
    private let name: CGFloat = 92
    private func m(_ at: Int) -> Int { (at - midnight(now)) / MIN }
    private var from: Int { (l.map { m($0.at) }.min() ?? 0) / 60 }
    private var to: Int { max(from + 1, ((l.map { m($0.at) }.max() ?? 60) + 59) / 60) }
    /// Those whose meeting goes on or is late come first.
    private var rows: [Row] {
        var names: [String] = [], by: [String: [Meet]] = [:]
        for x in l { let n: String = x.h["supervisor"].yes ? x.h["supervisor"].s : "بلا شيخ"; if by[n] == nil { names.append(n) }; by[n, default: []].append(x) }
        let all: [Row] = names.map { Row(id: $0, l: by[$0] ?? []) }
        func hot(_ r: Row) -> Bool { r.l.contains { $0.state == "live" || $0.state == "late" } }
        return all.filter { hot($0) } + all.filter { !hot($0) }
    }
    private var track: CGFloat { max(60, w - name) }
    private func lead(_ minute: Int) -> CGFloat { 14 + (track - 28) * CGFloat(minute - from * 60) / CGFloat((to - from) * 60) }
    /// A long day makes the beads smaller.
    private var ball: CGFloat { let h: CGFloat = (track - 28) / CGFloat(to - from); return h >= 40 ? 28 : h >= 26 ? 22 : 17 }
    var body: some View {
        let all: [Row] = rows, shown: [Row] = Array(all.prefix(4)), tall: CGFloat = CGFloat(shown.count) * 46
        VStack(alignment: .leading, spacing: 0) {
            hours.frame(height: 24).padding(.leading, name)
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) { ForEach(shown) { r in row(r) } }
                if m(now) >= from * 60 && m(now) <= to * 60 { nowLine(tall).offset(x: name + lead(m(now)) - 1) }
            }
            if all.count > 4 { Words("وغيرهم " + ar(all.count - 4), 13, .medium).padding(.top, 4) }
        }.accessibilityHidden(true)
    }
    private var hours: some View {
        let step: Int = to - from > 14 ? 3 : to - from > 7 ? 2 : 1
        return ZStack(alignment: .topLeading) {
            ForEach(Array(stride(from: from, through: to, by: step)), id: \.self) { h in Words(ar(h % 12 == 0 ? 12 : h % 12), 13, .semibold, lines: 1).minimumScaleFactor(0.6).frame(width: 28, height: 20).offset(x: lead(h * 60) - 14) }
        }.frame(width: track, alignment: .topLeading)
    }
    private func nowLine(_ tall: CGFloat) -> some View {
        Canvas { c, z in
            var q = Path(); q.move(to: CGPoint(x: 1, y: 1)); q.addLine(to: CGPoint(x: 1, y: z.height))
            c.stroke(q, with: .color(LitTick), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 6]))
        }.frame(width: 2, height: tall).allowsHitTesting(false)
    }
    private func row(_ r: Row) -> some View {
        HStack(spacing: 0) {
            Words(r.id, 14, .semibold, lines: 1).minimumScaleFactor(0.7).frame(width: name - 6, alignment: .leading).padding(.trailing, 6)
            ZStack(alignment: .leading) {
                Dots_().frame(width: track - 16, height: 3).padding(.leading, 8)
                ForEach(r.l) { x in bead(x).offset(x: lead(m(x.at)) - ball / 2) }
            }.frame(width: track, height: 46, alignment: .leading)
        }.frame(height: 46)
    }
    private func bead(_ x: Meet) -> some View {
        let rim: CGFloat = ball > 20 ? 4 : 2, live: Bool = x.state == "live", done: Bool = x.state == "done", late: Bool = x.state == "late", fill: Color = live ? Green : done ? Wash : x.state == "next" || late ? Tint2 : Tint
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
