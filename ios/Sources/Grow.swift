import AVFoundation
import Network
import SwiftUI

// ───── The mirror: what comes back in his recitation, and whether it grows less ─────
struct Slip: Identifiable { let code: String, n: Int, now: Int, was: Int; var id: String { code } }
/// `trend`: 1 the notes grow fewer, -1 they grow more, 0 as they were or too little to say.
struct Glass { let slips: [Slip], ratings: [Int], trend: Int, size: Int }
private func marks(_ x: [J], _ c: String) -> Int { var n = 0; for t in x { n += t["marks"].list.filter { $0["kind"].s == c }.count }; return n }
private func perTurn(_ x: [J]) -> Double { var n = 0; for t in x { n += t["marks"].list.count }; return Double(n) / Double(max(1, x.count)) }
func mirrorOf(_ turns: [J]) -> Glass {
    let l: [J] = Array(turns.filter { $0["kind"].s != "tafsir" }.sorted { $0["at"].i > $1["at"].i }.prefix(12))
    let half: Int = (l.count + 1) / 2, a: [J] = Array(l.prefix(half)), b: [J] = Array(l.dropFirst(half))
    var codes: [String] = []
    for t in l { for m in t["marks"].list where !codes.contains(m["kind"].s) { codes.append(m["kind"].s) } }
    let all: [Slip] = codes.map { Slip(code: $0, n: marks(l, $0), now: marks(a, $0), was: marks(b, $0)) }.sorted { $0.n > $1.n }
    let rates: [Int] = l.map { $0["rating"].i }.filter { (1...4).contains($0) }
    let fa: Double = perTurn(a), fb: Double = perTurn(b)
    var trend = 0
    if l.count >= 4 { if fa < fb * 0.8 { trend = 1 } else if fa > fb * 1.25 && fa - fb >= 0.5 { trend = -1 } }
    return Glass(slips: Array(all.prefix(4)), ratings: Array(rates.prefix(10).reversed()), trend: trend, size: l.count)
}
func mirrorSay(_ m: Glass) -> String {
    if m.size == 0 { return "تظهر بعد أوّل تلاوة" }
    if m.slips.isEmpty { return "لا ملاحظات في آخر التلاوات، ما شاء الله" }
    if m.trend > 0 { return "الملاحظات تقلّ، والتلاوة تتحسّن" }
    if m.trend < 0 { return "زادت الملاحظات قليلًا، فخفّف المقدار وكرّر" }
    return "هذه أكثر ما يتكرّر، فابدأ بها"
}
struct MirrorCard: View {
    let m: Glass, pick: ((String) -> Void)?
    init(_ turns: [J], pick: ((String) -> Void)? = nil) { m = mirrorOf(turns); self.pick = pick }
    private var top: Int { m.slips.first?.n ?? 1 }
    var body: some View {
        if m.size > 0 { Card { Head("مرآة التلاوة", mirrorSay(m), "eye", true); if m.ratings.count > 1 { rates }; ForEach(m.slips) { slip($0) } } }
    }
    @ViewBuilder private var rates: some View {
        HStack(alignment: .bottom, spacing: 7) {
            ForEach(Array(m.ratings.enumerated()), id: \.offset) { x in
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(x.offset == m.ratings.count - 1 ? Leafy : Tint2).frame(maxWidth: .infinity).frame(height: 74 * CGFloat(x.element) / 4)
            }
        }.frame(height: 74, alignment: .bottom).accessibilityHidden(true)
        Txt("تقدير آخر \(ar(m.ratings.count)) تلاوات، والأخضر آخرها: \(RATING[m.ratings.last ?? 1] ?? "")", .caption)
    }
    private func often(_ x: Slip) -> String { x.now == 0 ? "لم يعد يتكرّر" : count(x.n, "مرّةً واحدة", "مرّتين", "مرّات", "مرّةً") }
    private func slip(_ x: Slip) -> some View {
        Button { pick?(x.code) } label: {
            VStack(spacing: 6) { HStack { Txt(markLabel(x.code), .medium); Spacer(); Txt(often(x), .tiny, x.now == 0 ? Green : Purple) }; Meter(Double(x.n) / Double(top), green: x.now <= x.was) }.padding(.vertical, 5).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(pick == nil)
    }
}
struct MirrorScreen: View {
    private struct Held: Identifiable { let id: String }
    @State private var held: Held?
    private let url = "/student/turns"
    var body: some View {
        Page(url, Store.shared.home) {
            Load(url) { d in content(d["turns"].list) }
            MarksCard(l: Store.shared.data[Store.shared.home]?["marks"].list ?? [])
            VoiceLine()
        }.sheet(item: $held) { x in sheet(x.id) }
    }
    @ViewBuilder private func content(_ l: [J]) -> some View {
        if l.isEmpty { Card { Nothing("eye", "مرآتك تنتظر أوّل تلاوة", "بعد لقائك الأوّل ترى هنا ما يتكرّر من الملاحظات، وهل يقلّ.") } } else { MirrorCard(l) { held = Held(id: $0) } }
    }
    private func sheet(_ c: String) -> some View {
        SheetBox(markLabel(c), "كيف تتخلّص منه") { Note(markAbout(c)); Btn("تدرّب على كلماتك", .go, icon: "ear") { held = nil; Store.shared.go("/app/words") }; Btn("سجّل واسمع نفسك", .soft, icon: "mic") { held = nil; Store.shared.go("/app/voice") } }
    }
}
struct VoiceLine: View { var body: some View { Card(pad: 12) { Line("سجّل واسمع نفسك", "قارن تلاوتك بصوت القارئ", "mic", true, act: { Store.shared.go("/app/voice") }) { Icon("next", 17) } } } }

// ───── His own voice beside the reciter's. It never leaves the phone ─────
struct Take: Identifiable {
    let file: URL, span: Span, at: Int, seconds: Int
    var id: String { file.lastPathComponent }
    init?(_ f: URL) {
        let p: [Int] = f.deletingPathExtension().lastPathComponent.split(separator: "-").compactMap { Int($0) }
        guard p.count == 6, f.pathExtension == "m4a", (1...114).contains(p[0]), (1...114).contains(p[2]) else { return nil }
        file = f; span = Span(p[0], p[1], p[2], p[3]); at = p[4]; seconds = p[5]
    }
}
@MainActor @Observable final class Takes: NSObject, AVAudioPlayerDelegate {
    static let shared = Takes()
    var on = false
    var playing = ""
    var list: [Take] = []
    @ObservationIgnored private var rec: AVAudioRecorder?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var since = 0
    @ObservationIgnored private var minder: Task<Void, Never>?
    private var dir: URL { let u = URL.documentsDirectory.appending(path: "takes"); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u }
    func load() { let l = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []; list = l.compactMap { Take($0) }.sorted { $0.at > $1.at } }
    func begin(_ x: Span) async {
        guard await AVAudioApplication.requestRecordPermission() else { Store.shared.tell("اسمح بالمايك لتسجّل تلاوتك.", true); return }
        hush(); Recite.shared.stop(); if Ear.shared.on { Ear.shared.stop() }
        do {
            let s = AVAudioSession.sharedInstance(); try s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth]); try s.setActive(true)
            let set: [String: Any] = [AVFormatIDKey: Int(kAudioFormatMPEG4AAC), AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 96_000]
            let r = try AVAudioRecorder(url: dir.appending(path: "now.m4a"), settings: set); r.isMeteringEnabled = true
            guard r.record() else { throw EarOut() }
            rec = r; since = nowMs(); on = true
            minder = Task { try? await Task.sleep(for: .seconds(600)); if !Task.isCancelled { end(x) } }
        } catch { Store.shared.tell("تعذّر فتح المايك. أغلق ما يستعمله ثم أعد المحاولة.", true) }
    }
    private struct EarOut: Error {}
    /// How loud he is now, from nothing to one.
    func level() -> Double { guard let r = rec else { return 0 }; r.updateMeters(); return max(0, min(1, (Double(r.averagePower(forChannel: 0)) + 48) / 42)) }
    func end(_ x: Span?) {
        guard let r = rec else { return }
        minder?.cancel(); minder = nil; rec = nil; on = false; let f = r.url, s = (nowMs() - since) / 1000; r.stop()
        if let x, s >= 1 { try? FileManager.default.moveItem(at: f, to: dir.appending(path: "\(x.from.s)-\(x.from.a)-\(x.to.s)-\(x.to.a)-\(nowMs())-\(s).m4a")) } else { try? FileManager.default.removeItem(at: f) }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        load(); if list.count > 12 { for t in list.dropFirst(12) { try? FileManager.default.removeItem(at: t.file) }; load() }
    }
    func play(_ t: Take) {
        if playing == t.id { hush(); return }
        hush(); Recite.shared.stop()
        let s = AVAudioSession.sharedInstance(); try? s.setCategory(.playback, mode: .default); try? s.setActive(true)
        guard let p = try? AVAudioPlayer(contentsOf: t.file) else { Store.shared.tell("تعذّر تشغيل التسجيل.", true); return }
        p.delegate = self; player = p; playing = t.id; p.play()
    }
    func hush() { player?.stop(); player = nil; playing = "" }
    func drop(_ t: Take) { if playing == t.id { hush() }; try? FileManager.default.removeItem(at: t.file); load() }
    func forget() { end(nil); hush(); try? FileManager.default.removeItem(at: dir); list = [] }
    nonisolated func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully ok: Bool) { Task { @MainActor in Takes.shared.hush() } }
}
struct VoiceScreen: View {
    @State private var own: Span?
    @State private var pick = false
    @State private var asking: Asking?
    private var t: Takes { Takes.shared }
    private var wird: Span? { (Store.shared.kept(Store.shared.home)?["halaqat"].list ?? []).filter { $0["kind"].s != "tafsir" }.compactMap { $0["portion"].span }.first }
    private var x: Span { own ?? wird ?? Span(1, 1, 1, 7) }
    private var mine: Take? { let s = x; return t.list.first { $0.span == s } }
    private var moving: Bool { t.on || !t.playing.isEmpty }
    var body: some View {
        Page { desk; page; if !t.list.isEmpty { shelf } }
            .onAppear { t.load() }.onDisappear { t.end(x); t.hush() }
            .ask($asking).sheet(isPresented: $pick) { PickPassage(v: x) { own = $0 } }
    }
    private var page: some View {
        Card { HStack { Txt(spanText(x), .title).frame(maxWidth: .infinity, alignment: .leading); if !t.on { Chip("مقطعٌ آخر", icon: "edit") { pick = true } } }; Passage(x, 28).id(x) }
    }
    private var desk: some View {
        Deep {
            VStack(spacing: 12) {
                Wave(on: moving, color: Tones.pale, n: 21) { t.on ? 0.2 + t.level() * 0.8 : 0.5 }.frame(width: 220, height: 62)
                Button { buzz(); if t.on { t.end(x) } else { let s = x; Task { await t.begin(s) } } } label: { Icon(t.on ? "stop" : "mic", 36, t.on ? Solid : .white, weight: 2).frame(width: 84, height: 84).background(t.on ? Color.white : Leafy, in: Circle()) }
                    .buttonStyle(.plain).accessibilityLabel(t.on ? "أوقف التسجيل" : "ابدأ التسجيل")
                Txt(t.on ? "اقرأ، ثم المس الزرّ لتنهي" : mine != nil ? "والآن قارن بين الصوتين" : "المس المايك واقرأ", .medium, .white, center: true)
                if let m = mine, !t.on { both(m) }
                Txt("تسجيلك يبقى على هاتفك، ولا يراه أحد.", .caption, .white, center: true)
            }.frame(maxWidth: .infinity)
        }
    }
    private func both(_ m: Take) -> some View {
        let me = t.playing == m.id, him = Recite.shared.key == "take"
        return HStack(spacing: 9) {
            Btn(me ? "أوقفه" : "صوتك", .light, icon: me ? "stop" : "play", small: true) { t.play(m) }
            Btn(him ? "أوقفه" : "القارئ", .light, icon: him ? "stop" : "sound", small: true) { t.hush(); if him { Recite.shared.stop() } else { Recite.shared.play(x, "take") } }
        }
    }
    private func about(_ k: Take) -> String { whenText(k.at) + "، " + (k.seconds < 60 ? ar(k.seconds) + " ث" : minutes(k.seconds / 60)) }
    private var shelf: some View {
        Card { Head("تسجيلاتك", "آخر اثني عشر، لتسمع كيف تتقدّم", "voice")
            VStack(spacing: 0) { ForEach(t.list) { k in row(k) } } }
    }
    private func row(_ k: Take) -> some View {
        Line(spanText(k.span), about(k), t.playing == k.id ? "stop" : "play", true, act: { t.play(k) }) { Round("close", "احذفه", fill: Tint, size: 38) { asking = Asking("حذف هذا التسجيل؟", "لا يمكن استرجاعه.", "احذفه") { t.drop(k) } } }
    }
}
private struct PickPassage: View {
    @State var v: Span
    let done: (Span) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View { SheetBox("اختر المقطع") { SpanPick(v) { v = $0 }; Btn("هذا", .go) { done(v); dismiss() } } }
}

// ───── The portion without a network: its sound is kept on the phone by itself, when the network costs nothing ─────
@MainActor @Observable final class Shelf {
    static let shared = Shelf()
    private(set) var turn = 0
    @ObservationIgnored private var busy = false
    nonisolated private static var root: URL { URL.applicationSupportDirectory.appending(path: "recite") }
    nonisolated private static func file(_ voice: String, _ name: String) -> URL { root.appending(path: voice).appending(path: name + ".mp3") }
    nonisolated static func address(_ voice: String, _ name: String) -> URL { URL(string: "https://everyayah.com/data/\(voice)/\(name).mp3")! }
    /// The file on the phone if it is there, otherwise the one on the network.
    nonisolated static func at(_ voice: String, _ name: String) -> URL {
        let f = file(voice, name), m = FileManager.default; guard m.fileExists(atPath: f.path) else { return address(voice, name) }
        try? m.setAttributes([.modificationDate: Date()], ofItemAtPath: f.path); return f
    }
    func has(_ x: Span) -> Bool { let v = Recite.voices[Recite.shared.voice].0; return turn >= 0 && Recite.shared.names(x).allSatisfy { FileManager.default.fileExists(atPath: Self.file(v, $0).path) } }
    private func free() async -> Bool {
        let m = NWPathMonitor(); defer { m.cancel() }
        return await withCheckedContinuation { c in
            nonisolated(unsafe) var said = false
            m.pathUpdateHandler = { p in if said { return }; said = true; c.resume(returning: p.status == .satisfied && !p.isExpensive && !p.isConstrained) }
            m.start(queue: DispatchQueue(label: "shelf"))
        }
    }
    func keep(_ l: [Span]) async {
        if busy || Studio.demo { return }; busy = true; defer { busy = false }
        guard await free() else { return }
        let v = Recite.voices[Recite.shared.voice].0, m = FileManager.default
        for x in l {
            _ = try? await Quran.words(x)
            for n in Recite.shared.names(x).prefix(80) {
                let f = Self.file(v, n); if m.fileExists(atPath: f.path) { continue }
                guard let (t, r) = try? await URLSession.shared.download(from: Self.address(v, n)), (r as? HTTPURLResponse)?.statusCode == 200 else { turn += 1; return }
                try? m.createDirectory(at: f.deletingLastPathComponent(), withIntermediateDirectories: true); try? m.moveItem(at: t, to: f)
            }
        }
        clean(); turn += 1
    }
    /// What was not heard for three weeks makes room; and none of it goes to the backup.
    private func clean() {
        var root = Self.root, v = URLResourceValues(); v.isExcludedFromBackup = true; try? root.setResourceValues(v)
        let old = Date(timeIntervalSinceNow: -21 * 86_400)
        guard let e = FileManager.default.enumerator(at: Self.root, includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey]) else { return }
        for case let f as URL in e { let a = try? f.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]); if a?.isRegularFile == true, let d = a?.contentModificationDate, d < old { try? FileManager.default.removeItem(at: f) } }
    }
}

// ───── The first steps: they tick themselves, then go ─────
/// `t`: its word on the thread; `full`: what the button says.
struct FirstStep: Identifiable { let id: String, t: String, full: String, sub: String, icon: String; let done: Bool; let href: String }
@MainActor func firstSteps(_ me: Me, _ d: J?, bell: Bool) -> [FirstStep] {
    let ring = FirstStep(id: "bell", t: "الإشعارات", full: g("فعّل الإشعارات", "فعّلي الإشعارات"), sub: "ليصلك تذكير لقائك", icon: "bell", done: bell, href: "/app/alerts")
    let phone = FirstStep(id: "phone", t: "هاتفك جاهز", full: g("جرّب هاتفك", "جرّبي هاتفك"), sub: "الشبكة والمايك والسمّاعة", icon: "phones", done: Readiness.at > 0, href: "/app/ready")
    if me.student {
        let keep = UserDefaults.standard
        let book = FirstStep(id: "book", t: "فتح المصحف", full: g("افتح المصحف", "افتحي المصحف"), sub: "ويفتح لك بعدها حيث وقفت", icon: "mushaf", done: keep.integer(forKey: "page") > 0, href: "/app/mushaf")
        let said: FirstStep = Ear.shared.able
            ? FirstStep(id: "said", t: g("سمّع آية", "سمّعي آية"), full: g("سمّع آية", "سمّعي آية"), sub: "يستمع هاتفك ويتابعك كلمةً كلمة", icon: "mic", done: keep.bool(forKey: "recited"), href: "/app/recite")
            : FirstStep(id: "said", t: g("سجّل آية", "سجّلي آية"), full: g("سجّل آية", "سجّلي آية"), sub: g("وقارنها بصوت القارئ", "وقارنيها بصوت القارئ"), icon: "mic", done: !Takes.shared.list.isEmpty, href: "/app/voice")
        return [ring, book, phone, said]
    }
    if me.sheikh {
        let pairs: [J] = d?["halaqat"].list ?? [], auto: Bool = !pairs.isEmpty && !pairs.contains { !$0["auto"].yes }
        let hours = FirstStep(id: "hours", t: "أوقاتك", full: g("حدّد أوقاتك", "حدّدي أوقاتك"), sub: g("فتُقترح منها المواعيد، ويحجز طلابك البديل بأنفسهم", "فتُقترح منها المواعيد، وتحجز طالباتك البديل بأنفسهنّ"), icon: "clock", done: (d?["hours"].i ?? 0) > 0, href: "/app/hours")
        let plan = FirstStep(id: "plan", t: "الأوراد", full: g("دع الأوراد توضع وحدها", "دعي الأوراد توضع وحدها"), sub: g("بعد كلّ لقاء، بقدر كلّ طالب", "بعد كلّ لقاء، بقدر كلّ طالبة"), icon: "spark", done: auto, href: "/app/plan")
        return [hours, ring, phone, plan]
    }
    let c: J = d?["counts"] ?? J(nil), waits: Int = c["requests"].i + c["unplaced"].i
    let staff = FirstStep(id: "staff", t: "المشايخ", full: g("أضف مشايخك", "أضيفي مشايخك"), sub: "ثم يحدّد كلٌّ أوقاته", icon: "people", done: c["supervisors"].i > 0, href: "/app/people")
    let deck = FirstStep(id: "deck", t: "القرارات", full: g("انظر ما ينتظر قرارك", "انظري ما ينتظر قرارك"), sub: "بطاقةً بطاقة، والمقترح جاهز", icon: "bolt", done: waits == 0, href: "/app/deck")
    return [staff, ring, deck]
}
struct FirstSheet: View {
    let l: [FirstStep], hide: () -> Void
    @Environment(\.dismiss) private var dismiss
    private func leave(_ h: String) { dismiss(); Task { try? await Task.sleep(for: .milliseconds(400)); Store.shared.go(h) } }
    var body: some View {
        SheetBox("خطواتك الأولى", "تُعلَّم وحدها كلّما أتممت واحدة") {
            VStack(spacing: 0) { ForEach(Array(l.enumerated()), id: \.element.id) { i, x in if i > 0 { Sep() }; row(x) } }
            LinkBtn(g("أخفِها", "أخفيها"), "", Purple) { hide(); dismiss() }
        }
    }
    private func row(_ x: FirstStep) -> some View {
        Line(x.full, x.sub, x.icon, !x.done, act: x.done ? nil : { leave(x.href) }) { if x.done { Tick(true) } else { Icon("next", 17) } }
    }
}

// ───── Messages already written: he looks, changes what he wishes, and sends ─────
struct Msg: Identifiable { let id, name, why, text: String }
/// One word for each student at most: the thing most worth saying to him now.
@MainActor func sheikhMsgs(_ d: J) -> [Msg] {
    var out: [Msg] = []
    for h in d["halaqat"].list where !h["student"].no { if let m = msgFor(h) { out.append(m) } }
    return out
}
@MainActor private func msgFor(_ h: J) -> Msg? {
    let n: String = h["student"]["name"].s, call: String = "يا " + callName(n), id: String = h["id"].s, open: Int = h["openMarks"].i
    if h["missed"].i > 0 {
        return Msg(id: id, name: n, why: "غاب عن لقائه", text: g("افتقدتك \(call) في لقائنا. أرجو أن تكون بخير. إن لم يناسبك الموعد فاختر غيره من «مواعيدي».", "افتقدتكِ \(call) في لقائنا. أرجو أن تكوني بخير. إن لم يناسبكِ الموعد فاختاري غيره من «مواعيدي»."))
    }
    if h["rating"].i == 4 {
        return Msg(id: id, name: n, why: "تلاوته ممتازة", text: g("بارك الله فيك \(call)، تلاوتك الأخيرة ممتازة. زادك الله حفظًا وإتقانًا.", "بارك الله فيكِ \(call)، تلاوتكِ الأخيرة ممتازة. زادكِ الله حفظًا وإتقانًا."))
    }
    if open > 2 {
        return Msg(id: id, name: n, why: "\(ar(open)) كلمات لم تثبت", text: g("\(call)، بقيت لك كلماتٌ من ملاحظات لقائنا. راجعها في «تدريب اليوم» قبل أن نلتقي.", "\(call)، بقيت لكِ كلماتٌ من ملاحظات لقائنا. راجعيها في «تدريب اليوم» قبل أن نلتقي."))
    }
    guard h["practised"].i == 0, h["kind"].s != "tafsir", let s = h["portion"].span else { return nil }
    let w: String = spanText(s)
    return Msg(id: id, name: n, why: "لم يتدرّب هذا الأسبوع", text: g("\(call)، وِردك \(w). دقائق كلّ يومٍ تكفي، والقليل الدائم خيرٌ من كثيرٍ ينقطع.", "\(call)، وِردكِ \(w). دقائق كلّ يومٍ تكفي، والقليل الدائم خيرٌ من كثيرٍ ينقطع."))
}
/// Whoever was written to in the last three days is not written to again unless he is chosen.
private enum Said {
    static func lately(_ id: String) -> Bool { nowMs() - UserDefaults.standard.integer(forKey: "said:" + id) < 3 * DAY }
    static func now(_ id: String) { UserDefaults.standard.set(nowMs(), forKey: "said:" + id) }
}
struct LettersScreen: View { var body: some View { if Store.shared.me?.admin == true { AdminLetters() } else { SheikhLetters() } } }
private struct SheikhLetters: View {
    @State private var off: [String: Bool] = [:]
    @State private var own: [String: String] = [:]
    @State private var edit: Msg?
    @State private var w = Work()
    private func on(_ m: Msg) -> Bool { !(off[m.id] ?? Said.lately(m.id)) }
    var body: some View { Page(Store.shared.home) { Load(Store.shared.home) { d in content(sheikhMsgs(d)) } }.sheet(item: $edit) { m in EditMsg(m: m, t: own[m.id] ?? m.text) { own[m.id] = $0 } } }
    private func content(_ l: [Msg]) -> some View {
        let go: [Msg] = l.filter { on($0) }
        let label: String = go.isEmpty ? "اختر من ترسل إليه" : "أرسل " + count(go.count, "رسالةً واحدة", "رسالتين", "رسائل", "رسالة")
        return VStack(spacing: 15) {
            if l.isEmpty { Card { Nothing("send", "لا رسالة تلزم اليوم", "حين يغيب أحدٌ أو يُتقن أو يتأخّر، تجد هنا كلمةً مكتوبةً له.") } }
            else { Btn(label, .go, icon: "send", on: !go.isEmpty && !w.busy) { send(go) }; ForEach(l) { card($0) } }
        }
    }
    private func card(_ m: Msg) -> some View {
        Card { Check(m.name, m.why + (Said.lately(m.id) ? "، كتبتَ له قريبًا" : ""), on: on(m), set: { off[m.id] = !$0 }); Button { edit = m } label: { Note(own[m.id] ?? m.text) }.buttonStyle(.plain); LinkBtn("غيّرها", "edit") { edit = m } }
    }
    private func send(_ l: [Msg]) {
        let title: String = g("من شيخك", "من معلّمتك"), words = own
        w.run("وصلت كلماتك أصحابها.", then: { off = [:] }) {
            for m in l { let b: [String: Any?] = ["audience": "halaqa", "title": title, "body": words[m.id] ?? m.text, "halaqa": m.id]; try await Api.post("/announcements", b); Said.now(m.id) }
        }
    }
}
private struct EditMsg: View {
    let m: Msg
    @State var t: String
    let done: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    private var clean: String { t.trimmingCharacters(in: .whitespacesAndNewlines) }
    var body: some View { SheetBox("إلى " + m.name) { Field("الرسالة", $t, max: 500, lines: 5); Btn("احفظها", .go, icon: "check", on: clean.count > 1) { done(clean); dismiss() } } }
}

private struct Case: Identifiable { let who, name, why, kind, more: String; var id: String { kind + who } }
private func adminText(_ k: String, _ name: String, _ f: Bool, _ child: Bool, _ more: String) -> String {
    let hi = "السلام عليكم ورحمة الله\n", n = callName(name)
    switch k {
    case "soon":
        if child { return hi + "نذكّركم بلقاء \(n) \(more) في مقرأة الارتقاء." }
        return hi + (f ? "نذكّركِ بلقائكِ" : "نذكّرك بلقائك") + " \(more) في مقرأة الارتقاء."
    case "away":
        if child { return hi + "افتقدنا \(n) في لقاءات المقرأة. هل يناسبكم موعدٌ آخر فنرتّبه لكم؟" }
        return hi + (f ? "افتقدناكِ يا \(n) في لقاءات المقرأة. هل يناسبكِ موعدٌ آخر فنرتّبه لكِ؟" : "افتقدناك يا \(n) في لقاءات المقرأة. هل يناسبك موعدٌ آخر فنرتّبه لك؟")
    default:
        if child { return hi + (f ? "نبشّركم: \(n) مواظبةٌ في لقاءاتها، وتلاوتها تسرّنا. بارك الله لكم فيها." : "نبشّركم: \(n) مواظبٌ في لقاءاته، وتلاوته تسرّنا. بارك الله لكم فيه.") }
        return hi + (f ? "مواظبتكِ يا \(n) وتلاوتكِ تسرّنا. بارك الله فيكِ وثبّتكِ." : "مواظبتك يا \(n) وتلاوتك تسرّنا. بارك الله فيك وثبّتك.")
    }
}
private struct AdminLetters: View {
    private struct Post: Identifiable { let id = UUID(); let l: [Letter] }
    private let report = "/admin/report?days=30"
    @State private var off: [String: Bool] = [:]
    @State private var post: Post?
    @State private var asked = false
    @State private var w = Work()
    private func on(_ x: Case) -> Bool { !(off[x.id] ?? Said.lately(x.id)) }
    var body: some View {
        Page(Store.shared.home, report) { Load(Store.shared.home) { d in if asked { content(cases(d)) } else { Wait() } } }
            .task { await Store.shared.load(report); asked = true }
            .sheet(item: $post) { p in Courier(title: "رسائل اليوم", letters: p.l, close: { post = nil; off = [:] }) }
    }
    private func cases(_ d: J) -> [Case] {
        let now: Int = Store.shared.tick; var out: [Case] = []
        let day: [Meet] = agenda(d["halaqat"].list, midnight(now), midnight(now) + DAY, now, d["met"].list, d["excuses"].list)
        for m in day where m.state == "next" && !m.h["student"].no { out.append(Case(who: m.h["student"]["id"].s, name: m.who, why: "لقاؤه " + clock(m.at), kind: "soon", more: "اليوم الساعة \(clock(m.at)) مع \(m.h["supervisor"].s)")) }
        let l: [J] = Store.shared.data[report]?["students"].list ?? []
        for x in l where x["meetings"].i >= 3 {
            let came: Int = x["came"].i, all: Int = x["meetings"].i
            if pct(came, all) < 60 { out.append(Case(who: x["student_id"].s, name: x["student"].s, why: "حضر \(ar(came)) من \(ar(all))", kind: "away", more: "")) }
            else if came == all && x["rating"].f >= 3.4 { out.append(Case(who: x["student_id"].s, name: x["student"].s, why: "حضر لقاءاته كلّها، وتلاوته حسنة", kind: "great", more: "")) }
        }
        var seen = Set<String>(); return out.filter { seen.insert($0.id).inserted }
    }
    private func content(_ l: [Case]) -> some View {
        let go: [Case] = l.filter { on($0) }
        let label: String = w.busy ? "نكتبها…" : go.isEmpty ? "اختر من ترسل إليه" : "جهّز " + count(go.count, "رسالةً واحدة", "رسالتين", "رسائل", "رسالة") + " للواتساب"
        return VStack(spacing: 15) {
            if l.isEmpty { Card { Nothing("send", "لا رسالة تلزم اليوم", "تذكير لقاءات اليوم، والسؤال عمّن يغيب، وشكر المواظبين: تُكتب هنا وحدها.") } }
            else { Btn(label, .go, icon: "send", on: !go.isEmpty && !w.busy) { write(go) }; part(l, "soon", "لقاءات اليوم", "تذكيرٌ لطيف", "clock"); part(l, "away", "من يغيب كثيرًا", "سؤالٌ عنه، وعرض موعدٍ آخر", "heart"); part(l, "great", "من يستحقّ الشكر", "كلمةٌ تثبّته", "star") }
        }
    }
    @ViewBuilder private func part(_ all: [Case], _ k: String, _ t: String, _ s: String, _ icon: String) -> some View {
        let l: [Case] = all.filter { $0.kind == k }
        if !l.isEmpty { Card { Head(t + ": " + ar(l.count), s, icon, k == "great"); ForEach(l) { x in Check(x.name, x.why + (Said.lately(x.id) ? "، كُتبت له قريبًا" : ""), on: on(x), set: { off[x.id] = !$0 }) } } }
    }
    private func write(_ l: [Case]) {
        w.run {
            var out: [Letter] = []
            for x in l.prefix(40) {
                guard let r = try? await Api.get("/admin/people/" + x.who) else { continue }
                let p = r["person"], kid: Bool = p["child"].yes && p["guardian_phone"].yes, f: Bool = p["gender"].s == "f"
                out.append(Letter(name: x.name, f: f, phone: kid ? p["guardian_phone"].s : p["phone"].s, text: adminText(x.kind, x.name, f, kid, x.more))); Said.now(x.id)
            }
            let done = out; await MainActor.run { if done.isEmpty { Store.shared.tell("تعذّر تجهيزها. أعد المحاولة.", true) } else { post = Post(l: done) } }
        }
    }
}
