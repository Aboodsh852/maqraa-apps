import AVFoundation
import SwiftUI
import WebRTC

/// The gate pages: the maqraa's name, and one thing to do. [open]: the content brings its own title.
struct Gate<C: View>: View {
    let title: String, sub: String, back: (() -> Void)?, open: Bool; let content: C
    init(_ title: String, _ sub: String = "", back: (() -> Void)? = nil, open: Bool = false, @ViewBuilder content: () -> C) { self.title = title; self.sub = sub; self.back = back; self.open = open; self.content = content() }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 11) {
                    if let back { Round("back", "رجوع", act: back) }
                    GateMark()
                    VStack(alignment: .leading, spacing: 0) { Txt("مقرأة الارتقاء", .medium); Txt("لقاؤك مع القرآن وشيخك", .caption) }
                    Spacer(minLength: 0)
                }
                if !open { VStack(alignment: .leading, spacing: 3) { Txt(title, .display); if !sub.isEmpty { Txt(sub, .large) } } }
                content
            }.padding(18).frame(maxWidth: 620).frame(maxWidth: .infinity)
        }.scrollDismissesKeyboard(.interactively).foregroundStyle(Purple).environment(\.layoutDirection, .rightToLeft).environment(\.boxed, true)
    }
}
/// The mark: a ring of listeners around their sheikh, one of them green.
private struct GateMark: View {
    var body: some View {
        Canvas { c, z in
            let k = z.width / 64
            func dot(_ x: Double, _ y: Double, _ r: Double, _ col: Color) { c.fill(Path(ellipseIn: CGRect(x: (x - r) * k, y: (y - r) * k, width: 2 * r * k, height: 2 * r * k)), with: .color(col)) }
            dot(32, 32, 8, .white)
            for (x, y) in [(32, 11.5), (49.8, 21.8), (49.8, 42.2), (14.2, 42.2), (14.2, 21.8)] { dot(x, y, 4.6, .white) }
            dot(32, 52.5, 5.4, Leafy)
        }.frame(width: 46, height: 46).background(PurpleFill, in: RoundedRectangle(cornerRadius: 14)).accessibilityHidden(true)
    }
}

struct SpanPick: View {
    let v: Span; let set: (Span) -> Void
    init(_ v: Span, set: @escaping (Span) -> Void) { self.v = v; self.set = set }
    private var surahs: [(Int, String)] { SURAHS.enumerated().map { ($0.offset + 1, "\(ar($0.offset + 1)) · \($0.element)") } }
    private var ayat: [(Int, String)] { (1...AYAT[v.from.s - 1]).map { ($0, ar($0)) } }
    private var last: Int { v.to.s == v.from.s ? v.to.a : AYAT[v.from.s - 1] }
    var body: some View {
        let s = v.from.s
        VStack(spacing: 9) {
            Pick("السورة", surahs, s) { n in set(Span(n, 1, n, min(AYAT[n - 1], 10))) }
            HStack(spacing: 9) {
                Pick("من الآية", ayat, v.from.a) { a in set(Span(s, a, s, max(a, last))) }
                Pick("إلى الآية", ayat, last) { b in set(Span(s, min(v.from.a, b), s, b)) }
            }
        }
    }
}
/// Enough of the verse to know the place, and nothing of what follows.
struct OpeningWords: View {
    let r: Ref; @State private var words: [Word] = []
    init(_ r: Ref) { self.r = r }
    var body: some View {
        Group { if words.isEmpty { Color.clear.frame(height: 70) } else { Glyphs(words, 38, center: true) } }
            .task(id: r) { words = []; let l = ((try? await Quran.words(Span(r, r))) ?? []).filter { !$0.end }; words = Array(l.prefix(l.count > 7 ? 4 : max(2, (l.count + 1) / 2))) }
    }
}

enum RoomSheet: String, Identifiable { case span, cheer, play, lesson, quiz, rate, close, word; var id: String { rawValue } }

/// What the meeting's screen holds beside the line itself.
@MainActor @Observable final class RoomDesk {
    let id: String, live: Live, me: Me
    var entered = false
    var sheet: RoomSheet?
    var word: Word?
    var now = nowMs()
    var point: Ref3?
    var cheer = ""
    var sign = ""
    var result: J?
    var taps = [0, 0, 0]
    var since = -1
    var firstBack = 0
    var signed = -1
    var waiting: J?
    var ahead: J?
    var host: Bool { me.sheikh }
    var visit: Bool { me.admin }
    init(_ id: String) { self.id = id; let m = Store.shared.me ?? Me(name: "", role: "student", gender: "m", code: "", child: false); me = m; live = Live(id, m.sheikh ? "host" : m.admin ? "visitor" : "student") }

    var home: J? { visit ? nil : Store.shared.data[Store.shared.home] ?? Store.shared.kept(Store.shared.home) }
    var pair: J? { home?["halaqat"].list.first { $0["id"].s == id } }
    var other: String { host ? pair?["student"]["name"].s ?? "" : pair?["supervisor"].s ?? "" }
    var room: J? { live.room }
    var inside: Bool { live.status == "in" && room != nil }
    var over: Bool { ["ended", "removed", "elsewhere", "refused"].contains(live.status) }
    var kindNow: Kind { let k = room?["kind"].s ?? ""; return kind(k.isEmpty ? pair?["kind"].s ?? "hifz" : k) }
    var people: [J] { room?["people"].list ?? [] }
    var student: J? { people.first { $0["role"].s == "student" } }
    var sheikh: J? { people.first { $0["role"].s == "host" } }
    var visitors: [J] { people.filter { $0["role"].s == "visitor" } }
    var quiz: J? { room?["quiz"].orNil }
    var reader: J? { room?["reader"].orNil }
    var span: Span? { room?["span"].span }
    var marks: [J] { room?["marks"].list ?? [] }
    var card: J? { guard let p = student?["p"].s else { return nil }; return live.cards?[p].orNil }
    var firstMeeting: Bool { guard let c = card else { return false }; return c["last"].no && c["now"].no }
    var page: Int { let p = room?["page"].i ?? 0; return p > 0 ? p : span.map { pageOf($0.from) } ?? 1 }
    var onward: J? { guard host else { return nil }; let l = (waiting?["next"].list ?? []).filter { $0["halaqa"].s != id && $0["at"].i < now + 40 * MIN }; return l.first { $0["here"].yes } ?? l.first }
    func tally(_ i: Int) -> Int { taps[i] + marks.filter { m in let k = m["kind"].s; return (k == "h.waver" ? 2 : k.hasPrefix("k.") || k.hasPrefix("w.") ? 1 : 0) == i }.count }
    /// The meeting's length and what has passed of it.
    var total: Int { let t = room?["duration"].i ?? 0; return (t > 0 ? t : 30) * MIN }
    var spent: Int { guard let r = room else { return 0 }; return max(0, now - r["openedAt"].i) }
    /// The suggested plan as it stood when first asked for: what is marked during the meeting does not change it.
    @ObservationIgnored private var plan: [Part]?
    var parts: [Part] { if let p = plan { return p }; guard let x = pair else { return [] }; let l: [Part] = planFor(x); plan = l; return l }

    func begin() {
        Ear.shared.held = true; Ear.shared.stop() // the microphone is the meeting's
        live.onPlay = { s, a in Recite.shared.stop(); Recite.shared.play(Span(s, a, s, a), "room\(s):\(a)") }
        live.onPoint = { [weak self] p in self?.point = p; self?.after(9) { if $0.point == p { $0.point = nil } } }
        live.onCheer = { [weak self] k in self?.cheer = CHEERS.indices.contains(k) ? CHEERS[k] : ""; self?.after(3.2) { $0.cheer = "" } }
        live.onSign = { [weak self] k in UINotificationFeedbackGenerator().notificationOccurred(.warning); self?.sign = SIGNS.indices.contains(k) ? SIGNS[k] : ""; self?.after(12) { $0.sign = "" } }
        live.onResult = { [weak self] r in if r["on"].yes { Store.shared.tell(r["rating"].yes ? "قدّر شيخك هذا الموضع: \(RATING[r["rating"].i] ?? "")" : "حُفظ هذا الموضع، وتابعا.") } else { self?.result = r } }
        live.onQuiz = { [weak self] a, b in Store.shared.tell(self?.host == true ? "أتمّ \(ar(a)) من \(ar(b))، وحُفظت النتيجة." : a == b ? "أتممت المواضع كلّها، ثبّتك الله." : "أتممت \(ar(a)) من \(ar(b)).") }
        live.knock()
    }
    private func after(_ s: Double, _ f: @escaping (RoomDesk) -> Void) { Task { [weak self] in try? await Task.sleep(for: .seconds(s)); if let self { f(self) } } }
    /// Asked at the moment it is needed. Without the microphone one still hears.
    func enter() {
        Task {
            if !visit { _ = await AVAudioApplication.requestRecordPermission() }
            if Recite.shared.mini { Recite.shared.stop() } // one voice at a time
            entered = true; live.start(); if host { live.openMic() } else if !visit { live.willing = true }
        }
    }
    func camera() { if live.cam == "on" { live.closeCam() } else { Task { _ = await AVCaptureDevice.requestAccess(for: .video); live.openCam() } } }
    func out() { live.leave(); Recite.shared.stop(); Store.shared.live = nil; Store.shared.refresh(Store.shared.home) }
    func leaveOrAsk() { if host && inside { sheet = .close; return }; if now - firstBack < 3500 { out() } else { firstBack = nowMs(); Store.shared.tell(g("المس «اخرج» مرّةً أخرى لتخرج من اللقاء.", "المسي «اخرج» مرّةً أخرى لتخرجي من اللقاء."), true) } }
    func next() { guard let o = onward else { return }; live.leave(); Store.shared.straight = o["halaqa"].s; Store.shared.refresh(Store.shared.home); Store.shared.live = o["halaqa"].s }
    func show(_ s: Span) { live.send(["t": "show", "from": s.from, "to": s.to]) }
    func tick() {
        now = nowMs(); let s = reader?["since"].i ?? 0
        if s != since { since = s; taps = [0, 0, 0] }
    }
    func askCards() { if host && inside { live.send(["t": "cards"]) } }
}

struct RoomScreen: View {
    @State private var d: RoomDesk
    init(id: String) { _d = State(initialValue: RoomDesk(id)) }
    var body: some View {
        ZStack {
            Air()
            if !d.entered { RoomDoor(d: d) } else if d.over { RoomOver(d: d) } else { RoomInside(d: d) }
            RoomSigns(d: d)
        }
        .environment(\.layoutDirection, .rightToLeft).foregroundStyle(Purple)
        .overlay(alignment: .bottom) { RoomToast() }
        .sheet(item: $d.sheet) { s in RoomSheets(d: d, sheet: s) }
        .task { d.begin(); if !d.visit { await Store.shared.load(Store.shared.home) }; if Store.shared.straight == d.id { Store.shared.straight = ""; d.enter() } }
        .task { while !Task.isCancelled { d.tick(); try? await Task.sleep(for: .seconds(1)) } }
        .task { while d.host && !Task.isCancelled { if let w = try? await Api.get("/supervisor/waiting") { d.waiting = w }; try? await Task.sleep(for: .seconds(30)) } }
        .task { while d.me.student && !Task.isCancelled { if d.live.status == "waiting" { d.ahead = try? await Api.get("/student/halaqat/\(d.id)/line") }; try? await Task.sleep(for: .seconds(d.live.status == "waiting" ? 20 : 3)) } }
        .onChange(of: d.inside) { d.askCards() }
        .onChange(of: d.student != nil) { d.askCards() }
        .onChange(of: d.live.status) { _, s in if s == "ended" { Task { try? await Task.sleep(for: .seconds(1.2)); await Store.shared.load(Store.shared.home) } } }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false; d.live.leave(); Ear.shared.held = Store.shared.live != nil } // the next meeting may have opened already
        .interactiveDismissDisabled()
    }
}

// ───── The door ─────
private struct RoomDoor: View {
    let d: RoomDesk
    private var title: String { d.host ? (d.other.isEmpty ? "اللقاء جاهز" : "لقاء \(d.other)") : d.visit ? "زيارة اللقاء" : g("لقاؤك مع شيخك", "لقاؤك مع معلّمتك") }
    private var sub: String {
        guard let p = d.pair else { return d.visit ? "تستمع ويُرى اسمك، ولا تتكلّم" : "" }
        return "\(d.kindNow.label)، \(minutes(p["duration"].i))" + (!d.host && !d.other.isEmpty ? "، مع \(d.other)" : "")
    }
    private var micText: String { (d.host ? "حين تدخل، وتكتمه متى شئت" : g("حين يجتمع بك شيخك، وتكتمه متى شئت", "حين تجتمع بك معلّمتك، وتكتمينه متى شئت")) + ". وكاميرتك مغلقة، ولا تسجيل." }
    var body: some View {
        Gate(title, sub) {
            if !d.visit { scene }
            brief
            if d.host && d.pair != nil { Card { Head("خطّةٌ مقترحة", "بقدر وقتكما، وغيّر فيها ما شئت", "list", true); PlanView(d.parts) } }
            HStack(spacing: 9) { Circle().fill(d.live.ready ? Green : Tint2).frame(width: 10, height: 10); Txt(d.live.ready ? "الاتصال جاهز" : "نجهّز الاتصال…", .small) }
            Btn(d.host ? g("ابدأ اللقاء", "ابدئي اللقاء") : g("ادخل", "ادخلي"), .go, icon: "live") { d.enter() }
            Btn("رجوع", .soft) { d.out() }
        }
    }
    /// Who is at the door, and whether the way is open.
    private var scene: some View {
        let ready = d.live.ready
        return Seats(f: d.me.f, .rest, host: d.host || d.pair?["liveAt"].yes == true, guest: !d.host || d.onward == nil) {
            Txt(ready ? "الباب مفتوح" : "نجهّز الصوت", .medium, center: true)
            Wave(color: ready ? Green : Purple, n: 9) { d.live.ready ? 0.4 : 0.1 }.frame(width: 72, height: 26)
        }
    }
    private var brief: some View {
        Card {
            if let s = d.pair?["portion"].span { Line(spanText(s), d.pair?["review"].span.map { "ومراجعة: \(spanText($0))" } ?? (d.host ? "وِرده اليوم" : "وِردك اليوم"), "mushaf", true); Sep() }
            if d.visit { Line("ميكروفونك مغلق", "يُرى اسمك في اللقاء، ولا يُسمع منك شيء", "ear") } else { Line("يُفتح ميكروفونك", micText, "mic") }
        }
    }
}

// ───── After it ─────
private struct RoomOver: View {
    let d: RoomDesk; @State private var said = 0
    private var ended: Bool { d.live.status == "ended" }
    private var title: String {
        if let r = d.result?["rating"].i, let t = RATING[r] { return t }
        return ["ended": "خُتم اللقاء", "removed": "أُخرجت من اللقاء", "elsewhere": "فُتح اللقاء في جهازٍ آخر", "refused": "تعذّر الدخول"][d.live.status] ?? ""
    }
    var body: some View {
        Gate(title, ended ? (d.host ? "حُفظ التقدير والوِرد القادم، ووصل الخبر." : "تقبّل الله منك.") : d.live.problem) {
            if let n = d.result?["note"].s, !n.isEmpty { Note(n) }
            if ended && !d.visit { sound }
            if ended && d.host { onward } else if ended { again }
            Btn(d.host ? "إلى يومي" : "إلى صفحتي", d.host && d.onward != nil ? .soft : .main) { d.out() }
        }
    }
    private var sound: some View {
        Card {
            Txt(said == 0 ? "كيف كان الصوت؟" : said == 3 ? "الحمد لله" : "شكرًا، وصل الإدارةَ لتنظر فيه", .medium)
            if said == 0 { Wrap { ForEach([3, 2, 1], id: \.self) { n in Chip(SOUND[n]!) { said = n; Task { _ = try? await Api.post("/live/\(d.id)/sound", ["sound": n]) } } } } }
        }
    }
    @ViewBuilder private var onward: some View {
        if let o = d.onward { Btn("\(g("ابدأ لقاء", "ابدئي لقاء")) \(o["name"].s)", .go, icon: "live") { d.next() }; Txt(o["here"].yes ? "ينتظر عند الباب الآن" : "موعده \(clock(o["at"].i))") }
    }
    @ViewBuilder private var again: some View {
        if let p = d.pair, p["next"].i > d.now { Card { Line("لقاؤك القادم \(whenText(p["next"].i, d.now))", p["portion"].span.map { "وِردك: \(spanText($0))" } ?? "", "calendar", true) } }
    }
}

// ───── Inside ─────
private struct RoomInside: View {
    let d: RoomDesk
    var body: some View {
        VStack(spacing: 0) {
            RoomTop(d: d)
            ScrollView {
                VStack(spacing: 13) {
                    RoomFaces(d: d)
                    if d.inside { RoomNow(d: d); RoomState(d: d); if d.host { RoomKit(d: d) } else if d.me.student { RoomStudentKit(d: d) }; RoomMarks(d: d); RoomText(d: d) } else { RoomWait(d: d) }
                }.padding(14).frame(maxWidth: 820).frame(maxWidth: .infinity)
            }.coordinateSpace(name: "room")
            if d.inside && d.host && d.reader != nil && d.quiz == nil && d.kindNow.counts { RoomTally(d: d) }
            RoomBar(d: d)
        }
    }
}
private struct RoomTop: View {
    let d: RoomDesk
    private var total: Int { d.total }
    private var spent: Int { d.spent }
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Txt(d.host ? d.other : d.kindNow.meet, .title, lines: 1)
                    if d.inside { Txt(spent < total ? "بقي \(stopwatch(total - spent))" : "زاد \(stopwatch(spent - total))", .small, total - spent < 5 * MIN ? Green : Purple).monospacedDigit() }
                }
                Spacer(minLength: 0)
                Round(d.live.speaker ? "sound" : "ear", "السمّاعة") { d.live.flipSpeaker() }
                if d.live.cam == "on" { Round("swap", "اقلب الكاميرا") { d.live.flip() } }
            }
            if d.inside { Meter(Double(spent) / Double(total)) }
        }.padding(.horizontal, 14).padding(.vertical, 8)
    }
}
private struct SeenKey: PreferenceKey { static var defaultValue = true; static func reduce(value: inout Bool, nextValue: () -> Bool) { value = nextValue() } }
private struct RoomFaces: View {
    let d: RoomDesk
    private func picture(_ p: J?) -> RTCVideoTrack? { p.flatMap { d.live.pictures[$0["p"].s] } }
    private var sheikhFace: some View {
        let n = d.sheikh?["name"].s ?? (d.host ? d.me.name : d.other)
        return Face(name: n.isEmpty ? "الشيخ" : n, here: d.inside && d.sheikh != nil, mine: d.host, level: d.host ? d.live.myLevel : d.live.hostLevel, pic: d.host ? d.live.mine : picture(d.sheikh), muted: d.host && d.live.muted, mirror: d.host && d.live.mirrored, f: d.me.f)
    }
    private var studentFace: some View {
        let own = d.me.student, n = d.student?["name"].s ?? (own ? d.me.name : d.other)
        return Face(name: n.isEmpty ? "الطالب" : n, here: d.inside && d.student != nil, mine: own, level: own ? d.live.myLevel : d.live.readerLevel, pic: own ? d.live.mine : picture(d.student), muted: own && d.live.muted, mirror: own && d.live.mirrored, f: d.me.f)
    }
    private var shown: Bool { d.live.mine != nil || !d.live.pictures.isEmpty }
    var body: some View {
        Group { if shown { HStack(spacing: 12) { if d.host { studentFace; sheikhFace } else { sheikhFace; studentFace } } } else { RoomSeats(d: d) } }
            .background(GeometryReader { z in Color.clear.preference(key: SeenKey.self, value: z.frame(in: .named("room")).maxY > 30) })
            .onPreferenceChange(SeenKey.self) { seen in Task { @MainActor in d.live.look(seen ? 1 : 0) } } // what no one sees is not sent
    }
}
/// No one shows his picture: the two of them on their rugs, their real voices going between them, and what remains of the time.
private struct RoomSeats: View {
    let d: RoomDesk
    private var guest: Bool { d.me.student || (d.inside && d.student != nil) }
    var body: some View {
        let l = d.live, own = d.me.student, host = d.host
        Seats(f: d.me.f, .real(reader: { own ? l.myLevel : l.readerLevel }, host: { host ? l.myLevel : l.hostLevel }), host: d.inside && d.sheikh != nil, guest: guest) { midst }.padding(.horizontal, 4)
    }
    @ViewBuilder private var midst: some View { if d.inside { time(d.total - d.spent) } else { Txt("لحظة…", .medium) } }
    @ViewBuilder private func time(_ left: Int) -> some View {
        Txt(stopwatch(abs(left)), .headlineM, left < 5 * MIN ? Green : Purple, lines: 1).monospacedDigit()
        Txt(left > 0 ? "بقي" : "زاد", .small)
        if !d.visit && d.live.muted { Pill("مكتوم", Tint, icon: "mic-off") }
    }
}
/// Where the suggested plan stands now.
private struct RoomNow: View {
    let d: RoomDesk
    private var part: (Part, Int)? {
        guard d.host, d.quiz == nil, d.student != nil else { return nil }
        let m = d.spent / MIN; var past = 0
        for x in d.parts { past += x.minutes; if m < past { return (x, past - m) } }
        return nil
    }
    var body: some View { if let p = part { row(p.0, p.1) } }
    private func row(_ x: Part, _ left: Int) -> some View {
        HStack(spacing: 9) { Icon(x.icon, 18, Green, weight: 2); Txt("الآن: " + x.t, .small, lines: 1).frame(maxWidth: .infinity, alignment: .leading); Txt("بقي لها " + minutes(max(1, left)), .tiny) }
            .padding(.horizontal, 13).padding(.vertical, 8).background(Wash, in: Capsule())
    }
}
private struct Face: View {
    let name: String, here: Bool, mine: Bool, level: Double, pic: RTCVideoTrack?, muted: Bool, mirror: Bool, f: Bool
    var body: some View {
        let v = here ? level : 0
        VStack(spacing: 8) {
            ZStack {
                if let pic { RoomVideo(track: pic, mirror: mirror).clipShape(RoundedRectangle(cornerRadius: 18)) } else {
                    Circle().fill(Green.opacity(0.16 + v * 0.2)).frame(width: 84, height: 84).scaleEffect(1 + v * 0.38)
                    if here { Ava(name, f, 76) } else { Circle().fill(Tint).frame(width: 76, height: 76).overlay(Icon("clock", 29)) }
                }
            }.frame(height: 118).frame(maxWidth: .infinity)
            HStack(spacing: 5) { Txt(mine ? "أنت" : callName(name), .medium, lines: 1); if muted { Icon("mic-off", 15) } }
        }.padding(13).background(Paper, in: RoundedRectangle(cornerRadius: 26)).overlay(RoundedRectangle(cornerRadius: 26).stroke(v > 0.08 ? Green : .clear, lineWidth: 2)).animation(.easeOut(duration: 0.25), value: v)
            .accessibilityElement(children: .ignore).accessibilityLabel("\(name)\(here ? "، حاضر" : "، لم يحضر بعد")")
    }
}
private struct RoomVideo: UIViewRepresentable {
    let track: RTCVideoTrack, mirror: Bool
    final class Box { var track: RTCVideoTrack? }
    func makeCoordinator() -> Box { Box() }
    func makeUIView(context: Context) -> RTCMTLVideoView { let v = RTCMTLVideoView(frame: .zero); v.videoContentMode = .scaleAspectFill; v.clipsToBounds = true; return v }
    func updateUIView(_ v: RTCMTLVideoView, context: Context) {
        v.transform = mirror ? CGAffineTransform(scaleX: -1, y: 1) : .identity
        if context.coordinator.track !== track { context.coordinator.track?.remove(v); track.add(v); context.coordinator.track = track }
    }
    static func dismantleUIView(_ v: RTCMTLVideoView, coordinator: Box) { coordinator.track?.remove(v); coordinator.track = nil }
}
private struct RoomWait: View {
    let d: RoomDesk
    private var busy: Bool { d.ahead?["busy"].yes == true }
    private var title: String { d.live.status == "waiting" ? (busy ? g("شيخك مع طالبٍ قبلك", "معلّمتك مع طالبةٍ قبلك") : g("ننتظر شيخك", "ننتظر معلّمتك")) : d.live.status == "lost" ? "انقطعت الشبكة… نعود الآن" : "لحظة…" }
    var body: some View {
        Txt(title, .headline, center: true).frame(maxWidth: .infinity)
        if d.live.status == "waiting" {
            Txt(busy && d.ahead!["left"].yes ? "نحو \(minutes(d.ahead!["left"].i))، ثم تدخل وحدك" : "وصله أنك عند الباب، وتدخل وحدك حين يفتح", center: true).frame(maxWidth: .infinity)
            if let s = d.pair?["portion"].span { Card { Txt("راجع وِردك: \(spanText(s))", .medium); Passage(s, 27) } }
        }
    }
}
private struct RoomState: View {
    let d: RoomDesk; @State private var w = Work()
    private var status: String { d.student == nil ? "ننتظر \(callName(d.other.isEmpty ? "الطالب" : d.other))" : d.room?["hostHere"].yes != true ? g("ننتظر شيخك", "ننتظر معلّمتك") : d.reader?["away"].yes == true ? "انقطع الاتصال… ننتظره" : "" }
    var body: some View {
        if !status.isEmpty {
            HStack(spacing: 10) {
                Txt(status, .title)
                if d.host && d.student == nil { Btn(d.me.f ? "نادِها" : "نادِه", icon: "bell", wide: false, small: true, on: !w.busy) { w.run("وصل النداء.") { try await Api.post("/supervisor/halaqat/\(d.id)/call") } } }
            }
        }
        if d.live.poor { Warn(g("شبكتك ضعيفة الآن، وقد يتقطّع صوتك", "شبكتكِ ضعيفة الآن، وقد يتقطّع صوتكِ"), "bell-off") }
        else if d.live.shaky.values.contains(true) { Warn(d.host ? "شبكة \(callName(d.other)) ضعيفة الآن، فقد لا يكون ما انقطع تردّدًا" : g("شبكة شيخك ضعيفة الآن، فقد يتقطّع صوته", "شبكة معلّمتك ضعيفة الآن، فقد يتقطّع صوتها"), "bell-off") }
        if d.live.mic == "blocked" { blocked("الميكروفون محجوب. اسمح به من إعدادات الهاتف.", "mic-off") }
        if d.live.cam == "blocked" { blocked("الكاميرا محجوبة. اسمح بها من إعدادات الهاتف.", "cam-off") }
        if !d.live.hasAudio { Warn("الغرفة تعمل، وخادم الصوت لم يُفعَّل بعد.") }
        if Recite.shared.key.hasPrefix("room") { Chip(Recite.shared.label.isEmpty ? "لحظة…" : Recite.shared.label, true, icon: "sound") { Recite.shared.stop() } }
        ForEach(d.visitors.map { $0["name"].s }, id: \.self) { Pill("\($0) يستمع", icon: "ear") }
    }
    private func blocked(_ t: String, _ i: String) -> some View { VStack(spacing: 4) { Warn(t, i); LinkBtn("افتح الإعدادات") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } } } }
}

// ───── What the sheikh has at hand ─────
private struct RoomKit: View {
    let d: RoomDesk
    private let hear: [(String, Span)] = [("الفاتحة", Span(1, 1, 1, 7)), ("أوّل البقرة", Span(2, 1, 2, 7)), ("أوّل الملك", Span(67, 1, 67, 5)), ("الضحى", Span(93, 1, 93, 11))]
    var body: some View {
        if let q = d.quiz { quiz(q) } else {
            if d.firstMeeting && d.kindNow.recite { Txt("أوّل لقاء، اسمعه من:", .small).frame(maxWidth: .infinity, alignment: .leading); Side { ForEach(hear, id: \.0) { x in Chip(x.0, d.span == x.1) { d.show(x.1) } } } }
            spots; tools
        }
        RoomPast(d: d)
        if let o = d.onward { Pill("\(o["name"].s)، \(o["here"].yes ? "ينتظر عند الباب" : clock(o["at"].i))", o["here"].yes ? Wash : Tint, icon: "clock") }
    }
    private func quiz(_ q: J) -> some View {
        Card {
            Head("الموضع \(ar(q["i"].i + 1)) من \(ar(q["n"].i))")
            HStack(spacing: 8) { ForEach([2, 1, 0], id: \.self) { r in Btn(QUIZ_GRADE[r]!, r == 2 ? .go : .soft, small: true) { d.live.send(["t": "grade", "r": r, "i": q["i"].i]) } } }
            Wrap { Chip(q["open"].yes ? "الموضع أمامه" : "أره الموضع", q["open"].yes, icon: "eye") { d.live.send(["t": "reveal"]) }; Chip("أنهِ الاختبار") { d.live.send(["t": "quiz"]) } }
        }
    }
    private var places: [(String, Span)] {
        var l: [(String, Span)] = []
        if let s = d.card?["now"].span { l.append((d.kindNow.key == "tafsir" ? "الدرس" : "الوِرد", s)) }
        if let s = d.card?["nowReview"].span ?? d.card?["review"].span { l.append(("المراجعة", s)) }
        return l
    }
    @ViewBuilder private var spots: some View { if !places.isEmpty { Side { ForEach(places, id: \.0) { x in Chip("\(x.0): \(spanText(x.1))", d.span == x.1) { d.show(x.1) } } } } }
    private var tools: some View {
        Side {
            Chip("كلمةٌ طيّبة", icon: "heart") { d.sheet = .cheer }
            if d.reader != nil && d.kindNow.recite { Chip(d.me.f ? "اختبر حفظها" : "اختبر حفظه", icon: "spark") { d.sheet = .quiz } }
            if let s = d.span { Chip(d.me.f ? "أسمعها آية" : "أسمعه آية", icon: "sound") { d.sheet = .play }; if d.kindNow.recite { TwinLink(s, chip: true) } }
            Chip("فائدة", icon: "bookmark") { d.sheet = .lesson }
        }
    }
}
/// Where this student slipped here before, the sheikh's note to himself, and what he said last time.
private struct RoomPast: View {
    let d: RoomDesk
    private var old: [J] { guard let s = d.span else { return [] }; return Array((d.live.about?["old"].list ?? []).filter { let c = $0["s"].i * 1000 + $0["a"].i; return c >= s.from.code && c <= s.to.code }.prefix(6)) }
    var body: some View {
        if !old.isEmpty {
            Card(pad: 13) { Txt(d.me.f ? "أخطأت هنا من قبل" : "أخطأ هنا من قبل", .small); Side { ForEach(old.indices, id: \.self) { i in VStack(spacing: 0) { WordAt(old[i]["s"].i, old[i]["a"].i, old[i]["w"].i, 25); Txt(markLabel(old[i]["kind"].s), .tiny) } } } }
        }
        if let m = d.live.about?["memo"].s, !m.isEmpty { Warn(m, "lock") }
        if let n = d.live.about?["last"]["note"].s, !n.isEmpty { Warn(n, "talk") }
    }
}
private struct RoomStudentKit: View {
    let d: RoomDesk
    var body: some View {
        if d.room?["hostHere"].yes == true {
            Side { ForEach(SIGNS.indices, id: \.self) { i in Chip(SIGNS[i], d.signed == i) { if d.signed >= 0 { return }; d.live.send(["t": "sign", "k": i]); d.signed = i; Task { try? await Task.sleep(for: .seconds(5)); d.signed = -1 } } } }
        }
    }
}
private struct RoomMarks: View {
    let d: RoomDesk
    var body: some View {
        let l = d.marks.reversed().map { Item($0) }
        if !l.isEmpty {
            Side { ForEach(l) { m in Button { d.live.send(["t": "unmark", "id": m.id]) } label: { VStack(spacing: 0) { WordAt(m.j["s"].i, m.j["a"].i, m.j["w"].i, 29); Txt(markLabel(m.j["kind"].s), .tiny) }.padding(.horizontal, 10).padding(.vertical, 5).background(Paper, in: RoundedRectangle(cornerRadius: 16)) }.buttonStyle(.plain).disabled(!d.host) } }
        }
    }
}
private struct RoomText: View {
    let d: RoomDesk
    var body: some View {
        if let s = d.span { RoomBook(d: d, span: s) } else if let q = d.quiz {
            Hero { Txt("الموضع \(ar(q["i"].i + 1)) من \(ar(q["n"].i))", .small); Txt(g("اقرأ من حفظك من قوله تعالى", "اقرئي من حفظك من قوله تعالى"), .headline); if q["from"]["s"].yes { OpeningWords(q["from"].ref) }; Txt("حتى يقول \(g("شيخك", "معلّمتك")): حسبك") }
        } else if d.host { Card { Line("اعرض موضع القراءة", "يظهر أمامكما من المصحف", "mushaf", true, act: { d.sheet = .span }) } }
        else { Txt("يظهر المصحف هنا حين يفتح الشيخ موضع القراءة.", center: true).frame(maxWidth: .infinity) }
    }
}
/// The mushaf between them: one turns the page, and it turns for both.
private struct RoomBook: View {
    @State private var full = false
    let d: RoomDesk, span: Span; @AppStorage("roomtext") private var text = false
    private var turns: Bool { d.host || d.live.reading }
    private var tap: ((Word) -> Void)? { d.host && (d.reader != nil || !d.kindNow.recite) ? { w in d.word = w; d.sheet = .word } : nil }
    private var chosen: Word? { d.sheet == .word ? d.word : nil }
    private func turn(_ n: Int) { d.live.send(["t": "page", "n": n]) }
    var body: some View {
        Card(pad: 12) {
            HStack { Txt(spanText(span), .medium); Spacer(minLength: 0); if d.host { LinkBtn("غيّره") { d.sheet = .span } }; Round("expand", "ملء الشاشة", fill: Tint, size: 40) { full = true } }
            Seg([(false, "الصفحة"), (true, "المقطع")], text) { text = $0 }
            if text { Passage(span, 30, notes: d.marks, chosen: chosen, tap: tap) } else {
                HStack {
                    if turns { Round("back", "الصفحة السابقة", on: d.page > 1, fill: Tint) { turn(d.page - 1) } }
                    Spacer(); Txt("صفحة \(ar(d.page))\(turns ? "" : " · يقلبها الشيخ")", .small); Spacer()
                    if turns { Round("next", "الصفحة التالية", on: d.page < 604, fill: Tint) { turn(d.page + 1) } }
                }
                Leaf(d.page, notes: d.marks, span: span, point: d.point, chosen: chosen, tap: tap)
            }
            if tap != nil { Txt("المس الكلمة لتحدّد موضع الخطأ ونوعه", .caption) }
        }.fullScreenCover(isPresented: $full) { FullMushaf(page: d.page, span: span, notes: d.marks, point: d.point, touch: tap != nil, turn: turns ? { p in turn(p) } : nil) { w in WordSheet(d: d, w: w) } }
    }
}
private struct RoomTally: View {
    let d: RoomDesk
    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { i in
                Button { UIImpactFeedbackGenerator(style: .light).impactOccurred(); d.taps[i] += 1 } label: { HStack(spacing: 8) { Txt(ar(d.tally(i)), .headline); Txt(["جليّ", "خفيّ", "تردّد"][i], .label) }.frame(maxWidth: .infinity, minHeight: 48).background(Tint, in: RoundedRectangle(cornerRadius: 16)) }.buttonStyle(.plain)
            }
        }.padding(.horizontal, 12).padding(.vertical, 8).background(Paper)
    }
}
private struct RoomBar: View {
    let d: RoomDesk
    private var on: Bool { d.live.mic == "on" && !d.live.muted }
    var body: some View {
        HStack(spacing: 0) {
            if d.inside && d.host { bead("list", "الموضع") { d.sheet = .span } }
            if d.inside && d.live.mayShow && d.room?["camera"].yes == true && !d.visit { bead(d.live.cam == "on" ? "cam" : "cam-off", "صورتك", d.live.cam == "on") { d.camera() } }
            if d.inside && !d.visit { bead(on ? "mic" : "mic-off", d.live.mic == "on" ? (d.live.muted ? "مكتوم" : "صوتك") : "افتح صوتك", on) { if d.live.mic == "on" { d.live.toggleMute() } else { d.live.openMic() } } }
            if d.inside && d.host { bead("check", "اختم", true, Leafy) { d.sheet = d.reader != nil ? .rate : .close } }
            bead("exit", "اخرج") { d.leaveOrAsk() }
        }.padding(.top, 9).padding(.bottom, 4).frame(maxWidth: .infinity).background { Paper.shadow(color: Color.black.opacity(0.1), radius: 14).ignoresSafeArea(edges: .bottom) }
    }
    private func bead(_ icon: String, _ label: String, _ on: Bool = false, _ fill: Color = Solid, act: @escaping () -> Void) -> some View {
        Button { UIImpactFeedbackGenerator(style: .light).impactOccurred(); act() } label: { VStack(spacing: 3) { Circle().fill(on ? fill : Tint).frame(width: 50, height: 50).overlay(Icon(icon, 24, on ? .white : Purple)); Txt(label, .tiny, lines: 1) }.frame(maxWidth: .infinity) }.buttonStyle(.plain)
    }
}
private struct RoomSigns: View {
    let d: RoomDesk
    var body: some View {
        ZStack(alignment: .top) {
            Color.clear.allowsHitTesting(false)
            if !d.cheer.isEmpty { Txt(d.cheer, .display, .white).padding(.horizontal, 34).padding(.vertical, 18).background(GreenFill, in: Capsule()).shadow(radius: 16).frame(maxHeight: .infinity).transition(.scale.combined(with: .opacity)).allowsHitTesting(false) }
            if !d.sign.isEmpty { Button { d.sign = "" } label: { HStack(spacing: 10) { Icon("hand", 21, .white); Txt("\(callName(d.other)): \(d.sign)", .medium, .white) }.padding(.horizontal, 18).padding(.vertical, 13).background(Solid, in: RoundedRectangle(cornerRadius: 20)).shadow(radius: 10) }.buttonStyle(.plain).padding(14).transition(.move(edge: .top)) }
        }.animation(.spring(duration: 0.35), value: d.cheer).animation(.spring(duration: 0.35), value: d.sign)
    }
}
/// The app's own message lies under this cover, so it is shown here too.
private struct RoomToast: View {
    var body: some View {
        let t = Store.shared.toast
        if !t.isEmpty { HStack(spacing: 11) { Icon(Store.shared.warn ? "bell-off" : "check", 19, .white, weight: 2.4); Txt(t, .medium, .white) }.padding(.horizontal, 15).padding(.vertical, 13).background(Solid, in: RoundedRectangle(cornerRadius: 20)).shadow(radius: 12).padding(14).padding(.bottom, 84).allowsHitTesting(false) }
    }
}

// ───── The sheets ─────
private struct RoomSheets: View {
    let d: RoomDesk, sheet: RoomSheet
    var body: some View {
        switch sheet {
        case .span: ShowSheet(d: d)
        case .cheer: SheetBox("كلمةٌ طيّبة") { ForEach(CHEERS.indices, id: \.self) { i in Btn(CHEERS[i], .soft) { d.live.send(["t": "cheer", "k": i]); d.sheet = nil } } }
        case .play: PlaySheet(d: d)
        case .lesson: LessonSheet(to: [(d.id, d.other)], span: d.span)
        case .quiz: RoomQuizSheet(d: d)
        case .rate: RateSheet(d: d)
        case .close: CloseSheet(d: d)
        case .word: if let w = d.word { WordSheet(d: d, w: w) }
        }
    }
}
private struct ShowSheet: View {
    let d: RoomDesk; @State private var v: Span
    init(d: RoomDesk) { self.d = d; _v = State(initialValue: d.span ?? Span(1, 1, 1, 7)) }
    var body: some View { SheetBox("موضع القراءة") { SpanPick(v) { v = $0 }; Btn("اعرضه", .go) { d.show(v); d.sheet = nil } } }
}
private struct PlaySheet: View {
    let d: RoomDesk
    private var ayat: [(Int, String)] { guard let s = d.span else { return [] }; let end = s.from.s == s.to.s ? s.to.a : AYAT[s.from.s - 1]; return (s.from.a...max(s.from.a, min(end, s.from.a + 59))).map { ($0, ar($0)) } }
    var body: some View { SheetBox(d.me.f ? "أسمعها آية" : "أسمعه آية", "تسمعانها معًا بصوت قارئٍ متقن") { Tiles(ayat, 6, on: { _ in false }) { a in d.live.send(["t": "play", "s": d.span?.from.s ?? 1, "a": a]); d.sheet = nil } } }
}
/// The word he touched: its place, and what to say of it by the kind of its sheikh. A slip touched twice is taken back.
private struct WordSheet: View {
    let d: RoomDesk, w: Word
    @State private var lesson = false
    @State private var job = Work()
    @Environment(\.dismiss) private var dismiss
    private var recite: Bool { d.kindNow.recite }
    var body: some View {
        SheetBox(placeOf(w), recite ? "علّم خطأه، والمسه ثانيةً لتزيله. ويصله في لحظته" : "أشر إليها، أو اكتب فيها فائدة") {
            Glyph(w, 54).frame(maxWidth: .infinity)
            HStack(spacing: 9) { Btn("أشر إليها", recite ? .soft : .go, icon: "eye", small: true) { tell(["t": "point", "s": w.s, "a": w.a, "w": w.w]); dismiss() }; Btn(d.me.f ? "أسمعها الآية" : "أسمعه الآية", .soft, icon: "sound", small: true) { tell(["t": "play", "s": w.s, "a": w.a]); dismiss() } }
            if d.reader != nil { ForEach(groupsFor(d.kindNow.key), id: \.self) { g in Txt(g, .small); slips(g) } }
            if recite { Btn("تمّ", .go, icon: "check") { dismiss() } } else { meaning }
        }.sheet(isPresented: $lesson) { LessonSheet(to: [(d.id, d.other)], span: Span(w.s, w.a, w.s, w.a)) }
    }
    @ViewBuilder private var meaning: some View {
        Btn("اكتب فائدةً في هذه الآية", .soft, icon: "bookmark") { lesson = true }
        Btn("مهمّته أن يراجع معناها", .soft, icon: "list", on: !job.busy) { study() }
    }
    private func slips(_ g: String) -> some View { Wrap { ForEach(MARKS.filter { $0.group == g }, id: \.code) { m in slip(m.code, m.label) } } }
    private func slip(_ code: String, _ label: String) -> some View {
        let had: J? = d.marks.first { $0.on(w) && $0["kind"].s == code }
        return Chip(label, had != nil) { if let k = had { tell(["t": "unmark", "id": k["id"].s]) } else { tell(["t": "mark", "s": w.s, "a": w.a, "w": w.w, "kind": code]) } }
    }
    private func tell(_ m: [String: Any?]) { UIImpactFeedbackGenerator(style: .medium).impactOccurred(); d.live.send(m) }
    private func study() {
        let title: String = "راجع معنى الكلمة: " + SURAHS[w.s - 1] + " " + ar(w.a) + "، الكلمة " + ar(w.w), id = d.id
        job.run("وصلته المهمّة.", then: { dismiss() }) { _ = try await Api.post("/supervisor/halaqat/\(id)/tasks", ["title": title, "daily": false]) }
    }
}
private struct CloseSheet: View {
    let d: RoomDesk
    var body: some View {
        let reading = d.reader != nil
        SheetBox(reading ? "ختم اللقاء" : d.student != nil ? "ختم اللقاء؟" : d.me.f ? "لم تحضر؟" : "لم يحضر؟", reading ? "قدّره أوّلًا، أو اختم بلا تقدير وتقدّره لاحقًا" : "يُحفظ الحضور، ويُدعى الغائب إلى حجز بديل") {
            if reading { Btn(g("قدّره واختم", "قدّريها واختمي"), .go) { d.sheet = .rate } }
            Btn(reading ? "اختم بلا تقدير" : "اختم اللقاء", reading ? .soft : .main) { d.live.send(["t": "close"]); d.sheet = nil }
            Btn("اخرج قليلًا واتركه مفتوحًا", .soft) { d.sheet = nil; d.out() }
            if let s = d.student { more(s) }
        }
    }
    @ViewBuilder private func more(_ s: J) -> some View {
        if d.room?["cams"].list.contains(where: { $0.s == s["p"].s }) == true { LinkBtn("أغلق كاميرته", "cam-off") { d.live.send(["t": "camstop", "p": s["p"].s]); d.sheet = nil } }
        LinkBtn("أخرجه من اللقاء", "exit") { d.live.send(["t": "kick", "p": s["p"].s]); d.sheet = nil }
    }
}
private struct RoomQuizSheet: View {
    let d: RoomDesk; @State private var from = "mix"; @State private var n = 5; @State private var v = Span(78, 1, 78, 40); @State private var info: J?; @State private var w = Work()
    private var url: String { "/supervisor/halaqat/\(d.id)/quiz" }
    var body: some View {
        SheetBox(d.me.f ? "اختبار حفظها" : "اختبار حفظه", "يظهر له مطلع الآية وحده، وأمامك الصفحة كاملة") {
            Tiles([("mix", "محفوظه كلّه"), ("weak", "ما ضعف منه"), ("own", "مقطعٌ أختاره")], 3, on: { $0 == from }) { from = $0 }
            if from == "own" { SpanPick(v) { v = $0 } }
            Txt("كم موضعًا؟", .small); Seg([3, 5, 10].map { ($0, ar($0)) }, n) { n = $0 }
            Btn("ابدأ الاختبار", .go, on: !w.busy) { start() }
            if let l = info?["last"].orNil { Txt("آخر اختبار \(day(l["at"].i)): أتمّ \(ar(l["good"].i)) من \(ar(l["total"].i))", .caption) }
        }.task { info = try? await Api.get(url); if let i = info, i["places"].list.isEmpty { from = "own" } }
    }
    private func start() {
        w.run {
            var l: [Span]
            if from == "own" { l = quizFrom(v, n) } else { l = try await Api.get("\(url)?n=\(n)&only=\(from)")["places"].list.compactMap { $0.span } }
            if l.isEmpty { Store.shared.tell(from == "own" ? "المقطع قصير. وسّعه قليلًا." : "لا يكفي ما سُمع منه لاختبار.", true); return }
            d.live.send(["t": "quiz", "list": l]); d.sheet = nil
        }
    }
}

/// Closing the meeting, each by its kind: what was counted during the reading arrives here already counted.
private struct RateSheet: View {
    let d: RoomDesk, k: Kind, span: Span?, review: Span?, due: Span?, begin: Bool, said: [(String, Ref)]
    @State private var levels: [String: Int] = [:]; @State private var n: [Int]; @State private var touched: Bool; @State private var own = 0; @State private var note = ""; @State private var heard = false; @State private var give = true
    @State private var picked: Span?; @State private var changing = false; @State private var mine: [String]; @State private var goal: Span?; @State private var knowing = false
    /// Which of the drafts is shown, and whether he has taken the words into his own hand.
    @State private var turn = 0; @State private var byHand = false
    init(d: RoomDesk) {
        self.d = d; k = d.kindNow; span = d.span; review = d.card?["nowReview"].span; due = d.card?["review"].span; begin = d.firstMeeting
        said = d.marks.map { ($0["kind"].s, Ref($0["s"].i, $0["a"].i)) }
        let t = [d.tally(0), d.tally(1), d.tally(2)]; _n = State(initialValue: t); _touched = State(initialValue: t.reduce(0, +) > 0); _mine = State(initialValue: d.home?["phrases"].list.map { $0.s } ?? [])
    }
    private var hint: Int {
        if k.counts && (touched || !levels.isEmpty) { let x = Double(n[0]) * 2 + Double(n[1]) + Double(n[2]) * 0.5; return x == 0 ? 4 : x <= 2 ? 3 : x <= 5 ? 2 : 1 }
        if levels.isEmpty { return 0 }
        let a = Double(levels.values.reduce(0, +)) / Double(levels.count); return a >= 2.8 ? 4 : a >= 2.3 ? 3 : a >= 1.7 ? 2 : 1
    }
    private var rating: Int { own > 0 ? own : hint }
    private var next: Span? { if let picked { return picked }; guard let s = span else { return nil }; return rating == 1 ? s : nextSpan(s, back: (review?.from.s ?? 0) > s.from.s) }
    private var name: String { callName(d.student?["name"].s ?? d.other) }
    /// A word for him, written from what was marked; it follows the rating until he writes his own.
    private var draft: String {
        let l: [String] = Say.notes(name: name, f: d.me.f, kind: k.key, span: span, rating: rating, j: n[0], k: n[1], t: n[2], marks: said)
        return l.isEmpty ? "" : l[turn % l.count]
    }
    var body: some View {
        SheetBox("\(k.how) \(name)؟", span.map(spanText) ?? "") {
            criteria; counters
            Txt(hint > 0 && own == 0 ? "التقدير، مقترحٌ من تقييمك" : "التقدير", .small); Tiles(RATES, 4, on: { $0 == rating }) { own = own == $0 ? 0 : $0 }
            if let review { Check("سمّع مراجعته أيضًا", spanText(review), on: heard) { heard = $0 } }
            words; if begin { start }; coming
            Btn("احفظ واختم اللقاء", .go, icon: "check") { end(true) }
            Btn(k.recite ? "احفظ وتابعا القراءة" : "احفظ وتابعا الدرس", .soft) { end(false) }
        }.onChange(of: draft, initial: true) { _, t in if !byHand { note = t } }.sheet(isPresented: $knowing) { KnownSheet(halaqa: d.id) }
    }
    private var criteria: some View { ForEach(k.criteria, id: \.self) { c in Txt(c, .small); Seg([3, 2, 1].map { ($0, LEVEL[$0]!) }, levels[c] ?? 0) { levels[c] = levels[c] == $0 ? nil : $0 } } }
    @ViewBuilder private var counters: some View { if k.counts { HStack(spacing: 8) { ForEach(0..<3, id: \.self) { i in counter(i) } } } }
    private func counter(_ i: Int) -> some View {
        VStack(spacing: 5) {
            Txt(["خطأ جليّ", "خطأ خفيّ", "تردّد"][i], .tiny); Txt(ar(n[i]), .headline)
            HStack(spacing: 5) { Round("minus", "أنقص", size: 38) { n[i] = max(0, n[i] - 1); touched = true }; Round("plus", "زد", size: 38) { n[i] = min(99, n[i] + 1); touched = true } }
        }.padding(8).frame(maxWidth: .infinity).background(Tint, in: RoundedRectangle(cornerRadius: 18))
    }
    private var ready: [String] { switch k.key { case "tafsir": return ["فهمٌ حسن", "راجع فوائد الدرس", "اقرأ الآيات قبل الدرس القادم"]; case "ijazah": return ["عرضٌ متقن", "أعد هذا الموضع في اللقاء القادم"]; default: return ["حفظٌ متين، ثبّته", "أعد ربط الآيات ببعضها", "كرّره في صلاتك", "انتبه لمقادير المدود"] } }
    private var trimmed: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var typed: Binding<String> { Binding<String>(get: { note }, set: { t in if t != note { note = t; byHand = true } }) }
    @ViewBuilder private var words: some View {
        HStack(spacing: 12) {
            Txt(d.me.f ? "كلمةٌ لها، كُتبت ممّا علّمتِه" : "كلمةٌ له، كُتبت ممّا علّمتَه", .small).frame(maxWidth: .infinity, alignment: .leading)
            LinkBtn("غيرها", "refresh") { byHand = false; turn += 1; note = draft }; LinkBtn("امحها", "", Purple) { byHand = true; note = "" }
        }
        Field(d.me.f ? "كلمةٌ لها" : "كلمةٌ له", typed, max: 500, lines: 2)
        Wrap {
            if (4...120).contains(trimmed.count) && !mine.contains(trimmed) && mine.count < 12 { Chip("احفظها لتعيدها", icon: "save") { mine.insert(trimmed, at: 0); let l = mine; Task { _ = try? await Api.post("/supervisor/phrases", ["list": l]) } } }
            ForEach(mine + ready.filter { !mine.contains($0) }, id: \.self) { t in Chip(t) { note = trimmed.isEmpty ? t : "\(trimmed) \(t)"; byHand = true } }
        }
    }
    @ViewBuilder private var start: some View {
        Txt(d.me.f ? "من أين تبدأ؟" : "من أين يبدأ؟", .small)
        Tiles([(Span(1, 1, 1, 7), "من الفاتحة"), (Span(114, 1, 114, 6), "من الناس صاعدًا"), (Span(67, 1, 67, 5), "من الملك"), (Span(2, 1, 2, 5), "من أوّل البقرة")], 2, on: { $0 == picked }) { picked = $0; changing = false }
        Txt("وهدفه (إن شئت)", .small)
        Tiles([(Span(78, 1, 114, 6), "جزء عمّ"), (Span(67, 1, 114, 6), "تبارك وعمّ"), (Span(2, 1, 2, 286), "البقرة"), (Span(1, 1, 114, 6), "القرآن كلّه")], 2, on: { $0 == goal }) { goal = goal == $0 ? nil : $0 }
        Btn("يحفظ من قبل؟ سجّل محفوظه", .line, icon: "plus", small: true) { knowing = true }
    }
    @ViewBuilder private var coming: some View {
        if let next {
            Check(!k.recite ? "الدرس القادم" : rating == 1 && picked == nil ? "يعيد وِرده" : "وِرده القادم", spanText(next) + (k.review && due != nil ? "\nومراجعته: \(spanText(due!))" : ""), on: give) { give = $0 }
            if give { LinkBtn(changing ? "تمّ" : "غيّره", "edit") { picked = next; changing.toggle() }; if changing { SpanPick(next) { picked = $0 } } }
        }
    }
    private func end(_ close: Bool) {
        if begin, let goal { let id = d.id; Task { _ = try? await Api.post("/supervisor/halaqat/\(id)/goal", ["span": goal]) } }
        var detail: [String: Any?] = [:]
        if !levels.isEmpty { detail["c"] = levels }
        if k.counts && touched { detail["j"] = n[0]; detail["k"] = n[1]; detail["t"] = n[2] }
        let to = give ? next : nil
        var m: [String: Any?] = ["t": "end", "note": note, "close": close]
        if rating > 0 { m["rating"] = rating }; if !detail.isEmpty { m["detail"] = detail }; if let to { m["next"] = to }
        if to != nil && k.review, let due { m["review"] = due }; if heard, let review { m["heard"] = review }
        d.live.send(m); d.sheet = nil
        if !close { let live = d.live; Task { try? await Task.sleep(for: .seconds(1.5)); live.send(["t": "cards"]) } }
    }
}
