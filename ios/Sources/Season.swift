import SwiftUI

// ───── «حصاد الشهر»: what thirty days gathered, said one thing at a time, then a picture to share ─────
/// One page of it: what it is about, one number, and what that number means.
struct Leafpage: Identifiable {
    let id: String, n: Int, unit: String, sub: String, icon: String
    var bars: [Int] = []
    var lit = -1
}
/// The counted word alone, its number being drawn large above it.
private func unit(_ n: Int, _ one: String, _ two: String, _ few: String, _ many: String) -> String { n == 1 ? one : n == 2 ? two : (3...10).contains(n % 100) ? few : many }
private func weekdays(_ at: [Int]) -> (n: [Int], top: Int)? {
    if at.count < 3 { return nil }
    var n = [Int](repeating: 0, count: 7); for x in at { n[weekDay(x)] += 1 }
    var top = 0; for i in 1..<7 where n[i] > n[top] { top = i }
    if n.filter({ $0 == n[top] }).count > 1 { return nil } // two days alike: neither is «the most»
    return (n, top)
}
private func surahsIn(_ l: [Span]) -> String {
    let s: [Int] = Array(Set(l.map { $0.from.s })).sorted(by: >)
    if s.isEmpty { return "" }
    if s.count == 1 { return "كلّها من سورة " + SURAHS[s[0] - 1] }
    if s.count <= 4 { return (s.count == 2 ? "من سورتي " : "من سور ") + s.map { SURAHS[$0 - 1] }.joined(separator: " و") }
    return "من " + count(s.count, "سورة", "سورتين", "سور", "سورة")
}
private func ayat(_ l: [Span]) -> Int { var n = 0; for x in l { n += x.count }; return n }
@MainActor func studentSeason(_ days: J?, _ turns: [J], _ now: Int) -> [Leafpage] {
    let since: Int = now - 30 * DAY, d: [J] = (days?["days"].list ?? []).filter { $0["day"].i * DAY > since }
    let l: [J] = turns.filter { $0["at"].i > since && $0["kind"].s != "tafsir" }, spans: [Span] = l.compactMap { $0["span"].span }
    let met: Int = d.filter { $0["met"].yes }.count, a: Int = ayat(spans), top: Int = l.filter { $0["rating"].i == 4 }.count
    var out: [Leafpage] = []
    if !d.isEmpty {
        let long: String = "وأطول تواصلٍ " + count(best(d.map { $0["day"].i }), "يومٌ واحد", "يومان", "أيّام", "يومًا")
        let with: String = met > 0 ? "منها " + meetingsText(met) + " مع " + g("شيخك", "معلّمتك") + "، " : ""
        out.append(Leafpage(id: "ثلاثون يومًا", n: d.count, unit: unit(d.count, "يومٌ مع القرآن", "يومان مع القرآن", "أيّامٍ مع القرآن", "يومًا مع القرآن"), sub: with + long, icon: "flame"))
    }
    if a > 0 { out.append(Leafpage(id: g("قرأت على شيخك", "قرأتِ على معلّمتك"), n: a, unit: unit(a, "آية", "آيتان", "آيات", "آية"), sub: surahsIn(spans), icon: "mushaf")) }
    if let w = weekdays(d.map { $0["day"].i * DAY + 9 * HOUR }) { out.append(Leafpage(id: "أكثر أيّامك", n: w.n[w.top], unit: "", sub: g("فاجعله يومًا لا يفوتك", "فاجعليه يومًا لا يفوتكِ"), icon: "calendar", bars: w.n, lit: w.top)) }
    if top > 0 { out.append(Leafpage(id: "تقدير «ممتاز»", n: top, unit: unit(top, "مرّةً واحدة", "مرّتين", "مرّات", "مرّةً"), sub: "من " + count(l.count, "تلاوةٍ واحدة", "تلاوتين", "تلاوات", "تلاوة") + " هذا الشهر", icon: "star")) }
    var marks = 0, fixed = 0
    for t in l { for m in t["marks"].list { marks += 1; if m["done"].yes { fixed += 1 } } }
    if fixed > 0 { out.append(Leafpage(id: "كلماتٌ أصلحتها", n: fixed, unit: unit(fixed, "كلمة", "كلمتان", "كلمات", "كلمة"), sub: "ثبتت بعد أن أخطأت فيها" + (marks > fixed ? "، وبقيت " + ar(marks - fixed) : ""), icon: "check")) }
    return out
}
@MainActor func sheikhSeason(_ log: [J], _ s: J, _ now: Int) -> [Leafpage] {
    let since: Int = now - 30 * DAY, l: [J] = log.filter { $0["at"].i > since }
    let n: Int = s["meetings"].i, hours: Int = Int((s["spent"].f / Double(HOUR)).rounded())
    var spans: [Span] = []; for m in l { for t in m["turns"].list { if let x = t["span"].span { spans.append(x) } } }
    let a: Int = ayat(spans)
    var out: [Leafpage] = []
    if n > 0 {
        let long: String = hours > 0 ? "، في نحو " + count(hours, "ساعة", "ساعتين", "ساعات", "ساعةً") : ""
        out.append(Leafpage(id: "هذا الشهر", n: n, unit: unit(n, "لقاءٌ عقدته", "لقاءان عقدتهما", "لقاءاتٍ عقدتها", "لقاءً عقدته"), sub: "مع " + count(s["students"].i, g("طالبٍ واحد", "طالبةٍ واحدة"), g("طالبين", "طالبتين"), g("طلاب", "طالبات"), g("طالبًا", "طالبةً")) + long, icon: "live"))
    }
    if a > 0 { out.append(Leafpage(id: "سمعت من كتاب الله", n: a, unit: unit(a, "آية", "آيتين", "آيات", "آية"), sub: surahsIn(spans), icon: "ear")) }
    if let w = weekdays(l.map { $0["at"].i }) { out.append(Leafpage(id: "أكثر أيّامك عطاءً", n: w.n[w.top], unit: "", sub: "بتوقيت عمّان", icon: "calendar", bars: w.n, lit: w.top)) }
    var came: [String: Int] = [:]; for m in l where m["present"].yes { came[m["student"]["name"].s, default: 0] += 1 }
    if let x = came.filter({ !$0.key.isEmpty }).max(by: { $0.value < $1.value }), x.value > 1 { out.append(Leafpage(id: g("أكثرهم حضورًا", "أكثرهنّ حضورًا"), n: x.value, unit: unit(x.value, "لقاء", "لقاءان", "لقاءات", "لقاءً"), sub: x.key, icon: "heart")) }
    return out
}

struct SeasonScreen: View {
    /// The whole month: the server answers a page at a time, and is asked again until the thirty days are complete.
    @State private var all: [J]?
    private var key: String { student ? "turns" : "log" }
    private var student: Bool { Store.shared.me?.student == true }
    private var url: String { student ? "/student/turns" : "/supervisor/log" }
    private let days = "/student/days"
    var body: some View {
        Group {
            if let all { book(all) } else { Page(url) { Load(url) { _ in Wait() } } }
        }.task { if student { await Store.shared.load(days) }; await Store.shared.load(url) }
            .task(id: Store.shared.data[url] != nil) { await gather() }
    }
    private func gather() async {
        guard all == nil, let d = Store.shared.data[url] else { return }
        if student && Store.shared.data[days] == nil { await Store.shared.load(days) }
        var l: [J] = d[key].list, more: Bool = d["more"].yes; let since: Int = nowMs() - 30 * DAY
        while more, let last = l.last, last["at"].i > since { guard let r = try? await Api.get(url + "?before=\(last["at"].i)"), !r[key].list.isEmpty else { break }; l += r[key].list; more = r["more"].yes }
        if !Task.isCancelled { all = l }
    }
    @ViewBuilder private func book(_ d: [J]) -> some View {
        let l: [Leafpage] = student ? studentSeason(Store.shared.data[days], d, nowMs()) : sheikhSeason(d, Store.shared.data[url]?["sum"] ?? J(nil), nowMs())
        if l.isEmpty { Page(url) { Card { Nothing("spark", "حصادك يبدأ من أوّل لقاء", "بعد أيّامٍ من العمل ترى هنا ما جمعته في شهرك.") } } } else { SeasonBook(l: l) }
    }
}
private struct SeasonBook: View {
    let l: [Leafpage]
    @State private var at = 0
    /// How much of this page's time has gone, of one.
    @State private var gone: Double = 0
    /// Falls back by itself, even when the phone takes the touch away.
    @GestureState private var held = false
    @State private var since: Date?
    private var last: Bool { at >= l.count }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        ZStack(alignment: .top) {
            DeepBack().clipShape(shape).soft(36, a: 0.4)
            if !last { touch }
            ZStack { if last { SeasonEnd(l: l) { at = 0; gone = 0 } } else { SeasonPage(p: l[at]).allowsHitTesting(false) } }
                .id(at).transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 46)), removal: .opacity))
                .padding(.horizontal, 24).padding(.top, 44).padding(.bottom, 24).frame(maxWidth: .infinity, maxHeight: .infinity)
            bars.padding(.horizontal, 20).padding(.top, 17)
        }
        .foregroundStyle(.white).frame(maxWidth: 620).padding(.horizontal, 14).padding(.top, 4).padding(.bottom, 16)
        .task(id: at) { await run() }
    }
    private func run() async { gone = 0; while !last && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(50)); if held { continue }; gone += 0.05 / 6.5; if gone >= 1 { move(1); return } } }
    private func move(_ by: Int) { let n = min(l.count, max(0, at + by)); if n != at { withAnimation(.easeOut(duration: 0.45)) { at = n } } }
    /// The right third goes back, the rest goes on; a finger that rests holds the page.
    private var touch: some View {
        GeometryReader { b in
            Color.clear.contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).updating($held) { _, s, _ in s = true }.onChanged { _ in if since == nil { since = Date() } }.onEnded { v in
                    let brief: Bool = Date().timeIntervalSince(since ?? .distantPast) < 0.4; since = nil // a finger that rested only wanted to read
                    if brief && abs(v.translation.width) < 12 && abs(v.translation.height) < 12 { buzz(); move(v.startLocation.x > b.size.width * 0.66 ? -1 : 1) }
                })
        }.environment(\.layoutDirection, .leftToRight).accessibilityLabel("الصفحة التالية").accessibilityAction { move(1) }
    }
    private func fill(_ i: Int) -> Double { i < at || last ? 1 : i == at ? min(1, gone) : 0 }
    private var bars: some View {
        HStack(spacing: 6) { ForEach(0...l.count, id: \.self) { i in Capsule().fill(Color.white.opacity(0.22)).overlay(alignment: .leading) { GeometryReader { b in Capsule().fill(Tones.pale).frame(width: b.size.width * CGFloat(fill(i))) } }.frame(height: 4) } }
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}
private struct SeasonPage: View {
    let p: Leafpage
    private let plex = "IBMPlexSansArabic-Bold"
    var body: some View {
        VStack(spacing: 10) {
            Icon(p.icon, 38, Tones.pale, weight: 1.7).frame(width: 78, height: 78).background(Color.white.opacity(0.13), in: Circle())
            Txt(p.id, .title, .white, center: true)
            if p.bars.isEmpty { number } else { days }
            Txt(p.sub, .large, .white, center: true)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private var number: some View {
        ZStack {
            Rays()
            VStack(spacing: 0) { Text(ar(p.n)).font(.custom(plex, fixedSize: p.n > 999 ? 58 : 84)).lineLimit(1); Txt(p.unit, .title, Tones.pale, center: true) }
        }.frame(width: 272, height: 272)
    }
    private var days: some View {
        let top: Int = max(1, p.bars.max() ?? 1)
        return VStack(spacing: 14) {
            Text(DAYS[max(0, p.lit)]).font(.custom(plex, fixedSize: 52)).lineLimit(1).minimumScaleFactor(0.6)
            HStack(alignment: .bottom, spacing: 8) { ForEach(p.bars.indices, id: \.self) { i in bar(i, 8 + 88 * CGFloat(p.bars[i]) / CGFloat(top)) } }.frame(height: 130, alignment: .bottom)
        }
    }
    private func bar(_ i: Int, _ h: CGFloat) -> some View {
        VStack(spacing: 5) { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(i == p.lit ? Tones.mint : Color.white.opacity(0.2)).frame(height: h); Txt(String(short(DAYS[i]).prefix(5)), .tiny, .white, lines: 1).minimumScaleFactor(0.7) }.frame(maxWidth: .infinity)
    }
}
/// The voice of the landing, closed into a ring around what was gathered.
private struct Rays: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var born = Date()
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calm)) { t in
            let x: Double = calm ? 9 : t.date.timeIntervalSince(born)
            Canvas { c, s in draw(c, s, x) }
        }.environment(\.layoutDirection, .leftToRight).accessibilityHidden(true)
    }
    private func draw(_ c: GraphicsContext, _ z: CGSize, _ t: Double) {
        let n = 84, d: Double = Double(min(z.width, z.height)), r: Double = d * 0.42, shown: Double = min(1, t / 1.3)
        for i in 0..<n {
            let u: Double = Double(i) / Double(n); if u > shown { break }
            let g: Double = -Double.pi * (0.5 + 2 * u)
            let a: Double = sin(u * 6 * Double.pi + t * 1.1) * 0.5 + 0.5, b: Double = sin(u * 10 * Double.pi - t * 0.7) * 0.35 + 0.65
            let v: Double = a * b, h: Double = d * (0.012 + 0.05 * v)
            var p = Path()
            p.move(to: CGPoint(x: Double(z.width) / 2 + cos(g) * (r - h), y: Double(z.height) / 2 + sin(g) * (r - h)))
            p.addLine(to: CGPoint(x: Double(z.width) / 2 + cos(g) * (r + h), y: Double(z.height) / 2 + sin(g) * (r + h)))
            c.stroke(p, with: .color(v > 0.55 ? Tones.pale : Color.white.opacity(0.34)), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
        }
    }
}
private struct SeasonEnd: View {
    let l: [Leafpage], again: () -> Void
    private var me: Me? { Store.shared.me }
    private func paper(_ round: CGFloat) -> SeasonPaper { SeasonPaper(name: me?.name ?? "", student: me?.student == true, l: Array(l.filter { $0.bars.isEmpty }.prefix(4)), round: round) }
    var body: some View {
        ScrollView { VStack(spacing: 14) {
            paper(30)
            Btn("شاركها صورةً", .go, icon: "send", act: send)
            Btn("من أوّلها", .light, icon: "refresh", small: true, act: again)
        }.frame(maxWidth: .infinity) }.scrollBounceBehavior(.basedOnSize).defaultScrollAnchor(.center)
    }
    private func send() {
        let r = ImageRenderer(content: paper(0).frame(width: 380).environment(\.layoutDirection, .rightToLeft)); r.scale = 3
        guard let i = r.uiImage, let top = frontController() else { Store.shared.tell("تعذّرت المشاركة.", true); return }
        let a = UIActivityViewController(activityItems: [i], applicationActivities: nil)
        a.popoverPresentationController?.sourceView = top.view
        a.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
        top.present(a, animated: true)
    }
}
private struct SeasonPaper: View {
    let name: String, student: Bool, l: [Leafpage], round: CGFloat
    private let night = Color(.sRGB, red: 0.235, green: 0.192, blue: 0.498)
    var body: some View {
        VStack(spacing: 13) {
            Txt("مقرأة الارتقاء", .label, Tones.pale); Txt(student ? name : "حصاد " + name, .headlineM, .white, center: true); Txt("ثلاثون يومًا حتى " + dayMonth(nowMs()), .body, .white)
            ForEach(l) { p in
                HStack(spacing: 11) { Icon(p.icon, 22, Tones.pale); Txt(p.id, .small, .white).frame(maxWidth: .infinity, alignment: .leading); Txt(ar(p.n), .title, .white) }
                    .padding(.horizontal, 14).padding(.vertical, 9).background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            Txt(student ? "اللهم اجعل القرآن ربيع قلوبنا" : "نفع الله بك وبمن علّمت", .small, Tones.pale, center: true)
        }.padding(.horizontal, 20).padding(.vertical, 22).frame(maxWidth: .infinity).background(night, in: RoundedRectangle(cornerRadius: round, style: .continuous))
    }
}
struct SeasonLine: View { var body: some View { Line("حصاد الشهر", "ما جمعته في ثلاثين يومًا", act: { Store.shared.go("/app/season") }) } }

// ───── «عهد الأسبوع»: how many days he promises himself. It is kept even when one day slips ─────
/// How many days of this week he worked, and how many he promised; no promise is nothing. The week begins on Sunday.
func pactOf(_ week: [J]) -> (n: Int, days: Int) {
    let today: Int = max(week.last?["day"].i ?? 0, amman(nowMs())), from: Int = today - ((today + 4) % 7 + 7) % 7
    return (week.filter { $0["on"].yes && $0["day"].i >= from }.count, UserDefaults.standard.integer(forKey: "pact"))
}
/// His promise for the week and the week itself, one thing: seven seats from Sunday, and what is left.
struct PactCard: View {
    let week: [J]
    @State private var days = UserDefaults.standard.integer(forKey: "pact")
    @State private var edit = false
    /// Its week begins on Sunday, as the calendar's does.
    private var today: Int { max(week.last?["day"].i ?? 0, amman(Store.shared.tick)) } // what was kept may be yesterday's
    private var dow: Int { ((today + 4) % 7 + 7) % 7 }
    private var n: Int { pactOf(week).n }
    private var can: Int { 6 - dow + (week.contains { $0["day"].i == today && $0["on"].yes } ? 0 : 1) }
    private var left: String {
        if n >= days { return "تقبّل الله منك، وثبّتك" }
        if days - n > can { return g("خذ ممّا بقي من الأسبوع ما استطعت، والأحد أسبوعٌ جديد", "خذي ممّا بقي من الأسبوع ما استطعتِ، والأحد أسبوعٌ جديد") }
        return "بقي " + count(days - n, "يومٌ واحد", "يومان", "أيّام", "يومًا") + "، وإن فاتك يومٌ فبعده آخر"
    }
    private var seats: [DaySeat] {
        let on: Set<Int> = Set(week.filter { $0["on"].yes }.map { $0["day"].i }), from: Int = today - dow
        return (0..<7).map { (i: Int) -> DaySeat in DaySeat(id: from + i, on: on.contains(from + i), name: short(DAYS[i]), now: i == dow) }
    }
    private var title: String {
        if days == 0 { return g("كم يومًا تعمل فيه؟", "كم يومًا تعملين فيه؟") }
        return n >= days ? g("وفيت بعهد أسبوعك", "وفيتِ بعهد أسبوعك") : "عهدك " + manyOf(days, "يومٌ واحد", "يومان", "أيّام", "يومًا")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Heading(title, days == 0 || edit ? "" : g("غيّره", "غيّريه")) { withAnimation { edit = true } }
            if days == 0 || edit { Tiles((3...7).map { ($0, ar($0)) }, 5, on: { $0 == days }) { days = $0; UserDefaults.standard.set($0, forKey: "pact"); withAnimation { edit = false } } }
            DaySeats(l: seats)
            Words(days == 0 ? "عهدٌ لأسبوعك، والقليل الدائم خير" : left, 14, .regular)
        }
    }
}
