import AVFoundation
import Speech
import SwiftUI

// ───── The phone's own recogniser: what is said, as words, while it is said. The maqraa neither keeps the sound nor receives it ─────

private struct EarFault: Error {}
/// These two stand outside the class: their answers come on threads that are not the screen's.
private func speechAllowed() async -> Bool {
    await withCheckedContinuation { (k: CheckedContinuation<Bool, Never>) in
        SFSpeechRecognizer.requestAuthorization { s in k.resume(returning: s == .authorized) }
    }
}
private func hearing(_ v: SFSpeechRecognizer, _ r: SFSpeechAudioBufferRecognitionRequest, _ turn: Int) -> SFSpeechRecognitionTask {
    v.recognitionTask(with: r) { x, e in
        let text: String = x?.bestTranscription.formattedString ?? ""
        let last: Bool = x?.isFinal ?? false
        var fault: Int?
        if let e { fault = (e as NSError).code }
        let code = fault
        Task { @MainActor in Ear.shared.got(turn, text, last, code) }
    }
}
/// A word of the mushaf as people write it: no vowels, and the small alef written out, for the recogniser knows no other spelling.
private func spelled(_ w: String) -> String {
    let l: [UInt32] = w.unicodeScalars.map { $0.value }, bare = plainWord(w)
    let silent = ["رحمن", "هذ", "ذلك", "لكن", "اله", "اوليك", "هولا"].contains { bare.contains($0) }
    var out: [UInt32] = []
    for (i, v) in l.enumerated() {
        switch v {
        case 0x0610...0x061A, 0x064B...0x065F, 0x06D6...0x06ED, 0x0640: continue
        case 0x0671: out.append(0x0627)
        case 0x0649: out.append(i + 1 < l.count && l[i + 1] == 0x0670 ? 0x0649 : 0x064A)
        case 0x0670:
            let prior: UInt32 = i > 0 ? l[i - 1] : 0
            if prior == 0x0649 { continue }
            if prior == 0x0648 && !out.isEmpty { out[out.count - 1] = 0x0627 } else if !silent { out.append(0x0627) }
        default: out.append(v)
        }
    }
    if out.count > 1 && out[0] == 0x0621 && out[1] == 0x0627 { out.removeFirst(); out[0] = 0x0622 }
    var t = String.UnicodeScalarView(); for v in out { if let u = Unicode.Scalar(v) { t.append(u) } }
    return String(t)
}

/// From the microphone to the recogniser. The sound comes on its own thread, so nothing here belongs to the screen.
private final class EarPipe: @unchecked Sendable {
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var smooth = 0.0
    private var told = 0.0
    func aim(_ r: SFSpeechAudioBufferRecognitionRequest?) { lock.lock(); request = r; lock.unlock() }
    func join(_ node: AVAudioInputNode, _ format: AVAudioFormat) { node.installTap(onBus: 0, bufferSize: 1024, format: format) { [self] b, _ in take(b) } }
    private func take(_ b: AVAudioPCMBuffer) {
        lock.lock(); let r = request; lock.unlock()
        r?.append(b); smooth = smooth * 0.5 + strength(b) * 0.5
        let now = ProcessInfo.processInfo.systemUptime; if now - told < 0.05 { return }
        told = now; let v = smooth; Task { @MainActor in Ear.shared.loud(v) }
    }
    /// How strong the voice is, 0 to 1: from a whisper to a voice raised near the phone.
    private func strength(_ b: AVAudioPCMBuffer) -> Double {
        guard let x = b.floatChannelData?[0] else { return 0 }
        let n = Int(b.frameLength); if n == 0 { return 0 }
        var sum: Float = 0, i = 0, k = 0
        while i < n { sum += x[i] * x[i]; i += 4; k += 1 }
        let rms = Double((sum / Float(k)).squareRoot()), db = 20 * log10(max(rms, 0.000_01))
        return min(1, max(0, (db + 55) / 38))
    }
}

@MainActor @Observable final class Ear {
    static let shared = Ear()
    /// While a meeting holds the microphone, nothing else may.
    var held = false
    private(set) var on = false
    /// How loud he is now, 0 to 1.
    private(set) var level = 0.0
    var trouble = ""
    @ObservationIgnored private let voice = SFSpeechRecognizer(locale: Locale(identifier: "ar-SA"))
    /// Made anew each time: one that slept through a meeting remembers a sound that is no longer there.
    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private let pipe = EarPipe()
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var heard: ((String, Bool) -> Void)?
    @ObservationIgnored private var going = false
    @ObservationIgnored private var hints: [String] = []
    /// What the present request has made out, and what came before it in one dictation.
    @ObservationIgnored private var best = ""
    @ObservationIgnored private var kept = ""
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var tries = 0
    @ObservationIgnored private var since = 0
    @ObservationIgnored private var news = 0
    @ObservationIgnored private var wired = false
    /// On the phone itself, unless it cannot.
    @ObservationIgnored private var local = true
    @ObservationIgnored private var before: (AVAudioSession.Category, AVAudioSession.Mode, AVAudioSession.CategoryOptions)?
    @ObservationIgnored private var minder: Task<Void, Never>?
    @ObservationIgnored private var hooks: [NSObjectProtocol] = []

    var able: Bool { !held && (Studio.demo || voice != nil) }

    private init() {
        let nc = NotificationCenter.default
        hooks.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { n in
            let began = (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue
            if began { Task { @MainActor in Ear.shared.cut() } }
        })
        hooks.append(nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { _ in Task { @MainActor in Ear.shared.rewire() } })
        hooks.append(nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in Task { @MainActor in Ear.shared.cut() } })
    }

    /// Asked at the moment it is needed: the microphone, then leave to turn speech into words. When refused, [trouble] says what to do.
    func ask(_ then: @escaping (Bool) -> Void) {
        trouble = ""; if Studio.demo { then(true); return }
        Task {
            let mic = await AVAudioApplication.requestRecordPermission()
            if !mic { trouble = "الميكروفون محجوب. اسمح به من إعدادات الهاتف."; then(false); return }
            let words = await speechAllowed()
            if !words { trouble = "التعرّف على الكلام محجوب. اسمح به من إعدادات الهاتف." }
            then(words)
        }
    }
    /// [words] are those expected. [going]: until stop() is called, however long he reads; otherwise it ends by itself when he falls silent.
    func start(_ words: [String] = [], going: Bool = false, _ said: @escaping (String, Bool) -> Void) {
        let on_ = on && self.going && going && wired // the next page while he reads on: the microphone is not let go
        if !on_ { stop() }
        guard able else { return }
        heard = said; self.going = going; tries = 0; trouble = ""; best = ""; kept = ""
        var l: [String] = []; for w in words.prefix(100) { let x = spelled(w); if !l.contains(x) { l.append(x) } }; hints = l
        if on_ { renew(); return }
        on = true; Recite.shared.stop(); if !Studio.demo { open() }
    }
    func stop() {
        if !on && !wired { return }
        on = false; going = false; level = 0; heard = nil; turn += 1; minder?.cancel(); minder = nil
        pipe.aim(nil); request?.endAudio(); request = nil; task?.cancel(); task = nil
        if wired, let e = engine { e.stop(); e.inputNode.removeTap(onBus: 0) }
        wired = false; engine = nil; guard let b = before else { return }
        before = nil; let s = AVAudioSession.sharedInstance()
        try? s.setActive(false, options: .notifyOthersOnDeactivation); try? s.setCategory(b.0, mode: b.1, options: b.2)
    }

    private func open() {
        guard let voice, voice.isAvailable else { fail("التعرّف على الكلام في هاتفك يحتاج الشبكة الآن."); return }
        let s = AVAudioSession.sharedInstance(); before = (s.category, s.mode, s.categoryOptions)
        do {
            try s.setCategory(.record, mode: .measurement); try s.setActive(true, options: .notifyOthersOnDeactivation)
            let e = AVAudioEngine(); engine = e; try wire(e)
        } catch { fail("تعذّر الاستماع على هذا الهاتف."); return }
        renew(); minder = Task { await mind() }
    }
    private func wire(_ e: AVAudioEngine) throws {
        let node = e.inputNode, format = node.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw EarFault() }
        pipe.join(node, format); wired = true; e.prepare(); try e.start()
    }
    /// A new request on the same open microphone.
    private func renew() {
        guard on, let voice else { return }
        let old = request, was = task, r = SFSpeechAudioBufferRecognitionRequest()
        r.shouldReportPartialResults = true; r.taskHint = .dictation; r.contextualStrings = hints
        if local && voice.supportsOnDeviceRecognition { r.requiresOnDeviceRecognition = true }
        turn += 1; best = ""; since = nowMs(); news = since; request = r; pipe.aim(r)
        old?.endAudio(); was?.cancel(); task = hearing(voice, r, turn)
    }
    private func later(_ ms: Int) { let mine = turn; Task { try? await Task.sleep(for: .milliseconds(ms)); if on && mine == turn { renew() } } }

    // ───── What comes back ─────
    fileprivate func loud(_ v: Double) { if on { level = v } }
    fileprivate func got(_ n: Int, _ text: String, _ last: Bool, _ fault: Int?) {
        guard on, n == turn else { return }
        if !text.isEmpty { hear(text) }
        guard on, n == turn else { return }
        if last { if going { next() } else { finish() } } else if let fault { broke(fault) }
    }
    private func hear(_ t: String) {
        if t == best { return }
        // After a pause the recogniser may begin its text afresh: what it had is settled first.
        let a = best.split(separator: " "), b = t.split(separator: " ")
        if a.count > b.count && a.first != b.first { let mine = turn; settle(); if !on || mine != turn { return } }
        best = t; tries = 0; news = nowMs(); heard?(going ? t : whole, false)
    }
    private var whole: String { kept.isEmpty ? best : best.isEmpty ? kept : kept + " " + best }
    private func settle() { let t = best; best = ""; if t.isEmpty { return }; if going { heard?(t, true) } else { kept = kept.isEmpty ? t : kept + " " + t } }
    private func next() { let mine = turn; settle(); if on && mine == turn { renew() } }
    private func finish() { let t = whole, f = heard; stop(); if !t.isEmpty { f?(t, true) } }

    /// A request lives about a minute: the next opens in a breath between two words, if there is one. A dictation ends with his silence.
    private func mind() async {
        while on && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(250)); if !on || Task.isCancelled { return }
            let now = nowMs(), quiet = now - news, age = now - since
            if going { if age > 55_000 || (age > 45_000 && quiet > 600 && level < 0.2) { next() } }
            else if whole.isEmpty { if age > 8000 { stop() } }
            else if quiet > 5000 || (quiet > 2200 && level < 0.3) { finish() }
        }
    }
    private func broke(_ code: Int) {
        let mine = turn; pipe.aim(nil)
        if going { settle(); if !on || mine != turn { return } } else if !whole.isEmpty { finish(); return }
        if nowMs() - since > 4000 { tries = 0; if !going { stop(); return } } // it was listening, and nothing was said
        if code == 201 { fail("فعّل الإملاء من إعدادات لوحة المفاتيح في هاتفك، ثم أعد المحاولة."); return }
        tries += 1; if tries < 4 { later(300); return }
        // The phone cannot by itself: its own service may hear it through the network.
        if local && voice?.supportsOnDeviceRecognition == true { local = false; tries = 0; later(120); return }
        local = true; fail("التعرّف على الكلام في هاتفك يحتاج الشبكة الآن.")
    }
    private func fail(_ t: String) { let was = on; stop(); if was { trouble = t; Store.shared.tell(t, true) } }
    /// A call came in, or the app went out of sight: nothing listens behind his back.
    private func cut() { if !on { return }; if going { settle(); stop() } else { finish() } }
    /// A headset was put on or taken off: the microphone is joined again.
    private func rewire() {
        guard on, wired, let e = engine, !e.isRunning else { return }
        e.inputNode.removeTap(onBus: 0); wired = false
        do { try wire(e); next() } catch { fail("تعذّر الاستماع الآن. أعد المحاولة.") }
    }
}

/// «أملِه بصوتك»: speaks into any long field.
struct Dictate: View {
    @Binding var text: String
    @State private var mine = false
    init(_ text: Binding<String>) { _text = text }
    var body: some View {
        Button { if mine { Ear.shared.stop() } else { begin() } } label: { sign.frame(width: 40, height: 40).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityLabel("أملِه بصوتك")
            .onChange(of: Ear.shared.on) { _, on in if !on { mine = false } }
            .onDisappear { if mine { Ear.shared.stop() } }
    }
    @ViewBuilder private var sign: some View { if mine { Wave(n: 7) { Ear.shared.level }.frame(width: 28, height: 24) } else { Icon("mic", 21) } }
    private func begin() {
        let put = $text
        Ear.shared.ask { ok in
            if !ok { Store.shared.tell(Ear.shared.trouble, true); return }
            let base = put.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
            Ear.shared.start { t, _ in put.wrappedValue = base.isEmpty ? t : base + " " + t }
            mine = Ear.shared.on
        }
    }
}

// ───── «المُسمِّع»: covered words uncover themselves as he recites ─────
/// One recitation from memory: its words, how far he is, and what is shown of them.
@MainActor @Observable final class TasmeeDesk {
    /// [at]: its place among the said words, -1 for the verse's mark.
    struct Piece: Identifiable { let id: Int; let word: Word; let at: Int }
    struct Verse: Identifiable { let id: Int; let pieces: [Piece] }
    let x: Span
    let said: [Word]
    let verses: [Verse]
    var turn = 0
    var peek = false
    var starts = false
    var stuck = false
    var ended = false
    @ObservationIgnored let track: Follow.Track
    @ObservationIgnored private var still = 0
    @ObservationIgnored private let finished: () -> Void
    init(_ x: Span, _ words: [Word], _ finished: @escaping () -> Void) {
        let l: [Word] = words.filter { !$0.end }
        var out: [Verse] = [], now: [Piece] = [], code = -1, n = 0
        for (i, w) in words.enumerated() {
            if w.code != code { if !now.isEmpty { out.append(Verse(id: code, pieces: now)) }; now = []; code = w.code }
            now.append(Piece(id: i, word: w, at: w.end ? -1 : n)); if !w.end { n += 1 }
        }
        if !now.isEmpty { out.append(Verse(id: code, pieces: now)) }
        self.x = x; said = l; verses = out; self.finished = finished
        track = Follow.Track(l.map { $0.text }, first: x.from.a <= 2)
    }
    /// The verse he is in.
    var at: Int { _ = turn; let d = track.done; if d >= said.count { return verses.count - 1 }; let c = said[d].code; return verses.firstIndex { $0.id == c } ?? 0 }
    var passed: Double { _ = turn; return Double(track.done) / Double(max(1, said.count)) }

    func toggle() {
        if Ear.shared.on { Ear.shared.stop(); return }
        Ear.shared.ask { ok in if ok { self.listen() } else { Store.shared.tell(Ear.shared.trouble, true) } }
    }
    private func listen() {
        if ended { return }
        track.begin(); still = nowMs(); let ahead: [String] = said.dropFirst(track.done).prefix(100).map { $0.text }
        Ear.shared.start(ahead, going: true) { [weak self] t, last in self?.hear(t, last) }
    }
    private func hear(_ t: String, _ last: Bool) {
        if ended { return }
        let was = track.done; track.hear(t); if last { track.begin() }
        if track.done != was { still = nowMs(); stuck = false; buzz() }
        turn += 1; if track.over { end() }
    }
    /// «افتح عليّ»: the next word is shown, and remembered.
    func open() { if ended { return }; track.open(); still = nowMs(); stuck = false; turn += 1; if track.over { end() } }
    func end() { Ear.shared.stop(); if ended { return }; ended = true; if track.done > 0 { UserDefaults.standard.set(true, forKey: "recited") }; if track.share >= 0.8 { finished() } }
    func watch() async {
        while Ear.shared.on && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(700)); let s = nowMs() - still > 7000; if s != stuck { stuck = s } }
        if stuck { stuck = false }
    }
}

struct TasmeeScreen: View {
    @State private var own: Span?
    @State private var desk: TasmeeDesk?
    @State private var bad = false
    @State private var round = 0
    @State private var picking = false
    private var pair: J? {
        let l: [J] = Store.shared.kept(Store.shared.home)?["halaqat"].list ?? []
        return l.first { $0["kind"].s != "tafsir" && $0["portion"].span != nil }
    }
    private var wird: Span? { pair?["portion"].span }
    private var x: Span? { own ?? wird }
    var body: some View {
        ZStack {
            if let desk { TasmeeHearing(d: desk, isWird: desk.x == wird, change: { picking = true }, again: { round += 1 }).id(ObjectIdentifier(desk)) } else { waiting }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { if let s = Store.shared.span { own = s; Store.shared.span = nil } }
        .task(id: "\(x?.id ?? "")#\(round)") { await load() }
        .onDisappear { Ear.shared.stop() }
        .sheet(isPresented: $picking) { TasmeePick(v: x ?? Span(78, 1, 78, 10), wird: x == wird ? nil : wird) { s in own = s; round += 1 } }
    }
    private var waiting: some View {
        Page {
            if x == nil { Card { Nothing("mushaf", "ماذا تُسمِّع؟", "اختر سورةً أو آياتٍ تحفظها، فتُستر أمامك وتنكشف كلمةً كلمةً وأنت تقرأ."); Btn("اختر المقطع", icon: "mushaf") { picking = true } } }
            else { Wait(bad ? ApiError(status: 0, code: "offline") : nil) { round += 1 } }
        }
    }
    private func load() async {
        desk = nil; bad = false; guard let s = x else { return }
        let mine: String? = s == wird ? pair?["id"].s : nil
        do {
            let w = try await Quran.words(s); if Task.isCancelled { return }
            if w.isEmpty { bad = true } else { desk = TasmeeDesk(s, w) { TasmeeScreen.tell(mine) } }
        } catch { if !Task.isCancelled { bad = true } }
    }
    /// Said well enough: his portion is ticked, and his sheikh sees it.
    @MainActor private static func tell(_ id: String?) {
        guard let id else { return }
        Task { let r = try? await Api.post("/student/ticks", ["key": "wird:" + id, "on": true]); if r != nil { await Store.shared.load(Store.shared.home) } }
    }
}
private struct TasmeePick: View {
    @State var v: Span
    let wird: Span?, pick: (Span?) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        SheetBox("ماذا تُسمِّع؟") {
            SpanPick(v) { v = $0 }; Btn("ابدأ", .go) { pick(v); dismiss() }
            if let wird { Btn("وِردي: \(spanText(wird))", .soft) { pick(nil); dismiss() } }
        }
    }
}

private struct TasmeeHearing: View {
    let d: TasmeeDesk, isWird: Bool, change: () -> Void, again: () -> Void
    var body: some View {
        if d.ended { TasmeeResult(d: d, isWird: isWird, again: again) } else { VStack(spacing: 0) { pages; TasmeePanel(d: d) }.task(id: Ear.shared.on) { await d.watch() } }
    }
    private var pages: some View {
        let here = d.at
        return ScrollViewReader { p in
            ScrollView { LazyVStack(alignment: .leading, spacing: 13) { top; ForEach(Array(d.verses.enumerated()), id: \.element.id) { v in TasmeeVerse(d: d, v: v.element, here: v.offset == here).id(v.element.id) } }.padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 24).frame(maxWidth: 720).frame(maxWidth: .infinity) }
                .onChange(of: here) { _, i in if i > 0 { withAnimation(.easeOut(duration: 0.5)) { p.scrollTo(d.verses[i].id, anchor: UnitPoint(x: 0.5, y: 0.2)) } } }
        }
    }
    private var top: some View {
        HStack(spacing: 9) {
            VStack(alignment: .leading, spacing: 0) { Txt(spanText(d.x), .title); Txt(Ear.shared.on ? "أسمعك… اقرأ على مهلك" : "اضغط الميكروفون واقرأ من حفظك", .caption) }.frame(maxWidth: .infinity, alignment: .leading)
            Round("tiles", g("تحدَّ حفظك", "تحدَّي حفظكِ")) { Ear.shared.stop(); Store.shared.span = d.x; Store.shared.go("/app/challenge") }
            Btn("غيّره", .soft, icon: "edit", wide: false, small: true) { Ear.shared.stop(); change() }
        }
    }
}
private struct TasmeeVerse: View {
    let d: TasmeeDesk, v: TasmeeDesk.Verse, here: Bool
    var body: some View {
        let _ = d.turn
        Flow(gap: 5, line: 9) { ForEach(v.pieces) { p in word(p) } }
            .environment(\.layoutDirection, .rightToLeft).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, here ? 14 : 8).padding(.vertical, 10)
            .background { if here { RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Paper) } }
    }
    @ViewBuilder private func word(_ p: TasmeeDesk.Piece) -> some View {
        if p.at < 0 { Glyph(p.word, 30) } else { said(p, d.track.state[p.at]) }
    }
    /// What needs saying of a word is said under it, never on it.
    private func said(_ p: TasmeeDesk.Piece, _ s: Int) -> some View {
        let first = d.starts && p.id == v.pieces.first?.id, shown = s > 0 || (d.peek && here) || first
        return Glyph(p.word, 30, hidden: !shown).overlay(alignment: .bottom) { if s > 1 { Circle().fill(s == 2 ? Purple : Green).frame(width: 6, height: 6).offset(y: 5) } }
    }
}
private struct TasmeePanel: View {
    let d: TasmeeDesk
    private var ear: Ear { Ear.shared }
    var body: some View {
        VStack(spacing: 12) {
            Meter(d.passed)
            if d.stuck { Txt("توقّفت؟ أفتح عليك كلمة", .small, Green) }
            HStack { bubble("hand", "افتح عليّ") { d.open() }; Spacer(minLength: 0); mic; Spacer(minLength: 0); bubble(d.peek ? "eye-off" : "eye", d.peek ? "استرها" : "أرني") { d.peek.toggle() } }
            if !ear.trouble.isEmpty { trouble }
            HStack { Chip("أوائل الآيات ظاهرة", d.starts) { d.starts.toggle() }; Spacer(minLength: 0); if d.passed > 0 { LinkBtn("انتهيت", "check") { d.end() } } }
        }
        .padding(.horizontal, 18).padding(.vertical, 15).frame(maxWidth: 720).frame(maxWidth: .infinity)
        .background { UnevenRoundedRectangle(topLeadingRadius: 34, topTrailingRadius: 34, style: .continuous).fill(Paper).shadow(color: Solid.opacity(0.22), radius: 12, y: -6).ignoresSafeArea(edges: .bottom) }
    }
    @ViewBuilder private var trouble: some View {
        Warn(ear.trouble, "mic-off")
        if ear.trouble.contains("إعدادات") { LinkBtn("افتح الإعدادات") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } } }
    }
    private var mic: some View {
        Button { buzz(); d.toggle() } label: {
            ZStack { Circle().fill(ear.on ? GreenFill : PurpleFill).shadow(color: (ear.on ? Leafy : Solid).opacity(0.5), radius: 9, y: 8); if ear.on { Wave(color: .white, n: 9) { Ear.shared.level }.frame(width: 46, height: 34) } else { Icon("mic", 34, .white) } }.frame(width: 82, height: 82).contentShape(Circle())
        }.buttonStyle(.plain).accessibilityLabel(ear.on ? "أوقف التسميع" : "ابدأ التسميع")
    }
    private func bubble(_ icon: String, _ t: String, act: @escaping () -> Void) -> some View {
        Button { buzz(); act() } label: { VStack(spacing: 5) { Icon(icon, 23).frame(width: 48, height: 48).background(Tint, in: Circle()); Txt(t, .tiny, lines: 1) }.frame(width: 92).padding(.vertical, 6).contentShape(Rectangle()) }.buttonStyle(.plain)
    }
}

private struct TasmeeResult: View {
    let d: TasmeeDesk, isWird: Bool, again: () -> Void
    @State private var w = Work()
    @State private var sent = false
    private var p: Int { Int(d.track.share * 100) }
    private var opened: [Word] { d.track.opened().map { d.said[$0] } }
    /// Not made out from his voice, or opened for him; one word for each verse.
    private var weak: [Word] {
        var seen = Set<Int>(), out: [Word] = []
        let all: [Word] = d.track.unsure().map { d.said[$0] } + opened
        for q in all where seen.insert(q.code).inserted { out.append(q) }
        return out
    }
    var body: some View {
        let l = weak
        Page { top; if !l.isEmpty { look(Array(l.prefix(12))) }; acts(l); Txt("يتابع المُسمِّع حفظك كلمةً كلمة، ولا يحكم على تجويدك. وصوتك يعالجه هاتفك، ولا تحفظه المقرأة.", .caption, center: true).frame(maxWidth: .infinity) }
    }
    private var praise: String { p >= 97 && opened.isEmpty ? "سمّعتها كاملةً، ثبّتها الله" : p >= 80 ? "أحسنت، حفظٌ حسن" : "بارك الله فيك، تحتاج إعادة" }
    private var what: String {
        let n = opened.count, t = spanText(d.x); if n == 0 { return t }
        return t + "، وفُتح عليك في " + count(n, "كلمة", "كلمتين", "كلمات", "كلمةً")
    }
    private var top: some View {
        Hero {
            VStack(spacing: 10) {
                Joy { Ring(Double(p) / 100, 128, 12) { Txt("\(ar(p))٪", .headlineM) } }
                Txt(praise, .headline, center: true); Txt(what, center: true)
                if isWird && p >= 80 { Pill("عُلّم وِردك، ويراه شيخك", Wash, Green, icon: "check") }
            }.frame(maxWidth: .infinity)
        }
    }
    private func look(_ l: [Word]) -> some View {
        Card {
            Head("راجع هذه بعينك", "لم أتبيّنها من صوتك، أو فُتح عليك فيها. والحكم لشيخك", "eye")
            ForEach(Array(l.enumerated()), id: \.offset) { q in if q.offset > 0 { Sep() }; row(q.element) }
        }
    }
    private func row(_ q: Word) -> some View {
        HStack(spacing: 12) { WordAt(q.s, q.a, q.w, 34); Txt("\(SURAHS[q.s - 1]) \(ar(q.a))", .small).frame(maxWidth: .infinity, alignment: .leading); Round("sound", "اسمع الآية", fill: Tint) { Recite.shared.play(Span(q.s, q.a, q.s, q.a), "ts\(q.s):\(q.a)") } }.padding(.vertical, 5)
    }
    private func acts(_ l: [Word]) -> some View {
        VStack(spacing: 9) {
            Btn("سمّعها مرّةً أخرى", p >= 97 ? .soft : .go, icon: "refresh", act: again)
            if !l.isEmpty && !sent { Btn("تعود إليّ في مراجعة الغد", .soft, icon: "swap", on: !w.busy) { send(l) } }
            Btn(g("تحدَّ حفظك فيها", "تحدَّي حفظكِ فيها"), .soft, icon: "tiles") { Store.shared.span = d.x; Store.shared.go("/app/challenge") }
            Btn("عُد إلى يومك", .line) { Store.shared.stepBack() }
        }
    }
    private func send(_ l: [Word]) {
        let pages: [Int] = Array(Set(l.map { pageOf(Ref($0.s, $0.a)) })).sorted()
        w.run("تعود إليك غدًا إن شاء الله.", then: { sent = true; Store.shared.refresh("/student/progress") }) { for n in pages.prefix(4) { try await Api.post("/student/reviews", ["from": n, "to": n, "firm": false]) } }
    }
}
