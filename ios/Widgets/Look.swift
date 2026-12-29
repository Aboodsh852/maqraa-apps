import SwiftUI
import WidgetKit

// ───── The logo's two colours and the lights around them ─────
func tone(_ v: UInt32, _ a: Double = 1) -> Color {
    let r = Double((v >> 16) & 255) / 255
    let g = Double((v >> 8) & 255) / 255
    let b = Double(v & 255) / 255
    return Color(.sRGB, red: r, green: g, blue: b, opacity: a)
}
enum Ink {
    static let purple: Color = tone(0x4A3E97)
    static let green: Color = tone(0x5FAA43)
    /// For drawings on the violet night, never for words.
    static let leaf: Color = tone(0x93D477)
    static let button = LinearGradient(colors: [tone(0x78C45C), tone(0x5FAA43)], startPoint: .top, endPoint: .bottom)
}

enum Face: String {
    case plain = "IBMPlexSansArabic-Regular"
    case semi = "IBMPlexSansArabic-SemiBold"
    case bold = "IBMPlexSansArabic-Bold"
}
func plex(_ size: CGFloat, _ face: Face = .semi) -> Font { Font.custom(face.rawValue, size: size, relativeTo: .body) }

extension View {
    /// Written from the right, with Arabic digits, whatever language the phone speaks.
    func arabic() -> some View {
        environment(\.layoutDirection, .rightToLeft).environment(\.locale, ARABIC).dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

/// Every size follows the widget's own height, so that one drawing suits every phone.
struct Fit<C: View>: View {
    let base: CGFloat
    let content: (CGFloat) -> C
    init(_ base: CGFloat, @ViewBuilder content: @escaping (CGFloat) -> C) { self.base = base; self.content = content }
    var body: some View {
        GeometryReader { g in
            content(min(1.3, max(0.6, g.size.height / base))).frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
        }
    }
}

// ───── Drawings: «M L C Z» and numbers, as scripts/gen.py and scripts/art.py write them ─────
func curves(_ s: String) -> Path {
    var p = Path()
    var n: [CGFloat] = []
    var word = ""
    var op: Character = " "
    func number() {
        if let v = Double(word) { n.append(CGFloat(v)) }
        word = ""
    }
    func run() {
        number()
        if op == "M", n.count >= 2 { p.move(to: CGPoint(x: n[0], y: n[1])) }
        if op == "L", n.count >= 2 { p.addLine(to: CGPoint(x: n[0], y: n[1])) }
        if op == "C", n.count >= 6 { p.addCurve(to: CGPoint(x: n[4], y: n[5]), control1: CGPoint(x: n[0], y: n[1]), control2: CGPoint(x: n[2], y: n[3])) }
        if op == "Z" { p.closeSubpath() }
        n = []
    }
    for c in s {
        if c == "M" || c == "L" || c == "C" || c == "Z" { run(); op = c } else if c == " " { number() } else { word.append(c) }
    }
    run()
    return p
}

/// The site's own signs, the few that are needed here.
enum Mark: String {
    case voice = "M4 10.5 L4 13.5 M8 7.5 L8 16.5 M12 4.5 L12 19.5 M16 7.5 L16 16.5 M20 10.5 L20 13.5"
    case check = "M5 12.8 L9.6 17.4 L19.4 7.2"
    case enter = "M10 4.5 L17 4.5 C18.105 4.5 19 5.395 19 6.5 L19 17.5 C19 18.605 18.105 19.5 17 19.5 L10 19.5 M14 12 L4.5 12 M8 8.5 L4.5 12 L8 15.5"
    case mushaf = "M12 6.6 C10 5 7 4.6 4 5 L4 18 C7 17.6 10 18 12 19.6 C14 18 17 17.6 20 18 L20 5 C17 4.6 14 5 12 6.6 Z M12 6.6 L12 19.6"
    case flame = "M12 3.2 C12.6 6.4 17.5 8.6 17.5 14 C17.5 17.4 15 20.4 12 20.4 C9 20.4 6.5 17.9 6.5 14.6 C6.5 12.4 7.6 10.9 8.7 9.8 C9 11.2 9.8 12 10.7 12.2 C10.1 9 10.6 5.6 12 3.2 Z"
}
struct Sign: View {
    let mark: Mark, size: CGFloat, ink: Color, weight: CGFloat
    init(_ mark: Mark, _ size: CGFloat, _ ink: Color = .white, _ weight: CGFloat = 2) { self.mark = mark; self.size = size; self.ink = ink; self.weight = weight }
    var body: some View {
        let k: CGFloat = size / 24
        curves(mark.rawValue).applying(CGAffineTransform(scaleX: k, y: k))
            .stroke(ink, style: StrokeStyle(lineWidth: weight * k, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .environment(\.layoutDirection, .leftToRight).accessibilityHidden(true)
    }
}

/// A ring that fills from the top towards the left, as the hand writes here.
struct Dial: View {
    let v: Double, weight: CGFloat, on: Color, off: Color
    var body: some View {
        let share: Double = min(1, max(0, v))
        ZStack {
            Circle().stroke(off, lineWidth: weight)
            if share > 0 {
                Circle().trim(from: 0, to: share).stroke(on, style: StrokeStyle(lineWidth: weight, lineCap: .round))
                    .rotationEffect(.degrees(-90)).scaleEffect(x: -1, y: 1)
            }
        }
        .padding(weight / 2).environment(\.layoutDirection, .leftToRight)
    }
}

/// The violet night: light from above, a green glow at its foot, and rings of sound.
struct Night: View {
    var step: CGFloat = 30
    var body: some View {
        let step = self.step
        Canvas { g, z in Scenery.night(&g, z, step) }.environment(\.layoutDirection, .leftToRight)
    }
}
/// White paper with a breath of the two colours.
struct Paper: View {
    var body: some View {
        LinearGradient(colors: [.white, tone(0xF4F0FE), tone(0xE8F5E1)], startPoint: UnitPoint(x: 1, y: 0), endPoint: UnitPoint(x: 0, y: 1))
            .environment(\.layoutDirection, .leftToRight)
    }
}

/// One of the landing's seated figures on its rug: the sheikhs on the green one, the students on the purple.
struct Seated: View {
    let name: String
    init(_ name: String) { self.name = name }
    var body: some View {
        let list: [Curve] = Scenery.figure(name)
        let green: Bool = name == "sheikh" || name == "teacher"
        Canvas { g, z in
            let k: CGFloat = min(z.width, z.height) / 284
            g.scaleBy(x: k, y: k)
            g.translateBy(x: 142, y: 226)
            Scenery.rug(&g, green)
            for q in list { Scenery.draw(q, g) }
        }
        .aspectRatio(1, contentMode: .fit).environment(\.layoutDirection, .leftToRight).accessibilityHidden(true)
    }
}

struct Curve {
    let d: Path
    let fill: Color?
    let ink: Color?
    let weight: CGFloat
    let alpha: Double
    let clip: Path?
}
enum Scenery {
    static func night(_ g: inout GraphicsContext, _ z: CGSize, _ step: CGFloat) {
        let all = Path(CGRect(origin: .zero, size: z))
        let foot = CGPoint(x: 0, y: z.height), top = CGPoint(x: z.width * 0.94, y: 0)
        let base = Gradient(colors: [tone(0x5B4DB1), tone(0x4A3E97), tone(0x3C317F)])
        let moon = Gradient(colors: [tone(0x7C6FD2), tone(0x7C6FD2, 0)])
        let leaf = Gradient(colors: [tone(0x5FAA43, 0.45), tone(0x5FAA43, 0)])
        g.fill(all, with: .linearGradient(base, startPoint: CGPoint(x: z.width, y: 0), endPoint: foot))
        g.fill(all, with: .radialGradient(moon, center: top, startRadius: 0, endRadius: z.width * 0.7))
        g.fill(all, with: .radialGradient(leaf, center: foot, startRadius: 0, endRadius: z.width * 0.6))
        for i in 1...8 {
            let r: CGFloat = CGFloat(i) * step
            let ring = Path(ellipseIn: CGRect(x: z.width * 0.04 - r, y: z.height * 1.02 - r, width: r * 2, height: r * 2))
            g.stroke(ring, with: .color(.white.opacity(0.13 - Double(i) * 0.014)), lineWidth: 1.1)
        }
    }

    // ───── The landing's figures (Resources/art.json) ─────
    private static let figures: [String: [Curve]] = read()
    static func figure(_ name: String) -> [Curve] { figures[name] ?? [] }
    private static func read() -> [String: [Curve]] {
        guard let u = Bundle.main.url(forResource: "art", withExtension: "json"), let d = try? Data(contentsOf: u) else { return [:] }
        guard let all = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return [:] }
        var out: [String: [Curve]] = [:]
        for name in ["sheikh", "teacher", "man", "woman"] {
            let one = all[name] as? [String: Any]
            let list = one?["l"] as? [[String: Any]]
            out[name] = (list ?? []).map { curve($0) }
        }
        return out
    }
    private static func curve(_ q: [String: Any]) -> Curve {
        let weight: Double = (q["w"] as? NSNumber)?.doubleValue ?? 1
        let alpha: Double = (q["o"] as? NSNumber)?.doubleValue ?? 1
        let clip: Path? = (q["c"] as? String).map { curves($0) }
        return Curve(d: curves(q["d"] as? String ?? ""), fill: colour(q["f"]), ink: colour(q["s"]), weight: CGFloat(weight), alpha: alpha, clip: clip)
    }
    private static func colour(_ x: Any?) -> Color? {
        guard let s = x as? String, let v = UInt32(s.dropFirst(), radix: 16) else { return nil }
        return tone(v)
    }
    static func draw(_ q: Curve, _ page: GraphicsContext) {
        var g = page
        if let c = q.clip { g.clip(to: c) }
        g.opacity = q.alpha
        if let c = q.fill { g.fill(q.d, with: .color(c)) }
        if let c = q.ink { g.stroke(q.d, with: .color(c), style: StrokeStyle(lineWidth: q.weight, lineCap: .round, lineJoin: .round)) }
    }
    static func rug(_ g: inout GraphicsContext, _ green: Bool) {
        let rx: CGFloat = green ? 130 : 137, ry: CGFloat = green ? 42.5 : 44.5, y: CGFloat = -2
        let light: Color = tone(green ? 0x86C66D : 0x7466CF), dark: Color = tone(green ? 0x5FAA43 : 0x5546A8)
        let side: Color = tone(green ? 0x4B8F33 : 0x372C7A), thread: Color = tone(green ? 0xD9EFCF : 0xC9BDF2), under: Color = tone(green ? 0x2F6A1C : 0x241A5C, 0.3)
        let face = CGRect(x: -rx, y: y - ry, width: rx * 2, height: ry * 2)
        g.fill(Path(ellipseIn: face.offsetBy(dx: 0, dy: 20)), with: .color(tone(0x1D1550, 0.32)))
        g.fill(Path(ellipseIn: face.offsetBy(dx: 0, dy: 12)), with: .color(side))
        g.fill(Path(CGRect(x: -rx, y: y, width: rx * 2, height: 12)), with: .color(side))
        g.fill(Path(ellipseIn: face), with: .linearGradient(Gradient(colors: [light, dark]), startPoint: CGPoint(x: -rx, y: y - ry), endPoint: CGPoint(x: rx, y: y + ry)))
        g.stroke(Path(ellipseIn: face.insetBy(dx: 9.5, dy: 5)), with: .color(thread), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [0.6, 5.6]))
        g.fill(Path(ellipseIn: CGRect(x: -rx * 0.7, y: y + 5 - ry * 0.4, width: rx * 1.4, height: ry * 0.8)), with: .color(under))
    }
}
