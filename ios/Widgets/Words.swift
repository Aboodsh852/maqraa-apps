import Foundation

// Numbers, days and hours in the app's own words, as Domain.swift says them. The widgets are built apart from the app.

let MIN = 60_000, HOUR = 3_600_000, DAY = 86_400_000
let ARABIC = Locale(identifier: "ar_JO@numbers=arab")
private let DAYS: [String] = ["الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"]

func ms(_ d: Date) -> Int { Int((d.timeIntervalSince1970 * 1000).rounded()) }
func stamp(_ ms: Int) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }

/// Arabic digits.
func ar(_ s: String) -> String {
    var out = ""
    for c in s.unicodeScalars {
        if c.value >= 48, c.value <= 57, let d = Unicode.Scalar(c.value + 0x630) { out.unicodeScalars.append(d) } else { out.unicodeScalars.append(c) }
    }
    return out
}
func ar(_ n: Int) -> String { ar(String(n)) }
func count(_ n: Int, _ one: String, _ two: String, _ few: String, _ many: String) -> String {
    if n == 1 { return one }
    if n == 2 { return two }
    let r = n % 100
    return ar(n) + " " + (r >= 3 && r <= 10 ? few : many)
}

/// Whose clock the words follow: the student's own, and Amman's for the staff.
struct Place {
    let zone: TimeZone
    static let amman = Place(zone: TimeZone(secondsFromGMT: 10_800) ?? TimeZone.current)
    static func of(_ role: String) -> Place { role.isEmpty || role == "student" ? Place(zone: TimeZone.current) : amman }

    private var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = zone; return c }
    private func moved(_ at: Int) -> Int { at + zone.secondsFromGMT(for: stamp(at)) * 1000 }
    /// Days since 1970 on this clock.
    func day(_ at: Int) -> Int { moved(at) / DAY }
    private func minute(_ at: Int) -> Int { moved(at) % DAY / MIN }
    func midnight(after d: Date) -> Date {
        let c = calendar, start = c.startOfDay(for: d)
        return c.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
    }

    /// «٧:٠٠»
    func time(_ at: Int) -> String {
        let m = minute(at), h = m / 60 % 12, r = m % 60
        let left: String = String(h == 0 ? 12 : h), right: String = r < 10 ? "0" + String(r) : String(r)
        return ar(left + ":" + right)
    }
    /// «مساءً»
    func part(_ at: Int) -> String { let m = minute(at); if m < 720 { return "صباحًا" }; return m < 780 ? "ظهرًا" : "مساءً" }
    /// «اليوم», «غدًا», the day's name within the week, and then its date.
    func word(_ at: Int, _ now: Int) -> String {
        let to = day(at), far = to - day(now)
        if far <= 0 { return "اليوم" }
        if far == 1 { return "غدًا" }
        if far < 7 { return DAYS[(to + 4) % 7] }
        let f = DateFormatter(); f.calendar = calendar; f.locale = ARABIC; f.timeZone = zone; f.dateFormat = "d MMMM"
        return f.string(from: stamp(at))
    }
}
