import Foundation

// The questions both apps must answer alike, put to Brain.swift as the Android test brain() puts them to Brain.kt.
// .github/workflows/logic.yml copies this file to main.swift, compiles it with Domain.swift, Tables.swift and Brain.swift,
// and runs it on shared/cases.json: every wrong answer is printed on its own line, and any of them ends it with 1.

struct Exam {
    let j: J
    var bad: [String] = []
    init(_ j: J) { self.j = j }

    private mutating func wrong(_ what: String, _ want: String, _ got: String) {
        bad.append(what + ": wanted " + want + ", got " + got)
    }
    // What a case does not say is not asked.
    private mutating func words(_ what: String, _ want: J, _ got: String) {
        if !want.no && want.s != got { wrong(what, want.s, got) }
    }
    private mutating func number(_ what: String, _ want: J, _ got: Int) {
        if !want.no && want.i != got { wrong(what, String(want.i), String(got)) }
    }
    private func placeText(_ x: Span?) -> String {
        guard let s = x else { return "no place" }
        let from: String = "\(s.from.s):\(s.from.a)"
        let to: String = "\(s.to.s):\(s.to.a)"
        return from + "-" + to
    }

    mutating func sentences() {
        let today: Int = j["today"].i
        let now: Int = j["now"].i
        for x in j["wish"].list {
            let role: String = x[0].s
            let said: String = x[1].s
            let people: [(String, String)] = j["people"][role].list.map { ($0[0].s, $0[1].s) }
            let at: String = "«" + said + "» "
            guard let w = wish(said, role, people, today: today, now: now) else {
                bad.append(at + "nothing")
                continue
            }
            let e: J = x[2]
            words(at + "kind", e["kind"], w.kind)
            words(at + "who", e["who"], w.who)
            words(at + "text", e["text"], w.text)
            words(at + "span", e["span"], placeText(w.span))
            number(at + "day", e["day"], w.day)
            number(at + "last", e["last"], w.last)
            number(at + "minute", e["minute"], w.minute)
            number(at + "page", e["page"], w.page)
            let sure: Bool = (e["sure"].v as? Bool) ?? e["sure"].yes
            if !e["sure"].no && sure != w.sure { wrong(at + "sure", String(sure), String(w.sure)) }
        }
    }

    mutating func recitations() {
        let l: [J] = j["follow"].list
        for n in 0..<l.count {
            let x: J = l[n]
            let t = Follow.Track(x["text"].s.components(separatedBy: " "), first: true)
            t.begin()
            let says: [J] = x["says"].list
            for i in 0..<says.count {
                t.hear(says[i].s)
                number("follow \(n + 1).\(i + 1)", x["done"][i], t.done)
            }
            number("follow \(n + 1) unsure", x["unsure"], t.unsure().count)
        }
    }

    mutating func sums() {
        let new = Span(67, 19, 67, 25)
        let old = Span(66, 1, 66, 12)
        for m in [15, 20, 30, 45, 60] {
            var sum = 0
            for p in planOf(kind: "hifz", minutes: m, portion: new, review: old, open: 4, first: false) { sum += p.minutes }
            if sum != m { wrong("the plan of \(m) minutes", String(m), String(sum)) }
        }
        let k = Khatma(start: 100, days: 30, at: 1, log: [:], minute: -1, round: 1)
        if k.due(100) != 21 { wrong("khatma, the first day", "21", String(k.due(100))) }
        if k.to(22, 100).due(100) != 0 { wrong("khatma, after the day's share", "0", String(k.to(22, 100).due(100))) }
        if k.due(110) <= 21 { wrong("khatma, ten days missed", "more than 21", String(k.due(110))) }
        let kept: Khatma = k.to(50, 103)
        if Khatma(text: kept.text) != kept { wrong("khatma, kept and read again", kept.text, "another") }
    }
}

/// The sheikh's word for every rating, to a man and to a woman: for the eye, nothing here is right or wrong.
func printNotes() {
    let marks: [(String, Ref)] = [("k.madd", Ref(67, 19)), ("k.ghunna", Ref(67, 21))]
    for f in [false, true] {
        for r in 1...4 {
            print((f ? "a woman" : "a man") + ", rating \(r)")
            let l: [String] = Say.notes(name: f ? "مريم" : "يوسف", f: f, kind: "hifz", span: Span(67, 19, 67, 25), rating: r, j: 4 - r, k: 2, t: 1, marks: r > 2 ? [] : marks)
            for x in l { print("  " + x) }
        }
    }
}

/// The follower runs on the phone's main thread at every partial result: how long it takes with a thousand words expected.
func printPace(_ j: J) {
    var text: [String] = []
    for x in j["follow"].list { text.append(contentsOf: x["text"].s.components(separatedBy: " ")) }
    if text.isEmpty { return }
    var all: [String] = []
    while all.count < 1000 { all.append(contentsOf: text) }
    let track = Follow.Track(all, loose: true)
    track.begin()
    var said: String = ""
    var most: Double = 0
    for i in 300..<390 {
        said += all[i] + " "
        let start: Double = Date().timeIntervalSince1970
        track.hear(said)
        most = max(most, Date().timeIntervalSince1970 - start)
    }
    print("\(all.count) words expected, 90 said: the slowest result took \(Int(most * 1_000_000)) microseconds")
}

func runExam() -> Int32 {
    let path: String = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "shared/cases.json"
    guard let data = FileManager.default.contents(atPath: path), let read = try? JSONSerialization.jsonObject(with: data) else {
        print("cannot read " + path)
        return 1
    }
    let j = J(read)
    var exam = Exam(j)
    exam.sentences()
    exam.recitations()
    exam.sums()
    printNotes()
    printPace(j)
    for x in exam.bad { print("WRONG " + x) }
    let asked: Int = j["wish"].list.count
    let heard: Int = j["follow"].list.count
    print("\(asked) sentences and \(heard) recitations: \(exam.bad.count) wrong")
    return exam.bad.isEmpty && asked > 0 && heard > 0 ? 0 : 1
}

exit(runExam())
