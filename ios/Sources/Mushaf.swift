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
struct Glyphs: View {
    let words: [Word], size: CGFloat, center: Bool, hidden: Set<Int>, tap: ((Word) -> Void)?
    init(_ words: [Word], _ size: CGFloat = 28, center: Bool = false, hidden: Set<Int> = [], tap: ((Word) -> Void)? = nil) { self.words = words; self.size = size; self.center = center; self.hidden = hidden; self.tap = tap }
    var body: some View {
        Flow(gap: 5, line: 5, center: center) { ForEach(Array(words.enumerated()), id: \.offset) { i, w in if let tap, !w.end { Glyph(w, size, hidden: hidden.contains(i)).contentShape(Rectangle()).onTapGesture { buzz(); tap(w) } } else { Glyph(w, size, hidden: hidden.contains(i)) } } }
            .environment(\.layoutDirection, .rightToLeft).frame(maxWidth: .infinity, alignment: .leading)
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
    init(_ x: Span, _ size: CGFloat = 28, tap: ((Word) -> Void)? = nil) { self.x = x; self.size = size; self.tap = tap }
    private var parts: [(s: Int, l: [Word])] { var out: [(s: Int, l: [Word])] = []; for w in words { if out.last?.s == w.s { out[out.count - 1].l.append(w) } else { out.append((w.s, [w])) } }; return out }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if failed { Warn("تعذّر فتح المصحف. تحقّق من الشبكة."); LinkBtn("أعد", "refresh") { turn += 1 } } else if words.isEmpty { ProgressView().tint(Purple).frame(maxWidth: .infinity, minHeight: 90) }
            else { ForEach(parts, id: \.s) { p in if p.l[0].a == 1 { SurahName(s: p.s); if p.s != 1 && p.s != 9 { Basmala(size: size) } }; Glyphs(p.l, size, tap: tap) } }
        }.task(id: x.id + "\(turn)") { failed = false; do { words = try await Quran.words(x) } catch is CancellationError {} catch { words = []; failed = true } }
    }
}
/// One page exactly as printed. No colour is ever put on the words: what needs saying is said in the margin.
struct Leaf: View {
    let n: Int, max: CGFloat, notes: [J], span: Span?, point: Ref3?, onNotes: (([J]) -> Void)?, tap: ((Word) -> Void)?
    @State private var page: QPage?
    @State private var width: CGFloat = 0
    init(_ n: Int, max: CGFloat = 40, notes: [J] = [], span: Span? = nil, point: Ref3? = nil, onNotes: (([J]) -> Void)? = nil, tap: ((Word) -> Void)? = nil) { self.n = n; self.max = max; self.notes = notes; self.span = span; self.point = point; self.onNotes = onNotes; self.tap = tap }
    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { b in Color.clear.onAppear { width = b.size.width }.onChange(of: b.size.width) { _, v in width = v } }.frame(height: 0)
            if let p = page, p.n == n, width > 60 { let size = Swift.min(max, (width - 42) / Swift.max(p.em * 1.03, 11)); VStack(spacing: size * 0.16) { ForEach(p.rows) { row($0, size) }; Txt(ar(n), .small, Purple) } }
            else { ProgressView().tint(Purple).frame(maxWidth: .infinity).frame(height: Swift.max(300, width * 1.4)) }
        }.environment(\.layoutDirection, .rightToLeft).task(id: n) { while !Task.isCancelled { if let p = try? await Quran.page(n) { page = p; return }; try? await Task.sleep(for: .seconds(4)) } }
    }
    @ViewBuilder private func row(_ r: QRow, _ size: CGFloat) -> some View { if r.surah > 0 { SurahName(s: r.surah) } else if r.basmala { Basmala(size: size) } else { line(r, size) } }
    private func line(_ r: QRow, _ size: CGFloat) -> some View {
        let mine = notes.filter { k in r.words.contains { $0.s == k["s"].i && $0.a == k["a"].i && $0.w == k["w"].i } }
        let inside = span.map { x in r.words.contains { $0.s > 0 && $0.code >= x.from.code && $0.code <= x.to.code } } ?? false
        let here = point.map { p in r.words.contains { $0.s == p.s && $0.a == p.a && $0.w == p.w && !$0.end } } ?? false
        return HStack(spacing: 0) {
            Capsule().fill(inside ? Green : .clear).frame(width: 3).frame(width: 18, alignment: .leading)
            HStack(spacing: r.full ? 0 : size * 0.16) { ForEach(Array(r.words.enumerated()), id: \.offset) { i, w in if r.full && i > 0 { Spacer(minLength: 0) }; if let tap, !w.end { Glyph(w, size).contentShape(Rectangle()).onTapGesture { buzz(); tap(w) } } else { Glyph(w, size) } } }.frame(maxWidth: .infinity)
            margin(mine, here).frame(width: 24)
        }.fixedSize(horizontal: false, vertical: true)
    }
    @ViewBuilder private func margin(_ mine: [J], _ here: Bool) -> some View {
        if here { Icon("next", 20, Green, weight: 3.2) } else if !mine.isEmpty { let many = mine.count > 1; Button { onNotes?(mine) } label: { ZStack { Circle().fill(mine.allSatisfy { $0["done"].yes } ? Green : Purple); if many { Txt(ar(mine.count), .tiny, .white) } }.frame(width: many ? 20 : 11, height: many ? 20 : 11).frame(width: 24, height: 34).contentShape(Rectangle()) }.buttonStyle(.plain).disabled(onNotes == nil).accessibilityLabel("ملاحظة في هذا السطر") }
    }
}

// ───── Verses that resemble these ─────
struct TwinLink: View {
    let x: Span, chip: Bool
    @State private var list: [Twin] = []
    @State private var open = false
    init(_ x: Span, chip: Bool = false) { self.x = x; self.chip = chip }
    var body: some View {
        Group { if !list.isEmpty { let t = count(list.count, "فيه آيةٌ تتشابه", "فيه آيتان تتشابهان", "آيات تتشابه", "آيةً تتشابه"); if chip { Chip(t, icon: "copy") { open = true } } else { LinkBtn(t, "copy") { open = true } } } else { Color.clear.frame(width: 0, height: 0) } }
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
            if a.isEmpty || b.isEmpty { ProgressView().tint(Purple).frame(maxWidth: .infinity, minHeight: 90) } else { verse(t.at, a); verse(other, b); Sep(); differences(t.at, other) }
        }.task(id: [t.at, other]) { a = []; b = []; let p = (try? await Quran.words(Span(t.at, t.at))) ?? [], q = (try? await Quran.words(Span(other, other))) ?? []; a = p.filter { !$0.end }; b = q.filter { !$0.end } }
    }
    @ViewBuilder private func verse(_ r: Ref, _ w: [Word]) -> some View { HStack { Txt(name(r), .medium).frame(maxWidth: .infinity, alignment: .leading); Round("sound", "اسمعها", fill: Tint) { Recite.shared.play(Span(r, r), "tw\(r.code)") } }; Glyphs(w, 25) }
    @ViewBuilder private func differences(_ p: Ref, _ q: Ref) -> some View {
        let d = Quran.differ(a, b); Txt(d.isEmpty ? "لفظهما واحد، فاعرف ما بعد كلٍّ منهما" : "أين تختلفان", .medium)
        ForEach(Array(d.prefix(6).enumerated()), id: \.offset) { _, x in HStack(alignment: .top, spacing: 12) { part(p, x.0, Purple); part(q, x.1, Green) } }
    }
    private func part(_ r: Ref, _ w: [Word], _ c: Color) -> some View { VStack(alignment: .leading, spacing: 4) { Txt(SURAHS[r.s - 1], .caption, c); if w.isEmpty { Txt("بلا زيادة") } else { Glyphs(Array(w.prefix(9)), 23) } }.frame(maxWidth: .infinity, alignment: .leading) }
}

/// The whole mushaf as six hundred and four small squares: green where it was heard well.
struct MapGrid: View {
    let turns: [J], wird: Span?, open: (Int) -> Void
    init(_ turns: [J], _ wird: Span?, open: @escaping (Int) -> Void) { self.turns = turns; self.wird = wird; self.open = open }
    private var read: [Int: Int] { var m: [Int: Int] = [:]; for t in turns.reversed() { if let s = t["span"].span { for p in s.pages { m[p] = t["rating"].i > 0 ? t["rating"].i : m[p] ?? 3 } } }; return m }
    var body: some View {
        let m = read, w = wird?.pages
        VStack(alignment: .leading, spacing: 10) {
            Txt("\(pagesText(m.count)) قُرئت مع الشيخ من ٦٠٤", .small)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 20), spacing: 3) {
                ForEach(1...604, id: \.self) { p in RoundedRectangle(cornerRadius: 3).fill(w?.contains(p) == true ? Purple : m[p].map { $0 >= 3 ? Green : Green.opacity(0.42) } ?? Tint).aspectRatio(0.8, contentMode: .fit).onTapGesture { buzz(); open(p) }.accessibilityLabel("صفحة \(ar(p))") }
            }
        }
    }
}

// ───── The mushaf screen: the reader's own ─────
struct MushafScreen: View {
    let student: String
    init(student: String = "") { self.student = student }
    /// The portion he memorises, before the lesson he studies.
    private func own(_ l: [J]) -> Span? { (l.filter { $0["kind"].s != "tafsir" } + l).compactMap { $0["portion"].span }.first }
    var body: some View {
        let s = Store.shared
        if s.me?.student == true { Load(s.home) { h in MushafBook(url: "/student/mushaf", mine: true, keep: true, wird: own(h["halaqat"].list)) } }
        else if !student.isEmpty { Load("/supervisor/students/\(student)") { d in MushafBook(url: "/supervisor/students/\(student)/mushaf", mine: false, keep: false, wird: own(d["places"].list)) } }
        else { MushafBook(url: nil, mine: true, keep: true, wird: nil) }
    }
}
private struct MushafBook: View {
    private enum Up: String, Identifiable { case place, map, save, notes; var id: String { rawValue } }
    let url: String?, mine: Bool, keep: Bool, wird: Span?
    @State private var n = 0
    @State private var up: Up?
    @State private var shown: [J] = []
    private var book: J? { url.flatMap { Store.shared.data[$0] } }
    var body: some View {
        VStack(spacing: 8) { bar; tools; pages }.padding(.top, 6).background(Ground).foregroundStyle(Purple)
            .task { if n == 0 { let last = keep ? UserDefaults.standard.integer(forKey: "page") : 0; n = last > 0 ? last : wird.map { pageOf($0.from) } ?? 1 }; jump(); if let url { await Store.shared.load(url) } }
            .onChange(of: Store.shared.page) { jump() }
            .onChange(of: n) { _, v in if keep && v > 0 { UserDefaults.standard.set(v, forKey: "page") }; Task { if v > 0 && v < 604 { _ = try? await Quran.page(v + 1) } } }
            .sheet(item: $up) { sheet($0) }
    }
    private func jump() { let p = Store.shared.page; if p > 0 { n = p; Store.shared.page = 0 } }
    private var bar: some View {
        let p = max(1, n)
        return HStack(spacing: 8) {
            Button { up = .place } label: { HStack { VStack(alignment: .leading, spacing: 0) { Txt(SURAHS[surahOf(p)], .medium); Txt("الجزء \(ar(juzOf(p))) · صفحة \(ar(p))", .caption) }.frame(maxWidth: .infinity, alignment: .leading); Icon("down", 17) }.padding(.horizontal, 15).padding(.vertical, 8).background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous)) }.buttonStyle(.plain)
            if url != nil { Round("map", "الخريطة") { up = .map } }; Round("save", "احفظ المصحف على جهازك") { up = .save }
        }.padding(.horizontal, 14)
    }
    private var tools: some View {
        let p = max(1, n), here = spanOfPages(p, p), last = book?["turns"].list.first { $0["span"].span?.pages.contains(p) == true }
        return Side {
            Listen(here, "page\(p)", "اسمعها"); TwinLink(here, chip: true).id(p)
            if wird?.pages.contains(p) == true { Pill(mine ? "وِردك" : "وِرده", Purple, .white, icon: "bookmark") }
            if let last { Pill("\(mine ? "قرأتَها" : "قرأها") \(day(last["at"].i))\(RATING[last["rating"].i].map { " · " + $0 } ?? "")", Wash, icon: "check") }
        }.padding(.horizontal, 14)
    }
    private var pages: some View {
        TabView(selection: $n) { ForEach(1...604, id: \.self) { p in ScrollView { Card(pad: 12) { Leaf(p, notes: book?["marks"].list ?? [], span: wird?.pages.contains(p) == true ? wird : nil, onNotes: url == nil ? nil : { shown = $0; up = .notes }) }.padding(10).frame(maxWidth: 720).frame(maxWidth: .infinity) }.tag(p) } }.tabViewStyle(.page(indexDisplayMode: .never))
    }
    @ViewBuilder private func sheet(_ u: Up) -> some View {
        switch u {
        case .place: PlaceSheetQ(now: max(1, n)) { n = $0; up = nil }
        case .map: SheetBox(mine ? "خريطتك في المصحف" : "خريطته في المصحف", "المس صفحةً لتفتحها") { MapGrid(book?["turns"].list ?? [], wird) { n = $0; up = nil } }
        case .save: SaveSheet(juz: juzOf(max(1, n)))
        case .notes: SheetBox("ملاحظات اللقاء", "على ما قُرئ في هذا السطر") { Rows(shown) { k in HStack(spacing: 14) { WordAt(k["s"].i, k["a"].i, k["w"].i, 36); VStack(alignment: .leading) { Txt(markLabel(k["kind"].s), .medium); Txt((k["at"].no ? "" : day(k["at"].i)) + (k["done"].yes ? " · أُتقنت" : ""), .caption) } }.padding(.vertical, 6) } }
        }
    }
}
private struct PlaceSheetQ: View {
    let now: Int, go: (Int) -> Void
    @State private var juz = false
    @State private var find = ""
    var body: some View {
        SheetBox("إلى أين؟") {
            Seg([(false, "السور"), (true, "الأجزاء")], juz) { juz = $0 }
            if juz { Tiles((1...30).map { ($0, ar($0)) }, 5, on: { $0 == juzOf(now) }) { go(JUZ_PAGE[$0 - 1]) } }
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
    @ObservationIgnored private var player: AVQueuePlayer?
    @ObservationIgnored private var list: [(file: String, title: String)] = []
    @ObservationIgnored private var items: [AVPlayerItem] = []
    @ObservationIgnored private var last: (Span, Int)?
    @ObservationIgnored private var watch: [NSKeyValueObservation] = []
    @ObservationIgnored private var hooks: [NSObjectProtocol] = []

    private init() {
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
    func play(_ x: Span, _ key: String, times: Int = 1) {
        if self.key == key { toggle(); return }
        let all = verses(x); guard let end = all.last else { return }
        list = times > 1 ? Array(repeating: end, count: times) : all; last = (x, times); self.key = key; begin(0)
    }
    /// While a meeting is open the sound belongs to the meeting: its session is left exactly as it is.
    private func session() { if Store.shared.live != nil { return }; let s = AVAudioSession.sharedInstance(); try? s.setCategory(.playback, mode: .spokenAudio); try? s.setActive(true) }
    private func begin(_ i: Int) {
        guard i >= 0, i < list.count else { return stop() }
        session(); player?.pause(); watch = []
        items = list[i...].map { AVPlayerItem(url: URL(string: "https://everyayah.com/data/\(Self.voices[voice].0)/\($0.file).mp3")!) }
        let p = AVQueuePlayer(items: Array(items.prefix(3))); player = p; at = i; label = list[i].title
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
        player?.pause(); player?.removeAllItems(); player = nil; watch = []; items = []; list = []; key = ""; label = ""; playing = false; at = 0; MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        if Store.shared.live == nil { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }
    func setVoice(_ i: Int) { voice = i; UserDefaults.standard.set(i, forKey: "voice"); if !key.isEmpty { begin(at) } }
    private func tellPhone() { MPNowPlayingInfoCenter.default().nowPlayingInfo = key.isEmpty ? nil : [MPMediaItemPropertyTitle: label, MPMediaItemPropertyArtist: Self.voices[voice].1, MPMediaItemPropertyAlbumTitle: "مقرأة الارتقاء", MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0] }
}
struct Listen: View {
    let x: Span, key: String, label: String
    @State private var open = false
    init(_ x: Span, _ key: String, _ label: String = "اسمعه") { self.x = x; self.key = key; self.label = label }
    var body: some View {
        let r = Recite.shared, mine = r.key == key
        HStack(spacing: 2) { Chip(mine ? r.label : label, mine, icon: mine ? (r.playing ? "pause" : "play") : "sound") { r.play(x, key) }; if mine { Round("more", "القارئ والتكرار", fill: .clear) { open = true } } }
            .sheet(isPresented: $open) { SheetBox("الصوت") { Tiles(Recite.voices.indices.map { ($0, Recite.voices[$0].1) }, 3, on: { $0 == r.voice }) { r.setVoice($0) }; Switch("أعد المقطع كلّما انتهى", on: r.loop) { r.loop = $0 }; Btn("أوقفه", .soft, icon: "stop") { r.stop(); open = false } } }
    }
}
