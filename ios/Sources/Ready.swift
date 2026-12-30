import AVFoundation
import SwiftUI

// ───── «هل هاتفي جاهز؟»: the network, the microphone and the speaker, tried before the sheikh is waiting ─────
enum Readiness {
    static var at: Int { UserDefaults.standard.integer(forKey: "ready") }
    static func fine(_ now: Int) -> Bool { now - at < 14 * DAY }
    static func keep() { UserDefaults.standard.set(nowMs(), forKey: "ready") }
}
@MainActor private final class Probe {
    private var rec: AVAudioRecorder?
    private var used = false
    private var player: AVAudioPlayer?
    private let file = URL.temporaryDirectory.appending(path: "probe.m4a")
    func begin() -> Bool {
        used = true; let s = AVAudioSession.sharedInstance()
        do {
            try s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth]); try s.setActive(true)
            let set: [String: Any] = [AVFormatIDKey: Int(kAudioFormatMPEG4AAC), AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1]
            let r = try AVAudioRecorder(url: file, settings: set); r.isMeteringEnabled = true; if !r.record() { return false }
            rec = r; return true
        } catch { return false }
    }
    func level() -> Double { guard let r = rec else { return 0 }; r.updateMeters(); return max(0, min(1, (Double(r.averagePower(forChannel: 0)) + 48) / 42)) }
    func end() { rec?.stop(); rec = nil }
    func play() { player = try? AVAudioPlayer(contentsOf: file); player?.play() }
    func forget() { end(); player?.stop(); player = nil; try? FileManager.default.removeItem(at: file); if used && Store.shared.live == nil { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) } }
}
struct ReadyScreen: View {
    /// 0 not yet, 1 now, 2 good, 3 needs a hand.
    private struct Trial: Identifiable { let id: String, icon: String; var state = 0; var say = "" }
    @State private var l: [Trial] = [Trial(id: "الشبكة", icon: "bolt"), Trial(id: "المايك", icon: "mic"), Trial(id: "السمّاعة", icon: "sound"), Trial(id: "البطارية والإشعارات", icon: "bell")]
    @State private var step = 0
    @State private var level: Double = 0
    @State private var ask = false
    @State private var bell = true
    @State private var probe = Probe()
    @State private var going: Task<Void, Never>?
    private var good: Bool { step == 2 && !l.contains { $0.state != 2 } }
    var body: some View {
        Page { desk; list; if step == 2 && !bell { Btn("افتح إعدادات الإشعارات", .soft, icon: "bell") { Store.shared.go("/app/alerts") } } }
            .onDisappear { going?.cancel(); probe.forget(); if step == 1 { step = 0; ask = false; for i in l.indices { l[i].state = 0; l[i].say = "" } } }
    }
    private var title: String {
        if l[1].state == 1 { return g("قل: بسم الله الرحمن الرحيم", "قولي: بسم الله الرحمن الرحيم") }
        if ask { return "هل سمعت صوتك واضحًا؟" }
        return step == 0 ? g("جرّب هاتفك قبل اللقاء", "جرّبي هاتفك قبل اللقاء") : good ? "هاتفك جاهزٌ للقاء" : step == 2 ? "بقي شيءٌ يُصلَح" : "لحظة…"
    }
    private var sub: String { step == 0 ? "الشبكة والمايك والسمّاعة، في نصف دقيقة" : good ? "نراك على خير" : step == 2 ? g("انظر ما عليه علامة، ثم أعد الفحص", "انظري ما عليه علامة، ثم أعيدي الفحص") : "ما تقوله لا يخرج من هاتفك" }
    private var sign: String { good ? "check" : step == 2 ? "eye" : "phones" }
    private var desk: some View {
        Deep {
            VStack(spacing: 11) {
                if l[1].state == 1 { Wave(on: true, color: Tones.pale, n: 23) { 0.15 + level * 0.85 }.frame(width: 230, height: 70) }
                else { Icon(sign, 40, Tones.pale, weight: good ? 2.6 : 1.7).frame(width: 84, height: 84).background(Color.white.opacity(0.14), in: Circle()) }
                Txt(title, .headline, .white, center: true); Txt(sub, .body, .white, center: true)
                if ask { HStack(spacing: 9) { Btn("نعم", .go, icon: "check") { answer(true) }; Btn("لا", .light) { answer(false) } } }
                else if step != 1 { Btn(step == 0 ? "ابدأ الفحص" : "أعد الفحص", good ? .light : .go, icon: step == 0 ? "play" : "refresh") { begin() } }
            }.frame(maxWidth: .infinity)
        }
    }
    private func said(_ x: Trial) -> String { x.say.isEmpty ? (x.state == 1 ? "نجرّبها الآن…" : "لم تُجرَّب بعد") : x.say }
    private var list: some View { Card { VStack(spacing: 0) { ForEach(Array(l.enumerated()), id: \.offset) { i, x in if i > 0 { Sep() }; Line(x.id, said(x), x.icon, x.state == 2) { mark(x.state) } } } } }
    @ViewBuilder private func mark(_ s: Int) -> some View {
        if s == 1 { Wave(on: true, n: 7) { 0.6 }.frame(width: 34, height: 22) }
        else if s == 3 { Icon("edit", 15).frame(width: 27, height: 27).background(Tint2, in: Circle()) }
        else { Tick(s == 2) }
    }
    private func put(_ i: Int, _ ok: Bool, _ say: String) { l[i].say = say; l[i].state = ok ? 2 : 3 }
    private func answer(_ ok: Bool) { ask = false; put(2, ok, ok ? g("تسمع بوضوح", "تسمعين بوضوح") : "ارفع صوت الهاتف، أو أعد وصل سمّاعتك"); Task { await last() } }
    private func begin() { step = 1; ask = false; for i in l.indices { l[i].state = 0; l[i].say = "" }; going = Task { await run() } }
    private func network() async {
        l[0].state = 1; var times: [Int] = []
        for i in 0..<5 { let t = nowMs(); if (try? await Api.get("/me")) != nil, i > 0 { times.append(nowMs() - t) } }
        times.sort()
        guard !times.isEmpty else { put(0, false, "لا اتصال. افتح الواي فاي أو البيانات"); return }
        let mid: Int = times[times.count / 2]
        put(0, mid < 900, mid < 350 ? "سريعةٌ تكفي الصوت والصورة" : mid < 900 ? "تكفي الصوت، والأفضل أن تقترب من الواي فاي" : "بطيئة. اقترب من الواي فاي، أو أغلق ما يحمّل")
    }
    private func run() async {
        await network(); if Task.isCancelled { return }
        guard await AVAudioApplication.requestRecordPermission() else { let host: Bool = Store.shared.me?.sheikh == true; put(1, false, host ? g("اسمح بالمايك، فبدونه لا يسمعك طالبك", "اسمحي بالمايك، فبدونه لا تسمعك طالبتك") : g("اسمح بالمايك، فبدونه لا يسمعك شيخك", "اسمحي بالمايك، فبدونه لا تسمعك معلّمتك")); put(2, false, "تُجرَّب بعد المايك"); await last(); return }
        l[1].state = 1; Recite.shared.stop(); if Ear.shared.on { Ear.shared.stop() }
        guard probe.begin() else { put(1, false, "يستعمله تطبيقٌ آخر. أغلقه ثم أعد"); put(2, false, "تُجرَّب بعد المايك"); await last(); return }
        var top: Double = 0
        for _ in 0..<45 { try? await Task.sleep(for: .milliseconds(90)); if Task.isCancelled { return }; level = probe.level(); top = max(top, level) }
        level = 0; probe.end(); let heard: Bool = top > 0.35
        put(1, heard, heard ? "صوتك يصل واضحًا" : "لا يلتقط صوتك. أبعد ما يغطّيه، واقترب منه")
        if !heard { put(2, false, "تُجرَّب بعد المايك"); await last(); return }
        l[2].state = 1; l[2].say = AVAudioSession.sharedInstance().outputVolume < 0.25 ? "صوت هاتفك منخفض، فارفعه" : "تسمع الآن ما قلته"
        probe.play()
        try? await Task.sleep(for: .seconds(2.6)); if !Task.isCancelled { ask = true }
    }
    private func last() async {
        bell = await Notify.allowed(); let d = UIDevice.current; d.isBatteryMonitoringEnabled = true
        let left: Int = Int((d.batteryLevel * 100).rounded()), low: Bool = left >= 0 && left <= 20 && d.batteryState == .unplugged
        put(3, !low && bell, low ? "بقي \(ar(left))٪، فاشحن هاتفك قبل اللقاء" : bell ? "كلاهما بخير" : "الإشعارات مغلقة، فلن يصلك التذكير")
        step = 2; if !l.prefix(3).contains(where: { $0.state != 2 }) { Readiness.keep() }
    }
}
/// Beside the first meetings, until the phone has been tried once.
struct ReadyLine: View {
    let d: J
    private var near: Bool {
        let now = Store.shared.tick, l: [Int] = d["halaqat"].list.map { $0["next"].i }.filter { $0 > now }
        guard let next = l.min() else { return false }
        return next - now <= DAY && !Readiness.fine(now) && UserDefaults.standard.bool(forKey: "started") // among the first steps until they are done
    }
    var body: some View { if near { Card(pad: 12) { Line("هل هاتفك جاهزٌ للقاء؟", g("جرّب الشبكة والمايك والسمّاعة في نصف دقيقة", "جرّبي الشبكة والمايك والسمّاعة في نصف دقيقة"), "phones", true, act: { Store.shared.go("/app/ready") }) { Icon("next", 17) } } } }
}

// ───── «لوحة اليوم»: every sheikh a line, every meeting a block in its hour, and now a line across them ─────
/// Meetings at one hour stand under each other.
func lanes(_ l: [Meet]) -> [[Meet]] {
    var out: [[Meet]] = []
    for x in l.sorted(by: { $0.at < $1.at }) {
        if let i = out.firstIndex(where: { let e = $0[$0.count - 1]; return e.at + e.h["duration"].i * MIN <= x.at }) { out[i].append(x) } else { out.append([x]) }
    }
    return out
}
struct BoardScreen: View {
    var body: some View { Page(Store.shared.home) { Load(Store.shared.home) { d in BoardBody(d: d) } } }
}
private struct BoardBody: View {
    let d: J
    @State private var at = -1
    @State private var open: Meet?
    private var now: Int { Store.shared.tick }
    /// The first day of the seven that has a meeting, until he chooses another.
    private var first: Int {
        let from: Int = midnight(now), l: [Meet] = agenda(d["halaqat"].list, from, from + 7 * DAY, now, [], d["excuses"].list).filter { $0.state != "off" }
        return l.first.map { (midnight($0.at) - from) / DAY } ?? 0
    }
    private var here: Int { at < 0 ? first : at }
    private func name(_ i: Int) -> String { i == 0 ? "اليوم" : i == 1 ? "غدًا" : DAYS[weekDay(midnight(now) + i * DAY, AMMAN)] }
    var body: some View {
        let start: Int = midnight(now) + here * DAY
        let l: [Meet] = agenda(d["halaqat"].list, start, start + DAY, now, d["met"].list, d["excuses"].list).filter { $0.state != "off" }
        VStack(alignment: .leading, spacing: 15) {
            Side { ForEach(0..<7, id: \.self) { i in Chip(name(i), here == i) { at = i } } }
            if l.isEmpty { Card { Nothing("calendar", "لا لقاءات في هذا اليوم") } }
            else { if here == 0 { facts(l) }; DayBoard(l: l, start: start, now: now) { open = $0 }.id(start); legend }
        }.sheet(item: $open) { x in about(x) }
    }
    private func n(_ l: [Meet], _ s: String) -> String { ar(l.filter { $0.state == s }.count) }
    private func facts(_ l: [Meet]) -> some View { Facts([Fact(n(l, "live"), "تجري الآن", "live", true), Fact(n(l, "late"), "تأخّرت", "clock"), Fact(n(l, "next"), "قادمة", "calendar"), Fact(n(l, "done"), "تمّت", "check", true)]) }
    private func key(_ c: Color, _ t: String) -> some View { HStack(spacing: 6) { Circle().fill(c).frame(width: 12, height: 12); Txt(t, .tiny) } }
    private var legend: some View { HStack(spacing: 13) { key(Leafy, "الآن"); key(Solid, "تأخّر"); key(Tint2, "قادم"); key(Wash, "تمّ") }.frame(maxWidth: .infinity) }
    private func about(_ x: Meet) -> some View {
        SheetBox(x.who, whenText(x.at, now) + "، " + minutes(x.h["duration"].i) + "، مع " + x.h["supervisor"].s) {
            if let s = x.h["portion"].span { Line(spanText(s), "وِرده", "mushaf", true) }
            if !x.reason.isEmpty { Note(x.reason) }
            Btn("ملفّه", .soft, icon: "people") { open = nil; Store.shared.go("/app/people/" + x.h["student"]["id"].s) }
        }
    }
}
private struct DayBoard: View {
    let l: [Meet], start: Int, now: Int, pick: (Meet) -> Void
    /// A short meeting still has room for its name.
    private var hour: CGFloat { (l.map { $0.h["duration"].i }.min() ?? 30) < 30 ? 200 : 116 }
    private func m(_ x: Int) -> Int { (x - start) / MIN }
    private var from: Int { (l.map { m($0.at) }.min() ?? 0) / 60 }
    private var to: Int { min(24, (l.map { m($0.at) + $0.h["duration"].i }.max() ?? 60) / 60 + 1) }
    private struct Row: Identifiable { let id: String; let l: [Meet] }
    private var rows: [Row] {
        var names: [String] = [], by: [String: [Meet]] = [:]
        for x in l { let n: String = x.h["supervisor"].yes ? x.h["supervisor"].s : "بلا شيخ"; if by[n] == nil { names.append(n) }; by[n, default: []].append(x) }
        return names.map { Row(id: $0, l: by[$0] ?? []) }
    }
    private func x(_ at: Int) -> CGFloat { hour * CGFloat(Double(m(at)) / 60 - Double(from)) }
    private var live: Bool { m(now) >= from * 60 && m(now) <= to * 60 }
    var body: some View {
        Card(pad: 0) {
            ScrollViewReader { r in
                ScrollView(.horizontal, showsIndicators: false) {
                    board.padding(.vertical, 14).padding(.horizontal, 16)
                }.onAppear { let h = m(now) / 60; if h > from && h < to { r.scrollTo(h - 1, anchor: .leading) } }
            }
        }
    }
    private var board: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) { ForEach(from..<to, id: \.self) { h in Txt(minutesClock(h * 60).replacingOccurrences(of: ":٠٠", with: ""), .tiny, lines: 1).frame(width: hour, alignment: .leading).id(h) } }.frame(height: 20)
            ForEach(rows) { x in VStack(alignment: .leading, spacing: 5) { Txt(x.id, .small, lines: 1); ForEach(Array(lanes(x.l).enumerated()), id: \.offset) { lane($0.element) } } }
        }
        .frame(width: hour * CGFloat(to - from), alignment: .leading)
        .background(alignment: .topLeading) { HStack(spacing: 0) { ForEach(from..<to, id: \.self) { _ in Rectangle().fill(Hair).frame(width: 1).frame(width: hour, alignment: .leading) } }.padding(.top, 26) }
        .overlay(alignment: .topLeading) { if live { VStack(spacing: 0) { Circle().fill(Leafy).frame(width: 10, height: 10); Rectangle().fill(Leafy).frame(width: 2.4) }.padding(.top, 17).padding(.leading, max(0, x(now) - 5)).allowsHitTesting(false) } }
    }
    private func lane(_ a: [Meet]) -> some View { ZStack(alignment: .topLeading) { Color.clear; ForEach(a) { block($0) } }.frame(height: 50) }
    private func tone(_ s: String) -> Color { switch s { case "live": Leafy; case "late": Solid; case "done": Wash; case "next": Tint2; default: Tint } }
    private func block(_ e: Meet) -> some View {
        let ink: Color = ["live", "late"].contains(e.state) ? .white : Purple
        let sub: String = e.state == "away" ? "غاب" : e.state == "missed" ? "لم يُعقد" : e.state == "sorry" ? "اعتذر" : String(clock(e.at).split(separator: " ").first ?? "")
        let wide: CGFloat = max(34, hour * CGFloat(e.h["duration"].i) / 60 - 4)
        return Button { buzz(); pick(e) } label: {
            VStack(alignment: .leading, spacing: 0) { Txt(callName(e.who), .tiny, ink, lines: 1); Txt(sub, .tiny, ink, lines: 1) }.padding(.horizontal, 9).frame(width: wide, height: 50, alignment: .leading).background(tone(e.state), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }.buttonStyle(.plain).padding(.leading, max(0, x(e.at)))
    }
}

// ───── Those with the sheikh, the ones who need him first ─────
/// What stands in this student's way now, or nothing.
@MainActor func needOf(_ h: J) -> String {
    if h["missed"].i > 0 { return g("غاب عن لقائه", "غابت عن لقائها") }
    if h["rating"].i == 1 { return g("يعيد وِرده", "تعيد وِردها") }
    if h["openMarks"].i > 2 { return count(h["openMarks"].i, "", "", "كلمات لم تثبت", "كلمةً لم تثبت") }
    if h["practised"].i == 0 && h["portion"].span != nil && h["kind"].s != "tafsir" { return g("لم يتدرّب هذا الأسبوع", "لم تتدرّب هذا الأسبوع") }
    return ""
}
struct StudentsScreen: View {
    @State private var find = ""
    @State private var only = ""
    private var now: Int { Store.shared.tick }
    var body: some View { Page(Store.shared.home) { Load(Store.shared.home) { d in list(sorted(d["halaqat"].list.filter { !$0["student"].no })) } } }
    private func when(_ h: J) -> Int { let n = h["next"].i; return n > 0 ? n : Int.max }
    private func sorted(_ l: [J]) -> [J] { l.sorted { when($0) < when($1) } }
    private func fits(_ h: J, _ w: String) -> Bool {
        switch w { case "today": return h["next"].yes && amman(h["next"].i) == amman(now); case "need": return !needOf(h).isEmpty; case "great": return h["rating"].i == 4; default: return true }
    }
    private var ways: [(String, String)] { [("", "الكلّ"), ("today", "اليوم"), ("need", g("يحتاج عنايتك", "تحتاج عنايتك")), ("great", "أتقن")] }
    private func chips(_ all: [J]) -> some View { Side { ForEach(ways, id: \.0) { w in chip(w.0, w.1, all.filter { fits($0, w.0) }.count) } } }
    @ViewBuilder private func chip(_ w: String, _ t: String, _ n: Int) -> some View { if w.isEmpty || n > 0 { Chip(t + " " + ar(n), only == w) { only = w } } }
    private func list(_ all: [J]) -> some View {
        let k: String = Quran.plain(find.trimmingCharacters(in: .whitespaces))
        let l: [J] = all.filter { fits($0, only) && (k.isEmpty || Quran.plain($0["student"]["name"].s).contains(k)) }
        return VStack(alignment: .leading, spacing: 15) {
            if all.isEmpty { Card { Nothing("people", g("لا طلاب بعد", "لا طالبات بعد"), "يظهرون هنا حين تضعهم الإدارة معك.") } }
            else {
                if all.count > 6 { Field("ابحث بالاسم", $find) }
                chips(all); if l.isEmpty { Card { Nothing("people", "لا أحد هنا") } }
                ForEach(l.map { Item($0) }) { StudentRow(h: $0.j) }
                Txt("الحلقة حول الاسم: أيّام التدرّب من آخر سبعة.", .caption)
            }
        }
    }
}
private struct StudentRow: View {
    let h: J
    private var about: String { (h["next"].yes ? whenText(h["next"].i) : "بلا موعد") + "، " + (h["portion"].span.map(spanText) ?? "بلا وِرد") }
    var body: some View {
        let n: String = h["student"]["name"].s, need: String = needOf(h)
        Button { buzz(); Store.shared.go("/app/students/" + h["student"]["id"].s) } label: {
            Card(pad: 13) {
                HStack(spacing: 13) {
                    Ring(Double(h["practised"].i) / 7, 58, 4.5) { Ava(n, Store.shared.me?.f ?? false, 44) }
                    VStack(alignment: .leading, spacing: 1) { Txt(n, .medium, lines: 1); Txt(about, .caption); if !need.isEmpty { Pill(need, Tint2).padding(.top, 4) } }.frame(maxWidth: .infinity, alignment: .leading)
                    Rate(h["rating"].i)
                }
            }
        }.buttonStyle(.plain)
    }
}
