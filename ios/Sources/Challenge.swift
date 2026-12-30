import SwiftUI

// ───── «تحدّي الحفظ»: what is asked, made here from the passage alone. Nothing is scored, timed or sent ─────
/// A verse of the passage, whole: its words, those words without their marks, and its number's own sign.
struct Ayah {
    let ref: Ref, words: [Word], bare: [String], mark: Word?
    var code: Int { ref.code }
    /// With the sign of its number.
    var whole: [Word] { if let m = mark { return words + [m] }; return words }
    /// Read aloud, all of it or its first words.
    func said(_ n: Int = 99) -> String { words.prefix(n).map { $0.text }.joined(separator: " ") }
}
struct Quest: Identifiable {
    enum Way { case order, fill, next }
    let id: Int, way: Way, verse: Ayah
    /// «رتّب الآية»: so many words already stand in their places, and the rest are shuffled.
    var given = 0, tiles: [Int] = []
    /// «أكمل الآية»: the empty place.
    var gap = 0
    /// Three to choose from; `whole`: this one ends where its verse ends.
    var choices: [[Word]] = [], whole: [Bool] = [], right = 0
    /// What is heard by whoever asks for it.
    var heard: Span
}
/// The verses that are here from their first word to their number.
func versesOf(_ l: [Word]) -> [Ayah] {
    var out: [Ayah] = [], now: [Word] = []
    func close() {
        let said: [Word] = now.filter { !$0.end }
        if let a = said.first, let z = now.last, a.w == 1, z.end { out.append(Ayah(ref: Ref(a.s, a.a), words: said, bare: said.map { Quran.plain($0.text) }, mark: z)) }
        now = []
    }
    for w in l { if let last = now.last, last.code != w.code { close() }; now.append(w) }
    close(); return out
}
/// Verses that resemble one another never stand against each other.
func alike(_ a: Ayah, _ b: Ayah, _ twins: [Int: Set<Int>]) -> Bool {
    if a.code == b.code || a.bare == b.bare { return true }
    return twins[a.code]?.contains(b.code) == true || twins[b.code]?.contains(a.code) == true
}
/// Two words the eye may take for one: the same letters, one inside the other, or apart only by a long vowel.
func lookAlike(_ a: String, _ b: String) -> Bool {
    if a == b || a.contains(b) || b.contains(a) { return true }
    let x: String = a.filter { !"اوي".contains($0) }, y: String = b.filter { !"اوي".contains($0) }
    return x == y
}
func orderQuest<G: RandomNumberGenerator>(_ id: Int, _ v: Ayah, using g: inout G) -> Quest? {
    let n: Int = v.words.count
    if n < 4 || n > 16 { return nil }
    let given: Int = max(0, n - 8), rest: [Int] = Array(given..<n) // no more than eight in the hand at once
    var l: [Int] = rest.shuffled(using: &g), tries = 0
    while l == rest && tries < 9 { l.shuffle(using: &g); tries += 1 }
    var q = Quest(id: id, way: .order, verse: v, heard: Span(v.ref, v.ref))
    q.given = given; q.tiles = l
    return q
}
func fillQuest<G: RandomNumberGenerator>(_ id: Int, _ v: Ayah, _ all: [Ayah], _ twins: [Int: Set<Int>], using g: inout G) -> Quest? {
    let n: Int = v.words.count
    if n < 4 || n > 16 || twins[v.code]?.isEmpty == false { return nil } // its twin may hold another word in that very place
    var pairs = Set<String>() // words that stand side by side anywhere in the passage
    for x in all { for i in 1..<max(1, x.bare.count) { pairs.insert(x.bare[i - 1] + " " + x.bare[i]) } }
    var others: [(Word, String)] = [], own: [(Word, String)] = []
    for x in all { for i in x.words.indices where x.bare[i].count > 2 { if x.code == v.code { own.append((x.words[i], x.bare[i])) } else { others.append((x.words[i], x.bare[i])) } } }
    others.shuffle(using: &g); own.shuffle(using: &g)
    let gaps: [Int] = (1..<n).filter { v.bare[$0].count > 2 }.shuffled(using: &g)
    for i in gaps {
        let right: String = v.bare[i], before: String = v.bare[i - 1], after: String = i + 1 < n ? v.bare[i + 1] : ""
        var seen: [String] = [right], wrong: [Word] = []
        for near in [2, 99] { // of about the same length first
            for (w, b) in others + own where abs(b.count - right.count) <= near && wrong.count < 2 {
                if seen.contains(where: { lookAlike($0, b) }) || pairs.contains(before + " " + b) { continue }
                if !after.isEmpty && pairs.contains(b + " " + after) { continue }
                seen.append(b); wrong.append(w)
            }
        }
        if wrong.count < 2 { continue }
        var q = Quest(id: id, way: .fill, verse: v, heard: Span(v.ref, v.ref))
        q.gap = i; q.right = Int.random(in: 0..<3, using: &g)
        q.choices = wrong.map { [$0] }; q.choices.insert([v.words[i]], at: q.right); q.whole = [true, true, true]
        return q
    }
    return nil
}
/// Enough of a verse to know it: five words, or all of it when it is short.
private func opening(_ v: Ayah) -> (words: [Word], bare: [String], whole: Bool) {
    if v.words.count <= 6 { return (v.words, v.bare, true) }
    return (Array(v.words.prefix(5)), Array(v.bare.prefix(5)), false)
}
func nextQuest<G: RandomNumberGenerator>(_ id: Int, _ v: Ayah, _ all: [Ayah], _ twins: [Int: Set<Int>], using g: inout G) -> Quest? {
    guard (4...16).contains(v.words.count), let i = all.firstIndex(where: { $0.code == v.code }), i + 1 < all.count else { return nil }
    let then: Ayah = all[i + 1]
    if then.ref.s != v.ref.s || then.ref.a != v.ref.a + 1 || all.filter({ $0.bare == v.bare }).count > 1 { return nil } // said twice, it has two that follow it
    var after = Set<Int>() // what follows a verse that resembles this one
    for (j, u) in all.enumerated() where j != i && j + 1 < all.count && alike(u, v, twins) { after.insert(all[j + 1].code) }
    let right = opening(then)
    var seen: [String] = [right.bare.joined(separator: " ")], wrong: [Ayah] = []
    for u in all.shuffled(using: &g) where wrong.count < 2 && u.code != v.code && !after.contains(u.code) && !alike(u, then, twins) && !alike(u, v, twins) {
        let t: String = opening(u).bare.joined(separator: " ")
        if u.words.count < 2 || wrong.contains(where: { alike($0, u, twins) }) || seen.contains(where: { $0.hasPrefix(t) || t.hasPrefix($0) }) { continue }
        seen.append(t); wrong.append(u)
    }
    if wrong.count < 2 { return nil }
    var q = Quest(id: id, way: .next, verse: v, heard: Span(v.ref, then.ref))
    q.right = Int.random(in: 0..<3, using: &g)
    var l: [Ayah] = wrong; l.insert(then, at: q.right)
    q.choices = l.map { opening($0).words }; q.whole = l.map { opening($0).whole }
    return q
}
/// Five questions, the three ways in turn, each verse once as long as there are others. `only`: the verses that were hard.
func questsOf<G: RandomNumberGenerator>(_ all: [Ayah], _ n: Int, _ twins: [Int: Set<Int>], only: Set<Int> = [], using g: inout G) -> [Quest] {
    let fit: [Ayah] = all.filter { (4...16).contains($0.words.count) && (only.isEmpty || only.contains($0.code)) }.shuffled(using: &g)
    let ways: [Quest.Way] = [.order, .fill, .next]
    var out: [Quest] = [], used = Set<Int>(), asked = Set<String>(), turn = 0, idle = 0
    while out.count < n && idle < 3 {
        let way: Quest.Way = ways[turn % 3]; turn += 1
        var got: Quest?
        for again in [false, true] where got == nil {
            for v in fit where got == nil && used.contains(v.code) == again && !asked.contains("\(v.code) \(way)") {
                if fit.count > 1, let last = out.last, last.verse.code == v.code { continue }
                switch way {
                case .order: got = orderQuest(out.count, v, using: &g)
                case .fill: got = fillQuest(out.count, v, all, twins, using: &g)
                case .next: got = nextQuest(out.count, v, all, twins, using: &g)
                }
            }
        }
        if let q = got { out.append(q); used.insert(q.verse.code); asked.insert("\(q.verse.code) \(way)"); idle = 0 } else { idle += 1 }
    }
    return out
}

// ───── Lines of a verse, even and whole ─────
func linesOf(_ w: [CGFloat], _ gap: CGFloat, _ room: CGFloat) -> [[Int]] {
    var out: [[Int]] = [], now: [Int] = [], sum: CGFloat = 0
    for i in w.indices {
        let more: CGFloat = (now.isEmpty ? 0 : gap) + w[i]
        if !now.isEmpty && sum + more > room + 0.5 { out.append(now); now = [i]; sum = w[i] } else { now.append(i); sum += more }
    }
    if !now.isEmpty { out.append(now) }
    return out
}
/// The narrowest room that needs no line more: so no line is left with one word alone.
func evenRoom(_ w: [CGFloat], _ gap: CGFloat, _ room: CGFloat) -> CGFloat {
    let n: Int = linesOf(w, gap, room).count
    if n < 2 { return room }
    var low: CGFloat = w.max() ?? 0, high: CGFloat = room
    if low >= high { return room }
    for _ in 0..<14 { let mid: CGFloat = (low + high) / 2; if linesOf(w, gap, mid).count > n { low = mid } else { high = mid } }
    return high
}
/// What a word is given over its own width when the lines are parted, so that they stay where they are while the places fill.
private struct Spare: LayoutValueKey { static let defaultValue: CGFloat = 0 }
struct Even: Layout {
    var gap: CGFloat = 5, line: CGFloat = 0, center = true
    private func rows(_ subs: Subviews, _ room: CGFloat) -> (l: [[Int]], z: [CGSize]) {
        let z: [CGSize] = subs.map { $0.sizeThatFits(.unspecified) }
        var w: [CGFloat] = []
        for i in subs.indices { w.append(z[i].width + subs[i][Spare.self]) }
        return (linesOf(w, gap, room.isFinite ? evenRoom(w, gap, room) : room), z)
    }
    private func high(_ r: [Int], _ z: [CGSize]) -> CGFloat { r.map { z[$0].height }.max() ?? 0 }
    private func wide(_ r: [Int], _ z: [CGSize]) -> CGFloat { r.reduce(0) { $0 + z[$1].width } + gap * CGFloat(max(0, r.count - 1)) }
    func sizeThatFits(proposal p: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let room: CGFloat = p.width ?? .infinity, r = rows(subviews, room)
        var h: CGFloat = line * CGFloat(max(0, r.l.count - 1)), w: CGFloat = 0
        for x in r.l { h += high(x, r.z); w = max(w, wide(x, r.z)) }
        return CGSize(width: center && room.isFinite ? room : w, height: h)
    }
    /// Written from the leading edge: SwiftUI mirrors a layout itself.
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = rows(subviews, center ? b.width : max(b.width, proposal.width ?? 0))
        var y: CGFloat = b.minY
        for x in r.l {
            let h: CGFloat = high(x, r.z)
            var at: CGFloat = b.minX + (center ? max(0, (b.width - wide(x, r.z)) / 2) : 0)
            for i in x { subviews[i].place(at: CGPoint(x: at, y: y + (h - r.z[i].height) / 2), proposal: ProposedViewSize(r.z[i])); at += r.z[i].width + gap }
            y += h + line
        }
    }
}
/// How wide a word of the mushaf is, in its page's own font.
@MainActor private func wideOf(_ w: Word, _ size: CGFloat) -> CGFloat {
    guard let name = Quran.ready(Quran.fontKey(w.page)), let f = UIFont(name: name, size: size) else { return size * 2 }
    return ceil((w.g as NSString).size(withAttributes: [.font: f]).width)
}
/// As many whole words as there is room for in one line, and whether the verse goes on after them.
@MainActor func fitting(_ l: [Word], _ size: CGFloat, _ room: CGFloat) -> (words: [Word], more: Bool) {
    let w: [CGFloat] = l.map { wideOf($0, size) }
    var sum: CGFloat = CGFloat(max(0, l.count - 1)) * 5
    for x in w { sum += x }
    if sum <= room { return (l, false) }
    var out: [Word] = [], at: CGFloat = 7 + size * 1.05 // the three dots after them
    for (i, x) in l.enumerated() {
        let next: CGFloat = at + w[i] + (i > 0 ? 5 : 0)
        if x.end || (next > room && !out.isEmpty) { break }
        out.append(x); at = next
    }
    return (out, true)
}
/// One line of a verse. What goes on after it is said in the app's own letters, never in the mushaf's.
struct VerseLine: View {
    let l: [Word], more: Bool, size: CGFloat
    var body: some View {
        HStack(spacing: 5) {
            ForEach(Array(l.enumerated()), id: \.offset) { x in Glyph(x.element, size) }
            if more { Text("…").font(.custom(Plex.medium.rawValue, fixedSize: size * 0.86)).foregroundStyle(Purple).padding(.leading, 2).accessibilityHidden(true) }
        }.fixedSize().environment(\.layoutDirection, .rightToLeft)
    }
}
/// A verse whole, in even lines, its number never parted from the word before it.
struct VerseWhole: View {
    let l: [Word], size: CGFloat, gap: CGFloat, line: CGFloat, center: Bool
    init(_ l: [Word], _ size: CGFloat, gap: CGFloat = 5, line: CGFloat = 0, center: Bool = true) { self.l = l; self.size = size; self.gap = gap; self.line = line; self.center = center }
    private var knots: [[Word]] {
        var out: [[Word]] = []
        for w in l { if w.end && !out.isEmpty { out[out.count - 1].append(w) } else { out.append([w]) } }
        return out
    }
    var body: some View {
        Even(gap: gap, line: line, center: center) {
            ForEach(Array(knots.enumerated()), id: \.offset) { x in HStack(spacing: gap) { ForEach(Array(x.element.enumerated()), id: \.offset) { w in Glyph(w.element, size) } } }
        }.environment(\.layoutDirection, .rightToLeft)
    }
}

// ───── The screen ─────
struct ChallengeScreen: View {
    private enum Now { case wait, pick, short, bad, play, end }
    @State private var now = Now.wait
    @State private var own: Span?
    @State private var span: Span?
    @State private var all: [Ayah] = []
    @State private var twins: [Int: Set<Int>] = [:]
    @State private var quests: [Quest] = []
    @State private var at = 0
    @State private var hard: [Int] = []
    /// What was hard is being asked once more.
    @State private var second = false
    @State private var turn = 0
    @State private var picking = false
    private var s: Store { Store.shared }
    private var home: J? { s.kept(s.home) }
    var body: some View {
        ZStack {
            GameGround()
            switch now {
            case .wait: Wave(n: 13) { 0.5 }.frame(width: 120, height: 56).accessibilityLabel("لحظة…")
            case .bad: middle { Wait(ApiError(status: 0, code: "offline")) { turn += 1 } }
            case .pick, .short: PassagePick(short: now == .short, sources: sources, v: span ?? Span(78, 1, 78, 16), close: leave) { begin($0) }
            case .play: if quests.indices.contains(at) { GamePlay(q: quests[at], at: at, of: quests.count, close: leave) { h in next(h) }.id("\(turn)-\(at)-\(quests[at].verse.code)") }
            case .end: if let x = span { GameEnd(x: x, n: quests.count, second: second, hard: hardest, again: again, change: { picking = true }, close: leave) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).foregroundStyle(Purple)
        .onAppear { if let x = s.span { own = x; s.span = nil } }
        .task(id: turn) { await start() }
        .onDisappear { if Recite.shared.key.hasPrefix("game") { Recite.shared.stop() } }
        .sheet(isPresented: $picking) { PassageSheet_(sources: sources, v: span ?? Span(78, 1, 78, 16)) { x in begin(x) } }
    }
    @ViewBuilder private func middle<V: View>(@ViewBuilder _ v: () -> V) -> some View {
        VStack(spacing: 0) { HStack { GameClose(act: leave); Spacer() }.padding(.horizontal, 20).padding(.top, 4); Spacer(); v().padding(.horizontal, 24).frame(maxWidth: 560); Spacer() }
    }
    private func leave() { s.stepBack() }
    /// His portion, what he reviews with it, and what he last read to his sheikh.
    private var sources: [(String, Span)] {
        guard s.me?.student == true else { return [] }
        let l: [J] = (home?["halaqat"].list ?? []).filter { $0["kind"].s != "tafsir" }
        var out: [(String, Span)] = []
        func add(_ t: String, _ x: Span?) { if let x, !out.contains(where: { $0.1 == x }) { out.append((t, x)) } }
        for h in l { add("وِردك", h["portion"].span) }
        for h in l { add("مراجعتك", h["review"].span) }
        if let t = home?["last"], t["kind"].s != "tafsir" { add("آخر ما قرأت", t["span"].span) }
        return out
    }
    private func begin(_ x: Span) { own = x; turn += 1 }
    private func start() async {
        now = .wait; hard = []; at = 0; second = false
        let ways: [Span] = own.map { [$0] } ?? sources.map { $0.1 }
        if ways.isEmpty { now = .pick; return }
        if let own { span = own }
        var best: [Quest] = [], failed = false, any = false
        for x in ways {
            var words: [Word] = []
            do { words = try await Quran.words(x) } catch { failed = true }
            if Task.isCancelled { return }
            var like: [Int: Set<Int>] = [:]
            for t in Quran.twins(x) { like[t.at.code] = Set(t.like.map { $0.code }) }
            let v: [Ayah] = versesOf(words)
            var g = SystemRandomNumberGenerator()
            let q: [Quest] = questsOf(v, 5, like, using: &g)
            if q.count > best.count || !any { any = true; best = q; all = v; twins = like; span = x }
            if best.count >= 5 { break }
        }
        if best.isEmpty { now = failed ? .bad : .short; return }
        quests = best
        pose()
    }
    /// The pictures GitHub takes: a question of one kind, or the end.
    private func pose() {
        let look: String = Studio.look("MQ_GAME")
        if look == "end" { hard = Array(quests.prefix(2).map { $0.verse.code }); now = .end; return }
        let way: Quest.Way? = look == "fill" ? .fill : look == "next" ? .next : nil
        if let way, let i = quests.firstIndex(where: { $0.way == way }) { at = i }
        now = .play
    }
    private func next(_ was: Bool) {
        guard now == .play, quests.indices.contains(at) else { return }
        if Recite.shared.key.hasPrefix("game") { Recite.shared.stop() }
        let c: Int = quests[at].verse.code
        if was && !hard.contains(c) { hard.append(c) }
        withAnimation(.easeInOut(duration: 0.3)) { if at + 1 < quests.count { at += 1 } else { now = .end } }
    }
    private var hardest: [Ayah] { hard.compactMap { (c: Int) -> Ayah? in all.first { $0.code == c } } }
    private func again() {
        var g = SystemRandomNumberGenerator()
        let q: [Quest] = questsOf(all, min(5, hard.count), twins, only: Set(hard), using: &g)
        if q.isEmpty { leave(); return }
        quests = q; hard = []; second = true
        withAnimation(.easeInOut(duration: 0.3)) { at = 0; now = .play }
    }
}
/// The quiet ground of the questions: the sky's own violet, very pale.
private struct GameGround: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let l: [Gradient.Stop] = scheme == .dark
            ? [.init(color: rgbOf(0x1F1849), location: 0), .init(color: rgbOf(0x140F2E), location: 1)]
            : [.init(color: rgbOf(0xDCD3FA), location: 0), .init(color: rgbOf(0xEFEAFE), location: 0.34), .init(color: rgbOf(0xF8F6FE), location: 1)]
        LinearGradient(stops: l, startPoint: .top, endPoint: .bottom).ignoresSafeArea().accessibilityHidden(true)
    }
}
private struct GameClose: View {
    @Environment(\.colorScheme) private var scheme
    let act: () -> Void
    var body: some View {
        Button { buzz(); act() } label: { Icon("close", 21, weight: 2).frame(width: 44, height: 44).background(.white.opacity(scheme == .dark ? 0.12 : 0.7), in: Circle()).contentShape(Circle()) }.buttonStyle(Sunk(to: 0.92)).accessibilityLabel("أغلق")
    }
}
/// One quiet thing to do at the foot.
private struct FootLink: View {
    let t: String, icon: String, act: () -> Void
    var body: some View {
        Button { buzz(); act() } label: { HStack(spacing: 8) { if !icon.isEmpty { Icon(icon, 19, weight: 1.9) }; Words(t, 16, .semibold, lines: 1) }.padding(.horizontal, 18).frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(Sunk())
    }
}
/// The passage, when there is none to begin with, or when it gave nothing to ask about.
private struct PassagePick: View {
    let short: Bool, sources: [(String, Span)]
    @State var v: Span
    let close: () -> Void, pick: (Span) -> Void
    init(short: Bool, sources: [(String, Span)], v: Span, close: @escaping () -> Void, pick: @escaping (Span) -> Void) { self.short = short; self.sources = sources; _v = State(initialValue: v); self.close = close; self.pick = pick }
    private var about: String {
        if short { return g("هذا المقطع لا يتّسع للأسئلة. اختر أطول منه، أو آياتٍ أقصر", "هذا المقطع لا يتّسع للأسئلة. اختاري أطول منه، أو آياتٍ أقصر") }
        return g("رتّب الآية، وأكملها، واعرف ما يليها. خمسة أسئلةٍ بلا درجات", "رتّبي الآية، وأكمليها، واعرفي ما يليها. خمسة أسئلةٍ بلا درجات")
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack { GameClose(act: close); Spacer() }.padding(.top, 4)
                Words("تحدّي الحفظ", 30, .bold, center: true).padding(.top, 26).accessibilityAddTraits(.isHeader)
                Words(about, 16, .regular, center: true).padding(.top, 2)
                PassageChoice(sources: sources, v: $v, pick: pick).padding(20).background(SheetPaper, in: RoundedRectangle(cornerRadius: 34, style: .continuous)).padding(.top, 26)
                SeamBtn(g("ابدأ", "ابدئي"), "play") { pick(v) }.padding(.top, 26)
            }.padding(.horizontal, 20).padding(.bottom, 40).frame(maxWidth: 560).frame(maxWidth: .infinity)
        }.scrollBounceBehavior(.basedOnSize)
    }
}
private struct PassageChoice: View {
    let sources: [(String, Span)]
    @Binding var v: Span
    let pick: (Span) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(sources, id: \.1.id) { x in Line(x.0, spanText(x.1), "mushaf", act: { pick(x.1) }) }
            if !sources.isEmpty { Txt(g("أو مقطعٌ تختاره", "أو مقطعٌ تختارينه"), .small).padding(.top, 4) }
            SpanPick(v) { v = $0 }
        }
    }
}
private struct PassageSheet_: View {
    @Environment(\.dismiss) private var dismiss
    let sources: [(String, Span)]
    @State var v: Span
    let pick: (Span) -> Void
    init(sources: [(String, Span)], v: Span, pick: @escaping (Span) -> Void) { self.sources = sources; _v = State(initialValue: v); self.pick = pick }
    var body: some View {
        SheetBox("في أيّ مقطع؟", "خمسة أسئلةٍ من داخله", tall: sources.count > 1) { PassageChoice(sources: sources, v: $v) { x in pick(x); dismiss() }; Btn(g("ابدأ", "ابدئي"), .go, icon: "play") { pick(v); dismiss() } }
    }
}

// ───── One question ─────
private struct GamePlay: View {
    let q: Quest, at: Int, of: Int, close: () -> Void, done: (Bool) -> Void
    init(q: Quest, at: Int, of: Int, close: @escaping () -> Void, done: @escaping (Bool) -> Void) { self.q = q; self.at = at; self.of = of; self.close = close; self.done = done }
    private var title: String { switch q.way { case .order: return g("رتّب الآية", "رتّبي الآية"); case .fill: return g("أكمل الآية", "أكملي الآية"); case .next: return "ما التالية؟" } }
    private var sub: String { switch q.way { case .order: return g("المس كلماتها واحدةً بعد واحدة", "المسي كلماتها واحدةً بعد واحدة"); case .fill: return "أيُّ كلمةٍ مكانها هنا؟"; case .next: return "أيُّها يليها؟" } }
    var body: some View {
        VStack(spacing: 0) {
            top
            switch q.way {
            case .order: OrderGame(q: q, head: head, done: done)
            case .fill, .next: ChoiceGame(q: q, head: head, done: done)
            }
        }
    }
    private var top: some View {
        HStack(spacing: 0) {
            GameClose(act: close); Spacer(minLength: 8); GameTicks(at: at, of: of); Spacer(minLength: 8)
            Words(ar(at + 1) + " من " + ar(of), 15, .semibold, lines: 1).minimumScaleFactor(0.6).frame(width: 56, alignment: .trailing)
        }.padding(.horizontal, 20).frame(height: 44).padding(.top, 4).frame(maxWidth: 620)
    }
    private var head: AnyView {
        AnyView(VStack(spacing: 0) { Words(title, 30, .bold, center: true).accessibilityAddTraits(.isHeader); Words(sub, 16, .regular, center: true) }.padding(.top, 20))
    }
}
/// How many are behind him, in the voice's own ticks: five for each question.
private struct GameTicks: View {
    @Environment(\.colorScheme) private var scheme
    let at: Int, of: Int
    var body: some View {
        let rest: Color = scheme == .dark ? Tint2 : Tones.lilac
        Canvas { c, z in
            let n: Int = of * 6, pen = StrokeStyle(lineWidth: 2.6, lineCap: .round)
            for i in 0..<n where i % 6 != 5 {
                let k: Int = i / 6, x: CGFloat = z.width - (CGFloat(i) + 0.5) * z.width / CGFloat(n), half: CGFloat = k == at ? 7 : 4
                var p = Path()
                p.move(to: CGPoint(x: x, y: z.height / 2 - half)); p.addLine(to: CGPoint(x: x, y: z.height / 2 + half))
                c.stroke(p, with: .color(k < at ? Leafy : k == at ? Purple : rest), style: pen)
            }
        }.frame(width: 40 * CGFloat(of), height: 24).environment(\.layoutDirection, .leftToRight).accessibilityHidden(true)
    }
}
/// Not this one: a small shake, with no colour and no word.
private struct Shake: GeometryEffect {
    var x: CGFloat
    var animatableData: CGFloat { get { x } set { x = newValue } }
    func effectValue(size: CGSize) -> ProjectionTransform { ProjectionTransform(CGAffineTransform(translationX: 5 * sin(x * CGFloat.pi * 6), y: 0)) }
}
private struct Wronged: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var calm
    let n: Int, r: CGFloat
    @State private var flash = false
    func body(content: Content) -> some View {
        content.modifier(Shake(x: calm ? 0 : CGFloat(n))).animation(.linear(duration: 0.28), value: n)
            .overlay { if flash { RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(Purple, lineWidth: 2) } }
            .onChange(of: n) { if calm { flash = true; Task { @MainActor in try? await Task.sleep(for: .milliseconds(320)); flash = false } } }
    }
}
@MainActor private func softly() { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
/// The white page the verse stands on.
private struct VersePanel<C: View>: View {
    let content: C
    init(@ViewBuilder content: () -> C) { self.content = content() }
    var body: some View {
        content.padding(.vertical, 30).padding(.horizontal, 20).frame(maxWidth: .infinity, minHeight: 216)
            .background { RoundedRectangle(cornerRadius: 34, style: .continuous).fill(SheetPaper).shadow(color: Below.opacity(0.13), radius: 20, y: 18) }
    }
}
/// The questions scroll when they are longer than the phone; their one quiet link stays at its foot.
private struct GameBody<C: View>: View {
    let head: AnyView, link: String, icon: String, on: Bool, aid: () -> Void, content: C
    init(head: AnyView, link: String, icon: String, on: Bool, aid: @escaping () -> Void, @ViewBuilder content: () -> C) { self.head = head; self.link = link; self.icon = icon; self.on = on; self.aid = aid; self.content = content() }
    var body: some View {
        ScrollView { VStack(spacing: 0) { head; content.padding(.top, 26) }.padding(.horizontal, 24).padding(.bottom, 24).frame(maxWidth: 560).frame(maxWidth: .infinity) }
            .scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) { FootLink(t: link, icon: icon, act: aid).opacity(on ? 1 : 0).disabled(!on).frame(maxWidth: .infinity).padding(.top, 6).padding(.bottom, 10) }
    }
}
private struct OrderGame: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    @Namespace private var way
    let q: Quest, head: AnyView, done: (Bool) -> Void
    /// Which tile stands in each place that is filled.
    @State private var laid: [Int]
    @State private var slips = 0
    @State private var wrong = 0
    @State private var helped = false
    @State private var shaken: [Int: Int] = [:]
    init(q: Quest, head: AnyView, done: @escaping (Bool) -> Void) { self.q = q; self.head = head; self.done = done; _laid = State(initialValue: Array(0..<q.given)) }
    private var l: [Word] { q.verse.words }
    private var over: Bool { laid.count >= l.count }
    /// The same word twice in a verse: either of the two is right.
    private func fits(_ i: Int) -> Bool { !over && l[i].text == l[laid.count].text }
    private var next: Int? { q.tiles.first { !laid.contains($0) && fits($0) } }
    var body: some View {
        GameBody(head: head, link: g("أرني الكلمة التالية", "أريني الكلمة التالية"), icon: "eye", on: !over, aid: aid) {
            VStack(spacing: 34) { panel; hand }
        }
    }
    private var panel: some View {
        VersePanel { Even(gap: 9, line: 12) { ForEach(l.indices, id: \.self) { i in seat(i) } }.environment(\.layoutDirection, .rightToLeft) }
            .accessibilityElement(children: .ignore).accessibilityLabel(soFar)
    }
    private var soFar: String { laid.isEmpty ? "الآية خالية" : q.verse.said(laid.count) }
    private func seat(_ i: Int) -> some View {
        let full: Bool = i < laid.count, now: Bool = i == laid.count, shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return ZStack {
            Glyph(l[i], 33).opacity(0)
            if full { Glyph(l[i], 33).matchedGeometryEffect(id: laid[i], in: way) }
        }
        .padding(.horizontal, full ? 0 : 7).frame(height: 62)
        .background { if !full { shape.fill(now ? SheetPaper : Tint).overlay { if now { shape.strokeBorder(Tones.violet, lineWidth: 2) } } } }
        .layoutValue(key: Spare.self, value: full ? 14 : 0)
    }
    private var hand: some View { Flow(gap: 12, line: 14, center: true) { ForEach(q.tiles, id: \.self) { i in tile(i) } } }
    private func tile(_ i: Int) -> some View {
        let gone: Bool = laid.contains(i), up: Bool = slips >= 2 && next == i, shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button { touch(i) } label: {
            ZStack { Glyph(l[i], 30).opacity(0); if !gone { Glyph(l[i], 30).matchedGeometryEffect(id: i, in: way) } }
                .padding(.horizontal, 17).frame(minWidth: 78).frame(height: 70)
                .background { if !gone { shape.fill(SheetPaper).shadow(color: Below.opacity(0.15), radius: 11, y: 10) } }.contentShape(shape)
        }
        .buttonStyle(Sunk()).modifier(Wronged(n: shaken[i] ?? 0, r: 22)).offset(y: up ? -4 : 0).animation(.spring(response: 0.3, dampingFraction: 0.6), value: up)
        .disabled(gone).accessibilityHidden(gone).accessibilityLabel(l[i].text)
    }
    private func touch(_ i: Int) {
        if over || laid.contains(i) { return }
        if fits(i) { buzz(); put(i); return }
        softly(); slips += 1; wrong += 1; shaken[i, default: 0] += 1
        UIAccessibility.post(notification: .announcement, argument: "ليست التالية")
    }
    private func put(_ i: Int) {
        let step: Animation? = calm ? nil : Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.28)
        withAnimation(step) { laid.append(i); slips = 0 }
        if over { Task { @MainActor in try? await Task.sleep(for: .milliseconds(900)); done(helped || wrong >= 2) } }
    }
    private func aid() { if let i = next { helped = true; put(i) } }
}
/// «أكمل الآية» and «ما التالية؟»: three to choose from.
private struct ChoiceGame: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    @Namespace private var way
    let q: Quest, head: AnyView, done: (Bool) -> Void
    @State private var bad: Set<Int> = []
    @State private var solved = false
    @State private var helped = false
    @State private var width: CGFloat = 0
    private var fill: Bool { q.way == .fill }
    private var on: Bool { Recite.shared.key == "game" && Recite.shared.playing }
    var body: some View {
        GameBody(head: head, link: on ? g("أوقف", "أوقفي") : g("اسمع الآية", "اسمعي الآية"), icon: on ? "pause" : "sound", on: !solved, aid: aid) {
            VStack(spacing: 30) { panel; choices }.background { GeometryReader { b in Color.clear.onChange(of: b.size.width, initial: true) { _, v in width = v } } }
        }
    }
    @ViewBuilder private var panel: some View {
        let v: Ayah = q.verse
        if fill {
            VersePanel { Even(gap: 9, line: 12) { ForEach(v.words.indices, id: \.self) { i in place(v.words[i], i == q.gap) } }.environment(\.layoutDirection, .rightToLeft) }
                .accessibilityElement(children: .ignore).accessibilityLabel(missing)
        } else {
            let long: Bool = v.words.count > 12
            VersePanel { VerseWhole(v.whole, long ? 26 : 33, gap: long ? 7 : 9, line: 4) }.accessibilityElement(children: .ignore).accessibilityLabel(v.said())
        }
    }
    /// The verse as it is heard, its empty place named.
    private var missing: String {
        var out: [String] = q.verse.words.map { $0.text }
        if !solved && out.indices.contains(q.gap) { out[q.gap] = "كلمةٌ ناقصة" }
        return out.joined(separator: " ")
    }
    @ViewBuilder private func place(_ w: Word, _ gap: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        if gap {
            ZStack { Glyph(w, 33).opacity(0); if solved { Glyph(w, 33).matchedGeometryEffect(id: "word", in: way) } }
                .padding(.horizontal, solved ? 0 : 7).frame(height: 62)
                .background { if !solved { shape.fill(SheetPaper).overlay { shape.strokeBorder(Tones.violet, lineWidth: 2) } } }.layoutValue(key: Spare.self, value: solved ? 14 : 0)
        } else { Glyph(w, 33).frame(height: 62) }
    }
    private var choices: some View { VStack(spacing: 14) { ForEach(q.choices.indices, id: \.self) { i in choice(i) } } }
    private func choice(_ i: Int) -> some View {
        let right: Bool = solved && i == q.right, out: Bool = bad.contains(i), shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return Button { touch(i) } label: {
            ZStack {
                if fill { if !right { Glyph(q.choices[i][0], 32).matchedGeometryEffect(id: i == q.right ? "word" : "no\(i)", in: way) } }
                else { VerseLine(l: q.choices[i], more: !q.whole[i], size: size(i)) }
            }
            .frame(maxWidth: .infinity).frame(height: 72)
            .background { shape.fill(SheetPaper).shadow(color: Below.opacity(0.14), radius: 11, y: 10) }
            .overlay { if right { shape.strokeBorder(Leafy, lineWidth: 2) } }
            .overlay(alignment: .topLeading) { if right { Icon("check", 14, .white, weight: 3).frame(width: 25, height: 25).background(Leafy, in: Circle()).offset(x: 14, y: -9).transition(.scale.combined(with: .opacity)) } }
            .contentShape(shape)
        }
        .buttonStyle(Sunk(to: 0.98)).modifier(Wronged(n: out ? 1 : 0, r: 24)).opacity(out ? 0.45 : 1).animation(.easeOut(duration: 0.3), value: out).disabled(out || solved)
        .accessibilityLabel(q.choices[i].map { $0.text }.joined(separator: " "))
    }
    /// A beginning is never cut: when the phone is narrow it is written a little smaller.
    private func size(_ i: Int) -> CGFloat {
        if width < 60 { return 24 }
        var z: CGFloat = 24
        while z > 15 {
            var sum: CGFloat = CGFloat(q.choices[i].count - 1) * 5 + (q.whole[i] ? 0 : 7 + z * 1.05)
            for w in q.choices[i] { sum += wideOf(w, z) }
            if sum <= width - 28 { return z }
            z -= 1
        }
        return z
    }
    private func touch(_ i: Int) {
        if solved || bad.contains(i) { return }
        if i != q.right { softly(); bad.insert(i); UIAccessibility.post(notification: .announcement, argument: "ليست هي"); return }
        buzz()
        let step: Animation? = calm ? nil : Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.28)
        withAnimation(step) { solved = true }
        UIAccessibility.post(notification: .announcement, argument: "أحسنت")
        Task { @MainActor in try? await Task.sleep(for: .milliseconds(900)); done(helped || bad.count >= 2) }
    }
    private func aid() { helped = true; Recite.shared.play(q.heard, "game") }
}

// ───── The end: calm, and only what was hard once more ─────
private struct GameEnd: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var type
    @State private var slide = Slide()
    let x: Span, n: Int, second: Bool, hard: [Ayah], again: () -> Void, change: () -> Void, close: () -> Void
    private var line: String {
        if second { return g("أعدتَ الصعب", "أعدتِ الصعب") }
        let many: [Int: String] = [1: "سؤالًا", 2: "سؤالين", 3: "ثلاثة", 4: "أربعة", 5: "خمسة"]
        return g("أتممتَ ", "أتممتِ ") + (many[n] ?? ar(n))
    }
    private var from: String {
        if x.from.s != x.to.s { return "من " + spanText(x) }
        let one: String = "الآية " + ar(x.from.a), many: String = ar(x.from.a) + "\u{2060}–\u{2060}" + ar(x.to.a)
        return "من سورة " + SURAHS[x.from.s - 1] + "، " + (x.from.a == x.to.a ? one : many)
    }
    private func plan(_ z: CGSize, _ safe: EdgeInsets) -> SkyPlan {
        var say = SkySay(); say.line = line; say.sub = from; say.many = true
        var p = SkyPlan.of(z, safe, type.isAccessibilitySize ? .xxxLarge : type, say)
        p.scene = true; p.top = p.T + (p.small ? 24 : 38); p.sy = p.top + p.titleHigh + p.subHigh + 10
        let most: CGFloat = p.wide ? 440 : min(p.W - 46, 344), room: CGFloat = 0.557 * p.H - p.sy - 75
        p.sw = min(most, max(230, room / 0.66)); p.S = p.sy + 726 * p.k + 75
        return p
    }
    var body: some View {
        GeometryReader { b in
            let p: SkyPlan = plan(b.size, b.safeAreaInsets), hour: SkyHour = SkyHour.now(scheme == .dark)
            ZStack(alignment: .top) {
                SkyBack(p: p, hour: hour, slide: slide)
                ScrollView { VStack(spacing: 0) { sky(p, hour).frame(width: p.W, height: p.S, alignment: .top); page(p) } }.scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden).ignoresSafeArea(.container, edges: .vertical)
            }.frame(width: p.W, height: p.H, alignment: .top).ignoresSafeArea()
        }
        .onAppear { Sight.shared.elsewhere = true }.onDisappear { Sight.shared.elsewhere = false }
    }
    private func sky(_ p: SkyPlan, _ hour: SkyHour) -> some View {
        let c: CGFloat = p.sy + 418 * p.k, r: CGFloat = 334 * p.k, book: CGFloat = 236 * p.sw / 344
        return ZStack(alignment: .top) {
            Halos(p: p, hour: hour)
            Circle().fill(LinearGradient(stops: hour.disc, startPoint: .top, endPoint: .bottom)).frame(width: r * 2, height: r * 2).padding(.top, c - r)
            WholeArc(night: hour == .night).frame(width: p.sw).padding(.top, p.sy)
            Art("n-mushaf", bare: true).frame(width: book, height: book).padding(.top, c - book / 2 - 4)
            VStack(spacing: 0) {
                Text(line).font(.custom(Plex.bold.rawValue, fixedSize: p.title)).lineLimit(1).minimumScaleFactor(0.6).frame(height: p.titleHigh).accessibilityAddTraits(.isHeader)
                Button { buzz(); change() } label: {
                    HStack(spacing: 6) { Text(from).font(.custom(Plex.medium.rawValue, fixedSize: p.sub)).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.7); Icon("down", 16, .white, weight: 2.2) }.frame(minHeight: p.subHigh).padding(.bottom, 14).contentShape(Rectangle())
                }.buttonStyle(Sunk()).accessibilityHint("تختار مقطعًا آخر")
            }.foregroundStyle(.white).frame(maxWidth: p.W - 40).padding(.top, p.top)
        }
    }
    private func page(_ p: SkyPlan) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if hard.isEmpty { Words("كلّها من حفظك", 28, .bold).padding(.top, 6); Words(g("ثبّته الله في صدرك", "ثبّته الله في صدركِ"), 16, .regular).padding(.top, 2) }
            else { asks; ForEach(Array(hard.enumerated()), id: \.offset) { i, v in if i > 0 { Sep() }; row(v, p) } }
        }
        .padding(.top, 54).padding(.bottom, 24).frame(width: p.col, alignment: .leading)
        .frame(width: p.W).frame(minHeight: max(0, p.H - p.S), alignment: .top)
        .overlay(alignment: .bottom) { if !hard.isEmpty { FootLink(t: "يكفي اليوم", icon: "", act: close).padding(.bottom, 44) } }
        .background { SheetBack(d: p.D) }
        .overlay(alignment: .top) { button.alignmentGuide(.top) { (d: ViewDimensions) -> CGFloat in d[VerticalAlignment.center] } }
    }
    private var button: some View { hard.isEmpty ? SeamBtn("تمّ", "check", act: close) : SeamBtn(g("أعد الصعب", "أعيدي الصعب"), "refresh", act: again) }
    private var asks: some View {
        VStack(alignment: .leading, spacing: 0) {
            Words(hard.count == 2 ? g("تعيدهما مرّةً؟", "تعيدينهما مرّةً؟") : g("تعيدها مرّةً؟", "تعيدينها مرّةً؟"), 15, .semibold)
            Words(count(hard.count, "آيةٌ صعبت ", "آيتان صعبتا ", "آياتٍ صعبت ", "آيةً صعبت ") + g("عليك", "عليكِ"), 28, .bold)
        }.padding(.bottom, 10)
    }
    private func row(_ v: Ayah, _ p: SkyPlan) -> some View {
        let f = fitting(v.whole, 24, p.col - 60)
        return HStack(spacing: 14) {
            Words(ar(v.ref.a), 16, .bold, lines: 1).minimumScaleFactor(0.6).frame(width: 42, height: 42).background(Tint, in: Circle())
            VerseLine(l: f.words, more: f.more, size: 24); Spacer(minLength: 0)
        }.frame(minHeight: 66).accessibilityElement(children: .ignore).accessibilityLabel("الآية " + ar(v.ref.a) + "، " + v.said(6))
    }
}
