import SwiftUI

// ───── A word of the Quran, found on the phone itself, with no network (shared/words.txt, scripts/words.py) ─────
/// `from`...`to`: the words of the verse that were asked for, counted from one. `exact`: written the very same way; `near`: only like it.
struct Found: Identifiable { let ref: Ref, from: Int, to: Int, exact: Bool, near: Bool; var id: String { "\(ref.code)-\(from)" } }
enum Seeker {
    private static let book: [[[Substring]]] = {
        guard let u = Bundle.main.url(forResource: "words", withExtension: "txt"), let t = try? String(contentsOf: u, encoding: .utf8) else { return [] }
        return t.split(separator: "\n").map { line in line.split(separator: " ").map { $0.split(separator: "|") } }
    }()
    /// How many words a verse has.
    static func size(_ r: Ref) -> Int { let i: Int = r.index; return book.indices.contains(i) ? book[i].count : 0 }
    /// What is typed, folded as the words of the file were.
    static func fold(_ s: String) -> String {
        var b = ""
        for u in s.unicodeScalars {
            switch u.value {
            case 0x671, 0x623, 0x625, 0x622, 0x627: b.append("ا")
            case 0x649, 0x626: b.append("ي")
            case 0x624: b.append("و")
            case 0x629: b.append("ه")
            case 0x621, 0x640, 0x64B...0x65F, 0x670, 0x6D6...0x6ED: break
            case 0x628...0x64A: b.unicodeScalars.append(u)
            default: if let l = b.last, l != " " { b.append(" ") }
            }
        }
        return b.trimmingCharacters(in: .whitespaces)
    }
    private static func bone(_ s: String) -> String { s.filter { !"اوي".contains($0) } }
    /// As the mushaf prints it: «يا» and «ها» joined to what follows, one lam in «الّيل» and «الّذان».
    private static func printed(_ s: String) -> String {
        var t = fold(s).replacingOccurrences(of: "(^| )(يا|ها) (?=\\S)", with: "$1$2", options: .regularExpression)
        for (a, b) in [("الليل", "اليل"), ("اللذ", "الذ"), ("اللاتي", "الاتي"), ("اللايي", "الاي"), ("داوود", "داود")] { t = t.replacingOccurrences(of: a, with: b) }
        return t
    }
    /// Four words that the page prints as one stand as two in the file: what follows them is counted one less.
    private static let joined: [Int: Int] = [2181: 3, 8006: 4, 13037: 8, 37130: 3]
    /// `alts`: the word as typed, and without the seat of a hamza that the mushaf leaves out («شيئا»).
    private struct Asked { let x: String, alts: [String], bone: String, first: Bool, last: Bool }
    /// 2 the very word, 1 a part of it at the edge of what was asked, 0 the same letters spelled otherwise, -1 not it.
    private static func rank(_ w: [Substring], _ q: Asked) -> Int {
        for f in w { for z in q.alts where f == z { return 2 } }
        for f in w { for z in q.alts where z == q.x || z.count > 3 {
            if q.first && q.last { if z.count > 2 && f.contains(z) { return 1 } }
            else if q.first { if z.count > 1 && f.hasSuffix(z) { return 1 } }
            else if q.last { if f.hasPrefix(z) { return 1 } }
        } }
        if q.bone.count > 2 { for f in w where bone(String(f)) == q.bone { return 0 } }
        return -1
    }
    static func search(_ text: String, most: Int = 300) -> [Found] {
        let parts: [String] = printed(text).split(separator: " ").map(String.init), n = parts.count
        if n == 0 || parts.joined().count < 2 { return [] }
        let bare: String = text.replacingOccurrences(of: "(?<=[\\u0621-\\u065F])[أئؤ]", with: "", options: .regularExpression)
        var other: [String] = printed(bare).split(separator: " ").map(String.init); if other.count != n { other = parts }
        var q: [Asked] = [] // one step at a time: as one expression the compiler gives up on it
        for i in 0..<n {
            let mine: String = parts[i], bared: String = other[i]
            let alts: [String] = mine == bared ? [mine] : [mine, bared]
            q.append(Asked(x: mine, alts: alts, bone: bone(mine), first: i == 0, last: i == n - 1))
        }
        var out: [Found] = [], near: [Found] = []
        for (v, w) in book.enumerated() where w.count >= n {
            for at in 0...(w.count - n) {
                var s = 2
                for i in 0..<n { s = min(s, rank(w[at + i], q[i])); if s < 0 { break } }
                if s < 0 { continue }
                let r = refAt(v), two = joined[r.code] ?? 999, a = at + 1, b = at + n
                let f = Found(ref: r, from: a > two ? a - 1 : a, to: b > two ? b - 1 : b, exact: s == 2, near: s == 0)
                if s > 0 { out.append(f) } else { near.append(f) }
            }
            if out.count >= most * 4 { break }
        }
        let l: [Found] = out.isEmpty ? near : out.filter { $0.exact } + out.filter { !$0.exact }
        return Array(l.prefix(most))
    }
    struct Place: Identifiable { let id: String, page: Int; var ref: Ref? }
    /// A place written instead of a word: «الكهف», «البقرة ٢٥٥», «٢:٢٥٥», «صفحة ٣٠٠», «جزء ٥».
    static func place(_ text: String) -> [Place] {
        var nums: [Int] = [], now = "", rest = ""
        for c in text + " " { if let d = c.wholeNumberValue, d < 10 { now += "\(d)" } else { if let n = Int(now) { nums.append(n) }; now = ""; rest.append(c) } }
        var w = fold(rest), out: [Place] = []; if w.hasPrefix("سوره ") { w = String(w.dropFirst(5)) }
        for x in [" الايه", " ايه"] where w.hasSuffix(x) { w = String(w.dropLast(x.count)) }
        func aya(_ s: Int, _ a: Int) { if (1...114).contains(s), a >= 1, a <= AYAT[s - 1] { out.append(Place(id: SURAHS[s - 1] + "، الآية " + ar(a), page: pageOf(Ref(s, a)), ref: Ref(s, a))) } }
        func page(_ n: Int?) { if let n, (1...604).contains(n) { out.append(Place(id: "صفحة " + ar(n), page: n)) } }
        func juz(_ n: Int?) { if let n, (1...30).contains(n) { out.append(Place(id: "الجزء " + ar(n), page: JUZ_PAGE[n - 1])) } }
        if w.isEmpty { if nums.count == 2 { aya(nums[0], nums[1]) } else if nums.count == 1 { page(nums[0]); juz(nums[0]) } }
        else if w == "صفحه" { page(nums.first) } else if w == "جز" || w == "الجز" { juz(nums.first) }
        else {
            for (i, s) in SURAHS.enumerated() {
                let f = fold(s), begun: Bool = nums.isEmpty && w.count > 2 && f.hasPrefix(w)
                if f == w || (w.count > 1 && f == "ال" + w) || begun { if let a = nums.first { aya(i + 1, a) } else { out.append(Place(id: "سورة " + s, page: SURAH_PAGE[i])) } }
            }
        }
        return Array(out.prefix(4))
    }
}
struct FindScreen: View {
    @State private var t = ""
    @State private var most = 12
    @State private var l: [Found]?
    @State private var old: [String] = (UserDefaults.standard.string(forKey: "found") ?? "").split(separator: "\n").map(String.init)
    private var s: Store { Store.shared }
    private var clean: String { t.trimmingCharacters(in: .whitespacesAndNewlines) }
    var body: some View {
        Page(sky: Low().sit(52, stays: true) { SeatFind(Binding<String>(get: { t }, set: { t = String($0.prefix(90)) }), "كلمةٌ من آية، أو سورةٌ، أو صفحة") }) {
            if clean.isEmpty { before } else { places(Seeker.place(t)); found }
        }
        .onAppear { if !s.text.isEmpty { t = s.text; s.text = "" } }
        .task(id: t) {
            most = 12; if clean.isEmpty { l = nil; return }
            try? await Task.sleep(for: .milliseconds(220)); if Task.isCancelled { return }
            let x = t; let r = await Task.detached(priority: .userInitiated) { Seeker.search(x) }.value
            if !Task.isCancelled { l = r }
        }
    }
    @ViewBuilder private var before: some View {
        if !old.isEmpty { VStack(alignment: .leading, spacing: 10) { Heading(g("بحثت عنه من قبل", "بحثتِ عنه من قبل")); Wrap { ForEach(old, id: \.self) { x in Chip(x) { t = x } } } } }
        VStack(alignment: .leading, spacing: 4) {
            Heading("كيف أبحث؟"); Words("ولو نسيت أوّل الآية، ويعمل بلا إنترنت", 14, .regular)
            way("فبأي آلاء ربكما", "جزءٌ من آية، بلا تشكيل"); Sep(); way("الكهف ١٠", "سورةٌ ورقم آية"); Sep(); way("صفحة ٣٠٠", "أو جزءٌ برقمه")
        }
    }
    private func way(_ x: String, _ about: String) -> some View { Line(x, about, act: { t = x }) { EmptyView() } }
    @ViewBuilder private func places(_ p: [Seeker.Place]) -> some View {
        if !p.isEmpty { Ruled(p) { x in Line(x.id, "صفحة " + ar(x.page), "mushaf", true, act: { open(x.page, x.ref.map { Ref3($0.s, $0.a, 1) }) }) } }
    }
    @ViewBuilder private var found: some View {
        if let l {
            if l.isEmpty { if Seeker.place(t).isEmpty { VStack(spacing: 6) { Blank("search"); Words("لم نجدها", 19, .bold, center: true); Words(g("جرّب كلمةً واحدة من الآية، أو اكتبها كما تنطقها", "جرّبي كلمةً واحدة من الآية، أو اكتبيها كما تنطقينها"), 15, .regular, center: true) }.frame(maxWidth: .infinity) } }
            else {
                let u: [Found] = verses(l), many: String = "في " + count(u.count, "آيةٍ واحدة", "آيتين", "آيات", "آيةً") + (l.count >= 300 ? " أو أكثر" : "")
                VStack(alignment: .leading, spacing: 4) {
                    Heading(l[0].near ? "أقرب ما وجدنا" : many)
                    Ruled(Array(u.prefix(most))) { f in FoundRow(f: f, same: l.filter { $0.ref == f.ref }) { open(pageOf(f.ref), Ref3(f.ref.s, f.ref.a, f.from)) } }
                    if u.count > most { InkLink("المزيد", "down") { most += 20 } }
                }
            }
        } else if Seeker.place(t).isEmpty { Wait() }
    }
    private func verses(_ l: [Found]) -> [Found] { var seen = Set<Int>(); return l.filter { seen.insert($0.ref.code).inserted } }
    private func open(_ page: Int, _ spot: Ref3?) {
        let x = clean; old = Array(([x] + old.filter { $0 != x }).prefix(8)); UserDefaults.standard.set(old.joined(separator: "\n"), forKey: "found")
        s.spot = spot; s.page = page; s.go("/app/mushaf")
    }
}
private struct FoundRow: View {
    let f: Found, same: [Found], act: () -> Void
    @State private var w: [Word] = []
    @State private var failed = false
    /// A long verse is shown from a little before the word itself.
    private var part: [Word] { let from: Int = w.count <= 26 ? 0 : max(0, f.from - 9); return Array(w.dropFirst(from).prefix(26)) }
    private var asked: Set<Int> { var s = Set<Int>(); for x in same { s.formUnion(x.from...max(x.from, x.to)) }; return s }
    var body: some View {
        Button { buzz(); act() } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 9) { Words(SURAHS[f.ref.s - 1] + " " + ar(f.ref.a), 16.5, .semibold).frame(maxWidth: .infinity, alignment: .leading); Words("صفحة " + ar(pageOf(f.ref)), 13.5, .semibold, lines: 1).fixedSize() }
                if failed { Words("تظهر كلماتها حين يتّصل هاتفك", 14, .regular) } else if w.isEmpty { Color.clear.frame(height: 46) } else { Glyphs(part, 25, asked: asked) }
            }.padding(.vertical, 12).contentShape(Rectangle())
        }.buttonStyle(Sunk(to: 0.98)).task { w = (try? await Quran.words(Span(f.ref, f.ref))) ?? []; failed = w.isEmpty && !Task.isCancelled }
    }
}

// ───── Marks he puts in the mushaf himself. They stay on the phone ─────
struct Flag: Codable, Identifiable, Hashable { let s, a, w: Int; let name: String; let at: Int; var id: Int { s * 1000 + a }; var ref: Ref { Ref(s, a) } }
@MainActor @Observable final class Flags {
    static let shared = Flags()
    private(set) var list: [Flag] = (UserDefaults.standard.data(forKey: "flags").flatMap { try? JSONDecoder().decode([Flag].self, from: $0) }) ?? []
    private func save(_ l: [Flag]) { list = l; UserDefaults.standard.set(try? JSONEncoder().encode(l), forKey: "flags") }
    func put(_ s: Int, _ a: Int, _ w: Int, _ name: String) { let f = Flag(s: s, a: a, w: w, name: name.trimmingCharacters(in: .whitespaces), at: nowMs()); save(Array(([f] + list.filter { $0.id != f.id }).prefix(60))) }
    func drop(_ f: Flag) { save(list.filter { $0.id != f.id }) }
    func at(_ s: Int, _ a: Int) -> Flag? { list.first { $0.s == s && $0.a == a } }
    func clear() { save([]) }
}
struct FlagRow: View {
    let w: Word
    @State private var name = ""
    @State private var naming = false
    var body: some View {
        if naming {
            Wrap { ForEach(["وقفت هنا", "أراجعها", "أتدبّرها", "أحفظها"], id: \.self) { x in Chip(x, name == x) { name = x } } }
            Field("أو اسمٌ لها (إن شئت)", $name, max: 40)
            Btn("ضعها", .go, icon: "bookmark", small: true) { Flags.shared.put(w.s, w.a, w.w, name); naming = false; Store.shared.tell("وُضعت العلامة. تجدها في «إلى أين؟».") }
        } else if let had = Flags.shared.at(w.s, w.a) { Chip("ارفع العلامة", true, icon: "bookmark") { Flags.shared.drop(had) } }
        else { Chip("ضع علامةً هنا", icon: "bookmark") { naming = true } }
    }
}
struct FlagList: View {
    let go: (Flag) -> Void
    private func about(_ f: Flag) -> String { SURAHS[f.s - 1] + " " + ar(f.a) + "، صفحة " + ar(pageOf(f.ref)) + "، " + day(f.at) }
    var body: some View {
        if Flags.shared.list.isEmpty { Nothing("bookmark", "لا علامات بعد", "المس كلمةً في المصحف، ثم «ضع علامةً هنا».") }
        else { ForEach(Flags.shared.list) { f in Line(f.name.isEmpty ? "علامة" : f.name, about(f), "bookmark", true, act: { go(f) }) { Round("close", "ارفعها", fill: Tint, size: 38) { Flags.shared.drop(f) } } } }
    }
}

// ───── The mushaf as thirty parts: how much of each was heard, and its pages one touch further ─────
struct MapGrid: View {
    let turns: [J], wird: Span?, open: (Int) -> Void
    private let read: [Int: Int]
    @State private var juz: Int
    init(_ turns: [J], _ wird: Span?, open: @escaping (Int) -> Void) {
        self.turns = turns; self.wird = wird; self.open = open
        var m: [Int: Int] = [:]
        for t in turns.reversed() { if let s = t["span"].span { for p in s.pages { m[p] = t["rating"].i > 0 ? t["rating"].i : m[p] ?? 3 } } }
        read = m
        let first: Int = wird.map { juzOf(pageOf($0.from)) } ?? m.keys.max().map { juzOf($0) } ?? 30
        _juz = State(initialValue: first)
    }
    private let pale = Color(uiColor: UIColor(dynamicProvider: { (t: UITraitCollection) -> UIColor in t.userInterfaceStyle == .dark ? UIColor(red: 0.247, green: 0.478, blue: 0.18, alpha: 1) : UIColor(red: 0.725, green: 0.867, blue: 0.667, alpha: 1) }))
    private func pages(_ j: Int) -> [Int] { Array(JUZ_PAGE[j - 1]...(j == 30 ? 604 : JUZ_PAGE[j] - 1)) }
    private func had(_ j: Int) -> Int { pages(j).filter { read[$0] != nil }.count }
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Txt(read.isEmpty ? "تمتلئ كلّما قرأت على شيخك" : pagesText(read.count) + " قُرئت مع الشيخ من ٦٠٤", .small)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 6), spacing: 7) { ForEach(1...30, id: \.self) { tile($0) } }
            HStack { Txt("الجزء " + ar(juz), .medium); Spacer(); Txt(said, .caption) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 8), spacing: 5) { ForEach(pages(juz), id: \.self) { leaf($0) } }
            HStack(spacing: 14) { if wird != nil { key(Solid, "الوِرد") }; key(Leafy, "أُتقن"); key(pale, "يُراجَع") }
        }
    }
    private var said: String { let n = had(juz), all = pages(juz).count; return n == 0 ? "لم يُقرأ بعد" : n == all ? "قُرئ كلّه" : ar(n) + " من " + pagesText(all) }
    private func key(_ c: Color, _ t: String) -> some View { HStack(spacing: 6) { Circle().fill(c).frame(width: 11, height: 11); Txt(t, .tiny) } }
    private func tile(_ j: Int) -> some View {
        let good: Bool = !pages(j).contains { (read[$0] ?? 3) < 3 }
        let v: Double = Double(had(j)) / Double(pages(j).count), whole: Bool = v >= 1 && good, on: Bool = j == juz
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        return Button { buzz(); juz = j } label: {
            ZStack {
                shape.fill(Tint)
                if v > 0 { GeometryReader { b in VStack(spacing: 0) { Spacer(minLength: 0); Rectangle().fill(good ? Leafy : pale).frame(height: b.size.height * CGFloat(max(0.12, v))) } }.clipShape(shape) }
                Txt(ar(j), .medium, whole ? .white : Purple, lines: 1)
            }.aspectRatio(1, contentMode: .fit).overlay { if on { shape.strokeBorder(Solid, lineWidth: 2.4) } }.contentShape(shape)
        }.buttonStyle(.plain).accessibilityLabel("الجزء " + ar(j)).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func leaf(_ p: Int) -> some View {
        let mine: Bool = wird?.pages.contains(p) == true, r: Int = read[p] ?? 0
        let fill: Color = mine ? Solid : r == 0 ? Tint : r >= 3 ? Leafy : pale
        return Button { buzz(); open(p) } label: { Txt(ar(p), .tiny, mine || r >= 3 ? .white : Purple, lines: 1).minimumScaleFactor(0.7).frame(maxWidth: .infinity).frame(height: 38).background(fill, in: RoundedRectangle(cornerRadius: 11, style: .continuous)) }
            .buttonStyle(.plain).accessibilityLabel("صفحة " + ar(p))
    }
}
