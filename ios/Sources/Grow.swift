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
func mirrorSay(_ m: Glass, _ f: Bool = false) -> String {
    if m.size == 0 { return "تظهر بعد أوّل تلاوة" }
    if m.slips.isEmpty { return "لا ملاحظات في آخر التلاوات، ما شاء الله" }
    if m.trend > 0 { return "الملاحظات تقلّ، والتلاوة تتحسّن" }
    if m.trend < 0 { return f ? "زادت الملاحظات قليلًا، فخفّفي المقدار وكرّري" : "زادت الملاحظات قليلًا، فخفّف المقدار وكرّر" }
    return f ? "هذه أكثر ما يتكرّر، فابدئي بها" : "هذه أكثر ما يتكرّر، فابدأ بها"
}
/// What comes back in his recitation. In the sheikh's file it has its name and what it says; on his own page the sky has said that.
struct MirrorCard: View {
    let m: Glass, named: Bool, pick: ((String) -> Void)?
    init(_ turns: [J], named: Bool = true, pick: ((String) -> Void)? = nil) { m = mirrorOf(turns); self.named = named; self.pick = pick }
    private var top: Int { m.slips.first?.n ?? 1 }
    var body: some View {
        if m.size > 0 {
            VStack(alignment: .leading, spacing: 4) {
                if named { Heading("مرآة التلاوة"); Words(mirrorSay(m), 14, .regular); if m.ratings.count > 1 { rates.padding(.vertical, 8) } } else if !m.slips.isEmpty { Heading("ما يتكرّر", g("المس واحدةً لتعرف علاجها", "المسي واحدةً لتعرفي علاجها")) }
                ForEach(m.slips) { slip($0) }
            }
        }
    }
    private var rates: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(Array(m.ratings.enumerated()), id: \.offset) { x in Capsule().fill(x.offset == m.ratings.count - 1 ? Leafy : Tint2).frame(width: 10, height: 64 * CGFloat(x.element) / 4) }
            }.frame(height: 64, alignment: .bottom).accessibilityHidden(true)
            Words("تقدير آخر \(ar(m.ratings.count)) تلاوات، وآخرها: \(RATING[m.ratings.last ?? 1] ?? "")", 14, .regular)
        }
    }
    private func often(_ x: Slip) -> String { x.now == 0 ? "لم يعد يتكرّر" : count(x.n, "مرّةً واحدة", "مرّتين", "مرّات", "مرّةً") }
    private func slip(_ x: Slip) -> some View {
        Button { buzz(); pick?(x.code) } label: {
            VStack(spacing: 7) { HStack { Words(markLabel(x.code), 16.5, .semibold).frame(maxWidth: .infinity, alignment: .leading); Words(often(x), 13.5, .semibold, lines: 1).fixedSize() }; Meter(Double(x.n) / Double(top), green: x.now <= x.was) }.padding(.vertical, 9).contentShape(Rectangle())
        }.buttonStyle(Sunk(to: 0.98)).disabled(pick == nil)
    }
}
struct MirrorScreen: View {
    private struct Held: Identifiable { let id: String }
    @State private var held: Held?
    private let url = "/student/turns"
    var body: some View {
        Page(url, Store.shared.home, sky: lowOf(url, high: 30) { sky($0) }) {
            Load(url) { d in if d["turns"].list.isEmpty { Blank("star") } else { MirrorCard(d["turns"].list, named: false) { held = Held(id: $0) } } }
            MarksCard(l: Store.shared.kept(Store.shared.home)?["marks"].list ?? [])
            VoiceLine()
        }.sheet(item: $held) { x in sheet(x.id) }
    }
    /// What the notes say of him, and his last ten ratings, each as high as it was.
    private func sky(_ d: J) -> Low {
        let m: Glass = mirrorOf(d["turns"].list)
        if m.size == 0 { return Low(say: "مرآتك تنتظر أوّل تلاوة", line: g("بعدها ترى ما يتكرّر من الملاحظات، وهل يقلّ", "بعدها ترين ما يتكرّر من الملاحظات، وهل يقلّ")) }
        let told: String = mirrorSay(m, Store.shared.me?.f ?? false), cut: Range<String.Index>? = told.range(of: "، ")
        let say: String = cut.map { String(told[..<$0.lowerBound]) } ?? told, line: String = cut.map { String(told[$0.upperBound...]) } ?? ""
        let beats: [Stick] = m.ratings.enumerated().map { (i: Int, r: Int) -> Stick in Stick(i == m.ratings.count - 1 ? .done : .lit, 8 + 22 * CGFloat(r - 1) / 3) }
        return Low(say: say, line: line).groups(beats.count < 2 ? [] : beats.map { [$0] }, "تقدير آخر " + ar(m.ratings.count) + " تلاوات: " + m.ratings.map { RATING[$0] ?? "" }.joined(separator: "، "))
    }
    private func sheet(_ c: String) -> some View {
        SheetBox(markLabel(c), g("كيف تتخلّص منه", "كيف تتخلّصين منه")) { Note(markAbout(c)); Btn(g("تدرّب على كلماتك", "تدرّبي على كلماتك"), .go, icon: "ear") { held = nil; Store.shared.go("/app/words") }; Btn(g("سجّل واسمع نفسك", "سجّلي واسمعي نفسك"), .soft, icon: "mic") { held = nil; Store.shared.go("/app/voice") } }
    }
}
struct VoiceLine: View { var body: some View { Line(g("سجّل واسمع نفسك", "سجّلي واسمعي نفسك"), g("قارن تلاوتك بصوت القارئ", "قارني تلاوتك بصوت القارئ"), "mic", true, act: { Store.shared.go("/app/voice") }) } }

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
    /// The sound of the last recording that was asked for, as so many heights.
    private(set) var shape: [Double] = []
    @ObservationIgnored private var shaped = ""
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
    /// How much of what is playing was heard, from nothing to one.
    func part() -> Double { guard let p = player, p.duration > 0 else { return 0 }; return min(1, p.currentTime / p.duration) }
    /// Its loudness at fifty-two places. A little is read at each, so that ten minutes are drawn as soon as one.
    func draw(_ t: Take?) async {
        guard let t else { shape = []; shaped = ""; return }
        if shaped == t.id { return }
        let file: URL = t.file, l: [Double] = await Task.detached(priority: .utility) { Takes.loudness(file, 52) }.value
        if !Task.isCancelled { shape = l; shaped = t.id }
    }
    nonisolated private static func loudness(_ u: URL, _ n: Int) -> [Double] {
        guard let f = try? AVAudioFile(forReading: u), f.length > Int64(n), let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 3072) else { return [] }
        var out: [Double] = []
        let step: Int64 = f.length / Int64(n)
        for i in 0..<n {
            f.framePosition = step * Int64(i)
            guard (try? f.read(into: b, frameCount: 3072)) != nil, let d = b.floatChannelData, b.frameLength > 0 else { out.append(0); continue }
            var sum: Float = 0
            for k in 0..<Int(b.frameLength) { let v: Float = d[0][k]; sum += v * v }
            out.append(Double((sum / Float(b.frameLength)).squareRoot()))
        }
        let top: Double = max(0.001, out.max() ?? 0.001)
        return out.map { min(1, $0 / top) }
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
    var body: some View {
        Page(sky: sky) {
            Hands(mine: mine, x: x).padding(.top, -10)
            VStack(alignment: .leading, spacing: 12) { Heading(spanText(x), t.on ? "" : "مقطعٌ آخر") { pick = true }; Passage(x, 28).id(x) }
            if !t.list.isEmpty { shelf }
        }
        .onAppear { t.load() }.onDisappear { t.end(x); t.hush() }.task(id: mine?.id ?? "") { await t.draw(mine) }
        .ask($asking).sheet(isPresented: $pick) { PickPassage(v: x) { own = $0 } }
    }
    private var sky: Low {
        let say: String = t.on ? g("اقرأ، ثم المس الزرّ لتنهي", "اقرئي، ثم المسي الزرّ لتنهي") : mine != nil ? g("قارن بين الصوتين", "قارني بين الصوتين") : g("المس المايك واقرأ", "المسي المايك واقرئي")
        return Low(say: say, line: "تسجيلك يبقى على هاتفك، ولا يراه أحد").live(30) { OwnSound(mine: mine).accessibilityHidden(true) }.sit(78) { VoiceButtons(mine: mine, x: x) }
    }
    private func about(_ k: Take) -> String { whenText(k.at) + "، " + (k.seconds < 60 ? count(max(1, k.seconds), "ثانية", "ثانيتان", "ثوانٍ", "ثانية") : minutes(k.seconds / 60)) }
    private var shelf: some View {
        VStack(alignment: .leading, spacing: 4) { Heading("تسجيلاتك", g("اضغط مطوّلًا لتحذف", "اضغطي مطوّلًا لتحذفي")); Ruled(t.list) { k in row(k) } }
    }
    private func row(_ k: Take) -> some View {
        Line(spanText(k.span), about(k), t.playing == k.id ? "pause" : "play", t.playing == k.id, act: { t.play(k) }) { EmptyView() }
            .contextMenu { Button("احذفه", role: .destructive) { drop(k) } }.accessibilityAction(named: "احذفه") { drop(k) }
    }
    private func drop(_ k: Take) { asking = Asking("حذف هذا التسجيل؟", "لا يمكن استرجاعه.", "احذفه") { t.drop(k) } }
}
/// The sound itself: the microphone while he records, then his own recording, green as far as it was heard.
private struct OwnSound: View {
    let mine: Take?
    private var t: Takes { Takes.shared }
    private func beats(_ part: Double) -> [Stick] {
        let l: [Double] = t.shape, n: Int = max(1, l.count)
        if mine == nil || l.isEmpty { return Array(repeating: Stick(.rest, 8), count: 52) }
        return l.enumerated().map { (i: Int, v: Double) -> Stick in Stick(Double(i) / Double(n) < part ? .done : .rest, 6 + 22 * CGFloat(v)) }
    }
    var body: some View {
        if t.on { Wave(on: true, color: .white, n: 41) { 0.15 + t.level() * 0.85 }.frame(height: 30) }
        else {
            let going: Bool = mine != nil && t.playing == mine?.id
            TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: !going)) { time in Sticks(l: [beats(part(time.date, going))]) }
        }
    }
    @MainActor private func part(_ d: Date, _ going: Bool) -> Double { going ? t.part() : 0 }
}
/// The three on the seam: his voice, the microphone, and the reciter's. The two at the sides come when there is something to compare.
private struct VoiceButtons: View {
    @Environment(\.colorScheme) private var scheme
    let mine: Take?, x: Span
    private var t: Takes { Takes.shared }
    private var night: Bool { scheme == .dark }
    private var ink: Color { night ? rgbOf(0x140F2E) : .white }
    private var fill: LinearGradient {
        if !night { return GreenFill }
        return LinearGradient(colors: [rgbOf(0xB4EA9C), rgbOf(0x7ECB62)], startPoint: .top, endPoint: .bottom)
    }
    var body: some View {
        let both: Bool = mine != nil && !t.on, me: Bool = mine != nil && t.playing == mine?.id, him: Bool = Recite.shared.key == "take" && Recite.shared.playing
        HStack(spacing: 30) {
            side(me ? "pause" : "play", me ? "أوقف صوتك" : "اسمع صوتك", both) { if let m = mine { t.play(m) } }
            Button { buzz(); if t.on { t.end(x) } else { let s = x; Task { await t.begin(s) } } } label: {
                Icon(t.on ? "stop" : "mic", 34, ink, weight: 2).frame(width: 78, height: 78).background { Circle().fill(fill).shadow(color: rgbOf(night ? 0x7ECB62 : 0x5FAA43, night ? 0.28 : 0.45), radius: 11, y: 9) }.contentShape(Circle())
            }.buttonStyle(Sunk(to: 0.93)).accessibilityLabel(t.on ? "أوقف التسجيل" : mine != nil ? "أعد التسجيل" : "ابدأ التسجيل")
            side(him ? "pause" : "sound", him ? "أوقف القارئ" : "اسمع القارئ", both) { t.hush(); if him { Recite.shared.stop() } else { Recite.shared.play(x, "take") } }
        }
    }
    private func side(_ icon: String, _ about: String, _ here: Bool, act: @escaping () -> Void) -> some View {
        Button { buzz(); act() } label: { Icon(icon, 23, weight: 2).frame(width: 58, height: 58).background { Circle().fill(dual(0xFFFFFF, 0x3D3373)).shadow(color: Below.opacity(0.22), radius: 9, y: 8) }.contentShape(Circle()) }
            .buttonStyle(Sunk(to: 0.92)).opacity(here ? 1 : 0).disabled(!here).accessibilityHidden(!here).accessibilityLabel(about)
    }
}
/// The words under the three.
private struct Hands: View {
    let mine: Take?, x: Span
    var body: some View {
        let on: Bool = Takes.shared.on, both: Bool = mine != nil && !on
        HStack(spacing: 0) { word(both ? "صوتك" : " "); word(on ? "أنهِ" : both ? g("أعد التسجيل", "أعيدي التسجيل") : g("سجّل", "سجّلي")); word(both ? "القارئ" : " ") }.frame(maxWidth: .infinity).accessibilityHidden(true)
    }
    private func word(_ t: String) -> some View { Words(t, 14, .semibold, lines: 1, center: true).minimumScaleFactor(0.7).frame(width: 98) }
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
    private var home: String { Store.shared.home }
    var body: some View { Page(home, sky: lowOf(home, tall: 58) { sky(sheikhMsgs($0)) }) { Load(home) { d in content(sheikhMsgs(d)) } }.sheet(item: $edit) { m in EditMsg(m: m, t: own[m.id] ?? m.text) { own[m.id] = $0 } } }
    private func sky(_ l: [Msg]) -> Low {
        if l.isEmpty { return Low(say: "لا رسالة تلزم اليوم", line: "حين يغيب أحدٌ أو يُتقن أو يتأخّر، تجد هنا كلمةً مكتوبةً له") }
        let go: [Msg] = l.filter { on($0) }
        let label: String = go.isEmpty ? g("اختر من ترسل إليه", "اختاري من ترسلين إليه") : g("أرسل ", "أرسلي ") + count(go.count, "رسالةً واحدة", "رسالتين", "رسائل", "رسالة")
        return Low(say: manyOf(l.count, "رسالةٌ جاهزة", "رسالتان جاهزتان", "رسائل جاهزة", "رسالةً جاهزة", f: true), line: g("مكتوبةٌ لهم، وغيّر منها ما شئت", "مكتوبةٌ لهنّ، وغيّري منها ما شئتِ")).button(label, "send", on: !go.isEmpty && !w.busy) { send(go) }
    }
    @ViewBuilder private func content(_ l: [Msg]) -> some View { if l.isEmpty { Blank("horn") } else { ForEach(l) { part($0) } } }
    private func part(_ m: Msg) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Check(m.name, m.why + (Said.lately(m.id) ? g("، كتبتَ له قريبًا", "، كتبتِ لها قريبًا") : ""), on: on(m), set: { off[m.id] = !$0 })
                InkLink(g("غيّرها", "غيّريها")) { edit = m }
            }
            Button { edit = m } label: { Quote(own[m.id] ?? m.text) }.buttonStyle(.plain)
        }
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
        Page(Store.shared.home, report, sky: sky) { Load(Store.shared.home) { d in if asked { content(cases(d)) } else { Wait() } } }
            .task { await Store.shared.load(report); asked = true }
            .sheet(item: $post) { p in Courier(title: "رسائل اليوم", letters: p.l, close: { post = nil; off = [:] }) }
    }
    private func cases(_ d: J) -> [Case] {
        let now: Int = Store.shared.tick; var out: [Case] = []
        let day: [Meet] = agenda(d["halaqat"].list, midnight(now), midnight(now) + DAY, now, d["met"].list, d["excuses"].list)
        for m in day where m.state == "next" && !m.h["student"].no { out.append(Case(who: m.h["student"]["id"].s, name: m.who, why: "اللقاء " + clock(m.at), kind: "soon", more: "اليوم الساعة \(clock(m.at)) مع \(m.h["supervisor"].s)")) }
        let l: [J] = Store.shared.data[report]?["students"].list ?? []
        for x in l where x["meetings"].i >= 3 {
            let came: Int = x["came"].i, all: Int = x["meetings"].i
            if pct(came, all) < 60 { out.append(Case(who: x["student_id"].s, name: x["student"].s, why: "الحضور " + ar(came) + " من " + ar(all), kind: "away", more: "")) }
            else if came == all && x["rating"].f >= 3.4 { out.append(Case(who: x["student_id"].s, name: x["student"].s, why: "حضورٌ كامل، وتلاوةٌ حسنة", kind: "great", more: "")) }
        }
        var seen = Set<String>(); return out.filter { seen.insert($0.id).inserted }
    }
    private var sky: Low {
        lowOf(Store.shared.home, tall: 58) { d in
            if !asked { return Low(tall: 58, busy: true) }
            let l: [Case] = cases(d), go: [Case] = l.filter { on($0) }
            if l.isEmpty { return Low(say: "لا رسالة تلزم اليوم", line: "تذكير لقاءات اليوم، والسؤال عمّن يغيب، وشكر المواظبين: تُكتب هنا وحدها") }
            let label: String = w.busy ? "نكتبها…" : go.isEmpty ? "اختر من ترسل إليه" : "جهّز " + count(go.count, "رسالةً واحدة", "رسالتين", "رسائل", "رسالة")
            return Low(say: manyOf(l.count, "رسالةٌ تلزم اليوم", "رسالتان تلزمان اليوم", "رسائل تلزم اليوم", "رسالةً تلزم اليوم", f: true), line: "تُكتب عنك، وتُرسلها من واتساب").button(label, "send", on: !go.isEmpty && !w.busy) { write(go) }
        }
    }
    @ViewBuilder private func content(_ l: [Case]) -> some View {
        if l.isEmpty { Blank("horn") }
        else { part(l, "soon", "لقاءات اليوم", "تذكيرٌ لطيف"); part(l, "away", "من يغيب كثيرًا", "سؤالٌ عنه، وعرض موعدٍ آخر"); part(l, "great", "من يستحقّ الشكر", "كلمةٌ تثبّته") }
    }
    @ViewBuilder private func part(_ all: [Case], _ k: String, _ t: String, _ s: String) -> some View {
        let l: [Case] = all.filter { $0.kind == k }
        if !l.isEmpty { VStack(alignment: .leading, spacing: 4) { Heading(t, s); Ruled(l) { x in Check(x.name, x.why + (Said.lately(x.id) ? "، كُتبت قريبًا" : ""), on: on(x), set: { off[x.id] = !$0 }) } } }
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
