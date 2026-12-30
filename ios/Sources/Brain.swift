import Foundation

// Everything here is plain thought: no screen, no network. The same rules, word for word, are in Brain.kt,
// and both must answer shared/cases.json alike. With Domain.swift and Tables.swift this file also compiles
// alone on Linux (.github/workflows/logic.yml), so it may use nothing from the other files.

// ───── Arabic as it is said, whatever way it was written ─────
private enum ArabicLetters {
    /// The letters of a text bare of every vowel, as numbers. NFD first, as in Kotlin; for Arabic it is done here by hand, since it runs often.
    static func bare(_ s: String) -> [UInt32] {
        var plainArabic = true
        for u in s.unicodeScalars {
            let v: UInt32 = u.value
            if v < 0x80 || (v >= 0x600 && v < 0x700) { continue }
            plainArabic = false
            break
        }
        let d: String = plainArabic ? s : s.decomposedStringWithCanonicalMapping
        var out: [UInt32] = []
        out.reserveCapacity(d.utf8.count)
        for u in d.unicodeScalars {
            let v: UInt32 = u.value
            switch v {
            case 0x0610...0x061A, 0x064B...0x065F, 0x0670, 0x06D6...0x06ED, 0x0640, 0x0621: continue
            case 0x0622, 0x0623, 0x0625, 0x0671: out.append(0x0627)
            case 0x0624: out.append(0x0648)
            case 0x0626, 0x0649: out.append(0x064A)
            case 0x06C0: out.append(0x06D5)
            case 0x06C2: out.append(0x06C1)
            case 0x06D3: out.append(0x06D2)
            default: out.append(v)
            }
        }
        return out
    }
    static func text(_ l: [UInt32]) -> String {
        var out = String.UnicodeScalarView()
        for v in l {
            if let u = Unicode.Scalar(v) { out.append(u) }
        }
        return String(out)
    }
    static func isDigit(_ v: UInt32) -> Bool {
        if v < 0x80 { return v >= 48 && v <= 57 }
        guard v <= 0xFFFF, let u = Unicode.Scalar(v) else { return false }
        return u.properties.generalCategory == .decimalNumber
    }
    static func isLetter(_ v: UInt32) -> Bool {
        if v < 0x80 { return (v >= 97 && v <= 122) || (v >= 65 && v <= 90) }
        if v >= 0x0620 && v <= 0x064A { return true }
        guard v <= 0xFFFF, let u = Unicode.Scalar(v) else { return false }
        switch u.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter: return true
        default: return false
        }
    }
    static func lower(_ v: UInt32) -> UInt32 {
        if v < 0x80 { return v >= 65 && v <= 90 ? v + 32 : v }
        if v >= 0x0600 && v < 0x0700 { return v }
        guard let u = Unicode.Scalar(v) else { return v }
        let m: [Unicode.Scalar] = Array(u.properties.lowercaseMapping.unicodeScalars)
        return m.count == 1 ? m[0].value : v
    }
}
/// The word as it is compared: no vowels, one alef, one yaa, no hamza (Kotlin's Quran.plain).
func plainWord(_ s: String) -> String { ArabicLetters.text(ArabicLetters.bare(s)) }

/// Letters only: no vowels, one alef, one haa, Western digits, single spaces.
func fold(_ s: String) -> String {
    let l: [UInt32] = ArabicLetters.bare(s)
    let space: UInt32 = 32
    var b: [UInt32] = []
    b.reserveCapacity(l.count)
    for i in 0..<l.count {
        let c: UInt32 = l[i]
        let end: UInt32 = b.last ?? space
        var x: UInt32 = space
        if c >= 0x0660 && c <= 0x0669 {
            x = c - 0x0660 + 48
        } else if c >= 0x06F0 && c <= 0x06F9 {
            x = c - 0x06F0 + 48
        } else if c == 0x0629 {
            x = 0x0647
        } else if ArabicLetters.isLetter(c) || ArabicLetters.isDigit(c) {
            x = ArabicLetters.lower(c)
        } else if c == 58 && end >= 48 && end <= 57 && i + 1 < l.count && ArabicLetters.isDigit(l[i + 1]) {
            x = 58 // the colon of an hour, between two numbers
        }
        if x != space || end != space { b.append(x) }
    }
    if let z = b.last, z == space { b.removeLast() }
    return ArabicLetters.text(b)
}
private func foldedSet(_ l: [String]) -> Set<String> {
    var out = Set<String>()
    for x in l { out.insert(fold(x)) }
    return out
}
private func cutPrefix(_ s: String, _ p: String) -> String { s.hasPrefix(p) ? String(s.dropFirst(p.count)) : s }
private func splitWords(_ s: String) -> [String] { s.split(separator: " ").map { String($0) } }
/// A whole number that Kotlin's Int could hold, or nothing.
private func wholeNumber(_ s: String) -> Int? {
    guard let n = Int(s), n >= 0, n <= 2_147_483_647 else { return nil }
    return n
}
/// «7:30» in minutes.
private func clockMinutes(_ s: String) -> Int? {
    let p: [String] = s.components(separatedBy: ":")
    guard p.count == 2, p[0].count == 1 || p[0].count == 2, p[1].count == 2 else { return nil }
    guard let a = wholeNumber(p[0]), let b = wholeNumber(p[1]) else { return nil }
    return a * 60 + b
}
/// Sorted by a number, those alike keeping their order.
private func rankedBy<T>(_ l: [T], _ by: (T) -> Int) -> [T] {
    var keyed: [(key: Int, place: Int)] = []
    for i in 0..<l.count { keyed.append((key: by(l[i]), place: i)) }
    keyed.sort { a, b in a.key == b.key ? a.place < b.place : a.key < b.key }
    return keyed.map { l[$0.place] }
}

/// The words the rules know, folded once.
private enum KnownWords {
    private static func table(_ m: [String: Int]) -> [String: Int] {
        var out: [String: Int] = [:]
        for (k, v) in m { out[fold(k)] = v }
        return out
    }
    static let num: [String: Int] = table([
        "واحد": 1, "واحده": 1, "احدي": 1, "احد": 1, "اثنين": 2, "اثنان": 2, "اثنتين": 2, "ثنتين": 2, "اتنين": 2,
        "ثلاث": 3, "ثلاثه": 3, "تلاته": 3, "تلات": 3, "اربع": 4, "اربعه": 4, "خمس": 5, "خمسه": 5, "ست": 6, "سته": 6,
        "سبع": 7, "سبعه": 7, "ثمان": 8, "ثماني": 8, "ثمانيه": 8, "تمانيه": 8, "تسع": 9, "تسعه": 9, "عشر": 10, "عشره": 10,
        "حداشر": 11, "احدعشر": 11, "اثناعشر": 12, "اطنعش": 12, "عشرين": 20, "عشرون": 20, "ثلاثين": 30, "ثلاثون": 30,
        "اربعين": 40, "اربعون": 40, "خمسين": 50, "خمسون": 50, "ستين": 60, "ستون": 60, "سبعين": 70, "سبعون": 70,
        "ثمانين": 80, "ثمانون": 80, "تسعين": 90, "تسعون": 90, "ميه": 100, "مائه": 100, "مئه": 100, "مه": 100,
    ])
    static let ord: [String: Int] = table([
        "الاول": 1, "الاولي": 1, "الواحده": 1, "الثاني": 2, "الثانيه": 2, "الثالث": 3, "الثالثه": 3, "الرابع": 4, "الرابعه": 4,
        "الخامس": 5, "الخامسه": 5, "السادس": 6, "السادسه": 6, "السابع": 7, "السابعه": 7, "الثامن": 8, "الثامنه": 8,
        "التاسع": 9, "التاسعه": 9, "العاشر": 10, "العاشره": 10, "العشرين": 20, "العشرون": 20, "الثلاثين": 30, "الثلاثون": 30,
    ])
    static let week: [String] = DAYS.map { fold($0) }
    static let am: Set<String> = foldedSet(["صباحًا", "الصبح", "فجرًا"])
    static let pm: Set<String> = foldedSet(["مساءً", "المساء", "ليلًا", "بالليل", "عصرًا", "ظهرًا"])
    /// Names that are also people's names, hours or days: taken for a surah only when «سورة» comes before them, or nothing else is meant.
    static let shared: Set<String> = foldedSet([
        "يوسف", "ابراهيم", "محمد", "مريم", "نوح", "هود", "يونس", "لقمان", "طه", "يس", "الجمعه", "العصر", "الفجر", "الليل",
        "الناس", "النور", "الفتح", "نصر", "النصر", "الشمس", "القمر", "الاحزاب",
    ])
    static let surahs: [String] = SURAHS.map { fold($0) }
    static let surahWords: [[String]] = surahs.map { splitWords($0) }
    static let aya: Set<String> = foldedSet(["آية", "الآية", "آيات", "الآيات"])
    static let titles: Set<String> = ["شيخ", "شيخه", "الشيخ", "الشيخه", "التجريبي", "التجريبيه"]
    static let openers: Set<String> = foldedSet(["الم", "المص", "الر", "المر", "كهيعص", "طه", "طسم", "طس", "يس", "ص", "حم", "عسق", "ق", "ن"])
}

/// The words of a sentence, numbers already read: «خمسة وعشرين» is 25, «الحادية عشرة» is 11.
private func saidWords(_ s: String) -> [String] {
    let w: [String] = splitWords(fold(s))
    var out: [String] = []
    var i = 0
    while i < w.count {
        let x: String = w[i]
        let next: String = i + 1 < w.count ? w[i + 1] : ""
        let ten: Bool = next.hasPrefix("عشر")
        if x == "الحاديه" || x == "الحادي" {
            out.append("11")
            i += (ten ? 2 : 1)
            continue
        }
        if let o = KnownWords.ord[x] {
            if ten && o < 10 {
                out.append(String(o + 10))
                i += 2
            } else {
                out.append("#" + String(o)) // an ordinal: the hour, or a juz, or only a word
                i += 1
            }
            continue
        }
        guard let n = KnownWords.num[x] else {
            out.append(x)
            i += 1
            continue
        }
        if n < 10 && ten && next.count <= 4 {
            out.append(String(n + 10))
            i += 2
            continue
        }
        if n < 10, next.hasPrefix("و"), let t = KnownWords.num[String(next.dropFirst(1))], t >= 20, t <= 90 {
            out.append(String(n + t))
            i += 2
            continue
        }
        out.append(String(n))
        i += 1
    }
    return out
}
/// One prefix off, never two: «اللقاء» is «لقاء», not «قاء».
private func withoutPrefix(_ w: String) -> String {
    let x: String = w.count > 3 ? cutPrefix(w, "و") : w
    let n: Int = x.count
    if n > 5 && x.hasPrefix("بال") { return String(x.dropFirst(3)) }
    if n > 3 && (x.hasPrefix("لل") || x.hasPrefix("ال")) { return String(x.dropFirst(2)) }
    if n > 3 && (x.hasPrefix("ل") || x.hasPrefix("ب")) { return String(x.dropFirst(1)) }
    return x
}

// ───── «قل ما تريد»: what one sentence asks for ─────
/// [kind] is what to do; the rest is what the sentence said, and only that. [day] and [last]: days from today, -1 when unsaid.
/// [minute] of the day, -1 when unsaid; [sure]: morning or evening was said.
struct Wish: Equatable {
    var kind: String
    var who: String = ""
    var day: Int = -1
    var last: Int = -1
    var minute: Int = -1
    var sure: Bool = false
    var span: Span? = nil
    var page: Int = 0
    var text: String = ""
}

/// One sentence read word by word: whose, which day, at what hour, which place in the mushaf.
private struct SentenceRead {
    let w: [String]
    let bares: [String]
    let known: Set<String>
    var used: [Bool]
    var who: String = ""
    var day: Int = -1
    var last: Int = -1
    var minute: Int = -1
    var sure: Bool = false
    var span: Span? = nil
    var page: Int = 0

    init(_ words: [String], _ people: [(String, String)], _ today: Int, _ now: Int) {
        let b: [String] = words.map { withoutPrefix($0) }
        w = words
        bares = b
        known = Set(words).union(b)
        used = [Bool](repeating: false, count: words.count)
        readWho(people)
        readDays(today)
        readHour()
        readSoon(now)
        readPlace()
    }
    func holds(_ k: [String]) -> Bool {
        for q in k {
            if known.contains(fold(q)) { return true }
        }
        return false
    }
    func has(_ k: String...) -> Bool { holds(k) }
    func at(_ k: String...) -> Int {
        let l: Set<String> = foldedSet(k)
        for i in 0..<w.count {
            if l.contains(w[i]) || l.contains(bares[i]) { return i }
        }
        return -1
    }
    private func word(_ i: Int) -> String { i >= 0 && i < w.count ? w[i] : "" }
    private func num(_ i: Int) -> Int? { wholeNumber(cutPrefix(word(i), "#")) }

    // whose
    private mutating func readWho(_ people: [(String, String)]) {
        var most = 0
        for p in people {
            let n: [String] = splitWords(fold(p.1)).filter { $0.count > 1 && !KnownWords.titles.contains($0) }
            guard let first = n.first else { continue }
            for i in 0..<w.count {
                let x: String = w[i]
                let named: Bool = x == first || bares[i] == first || cutPrefix(x, "ل") == first || cutPrefix(x, "ب") == first
                if !named { continue }
                if i > 0 && (w[i - 1] == "سوره" || w[i - 1] == "سورت") { continue }
                var k = 1
                while k < n.count && i + k < w.count && w[i + k] == n[k] { k += 1 }
                let score: Int = k * 2 + (k == n.count ? 1 : 0)
                if score <= most { continue }
                most = score
                who = p.0
                used = [Bool](repeating: false, count: w.count)
                for j in i..<(i + k) { used[j] = true }
            }
        }
    }

    // which day
    private func dayAt(_ i: Int, _ today: Int) -> (far: Int, words: Int)? {
        if used[i] { return nil }
        let x: String = w[i]
        let y: String = word(i + 1)
        let prior: String = word(i - 1)
        if x == "بعد" && ["غد", "غدا", "بكره", "بكرا"].contains(y) { return (far: 2, words: 2) }
        if ["اليوم", "الليله", "النهارده"].contains(x) { return (far: 0, words: 1) }
        if ["غدا", "بكره", "بكرا", "غد", "لغد", "الغد", "للغد"].contains(x) { return (far: 1, words: 1) }
        var name: String = x
        if x.hasPrefix("لل") {
            name = "ال" + String(x.dropFirst(2))
        } else if KnownWords.week.contains(cutPrefix(x, "و")) {
            name = cutPrefix(x, "و")
        }
        var found: Int? = KnownWords.week.firstIndex(of: name)
        if found == nil && prior == "يوم" { found = KnownWords.week.firstIndex(of: "ال" + x) }
        guard let d = found, prior != "سوره" else { return nil }
        var far: Int = (d - today + 7) % 7
        if far == 0 && ["القادم", "المقبل", "الجاي"].contains(y) { far = 7 }
        return (far: far, words: 1)
    }
    private mutating func readDays(_ today: Int) {
        var days: [Int] = []
        var i = 0
        while i < w.count {
            guard let d = dayAt(i, today) else {
                i += 1
                continue
            }
            days.append(d.far)
            for j in i..<(i + d.words) { used[j] = true }
            if i > 0 && w[i - 1] == "يوم" { used[i - 1] = true }
            i += d.words
        }
        guard let first = days.first, let end = days.last else { return }
        day = first
        if days.count > 1 { last = end < first ? end + 7 : end }
    }

    // at what hour
    private mutating func readHour() {
        var h: Int = at("الساعه", "ساعه")
        if h >= 0 && w[h] == "ساعه" { h = -1 }
        var j = -1
        if let c = w.firstIndex(where: { clockMinutes($0) != nil }) {
            minute = clockMinutes(w[c]) ?? -1
            used[c] = true
            j = c
        } else if h >= 0, let n = num(h + 1), n >= 1, n <= 23 {
            minute = n * 60
            used[h + 1] = true
            j = h + 1
        }
        if minute < 0 {
            let p: Int = w.firstIndex(where: { KnownWords.am.contains($0) || KnownWords.pm.contains($0) }) ?? -1
            if p > 0, !used[p - 1], let n = num(p - 1), n >= 1, n <= 12 {
                minute = n * 60
                used[p - 1] = true
                j = p - 1
            }
        }
        if h >= 0 { used[h] = true }
        if minute < 0 { return }
        var k: Int = j + 1
        while k <= j + 4 && k < w.count {
            if !used[k] { readPart(k) }
            k += 1
        }
        let am: Bool = has("صباحا", "الصبح", "فجرا")
        let pm: Bool = has("مساء", "المساء", "ليلا", "بالليل", "عصرا", "المغرب", "العشاء", "ظهرا")
        sure = am || pm || minute >= 780
        if pm && minute < 720 { minute += 720 }
        if am && minute >= 720 { minute -= 720 }
        if !sure && minute < 720 { minute += 720 }
        for i in 0..<w.count {
            if KnownWords.am.contains(w[i]) || KnownWords.pm.contains(w[i]) { used[i] = true }
        }
    }
    private mutating func readPart(_ k: Int) {
        let but: Bool = word(k - 1) == "الا"
        switch w[k] {
        case "ونصف", "ونص", "نصف", "والنصف", "النصف": add(30, k)
        case "وربع", "والربع": add(15, k)
        case "وثلث", "والثلث": add(20, k)
        case "ربع", "ربعا":
            if but {
                add(-15, k)
                used[k - 1] = true
            }
        case "ثلث", "ثلثا":
            if but {
                add(-20, k)
                used[k - 1] = true
            }
        default: break
        }
    }
    private mutating func add(_ n: Int, _ k: Int) {
        minute += n
        used[k] = true
    }
    // «بعد ساعة»
    private mutating func readSoon(_ now: Int) {
        let a: Int = at("بعد")
        if minute >= 0 || day >= 0 || a < 0 { return }
        let x: String = word(a + 1)
        let y: String = word(a + 2)
        var m = 0
        if x == "ساعه" {
            m = 60
        } else if x == "ساعتين" {
            m = 120
        } else if let n = num(a + 1) {
            if y.hasPrefix("ساع") { m = n * 60 } else if y.hasPrefix("دقي") { m = n }
        }
        if m <= 0 || now + m >= 1440 { return }
        minute = now + m
        day = 0
        sure = true
        var k: Int = a
        while k <= a + 2 && k < w.count {
            used[k] = true
            k += 1
        }
    }

    // which place in the mushaf
    private mutating func readPlace() {
        let asked: Int = at("سوره")
        let opens: Bool = has("افتح", "افتحي", "شغل", "شغلي", "اسمع", "اسمعني", "سمعني", "اقرا", "اقراي", "وري", "ورني", "ورد", "ورده", "وردها", "احفظ", "اختبرني")
        let alone: Bool = opens && who.isEmpty && day < 0 && minute < 0
        var s = -1
        var size = 0
        var from = -1
        for k in 0..<w.count {
            if used[k] && k != asked + 1 { continue }
            let told: Bool = asked >= 0 && asked == k - 1
            for n in 0..<KnownWords.surahs.count {
                let name: [String] = KnownWords.surahWords[n]
                if name.count < size || !named(name, k) { continue }
                if KnownWords.shared.contains(KnownWords.surahs[n]) && !told && !alone { continue }
                s = n + 1
                size = name.count
                from = k
            }
        }
        let juz: Int = at("الجزء", "جزء")
        let leaf: Int = at("الصفحه", "صفحه")
        let said: String = w.joined(separator: " ")
        if said.contains("الكرسي") {
            take(Span(2, 255, 2, 255))
        } else if said.contains("خواتيم البقره") || said.contains("اواخر البقره") {
            take(Span(2, 285, 2, 286))
        } else if juz >= 0 {
            readJuz(juz)
        } else if leaf >= 0, let n = num(leaf + 1), n >= 1, n <= 604 {
            page = n
            used[leaf] = true
            used[leaf + 1] = true
        } else if s > 0 {
            if asked >= 0 { used[asked] = true }
            readAyat(s, from, size)
        }
    }
    private mutating func take(_ x: Span) {
        span = x
        page = pageOf(x.from)
    }
    /// The surah's name stands at this word.
    private func named(_ name: [String], _ k: Int) -> Bool {
        if k + name.count > w.count { return false }
        for z in 0..<name.count {
            let x: String = w[k + z]
            let same: Bool = x == name[z] || cutPrefix(x, "ب") == name[z]
            let joined: Bool = z == 0 && x == "و" + name[z]
            if !same && !joined { return false }
        }
        return true
    }
    private mutating func readJuz(_ i: Int) {
        let y: String = word(i + 1)
        var n: Int = num(i + 1) ?? 0
        if y == "عم" { n = 30 } else if y == "تبارك" { n = 29 }
        if n < 1 || n > 30 { return }
        page = JUZ_PAGE[n - 1]
        span = spanOfPages(page, n == 30 ? 604 : JUZ_PAGE[n] - 1)
        used[i] = true
        used[i + 1] = true
    }
    private mutating func readAyat(_ s: Int, _ from: Int, _ size: Int) {
        for k in from..<(from + size) { used[k] = true }
        let all: Int = AYAT[s - 1]
        var n: [Int] = []
        for k in (from + size)..<w.count {
            if used[k] || n.count == 2 { continue }
            guard let v = wholeNumber(w[k]), v >= 1, v <= all else { continue }
            n.append(v)
            used[k] = true
        }
        for k in 0..<w.count {
            if KnownWords.aya.contains(w[k]) { used[k] = true }
        }
        if n.isEmpty {
            take(Span(s, 1, s, all))
        } else if n.count == 1 {
            let onward: Bool = has("من") && !has("ايه")
            take(Span(s, n[0], s, onward ? all : n[0]))
        } else {
            take(Span(s, min(n[0], n[1]), s, max(n[0], n[1])))
        }
    }
}

/// What was said after the word that begins a message: «أرسل لطلابي: …», «اسأل شيخي …».
private func saidAfter(_ raw: String, _ k: [String]) -> String {
    let w: [String] = raw.components(separatedBy: CharacterSet.whitespacesAndNewlines).filter { !$0.isEmpty }
    let l: Set<String> = foldedSet(k)
    guard let i = w.lastIndex(where: { l.contains(fold($0)) }) else { return "" }
    let rest: String = w.dropFirst(i + 1).joined(separator: " ")
    return rest.trimmingCharacters(in: CharacterSet(charactersIn: " :،."))
}

/// What the words of a sentence mean, for whoever says it.
private struct SentenceSense {
    let raw: String
    let people: [(String, String)]
    let r: SentenceRead
    let meet: Bool, move: Bool, cancel: Bool, sorry: Bool, away: Bool
    let listen: Bool, enter: Bool, ask: Bool, wird: Bool, send: Bool
    var named: Bool { !r.who.isEmpty }

    init(_ raw: String, _ people: [(String, String)], _ r: SentenceRead) {
        self.raw = raw
        self.people = people
        self.r = r
        let meets: Bool = r.has("لقاء", "لقائي", "لقاءي", "لقاءه", "لقاءات", "لقاءاتي", "موعد", "موعدي", "موعده", "مواعيدي", "حصه", "درس", "درسي")
        meet = meets
        move = r.has("انقل", "انقلي", "اجل", "اجلي", "غير", "غيري", "قدم", "قدمي", "نقل", "تاجيل", "اخر")
        cancel = r.has("الغ", "الغي", "احذف", "الغاء")
        let cannot: Bool = r.has("لن", "لا", "ما", "مش") && r.has("استطيع", "احضر", "اقدر", "بقدر", "اتي", "احضور")
        sorry = cannot || r.has("اعتذر", "اعتذار", "معتذر", "اعتذري") || r.has("تعذر")
        away = r.has("اجازه", "مسافر", "مسافره", "ساسافر", "اسافر", "سفر", "اغيب", "ساغيب", "غياب", "عطله")
        listen = r.has("شغل", "شغلي", "اسمع", "اسمعني", "سمعني", "استمع")
        let whom: Bool = meets || !r.who.isEmpty || r.has("شيخي", "معلمتي")
        enter = whom && r.has("ادخل", "ادخلي", "ابدا", "ابداي", "ابدئي", "افتح", "دخول")
        ask = r.has("متي", "كم", "اين", "ما", "ماذا", "ايش", "شو", "هل")
        wird = r.has("ورد", "وردي", "ورده", "وردها", "اورادهم", "اوراد")
        send = r.has("ارسل", "ارسلي", "ابعث", "ابعثي", "اكتب", "بلغ", "اخبر", "اعلن")
    }
    func a(_ k: String...) -> Bool { r.holds(k) }
    func make(_ k: String, _ text: String = "") -> Wish {
        Wish(kind: k, who: r.who, day: r.day, last: r.last, minute: r.minute, sure: r.sure, span: r.span, page: r.page, text: text)
    }
    /// The last word of the name of the one meant.
    var family: String {
        for p in people {
            if p.0 == r.who { return splitWords(fold(p.1)).last ?? "" }
        }
        return ""
    }

    func common() -> Wish? {
        if a("ذكرني", "ذكريني", "نبهني") { return make("remind") }
        if a("الوضع", "وضع") && a("ليلي", "الليل", "ليل") { return make("night") }
        if a("الليلي") { return make("night") }
        if a("حسابي", "الاعدادات", "كلمه") && a("حسابي", "الاعدادات", "المرور") { return make("me") }
        if a("اشعارات", "الاشعارات", "اشعاراتي") { return make("notices") }
        return nil
    }

    func student() -> Wish? {
        if r.day >= 0 && r.last > r.day && (away || sorry) { return make("trip") }
        if move && (meet || r.day >= 0) && !wird { return make("move") }
        if sorry || (cancel && meet) { return make("excuse") }
        if away { return make("trip") }
        let hearMe: Bool = a("سمع", "سمعي", "سمعلي", "تسميع", "اسمع") && a("لي", "نفسي", "تسميع", "سمعلي")
        if hearMe || a("تسميع") { return make("recite") }
        if a("اسال", "سؤال", "اسالي") && !a("كم") { return make("ask", saidAfter(raw, ["اسال", "شيخي", "معلمتي", "سؤال", "اسالي"])) }
        if listen && (r.span != nil || wird) { return make("listen") }
        let begin: Bool = a("ابدا", "ابداي", "ابدئي") && a("يومي", "اليوم", "جلسه", "التدريب", "تدريبي")
        if begin && !meet { return make("session") }
        if enter && !wird && r.span == nil { return make("enter") }
        let soon: Bool = a("متي", "كم") && (meet || a("شيخي"))
        if soon || (ask && meet) { return make("when") }
        if a("ختمه", "ختمتي", "الختمه") { return make("khatma") }
        if a("قرات", "انهيت", "اتممت", "خلصت") && wird { return make("done") }
        if a("راجع", "مراجعه", "مراجعتي", "اراجع") { return make("review") }
        if a("كلماتي", "اخطايي", "اخطاءي", "اخطائي") { return make("words") }
        if a("اختبرني", "اختبار", "اختبر") { return make("quiz") }
        if a("احفظ", "حفظ", "تدرب", "درب") && r.page == 0 { return make("practice") }
        if a("تقرير") { return make("report") }
        if wird { return make("wird") }
        if r.page > 0 { return make("open") }
        if a("المصحف", "مصحف") { return make("open") }
        if a("مواعيدي", "جدولي") || meet { return make("when") }
        return nil
    }

    func sheikh() -> Wish? {
        let rest: Bool = a("ارتاح", "بقيه", "باقي") && (sorry || cancel || a("اليوم"))
        if rest && !named { return make("rest") }
        if away && !named { return make("leave") }
        if named && a("مهمه", "واجب", "كلفه") { return make("task", saidAfter(raw, [family, "ل" + family, "مهمه", "واجب"])) }
        let given: Bool = wird || (!listen && !a("افتح", "افتحي"))
        if named && given && r.span != nil { return make("portion") }
        if a("زايد", "اضافي", "زياده", "تعويض") && named { return make("extra") }
        if move && named { return make("move") }
        if (cancel || sorry) && named { return make("cancel") }
        let all: Bool = a("لطلابي", "طلابي", "طالباتي", "لطالباتي", "لهم", "للجميع", "الجميع")
        if send && (all || named) {
            var k: [String] = ["لطلابي", "طلابي", "لطالباتي", "طالباتي", "لهم", "للجميع"]
            if named { k += [family, "ل" + family] }
            return make("tell", saidAfter(raw, k))
        }
        if enter && r.span == nil { return make("enter") }
        if (a("متي", "كم") || ask) && (meet || named) { return make("when") }
        if a("اعتمد", "اعتمدي", "انجز", "انجزي") || a("ينتظر", "ينتظرني", "القرارات", "قرارات") { return make("deck") }
        if wird { return make("plans") }
        if listen && r.span != nil { return make("listen") }
        if a("اوقاتي", "دوامي") { return make("hours") }
        if a("اسيله", "الاسيله", "اسءله", "اسله", "الاسله", "سؤال") { return make("questions") }
        if a("سجل", "السجل") { return make("log") }
        if named { return make("person") }
        if r.page > 0 || a("المصحف") { return make("open") }
        if a("تقويم", "التقويم", "جدولي") || meet { return make("when") }
        return nil
    }

    func admin() -> Wish? {
        if a("اجازه", "عطله") && (r.day >= 0 || a("المقراه")) { return make("closure") }
        if send {
            var x: Wish = make("tell", saidAfter(raw, ["للجميع", "الجميع", "للطلاب", "الطلاب", "للمشايخ", "المشايخ", "لهم"]))
            if a("المشايخ", "مشايخ", "للمشايخ", "شيوخ") {
                x.who = "supervisors"
            } else {
                x.who = a("الطلاب", "طلاب", "للطلاب") ? "students" : "all"
            }
            return x
        }
        if a("اقبل", "اقبلي", "انجز", "اعتمد") || a("قرارات", "القرارات", "ينتظرني", "ينتظر") { return make("deck") }
        if a("طلبات", "الطلبات") { return make("requests") }
        if a("اضف", "اضيفي", "ضف", "سجل") && a("طالب", "طالبا", "طالبه", "طلاب", "شيخ", "شيخا") {
            return make("add", saidAfter(raw, ["طالب", "طالبا", "طالبه", "اسمه", "اسمها", "شيخا", "شيخ"]))
        }
        if a("تقارير") && a("الاهل", "اهالي", "اولياء", "الاولياء", "للاهل", "الشهر") { return make("reports") }
        if a("تقرير", "احصاء", "نبض", "ارقام") { return make("report") }
        if a("كيف") && a("المقراه") { return make("report") }
        if a("غاب", "غياب", "الغايبين", "يغيب", "الغاءبين") { return make("report") }
        if a("دعوات", "الدعوات", "يفعل", "يفعلوا") { return make("invites") }
        if named { return make("person") }
        if a("مواعيد", "المواعيد", "لقاءات", "تقويم", "التقويم") { return make("calendar") }
        if a("تلقائي", "التلقائي") { return make("automation") }
        if a("طالب", "الطلاب", "المشايخ", "الناس") { return make("people") }
        return nil
    }
}

/// [today]: the day of the week (0 is Sunday); [now]: the minute of the day. [people]: the id and the name of each.
func wish(_ raw: String, _ role: String, _ people: [(String, String)], today: Int, now: Int) -> Wish? {
    let w: [String] = saidWords(raw)
    if w.isEmpty { return nil }
    let x = SentenceSense(raw, people, SentenceRead(w, people, today, now))
    if let c = x.common() { return c }
    if role == "student" { return x.student() }
    if role == "supervisor" { return x.sheikh() }
    return x.admin()
}

/// Of the times that are free, the nearest to what was asked.
func nearest(_ free: [Int], _ w: Wish, _ now: Int) -> Int? {
    if w.day < 0 && w.minute < 0 { return nil }
    var l: [Int] = free
    if w.day >= 0 {
        let a: Int = midnight(now) + w.day * DAY
        l = free.filter { $0 >= a && $0 < a + DAY }
    }
    if w.minute < 0 { return l.first }
    let gap: Int = Zone.amman ? 0 : (Zone.here - AMMAN) / MIN
    let want: Int = w.minute - gap
    let other: Int = w.sure ? want : (want + 720) % 1440 // the hour alone was said: morning or evening, the nearer
    var best: Int? = nil
    var least: Int = Int.max
    for t in l {
        let m: Int = ((t + AMMAN) % DAY + DAY) % DAY / MIN
        let far: Int = min(abs(m - want), abs(m - other) + 1)
        if far < least {
            least = far
            best = t
        }
    }
    return best
}

// ───── «المُسمِّع»: following a reciter through hidden words ─────
enum Follow {
    /// [bone]: the consonants that stay whatever the spelling, so that «الصلوٰة» and «الصلاة» are one.
    struct W {
        let plain: [UInt32]
        let bone: [UInt32]
        /// Which letters are in each, a bit for a letter: a far word is refused without being measured.
        let plainBits: UInt64
        let boneBits: UInt64
        init(_ p: [UInt32]) {
            let b: [UInt32] = p.filter { !W.soft($0) }
            plain = p
            bone = b
            plainBits = W.bits(p)
            boneBits = W.bits(b)
        }
        private static func soft(_ v: UInt32) -> Bool { (v >= 0x0621 && v <= 0x0627) || (v >= 0x0648 && v <= 0x064A) }
        private static func bits(_ l: [UInt32]) -> UInt64 {
            var m: UInt64 = 0
            for v in l { m |= UInt64(1) << UInt64(v & 63) }
            return m
        }
    }
    static func word(_ raw: String) -> W {
        let l: [UInt32] = fold(raw).unicodeScalars.map { $0.value }
        return W(l.filter { $0 != 32 })
    }
    static func join(_ a: W, _ b: W) -> W { W(a.plain + b.plain) }

    /// One when they are the same, less for every letter that must change: the distance over the longer of the two.
    private static func share(_ apart: Int, _ long: Int) -> Float { 1 - Float(apart) / Float(long) }
    /// How near two spellings are; 0 at once when their lengths or letters already say they cannot reach [least].
    private static func gap(_ a: [UInt32], _ b: [UInt32], _ aBits: UInt64, _ bBits: UInt64, _ least: Float, _ row: inout [Int]) -> Float {
        if a == b { return 1 }
        let n: Int = a.count
        let m: Int = b.count
        let long: Int = max(n, m)
        if n == 0 || m == 0 || share(abs(n - m), long) < least { return 0 }
        let strange: Int = max((aBits & ~bBits).nonzeroBitCount, (bBits & ~aBits).nonzeroBitCount)
        if share(strange, long) < least { return 0 }
        if row.count <= m { row = [Int](repeating: 0, count: m + 1) }
        for j in 0...m { row[j] = j }
        for i in 1...n {
            let x: UInt32 = a[i - 1]
            var slant: Int = row[0]
            row[0] = i
            for j in 1...m {
                let above: Int = row[j]
                let swap: Int = x == b[j - 1] ? slant : slant + 1
                row[j] = min(min(row[j - 1], above) + 1, swap)
                slant = above
            }
        }
        return share(row[m], long)
    }
    /// How alike two words are, 0 to 1. Exact from [least] up; below it only «less than [least]» is promised.
    fileprivate static func like(_ a: W, _ b: W, _ least: Float, _ row: inout [Int]) -> Float {
        if a.plain == b.plain { return 1 }
        var best: Float = 0 // bones of one letter say too little: halved in Kotlin, which never reaches [least]
        if a.bone.count > 1 && b.bone.count > 1 { best = gap(a.bone, b.bone, a.boneBits, b.boneBits, least, &row) }
        if best == 1 { return 1 }
        return max(best, gap(a.plain, b.plain, a.plainBits, b.plainBits, max(least, best), &row))
    }

    /// 0 covered, 1 heard, 2 not made out, 3 opened for him.
    final class Track {
        private let words: [W]
        private let pairs: [W]
        private let free: [Bool]
        /// What it costs to pass over a word unheard.
        private let drop: [Float]
        private let loose: Bool
        private let basmala: Bool
        var state: [Int]
        var done: Int = 0
        private var from: Int = 0
        private var was: Int = 0
        /// Spoken words already measured against the expected ones since [begin]: every new result repeats the old words.
        private var ones: [[UInt32]: [Float]] = [:]
        private var twos: [[UInt32]: [Float]] = [:]

        init(_ texts: [String], first: Bool = false, loose: Bool = false) {
            let l: [W] = texts.map { Follow.word($0) }
            var two: [W] = []
            var easy: [Bool] = []
            var cost: [Float] = []
            for i in 0..<l.count {
                two.append(i > 0 ? Follow.join(l[i - 1], l[i]) : l[i])
                let opener: Bool = first && i < 3 && KnownWords.openers.contains(fold(texts[i]))
                easy.append(opener)
                cost.append(opener ? 0 : (l[i].bone.count <= 1 ? 0.34 : 0.78))
            }
            words = l
            pairs = two
            free = easy
            drop = cost
            self.loose = loose
            basmala = texts.isEmpty ? false : l[0].plain == Follow.word("بسم").plain
            state = [Int](repeating: 0, count: l.count)
        }
        var over: Bool { done >= words.count }
        func begin() {
            from = max(0, done - 8)
            was = done
            ones = [:]
            twos = [:]
        }

        private func spoken(_ text: String) -> [W] {
            var said: String = fold(text)
            for x in ["اعوذ بالله من الشيطان الرجيم", "بسم الله الرحمن الرحيم"] {
                if !basmala && said.hasPrefix(x) { said = cutPrefix(cutPrefix(said, x), " ") }
            }
            return splitWords(said).suffix(90).map { Follow.word($0) }
        }
        /// How alike a spoken word is to each expected word from [from] on, or to each two of them said as one.
        private func measure(_ w: W, _ n: Int, pair: Bool) -> [Float] {
            var out: [Float] = (pair ? twos[w.plain] : ones[w.plain]) ?? []
            if out.count >= n { return out }
            let size: Int = min(words.count - from, (n / 32 + 1) * 32) // a little ahead, for the next result
            let list: [W] = pair ? pairs : words
            let least: Float = pair ? 0.72 : 0.55
            var row = [Int](repeating: 0, count: 40)
            out.reserveCapacity(size)
            for j in out.count..<size { out.append(Follow.like(w, list[from + j], least, &row)) }
            if pair { twos[w.plain] = out } else { ones[w.plain] = out }
            return out
        }

        func hear(_ text: String) {
            if over { return }
            let t: [W] = spoken(text)
            if t.isEmpty { return }
            let anywhere: Bool = loose && was == 0
            if anywhere && t.count < 3 { return }
            let n: Int = anywhere ? words.count : min(words.count - from, t.count * 2 + 14)
            let known: Int = was - from
            let m: Int = t.count
            let wide: Int = n + 1
            // The cheapest way to lay what was said over what is expected; a step for each place says how it was reached.
            var c = [Float](repeating: 0, count: (m + 1) * wide)
            var step = [UInt8](repeating: 0, count: (m + 1) * wide)
            for j in 1...n {
                c[j] = anywhere || j <= known ? 0 : c[j - 1] + drop[from + j - 1]
                step[j] = 2
            }
            for i in 1...m {
                let one: [Float] = measure(t[i - 1], n, pair: false)
                let two: [Float] = measure(t[i - 1], n, pair: true)
                let both: [Float] = i > 1 ? measure(Follow.join(t[i - 2], t[i - 1]), n, pair: false) : []
                let here: Int = i * wide
                let above: Int = here - wide
                c[here] = c[above] + 0.56
                step[here] = 1
                for j in 1...n {
                    var b: Float = c[above + j] + 0.56
                    var s: UInt8 = 1
                    let passed: Float = c[here + j - 1] + drop[from + j - 1]
                    if passed < b {
                        b = passed
                        s = 2
                    }
                    let k: Float = one[j - 1]
                    if k >= 0.55 {
                        let z: Float = c[above + j - 1] + 1 - k
                        if z <= b {
                            b = z
                            s = 3
                        }
                    }
                    if i > 1 && both[j - 1] >= 0.72 {
                        let z: Float = c[above - wide + j - 1] + 1 - both[j - 1] + 0.05
                        if z < b {
                            b = z
                            s = 4
                        }
                    }
                    if j > 1 && two[j - 1] >= 0.72 {
                        let z: Float = c[above + j - 2] + 1 - two[j - 1] + 0.05
                        if z < b {
                            b = z
                            s = 5
                        }
                    }
                    c[here + j] = b
                    step[here + j] = s
                }
            }
            let bottom: Int = m * wide
            var end = 0
            for j in 0...n {
                if c[bottom + j] < c[bottom + end] - 0.0001 { end = j }
            }
            if end <= known { return }
            // Back along that way, to see which words were heard.
            var got = [Int](repeating: 0, count: n + 1)
            var i: Int = m
            var j: Int = end
            var hits = 0
            var low: Int = n
            while i > 0 || j > 0 {
                let s: UInt8 = step[i * wide + j]
                switch s {
                case 1:
                    i -= 1
                case 2:
                    j -= 1
                    got[j] = 2
                case 3, 4, 5:
                    i -= (s == 4 ? 2 : 1)
                    j -= (s == 5 ? 2 : 1)
                    hits += 1
                    low = min(low, j)
                    got[j] = 1
                    if s == 5 { got[j + 1] = 1 }
                default:
                    i = 0
                    j = 0
                }
            }
            let reach: Int = end - (anywhere ? low : known)
            if hits * 5 < reach * 2 { return } // mostly noise: wait for more
            let dear: Float = Float(m) * 0.56 - 0.3
            if c[bottom + end] > dear && end - known > 2 { return }
            for x in known..<end {
                let k: Int = from + x
                if got[x] == 0 || state[k] == 3 { continue }
                let slight: Bool = free[k] || words[k].bone.count <= 1
                state[k] = got[x] == 2 && slight ? 1 : got[x]
            }
            for k in (from + end)..<words.count {
                if state[k] != 3 { state[k] = 0 }
            }
            done = max(from + end, was)
        }
        /// «افتح عليّ»: the next word is shown, and remembered.
        func open() {
            if over { return }
            state[done] = 3
            done += 1
            begin()
        }
        func unsure() -> [Int] { state.indices.filter { state[$0] == 2 } }
        func opened() -> [Int] { state.indices.filter { state[$0] == 3 } }
        /// How much of what was passed was heard, 0 to 1.
        var share: Double {
            if done == 0 { return 0 }
            let heard: Int = state.prefix(done).filter { $0 == 1 }.count
            return Double(heard) / Double(done)
        }
    }
}

// ───── The sheikh's word, written from what he marked ─────
enum Say {
    private static func g(_ f: Bool, _ m: String, _ w: String) -> String { f ? w : m }
    private static func list(_ l: [String]) -> String {
        guard l.count > 1, let end = l.last else { return l.first ?? "" }
        return l.dropLast().joined(separator: "، ") + " و" + end
    }
    private static let of: [String: String] = [
        "k.madd": "مقادير المدود", "k.ghunna": "الغنّة", "k.idgham": "الإدغام", "k.ikhfa": "الإخفاء", "k.qalqala": "القلقلة",
        "k.tafkhim": "التفخيم والترقيق", "k.makhraj": "مخارج الحروف", "j.haraka": "ضبط الحركات", "j.harf": "ضبط الحروف",
        "h.forget": "ربط الآيات", "h.swap": "ألفاظ الآيات", "h.drop": "ما سقط من الكلمات", "h.waver": "ما تردّدت فيه",
        "h.fath": "المواضع التي فُتح عليك فيها", "h.twin": "المتشابه", "w.waqf": "الوقف والابتداء",
    ]
    /// Three ways to say it, the best first. [marks]: code to the verse it was on.
    static func notes(name: String, f: Bool, kind: String, span: Span?, rating: Int, j: Int, k: Int, t: Int, marks: [(String, Ref)]) -> [String] {
        let x: String = callName(name)
        var what: String = g(f, "وِردك", "وِردكِ")
        if let s = span { what = spanText(s) }
        if kind == "tafsir" { return lesson(x, f, what, rating) }
        let care: String = careFor(f, j, t, marks)
        let a: String = first(x, f, what, rating, care)
        var b: String = g(f, "سُررت بقراءتك اليوم، زادك الله ثباتًا.", "سُررت بقراءتكِ اليوم، زادكِ الله ثباتًا.")
        if !care.isEmpty {
            b = care + ". " + g(f, "اسمع", "اسمعي") + " الآية بصوت قارئٍ متقن ثم "
            b += g(f, "أعدها", "أعيديها") + " كما " + g(f, "سمعت.", "سمعتِ.")
        }
        var c: String = g(f, "راجعها كلّ يومٍ قليلًا يا \(x)، فالقليل الدائم يثبت.", "راجعيها كلّ يومٍ قليلًا يا \(x)، فالقليل الدائم يثبت.")
        if rating >= 3 { c = g(f, "زادك الله حرصًا يا \(x)، ولقاؤنا القادم مع ما يليها.", "زادكِ الله حرصًا يا \(x)، ولقاؤنا القادم مع ما يليها.") }
        var out: [String] = []
        for z in [a, b, c] {
            if !out.contains(z) { out.append(z) }
        }
        return out
    }
    private static func lesson(_ x: String, _ f: Bool, _ what: String, _ rating: Int) -> [String] {
        var a: String = "بارك الله " + g(f, "فيك", "فيكِ") + " يا \(x)، "
        if rating >= 3 {
            a += "فهمٌ حسنٌ ل\(what). " + g(f, "اكتب", "اكتبي") + " فائدةً واحدةً "
            a += g(f, "تعمل", "تعملين") + " بها حتى نلتقي."
        } else {
            a += g(f, "أعد", "أعيدي") + " قراءة \(what) مع فوائد الدرس قبل لقائنا."
        }
        let b: String = g(f, "أحسنت", "أحسنتِ") + " يا \(x). " + g(f, "اقرأ", "اقرئي") + " آيات الدرس القادم قبل الموعد."
        var c: String = g(f, "راجع", "راجعي") + " فوائد الدرس، و" + g(f, "اسأل", "اسألي")
        c += " عمّا أشكل " + g(f, "عليك", "عليكِ") + "."
        return [a, b, c]
    }
    /// What to look after, and where.
    private static func careFor(_ f: Bool, _ j: Int, _ t: Int, _ marks: [(String, Ref)]) -> String {
        var codes: [String] = []
        var times: [String: Int] = [:]
        var places: [Ref] = []
        for m in marks {
            if times[m.0] == nil { codes.append(m.0) }
            times[m.0] = (times[m.0] ?? 0) + 1
            if !places.contains(m.1) { places.append(m.1) }
        }
        var top: [String] = []
        for code in rankedBy(codes, { -(times[$0] ?? 0) }) {
            if let w = of[code], !top.contains(w), top.count < 2 { top.append(w) }
        }
        if top.isEmpty {
            if j > 0 { return g(f, "راجع", "راجعي") + " مواضع الخطأ نظرًا" }
            if t > 2 { return g(f, "كرّر", "كرّري") + " مواضع التردّد متّصلةً بما بعدها" }
            return ""
        }
        let few: [Ref] = Array(places.prefix(3))
        var place: String = ""
        if few.count == 1 {
            place = " في الآية " + ar(few[0].a)
        } else if few.count > 1 {
            place = " في الآيات " + list(rankedBy(few, { $0.code }).map { ar($0.a) })
        }
        return g(f, "انتبه", "انتبهي") + " إلى " + list(top) + place
    }
    private static func first(_ x: String, _ f: Bool, _ what: String, _ rating: Int, _ care: String) -> String {
        let none: Bool = care.isEmpty
        var a: String = ""
        switch rating {
        case 4:
            let keep: String = g(f, "ثبّتها في صلاتك.", "ثبّتيها في صلاتكِ.")
            a = "ما شاء الله يا \(x)، " + g(f, "قرأت", "قرأتِ") + " \(what) قراءةً متقنة. "
            a += none ? keep : care + "، و" + keep
        case 3:
            a = g(f, "أحسنت", "أحسنتِ") + " يا \(x) في \(what). "
            if none {
                a += g(f, "كرّرها في صلاتك حتى تزداد ثباتًا.", "كرّريها في صلاتكِ حتى تزداد ثباتًا.")
            } else {
                a += care + "، ثم " + g(f, "أعدها", "أعيديها") + " مرّتين من " + g(f, "حفظك.", "حفظكِ.")
            }
        case 2:
            a = "جيّدٌ يا \(x)، و\(what) تحتاج مزيد تثبيت. "
            if !none { a += care + ". " }
            a += g(f, "كرّرها نظرًا خمسًا، ثم من حفظك، قبل لقائنا.", "كرّريها نظرًا خمسًا، ثم من حفظكِ، قبل لقائنا.")
        case 1:
            a = "لا بأس يا \(x)، نعيد \(what) في اللقاء القادم. "
            a += g(f, "اقرأها نظرًا عشرًا، ثم آيةً آيةً من حفظك", "اقرئيها نظرًا عشرًا، ثم آيةً آيةً من حفظكِ")
            a += none ? "." : "، و" + care + "."
        default:
            a = "بارك الله " + g(f, "فيك", "فيكِ") + " يا \(x) على \(what). "
            if !none { a += care + "." }
        }
        return a.trimmingCharacters(in: CharacterSet.whitespaces)
    }
}

// ───── A reading of the whole mushaf, day by day: what is missed spreads over what is left ─────
/// [start] and the days of [log] are counted by [amman]; [at]: the page he stands at, 605 when he has finished.
struct Khatma: Equatable {
    var start: Int
    var days: Int
    var at: Int
    var log: [Int: Int]
    var minute: Int
    var round: Int

    var done: Bool { at > 604 }
    var read: Int { at - 1 }
    var left: Int { 605 - at }
    func day(_ today: Int) -> Int { today - start + 1 }
    func daysLeft(_ today: Int) -> Int { max(1, days - (today - start)) }
    func today(_ d: Int) -> Int { log[d] ?? 0 }
    /// An even share of what was left this morning.
    func share(_ d: Int) -> Int {
        let morning: Int = left + today(d)
        let n: Int = daysLeft(d)
        return (morning + n - 1) / n
    }
    /// Pages still to read today.
    func due(_ d: Int) -> Int {
        let morning: Int = left + today(d)
        return max(0, min(share(d), morning) - today(d))
    }
    /// Pages ahead of an even pace (below zero: behind it).
    func ahead(_ d: Int) -> Int {
        let gone: Int = min(days, max(0, d - start))
        return read - today(d) - 604 * gone / max(1, days)
    }
    func to(_ page: Int, _ d: Int) -> Khatma {
        var x: Khatma = self
        x.at = min(605, max(1, page))
        x.log[d] = max(0, today(d) + x.at - at)
        return x
    }
    var text: String {
        let head: [String] = [start, days, at, minute, round].map { String($0) }
        let kept: [Int] = Array(log.keys.sorted().suffix(200))
        let tail: [String] = kept.map { "\($0):\(today($0))" }
        return head.joined(separator: ",") + ";" + tail.joined(separator: ",")
    }
}
extension Khatma {
    init?(text: String?) {
        guard let whole = text else { return nil }
        let half: [String] = whole.components(separatedBy: ";")
        guard half.count == 2 else { return nil }
        let n: [Int] = half[0].components(separatedBy: ",").compactMap { Int($0) }
        guard n.count == 5, n[1] > 0 else { return nil }
        var log: [Int: Int] = [:]
        for x in half[1].split(separator: ",") {
            let p: [Int] = x.split(separator: ":").compactMap { Int($0) }
            guard p.count == 2 else { return nil }
            log[p[0]] = p[1]
        }
        self.init(start: n[0], days: n[1], at: n[2], log: log, minute: n[3], round: n[4])
    }
}
/// The number of the day in Amman.
func amman(_ at: Int) -> Int { floorDiv(at + AMMAN, DAY) }

// ───── The half hour, shared out before it begins ─────
struct Part { let t: String, sub: String, minutes: Int, icon: String }
/// What this meeting should hold, from what is known of him. The minutes add up to the meeting's own.
func planOf(kind: String, minutes: Int, portion: Span?, review: Span?, open: Int, first: Bool) -> [Part] {
    if first {
        let edge: Int = max(3, minutes / 6)
        let hello = Part(t: "سلامٌ وتعارف", sub: "ما يحفظ، وما يريد", minutes: edge, icon: "heart")
        let hear = Part(t: "اسمع قراءته", sub: "الفاتحة ثم ما تختار", minutes: minutes - edge - edge, icon: "voice")
        let goal = Part(t: "ضع هدفه ووِرده", sub: "بقدر ما سمعت", minutes: edge, icon: "flag")
        return [hello, hear, goal]
    }
    var out: [Part] = []
    let end: Int = max(2, minutes / 12)
    var left: Int = minutes - end
    if open > 0 && kind != "tafsir" {
        let m: Int = max(2, minutes / 12)
        let words: String = count(open, "كلمةٌ لم تثبت", "كلمتان لم تثبتا", "كلمات لم تثبت", "كلمةً لم تثبت")
        out.append(Part(t: "كلماته السابقة", sub: words, minutes: m, icon: "ear"))
        left -= m
    }
    if let r = review, kind == "hifz" {
        let m: Int = max(3, left * 3 / 10)
        out.append(Part(t: "المراجعة", sub: spanText(r), minutes: m, icon: "swap"))
        left -= m
    }
    let quiz: Int = kind == "hifz" && left >= 14 ? max(3, left / 6) : 0
    var what: String = "تختارانه معًا"
    if let p = portion { what = spanText(p) }
    out.append(Part(t: kind == "tafsir" ? "الدرس" : "الوِرد", sub: what, minutes: left - quiz, icon: "mushaf"))
    if quiz > 0 { out.append(Part(t: "موضعان من حفظه", sub: "اختبارٌ سريع", minutes: quiz, icon: "spark")) }
    out.append(Part(t: "التقدير والوِرد القادم", sub: "جاهزٌ بلمسة", minutes: end, icon: "check"))
    return out
}

// ───── What the numbers of the maqraa say, in sentences ─────
struct Insight { let t: String, sub: String, icon: String, href: String, weight: Int }
struct Pulse {
    let score: Int, came: Int, held: Int, filled: Int, seats: Int
    let say: [Insight]
    /// Minutes nobody has taken, by day and part of the day (0 morning, 1 noon, 2 evening): free[[day, part]].
    let free: [[Int]: Int]
}
func pulseOf(_ report: J, _ places: J?) -> Pulse {
    let s: [J] = report["sheikhs"].list
    func sum(_ k: String) -> Int {
        var n = 0
        for x in s { n += x[k].i }
        return n
    }
    let meetings: Int = sum("meetings")
    let lost: Int = sum("lost")
    let open: Int = sum("open")
    let came: Int = meetings == 0 ? 100 : pct(sum("came"), meetings)
    let held: Int = meetings + lost == 0 ? 100 : pct(meetings, meetings + lost)
    let filled: Int = open == 0 ? 0 : min(100, pct(sum("booked"), open))
    let late: [J] = s.filter { !$0["late"].no }
    var delay = 0
    for x in late { delay += x["late"].i }
    let sharp: Int = late.isEmpty ? 100 : max(0, 100 - delay * 6 / late.count)
    var seats = 0
    for x in s { seats += max(0, x["free"].i / 2) }
    let say: [Insight] = pulseInsights(report, s, seats)
    let score: Int = (came * 40 + held * 35 + sharp * 25) / 100
    return Pulse(score: score, came: came, held: held, filled: filled, seats: seats, say: rankedBy(say, { -$0.weight }), free: pulseFree(places))
}
private func pulseInsights(_ report: J, _ s: [J], _ seats: Int) -> [Insight] {
    var say: [Insight] = []
    func add(_ t: String, _ sub: String, _ icon: String, _ href: String, _ weight: Int) {
        say.append(Insight(t: t, sub: sub, icon: icon, href: href, weight: weight))
    }
    let waiting: Int = report["waiting"].i
    if waiting > 0 {
        let t: String = seats >= waiting ? "تستطيع أن تقبل كلّ من ينتظر" : "المنتظرون أكثر من المقاعد"
        let n: String = count(waiting, "طلبٌ ينتظر", "طلبان ينتظران", "طلبات تنتظر", "طلبًا ينتظر")
        add(t, n + "، والمقاعد الخالية " + ar(seats), "inbox", "/app/requests", 90)
    }
    let losing: [J] = rankedBy(s.filter { $0["lost"].i > 1 }, { -$0["lost"].i })
    for x in losing.prefix(2) {
        let n: String = count(x["lost"].i, "لقاءٌ لم يُعقد", "لقاءان لم يُعقدا", "لقاءات لم تُعقد", "لقاءً لم يُعقد")
        add(x["name"].s + ": " + n, fem(x["gender"].s == "f", "بلا إلغاءٍ ولا اعتذار، فاسأله", "بلا إلغاءٍ ولا اعتذار، فاسألها"), "clock", "/app/people/" + x["id"].s, 80)
    }
    func share(_ x: J) -> Int { pct(x["came"].i, x["meetings"].i) }
    let students: [J] = report["students"].list
    let seldom: [J] = rankedBy(students.filter { $0["meetings"].i >= 3 && share($0) < 60 }, { share($0) })
    for x in seldom.prefix(3) {
        let t: String = "حضور " + x["student"].s + " " + ar(share(x)) + "٪"
        add(t, "مع " + x["supervisor"].s + fem(x["gender"].s == "f", "، ولعلّ موعده لا يناسبه", "، ولعلّ موعدها لا يناسبها"), "people", "/app/people/" + x["student_id"].s, 70)
    }
    let quiet: [J] = students.filter { $0["meetings"].i == 0 }
    if quiet.count > 1 {
        let names: String = quiet.prefix(3).map { $0["student"].s }.joined(separator: "، ")
        add(studentsText(quiet.count) + " بلا لقاءٍ في هذه المدّة", names, "bell-off", "/app/people/" + quiet[0]["student_id"].s, 60)
    }
    if let x = s.first(where: { $0["open"].i > 0 && pct($0["booked"].i, $0["open"].i) >= 85 }) {
        let f: Bool = x["gender"].s == "f"
        let rest: String = fem(f, "بقي عنده ", "بقي عندها ") + ar(x["free"].i) + fem(f, "، فوجّه الجدد إلى غيره", "، فوجّه الجدد إلى غيرها")
        add("وقت " + x["name"].s + " يكاد يمتلئ", rest, "bolt", "/app/people/" + x["id"].s, 50)
    }
    let w: [Int] = report["weeks"].list.map { $0["n"].i }
    if w.count > 2 {
        let last: Int = w[w.count - 2]
        let prior: Int = w[w.count - 3]
        if last > prior && prior > 0 {
            add("الأسبوع الماضي أنشط ممّا قبله", meetingsText(last) + " بعد " + ar(prior), "chart", "/app/report", 20)
        }
    }
    return say
}
private func pulseFree(_ places: J?) -> [[Int]: Int] {
    guard let all = places else { return [:] }
    let parts: [(Int, Int)] = [(0, 720), (720, 1020), (1020, 1440)]
    var free: [[Int]: Int] = [:]
    for x in all["sheikhs"].list {
        for h in x["hours"].list {
            for p in 0..<parts.count {
                let m: Int = min(parts[p].1, h["b"].i) - max(parts[p].0, h["a"].i)
                if m > 0 { free[[h["d"].i, p], default: 0] += m }
            }
        }
    }
    for h in all["halaqat"].list {
        for t in h["times"].times {
            let p: Int = t.m < 720 ? 0 : (t.m < 1020 ? 1 : 2)
            free[[t.d, p], default: 0] -= h["duration"].i
        }
    }
    return free.mapValues { max(0, $0) }
}

// ───── Stations on the way ─────
/// [share]: how much of the way to it is behind him, 1 when he has reached it.
struct Station { let t: String, sub: String, icon: String, share: Double }
/// What he has reached and what comes next, from what his sheikh heard.
func stationsOf(turns: [J], days: [Int], run: Int, came: Int) -> [Station] {
    var pages = Set<Int>()
    var ayat = Set<Int>()
    var fine = 0
    for t in turns {
        if t["rating"].i == 4 { fine += 1 }
        guard t["kind"].s != "tafsir", let x = t["span"].span, x.from.s > 0, x.to.s > 0 else { continue }
        for p in x.pages { pages.insert(p) }
        let a: Int = x.from.index
        let b: Int = min(x.to.index, a + 700)
        if a <= b {
            for i in a...b { ayat.insert(i) }
        }
    }
    var whole: [Int] = []
    for s in 1...114 {
        let a: Int = Ref(s, 1).index
        let heard: Bool = (a..<(a + AYAT[s - 1])).allSatisfy { ayat.contains($0) }
        if heard { whole.append(s) }
    }
    let longest: Int = max(run, best(days))
    func st(_ t: String, _ sub: String, _ icon: String, _ n: Int, _ of: Int) -> Station {
        Station(t: t, sub: sub, icon: icon, share: min(1, Double(n) / Double(of)))
    }
    var surah: String = "تُسمِعها شيخك كلّها"
    if let s = whole.first { surah = "سورة " + SURAHS[s - 1] }
    var out: [Station] = []
    out.append(st("أوّل لقاء", "بدأت الطريق", "live", came, 1))
    out.append(st("أوّل سورةٍ كاملة", surah, "star", whole.count, 1))
    out.append(st("سبعة أيّامٍ متواصلة", "مع القرآن كلّ يوم", "flame", longest, 7))
    out.append(st("عشر صفحات", "سمعها شيخك", "page", pages.count, 10))
    out.append(st("خمسة تقديرات «ممتاز»", "من شيخك", "heart", fine, 5))
    out.append(st("جزءٌ كامل", "عشرون صفحة", "bookmark", pages.count, 20))
    out.append(st("ثلاثون يومًا متواصلًا", "عادةٌ لا تنقطع", "flame", longest, 30))
    out.append(st("عشرون لقاءً", "صحبةٌ مباركة", "people", came, 20))
    out.append(st("خمسة أجزاء", "مئة صفحة", "mushaf", pages.count, 100))
    out.append(st("نصف القرآن", "ثلاثمئةٍ وصفحتان", "path", pages.count, 302))
    out.append(st("القرآن كلّه", "ستّمئةٍ وأربع صفحات", "ring", pages.count, 604))
    return out
}
/// The longest unbroken run of days.
func best(_ days: [Int]) -> Int {
    var top = 0
    var n = 0
    var last = -9
    for d in Set(days).sorted() {
        n = d == last + 1 ? n + 1 : 1
        last = d
        top = max(top, n)
    }
    return top
}
