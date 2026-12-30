import AVFoundation
import Compression
import CoreText
import MediaPlayer
import SwiftUI

struct Word: Hashable, Identifiable { let g: String; let s, a, w: Int; let text: String; let end: Bool; let page: Int; var id: String { "\(page)-\(s)-\(a)-\(w)-\(g)" }; var code: Int { s * 1000 + a } }
struct Ref3: Hashable { let s, a, w: Int; init(s: Int, a: Int, w: Int) { self.s = s; self.a = a; self.w = w }; init(_ s: Int, _ a: Int, _ w: Int) { self.init(s: s, a: a, w: w) } }
struct QRow: Identifiable { let id: Int; let surah: Int; let basmala: Bool; let words: [Word]; let full: Bool }
struct QPage { let n: Int; let em: CGFloat; let rows: [QRow] }

/// The Madina mushaf, page by page: words and that page's own font, fetched once and then kept on the phone.
@MainActor enum Quran {
    private static var pages: [Int: QPage] = [:], fonts: [String: String] = [:], table: J?
    nonisolated static let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "mushaf")
    nonisolated private static func name(_ n: Int) -> String { String(format: "%03d", n) }
    nonisolated static func fontKey(_ p: Int) -> String { "p" + name(p) }
    /// The font's own name, once it is loaded.
    static func ready(_ key: String) -> String? { fonts[key] }

    nonisolated private static func kept(_ file: String, _ path: String, font: Bool) async throws -> Data {
        let f = dir.appending(path: file); if let d = try? Data(contentsOf: f), !d.isEmpty { return d }
        var d = try await Api.file(path); if font { d = unwrap(d) }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true); try? d.write(to: f, options: .atomic)
        var u = dir; var r = URLResourceValues(); r.isExcludedFromBackup = true; try? u.setResourceValues(r); return d
    }
    @discardableResult static func font(_ key: String) async throws -> String {
        if let n = fonts[key] { return n }
        let d = try await kept(key + ".ttf", "/_q/f/\(key).woff", font: true)
        if let n = fonts[key] { return n }
        guard let p = CGDataProvider(data: d as CFData), let f = CGFont(p), let n = f.postScriptName as String? else { try? FileManager.default.removeItem(at: dir.appending(path: key + ".ttf")); throw ApiError(status: 500, code: "server") }
        CTFontManagerRegisterGraphicsFont(f, nil); fonts[key] = n; return n
    }
    static func page(_ n: Int) async throws -> QPage {
        if let p = pages[n] { return p }
        let d = try await kept(name(n) + ".json", "/_q/p/\(name(n)).json", font: false); try await font(fontKey(n))
        let raw = J(try? JSONSerialization.jsonObject(with: d)), width = raw["width"].f; var rows: [QRow] = []
        for (i, l) in raw["lines"].list.enumerated() {
            let words = l["t"].list.map { t -> Word in let r = t[1].s.split(separator: ":").map { Int($0) ?? 0 }; return Word(g: t[0].s, s: r.first ?? 0, a: r.count > 1 ? r[1] : 0, w: r.count > 2 ? r[2] : 0, text: t[2].s, end: t[2].no, page: n) }
            rows.append(QRow(id: i, surah: l["s"].i, basmala: l["b"].yes, words: words, full: l["w"].f > width * 0.93))
        }
        if rows.isEmpty { throw ApiError(status: 500, code: "server") }
        if rows.contains(where: { $0.basmala }) { try await font("bsml") }
        let p = QPage(n: n, em: width / 2048, rows: rows); pages[n] = p; return p
    }
    static func words(_ x: Span) async throws -> [Word] {
        let a = pageOf(x.from), b = max(a, min(pageOf(x.to), a + 7)); var out: [Word] = []
        for p in a...b { out += try await page(p).rows.flatMap { $0.words } }
        return out.filter { $0.s > 0 && $0.code >= x.from.code && $0.code <= x.to.code }
    }
    static func word(_ s: Int, _ a: Int, _ w: Int) async throws -> Word? {
        let n = pageOf(Ref(s, a))
        for p in n...min(604, n + 1) { for r in try await page(p).rows { if let x = r.words.first(where: { $0.s == s && $0.a == a && $0.w == w }) { return x } } }
        return nil
    }
    nonisolated static func stored() -> Int { let l = Set((try? FileManager.default.contentsOfDirectory(atPath: dir.path())) ?? []); return (1...604).filter { l.contains(name($0) + ".json") && l.contains(fontKey($0) + ".ttf") }.count }
    /// Four pages at a time, so the line stays free for the reader.
    static func store(_ r: ClosedRange<Int>, _ step: @escaping (Int) -> Void) async throws {
        _ = try await kept("bsml.ttf", "/_q/f/bsml.woff", font: true); var next = r.lowerBound, done = 0
        try await withThrowingTaskGroup(of: Void.self) { g in
            func add() { guard next <= r.upperBound else { return }; let p = next; next += 1; g.addTask { _ = try await kept(name(p) + ".json", "/_q/p/\(name(p)).json", font: false); _ = try await kept(fontKey(p) + ".ttf", "/_q/f/\(fontKey(p)).woff", font: true) } }
            for _ in 0..<4 { add() }
            while try await g.next() != nil { done += 1; step(done); try Task.checkCancellation(); add() }
        }
    }

    /// A web font is an ordinary font with each table squeezed: opened here, so the site's own files serve the app.
    nonisolated static func unwrap(_ d: Data) -> Data {
        let b = [UInt8](d)
        func u32(_ o: Int) -> Int { o + 4 <= b.count ? Int(b[o]) << 24 | Int(b[o + 1]) << 16 | Int(b[o + 2]) << 8 | Int(b[o + 3]) : 0 }
        guard b.count > 44, u32(0) == 0x774F4646 else { return d }
        let n = Int(b[12]) << 8 | Int(b[13]); var tables: [(tag: Int, sum: Int, data: [UInt8])] = []
        for i in 0..<n {
            let o = 44 + i * 20, off = u32(o + 4), small = u32(o + 8), big = u32(o + 12); guard off + small <= b.count, big < 20_000_000 else { return d }
            if small >= big { tables.append((u32(o), u32(o + 16), Array(b[off..<(off + big)]))); continue }
            var out = [UInt8](repeating: 0, count: big)
            let got = b.withUnsafeBufferPointer { src in compression_decode_buffer(&out, big, src.baseAddress! + off + 2, small - 2, nil, COMPRESSION_ZLIB) } // two bytes of zlib's own header first
            if got != big { return d }
            tables.append((u32(o), u32(o + 16), out))
        }
        var w = Data(); func p32(_ v: Int) { w.append(contentsOf: [UInt8(v >> 24 & 255), UInt8(v >> 16 & 255), UInt8(v >> 8 & 255), UInt8(v & 255)]) }; func p16(_ v: Int) { w.append(contentsOf: [UInt8(v >> 8 & 255), UInt8(v & 255)]) }
        var pow = 1, log = 0; while pow * 2 <= n { pow *= 2; log += 1 }
        p32(u32(4)); p16(n); p16(pow * 16); p16(log); p16((n - pow) * 16); var at = 12 + n * 16
        for t in tables { p32(t.tag); p32(t.sum); p32(at); p32(t.data.count); at += (t.data.count + 3) / 4 * 4 }
        for t in tables { w.append(contentsOf: t.data); w.append(contentsOf: [UInt8](repeating: 0, count: (4 - t.data.count % 4) % 4)) }
        return w
    }

    // ───── Verses that resemble one another ─────
    static func twins(_ x: Span) -> [Twin] {
        if table == nil, let u = Bundle.main.url(forResource: "twins", withExtension: "json"), let d = try? Data(contentsOf: u) { table = J(try? JSONSerialization.jsonObject(with: d)) }
        guard let t = table, x.to.index >= x.from.index else { return [] }
        return (x.from.index...x.to.index).compactMap { i in let r = refAt(i), l = t["\(r.s):\(r.a)"].list; return l.isEmpty ? nil : Twin(at: r, like: l.map { let p = $0.s.split(separator: ":").map { Int($0) ?? 1 }; return Ref(p[0], p[1]) }) }
    }
    nonisolated static func plain(_ s: String) -> String {
        s.decomposedStringWithCanonicalMapping.replacingOccurrences(of: "[\u{0610}-\u{061A}\u{064B}-\u{065F}\u{0670}\u{06D6}-\u{06ED}\u{0640}]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "[ٱأإآ]", with: "ا", options: .regularExpression).replacingOccurrences(of: "ى", with: "ي").replacingOccurrences(of: "[ءئؤ]", with: "", options: .regularExpression)
    }
    nonisolated static func differ(_ a: [Word], _ b: [Word]) -> [([Word], [Word])] {
        let x = a.map { plain($0.text) }, y = b.map { plain($0.text) }; var l = Array(repeating: Array(repeating: 0, count: y.count + 1), count: x.count + 1)
        for i in x.indices.reversed() { for j in y.indices.reversed() { l[i][j] = x[i] == y[j] ? l[i + 1][j + 1] + 1 : max(l[i + 1][j], l[i][j + 1]) } }
        var out: [([Word], [Word])] = [], i = 0, j = 0, p: [Word] = [], q: [Word] = []
        func flush() { if !p.isEmpty || !q.isEmpty { out.append((p, q)) }; p = []; q = [] }
        while i < x.count || j < y.count {
            if i < x.count, j < y.count, x[i] == y[j] { flush(); i += 1; j += 1 }
            else if j >= y.count || (i < x.count && l[i + 1][j] >= l[i][j + 1]) { p.append(a[i]); i += 1 } else { q.append(b[j]); j += 1 }
        }
        flush(); return out
    }
}
struct Twin { let at: Ref; let like: [Ref] }

// ───── Words. The size is the page's own: it does not follow the phone's text size, or the lines would break ─────
struct Glyph: View {
    let w: Word, size: CGFloat, hidden: Bool
    init(_ w: Word, _ size: CGFloat, hidden: Bool = false) { self.w = w; self.size = size; self.hidden = hidden }
    var body: some View {
        if let f = Quran.ready(Quran.fontKey(w.page)) {
            Text(verbatim: w.g).font(.custom(f, fixedSize: size)).foregroundStyle(hidden ? Color.clear : Purple).fixedSize().background { if hidden { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Tint2) } }.accessibilityLabel(hidden ? "كلمةٌ مستورة" : w.text)
        }
    }
}
struct WordAt: View {
    let s: Int, a: Int, w: Int, size: CGFloat
    @State private var word: Word?
    init(_ s: Int, _ a: Int, _ w: Int, _ size: CGFloat = 34) { self.s = s; self.a = a; self.w = w; self.size = size }
    var body: some View { ZStack { if let word { Glyph(word, size) } }.frame(minWidth: size * 0.8, minHeight: size * 1.6).task(id: Ref3(s, a, w)) { word = try? await Quran.word(s, a, w) } }
}
/// The place itself, said beneath the word and never on it: a dot for a note, a line for the word chosen now.
private struct Beneath: ViewModifier {
    let noted: Bool, chosen: Bool
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if chosen { Capsule().fill(Green).frame(height: 3).offset(y: 1) } else if noted { Circle().fill(Purple).frame(width: 5, height: 5).offset(y: 1) }
        }
    }
}
extension J { func on(_ w: Word) -> Bool { !w.end && self["s"].i == w.s && self["a"].i == w.a && self["w"].i == w.w } }
extension Word { func same(_ x: Word?) -> Bool { guard let x, !end else { return false }; return s == x.s && a == x.a && w == x.w } }
func placeOf(_ w: Word) -> String { let name: String = SURAHS[w.s - 1]; return "\(name)، الآية \(ar(w.a))، الكلمة \(ar(w.w))" }
/// What each kind of sheikh looks for, the most his own first. The sheikh of tafsir marks no slips: he writes a benefit.
func groupsFor(_ kind: String) -> [String] {
    if kind == "tafsir" { return [] }
    return kind == "ijazah" ? ["لحنٌ جليّ", "التجويد", "الوقف", "الحفظ"] : ["الحفظ", "لحنٌ جليّ", "التجويد", "الوقف"]
}
struct Glyphs: View {
    let words: [Word], size: CGFloat, center: Bool, hidden: Set<Int>, tap: ((Word) -> Void)?
    var notes: [J] = [], chosen: Word?
    /// Words looked for in this verse, by their numbers: a line beneath each.
    var asked: Set<Int> = []
    init(_ words: [Word], _ size: CGFloat = 28, center: Bool = false, hidden: Set<Int> = [], notes: [J] = [], chosen: Word? = nil, asked: Set<Int> = [], tap: ((Word) -> Void)? = nil) { self.asked = asked; self.notes = notes; self.chosen = chosen; self.words = words; self.size = size; self.center = center; self.hidden = hidden; self.tap = tap }
    var body: some View {
        Flow(gap: 5, line: 5, center: center) { ForEach(Array(words.enumerated()), id: \.offset) { i, w in glyph(i, w) } }
            .environment(\.layoutDirection, .rightToLeft).frame(maxWidth: .infinity, alignment: .leading)
    }
}
private extension Glyphs {
    @ViewBuilder func glyph(_ i: Int, _ w: Word) -> some View {
        let one = Glyph(w, size, hidden: hidden.contains(i)).modifier(Beneath(noted: notes.contains { $0.on(w) }, chosen: w.same(chosen) || (!w.end && asked.contains(w.w))))
        if let tap, !w.end { one.contentShape(Rectangle()).onTapGesture { buzz(); tap(w) } } else { one }
    }
}
struct SurahName: View { let s: Int; var body: some View { Txt("سورة \(SURAHS[max(0, s - 1)])", .small, Purple, center: true).padding(6).frame(maxWidth: .infinity).background(Tint, in: RoundedRectangle(cornerRadius: 14, style: .continuous)) } }
struct Basmala: View {
    let size: CGFloat
    @State private var name: String?
    var body: some View { ZStack { if let f = name ?? Quran.ready("bsml") { Text(verbatim: "ﭑﭒﭓ").font(.custom(f, fixedSize: size)).foregroundStyle(Purple).fixedSize().accessibilityLabel("بسم الله الرحمن الرحيم") } }.frame(maxWidth: .infinity, minHeight: size * 1.4).task { name = try? await Quran.font("bsml") } }
}
struct Passage: View {
    let x: Span, size: CGFloat, tap: ((Word) -> Void)?
    @State private var words: [Word] = []
    @State private var failed = false
    @State private var turn = 0
    /// The room it should fill, when it has the whole screen: then [size] is only a measure of it.
    var fit: CGSize?, notes: [J] = [], chosen: Word?
    init(_ x: Span, _ size: CGFloat = 28, notes: [J] = [], chosen: Word? = nil, fit: CGSize? = nil, tap: ((Word) -> Void)? = nil) { self.x = x; self.size = size; self.tap = tap; self.notes = notes; self.chosen = chosen; self.fit = fit }
    private var z: CGFloat { guard let f = fit, !words.isEmpty else { return size }; let area: Double = Double(f.width * f.height) / (Double(words.count) * 4.1); return CGFloat(min(66, max(20, area.squareRoot()))) * size }
    private var parts: [(s: Int, l: [Word])] { var out: [(s: Int, l: [Word])] = []; for w in words { if out.last?.s == w.s { out[out.count - 1].l.append(w) } else { out.append((w.s, [w])) } }; return out }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if failed { Warn("تعذّر فتح المصحف. تحقّق من الشبكة."); LinkBtn("أعد", "refresh") { turn += 1 } } else if words.isEmpty { Wait() }
            else { ForEach(parts, id: \.s) { p in if p.l[0].a == 1 { SurahName(s: p.s); if p.s != 1 && p.s != 9 { Basmala(size: z) } }; Glyphs(p.l, z, notes: notes, chosen: chosen, tap: tap) } }
        }.task(id: x.id + "\(turn)") { failed = false; do { words = try await Quran.words(x) } catch is CancellationError {} catch { words = []; failed = true } }
    }
}
/// One page exactly as printed. No colour is ever put on the words: what needs saying is said in the margin.
struct Leaf: View {
    let n: Int, max: CGFloat, notes: [J], span: Span?, point: Ref3?, onNotes: (([J]) -> Void)?, tap: ((Word) -> Void)?
    @State private var page: QPage?
    @State private var width: CGFloat = 0
    var chosen: Word?, full: CGSize?
    /// [full]: the room it fills when it has the whole screen.
    init(_ n: Int, max: CGFloat = 40, notes: [J] = [], span: Span? = nil, point: Ref3? = nil, onNotes: (([J]) -> Void)? = nil, chosen: Word? = nil, full: CGSize? = nil, tap: ((Word) -> Void)? = nil) { self.chosen = chosen; self.full = full; self.n = n; self.max = max; self.notes = notes; self.span = span; self.point = point; self.onNotes = onNotes; self.tap = tap }
    private var side: CGFloat { full == nil ? 18 : 11 }
    var body: some View { if let f = full { whole(f) } else { inCard } }
    private func whole(_ f: CGSize) -> some View {
        ZStack { if let p = page, p.n == n { filled(p, f) } else { Wait().padding(20) } }.frame(width: f.width, height: f.height).environment(\.layoutDirection, .rightToLeft).task(id: n) { await fetch() }
    }
    private func filled(_ p: QPage, _ f: CGSize) -> some View {
        let em: CGFloat = Swift.max(CGFloat(p.em) * 1.03, 11), wide: CGFloat = (f.width - 28) / em, tall: CGFloat = f.height / CGFloat(Swift.max(p.rows.count, 9)) / 1.72
        let size: CGFloat = Swift.min(wide, tall), spread: Bool = p.rows.count > 11
        return VStack(spacing: spread ? 0 : size * 0.16) { ForEach(p.rows) { r in if spread { row(r, size).frame(maxHeight: .infinity) } else { row(r, size) } } }.frame(maxWidth: size * em + 28)
    }
    private func fetch() async { while !Task.isCancelled { if let p = try? await Quran.page(n) { page = p; return }; try? await Task.sleep(for: .seconds(4)) } }
    private var inCard: some View {
        VStack(spacing: 0) {
            GeometryReader { b in Color.clear.onAppear { width = b.size.width }.onChange(of: b.size.width) { _, v in width = v } }.frame(height: 0)
            if let p = page, p.n == n, width > 60 { let size = Swift.min(max, (width - 42) / Swift.max(p.em * 1.03, 11)); VStack(spacing: size * 0.16) { ForEach(p.rows) { row($0, size) }; Txt(ar(n), .small, Purple) } }
            else { Wait().frame(height: Swift.max(300, width * 1.4)) }
        }.environment(\.layoutDirection, .rightToLeft).task(id: n) { await fetch() }
    }
    @ViewBuilder private func row(_ r: QRow, _ size: CGFloat) -> some View { if r.surah > 0 { SurahName(s: r.surah) } else if r.basmala { Basmala(size: size) } else { line(r, size) } }
    private func line(_ r: QRow, _ size: CGFloat) -> some View {
        let mine = notes.filter { k in r.words.contains { $0.s == k["s"].i && $0.a == k["a"].i && $0.w == k["w"].i } }
        let inside = span.map { x in r.words.contains { $0.s > 0 && $0.code >= x.from.code && $0.code <= x.to.code } } ?? false
        let here = point.map { p in r.words.contains { $0.s == p.s && $0.a == p.a && $0.w == p.w && !$0.end } } ?? false
        return HStack(spacing: 0) {
            Capsule().fill(inside ? Green : .clear).frame(width: 3).frame(width: side, alignment: .leading)
            HStack(spacing: r.full ? 0 : size * 0.16) { ForEach(Array(r.words.enumerated()), id: \.offset) { i, w in if r.full && i > 0 { Spacer(minLength: 0) }; word(w, size, mine) } }.frame(maxWidth: .infinity)
            margin(mine, here, flagged(r)).frame(width: full == nil ? 24 : 17)
        }.fixedSize(horizontal: false, vertical: true)
    }
    @ViewBuilder private func word(_ w: Word, _ size: CGFloat, _ mine: [J]) -> some View {
        let one = Glyph(w, size).modifier(Beneath(noted: mine.contains { $0.on(w) }, chosen: w.same(chosen)))
        if let tap, !w.end { one.contentShape(Rectangle()).onTapGesture { buzz(); tap(w) } } else { one }
    }
    private func flagged(_ r: QRow) -> Bool { Flags.shared.list.contains { k in r.words.contains { $0.s == k.s && $0.a == k.a && $0.w == k.w && !$0.end } } }
    @ViewBuilder private func margin(_ mine: [J], _ here: Bool, _ flag: Bool) -> some View {
        if here { Icon("next", 20, Green, weight: 3.2) } else { VStack(spacing: 0) { if flag { Icon("bookmark", 16, Green, weight: 2.6) }; if !mine.isEmpty { dot(mine) } } }
    }
    @ViewBuilder private func dot(_ mine: [J]) -> some View {
        let many = mine.count > 1; Button { onNotes?(mine) } label: { ZStack { Circle().fill(mine.allSatisfy { $0["done"].yes } ? Leafy : Solid); if many { Txt(ar(mine.count), .tiny, .white) } }.frame(width: many ? 20 : 11, height: many ? 20 : 11).frame(width: 24, height: 34).contentShape(Rectangle()) }.buttonStyle(.plain).disabled(onNotes == nil).accessibilityLabel("ملاحظة في هذا السطر")
    }
}

/// The whole screen for the mushaf: the page, or the passage alone in the largest letters that fit. Its bar hides by itself.
struct FullMushaf<S: View>: View {
    let page: Int, span: Span?, notes: [J], point: Ref3?, turn: ((Int) -> Void)?, touch: Bool, about: (Word) -> S
    @Environment(\.dismiss) private var dismiss
    @AppStorage("fulltext") private var wantsText = false
    @State private var zoom: CGFloat = 1
    @State private var bar = true
    @State private var word: Word?
    init(page: Int, span: Span?, notes: [J], point: Ref3?, touch: Bool, turn: ((Int) -> Void)?, @ViewBuilder about: @escaping (Word) -> S) { self.page = page; self.span = span; self.notes = notes; self.point = point; self.touch = touch; self.turn = turn; self.about = about }
    private var text: Bool { wantsText && span != nil }
    private var tap: ((Word) -> Void)? { touch ? { w in word = w } : nil }
    private var key: String { "\(bar)-\(page)-\(zoom)-\(wantsText)" }
    var body: some View {
        ZStack(alignment: .bottom) {
            Paper.ignoresSafeArea()
            GeometryReader { b in sheet(b.size) }
            if bar { tools.transition(.move(edge: .bottom).combined(with: .opacity)) } else { HStack { Round("more", "الأدوات", fill: Tint2, size: 38) { withAnimation { bar = true } }.opacity(0.75); Spacer() }.padding(.horizontal, 8) }
        }
        .foregroundStyle(Purple).environment(\.layoutDirection, .rightToLeft).statusBarHidden().persistentSystemOverlays(.hidden).preferredColorScheme(Shade.shared.scheme)
        .task(id: key) { if bar { try? await Task.sleep(for: .seconds(5)); if !Task.isCancelled { withAnimation { bar = false } } } }
        .sheet(item: $word) { w in about(w) }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
    }
    @ViewBuilder private func sheet(_ z: CGSize) -> some View {
        if text, let x = span {
            ScrollView { Passage(x, zoom, notes: notes, chosen: word, fit: CGSize(width: z.width - 32, height: z.height - 60), tap: tap).padding(.horizontal, 16).padding(.vertical, 12).frame(minHeight: z.height) }
        } else {
            Leaf(page, notes: notes, span: inside, point: point, chosen: word, full: z, tap: tap).contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 30).onEnded { g in drag(g.translation.width) })
        }
    }
    private var inside: Span? { span?.pages.contains(page) == true ? span : nil }
    private func drag(_ x: CGFloat) { if abs(x) > 60 { go(x > 0 ? 1 : -1) } }
    private func go(_ by: Int) { turn?(min(604, max(1, page + by))) }
    private var title: String { if text, let x = span { return spanText(x) }; return SURAHS[surahOf(page)] }
    private var tools: some View {
        HStack(spacing: 6) {
            Round("shrink", "صغّر", fill: Tint) { UIApplication.shared.isIdleTimerDisabled = false; dismiss() }
            VStack(alignment: .leading, spacing: 0) { Txt(title, .small, lines: 1); if !text { Txt("صفحة \(ar(page))", .tiny) } }.frame(maxWidth: .infinity, alignment: .leading)
            if text { Round("minus", "أصغر", on: zoom > 0.55, fill: Tint) { zoom -= 0.12 }; Round("plus", "أكبر", on: zoom < 1.9, fill: Tint) { zoom += 0.12 } }
            else if turn != nil { Round("back", "الصفحة السابقة", on: page > 1, fill: Tint) { go(-1) }; Round("next", "الصفحة التالية", on: page < 604, fill: Tint) { go(1) } }
            if span != nil { Chip(text ? "الصفحة" : "المقطع", icon: text ? "page" : "list") { wantsText.toggle() } }
        }.padding(7).background(Paper, in: Capsule()).overlay { Capsule().stroke(Tint2, lineWidth: 1) }.shadow(color: Color.black.opacity(0.14), radius: 12, y: 5).padding(.horizontal, 12).padding(.bottom, 6)
    }
}
/// A word touched outside the meeting: the sheikh sends what to mend, by his kind; the student asks about it; anyone hears it.
private struct WordCare: View {
    let w: Word, student: Bool, places: [J]
    @State private var at = 0
    @State private var picked = ""
    @State private var t = ""
    @State private var lesson = false
    @State private var job = Work()
    @Environment(\.dismiss) private var dismiss
    private var verse: Span { Span(w.s, w.a, w.s, w.a) }
    private var place: J? { places.indices.contains(at) ? places[at] : nil }
    private var id: String { let h: String = place?["halaqa"].s ?? ""; return h.isEmpty ? place?["id"].s ?? "" : h }
    private var k: Kind { kind(place?["kind"].s ?? "hifz") }
    private var said: String { t.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var sub: String { places.isEmpty ? "" : student ? "اسأل عنها شيخك، أو اسمعها" : "تصله مهمّةً تظهر في يومه" }
    var body: some View {
        SheetBox(placeOf(w), sub) {
            Glyph(w, 52).frame(maxWidth: .infinity)
            HStack { Listen(verse, "w\(w.s):\(w.a)", "اسمع آيتها"); TwinLink(verse) }
            FlagRow(w: w)
            if place != nil { if places.count > 1 { which }; if student { asking } else { sending } }
        }.sheet(isPresented: $lesson) { LessonSheet(to: [(id, "له")], span: verse) }
    }
    private var which: some View { Side { ForEach(places.indices, id: \.self) { i in Chip(kind(places[i]["kind"].s).label, i == at) { at = i; picked = "" } } } }
    @ViewBuilder private var asking: some View {
        Field("سؤالك عن هذه الكلمة", $t, max: 600, lines: 3)
        Btn("أرسل السؤال", .go, icon: "send", on: said.count > 2 && !job.busy) { ask() }
    }
    @ViewBuilder private var sending: some View {
        ForEach(groupsFor(k.key), id: \.self) { g in Txt(g, .small); slips(g) }
        if !k.recite { Btn("اكتب فائدةً في هذه الآية", .go, icon: "bookmark") { lesson = true } }
        Field(k.recite ? "كلمةٌ معها (إن شئت)" : "أو ما تريده منه فيها", $t, max: 60, lines: 2)
        Btn("أرسلها له", k.recite ? .go : .soft, icon: "send", on: (!picked.isEmpty || said.count > 1) && !job.busy) { send() }
    }
    private func slips(_ g: String) -> some View { Wrap { ForEach(MARKS.filter { $0.group == g }, id: \.code) { m in Chip(m.label, picked == m.label) { picked = picked == m.label ? "" : m.label } } } }
    private func ask() {
        let body: String = "في «" + placeOf(w) + "»: " + said, h = id, s = w.s, a = w.a
        job.run("وصل سؤالك.", then: { dismiss() }) { let r = try await Api.post("/student/questions", ["halaqa": h, "body": String(body.prefix(600)), "s": s, "a": a]); if r["full"].yes { throw ApiError(status: 409, code: "many_tasks") } }
    }
    private func send() {
        var title: String = SURAHS[w.s - 1] + " " + ar(w.a) + "، الكلمة " + ar(w.w)
        if !picked.isEmpty { title = picked + ": " + title }; if !said.isEmpty { title += ": " + said }
        let h = id, text = String(title.prefix(120))
        job.run("وصلته الملاحظة.", then: { dismiss() }) { _ = try await Api.post("/supervisor/halaqat/\(h)/tasks", ["title": text, "daily": false]) }
    }
}

// ───── Verses that resemble these ─────
struct TwinLink: View {
    let x: Span, chip: Bool, verse: Bool
    @State private var list: [Twin] = []
    @State private var open = false
    /// `verse`: it is one verse, and what is said is how many resemble it.
    init(_ x: Span, chip: Bool = false, verse: Bool = false) { self.x = x; self.chip = chip; self.verse = verse }
    private var alike: String { "تشبهها " + count(list.first?.like.count ?? 1, "آية", "آيتان", "آيات", "آيةً") }
    var body: some View {
        Group { if !list.isEmpty { let t = count(list.count, "فيه آيةٌ تتشابه", "فيه آيتان تتشابهان", "آيات تتشابه", "آيةً تتشابه"); if verse { InkLink(alike, "swap") { open = true } } else if chip { Chip(t, icon: "copy") { open = true } } else { LinkBtn(t, "copy") { open = true } } } else { Color.clear.frame(width: 0, height: 0) } }
            .task(id: x) { list = Quran.twins(x) }.sheet(isPresented: $open) { TwinSheet(x: x, list: list) }
    }
}
private struct TwinSheet: View {
    let x: Span, list: [Twin]
    @State private var at = 0
    @State private var which = 0
    @State private var a: [Word] = []
    @State private var b: [Word] = []
    private func name(_ r: Ref) -> String { "\(SURAHS[r.s - 1]) \(ar(r.a))" }
    var body: some View {
        let t = list[min(at, list.count - 1)], other = t.like[min(which, t.like.count - 1)]
        SheetBox("متشابهات \(spanText(x))", count(list.count, "آيةٌ واحدة تشبه غيرها", "آيتان تشبهان غيرهما", "آيات تشبه غيرها", "آيةً تشبه غيرها")) {
            if list.count > 1 { Side { ForEach(list.indices, id: \.self) { i in Chip(name(list[i].at), i == at) { at = i; which = 0 } } } }
            if t.like.count > 1 { Side { ForEach(t.like.indices, id: \.self) { i in Chip(name(t.like[i]), t.like[i] == other) { which = i } } } }
            if a.isEmpty || b.isEmpty { Wait() } else { verse(t.at, a); verse(other, b); Sep(); differences(t.at, other) }
        }.task(id: [t.at, other]) { a = []; b = []; let p = (try? await Quran.words(Span(t.at, t.at))) ?? [], q = (try? await Quran.words(Span(other, other))) ?? []; a = p.filter { !$0.end }; b = q.filter { !$0.end } }
    }
    @ViewBuilder private func verse(_ r: Ref, _ w: [Word]) -> some View { HStack { Txt(name(r), .medium).frame(maxWidth: .infinity, alignment: .leading); Round("sound", "اسمعها", fill: Tint) { Recite.shared.play(Span(r, r), "tw\(r.code)") } }; Glyphs(w, 25) }
    @ViewBuilder private func differences(_ p: Ref, _ q: Ref) -> some View {
        let d = Quran.differ(a, b); Txt(d.isEmpty ? "لفظهما واحد، فاعرف ما بعد كلٍّ منهما" : "أين تختلفان", .medium)
        ForEach(Array(d.prefix(6).enumerated()), id: \.offset) { _, x in HStack(alignment: .top, spacing: 12) { part(p, x.0, Purple); part(q, x.1, Green) } }
    }
    private func part(_ r: Ref, _ w: [Word], _ c: Color) -> some View { VStack(alignment: .leading, spacing: 4) { Txt(SURAHS[r.s - 1], .caption, c); if w.isEmpty { Txt("بلا زيادة") } else { Glyphs(Array(w.prefix(9)), 23) } }.frame(maxWidth: .infinity, alignment: .leading) }
}

// ───── The mushaf screen: the reader's own ─────
struct MushafScreen: View {
    let student: String
    init(student: String = "") { self.student = student }
    /// The portion he memorises, before the lesson he studies.
    private func own(_ l: [J]) -> Span? { (l.filter { $0["kind"].s != "tafsir" } + l).compactMap { $0["portion"].span }.first }
    var body: some View {
        let s = Store.shared
        if s.me?.student == true { Load(s.home) { h in MushafBook(url: "/student/mushaf", mine: true, keep: true, wird: own(h["halaqat"].list), places: h["halaqat"].list) } }
        else if !student.isEmpty { Load("/supervisor/students/\(student)") { d in MushafBook(url: "/supervisor/students/\(student)/mushaf", mine: false, keep: false, wird: own(d["places"].list), places: d["places"].list) } }
        else { MushafBook(url: nil, mine: true, keep: true, wird: nil) }
    }
}
private struct MushafBook: View {
    private enum Up: String, Identifiable { case place, map, save, notes; var id: String { rawValue } }
    let url: String?, mine: Bool, keep: Bool, wird: Span?
    var places: [J] = []
    @State private var word: Word?
    @State private var full = false
    @Environment(\.foot) private var foot
    @State private var n = 0
    @State private var up: Up?
    @State private var shown: [J] = []
    /// «تابع قراءتي»: he reads aloud, the line he is on is marked in the margin, and the page turns by itself.
    @State private var follow = false
    @State private var spot: Ref3?
    private var book: J? { url.flatMap { Store.shared.data[$0] } }
    /// His reading of the whole mushaf, while it is not finished; only in his own mushaf.
    private var khatma: Khatma? { guard keep, let k = Khatmas.shared.now, !k.done else { return nil }; return k }
    var body: some View {
        VStack(spacing: 8) { bar; tools; pages }.padding(.top, 6).foregroundStyle(Purple)
            .overlay(alignment: .bottom) { if let k = khatma, n > 0 { KhatmaStrip(k: k, n: n) { turn($0) }.padding(.horizontal, 16).padding(.bottom, foot - 26) } }
            .task { if n == 0 { let last = keep ? UserDefaults.standard.integer(forKey: "page") : 0; n = last > 0 ? last : wird.map { pageOf($0.from) } ?? 1 }; jump(); if let url { await Store.shared.load(url) } }
            .onChange(of: Store.shared.page) { jump() }
            .onChange(of: n) { _, v in if let x = Store.shared.spot, pageOf(Ref(x.s, x.a)) != v { Store.shared.spot = nil }; if keep && v > 0 { UserDefaults.standard.set(v, forKey: "page") }; Task { if v > 0 && v < 604 { _ = try? await Quran.page(v + 1) } } }
            .modifier(Attending(n: n, at: khatma?.at ?? 0, follow: $follow, spot: $spot) { turn($0) })
            .sheet(item: $up) { sheet($0) }
            .sheet(item: $word) { w in care(w) }
            .fullScreenCover(isPresented: $full) { FullMushaf(page: max(1, n), span: wird, notes: book?["marks"].list ?? [], point: follow ? spot : sought(max(1, n)), touch: true, turn: { p in n = p }) { w in care(w) } }
    }
    /// A word looked for, or a mark of his own: its line is shown in the margin until he moves on.
    private func sought(_ p: Int) -> Ref3? { guard let x = Store.shared.spot, pageOf(Ref(x.s, x.a)) == p else { return nil }; return x }
    private func care(_ w: Word) -> some View { WordCare(w: w, student: mine, places: places) }
    private func jump() { let p = Store.shared.page; if p > 0 { n = p; Store.shared.page = 0 } }
    private func turn(_ p: Int) { withAnimation { n = min(604, max(1, p)) } }
    private var bar: some View {
        HStack(spacing: 8) {
            Button { up = .place } label: { place(max(1, n)) }.buttonStyle(.plain)
            Round("search", "ابحث في القرآن") { Store.shared.go("/app/find") }; Round("expand", "ملء الشاشة") { full = true }
            if url != nil { Round("map", "الخريطة") { up = .map } }
        }.padding(.horizontal, 14)
    }
    private func place(_ p: Int) -> some View {
        HStack { VStack(alignment: .leading, spacing: 0) { Txt(SURAHS[surahOf(p)], .medium); Txt("الجزء \(ar(juzOf(p))) · صفحة \(ar(p))", .caption) }.frame(maxWidth: .infinity, alignment: .leading); Icon("down", 17) }
            .padding(.horizontal, 15).padding(.vertical, 8).background(Paper, in: RoundedRectangle(cornerRadius: 18, style: .continuous)).contentShape(Rectangle())
    }
    private var tools: some View {
        let p = max(1, n), here = spanOfPages(p, p)
        return Side {
            if Ear.shared.able && keep { Chip(follow ? "يتابعك" : "تابع قراءتي", follow, icon: "mic") { attend() } }
            if !follow { Listen(here, "page\(p)", "اسمعها") }
            TwinLink(here, chip: true).id(p)
            if wird?.pages.contains(p) == true { Pill(mine ? "وِردك" : "وِرده", Solid, .white, icon: "bookmark") }
            if let t = heard(p) { Pill(t, Wash, icon: "check") }
        }.padding(.horizontal, 14)
    }
    private func attend() {
        if follow { follow = false; return }
        Ear.shared.ask { ok in if ok { follow = true; Store.shared.tell("اقرأ من حيث شئت في الصفحة، وأنا أتابعك.") } else { Store.shared.tell(Ear.shared.trouble, true) } }
    }
    /// When his sheikh last heard this page, and what he said of it.
    private func heard(_ p: Int) -> String? {
        guard let last = book?["turns"].list.first(where: { $0["span"].span?.pages.contains(p) == true }) else { return nil }
        let t = (mine ? "قرأتَها " : "قرأها ") + day(last["at"].i); if let r = RATING[last["rating"].i] { return t + " · " + r }; return t
    }
    private var pages: some View {
        TabView(selection: $n) { ForEach(1...604, id: \.self) { p in ScrollView { leaf(p) }.tag(p) } }.tabViewStyle(.page(indexDisplayMode: .never))
    }
    private func leaf(_ p: Int) -> some View {
        let inside: Span? = wird?.pages.contains(p) == true ? wird : nil, notes: (([J]) -> Void)? = url == nil ? nil : { l in shown = l; up = .notes }
        return Card(pad: 12) { Leaf(p, notes: book?["marks"].list ?? [], span: inside, point: follow && p == n ? spot : sought(p), onNotes: notes, chosen: word, tap: { w in word = w }) }
            .padding(10).padding(.bottom, foot - 14 + (khatma == nil ? 0 : 58)).frame(maxWidth: 720).frame(maxWidth: .infinity)
    }
    @ViewBuilder private func sheet(_ u: Up) -> some View {
        switch u {
        case .place: PlaceSheetQ(now: max(1, n), save: { up = nil; Task { try? await Task.sleep(for: .milliseconds(450)); up = .save } }) { n = $0; up = nil }
        case .map: SheetBox(mine ? "خريطتك في المصحف" : "خريطته في المصحف", "المس صفحةً لتفتحها") { MapGrid(book?["turns"].list ?? [], wird) { n = $0; up = nil } }
        case .save: SaveSheet(juz: juzOf(max(1, n)))
        case .notes: SheetBox("ملاحظات اللقاء", "على ما قُرئ في هذا السطر") { Rows(shown) { k in HStack(spacing: 14) { WordAt(k["s"].i, k["a"].i, k["w"].i, 36); VStack(alignment: .leading) { Txt(markLabel(k["kind"].s), .medium); Txt((k["at"].no ? "" : day(k["at"].i)) + (k["done"].yes ? " · أُتقنت" : ""), .caption) } }.padding(.vertical, 6) } }
        }
    }
}
/// What listens while he reads, and what counts the page he stayed on in his khatma.
private struct Attending: ViewModifier {
    let n: Int, at: Int
    @Binding var follow: Bool
    @Binding var spot: Ref3?
    let turn: (Int) -> Void
    init(n: Int, at: Int, follow: Binding<Bool>, spot: Binding<Ref3?>, turn: @escaping (Int) -> Void) { self.n = n; self.at = at; _follow = follow; _spot = spot; self.turn = turn }
    func body(content: Content) -> some View {
        content
            .task(id: "\(follow)\(n)") { await listen() }
            .task(id: "\(n)-\(at)") { if n > 0 && n == at { try? await Task.sleep(for: .seconds(25)); if !Task.isCancelled { Khatmas.shared.read(n) } } }
            .onChange(of: follow) { _, on in if !on { spot = nil; Ear.shared.stop() } }
            .onChange(of: Ear.shared.on) { _, on in if !on && follow { follow = false } }
            .onDisappear { if follow { follow = false; Ear.shared.stop() } }
    }
    private func listen() async {
        spot = nil; guard follow, n > 0, let p = try? await Quran.page(n), !Task.isCancelled else { return }
        let l: [Word] = p.rows.flatMap { $0.words }.filter { !$0.end && $0.s > 0 }; if l.isEmpty { return }
        let t = Follow.Track(l.map { $0.text }, loose: true), here = n; t.begin()
        Ear.shared.start(l.map { $0.text }, going: true) { said, last in
            t.hear(said); if last { t.begin() }
            if t.done > 0 { let w = l[min(t.done, l.count - 1)]; spot = Ref3(w.s, w.a, w.w) }
            if t.done >= l.count - 1 && here < 604 { Khatmas.shared.read(here); turn(here + 1) }
        }
    }
}
/// The khatma's place, at the foot of the mushaf: how far, what remains of today, and one touch.
private struct KhatmaStrip: View {
    let k: Khatma, n: Int, go: (Int) -> Void
    @Environment(\.colorScheme) private var scheme
    private var night: Bool { scheme == .dark }
    private var due: Int { k.due(amman(Store.shared.tick)) }
    private var sub: String { if n < k.at { return "وصلتَ إلى صفحة " + ar(k.at) }; let d = due; return d == 0 ? "أتممت نصيب اليوم" : "بقي " + pagesText(d) + " اليوم" }
    var body: some View {
        HStack(spacing: 10) {
            Ring(Double(k.read) / 604, 36, 5, Purple) { EmptyView() }
            VStack(alignment: .leading, spacing: 0) { Txt("ختمة التلاوة", .small, lines: 1); Txt(sub, .tiny, lines: 1).minimumScaleFactor(0.8) }.frame(maxWidth: .infinity, alignment: .leading)
            if n >= k.at { Btn("قرأتُ إلى هنا", .go, icon: "check", wide: false, small: true) { Khatmas.shared.read(n) } } else { Btn("اذهب إليها", .soft, wide: false, small: true) { go(k.at) } }
        }
        .padding(.leading, 9).padding(.trailing, 15).padding(.vertical, 7).frame(maxWidth: 560)
        .background { RoundedRectangle(cornerRadius: 24, style: .continuous).fill(night ? Tint2 : Paper) }
        .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(night ? dusk : Tint2, lineWidth: 1).allowsHitTesting(false) }
        .soft(24, a: 0.34, blur: 18, y: 8)
    }
    /// Its edge at night, a little lighter than itself.
    private var dusk: Color { Color(.sRGB, red: 0.353, green: 0.302, blue: 0.651) }
}
private struct PlaceSheetQ: View {
    let now: Int, save: () -> Void, go: (Int) -> Void
    @State private var way = 0
    @Environment(\.dismiss) private var dismiss
    @State private var find = ""
    var body: some View {
        SheetBox("إلى أين؟") {
            Seg([(0, "السور"), (1, "الأجزاء"), (2, "علاماتي")], way) { way = $0 }
            HStack(spacing: 9) { Btn("ابحث في الآيات", .soft, icon: "search", small: true) { dismiss(); Store.shared.go("/app/find") }; Btn("احفظه بلا نت", .soft, icon: "save", small: true, act: save) }
            if way == 2 { FlagList { f in Store.shared.spot = Ref3(f.s, f.a, f.w); go(pageOf(f.ref)) } } else if way == 1 { Tiles((1...30).map { ($0, ar($0)) }, 5, on: { $0 == juzOf(now) }) { go(JUZ_PAGE[$0 - 1]) } }
            else { Field("ابحث عن سورة", $find); let k = Quran.plain(find.trimmingCharacters(in: .whitespaces)); LazyVStack(spacing: 0) { ForEach(SURAHS.indices.filter { k.isEmpty || Quran.plain(SURAHS[$0]).contains(k) }, id: \.self) { i in Line(SURAHS[i], "صفحة \(ar(SURAH_PAGE[i]))", act: { go(SURAH_PAGE[i]) }) { Pill(ar(i + 1)) }; Sep() } } }
        }
    }
}
private struct SaveSheet: View {
    let juz: Int
    @State private var have = 0
    @State private var now: (Int, Int)?
    @State private var task: Task<Void, Never>?
    var body: some View {
        SheetBox("المصحف على جهازك", "ما تحفظه هنا يُفتح بلا شبكة") {
            Txt("\(ar(have)) من ٦٠٤ صفحة محفوظةٌ على هذا الجهاز", .medium); Meter(Double(have) / 604)
            if let now { Txt("نحفظ… \(ar(now.0 * 100 / max(1, now.1)))٪"); Meter(Double(now.0) / Double(max(1, now.1)), green: false); Btn("أوقف", .soft) { task?.cancel(); task = nil; self.now = nil } }
            else { Btn("احفظ الجزء \(ar(juz))، نحو ٢ م.ب", icon: "save") { save(JUZ_PAGE[juz - 1]...(juz == 30 ? 604 : JUZ_PAGE[juz] - 1)) }; Btn("احفظ المصحف كلّه، نحو ٦٠ م.ب", .soft) { save(1...604) } }
        }.onAppear { have = Quran.stored() }.onDisappear { task?.cancel() }
    }
    private func save(_ r: ClosedRange<Int>) { now = (0, r.count); task = Task { do { try await Quran.store(r) { now = ($0, r.count) }; Store.shared.tell("حُفظت، وتُفتح بلا شبكة.") } catch { if !Task.isCancelled { Store.shared.fail(error) } }; now = nil; have = Quran.stored() } }
}

// ───── Verses in the voice of a master reciter (human recordings, EveryAyah). It goes on with the screen off ─────
@MainActor @Observable final class Recite {
    static let shared = Recite()
    static let voices = [("Husary_128kbps", "الحصري"), ("Minshawy_Murattal_128kbps", "المنشاوي"), ("Alafasy_128kbps", "العفاسي")]
    var key = ""
    var label = ""
    var playing = false
    var at = 0
    var loop: Bool { didSet { UserDefaults.standard.set(loop, forKey: "loop") } }
    private(set) var voice: Int
    private(set) var speed: Double
    /// When it falls silent by itself; 0 when it does not.
    private(set) var sleepAt = 0
    @ObservationIgnored private var nap: Task<Void, Never>?
    @ObservationIgnored private var player: AVQueuePlayer?
    @ObservationIgnored private var list: [(file: String, title: String)] = []
    @ObservationIgnored private var items: [AVPlayerItem] = []
    @ObservationIgnored private var last: (Span, Int)?
    @ObservationIgnored private var watch: [NSKeyValueObservation] = []
    @ObservationIgnored private var hooks: [NSObjectProtocol] = []

    /// Something is heard that belongs to no meeting: the small player shows it wherever he goes in the app.
    var mini: Bool { !key.isEmpty && !key.hasPrefix("room") }

    private init() {
        let fast = UserDefaults.standard.double(forKey: "speed"); speed = fast == 0 ? 1 : fast
        loop = UserDefaults.standard.bool(forKey: "loop"); voice = min(2, max(0, UserDefaults.standard.integer(forKey: "voice")))
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { _ in Task { @MainActor in Recite.shared.resume(true) }; return .success }
        c.pauseCommand.addTarget { _ in Task { @MainActor in Recite.shared.resume(false) }; return .success }
        c.togglePlayPauseCommand.addTarget { _ in Task { @MainActor in Recite.shared.toggle() }; return .success }
        c.nextTrackCommand.addTarget { _ in Task { @MainActor in Recite.shared.skip(1) }; return .success }
        c.previousTrackCommand.addTarget { _ in Task { @MainActor in Recite.shared.skip(-1) }; return .success }
        let nc = NotificationCenter.default
        hooks.append(nc.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil, queue: .main) { n in let o = n.object as? AVPlayerItem; MainActor.assumeIsolated { Recite.shared.ended(o) } })
        hooks.append(nc.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: nil, queue: .main) { n in let o = n.object as? AVPlayerItem; MainActor.assumeIsolated { if Recite.shared.items.contains(where: { $0 === o }) { Recite.shared.broke() } } })
        hooks.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { n in let began = (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue; MainActor.assumeIsolated { if began { Recite.shared.playing = false } } })
    }
    private func pad(_ n: Int) -> String { String(format: "%03d", n) }
    private func verses(_ x: Span) -> [(file: String, title: String)] {
        var out: [(file: String, title: String)] = []; guard x.to.index >= x.from.index else { return out }
        for i in x.from.index...min(x.to.index, x.from.index + 400) { let r = refAt(i); if r.a == 1 && r.s != 1 && r.s != 9 { out.append(("001001", "البسملة")) }; out.append((pad(r.s) + pad(r.a), "\(SURAHS[r.s - 1])، الآية \(ar(r.a))")) }
        return out
    }
    /// The files of a passage, a basmala before the surah that has one.
    func names(_ x: Span) -> [String] { verses(x).map { $0.file } }
    func play(_ x: Span, _ key: String, times: Int = 1) {
        if self.key == key { toggle(); return }
        if Ear.shared.on { Ear.shared.stop() } // one or the other: the phone does not listen to itself
        let all = verses(x); guard let end = all.last else { return }
        list = times > 1 ? Array(repeating: end, count: times) : all; last = (x, times); self.key = key; begin(0)
    }
    /// While a meeting is open the sound belongs to the meeting: its session is left exactly as it is.
    private func session() { if Store.shared.live != nil { return }; let s = AVAudioSession.sharedInstance(); try? s.setCategory(.playback, mode: .spokenAudio); try? s.setActive(true) }
    private func begin(_ i: Int) {
        guard i >= 0, i < list.count else { return stop() }
        session(); player?.pause(); watch = []
        items = list[i...].map { AVPlayerItem(url: Shelf.at(Self.voices[voice].0, $0.file)) }
        let p = AVQueuePlayer(items: Array(items.prefix(3))); p.defaultRate = Float(speed); player = p; at = i; label = list[i].title
        watch.append(p.observe(\.timeControlStatus) { p, _ in let on = p.timeControlStatus != .paused; Task { @MainActor in if Recite.shared.player === p { Recite.shared.playing = on; Recite.shared.tellPhone() } } })
        watch.append(p.observe(\.currentItem?.status) { p, _ in let bad = p.currentItem?.status == .failed; Task { @MainActor in if bad && Recite.shared.player === p { Recite.shared.broke() } } })
        p.play(); playing = true; tellPhone()
    }
    private func ended(_ o: AVPlayerItem?) {
        guard let o, let i = items.firstIndex(where: { $0 === o }), let p = player else { return }
        let next = list.count - items.count + i + 1
        if next >= list.count { if loop && (last?.1 ?? 1) == 1 { begin(0) } else { stop() }; return }
        at = next; label = list[next].title; tellPhone()
        if i + 3 < items.count, p.canInsert(items[i + 3], after: nil) { p.insert(items[i + 3], after: nil) } // two always wait, so nothing breaks between verses
    }
    private func broke() { if key.isEmpty { return }; stop(); Store.shared.tell("تعذّر الصوت. تحقّق من الشبكة.", true) }
    private func resume(_ on: Bool) { guard !key.isEmpty else { return }; if on { session(); player?.play() } else { player?.pause() }; playing = on; tellPhone() }
    func toggle() { resume(!playing) }
    func skip(_ by: Int) { if !key.isEmpty { begin(min(list.count - 1, max(0, at + by))) } }
    func stop() {
        if key.isEmpty && player == nil { return }
        nap?.cancel(); nap = nil; sleepAt = 0; player?.pause(); player?.removeAllItems(); player = nil; watch = []; items = []; list = []; key = ""; label = ""; playing = false; at = 0; MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        if Store.shared.live == nil { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }
    func setVoice(_ i: Int) { voice = i; UserDefaults.standard.set(i, forKey: "voice"); if !key.isEmpty { begin(at) } }
    func fast(_ v: Double) { speed = v; UserDefaults.standard.set(v, forKey: "speed"); player?.defaultRate = Float(v); if playing { player?.rate = Float(v) }; tellPhone() }
    /// «حتى أنام»: it fades to silence by itself.
    func sleep(_ minutes: Int) {
        nap?.cancel(); nap = nil; player?.volume = 1; sleepAt = minutes == 0 ? 0 : nowMs() + minutes * MIN; if minutes == 0 { return }
        nap = Task {
            try? await Task.sleep(for: .seconds(minutes * 60 - 12))
            for i in 0..<12 { if Task.isCancelled { return }; player?.volume = Float(11 - i) / 12; try? await Task.sleep(for: .seconds(1)) }
            if !Task.isCancelled { stop() }
        }
    }
    private func tellPhone() { MPNowPlayingInfoCenter.default().nowPlayingInfo = key.isEmpty ? nil : [MPMediaItemPropertyTitle: label, MPMediaItemPropertyArtist: Self.voices[voice].1, MPMediaItemPropertyAlbumTitle: "مقرأة الارتقاء", MPNowPlayingInfoPropertyPlaybackRate: playing ? speed : 0.0] }
}
struct Listen: View {
    let x: Span, key: String, label: String
    @State private var open = false
    init(_ x: Span, _ key: String, _ label: String = "اسمعه") { self.x = x; self.key = key; self.label = label }
    var body: some View {
        let r = Recite.shared, mine = r.key == key
        HStack(spacing: 2) { Chip(mine ? r.label : label, mine, icon: mine ? (r.playing ? "pause" : "play") : "sound") { r.play(x, key) }; if mine { Round("more", "القارئ والتكرار", fill: .clear) { open = true } } }
            .sheet(isPresented: $open) { SoundSheet() }
    }
}
/// The inside of a sheet: who reads, how fast, again or once, and when it falls silent by itself.
struct SoundSheet: View {
    @Environment(\.dismiss) private var dismiss
    private var r: Recite { Recite.shared }
    private let speeds: [(Double, String)] = [(0.75, "٠٫٧٥×"), (1, "١×"), (1.25, "١٫٢٥×"), (1.5, "١٫٥×")]
    private let naps: [(Int, String)] = [(0, "لا يتوقّف"), (10, "١٠ د"), (20, "٢٠ د"), (40, "٤٠ د")]
    private var voices: [(Int, String)] { Recite.voices.indices.map { ($0, Recite.voices[$0].1) } }
    /// Which of the three was chosen, from what remains of it.
    private var nap: Int {
        if r.sleepAt == 0 { return 0 }
        let left = (r.sleepAt - Store.shared.tick) / MIN + 1; return left <= 11 ? 10 : left <= 21 ? 20 : 40
    }
    var body: some View {
        SheetBox("الصوت", r.label) {
            Txt("القارئ", .small); Tiles(voices, 3, on: { $0 == r.voice }) { r.setVoice($0) }
            Txt("السرعة", .small); Seg(speeds, r.speed) { r.fast($0) }
            Switch("أعد المقطع كلّما انتهى", on: r.loop) { r.loop = $0 }
            Txt("يتوقّف وحده بعد", .small); Seg(naps, nap) { r.sleep($0) }
            Btn("أوقفه الآن", .soft, icon: "stop") { r.stop(); dismiss() }
        }
    }
}
/// It stays with him wherever he goes in the app.
struct MiniPlayer: View {
    @State private var open = false
    private var r: Recite { Recite.shared }
    private let leaf = Color(.sRGB, red: 0.718, green: 0.89, blue: 0.635)
    var body: some View {
        ZStack { if r.mini { strip.padding(.horizontal, 16).transition(.move(edge: .bottom).combined(with: .opacity)) } }
            .animation(.spring(duration: 0.4, bounce: 0.2), value: r.mini).sheet(isPresented: $open) { SoundSheet() }
    }
    private var strip: some View {
        HStack(spacing: 8) {
            Button { buzz(); r.toggle() } label: { Icon(r.playing ? "pause" : "play", 21, .white).frame(width: 44, height: 44).background(.white.opacity(0.16), in: Circle()) }.buttonStyle(.plain).accessibilityLabel(r.playing ? "أوقف" : "شغّل")
            VStack(alignment: .leading, spacing: 0) { Txt(r.label.isEmpty ? "لحظة…" : r.label, .small, .white, lines: 1); Txt(sub, .tiny, .white, lines: 1) }.frame(maxWidth: .infinity, alignment: .leading)
            Wave(on: r.playing, color: leaf, n: 9) { Recite.shared.playing ? 0.55 : 0 }.frame(width: 46, height: 26)
            Button { r.stop() } label: { Icon("close", 17, .white).frame(width: 38, height: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("أغلق الصوت")
        }
        .padding(9).frame(maxWidth: 568).background { RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Solid).shadow(color: Color.black.opacity(0.24), radius: 9, y: 8) }
        .contentShape(Rectangle()).onTapGesture { open = true }
    }
    private var sub: String { Recite.voices[r.voice].1 + (r.sleepAt > 0 ? "، يتوقّف وحده" : "") }
}
