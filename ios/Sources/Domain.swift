import Foundation

// ───── What the server answers, read without a type for every screen ─────
struct J {
    let v: Any?
    init(_ v: Any?) { self.v = v is NSNull ? nil : v }
    subscript(k: String) -> J { J((v as? [String: Any])?[k]) }
    subscript(i: Int) -> J { let a = v as? [Any]; return J(a != nil && i < a!.count ? a![i] : nil) }
    var no: Bool { v == nil }
    var yes: Bool { if let n = v as? NSNumber { return n.doubleValue != 0 }; if let s = v as? String { return !s.isEmpty }; return v != nil }
    var s: String { if let s = v as? String { return s }; if let n = v as? NSNumber { return n.stringValue }; return "" }
    var i: Int { (v as? NSNumber)?.intValue ?? 0 }
    var f: Double { (v as? NSNumber)?.doubleValue ?? 0 }
    var list: [J] { (v as? [Any])?.map { J($0) } ?? [] }
    var orNil: J? { no ? nil : self }
    var span: Span? { self["from"].no ? nil : Span(self["from"].ref, self["to"].ref) }
    var ref: Ref { Ref(self["s"].i, self["a"].i) }
    var times: [Time] { list.map { Time(d: $0["d"].i, m: $0["m"].i) } }
}
struct Item: Identifiable { let id: String; let j: J; init(_ j: J, _ k: String = "id") { self.j = j; id = j[k].s } }

struct Ref: Hashable { let s: Int, a: Int; init(_ s: Int, _ a: Int) { self.s = s; self.a = a }; var code: Int { s * 1000 + a }; var index: Int { before[s - 1] + a - 1 } }
struct Span: Hashable, Identifiable { var from: Ref, to: Ref; init(_ f: Ref, _ t: Ref) { from = f; to = t }; init(_ s: Int, _ a: Int, _ t: Int, _ b: Int) { from = Ref(s, a); to = Ref(t, b) }; var id: String { "\(from.code)-\(to.code)" }; var count: Int { to.index - from.index + 1 }; var pages: ClosedRange<Int> { pageOf(from)...max(pageOf(from), pageOf(to)) } }
struct Time: Hashable { let d: Int, m: Int }
private let before: [Int] = AYAT.reduce(into: [0]) { $0.append($0.last! + $1) }
func pageOf(_ r: Ref) -> Int { var lo = 0, hi = 603; while lo < hi { let m = (lo + hi + 1) / 2; if PAGE_START[m] <= r.code { lo = m } else { hi = m - 1 } }; return lo + 1 }
func juzOf(_ p: Int) -> Int { (JUZ_PAGE.lastIndex { $0 <= p } ?? 0) + 1 }
func surahOf(_ p: Int) -> Int { SURAH_PAGE.lastIndex { $0 <= p } ?? 0 }
func refAt(_ i: Int) -> Ref { var s = 1; while s < 114 && before[s] <= i { s += 1 }; return Ref(s, i - before[s - 1] + 1) }
func spanOfPages(_ a: Int, _ b: Int) -> Span { let f = PAGE_START[a - 1], from = Ref(f / 1000, f % 1000); if b >= 604 { return Span(from, Ref(114, 6)) }; let n = PAGE_START[b]; return Span(from, refAt(Ref(n / 1000, n % 1000).index - 1)) }
func nextSpan(_ x: Span, back: Bool = false) -> Span? {
    let size = max(1, x.count), end = x.to; let from: Ref
    if end.a < AYAT[end.s - 1] { from = Ref(end.s, end.a + 1) } else if back { if x.from.s == 1 { return nil }; from = Ref(x.from.s - 1, 1) } else { if end.s == 114 { return nil }; from = Ref(end.s + 1, 1) }
    let last = AYAT[from.s - 1]; var to = min(last, from.a + size - 1); if last - to <= 3 { to = last }
    return Span(from, Ref(from.s, to))
}
/// Places to be asked from, inside one passage.
func quizFrom(_ x: Span, _ n: Int) -> [Span] {
    guard x.to.index > x.from.index else { return [] }
    var used = Set<Int>(), out: [Span] = []
    for i in (x.from.index..<x.to.index).filter({ let r = refAt($0); return r.a < AYAT[r.s - 1] }).shuffled() {
        if out.count >= n { break }; if used.contains(i) || used.contains(i - 1) || used.contains(i + 1) { continue }; used.insert(i)
        var e = i + 1; while e < i + 4 && e + 1 <= x.to.index && refAt(e + 1).s == refAt(i).s { e += 1 }; out.append(Span(refAt(i), refAt(e)))
    }
    return out
}

struct Kind { let key, label, meet, sheikh, about, icon: String; let criteria: [String]; let counts, recite: Bool; let how: String; let review: Bool }
let KINDS: [Kind] = [
    Kind(key: "hifz", label: "الحفظ والضبط", meet: "لقاء حفظٍ وضبط", sheikh: "شيخ الحفظ والضبط", about: "تسميعٌ وتصحيح: وِردٌ جديد ومراجعةُ القديم، والأخطاء تُعدّ باللمس.", icon: "mushaf", criteria: ["الضبط", "التجويد", "الطلاقة"], counts: true, recite: true, how: "كيف كانت قراءة", review: true),
    Kind(key: "ijazah", label: "الإسناد", meet: "لقاء إسناد", sheikh: "شيخ الإسناد", about: "ختمةٌ كاملة على شيخٍ مُسنِد، يُحسب ما عُرض منها حتى تُكتب الإجازة بسندها.", icon: "star", criteria: ["الإتقان", "التجويد", "الأداء"], counts: true, recite: true, how: "كيف كان عرض", review: false),
    Kind(key: "tafsir", label: "التفسير", meet: "لقاء تفسير", sheikh: "شيخ التفسير", about: "مدارسةٌ لمعاني الآيات مع شيخها، وفوائد تبقى في دفتر الطالب.", icon: "talk", criteria: ["فهم المعاني", "الاستنباط"], counts: false, recite: false, how: "كيف كان فهم", review: false),
]
func kind(_ k: String) -> Kind { KINDS.first { $0.key == k } ?? KINDS[0] }
func kindsOf(_ s: String) -> [Kind] { s.split(separator: ",").compactMap { k in KINDS.first { $0.key == k } } }
let RATING = [4: "ممتاز", 3: "جيّد جدًّا", 2: "جيّد", 1: "يُعيد"], LEVEL = [3: "أتقن", 2: "قارب", 1: "يعيد"], QUIZ_GRADE = [2: "أتمّه", 1: "تعثّر", 0: "لم يذكره"], SOUND = [3: "واضح", 2: "يتقطّع", 1: "لا يُسمع"]
let RATES: [(Int, String)] = [4, 3, 2, 1].map { ($0, RATING[$0]!) }
let CHEERS = ["أحسنت", "ما شاء الله", "بارك الله فيك", "أنصت معي"], SIGNS = ["لا أسمع الصوت", "أعد من فضلك", "أستأذن دقائق", "عندي سؤال"]
let DAYS = ["الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"], LENGTHS = [15, 20, 30, 45, 60]
let PARTS: [(String, String)] = [("any", "أيّ وقت"), ("morning", "صباحًا"), ("noon", "ظهرًا وعصرًا"), ("evening", "مساءً")]
func short(_ d: String) -> String { d.hasPrefix("ال") ? String(d.dropFirst(2)) : d }
func audience(_ g: String, _ child: Bool) -> String { g == "m" ? (child ? "فتيان" : "رجال") : (child ? "فتيات" : "نساء") }
struct MarkKind { let code, group, label, about: String }
let MARKS: [MarkKind] = [
    .init(code: "k.madd", group: "التجويد", label: "المدّ", about: "إطالة الصوت بحرف المدّ: حركتان في الطبيعيّ، ويزيد إن جاء بعده همزٌ أو سكون."),
    .init(code: "k.ghunna", group: "التجويد", label: "الغنّة", about: "صوتٌ يخرج من الخيشوم، يلازم النون والميم، ويبقى حركتين إذا شُدّدتا."),
    .init(code: "k.idgham", group: "التجويد", label: "الإدغام", about: "تدخل النون الساكنة أو التنوين في الحرف بعدها فيُنطق مشدّدًا. وحروفه مجموعةٌ في «يرملون»، بلا غنّةٍ في اللام والراء."),
    .init(code: "k.ikhfa", group: "التجويد", label: "الإخفاء", about: "تُنطق النون الساكنة أو التنوين بين الإظهار والإدغام، مع غنّةٍ بقدر حركتين، عند خمسة عشر حرفًا."),
    .init(code: "k.qalqala", group: "التجويد", label: "القلقلة", about: "نبرةٌ تُسمع في الحرف إذا سكن، ولا تُميله إلى حركة. وحروفها مجموعةٌ في «قطب جد»."),
    .init(code: "k.tafkhim", group: "التجويد", label: "التفخيم والترقيق", about: "التفخيم أن يمتلئ الفم بصدى الحرف، وحروفه الدائمة في «خصّ ضغط قظ». والترقيق ضدّه."),
    .init(code: "k.makhraj", group: "التجويد", label: "المخرج", about: "الموضع الذي يخرج منه الحرف. لتعرفه أدخل عليه همزةً وسكّنه، فحيث انقطع الصوت فهو مخرجه."),
    .init(code: "j.haraka", group: "لحنٌ جليّ", label: "تغيير حركة", about: "تغيير الحركة لحنٌ جليّ، وقد يغيّر المعنى. اقرأ الكلمة ببطءٍ حرفًا حرفًا كما ضُبطت."),
    .init(code: "j.harf", group: "لحنٌ جليّ", label: "تغيير حرف", about: "إبدال حرفٍ بحرفٍ لحنٌ جليّ. انطق الحرف وحده ساكنًا بعد همزة، ثم ضعه في كلمته."),
    .init(code: "h.forget", group: "الحفظ", label: "نسيان", about: "اقرأ الآية التي قبلها ثم هي، حتى يستدعي آخرُ الأولى أوّلَ الثانية."),
    .init(code: "h.swap", group: "الحفظ", label: "إبدال كلمة", about: "قارن الكلمة بالتي قلتها مكانها، واقرأ الآية نظرًا ثلاثًا وعينك على موضعها من السطر."),
    .init(code: "h.drop", group: "الحفظ", label: "إسقاط", about: "عُدّ كلمات الجملة وأنت تقرؤها نظرًا، ثم قلها من حفظك بعددها."),
    .init(code: "h.waver", group: "الحفظ", label: "تردّد", about: "التردّد أوّل النسيان: كرّر الآية عشرًا متّصلةً بما بعدها."),
    .init(code: "h.fath", group: "الحفظ", label: "فُتح عليه", about: "اكشف أوّل كلمةٍ بعد موضع وقوفك، وكرّر الوصل بينهما حتى لا تحتاج إلى من يفتح عليك."),
    .init(code: "h.twin", group: "الحفظ", label: "خلطها بمتشابه", about: "افتح الآية التي تشبهها، واعرف الكلمة التي تفترقان عندها، واربطها باسم سورتها."),
    .init(code: "w.waqf", group: "الوقف", label: "الوقف والابتداء", about: "تقف حيث يتمّ المعنى، وتبتدئ بما يستقيم به الكلام. وعلامات المصحف تدلّك."),
]
func markLabel(_ c: String) -> String { MARKS.first { $0.code == c }?.label ?? "" }
func markAbout(_ c: String) -> String { MARKS.first { $0.code == c }?.about ?? "" }

// ───── Words and numbers ─────
func ar(_ x: Any) -> String { let t = x is Double ? "\(x)".replacingOccurrences(of: ".", with: "٫") : "\(x)"; return String(t.map { c in c.isASCII && c.isNumber ? Character(UnicodeScalar(0x660 + UInt32(c.wholeNumberValue!))!) : c }) }
func count(_ n: Int, _ one: String, _ two: String, _ few: String, _ many: String) -> String { n == 1 ? one : n == 2 ? two : (3...10).contains(n % 100) ? "\(ar(n)) \(few)" : "\(ar(n)) \(many)" }
func spanText(_ x: Span) -> String {
    let a = SURAHS[x.from.s - 1]
    if x.from.s == x.to.s { if x.from.a == 1 && x.to.a == AYAT[x.from.s - 1] { return "سورة \(a)" }; return x.from.a == x.to.a ? "\(a)، الآية \(ar(x.from.a))" : "\(a) \(ar(x.from.a))\u{2060}–\u{2060}\(ar(x.to.a))" }
    return "\(a) \(ar(x.from.a)) – \(SURAHS[x.to.s - 1]) \(ar(x.to.a))"
}
func minutes(_ n: Int) -> String { count(n, "دقيقة", "دقيقتان", "دقائق", "دقيقة") }
func meetingsText(_ n: Int) -> String { n == 0 ? "لا لقاءات" : count(n, "لقاءٌ واحد", "لقاءان", "لقاءات", "لقاءً") }
/// `f`: they are with a sheikha.
func studentsText(_ n: Int, _ f: Bool = false) -> String { n == 0 ? "لا أحد بعد" : f ? count(n, "طالبةٌ واحدة", "طالبتان", "طالبات", "طالبةً") : count(n, "طالبٌ واحد", "طالبان", "طلاب", "طالبًا") }
/// Said of someone else, as `g` is said to the one who holds the phone.
func fem(_ f: Bool, _ him: String, _ her: String) -> String { f ? her : him }
func pagesText(_ n: Int) -> String { count(n, "صفحةٌ واحدة", "صفحتان", "صفحات", "صفحة") }
func initial(_ n: String) -> String { String(short(n.replacingOccurrences(of: "[\u{064B}-\u{0670}]", with: "", options: .regularExpression)).trimmingCharacters(in: .whitespaces).prefix(1)) }
func callName(_ n: String) -> String { let w = n.split(separator: " ").map(String.init); let pre: Set<String> = ["شيخ", "شيخة", "عبد", "أبو", "ابو", "أم", "ام", "نور", "سيف", "صلاح", "شمس", "ضياء", "عماد", "محيي", "تقي"]; return w.count > 1 && pre.contains(w[0]) ? w[0] + " " + w[1] : w.first ?? n }
func pct(_ a: Int, _ b: Int) -> Int { b == 0 ? 0 : a * 100 / b }

// ───── Time, in milliseconds as the server counts it. The student sees their own clock, the staff Amman's ─────
let MIN = 60_000, HOUR = 3_600_000, DAY = 86_400_000, AMMAN = 3 * HOUR
func nowMs() -> Int { Int(Date().timeIntervalSince1970 * 1000) }
enum Zone { static var amman = false; static var here: Int { TimeZone.current.secondsFromGMT() * 1000 }; static var abroad: Bool { here != AMMAN }; static var offset: Int { amman ? AMMAN : here }; static var zone: TimeZone { TimeZone(secondsFromGMT: offset / 1000)! } }
func floorDiv(_ a: Int, _ b: Int) -> Int { Int((Double(a) / Double(b)).rounded(.down)) }
func dayIndex(_ at: Int, _ o: Int = Zone.offset) -> Int { floorDiv(at + o, DAY) }
func weekDay(_ at: Int, _ o: Int = Zone.offset) -> Int { ((dayIndex(at, o) + 4) % 7 + 7) % 7 }
private func text(_ at: Int, _ f: String, _ cal: Calendar.Identifier = .gregorian, _ zone: TimeZone = Zone.zone) -> String { let d = DateFormatter(); d.calendar = Calendar(identifier: cal); d.locale = Locale(identifier: "ar_JO@numbers=arab"); d.timeZone = zone; d.dateFormat = f; return d.string(from: Date(timeIntervalSince1970: Double(at) / 1000)) }
func dayMonth(_ at: Int) -> String { text(at, "d MMMM") }
func fullDate(_ at: Int) -> String { text(at, "d MMMM y") }
func monthYear(_ at: Int) -> String { text(at, "MMMM y") }
/// What came twice, from the first page and from the one before it, is there once.
func eachOnce(_ l: [J]) -> [J] { var seen = Set<String>(); return l.filter { seen.insert($0["id"].s).inserted } }
func hijri(_ at: Int, year: Bool = false) -> String { text(at, year ? "d MMMM y" : "d MMMM", .islamicUmmAlQura) }
func dateNo(_ at: Int, _ zone: TimeZone = Zone.zone) -> String { text(at, "d", .gregorian, zone) }
func minutesClock(_ m: Int) -> String { let h = m / 60 % 12; return "\(ar(h == 0 ? 12 : h)):\(ar(String(format: "%02d", m % 60))) \(m < 720 ? "صباحًا" : m < 780 ? "ظهرًا" : "مساءً")" }
func clock(_ at: Int) -> String { minutesClock(((at + Zone.offset) % DAY + DAY) % DAY / MIN) }
func day(_ at: Int, _ now: Int = nowMs()) -> String { let d = dayIndex(at) - dayIndex(now); switch d { case 0: return "اليوم"; case 1: return "غدًا"; case -1: return "أمس"; case -2: return "أوّل أمس"; case 2...6: return DAYS[weekDay(at)]; default: return dayMonth(at) } }
/// The heading of a day gone by: when it is told by its date, by its name too.
func dayHead(_ at: Int, _ now: Int = nowMs()) -> String { let t: String = day(at, now); return t == dayMonth(at) ? DAYS[weekDay(at)] + " " + t : t }
func whenText(_ at: Int, _ now: Int = nowMs()) -> String { "\(day(at, now)) \(clock(at))" }
func until(_ at: Int, _ now: Int) -> String { let m = Int((Double(at - now) / Double(MIN)).rounded()); if m <= 0 { return "حان وقته" }; if m < 60 { return "بعد " + count(m, "دقيقة", "دقيقتين", "دقائق", "دقيقة") }; let h = Int((Double(m) / 60).rounded()); return h < 24 ? "بعد " + count(h, "ساعة", "ساعتين", "ساعات", "ساعة") : "" }
func stopwatch(_ ms: Int) -> String { let s = max(0, ms / 1000); return ar(s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)) }
func midnight(_ at: Int) -> Int { floorDiv(at + AMMAN, DAY) * DAY - AMMAN }
private func shift(_ t: [Time], _ by: Int) -> [Time] { t.map { let w = (($0.d * 1440 + $0.m + by) % 10080 + 10080) % 10080; return Time(d: w / 1440, m: w % 1440) } }
private var gap: Int { Zone.amman ? 0 : (Zone.here - AMMAN) / MIN }
func toHere(_ t: [Time]) -> [Time] { shift(t, gap) }
func toAmman(_ t: [Time]) -> [Time] { shift(t, -gap) }
func byTime(_ t: [Time]) -> [Time] { t.sorted { ($0.d, $0.m) < ($1.d, $1.m) } }
func timesText(_ t: [Time]) -> String { if t.isEmpty { return "لم تُحدَّد مواعيده" }; let l = byTime(t); var seen: [Int] = []; for x in l where !seen.contains(x.m) { seen.append(x.m) }; return seen.map { m in l.filter { $0.m == m }.map { DAYS[$0.d] }.joined(separator: " و") + " " + minutesClock(m) }.joined(separator: "، ") }

struct Meet: Identifiable { let h: J; let at: Int; let was: Int?; let extra: Bool; let state: String; let met: J?; let reason: String; var id: String { h["id"].s + "\(at)" }; var open: Bool { ["live", "late", "next"].contains(state) }; var who: String { let n = h["student"]["name"].s; return n.isEmpty ? h["name"].s : n } }
private func raw(_ h: J, _ from: Int, _ to: Int) -> [(at: Int, was: Int?, extra: Bool)] {
    let changes = h["changes"].list, leaves = h["leaves"].list, touched = Set(changes.map { $0["at"].i }), times = h["times"].times; var out: [(at: Int, was: Int?, extra: Bool)] = []
    func off(_ at: Int) -> Bool { leaves.contains { at >= $0["from"].i && at < $0["to"].i } }
    var d = midnight(from)
    while d < to { let w = weekDay(d, AMMAN); for t in times where t.d == w { let at = d + t.m * MIN; if at >= from && at < to && !touched.contains(at) && !off(at) { out.append((at, nil, false)) } }; d += DAY }
    for c in changes where !c["to"].no { let t = c["to"].i, a = c["at"].i; if t >= from && t < to && !off(t) { out.append((t, t == a ? nil : a, t == a)) } }
    return out.sorted { $0.at < $1.at }
}
func meetingsCount(_ h: J, _ from: Int, _ to: Int, _ sorry: [Int]) -> Int { raw(h, from, to).filter { !sorry.contains($0.at) }.count }
func agenda(_ pairs: [J], _ from: Int, _ to: Int, _ now: Int, _ met: [J] = [], _ excuses: [J] = []) -> [Meet] {
    var out: [Meet] = []
    for h in pairs {
        let id = h["id"].s, len = h["duration"].i * MIN, live = h["liveAt"].i, held = h["held"].i
        for m in raw(h, max(from, h["since"].i - HOUR), to) {
            func near(_ x: Int) -> Bool { x > m.at - 45 * MIN && x < m.at + len }
            let done = met.first { $0["halaqa"].s == id && near($0["at"].i) }, sorry = excuses.first { $0["halaqa"].s == id && $0["at"].i == m.at }; let state: String
            if live > 0 && near(live) { state = "live" } else if let d = done, !d["until"].no { state = d["came"].yes ? "done" : "away" } else if done == nil && held > 0 && near(held) { state = "done" } else if sorry != nil { state = "sorry" } else if m.at + len < now { state = "missed" } else { state = now > m.at + 3 * MIN ? "late" : "next" }
            out.append(Meet(h: h, at: m.at, was: m.was, extra: m.extra, state: state, met: done, reason: sorry?["reason"].s ?? ""))
        }
        for c in h["changes"].list where c["to"].no && c["at"].i >= from && c["at"].i < to { out.append(Meet(h: h, at: c["at"].i, was: nil, extra: false, state: "off", met: nil, reason: c["note"].s)) }
    }
    return out.sorted { $0.at < $1.at }
}
func upNext(_ l: [Meet]) -> Meet? { l.first { $0.state == "live" } ?? l.first { $0.state == "late" } ?? l.first { $0.state == "next" } }
/// What is free on a real day: the sheikh's windows, filled with meetings side by side around the taken ones.
func freeOn(_ d: Int, _ hours: [J], _ busy: [Meet], _ len: Int, _ from: Int, _ leaves: [J]) -> [Int] {
    let w = weekDay(d, AMMAN), taken = busy.filter { $0.state != "off" && $0.state != "sorry" && $0.at >= d && $0.at < d + DAY }.map { m -> (Int, Int) in let s = (m.at - d) / MIN; return (s, s + m.h["duration"].i) }; var out: [Int] = []
    for x in hours where x["d"].i == w { let a = x["a"].i, b = x["b"].i; var at = a; for (s, e) in taken.filter({ $0.1 > a && $0.0 < b }).sorted(by: { $0.0 < $1.0 }) + [(b, b)] { while at + len <= s { out.append(d + at * MIN); at += len }; at = max(at, (e + 4) / 5 * 5) } }
    return out.filter { at in at >= from && !leaves.contains { at >= $0["from"].i && at < $0["to"].i } }.sorted()
}
