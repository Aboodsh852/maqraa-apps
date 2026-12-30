import SwiftUI

private func hex(_ v: UInt32) -> Color { Color(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255) }

// ───── The landing's own drawings (scripts/art.py), drawn here as curves: sharp at any size, and able to move ─────
private struct Curve { let path: Path; let fill: Color?; let ink: Color?; let pen: StrokeStyle; let part: Character; let clip: Path? }
private struct Drawing { let box: CGRect; let l: [Curve] }
@MainActor private enum Arts {
    private static var raw: J?
    private static var made: [String: Drawing] = [:]
    static func of(_ name: String) -> Drawing? {
        if let d = made[name] { return d }
        if raw == nil, let u = Bundle.main.url(forResource: "art", withExtension: "json"), let d = try? Data(contentsOf: u) { raw = J(try? JSONSerialization.jsonObject(with: d)) }
        guard let j = raw?[name] else { return nil }
        let b: [CGFloat] = j["b"].list.map { CGFloat($0.f) }
        if b.count < 4 || b[2] <= 0 || b[3] <= 0 { return nil }
        let l: [Curve] = j["l"].list.map { curve($0) }
        let d = Drawing(box: CGRect(x: b[0], y: b[1], width: b[2], height: b[3]), l: l)
        made[name] = d; return d
    }
    private static func curve(_ q: J) -> Curve {
        let a: Double = q["o"].no ? 1 : q["o"].f
        let dash: [CGFloat] = q["h"].list.map { CGFloat($0.f) }
        let pen = StrokeStyle(lineWidth: CGFloat(q["w"].f), lineCap: .round, lineJoin: .round, dash: dash)
        let clip: Path? = q["c"].no ? nil : path(q["c"].s)
        return Curve(path: path(q["d"].s), fill: colour(q["f"].s, a), ink: colour(q["s"].s, a), pen: pen, part: q["g"].s.first ?? " ", clip: clip)
    }
    private static func colour(_ s: String, _ a: Double) -> Color? {
        guard s.count == 7, let v = UInt32(s.dropFirst(), radix: 16) else { return nil }
        return hex(v).opacity(a)
    }
    /// M, L, C and Z, with one space between everything.
    private static func path(_ s: String) -> Path {
        var p = Path(), n: [CGFloat] = [], op: Character = " "
        func run() {
            switch op {
            case "M": if n.count >= 2 { p.move(to: CGPoint(x: n[0], y: n[1])) }
            case "L": if n.count >= 2 { p.addLine(to: CGPoint(x: n[0], y: n[1])) }
            case "C": if n.count >= 6 { p.addCurve(to: CGPoint(x: n[4], y: n[5]), control1: CGPoint(x: n[0], y: n[1]), control2: CGPoint(x: n[2], y: n[3])) }
            case "Z": p.closeSubpath()
            default: break
            }
            n = []
        }
        for t in s.split(separator: " ") { if let v = Double(String(t)) { n.append(CGFloat(v)) } else if let c = t.first { run(); op = c } }
        run(); return p
    }
}
/// In the drawing's own units. `hand` and `nod`: degrees the raised hand and the head turn by; `dip`: how far the head bows.
private func curves(_ d: Drawing, _ c: GraphicsContext, hand: Double, nod: Double, dip: Double) {
    var raised = c, bowed = c
    if hand != 0 { swing(&raised, hand, 44, -122) }
    if nod != 0 || dip != 0 { bowed.translateBy(x: 0, y: CGFloat(dip)); swing(&bowed, nod, 0, -134) }
    for q in d.l {
        var g: GraphicsContext = c
        if q.part == "h" { g = raised } else if q.part == "n" { g = bowed }
        if let p = q.clip { g.clip(to: p) }
        if let f = q.fill { g.fill(q.path, with: .color(f)) }
        if let s = q.ink { g.stroke(q.path, with: .color(s), style: q.pen) }
    }
}
private func swing(_ c: inout GraphicsContext, _ degrees: Double, _ x: CGFloat, _ y: CGFloat) {
    c.translateBy(x: x, y: y); c.rotate(by: Angle(degrees: degrees)); c.translateBy(x: -x, y: -y)
}
private func whole(_ d: Drawing, _ c: GraphicsContext, _ s: CGSize) {
    var g = c
    let k: CGFloat = s.width / d.box.width
    g.scaleBy(x: k, y: k); g.translateBy(x: -d.box.minX, y: -d.box.minY)
    curves(d, g, hand: 0, nod: 0, dip: 0)
}
/// One of the landing's drawings. It keeps its proportions inside the frame it is given. `bare`: without the round ground it stands on.
struct Art: View {
    let name: String, bare: Bool
    init(_ name: String, bare: Bool = false) { self.name = name; self.bare = bare }
    var body: some View { if let d = Arts.of(name) { Drawn(d: bare ? Drawing(box: d.box, l: Array(d.l.dropFirst())) : d) } }
}
private struct Drawn: View {
    let d: Drawing
    var body: some View {
        Canvas { c, s in whole(d, c, s) }
            .environment(\.layoutDirection, .leftToRight).aspectRatio(d.box.width / d.box.height, contentMode: .fit)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

// ───── Two who meet, and the voice between them ─────
/// What the arc of voice between them says.
enum Voice {
    /// The landing's story: he reads, the sheikh hears, corrects, he reads again.
    case story
    /// Quiet pulses between two who have not met yet.
    case rest
    /// The meeting is open: the sheikh's voice alone, going to the student again and again.
    case call
    /// Their real voices, each 0...1, as they are now.
    case real(reader: () -> Double, host: () -> Double)
}
/// Whose rug stands empty, because no one has been chosen for it yet.
enum Rug { case both, noSheikh, noStudent }
/// A voice's swells: pairs of seconds and strength, one after another.
private let HEAD: [Double] = [0.2, 0.5, 0.34, 0.85, 0.18, 0.55, 0.3, 0.7, 0.36, 0.9, 0.62, 1, 0.2, 0.5, 0.34, 0.8, 0.6, 0.95]
private let CUT: [Double] = HEAD + [0.16, 0.55]
private let FULL: [Double] = HEAD + [1.15, 1]
private let ANSWER: [Double] = [0.34, 0.8, 0.7, 0.9, 0.24, 0, 0.4, 0.75, 1.1, 1]
private let STORY: [(String, Double)] = [("read", 4.3), ("hear", 1.3), ("fix", 4), ("again", 5.2), ("done", 3.4)]
private let LENGTH: Double = 18.2
private func swell(_ b: [Double], _ t: Double) -> Double {
    if t < 0 { return 0 }
    var s: Double = 0, i = 0
    while i + 1 < b.count {
        if t < s + b[i] {
            let a: Double = sin(Double.pi * (t - s) / b[i])
            return b[i + 1] * pow(max(0, a), 0.55)
        }
        s += b[i]; i += 2
    }
    return 0
}
/// The part of the story a moment falls in, and how far into it.
private func phaseAt(_ t: Double) -> (String, Double) {
    var x: Double = t.truncatingRemainder(dividingBy: LENGTH)
    for p in STORY { if x < p.1 { return (p.0, x) }; x -= p.1 }
    return ("done", 0)
}
/// The last second of each voice, sampled as it comes, so that it can be seen travelling.
private final class Trail {
    private var a = [Double](repeating: 0, count: 40)
    private var b = [Double](repeating: 0, count: 40)
    private var at = 0
    private var last: Double = -1
    func put(_ reader: Double, _ host: Double, _ t: Double) {
        if t >= last && t - last < 0.02 { return }
        last = t; at = (at + 1) % 40
        a[at] = min(1, max(0, reader)); b[at] = min(1, max(0, host))
    }
    private func place(_ s: Double) -> Int { (at - min(38, max(0, Int(s * 30))) + 40) % 40 }
    func reader(_ ago: Double) -> Double { a[place(ago)] }
    func host(_ ago: Double) -> Double { b[place(ago)] }
}
private struct Tone {
    let r: Double, g: Double, b: Double
    init(_ v: UInt32) { r = Double(v >> 16 & 255) / 255; g = Double(v >> 8 & 255) / 255; b = Double(v & 255) / 255 }
    /// On the way to another colour: 0 this one, 1 that one.
    func to(_ o: Tone, _ f: Double) -> Color {
        let x: Double = r + (o.r - r) * f, y: Double = g + (o.g - g) * f, z: Double = b + (o.b - b) * f
        return Color(.sRGB, red: x, green: y, blue: z)
    }
}
private enum Talk { case story, rest, call, real }
/// All that one picture of them needs.
private struct Beat {
    let t: Double, talk: Talk, phase: String, x: Double, open: Double
    let night: Bool, calm: Bool, host: Bool, guest: Bool, sky: Bool
    let sheikh: Drawing?, student: Drawing?, trail: Trail
}

/// A canvas cuts what leaves it, and the strongest voice rises a little above the picture: this much is kept free there.
private let ABOVE: CGFloat = 18
private func paint(_ c: GraphicsContext, _ s: CGSize, _ m: Beat) {
    var g = c
    let k: CGFloat = s.width / 1100
    g.translateBy(x: 0, y: ABOVE); g.scaleBy(x: k, y: k); g.translateBy(x: 0, y: -44)
    if !m.sky { glow(g, m.night) } // the sky has a light of its own
    let shade: Color = m.sky ? hex(0x2E226E).opacity(0.13) : hex(0x4A3E97).opacity(0.1)
    rug(g, CGPoint(x: 270, y: 664), CGSize(width: 232, height: 76), [0x86C66D, 0x5FAA43, 0x4B8F33, 0xD9EFCF, 0x2F6A1C], shade)
    rug(g, CGPoint(x: 838, y: 676), CGSize(width: 222, height: 72), [0x7466CF, 0x4A3E97, 0x372C7A, 0xC9BDF2, 0x241A5C], shade)
    seated(g, m)
    arch(g, s.width, m)
}
private func glow(_ g: GraphicsContext, _ night: Bool) {
    let near: Double = night ? 0.10 : 1, far: Double = night ? 0.06 : 0.7
    let light = Gradient(colors: [Color.white.opacity(near), Color.white.opacity(far), Color.white.opacity(0)])
    g.fill(Path(ellipseIn: CGRect(x: 150, y: 40, width: 800, height: 800)), with: .radialGradient(light, center: CGPoint(x: 550, y: 440), startRadius: 0, endRadius: 400))
}
/// `c` its middle, `r` its two radii; the colours of its top, its foot, its side, its stitches and the shade on it; `below`: its shadow.
private func rug(_ g: GraphicsContext, _ c: CGPoint, _ r: CGSize, _ l: [UInt32], _ below: Color) {
    let x: CGFloat = c.x, y: CGFloat = c.y, w: CGFloat = r.width, h: CGFloat = r.height
    let under = CGRect(x: x - w * 0.96, y: y + 52 - h, width: w * 1.92, height: h * 2)
    let top = CGRect(x: x - w, y: y - h, width: w * 2, height: h * 2)
    let shade = CGRect(x: x - w * 0.7, y: y + 8 - h * 0.4, width: w * 1.4, height: h * 0.8)
    g.fill(Path(ellipseIn: under), with: .color(below))
    g.fill(side(x, y, w, h), with: .color(hex(l[2])))
    let light = Gradient(colors: [hex(l[0]), hex(l[1])])
    g.fill(Path(ellipseIn: top), with: .linearGradient(light, startPoint: CGPoint(x: top.minX, y: top.minY), endPoint: CGPoint(x: top.maxX, y: top.maxY)))
    let stitch = StrokeStyle(lineWidth: 2.6, lineCap: .round, dash: [1, 10])
    g.stroke(Path(ellipseIn: top.insetBy(dx: 17, dy: 9)), with: .color(hex(l[3])), style: stitch)
    g.fill(Path(ellipseIn: shade), with: .color(hex(l[4]).opacity(0.3)))
}
/// The rug's thickness: down from its edge, along the lower half of an oval, and up again.
private func side(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
    var p = Path()
    let y2: CGFloat = y + 22, a: CGFloat = w * 0.5523, b: CGFloat = h * 0.5523
    p.move(to: CGPoint(x: x - w, y: y)); p.addLine(to: CGPoint(x: x - w, y: y2))
    p.addCurve(to: CGPoint(x: x, y: y2 + h), control1: CGPoint(x: x - w, y: y2 + b), control2: CGPoint(x: x - a, y: y2 + h))
    p.addCurve(to: CGPoint(x: x + w, y: y2), control1: CGPoint(x: x + a, y: y2 + h), control2: CGPoint(x: x + w, y: y2 + b))
    p.addLine(to: CGPoint(x: x + w, y: y)); p.closeSubpath()
    return p
}
/// The two on their rugs: the reader sways, the listener bows his head, and who speaks to the other lifts his hand.
private func seated(_ g: GraphicsContext, _ m: Beat) {
    let real: Bool = m.talk == .real
    let reads: Bool = m.phase == "read" || m.phase == "again" || (real && m.trail.reader(0) > 0.06)
    let says: Bool = m.phase == "fix" || m.phase == "done" || m.talk == .call || (real && m.trail.host(0) > 0.06)
    let sway: Double = m.calm ? 0 : sin(m.t * 1.65) * 1.7
    let hand: Double = says ? sin(m.t * 5) * 2.5 : 17
    var nod: Double = sway * 0.4
    if reads { nod = sway } else if m.phase == "fix" { nod = -4 }
    if let d = m.sheikh { figure(d, g, CGPoint(x: 270, y: 668), 1.78, here: m.host, night: m.night, hand: hand, nod: reads ? 3 : 0, dip: bow(m)) }
    if let d = m.student { figure(d, g, CGPoint(x: 838, y: 680), 1.62, here: m.guest, night: m.night, hand: 0, nod: nod, dip: 0) }
}
/// Twice while he hears the end of it, and now and then while he waits.
private func bow(_ m: Beat) -> Double {
    if m.phase == "hear" {
        let a: Double = sin(m.x / 1.3 * 2 * Double.pi)
        return max(0, a) * 5
    }
    if m.talk != .rest || m.calm { return 0 }
    let a: Double = sin(m.t * 0.8)
    return pow(max(0, a), 6) * 3
}
/// Who is not here yet is the same figure, faint and still.
private func figure(_ d: Drawing, _ c: GraphicsContext, _ at: CGPoint, _ k: CGFloat, here: Bool, night: Bool, hand: Double, nod: Double, dip: Double) {
    var g = c
    g.translateBy(x: at.x, y: at.y); g.scaleBy(x: k, y: k)
    if here { curves(d, g, hand: hand, nod: nod, dip: dip); return }
    g.opacity = night ? 0.36 : 0.32
    g.drawLayer { l in l.opacity = 1; curves(d, l, hand: hand, nod: 0, dip: 0) }
}
/// The voice as one arc of standing lines: it leaves the student in purple and comes back green.
private func arch(_ g: GraphicsContext, _ width: CGFloat, _ m: Beat) {
    let n: Int = width < 460 ? 53 : 75
    let from: Double = 28 * Double.pi / 180, span: Double = Double.pi - 2 * from
    let quiet: Tone, asks: Tone, answers: Tone
    if m.sky { quiet = Tone(0xFFFFFF); asks = Tone(0xFFFFFF); answers = Tone(m.night ? 0x97D77B : 0x86CE68) }
    else { quiet = Tone(m.night ? 0x4A3F85 : 0xD3C9F4); asks = Tone(m.night ? 0xB9AEF6 : 0x4A3E97); answers = Tone(m.night ? 0x86CE68 : 0x5FAA43) }
    let faint: Double = m.sky ? (m.night ? 0.26 : 0.55) : 1, least: Double = m.sky ? 0.06 : 0.015
    let pen = StrokeStyle(lineWidth: 7.4, lineCap: .round)
    for i in 0..<n {
        let u: Double = (Double(i) + 0.5) / Double(n)
        if abs(u - 0.5) * 2 > m.open { continue }
        let v: (h: Double, back: Bool) = strength(i, u, m)
        let edge: Double = pow(sin(Double.pi * u), 0.55), h: Double = v.h * edge
        let a: Double = -(from + u * span), long: Double = 3.4 + 44 * h
        let x: Double = cos(a), y: Double = sin(a), low: Double = 384 - long, high: Double = 384 + long
        var p = Path()
        p.move(to: CGPoint(x: 550 + x * low, y: 462 + y * low)); p.addLine(to: CGPoint(x: 550 + x * high, y: 462 + y * high))
        let lit: Double = h < least ? 0 : min(1, h * 2.4)
        let ink: Color = quiet.to(v.back ? answers : asks, lit).opacity(max(faint, lit))
        g.stroke(p, with: .color(ink), style: pen)
    }
}
/// How strong the voice is at one line of the arc, `u` of the way from the student to the sheikh; `back`: it is the sheikh's.
private func strength(_ i: Int, _ u: Double, _ m: Beat) -> (h: Double, back: Bool) {
    switch m.talk {
    case .story: return told(i, u, m.phase, m.x)
    case .rest: return waiting(u, m.t)
    case .call: return calling(u, m.t)
    case .real: return heard(u, m)
    }
}
private func told(_ i: Int, _ u: Double, _ phase: String, _ x: Double) -> (h: Double, back: Bool) {
    let back: Double = 1 - u
    switch phase {
    case "read":
        let seed: Double = Double(i) * 78.233 + floor(x * 9) * 12.9, r: Double = chance(seed, 43758.547)
        let w: Double = swell(CUT, x - 0.1 - u * 0.75)
        return (w * (0.16 + 0.84 * r), false)
    case "again":
        let c: Double = cos(u * 34 - x * 6), w: Double = swell(FULL, x - 0.1 - u * 0.75)
        return (w * (0.68 + 0.32 * c), false)
    case "fix":
        let c: Double = cos(back * 28 - x * 5), w: Double = swell(ANSWER, x - 0.2 - back * 0.75)
        return (w * (0.72 + 0.28 * c), true)
    case "done":
        return (max(ripple(u, x), ripple(u, x - 0.7)), true)
    default:
        return (0, false)
    }
}
/// A wave that spreads from the middle to both ends.
private func ripple(_ u: Double, _ x: Double) -> Double {
    let off: Double = abs(u - 0.5) * 2.1, d: Double = x * 1.1 - off
    return bell(d, 16) * 0.85
}
private func bell(_ d: Double, _ k: Double) -> Double { let e: Double = -d * d * k; return exp(e) }
private func waiting(_ u: Double, _ t: Double) -> (h: Double, back: Bool) {
    let go: Double = (t * 0.34).truncatingRemainder(dividingBy: 2), back: Bool = go >= 1
    let part: Double = back ? go - 1 : go, place: Double = back ? 1 - u : u
    let d: Double = part * 1.5 - 0.25 - place
    let breath: Double = sin(u * 21 + t * 1.4)
    return (max(bell(d, 46) * 0.62, 0.035 + 0.03 * breath), back)
}
private func calling(_ u: Double, _ t: Double) -> (h: Double, back: Bool) {
    let back: Double = 1 - u, go: Double = (t * 0.42).truncatingRemainder(dividingBy: 1)
    let d: Double = go * 1.6 - 0.3 - back, c: Double = cos(back * 28 - t * 6)
    return (max(bell(d, 30) * (0.72 + 0.28 * c), 0.035), true)
}
private func heard(_ u: Double, _ m: Beat) -> (h: Double, back: Bool) {
    let back: Double = 1 - u
    let c: Double = cos(u * 34 - m.t * 7), e: Double = cos(back * 28 - m.t * 6)
    let s: Double = m.trail.reader(u * 0.8) * (0.7 + 0.3 * c)
    let r: Double = m.trail.host(back * 0.8) * (0.7 + 0.3 * e)
    if r > s { return (r, true) }
    return (s, false)
}
private func chance(_ a: Double, _ b: Double) -> Double { let v: Double = sin(a) * b; return v - floor(v) }

private struct AwayKey: PreferenceKey { static var defaultValue = false; static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() } }
/// The two and the arc between them, thirty pictures a second while they are on the screen.
private struct Stage<C: View>: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var trail = Trail()
    @State private var away = false
    let f: Bool, voice: Voice, host: Bool, guest: Bool, born: Date, sky: Bool, rugs: Rug, stop: Bool, middle: C
    init(f: Bool, voice: Voice, host: Bool, guest: Bool, born: Date, sky: Bool = false, rugs: Rug = .both, stop: Bool = false, @ViewBuilder middle: () -> C) {
        self.f = f; self.voice = voice; self.host = host; self.guest = guest; self.born = born; self.sky = sky; self.rugs = rugs; self.stop = stop; self.middle = middle()
    }
    private var talk: Talk { switch voice { case .story: return .story; case .rest: return .rest; case .call: return .call; case .real: return .real } }
    /// With less motion asked for, the story is one still picture; real voices are always seen.
    private var still: Bool { calm && talk != .real }
    private func beat(_ d: Date, _ a: Drawing?, _ b: Drawing?) -> Beat {
        let t: Double = still ? 2.2 : max(0, d.timeIntervalSince(born))
        if case .real(let reader, let other) = voice { trail.put(reader(), other(), t) }
        let p: (String, Double) = talk == .story ? phaseAt(t) : ("", t)
        let left: Double = calm ? 0 : 1 - min(1, t / 1.1)
        return Beat(t: t, talk: talk, phase: p.0, x: p.1, open: 1 - left * left, night: scheme == .dark, calm: calm, host: host, guest: guest, sky: sky, sheikh: a, student: b, trail: trail)
    }
    private var drawing: some View {
        let a: Drawing? = rugs == .noSheikh ? nil : Arts.of(f ? "teacher" : "sheikh"), b: Drawing? = rugs == .noStudent ? nil : Arts.of(f ? "woman" : "man")
        return TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: still || away || stop)) { time in
            let m: Beat = beat(time.date, a, b)
            Canvas { c, s in paint(c, s, m) }
        }
        .padding(.top, -ABOVE).environment(\.layoutDirection, .leftToRight).allowsHitTesting(false).accessibilityHidden(true)
    }
    private var words: some View {
        GeometryReader { b in
            VStack(spacing: 2) { middle }.frame(maxWidth: b.size.width * 0.44).frame(maxWidth: .infinity).padding(.top, b.size.height * 0.17)
        }
    }
    private func gone(_ r: CGRect) -> Bool { r.maxY < 30 || r.minY > UIScreen.main.bounds.height }
    var body: some View {
        drawing.aspectRatio(1100.0 / 740.0, contentMode: .fit).overlay { words }
            .background(GeometryReader { b in Color.clear.preference(key: AwayKey.self, value: gone(b.frame(in: .global))) })
            .onPreferenceChange(AwayKey.self) { v in Task { @MainActor in away = v } } // what no one sees is not drawn
    }
}
/// The student and the sheikh on their rugs, and the voice as one arc between them.
/// `f`: women. `host`, `guest`: who is really here; who is not here yet is faint. What the meeting is comes in the middle.
/// `sky`: they sit in the sky of a home screen, which lights them itself. `stop`: no one sees them now.
struct Seats<C: View>: View {
    @State private var born = Date()
    let f: Bool, voice: Voice, host: Bool, guest: Bool, sky: Bool, rugs: Rug, stop: Bool, middle: C
    init(f: Bool, _ voice: Voice, host: Bool = true, guest: Bool = true, sky: Bool = false, rugs: Rug = .both, stop: Bool = false, @ViewBuilder middle: () -> C) {
        self.f = f; self.voice = voice; self.host = host; self.guest = guest; self.sky = sky; self.rugs = rugs; self.stop = stop; self.middle = middle()
    }
    var body: some View { Stage(f: f, voice: voice, host: host, guest: guest, born: born, sky: sky, rugs: rugs, stop: stop) { middle } }
}
extension Seats where C == EmptyView {
    init(f: Bool, _ voice: Voice, host: Bool = true, guest: Bool = true, sky: Bool = false, rugs: Rug = .both, stop: Bool = false) { self.init(f: f, voice, host: host, guest: guest, sky: sky, rugs: rugs, stop: stop) { EmptyView() } }
}
/// The arc alone, lit whole: born once from its middle outward, then still. It is drawn in the scene's own place and measures.
struct WholeArc: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var born = Date()
    @State private var over = false
    let night: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: over || calm)) { time in
            let x: Double = over || calm ? 1 : min(1, max(0, time.date.timeIntervalSince(born)) / 0.9)
            Canvas { c, s in wholeArc(c, s, 1 - (1 - x) * (1 - x), night) }
        }
        .padding(.top, -ABOVE).aspectRatio(1100.0 / 740.0, contentMode: .fit).environment(\.layoutDirection, .leftToRight).allowsHitTesting(false).accessibilityHidden(true)
        .task { try? await Task.sleep(for: .seconds(1.1)); over = true }
    }
}
private func wholeArc(_ c: GraphicsContext, _ s: CGSize, _ open: Double, _ night: Bool) {
    var g = c
    let k: CGFloat = s.width / 1100, n: Int = s.width < 460 ? 53 : 75
    g.translateBy(x: 0, y: ABOVE); g.scaleBy(x: k, y: k); g.translateBy(x: 0, y: -44)
    let from: Double = 28 * Double.pi / 180, span: Double = Double.pi - 2 * from
    let white = Tone(0xFFFFFF), green = Tone(night ? 0x97D77B : 0x86CE68), pen = StrokeStyle(lineWidth: 7.4, lineCap: .round)
    for i in 0..<n {
        let u: Double = (Double(i) + 0.5) / Double(n)
        if abs(u - 0.5) * 2 > open { continue }
        let h: Double = (0.22 + 0.14 * cos(u * 40)) * pow(sin(Double.pi * u), 0.55), long: Double = 3.4 + 44 * h
        let a: Double = -(from + u * span), x: Double = cos(a), y: Double = sin(a), low: Double = 384 - long, high: Double = 384 + long
        var p = Path()
        p.move(to: CGPoint(x: 550 + x * low, y: 462 + y * low)); p.addLine(to: CGPoint(x: 550 + x * high, y: 462 + y * high))
        g.stroke(p, with: .color(white.to(green, min(1, h * 2.4))), style: pen)
    }
}

private let SAYS: [String: (String, String)] = [
    "read": ("تقرأ من مكانك", "تقرئين من بيتك"),
    "hear": ("يسمعك شيخك", "تسمعك معلّمتك"),
    "fix": ("قِف بالألف، ومُدّها حركتين", "قفي بالألف، ومُدّيها حركتين"),
    "again": ("تُعيدها بين يديه", "تُعيدينها بين يديها"),
    "done": ("أحسنت، تقبّل الله منك", "أحسنتِ، تقبّل الله منكِ"),
]
/// The landing's opening, whole: the verse between them, and what is happening said in a word.
struct Story: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var born = Date()
    let f: Bool
    init(f: Bool) { self.f = f }
    private var verse: some View {
        Text("وَرَتِّلِ ٱلْقُرْءَانَ\nتَرْتِيلًا").font(.custom("KFGQPCHAFSUthmanicScript-Regula", fixedSize: 21)).foregroundStyle(Purple).multilineTextAlignment(.center).fixedSize()
    }
    private func caption(_ d: Date) -> some View {
        let p: String = calm ? "read" : phaseAt(max(0, d.timeIntervalSince(born))).0
        let lit: Bool = p == "fix" || p == "done", w: (String, String) = SAYS[p] ?? ("", "")
        return Txt(f ? w.1 : w.0, .tiny, lit ? Color.white : Purple, lines: 1).fixedSize().padding(.horizontal, 12).padding(.vertical, 4)
            .background(lit ? Leafy : Paper, in: Capsule()).animation(.easeOut(duration: 0.25), value: p)
    }
    var body: some View {
        Stage(f: f, voice: .story, host: true, guest: true, born: born) {
            verse
            TimelineView(.animation(minimumInterval: 0.1, paused: calm)) { time in caption(time.date) }
        }
    }
}

// ───── A voice, and a joy ─────
/// A voice as a row of standing lines; `level`, 0...1, is how strong it is now.
struct Wave: View {
    let on: Bool, color: Color, n: Int, level: () -> Double
    init(on: Bool = true, color: Color = Green, n: Int = 27, level: @escaping () -> Double) { self.on = on; self.color = color; self.n = n; self.level = level }
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !on)) { time in
            let t: Double = time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            let v: Double = on ? min(1, max(0, level())) : 0
            Canvas { c, s in lines(c, s, n, t, v, on, on ? color : Tint2) }
        }
        .environment(\.layoutDirection, .leftToRight).allowsHitTesting(false).accessibilityHidden(true)
    }
}
private func lines(_ c: GraphicsContext, _ s: CGSize, _ n: Int, _ t: Double, _ v: Double, _ on: Bool, _ ink: Color) {
    if n < 1 { return }
    let w: Double = Double(s.width) / Double(n), thick: Double = w * 0.46
    let tall: Double = max(0, Double(s.height) - thick), top: Double = Double(s.height) / 2
    let pen = StrokeStyle(lineWidth: CGFloat(thick), lineCap: .round)
    for i in 0..<n {
        let u: Double = (Double(i) + 0.5) / Double(n), far: Double = 1 - abs(u - 0.5) * 2
        let a: Double = sin(Double(i) * 1.7 + t * 6.2), stir: Double = on ? 0.55 : 0.165
        let beat: Double = 0.45 + stir * abs(a), loud: Double = 0.12 + 0.88 * v
        let part: Double = 0.10 + loud * pow(far, 0.8) * beat
        let h: Double = min(1, max(0.08, part)) * tall
        let x: Double = w * (Double(i) + 0.5)
        var p = Path()
        p.move(to: CGPoint(x: x, y: top - h / 2)); p.addLine(to: CGPoint(x: x, y: top + h / 2))
        c.stroke(p, with: .color(ink), style: pen)
    }
}
/// Something finished: small dots of the two colours rise once around it, and settle.
struct Joy<C: View>: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var from: Date?
    @State private var seen = false
    let content: C
    init(@ViewBuilder content: () -> C) { self.content = content() }
    var body: some View {
        content.background { if let start = from { Dots(from: start).padding(-ROOM) } }.onAppear { rejoice() }
    }
    @MainActor private func rejoice() {
        if seen { return }
        seen = true
        if calm { return }
        from = Date()
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            from = nil
        }
    }
}
/// How far around it the dots may fly.
private let ROOM: CGFloat = 80
private struct Dots: View {
    let from: Date
    private func way(_ d: Date) -> Double {
        let p: Double = d.timeIntervalSince(from) / 1.7, left: Double = 1 - min(1, max(0, p))
        return 1 - left * left
    }
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: false)) { time in
            let t: Double = way(time.date)
            Canvas { c, s in scatter(c, s, t) }
        }
        .environment(\.layoutDirection, .leftToRight).allowsHitTesting(false).accessibilityHidden(true)
    }
}
private func scatter(_ c: GraphicsContext, _ s: CGSize, _ t: Double) {
    if t <= 0 || t >= 1 { return }
    let small: Double = Double(min(s.width, s.height) - ROOM * 2), midX: Double = Double(s.width) / 2, midY: Double = Double(s.height) / 2
    let l: [Color] = [hex(0x5FAA43), hex(0x6A5CC2), hex(0xB7DDA6), hex(0xC9BDF2)]
    let gone: Double = pow(1 - t, 0.7), out: Double = 1 - pow(1 - t, 3)
    for i in 0..<34 {
        let r: Double = chance(Double(i) * 91.7, 43758.5), q: Double = chance(Double(i) * 37.3, 15731.7)
        let turn: Double = Double(i) / 17, a: Double = turn * Double.pi + r
        let far: Double = small * (0.32 + 0.5 * r) * out, thin: Double = 1 - t * 0.55, d: Double = (3 + 4 * q) * thin
        let up: Double = sin(a) * far * 0.8, fall: Double = t * t * 34
        let x: Double = midX + cos(a) * far, y: Double = midY + up + fall
        c.fill(Path(ellipseIn: CGRect(x: x - d, y: y - d, width: d * 2, height: d * 2)), with: .color(l[i % 4].opacity(gone)))
    }
}
