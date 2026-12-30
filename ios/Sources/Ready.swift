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
        Page(sky: sky) { list; if step == 2 && !bell { InkLink(g("افتح إعدادات الإشعارات", "افتحي إعدادات الإشعارات"), "bell") { Store.shared.go("/app/alerts") } } }
            .onDisappear { going?.cancel(); probe.forget(); if step == 1 { step = 0; ask = false; for i in l.indices { l[i].state = 0; l[i].say = "" } } }
    }
    private var title: String {
        if l[1].state == 1 { return g("قل: بسم الله الرحمن الرحيم", "قولي: بسم الله الرحمن الرحيم") }
        if ask { return g("هل سمعت صوتك واضحًا؟", "هل سمعتِ صوتك واضحًا؟") }
        return step == 0 ? g("جرّب هاتفك قبل اللقاء", "جرّبي هاتفك قبل اللقاء") : good ? "هاتفك جاهزٌ للقاء" : step == 2 ? "بقي شيءٌ يُصلَح" : "لحظة…"
    }
    private var sub: String { step == 0 ? "الشبكة والمايك والسمّاعة، في نصف دقيقة" : good ? "نراك على خير" : step == 2 ? g("انظر ما عليه علامة، ثم أعد الفحص", "انظري ما عليه علامة، ثم أعيدي الفحص") : "ما تقوله لا يخرج من هاتفك" }
    /// Four seats, one for each thing tried: green when it is well, white while it is tried. While he speaks it is his own voice.
    private var sky: Low {
        var x = Low(say: title, line: sub)
        if l[1].state == 1 { x = x.live(30) { Wave(on: true, color: .white, n: 37) { 0.15 + level * 0.85 }.frame(height: 30) } }
        else { x = x.groups(l.map { seatOf(tick($0.state), 7) }) }
        x.tall = 58
        if ask { return x.sit(58) { HStack(spacing: 12) { SeamBtn(g("نعم، سمعته", "نعم، سمعتُه"), "check") { answer(true) }; Button { buzz(); answer(false) } label: { Words("لا", 17, .semibold).frame(width: 64, height: 58).background { Capsule().fill(SheetPaper).shadow(color: Below.opacity(0.22), radius: 11, y: 9) }.contentShape(Capsule()) }.buttonStyle(Sunk()) } } }
        if step == 1 { return x }
        return x.button(step == 0 ? g("ابدأ الفحص", "ابدئي الفحص") : g("أعد الفحص", "أعيدي الفحص"), step == 0 ? "play" : "refresh") { begin() }
    }
    private func tick(_ s: Int) -> Stick {
        switch s { case 2: return Stick(.done, 22); case 1: return Stick(.lit, 28); case 3: return Stick(.lit, 12); default: return Stick(.rest, 10) }
    }
    private func said(_ x: Trial) -> String { x.say.isEmpty ? (x.state == 1 ? "نجرّبها الآن…" : "لم تُجرَّب بعد") : x.say }
    private var list: some View { Ruled(l) { x in Line(x.id, said(x), x.icon, x.state == 2) { mark(x.state) } } }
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
    @State private var at = -1
    @State private var open: Meet?
    private var url: String { Store.shared.home }
    private var now: Int { Store.shared.tick }
    private func list(_ d: J, _ from: Int, _ to: Int) -> [Meet] { agenda(d["halaqat"].list, from, to, now, d["met"].list, d["excuses"].list).filter { $0.state != "off" } }
    /// The first day of the seven that has a meeting, until he chooses another.
    private func here(_ d: J) -> Int {
        if at >= 0 { return at }
        let from: Int = midnight(now)
        return list(d, from, from + 7 * DAY).first.map { (midnight($0.at) - from) / DAY } ?? 0
    }
    private func name(_ i: Int) -> String { i == 0 ? "اليوم" : i == 1 ? "غدًا" : DAYS[weekDay(midnight(now) + i * DAY, AMMAN)] }
    var body: some View {
        Page(url, sky: lowOf(url, high: 82) { sky($0) }) { Load(url) { d in content(d) } }.sheet(item: $open) { x in about(x) }
    }
    private func sky(_ d: J) -> Low {
        let from: Int = midnight(now), l: [Meet] = list(d, from, from + 7 * DAY), i: Int = here(d)
        let days: [WeekDay] = weekOf(from, names: ["اليوم", "غدًا"]) { x in l.filter { $0.at >= x && $0.at < x + DAY }.count }
        return Low().live(82, must: true) { Week(days, i) { at = $0 } }
    }
    @ViewBuilder private func content(_ d: J) -> some View {
        let i: Int = here(d), start: Int = midnight(now) + i * DAY, l: [Meet] = list(d, start, start + DAY)
        if l.isEmpty { Heading(i == 0 ? "لا لقاءات اليوم" : i == 1 ? "لا لقاءات غدًا" : "لا لقاءات يوم " + name(i)); Blank("calendar") }
        else {
            VStack(alignment: .leading, spacing: 8) { Heading(meetingsText(l.count) + (i < 2 ? " " : " يوم ") + name(i)); if i == 0 { counts(l) } }
            DayBoard(l: l, start: start, now: now) { open = $0 }.id(start)
        }
    }
    /// The count and the key of the colours at once. What is nothing is not said.
    private func counts(_ l: [Meet]) -> some View {
        func n(_ s: String) -> Int { l.filter { $0.state == s }.count }
        return Flow(gap: 22, line: 4) { one(Leafy, n("live"), "تجري الآن"); one(Solid, n("late"), "تأخّرت"); one(Tint2, n("next"), "قادمة"); one(dual(0xB7DDA6, 0x3F7A2E), n("done"), "تمّت") }.frame(maxWidth: .infinity, alignment: .leading)
    }
    @ViewBuilder private func one(_ c: Color, _ n: Int, _ t: String) -> some View {
        if n > 0 { HStack(spacing: 7) { Circle().fill(c).frame(width: 12, height: 12); Words(ar(n), 19, .bold, lines: 1); Words(t, 14, .regular, lines: 1) }.accessibilityElement(children: .combine) }
    }
    private func about(_ x: Meet) -> some View {
        SheetBox(x.who, whenText(x.at, now) + "، " + minutes(x.h["duration"].i) + "، مع " + x.h["supervisor"].s) {
            if !stateOf(x).isEmpty { Txt(stateOf(x), .medium) }
            if let s = x.h["portion"].span { Line(spanText(s), "وِرده", "mushaf", true) }
            if !x.reason.isEmpty { Note(x.reason) }
            Btn("ملفّه", .soft, icon: "people") { open = nil; Store.shared.go("/app/people/" + x.h["student"]["id"].s) }
        }
    }
}
private func stateOf(_ x: Meet) -> String { switch x.state { case "live": "يجري الآن"; case "late": "لم يُفتح بعد"; case "done": "تمّ"; case "away": "غاب"; case "missed": "لم يُعقد"; case "sorry": "اعتذر"; default: "" } }
/// Each sheikh's name over his line, each meeting in its hour, and now a line of dots across them. It opens on now, and the names stay while the hours slide.
private struct DayBoard: View {
    let l: [Meet], start: Int, now: Int, pick: (Meet) -> Void
    /// A short meeting still has room for its name.
    private var hour: CGFloat { (l.map { $0.h["duration"].i }.min() ?? 30) < 30 ? 200 : 104 }
    private let high: CGFloat = 42, named: CGFloat = 30, lane: CGFloat = 50
    private func m(_ x: Int) -> Int { (x - start) / MIN }
    private var from: Int { (l.map { m($0.at) }.min() ?? 0) / 60 }
    private var to: Int { min(24, (l.map { m($0.at) + $0.h["duration"].i }.max() ?? 60) / 60 + 1) }
    private struct Row: Identifiable { let id: String; let name: String; var l: [Meet]; var tall: Int = 1 }
    private var rows: [Row] {
        var out: [Row] = []
        for x in l {
            let name: String = x.h["supervisor"].yes ? x.h["supervisor"].s : "بلا شيخ", own: String = x.h["supervisorId"].s, id: String = own.isEmpty ? name : own
            if let i = out.firstIndex(where: { $0.id == id }) { out[i].l.append(x) } else { out.append(Row(id: id, name: name, l: [x])) }
        }
        return out.map { r in Row(id: r.id, name: r.name, l: r.l, tall: max(1, lanes(r.l).count)) }
    }
    private func x(_ at: Int) -> CGFloat { hour * CGFloat(Double(m(at)) / 60 - Double(from)) }
    private var live: Bool { m(now) >= from * 60 && m(now) <= to * 60 }
    var body: some View {
        let all: [Row] = rows
        ScrollViewReader { r in
            Glide { board(all).padding(.horizontal, 24).padding(.bottom, 6) }
                .overlay(alignment: .topLeading) { names(all).padding(.leading, 24).allowsHitTesting(false) }
                .task { let h: Int = m(now) / 60; if h > from && h < to { try? await Task.sleep(for: .milliseconds(60)); r.scrollTo(h - 1, anchor: .trailing) } }
        }.padding(.horizontal, -24)
    }
    /// They lie over the board, each in the empty height left for it there.
    private func names(_ all: [Row]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Color.clear.frame(width: 1, height: 20)
            ForEach(all) { r in VStack(alignment: .leading, spacing: 0) { Words(r.name, 15, .semibold, lines: 1).padding(.trailing, 10).background(SheetPaper.opacity(0.9)).frame(height: named); Color.clear.frame(width: 1, height: lane * CGFloat(r.tall)) } }
        }.accessibilityHidden(true)
    }
    private func board(_ all: [Row]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 0) { ForEach(from..<to, id: \.self) { h in Words(ar(h % 12 == 0 ? 12 : h % 12), 14, .semibold, lines: 1).frame(width: hour, alignment: .leading).id(h) } }.frame(height: 20)
            ForEach(all) { r in
                VStack(alignment: .leading, spacing: 0) { Color.clear.frame(width: 1, height: named); ForEach(Array(lanes(r.l).enumerated()), id: \.offset) { track($0.element) } }.accessibilityElement(children: .contain).accessibilityLabel(r.name)
            }
        }
        .frame(width: hour * CGFloat(to - from), alignment: .leading)
        .overlay(alignment: .topLeading) { if live { NowDots().padding(.top, 24).padding(.leading, max(0, x(now) - 1)) } }
    }
    private func track(_ a: [Meet]) -> some View { ZStack(alignment: .leading) { LaneDots().frame(height: 3); ForEach(a) { block($0) } }.frame(height: lane) }
    private func block(_ e: Meet) -> some View {
        let live: Bool = e.state == "live", late: Bool = e.state == "late", wide: CGFloat = max(38, hour * CGFloat(e.h["duration"].i) / 60 - 6)
        let told: String = [e.who, clock(e.at), stateOf(e)].filter { !$0.isEmpty }.joined(separator: "، ")
        return Button { buzz(); pick(e) } label: {
            Text(callName(e.who)).font(.custom((live ? Plex.bold : Plex.medium).rawValue, fixedSize: 15)).foregroundStyle(late ? .white : Purple).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 7).frame(width: wide, height: high)
                .background { ground(e.state) }.background { Capsule().fill(SheetPaper).padding(-4) }.contentShape(Capsule())
        }.buttonStyle(Sunk()).padding(.leading, max(0, x(e.at) + 3)).accessibilityLabel(told)
    }
    @ViewBuilder private func ground(_ s: String) -> some View {
        switch s {
        case "live": Capsule().fill(SheetPaper).overlay { Capsule().strokeBorder(Leafy, lineWidth: 2.8) }
        case "late": Capsule().fill(PurpleFill)
        case "done": Capsule().fill(Wash)
        case "next": Capsule().fill(Tint2)
        default: Capsule().fill(Tint).overlay { Capsule().strokeBorder(Tint2, lineWidth: 1.4) }
        }
    }
}
private struct NowDots: View {
    var body: some View {
        Canvas { c, z in
            var q = Path(); q.move(to: CGPoint(x: 1, y: 1)); q.addLine(to: CGPoint(x: 1, y: z.height))
            c.stroke(q, with: .color(LitTick), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 5]))
        }.frame(width: 2).allowsHitTesting(false).accessibilityHidden(true)
    }
}
private struct LaneDots: View {
    var body: some View {
        Canvas { c, z in
            var q = Path(); q.move(to: CGPoint(x: 1.2, y: z.height / 2)); q.addLine(to: CGPoint(x: z.width, y: z.height / 2))
            c.stroke(q, with: .color(Tint2), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, dash: [0.1, 8.8]))
        }.allowsHitTesting(false).accessibilityHidden(true)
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
    private var url: String { Store.shared.home }
    private func pupils(_ d: J) -> [J] { d["halaqat"].list.filter { !$0["student"].no }.sorted { when($0) < when($1) } }
    var body: some View {
        Page(url, sky: lowOf(url, high: 30, tall: 48) { sky(pupils($0)) }) { Load(url) { d in list(pupils(d)) } }
            .onChange(of: Store.shared.text, initial: true) { _, t in if t == "=need" { only = "need"; find = ""; Store.shared.text = "" } } // «كلّهم» of the first page
    }
    private func when(_ h: J) -> Int { let n: Int = nextAt(h, now); return n > 0 ? n : Int.max }
    private func today(_ h: J) -> Bool { let n: Int = nextAt(h, now); return n > 0 && amman(n) == amman(now) }
    private func fits(_ h: J, _ w: String) -> Bool {
        switch w { case "today": return today(h); case "need": return !needOf(h).isEmpty; case "great": return h["rating"].i == 4; default: return true }
    }
    /// How many need him, and seven ticks for each of them: the days practised of the last seven, in the order of the list.
    private func sky(_ all: [J]) -> Low {
        let f: Bool = Store.shared.me?.f ?? false
        if all.isEmpty { return Low(say: g("لا طلاب بعد", "لا طالبات بعد"), line: g("يظهرون هنا حين تضعهم الإدارة معك", "يظهرن هنا حين تضعهنّ الإدارة معكِ")) }
        let need: [J] = all.filter { fits($0, "need") }, today: Int = all.filter { fits($0, "today") }.count
        let who: String = f ? hersOf(all.count) : hisOf(all.count)
        let meets: String = f ? theseOf(today, "واحدةٌ لقاؤها اليوم", "اثنتان لقاؤهما اليوم", "لقاؤهنّ اليوم", "لقاؤهنّ اليوم", f: true) : theseOf(today, "واحدٌ لقاؤه اليوم", "اثنان لقاؤهما اليوم", "لقاؤهم اليوم", "لقاؤهم اليوم")
        var x = Low()
        if need.isEmpty {
            x.say = all.count == 1 ? g("معك طالبٌ واحد", "معك طالبةٌ واحدة") : all.count == 2 ? g("معك طالبان", "معك طالبتان") : g("طلابك ", "طالباتك ") + who
            x.line = today > 0 ? meets : "لا لقاء اليوم"
        } else {
            x.say = f ? theseOf(need.count, "واحدةٌ تحتاج عنايتك", "اثنتان تحتاجان عنايتك", "يحتجن عنايتك", "طالبةً يحتجن عنايتك", f: true) : theseOf(need.count, "واحدٌ يحتاج عنايتك", "اثنان يحتاجان عنايتك", "يحتاجون عنايتك", "طالبًا يحتاجون عنايتك")
            let day: String = today > 0 ? meets : "لا لقاء اليوم"
            x.line = all.count > 1 ? "من " + who + "، و" + day : day
        }
        let shown: [J] = all.count > 12 && !need.isEmpty ? Array(need.prefix(14)) : Array(all.prefix(14))
        let beats: [[Stick]] = shown.map { (h: J) -> [Stick] in let n: Int = h["practised"].i; return (0..<7).map { $0 < n ? Stick(.done, 22) : Stick(.rest, 8) } }
        let ways: [(String, String)] = [("", "الكلّ"), ("today", "اليوم"), ("need", "عنايتك"), ("great", f ? "أتقنت" : "أتقن")]
        let l: [(String, String)] = ways.compactMap { (w: (String, String)) -> (String, String)? in
            let n: Int = all.filter { fits($0, w.0) }.count
            return w.0.isEmpty || n > 0 || only == w.0 ? (w.0, w.1 + " " + ar(n)) : nil
        }
        x = x.groups(beats, "أيّام التدرّب من آخر سبعةٍ لكلٍّ منهم")
        return l.count > 1 ? x.choose(l, only, stays: true) { only = $0 } : x
    }
    @ViewBuilder private func list(_ all: [J]) -> some View {
        let k: String = Quran.plain(find.trimmingCharacters(in: .whitespaces))
        let l: [J] = all.filter { fits($0, only) && (k.isEmpty || Quran.plain($0["student"]["name"].s).contains(k)) }
        if all.isEmpty { Blank("people") } else {
            VStack(spacing: 8) {
                if all.count > 6 { PageFind($find, "ابحث بالاسم") }
                Ruled(l.map { Item($0) }) { StudentRow(h: $0.j) }
                if l.isEmpty { Words("لا أحد هنا", 16.5, .semibold, center: true).frame(maxWidth: .infinity).padding(.top, 30) }
            }
        }
    }
}
private struct StudentRow: View {
    let h: J
    var body: some View {
        let n: String = h["student"]["name"].s, soon: Int = nextAt(h, Store.shared.tick), when: String = soon > 0 ? whenText(soon) : "بلا موعد", wird: String = h["portion"].span.map(spanText) ?? "بلا وِرد"
        LeadRow(n, when + "، " + wird, more: needOf(h), act: { Store.shared.go("/app/students/" + h["student"]["id"].s) }) { RingFace(name: n, f: Store.shared.me?.f ?? false, days: h["practised"].i) } end: { Rate(h["rating"].i) }
            .accessibilityValue("تدرّب " + ar(h["practised"].i) + " من سبعة")
    }
}
