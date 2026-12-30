import SwiftUI
import UIKit

// ───── The logo's two colours on pale lavender by day, and on deep violet by night ─────
private func rgb(_ v: UInt32) -> UIColor { UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1) }
private func hex(_ v: UInt32) -> Color { Color(uiColor: rgb(v)) }
private func two(_ day: UInt32, _ night: UInt32) -> Color {
    let a: UIColor = rgb(day), b: UIColor = rgb(night)
    return Color(uiColor: UIColor(dynamicProvider: { (t: UITraitCollection) -> UIColor in t.userInterfaceStyle == .dark ? b : a }))
}
/// Ink: words and drawings. What white is written on is Solid or Leafy.
let Purple = two(0x4A3E97, 0xE9E5FF), Green = two(0x5FAA43, 0x97D77B)
let Solid = two(0x4A3E97, 0x6C5FC8), Leafy = hex(0x5FAA43)
let Paper = two(0xFFFFFF, 0x221B4A), Ground = two(0xF8F6FE, 0x140F2E), Hair = two(0xECE7FB, 0x362D68)
let Wash = two(0xE6F4DF, 0x264029), Tint = two(0xF3EFFD, 0x2D2559), Tint2 = two(0xE2DAF8, 0x403675)
let PurpleFill = LinearGradient(colors: [hex(0x6A5CC2), hex(0x4A3E97)], startPoint: .top, endPoint: .bottom)
let GreenFill = LinearGradient(colors: [hex(0x78C45C), hex(0x5FAA43)], startPoint: .top, endPoint: .bottom)
/// A gradient is not mirrored in a right-to-left page: these run from the right above to the left below as they stand.
let DeepFill = LinearGradient(colors: [hex(0x5B4DB1), hex(0x4A3E97), hex(0x3C317F)], startPoint: UnitPoint(x: 1, y: 0), endPoint: UnitPoint(x: 0, y: 1))
let HeroFill = LinearGradient(colors: [two(0xFFFFFF, 0x2A2159), two(0xF4F0FE, 0x221B4A), two(0xE8F5E1, 0x213A2E)], startPoint: UnitPoint(x: 1, y: 0), endPoint: UnitPoint(x: 0, y: 1))
/// The cards' shadow: the logo's purple by day, nothing by night.
let Shadow = Color(uiColor: UIColor(dynamicProvider: { (t: UITraitCollection) -> UIColor in t.userInterfaceStyle == .dark ? UIColor.clear : rgb(0x4A3E97) }))
private let Glow = hex(0x4A3E98), Outline = two(0xB8B0E3, 0x6A5DB5), TickEdge = two(0xC3BAEA, 0x6A5DB5), Seat = two(0xFFFFFF, 0x6C5FC8), Glint = two(0xFBFAFF, 0x403675)
private let Sky = two(0xE6DEFC, 0x2B2160), Grass = two(0xE4F3DC, 0x17301F)
private let HisFill = LinearGradient(colors: [two(0xF0ECFD, 0x403675), two(0xDCD3F8, 0x2D2559)], startPoint: .topLeading, endPoint: .bottomTrailing)
private let HerFill = LinearGradient(colors: [two(0xEFF9E9, 0x403675), two(0xD3EBC5, 0x2D2559)], startPoint: .topLeading, endPoint: .bottomTrailing)

/// Day, night, or like the phone.
@Observable final class Shade {
    static let shared = Shade()
    private var kept: Int = UserDefaults.standard.integer(forKey: "shade")
    /// 0 light always, 1 like the phone, 2 dark always.
    var mode: Int { get { kept } set { kept = newValue; UserDefaults.standard.set(newValue, forKey: "shade") } }
    var scheme: ColorScheme? { switch mode { case 1: return nil; case 2: return ColorScheme.dark; default: return ColorScheme.light } }
}

private struct FootKey: EnvironmentKey { static let defaultValue: CGFloat = 28 }
private struct DeepKey: EnvironmentKey { static let defaultValue: Bool = false }
private struct RisenKey: EnvironmentKey { static let defaultValue: Bool = false }
private struct GapKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }
private struct SheetKey: EnvironmentKey { static let defaultValue: Bool = false }
extension EnvironmentValues {
    /// How much of the foot of a page the floating bar covers.
    var foot: CGFloat { get { self[FootKey.self] } set { self[FootKey.self] = newValue } }
    /// The space between the things of this page, sheet or card; nothing outside them.
    var gap: CGFloat { get { self[GapKey.self] } set { self[GapKey.self] = newValue } }
}
private extension EnvironmentValues {
    /// Inside the deep card, where the ground is dark by day too.
    var deep: Bool { get { self[DeepKey.self] } set { self[DeepKey.self] = newValue } }
    /// Inside a card that rises, so that what it holds does not rise again.
    var risen: Bool { get { self[RisenKey.self] } set { self[RisenKey.self] = newValue } }
    /// Inside a sheet, where a note keeps its ground.
    var sheeted: Bool { get { self[SheetKey.self] } set { self[SheetKey.self] = newValue } }
}

enum TS {
    case display, headlineM, headline, title, medium, small, large, body, caption, label, tiny
    private var size: CGFloat { switch self { case .display: 30; case .headlineM: 25; case .headline: 22; case .title: 19; case .medium, .large: 16; case .small: 14; case .body, .label: 15; case .caption: 13; case .tiny: 12 } }
    private var face: String { switch self { case .display, .headlineM, .headline, .title: "IBMPlexSansArabic-Bold"; case .medium, .small, .label, .tiny: "IBMPlexSansArabic-SemiBold"; default: "IBMPlexSansArabic-Regular" } }
    private var like: Font.TextStyle { switch self { case .display: .largeTitle; case .headlineM: .title; case .headline: .title2; case .title: .title3; case .medium, .large: .body; case .small, .body, .label: .subheadline; case .caption: .footnote; case .tiny: .caption } }
    var font: Font { .custom(face, size: size, relativeTo: like) }
}
struct Txt: View {
    let t: String, style: TS, color: Color?, center: Bool, lines: Int?
    init(_ t: String, _ style: TS = .body, _ color: Color? = nil, center: Bool = false, lines: Int? = nil) { self.t = t; self.style = style; self.color = color; self.center = center; self.lines = lines }
    var body: some View {
        let x = Text(t).font(style.font).lineSpacing(3).lineLimit(lines).multilineTextAlignment(center ? .center : .leading).fixedSize(horizontal: false, vertical: lines == nil)
        if let color { x.foregroundStyle(color) } else { x }
    }
}

// ───── Icons: the site's own drawings, and a few of the apps' ─────
let EXTRA: [String: String] = [
    "moon": "M19.5 14.2 C18.4 14.7 17.2 15 16 15 C11.6 15 8 11.4 8 7 C8 5.8 8.3 4.6 8.8 3.5 C5.7 4.9 3.5 8 3.5 11.6 C3.5 16.5 7.5 20.5 12.4 20.5 C15.6 20.5 18.2 17.4 19.5 14.2 Z",
    "flame": "M12 3.2 C12.6 6.4 17.5 8.6 17.5 14 C17.5 17.4 15 20.4 12 20.4 C9 20.4 6.5 17.9 6.5 14.6 C6.5 12.4 7.6 10.9 8.7 9.8 C9 11.2 9.8 12 10.7 12.2 C10.1 9 10.6 5.6 12 3.2 Z",
    "chart": "M4 20 L20 20 M7 16.5 L7 11 M12 16.5 L12 5.5 M17 16.5 L17 8.5",
    "speed": "M4.5 16.5 C3.8 15.2 3.5 14 3.5 12.6 C3.5 7.9 7.3 4.6 12 4.6 C16.7 4.6 20.5 7.9 20.5 12.6 C20.5 14 20.2 15.2 19.5 16.5 M12 13 L15.6 9",
    "sleep": "M5.5 6 L12.5 6 L5.5 14 L12.5 14 M15 12 L19.5 12 L15 17.5 L19.5 17.5",
    "undo": "M8.5 5 L4.5 9 L8.5 13 M4.8 9 L14.5 9 C17.5 9 19.5 11.2 19.5 14 C19.5 16.8 17.5 19 14.5 19 L9 19",
    "tiles": "M13.6 4 L18.6 4 C19.7 4 20.6 4.9 20.6 6 L20.6 8.6 C20.6 9.7 19.7 10.6 18.6 10.6 L13.6 10.6 C12.5 10.6 11.6 9.7 11.6 8.6 L11.6 6 C11.6 4.9 12.5 4 13.6 4 Z M5.4 4 L6.8 4 C7.9 4 8.8 4.9 8.8 6 L8.8 8.6 C8.8 9.7 7.9 10.6 6.8 10.6 L5.4 10.6 C4.3 10.6 3.4 9.7 3.4 8.6 L3.4 6 C3.4 4.9 4.3 4 5.4 4 Z M8.6 13.6 L15.4 13.6 C16.5 13.6 17.4 14.5 17.4 15.6 L17.4 18.2 C17.4 19.3 16.5 20.2 15.4 20.2 L8.6 20.2 C7.5 20.2 6.6 19.3 6.6 18.2 L6.6 15.6 C6.6 14.5 7.5 13.6 8.6 13.6 Z",
    "path": "M6 19.5 C4.6 19.5 3.5 18.4 3.5 17 C3.5 15.6 4.6 14.5 6 14.5 L17.5 14.5 C19.2 14.5 20.5 13.2 20.5 11.5 C20.5 9.8 19.2 8.5 17.5 8.5 L7 8.5 M9.5 6 L7 8.5 L9.5 11",
]
@MainActor private var drawn: [String: Path] = [:]
@MainActor private func drawing(_ name: String) -> Path {
    if let p = drawn[name] { return p }
    var p = Path(), n: [CGFloat] = [], op: Character = " ", num = ""
    func number() { if let v = Double(num) { n.append(v) }; num = "" }
    func run() {
        number()
        switch op {
        case "M": if n.count >= 2 { p.move(to: CGPoint(x: n[0], y: n[1])) }
        case "L": if n.count >= 2 { p.addLine(to: CGPoint(x: n[0], y: n[1])) }
        case "C": if n.count >= 6 { p.addCurve(to: CGPoint(x: n[4], y: n[5]), control1: CGPoint(x: n[0], y: n[1]), control2: CGPoint(x: n[2], y: n[3])) }
        case "Z": p.closeSubpath()
        default: break
        }
        n = []
    }
    let raw: String = ICONS[name] ?? EXTRA[name] ?? ""
    for c in raw { if "MLCZ".contains(c) { run(); op = c } else if c == " " || c == "," { number() } else { num.append(c) } }
    run(); drawn[name] = p; return p
}
struct Icon: View {
    let name: String, size: CGFloat, tint: Color, weight: CGFloat
    init(_ name: String, _ size: CGFloat = 22, _ tint: Color = Purple, weight: CGFloat = 1.8) { self.name = name; self.size = size; self.tint = tint; self.weight = weight }
    var body: some View {
        let k = size / 24
        drawing(name).applying(CGAffineTransform(scaleX: k, y: k)).stroke(tint, style: StrokeStyle(lineWidth: weight * k, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size).environment(\.layoutDirection, .leftToRight).accessibilityHidden(true)
    }
}

// ───── Light and depth ─────
extension View {
    /// One wide shadow under what is already painted, as if the light came from above. Written after the background, never before it.
    func soft(_ r: CGFloat = 28, _ color: Color = Shadow, a: Double = 0.15, blur: CGFloat = 24, y: CGFloat = 13) -> some View {
        background { Soft(r: r, color: color, a: a, blur: blur, y: y) }
    }
}
/// A sheet of paper hidden under the card and a little smaller than it: all that is seen of it is its shadow.
private struct Soft: View {
    let r: CGFloat, color: Color, a: Double, blur: CGFloat, y: CGFloat
    var body: some View {
        RoundedRectangle(cornerRadius: r, style: .continuous).fill(Paper)
            .shadow(color: color.opacity(a), radius: blur * 0.58, y: y)
            .padding(EdgeInsets(top: 10, leading: 9, bottom: 1, trailing: 9))
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}
/// The screen's own air: lavender from above, a breath of green below.
struct Air: View {
    var body: some View {
        GeometryReader { b in
            let w: CGFloat = max(1, b.size.width)
            ZStack {
                Ground
                RadialGradient(colors: [Sky, Sky.opacity(0)], center: UnitPoint(x: 0.1, y: -0.04), startRadius: 0, endRadius: w * 1.15)
                RadialGradient(colors: [Grass, Grass.opacity(0)], center: UnitPoint(x: 0.95, y: 1.02), startRadius: 0, endRadius: w * 0.95)
            }
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}
/// The deep card's ground: a violet night, light from the right above, a green glow at its foot, and rings of sound.
struct DeepBack: View {
    var body: some View {
        Canvas { c, s in deepNight(c, s) }
            .environment(\.layoutDirection, .leftToRight).allowsHitTesting(false).accessibilityHidden(true)
    }
}
private func deepNight(_ c: GraphicsContext, _ s: CGSize) {
    let all = Path(CGRect(origin: .zero, size: s)), w: CGFloat = s.width, h: CGFloat = s.height
    let base = Gradient(colors: [hex(0x5B4DB1), hex(0x4A3E97), hex(0x3C317F)])
    let moon = Gradient(colors: [hex(0x7C6FD2), hex(0x7C6FD2).opacity(0)])
    let leaf = Gradient(colors: [hex(0x5FAA43).opacity(0.45), hex(0x5FAA43).opacity(0)])
    c.fill(all, with: .linearGradient(base, startPoint: CGPoint(x: w, y: 0), endPoint: CGPoint(x: 0, y: h)))
    c.fill(all, with: .radialGradient(moon, center: CGPoint(x: w * 0.94, y: 0), startRadius: 0, endRadius: w * 0.75))
    c.fill(all, with: .radialGradient(leaf, center: CGPoint(x: 0, y: h), startRadius: 0, endRadius: w * 0.55))
    for i in 1...7 {
        let r: CGFloat = CGFloat(i) * 36, a: Double = 0.10 - Double(i) * 0.011
        let ring = Path(ellipseIn: CGRect(x: w * 0.04 - r, y: h * 1.02 - r, width: r * 2, height: r * 2))
        c.stroke(ring, with: .color(Color.white.opacity(a)), lineWidth: 1.2)
    }
}

// ───── Entering and growing, once ─────
private func glide(_ seconds: Double, after: Double = 0) -> Animation { Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: seconds).delay(after) }
/// Cards first seen at one moment are one wave: each waits by how far it stands below the first of them.
@MainActor private enum Riser {
    static var at = Date.distantPast
    static var top: CGFloat = 0
    static func join(_ y: CGFloat) {
        let now = Date()
        if now.timeIntervalSince(at) > 0.15 { at = now; top = y } else { top = min(top, y) }
    }
}
/// A card comes up into its place the first time it is seen. What waits below the fold, or comes while scrolling, is simply there.
private struct Rise: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.risen) private var risen
    @State private var low = false
    @State private var seen = false
    func body(content: Content) -> some View {
        content.environment(\.risen, true).opacity(low ? 0 : 1).offset(y: low ? 26 : 0)
            .background { GeometryReader { b in Color.clear.onAppear { enter(b.frame(in: .global).minY) } } }
    }
    @MainActor private func enter(_ y: CGFloat) {
        if seen { return }
        seen = true
        if calm || risen || y < -20 || y > UIScreen.main.bounds.height { return }
        low = true; Riser.join(y)
        Task { @MainActor in
            let wait: Double = min(0.4, Double(max(0, y - Riser.top)) / 3000)
            withAnimation(glide(0.46, after: wait)) { low = false }
        }
    }
}
/// A measure that grows from nothing when first seen. Where nothing ever appears (a picture made of the view), it is whole from the start.
private struct Grow<C: View>: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var x: Double = 1
    @State private var seen = false
    let how: Animation, content: (Double) -> C
    init(_ how: Animation, @ViewBuilder content: @escaping (Double) -> C) { self.how = how; self.content = content }
    var body: some View { content(x).onAppear { start() } }
    @MainActor private func start() {
        if seen { return }
        seen = true
        if calm { return }
        x = 0
        Task { @MainActor in withAnimation(how) { x = 1 } }
    }
}
/// A part of a circle, from the top and against the clock, as an Arabic page turns.
private func turned(_ b: CGRect, _ inset: CGFloat, _ part: Double) -> Path {
    var p = Path()
    let x: Double = min(1, part), r: CGFloat = min(b.width, b.height) / 2 - inset
    if x <= 0.002 || r <= 0 { return p }
    let n: Int = max(2, Int(80 * x))
    for i in 0...n {
        let way: Double = x * Double(i) / Double(n), a: Double = -Double.pi * (0.5 + 2 * way)
        let dx: CGFloat = r * CGFloat(cos(a)), dy: CGFloat = r * CGFloat(sin(a))
        let q = CGPoint(x: b.midX + dx, y: b.midY + dy)
        if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
    }
    return p
}

func buzz() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
private struct Press: ButtonStyle {
    var to: CGFloat = 0.97
    func makeBody(configuration c: Configuration) -> some View { c.label.scaleEffect(c.isPressed ? to : 1).animation(.spring(response: 0.24, dampingFraction: 0.55), value: c.isPressed) }
}

/// A word of the title in green, over the landing's own strokes of the pen.
struct Penned: View {
    let t: String, style: TS
    init(_ t: String, _ style: TS = .display) { self.t = t; self.style = style }
    private let write: Animation = Animation.timingCurve(0.4, 0, 0.2, 1, duration: 0.7).delay(0.35)
    var body: some View { Txt(t, style, Green, lines: 1).background { Grow(write) { x in Strokes(x: x) } } }
}
private struct Strokes: View {
    let x: Double
    private var pen: StrokeStyle { StrokeStyle(lineWidth: 2.6, lineCap: .round) }
    var body: some View {
        ZStack { Pen(x: x, under: false).stroke(Green, style: pen); Pen(x: x, under: true).stroke(Green.opacity(0.55), style: pen) }
            .environment(\.layoutDirection, .leftToRight).allowsHitTesting(false).accessibilityHidden(true)
    }
}
private struct Pen: Shape {
    var x: Double
    let under: Bool
    var animatableData: Double { get { x } set { x = newValue } }
    func path(in b: CGRect) -> Path {
        var p = Path()
        let y: CGFloat = b.minY + b.height * 1.03, w: CGFloat = b.width * CGFloat(x), r: CGFloat = b.maxX
        if w < 1 { return p }
        if under {
            p.move(to: CGPoint(x: r - w * 0.12, y: y + 4))
            p.addQuadCurve(to: CGPoint(x: r - w * 0.82, y: y + 4), control: CGPoint(x: r - w * 0.5, y: y))
        } else {
            p.move(to: CGPoint(x: r, y: y - 2))
            p.addQuadCurve(to: CGPoint(x: r - w, y: y - 1), control: CGPoint(x: r - w / 2, y: y - 7))
        }
        return p
    }
}

enum Look { case main, go, soft, light, line }
/// A second touch right after the first is the same touch: what it did is not done twice.
@MainActor final class Once {
    private var last: Double = 0
    func callAsFunction() -> Bool {
        let now: Double = ProcessInfo.processInfo.systemUptime
        if now - last < 0.4 { return false }
        last = now; return true
    }
}
struct Btn: View {
    @Environment(\.boxed) private var boxed
    @State private var once = Once()
    let text: String, look: Look, icon: String, wide: Bool, small: Bool, on: Bool, act: () -> Void
    init(_ text: String, _ look: Look = .main, icon: String = "", wide: Bool = true, small: Bool = false, on: Bool = true, act: @escaping () -> Void) { self.text = text; self.look = look; self.icon = icon; self.wide = wide; self.small = small; self.on = on; self.act = act }
    private var ink: Color {
        if !on { return Purple.opacity(0.5) }
        return look == .main || look == .go ? Color.white : Purple
    }
    /// White stands on green only where it is large and bold: a small green button is violet.
    private var real: Look { small && look == .go && !boxed ? .main : look }
    @ViewBuilder private var words: some View { if real == .go { Words(text, 19, .bold, ink, center: true) } else { Txt(text, small ? .label : .medium, ink, center: true) } }
    private var face: some View {
        HStack(spacing: 9) { if !icon.isEmpty { Icon(icon, small ? 18 : 21, ink) }; words }
            .padding(.horizontal, small ? 15 : 22).padding(.vertical, 8).frame(maxWidth: wide ? .infinity : nil, minHeight: small ? 44 : 55)
            .background { BtnBack(look: real, on: on, small: small) }.contentShape(Capsule())
    }
    var body: some View { Button { if once() { buzz(); act() } } label: { face }.buttonStyle(Press()).disabled(!on) }
}
/// Under a button's words: on a filled one the light falls from above, and its own glow lies beneath it.
private struct BtnBack: View {
    @Environment(\.boxed) private var boxed
    let look: Look, on: Bool, small: Bool
    var body: some View {
        if !on { Capsule().fill(Tint) } else if look == .soft { Capsule().fill(boxed ? Tint : Tint2) }
        else if look == .main { filled(PurpleFill, Glow) }
        else if look == .go { filled(GreenFill, Leafy) }
        else { Capsule().fill(Paper).overlay { Capsule().strokeBorder(Hair, lineWidth: 1.3) } }
    }
    private func filled(_ fill: LinearGradient, _ glow: Color) -> some View {
        Capsule().fill(fill).overlay(alignment: .top) { shine }.clipShape(Capsule()).soft(small ? 22 : 28, glow, a: 0.42, blur: 14, y: 7)
    }
    private var shine: some View { Capsule().fill(Color.white.opacity(0.2)).frame(height: 1.3).padding(.horizontal, small ? 13 : 17).padding(.top, 1.2) }
}
/// A word that does something. Green where there are boxes, ink on the page.
struct LinkBtn: View {
    @Environment(\.boxed) private var boxed
    let text: String, icon: String, color: Color?, on: Bool, act: () -> Void
    init(_ text: String, _ icon: String = "", _ color: Color? = nil, on: Bool = true, act: @escaping () -> Void) { self.text = text; self.icon = icon; self.color = color; self.on = on; self.act = act }
    var body: some View {
        let ink: Color = color ?? (boxed ? Green : Purple)
        Button(action: act) { HStack(spacing: 6) { if !icon.isEmpty { Icon(icon, 18, ink) }; Txt(text, .label, ink) }.opacity(on ? 1 : 0.5).frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(Press()).disabled(!on)
    }
}
struct Round: View {
    let icon: String, about: String, on: Bool, fill: Color, size: CGFloat, act: () -> Void
    init(_ icon: String, _ about: String, on: Bool = true, fill: Color = Paper, size: CGFloat = 44, act: @escaping () -> Void) { self.icon = icon; self.about = about; self.on = on; self.fill = fill; self.size = size; self.act = act }
    private var face: some View {
        Icon(icon, 21, on ? Purple : Purple.opacity(0.4)).frame(width: size, height: size)
            .background { Circle().fill(on ? fill : fill.opacity(0.5)) }.overlay { if fill == Paper { Circle().strokeBorder(Hair, lineWidth: 1) } }.contentShape(Circle())
    }
    var body: some View { Button { buzz(); act() } label: { face }.buttonStyle(Press(to: 0.9)).disabled(!on).accessibilityLabel(about) }
}
struct Chip: View {
    let text: String, on: Bool, icon: String, act: () -> Void
    init(_ text: String, _ on: Bool = false, icon: String = "", act: @escaping () -> Void) { self.text = text; self.on = on; self.icon = icon; self.act = act }
    private var face: some View {
        let ink: Color = on ? Color.white : Purple
        return HStack(spacing: 7) { if !icon.isEmpty { Icon(icon, 17, ink) }; Txt(text, .label, ink) }
            .padding(.horizontal, 15).padding(.vertical, 8).frame(minHeight: 42)
            .background(on ? Solid : Paper, in: Capsule()).overlay { if !on { Capsule().strokeBorder(Hair, lineWidth: 1) } }.contentShape(Capsule())
    }
    var body: some View { Button { buzz(); act() } label: { face }.buttonStyle(Press()).animation(.easeOut(duration: 0.2), value: on).accessibilityAddTraits(on ? .isSelected : []) }
}
struct Pill: View {
    let text: String, fill: Color, color: Color, icon: String
    init(_ text: String, _ fill: Color = Tint, _ color: Color = Purple, icon: String = "") { self.text = text; self.fill = fill; self.color = color; self.icon = icon }
    /// White is never written on ink: at night ink itself is light.
    private var ground: Color {
        if color != Color.white { return fill }
        return fill == Purple ? Solid : fill == Green ? Leafy : fill
    }
    var body: some View { HStack(spacing: 6) { if !icon.isEmpty { Icon(icon, 15, color) }; Txt(text, .tiny, color) }.padding(.horizontal, 11).padding(.vertical, 5).background(ground, in: Capsule()) }
}
/// How it was read: a word at the end of a row; a small seat for it where there are boxes.
struct Rate: View { @Environment(\.boxed) private var boxed; let r: Int; init(_ r: Int) { self.r = r }; var body: some View { if let t = RATING[r] { if !boxed { Words(t, 13.5, .semibold, lines: 1).fixedSize() } else { Pill(t, r == 4 ? Wash : r == 3 ? Tint2 : Tint, r == 4 ? Green : Purple) } } } }
struct Ava: View {
    let name: String, f: Bool, size: CGFloat
    init(_ name: String, _ f: Bool = false, _ size: CGFloat = 46) { self.name = name; self.f = f; self.size = size }
    var body: some View { Text(initial(name)).font(.custom("IBMPlexSansArabic-Bold", fixedSize: size * 0.4)).foregroundStyle(Purple).frame(width: size, height: size).background(f ? HerFill : HisFill, in: Circle()).accessibilityHidden(true) }
}
struct Ico: View {
    let icon: String, green: Bool, size: CGFloat
    init(_ icon: String, _ green: Bool = false, _ size: CGFloat = 44) { self.icon = icon; self.green = green; self.size = size }
    var body: some View { Icon(icon, size * 0.48, green ? Green : Purple, weight: 1.9).frame(width: size, height: size).background(green ? Wash : Tint, in: Circle()) }
}

// ───── Cards ─────
/// A card's own ground: its fill, a hair around it, and the wide shadow under it.
private struct Plate<S: ShapeStyle>: View {
    let r: CGFloat, fill: S
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        shape.fill(fill).overlay { shape.strokeBorder(Hair, lineWidth: 1) }.soft(r)
    }
}
/// A part of the page: a column with air above it. It is a box only in what is shared, or where there is no white page under it. `box`: a box everywhere.
struct Card<C: View>: View {
    @Environment(\.boxed) private var boxed
    let pad: CGFloat, box: Bool, content: C
    init(pad: CGFloat = 18, box: Bool = false, @ViewBuilder content: () -> C) { self.pad = pad; self.box = box; self.content = content() }
    var body: some View { if boxed || box { plate } else { column } }
    private var column: some View { VStack(alignment: .leading, spacing: 11) { content }.frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(Purple).environment(\.gap, 11).environment(\.deep, false) }
    private var plate: some View {
        VStack(alignment: .leading, spacing: 11) { content }.padding(pad).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(Purple)
            .environment(\.gap, 11).environment(\.deep, false).clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .background { Plate(r: 28, fill: Paper) }.modifier(Rise())
    }
}
struct Hero<C: View>: View {
    @Environment(\.boxed) private var boxed
    let content: C
    init(@ViewBuilder content: () -> C) { self.content = content() }
    var body: some View { if boxed { plate } else { column } }
    private var column: some View { VStack(alignment: .leading, spacing: 13) { content }.frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(Purple).environment(\.gap, 13).environment(\.deep, false) }
    private var plate: some View {
        VStack(alignment: .leading, spacing: 13) { content }.padding(21).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(Purple)
            .environment(\.gap, 13).environment(\.deep, false).clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
            .background { Plate(r: 32, fill: HeroFill) }.modifier(Rise())
    }
}
/// The card of what matters most now. What is written in it is white.
struct Deep<C: View>: View {
    let content: C
    init(@ViewBuilder content: () -> C) { self.content = content() }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 32, style: .continuous)
        VStack(alignment: .leading, spacing: 12) { content }.padding(21).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(.white)
            .environment(\.gap, 12).environment(\.deep, true).clipShape(shape)
            .background { DeepBack().clipShape(shape).soft(32, a: 0.42, blur: 26, y: 15) }.modifier(Rise())
    }
}

/// The name of a part. On the page its sign is not drawn; at its end, on the same line, one quiet word.
struct Head<E: View>: View {
    @Environment(\.boxed) private var boxed
    let title: String, sub: String, icon: String, green: Bool, end: E
    init(_ title: String, _ sub: String = "", _ icon: String = "", _ green: Bool = false, @ViewBuilder end: () -> E) { self.title = title; self.sub = sub; self.icon = icon; self.green = green; self.end = end() }
    var body: some View { if boxed { signed } else { plain } }
    private var signed: some View { HStack(spacing: 12) { if !icon.isEmpty { Ico(icon, green) }; VStack(alignment: .leading, spacing: 1) { Txt(title, .title); if !sub.isEmpty { Txt(sub, .caption) } }.frame(maxWidth: .infinity, alignment: .leading); end } }
    private var plain: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) { Words(title, 19, .bold).accessibilityAddTraits(.isHeader).frame(maxWidth: .infinity, alignment: .leading); end.padding(.vertical, -10) }
            if !sub.isEmpty { Words(sub, 14, .regular) }
        }
    }
}
extension Head where E == EmptyView { init(_ title: String, _ sub: String = "", _ icon: String = "", _ green: Bool = false) { self.init(title, sub, icon, green) { EmptyView() } } }
struct Line<E: View>: View {
    let title: String, sub: String, icon: String, green: Bool, ava: String, f: Bool, act: (() -> Void)?, end: E
    init(_ title: String, _ sub: String = "", _ icon: String = "", _ green: Bool = false, ava: String = "", f: Bool = false, act: (() -> Void)? = nil, @ViewBuilder end: () -> E) { self.title = title; self.sub = sub; self.icon = icon; self.green = green; self.ava = ava; self.f = f; self.act = act; self.end = end() }
    private var row: some View {
        HStack(spacing: 14) {
            if !ava.isEmpty { Ava(ava, f) } else if !icon.isEmpty { Ico(icon, green) }
            VStack(alignment: .leading, spacing: 0) { Words(title, 16.5, .semibold); if !sub.isEmpty { Words(sub, 14, .regular) } }.frame(maxWidth: .infinity, alignment: .leading)
            end
        }.padding(.vertical, 8).frame(minHeight: 66).contentShape(Rectangle())
    }
    var body: some View { if let act { Button { buzz(); act() } label: { row }.buttonStyle(Press()) } else { row } }
}
struct Chevron: View { let show: Bool; var body: some View { if show { Icon("next", 17) } } }
extension Line where E == Chevron { init(_ title: String, _ sub: String = "", _ icon: String = "", _ green: Bool = false, ava: String = "", f: Bool = false, act: (() -> Void)? = nil) { self.init(title, sub, icon, green, ava: ava, f: f, act: act) { Chevron(show: act != nil) } } }
struct Sep: View { var body: some View { Rectangle().fill(Hair).frame(height: 1) } }
struct Rows<R: View>: View {
    let list: [J], key: String, row: (J) -> R
    init(_ list: [J], key: String = "id", @ViewBuilder row: @escaping (J) -> R) { self.list = list; self.key = key; self.row = row }
    var body: some View { VStack(spacing: 0) { ForEach(Array(list.enumerated()), id: \.offset) { i, x in if i > 0 { Sep() }; row(x).frame(maxWidth: .infinity, alignment: .leading) } } }
}
/// Somebody's words: on the page a green line at their start, in a sheet or a box a ground of their own.
struct Note: View {
    @Environment(\.boxed) private var boxed
    @Environment(\.sheeted) private var sheeted
    let t: String
    init(_ t: String) { self.t = t }
    var body: some View { if boxed || sheeted { ground } else { Quote(t) } }
    private var ground: some View { Txt(t, .large, Purple).padding(15).frame(maxWidth: .infinity, alignment: .leading).background(Wash, in: UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 7, bottomTrailingRadius: 22, topTrailingRadius: 22, style: .continuous)) }
}
struct Warn: View {
    @Environment(\.boxed) private var boxed
    @Environment(\.sheeted) private var sheeted
    let t: String, icon: String
    init(_ t: String, _ icon: String = "") { self.t = t; self.icon = icon }
    var body: some View { if boxed || sheeted { ground } else { row } }
    private var row: some View { HStack(spacing: 14) { if !icon.isEmpty { Ico(icon) }; Words(t, 15, .medium).frame(maxWidth: .infinity, alignment: .leading) } }
    private var ground: some View { HStack(alignment: .top, spacing: 10) { if !icon.isEmpty { Icon(icon, 19) }; Txt(t, .body, Purple) }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(Tint, in: RoundedRectangle(cornerRadius: 20, style: .continuous)) }
}
private let PICTURE: [String: String] = ["mushaf": "n-mushaf", "bookmark": "n-mushaf", "calendar": "s-circle", "talk": "s-note", "bell": "s-note", "horn": "s-note", "people": "n-room", "inbox": "s-form", "table": "s-form", "star": "s-scroll", "voice": "n-headset"]
struct Nothing: View {
    let icon: String, title: String, sub: String
    init(_ icon: String, _ title: String, _ sub: String = "") { self.icon = icon; self.title = title; self.sub = sub }
    @ViewBuilder private var picture: some View {
        if let p = PICTURE[icon] { Art(p).frame(width: 150, height: 150) }
        else if icon == "check" { DoneMark(82) }
        else { Icon(icon, 31, Green).frame(width: 70, height: 70).background(Wash, in: Circle()) }
    }
    var body: some View { VStack(spacing: 9) { picture; Txt(title, .title, center: true); if !sub.isEmpty { Txt(sub, center: true) } }.padding(.vertical, 12).frame(maxWidth: .infinity) }
}
/// The drawing of an empty page, and at most one thing to do. What it means is said by the sky, and not said again.
struct Blank: View {
    let icon: String, link: String, sign: String, act: () -> Void
    init(_ icon: String, _ link: String = "", _ sign: String = "", act: @escaping () -> Void = {}) { self.icon = icon; self.link = link; self.sign = sign; self.act = act }
    @ViewBuilder private var picture: some View {
        if let p = PICTURE[icon] { Art(p).frame(width: 190, height: 190) }
        else if icon == "check" { DoneMark(120) }
        else { Icon(icon, 44, Green).frame(width: 110, height: 110).background(Wash, in: Circle()) }
    }
    var body: some View { VStack(spacing: 22) { picture; if !link.isEmpty { InkLink(link, sign, act: act) } }.padding(.top, 14).frame(maxWidth: .infinity) }
}
/// A ring that closes, then a tick.
struct DoneMark: View {
    let size: CGFloat
    init(_ size: CGFloat = 82) { self.size = size }
    private let close: Animation = Animation.timingCurve(0.3, 0.7, 0.2, 1, duration: 0.95).delay(0.12)
    var body: some View {
        Grow(close) { a in
            ZStack {
                Circle().fill(Wash)
                DoneRing(a: a).stroke(Green, style: StrokeStyle(lineWidth: size * 0.055, lineCap: .round, lineJoin: .round))
                DoneTick(a: a).stroke(Green, style: StrokeStyle(lineWidth: size * 0.07, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(width: size, height: size).environment(\.layoutDirection, .leftToRight).accessibilityHidden(true)
    }
}
private struct DoneRing: Shape {
    var a: Double
    var animatableData: Double { get { a } set { a = newValue } }
    func path(in b: CGRect) -> Path { turned(b, b.width * 0.05, a / 0.62) }
}
private struct DoneTick: Shape {
    var a: Double
    var animatableData: Double { get { a } set { a = newValue } }
    func path(in b: CGRect) -> Path {
        var p = Path()
        let t: Double = min(1, (a - 0.5) / 0.5), u: CGFloat = b.width
        if t <= 0 { return p }
        let k: CGFloat = CGFloat(min(1, t / 0.4)), q: CGFloat = CGFloat(max(0, (t - 0.4) / 0.6))
        let x1: CGFloat = 0.33 + 0.12 * k, y1: CGFloat = 0.52 + 0.12 * k, x2: CGFloat = 0.45 + 0.24 * q, y2: CGFloat = 0.64 - 0.26 * q
        p.move(to: CGPoint(x: u * 0.33, y: u * 0.52)); p.addLine(to: CGPoint(x: u * x1, y: u * y1))
        if q > 0 { p.addLine(to: CGPoint(x: u * x2, y: u * y2)) }
        return p
    }
}

// ───── Measures ─────
struct Meter: View {
    @Environment(\.deep) private var deep
    let v: Double, green: Bool
    init(_ v: Double, green: Bool = true) { self.v = v.isFinite ? min(1, max(0, v)) : 0; self.green = green }
    var body: some View {
        Grow(glide(0.8)) { x in Filled(part: v * x, track: deep ? Color.white.opacity(0.18) : Tint2, fill: green ? GreenFill : PurpleFill) }
            .frame(height: 8).animation(.easeOut(duration: 0.5), value: v).accessibilityElement().accessibilityValue("\(ar(Int(v * 100)))٪")
    }
}
private struct Filled: View {
    let part: Double, track: Color, fill: LinearGradient
    var body: some View { GeometryReader { b in ZStack(alignment: .leading) { Capsule().fill(track); Capsule().fill(fill).frame(width: b.size.width * CGFloat(part)) } } }
}
/// How much of it is done, as a ring; what is inside says it in words. `light`: on a dark ground that is not the deep card.
struct Ring<C: View>: View {
    @Environment(\.deep) private var deep
    let v: Double, size: CGFloat, weight: CGFloat, color: Color, light: Bool, content: C
    init(_ v: Double, _ size: CGFloat = 72, _ weight: CGFloat = 8, _ color: Color = Green, light: Bool = false, @ViewBuilder content: () -> C) { self.v = v.isFinite ? min(1, max(0, v)) : 0; self.size = size; self.weight = weight; self.color = color; self.light = light; self.content = content() }
    private var track: Color { light || deep ? Color.white.opacity(0.18) : Tint2 }
    private var pen: StrokeStyle { StrokeStyle(lineWidth: weight, lineCap: .round, lineJoin: .round) }
    var body: some View {
        ZStack {
            Circle().strokeBorder(track, lineWidth: weight)
            Grow(glide(1.1)) { x in Loop(x: v * x, inset: weight / 2).stroke(color, style: pen) }
                .environment(\.layoutDirection, .leftToRight).animation(.easeOut(duration: 0.5), value: v)
            content
        }.frame(width: size, height: size)
    }
}
extension Ring where C == EmptyView { init(_ v: Double, _ size: CGFloat = 72, _ weight: CGFloat = 8, _ color: Color = Green, light: Bool = false) { self.init(v, size, weight, color, light: light) { EmptyView() } } }
private struct Loop: Shape {
    var x: Double
    let inset: CGFloat
    var animatableData: Double { get { x } set { x = newValue } }
    func path(in b: CGRect) -> Path { turned(b, inset, x) }
}
/// Columns side by side, one of them lit: the last, unless another is named.
struct Bars: View {
    let l: [(String, Int)], height: CGFloat, lit: Int
    init(_ l: [(String, Int)], height: CGFloat = 112, lit: Int? = nil) { self.l = l; self.height = height; self.lit = lit ?? l.count - 1 }
    private var top: Int { var m = 1; for x in l { m = max(m, x.1) }; return m }
    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(Array(l.enumerated()), id: \.offset) { i, x in
                Bar(t: x.0, n: x.1, part: Double(x.1) / Double(top), height: height, lit: i == lit, after: Double(i) * 0.035)
            }
        }.frame(maxWidth: .infinity, minHeight: height + 44, alignment: .bottom)
    }
}
private struct Bar: View {
    @Environment(\.boxed) private var boxed
    let t: String, n: Int, part: Double, height: CGFloat, lit: Bool, after: Double
    private var fill: LinearGradient { lit ? GreenFill : LinearGradient(colors: [Tint2, Tint], startPoint: .top, endPoint: .bottom) }
    private func tall(_ x: Double) -> CGFloat { 5 + (height - 5) * CGFloat(part * x) }
    var body: some View {
        VStack(spacing: 4) {
            Txt(n > 0 ? ar(n) : " ", .tiny, lines: 1).minimumScaleFactor(0.6)
            Grow(glide(0.7, after: after)) { x in RoundedRectangle(cornerRadius: 9, style: .continuous).fill(fill).frame(height: max(boxed ? 0 : 10, tall(x))).frame(maxWidth: boxed ? nil : 10) }
                .animation(.easeOut(duration: 0.4), value: part)
            Txt(t, .tiny, lines: 1).minimumScaleFactor(0.6)
        }.frame(maxWidth: .infinity)
    }
}

// ───── Rows that wrap, rows that slide, choices ─────
struct Flow: Layout {
    var gap: CGFloat = 8, line: CGFloat = 8, center = false
    private func rows(_ width: CGFloat, _ subs: Subviews) -> [(items: [(Int, CGSize)], w: CGFloat, h: CGFloat)] {
        var out: [(items: [(Int, CGSize)], w: CGFloat, h: CGFloat)] = [], now: [(Int, CGSize)] = [], w: CGFloat = 0, h: CGFloat = 0
        for (i, s) in subs.enumerated() {
            var z = s.sizeThatFits(.unspecified); if z.width > width { z = s.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if !now.isEmpty && w + gap + z.width > width + 0.5 { out.append((now, w, h)); now = []; w = 0; h = 0 }
            w += (now.isEmpty ? 0 : gap) + z.width; h = max(h, z.height); now.append((i, z))
        }
        if !now.isEmpty { out.append((now, w, h)) }; return out
    }
    func sizeThatFits(proposal p: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let r = rows(p.width ?? .infinity, subviews), h = r.reduce(0) { $0 + $1.h } + line * CGFloat(max(0, r.count - 1))
        return CGSize(width: p.width.map { $0.isFinite ? $0 : r.map(\.w).max() ?? 0 } ?? r.map(\.w).max() ?? 0, height: h)
    }
    /// SwiftUI mirrors a layout itself in a right-to-left page, so it is written from the leading edge.
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = b.minY
        for r in rows(b.width, subviews) { var x = b.minX + (center ? max(0, (b.width - r.w) / 2) : 0); for (i, z) in r.items { subviews[i].place(at: CGPoint(x: x, y: y + (r.h - z.height) / 2), proposal: ProposedViewSize(z)); x += z.width + gap }; y += r.h + line }
    }
}
struct Wrap<C: View>: View { let content: C; init(@ViewBuilder content: () -> C) { self.content = content() }; var body: some View { Flow { content }.frame(maxWidth: .infinity, alignment: .leading) } }
struct Side<C: View>: View { let content: C; init(@ViewBuilder content: () -> C) { self.content = content() }; var body: some View { Glide { HStack(spacing: 8) { content }.padding(.vertical, 2) }.scrollClipDisabled() } }
/// What slides sideways and begins where the writing begins, at the right. On a phone whose own language runs the other way SwiftUI opens such a row at its far end, and the first of it is hidden: here the row itself runs from the left and rests at its right, and only what is in it is Arabic.
struct Glide<C: View>: View {
    @State private var wide: CGFloat = 0
    let content: C
    init(@ViewBuilder content: () -> C) { self.content = content() }
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) { content.environment(\.layoutDirection, .rightToLeft).frame(minWidth: wide, alignment: .trailing) }
            .defaultScrollAnchor(.trailing)
            .background { GeometryReader { b in Color.clear.onChange(of: b.size.width, initial: true) { _, w in wide = w } } }
            .environment(\.layoutDirection, .leftToRight)
    }
}
/// One of a few: the white seat slides to what is chosen.
struct Seg<X: Hashable>: View {
    let list: [(X, String)], value: X, pick: (X) -> Void
    init(_ list: [(X, String)], _ value: X, pick: @escaping (X) -> Void) { self.list = list; self.value = value; self.pick = pick }
    private var at: Int? { list.firstIndex { $0.0 == value } }
    var body: some View {
        HStack(spacing: 0) {
            ForEach(list, id: \.0) { k, t in
                Button { buzz(); pick(k) } label: { SegWord(t: t, on: k == value) }.buttonStyle(.plain).accessibilityAddTraits(k == value ? .isSelected : [])
            }
        }
        .background { if let i = at { SegSeat(i: i, n: list.count) } }
        .padding(3).background(Tint, in: RoundedRectangle(cornerRadius: 23, style: .continuous)).animation(.spring(response: 0.28, dampingFraction: 0.8), value: value)
    }
}
private struct SegWord: View {
    let t: String, on: Bool
    var body: some View {
        Text(t).font(.custom(on ? "IBMPlexSansArabic-Bold" : "IBMPlexSansArabic-SemiBold", size: 15, relativeTo: .subheadline)).foregroundStyle(Purple).lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 40).contentShape(Rectangle())
    }
}
/// An offset runs from the leading edge: SwiftUI mirrors it with the page.
private struct SegSeat: View {
    let i: Int, n: Int
    var body: some View {
        GeometryReader { b in
            let w: CGFloat = b.size.width / CGFloat(max(1, n))
            RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Seat).soft(20, a: 0.2, blur: 8, y: 3).padding(.horizontal, 1.5).frame(width: w).offset(x: w * CGFloat(i))
        }
    }
}
struct Tiles<X: Hashable>: View {
    let list: [(X, String)], cols: Int, on: (X) -> Bool, pick: (X) -> Void
    init(_ list: [(X, String)], _ cols: Int, on: @escaping (X) -> Bool, pick: @escaping (X) -> Void) { self.list = list; self.cols = cols; self.on = on; self.pick = pick }
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: max(1, cols)), spacing: 8) { ForEach(list, id: \.0) { k, t in tile(k, t, on(k)) } }
    }
    private func tile(_ k: X, _ t: String, _ sel: Bool) -> some View {
        Button { buzz(); pick(k) } label: {
            Txt(t, .label, sel ? Color.white : Purple, center: true).padding(8).frame(maxWidth: .infinity, minHeight: 52).background(sel ? Solid : Tint, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }.buttonStyle(Press()).animation(.easeOut(duration: 0.2), value: sel).accessibilityAddTraits(sel ? .isSelected : [])
    }
}
struct Switch: View {
    let title: String, sub: String, on: Bool, enabled: Bool, set: (Bool) -> Void
    init(_ title: String, _ sub: String = "", on: Bool, enabled: Bool = true, set: @escaping (Bool) -> Void) { self.title = title; self.sub = sub; self.on = on; self.enabled = enabled; self.set = set }
    var body: some View { Toggle(isOn: Binding(get: { on }, set: { set($0) })) { VStack(alignment: .leading, spacing: 0) { Words(title, 16.5, .semibold); if !sub.isEmpty { Words(sub, 14, .regular) } } }.tint(Leafy).disabled(!enabled).padding(.vertical, 8).frame(minHeight: 66) }
}
/// A reminder of every day: its switch turns it on, and then the hour itself stands under its name, said once and touched to be changed. `sub`: what it says while it is off.
struct BellRow: View {
    let title: String, sub: String, minute: Int, set: (Int) -> Void
    init(_ title: String, _ sub: String, _ minute: Int, set: @escaping (Int) -> Void) { self.title = title; self.sub = sub; self.minute = minute; self.set = set }
    private var on: Binding<Bool> { Binding<Bool>(get: { minute >= 0 }, set: { v in set(v ? 1200 : -1) }) }
    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                Words(title, 16.5, .semibold)
                if minute >= 0 { TimeField(minute) { set($0) }.padding(.top, 5) } else { Words(sub, 14, .regular) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Toggle(title, isOn: on).labelsHidden().tint(Leafy)
        }.padding(.vertical, 8).frame(minHeight: 66)
    }
}
struct Check: View {
    let title: String, sub: String, on: Bool, set: (Bool) -> Void
    init(_ title: String, _ sub: String = "", on: Bool, set: @escaping (Bool) -> Void) { self.title = title; self.sub = sub; self.on = on; self.set = set }
    private var words: some View { VStack(alignment: .leading, spacing: 0) { Words(title, 16.5, .semibold); if !sub.isEmpty { Words(sub, 14, .regular) } }.frame(maxWidth: .infinity, alignment: .leading) }
    var body: some View {
        Button { buzz(); set(!on) } label: { HStack(spacing: 12) { Tick(on); words }.frame(minHeight: 52).contentShape(Rectangle()) }
            .buttonStyle(Press()).accessibilityAddTraits(on ? [.isToggle, .isSelected] : .isToggle)
    }
}
/// A round place for a tick: the green springs out from its middle.
struct Tick: View {
    let on: Bool, size: CGFloat
    init(_ on: Bool, _ size: CGFloat = 27) { self.on = on; self.size = size }
    private var pen: StrokeStyle { StrokeStyle(lineWidth: size * 0.1, lineCap: .round, lineJoin: .round) }
    var body: some View {
        ZStack {
            Circle().strokeBorder(TickEdge, lineWidth: 1.8)
            Circle().fill(Leafy).scaleEffect(on ? 1 : 0.05).opacity(on ? 1 : 0)
            TickLine().stroke(Color.white, style: pen).opacity(on ? 1 : 0)
        }
        .frame(width: size, height: size).environment(\.layoutDirection, .leftToRight).animation(.spring(response: 0.26, dampingFraction: 0.55), value: on).accessibilityHidden(true)
    }
}
private struct TickLine: Shape {
    func path(in b: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: b.width * 0.29, y: b.height * 0.52))
        p.addLine(to: CGPoint(x: b.width * 0.44, y: b.height * 0.67))
        p.addLine(to: CGPoint(x: b.width * 0.72, y: b.height * 0.36))
        return p
    }
}

// ───── Asking for words, days and hours ─────
/// `say`: a microphone at its end writes what is spoken. A field of several lines has it by itself.
struct Field: View {
    let label: String, max: Int, lines: Int, type: UIKeyboardType, ltr: Bool, secure: Bool, say: Bool
    @Binding var text: String
    @State private var show = false
    @FocusState private var focused: Bool
    init(_ label: String, _ text: Binding<String>, max: Int = 200, lines: Int = 1, type: UIKeyboardType = .default, ltr: Bool = false, secure: Bool = false, say: Bool? = nil) { self.label = label; _text = text; self.max = max; self.lines = lines; self.type = type; self.ltr = ltr; self.secure = secure; self.say = say ?? (lines > 1) }
    @ViewBuilder private var input: some View { if secure && !show { SecureField("", text: $text) } else if lines > 1 { TextField("", text: $text, axis: .vertical).lineLimit(lines...(lines + 6)) } else { TextField("", text: $text) } }
    private var writing: some View {
        input.font(TS.large.font).foregroundStyle(Purple).keyboardType(type).textInputAutocapitalization(.never).autocorrectionDisabled(ltr || secure).focused($focused)
            .environment(\.layoutDirection, ltr ? .leftToRight : .rightToLeft).accessibilityLabel(label)
    }
    @ViewBuilder private var end: some View {
        if secure { Button { show.toggle() } label: { Icon(show ? "eye-off" : "eye", 21).frame(width: 34, height: 34) }.buttonStyle(.plain).accessibilityLabel("إظهار كلمة المرور") }
        else if say && Ear.shared.able { Dictate($text) }
    }
    private var box: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return HStack(spacing: 8) { writing; end }.padding(.horizontal, 16).padding(.vertical, 11).frame(minHeight: 56)
            .background(focused ? Paper : Tint, in: shape).overlay { shape.strokeBorder(focused ? Outline : Color.clear, lineWidth: 1.5) }
            .contentShape(Rectangle()).onTapGesture { focused = true }.animation(.easeOut(duration: 0.18), value: focused)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) { Txt(label, .small, Purple); box }.onChange(of: text) { _, v in if v.count > max { text = String(v.prefix(max)) } }
    }
}
/// What is asked, and beneath it what was chosen.
private struct Boxed<C: View>: View {
    let label: String, content: C
    init(_ label: String, @ViewBuilder content: () -> C) { self.label = label; self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 1) { Txt(label, .caption, Purple, lines: 1); content }
            .padding(.horizontal, 16).padding(.vertical, 9).frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .background(Tint, in: RoundedRectangle(cornerRadius: 20, style: .continuous)).contentShape(Rectangle())
    }
}
/// The phone's own menu; a long list opens as a sheet that can be searched.
struct Pick<X: Hashable>: View {
    let label: String, list: [(X, String)], value: X, pick: (X) -> Void
    @State private var open = false
    init(_ label: String, _ list: [(X, String)], _ value: X, pick: @escaping (X) -> Void) { self.label = label; self.list = list; self.value = value; self.pick = pick }
    private var chosen: String { list.first { $0.0 == value }?.1 ?? "اختر" }
    private var face: some View { Boxed(label) { HStack(spacing: 8) { Txt(chosen, .medium, Purple, lines: 1).frame(maxWidth: .infinity, alignment: .leading); Icon("down", 16) } } }
    private var menu: some View {
        Menu { Picker(label, selection: Binding(get: { value }, set: { pick($0) })) { ForEach(list, id: \.0) { k, t in Text(t).tag(k) } } } label: { face }
    }
    private var door: some View {
        Button { buzz(); open = true } label: { face }.buttonStyle(Press())
            .sheet(isPresented: $open) { PickSheet(label: label, list: list, value: value) { k in pick(k); open = false } }
    }
    var body: some View { if list.count > 40 { door } else { menu } }
}
private struct PickSheet<X: Hashable>: View {
    let label: String, list: [(X, String)], value: X, pick: (X) -> Void
    @State private var find = ""
    init(label: String, list: [(X, String)], value: X, pick: @escaping (X) -> Void) { self.label = label; self.list = list; self.value = value; self.pick = pick }
    private var shown: [(X, String)] {
        let k: String = Quran.plain(ar(find.trimmingCharacters(in: .whitespaces)))
        return k.isEmpty ? list : list.filter { (x: (X, String)) -> Bool in Quran.plain(x.1).contains(k) }
    }
    private var choices: some View {
        ScrollViewReader { to in
            ScrollView { LazyVStack(spacing: 2) { ForEach(shown, id: \.0) { k, t in row(k, t) } } }.scrollDismissesKeyboard(.immediately).onAppear { to.scrollTo(value, anchor: .center) }
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) { Txt(label, .headline); Field("ابحث", $find); choices }
            .padding(.horizontal, 19).padding(.top, 26).foregroundStyle(Purple).background(Paper).environment(\.layoutDirection, .rightToLeft)
            .presentationDetents([.large]).presentationDragIndicator(.visible).presentationCornerRadius(34).preferredColorScheme(Shade.shared.scheme)
    }
    private func row(_ k: X, _ t: String) -> some View {
        let on: Bool = k == value
        return Button { buzz(); pick(k) } label: {
            HStack(spacing: 10) { Txt(t, .medium).frame(maxWidth: .infinity, alignment: .leading); if on { Icon("check", 18, Green, weight: 2.6) } }
                .padding(.horizontal, 16).padding(.vertical, 13).background(on ? Tint : Color.clear, in: RoundedRectangle(cornerRadius: 16, style: .continuous)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}
struct DateField: View {
    let label: String, at: Int?, pick: (Int) -> Void
    init(_ label: String, _ at: Int?, pick: @escaping (Int) -> Void) { self.label = label; self.at = at; self.pick = pick }
    var body: some View {
        let v = Binding<Date>(get: { Date(timeIntervalSince1970: Double((at ?? nowMs()) + (at == nil ? 0 : 12 * HOUR)) / 1000) }, set: { pick(midnight(Int($0.timeIntervalSince1970 * 1000))) })
        Boxed(label) { if at == nil { Button { pick(midnight(nowMs()) + 30 * DAY) } label: { HStack { Icon("calendar", 20); Txt("اختر يومًا", .medium, Purple) } }.buttonStyle(.plain) } else { DatePicker(label, selection: v, displayedComponents: .date).labelsHidden().environment(\.timeZone, TimeZone(secondsFromGMT: AMMAN / 1000)!).environment(\.locale, Locale(identifier: "ar_JO@numbers=arab")).tint(Purple) } }
    }
}
struct TimeField: View {
    let minute: Int, pick: (Int) -> Void
    init(_ minute: Int, pick: @escaping (Int) -> Void) { self.minute = minute; self.pick = pick }
    var body: some View {
        let v = Binding<Date>(get: { Date(timeIntervalSince1970: Double(minute % 1440) * 60) }, set: { pick(Int($0.timeIntervalSince1970 / 60) % 1440) })
        DatePicker("الساعة", selection: v, displayedComponents: .hourAndMinute).labelsHidden().environment(\.timeZone, TimeZone(secondsFromGMT: 0)!).environment(\.locale, Locale(identifier: "ar_JO@numbers=arab")).tint(Purple)
    }
}

// ───── Sheets, pages, waiting ─────
struct SheetBox<C: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String, sub: String, tall: Bool, content: C
    /// `tall`: it opens to its whole height at once.
    init(_ title: String, _ sub: String = "", tall: Bool = false, @ViewBuilder content: () -> C) { self.title = title; self.sub = sub; self.tall = tall; self.content = content() }
    private var top: some View { HStack(alignment: .top) { VStack(alignment: .leading, spacing: 2) { Txt(title, .headline); if !sub.isEmpty { Txt(sub) } }.frame(maxWidth: .infinity, alignment: .leading); Round("close", "إغلاق", fill: Tint, size: 38) { dismiss() } } }
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 13) { top; content }.padding(.horizontal, 19).padding(.top, 26).padding(.bottom, 26).foregroundStyle(Purple).environment(\.gap, 13).environment(\.sheeted, true).environment(\.told, false).environment(\.wear, nil) }
            .scrollDismissesKeyboard(.interactively).background(Paper).overlay(alignment: .bottom) { ToastView() }.environment(\.layoutDirection, .rightToLeft)
            .presentationDetents(tall ? [.large] : [.medium, .large]).presentationDragIndicator(.visible).presentationCornerRadius(34).preferredColorScheme(Shade.shared.scheme)
    }
}
/// While we wait: the shape of what is coming, with light passing over it. Or what went wrong, and a way to ask again.
struct Wait: View {
    @Environment(\.told) private var told
    let error: Error?, again: () -> Void
    init(_ error: Error? = nil, again: @escaping () -> Void = {}) { self.error = error; self.again = again }
    var body: some View { if let error { if !told { Card { Nothing("refresh", say(error)); Btn(g("أعد المحاولة", "أعيدي المحاولة"), .soft, act: again) } } } else { Skeleton() } }
}
private struct Skeleton: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    private func part(_ d: Date) -> Double { calm ? 0 : d.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.3) / 1.3 }
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: calm)) { time in Bones(x: part(time.date)) }
            .frame(maxWidth: .infinity).accessibilityElement().accessibilityLabel("لحظة…")
    }
}
private struct Bones: View {
    let x: Double
    private var light: LinearGradient {
        let m: CGFloat = CGFloat(1.6 - x * 2.6)
        return LinearGradient(colors: [Tint, Glint, Tint], startPoint: UnitPoint(x: m - 0.3, y: 0), endPoint: UnitPoint(x: m + 0.3, y: 0.12))
    }
    private func bar(_ part: CGFloat, _ h: CGFloat) -> some View { GeometryReader { b in Capsule().fill(light).frame(width: b.size.width * part) }.frame(height: h) }
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            bar(0.38, 19).padding(.bottom, 2)
            ForEach(0..<3, id: \.self) { i in HStack(spacing: 14) { Circle().fill(light).frame(width: 46, height: 46); VStack(alignment: .leading, spacing: 9) { bar(i == 1 ? 0.6 : 0.74, 15); bar(i == 2 ? 0.52 : 0.42, 12) } } }
        }
    }
}
/// The kept copy at once, then the fresh one. It is one thing on the page, so it asks once however much it shows.
struct Load<C: View>: View {
    let url: String, every: Double, content: (J) -> C
    @State private var turn = 0
    @Environment(\.scenePhase) private var phase
    @Environment(\.gap) private var gap
    init(_ url: String, every: Double = 0, @ViewBuilder content: @escaping (J) -> C) { self.url = url; self.every = every; self.content = content }
    /// A screen that is not a page has no margins of its own to wait in.
    private var margin: CGFloat { gap == 0 ? 16 : 0 }
    @ViewBuilder private var inside: some View {
        if let d = Store.shared.kept(url) { content(d) }
        else if let e = Store.shared.errors[url] { Wait(e) { turn += 1 }.padding(.horizontal, margin) }
        else { Wait().padding(.horizontal, margin) }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: gap == 0 ? 14 : gap) { inside }.task(id: "\(url)\(turn)") { await keep() }
            .onChange(of: phase) { old, new in if new == .active && old != .active { turn += 1 } }
    }
    @MainActor private func keep() async {
        await Store.shared.load(url)
        while every > 0 && !Task.isCancelled {
            try? await Task.sleep(for: .seconds(every))
            if Task.isCancelled { return }
            if UIApplication.shared.applicationState == .active { await Store.shared.load(url) }
        }
    }
}
/// A page; pulled down, it asks again. `sky`: what the low sky over it says; with none given it says the page's name alone.
/// Inside another page, or where the screen is a paper or the mushaf, there is no sky: what it would have said stands at the head of the column.
struct Page<C: View>: View {
    @Environment(\.foot) private var foot
    @Environment(\.wear) private var wear
    @Environment(\.boxed) private var boxed
    let urls: [String], sky: Low?, content: C
    init(_ urls: String..., sky: Low? = nil, @ViewBuilder content: () -> C) { self.urls = urls; self.sky = sky; self.content = content() }
    private var column: some View {
        VStack(alignment: .leading, spacing: boxed ? 15 : 28) { if let sky { LowStrip(low: sky) }; content }.padding(.horizontal, boxed ? 16 : 24).padding(.top, boxed ? 8 : 16).padding(.bottom, foot)
            .frame(maxWidth: 720).frame(maxWidth: .infinity).environment(\.gap, boxed ? 15 : 28)
    }
    var body: some View {
        if let wear { LowPage(urls: urls, low: sky ?? Low(), wear: wear, content: content).foregroundStyle(Purple) } else { plain }
    }
    private var plain: some View {
        ScrollView { column }.scrollDismissesKeyboard(.interactively).foregroundStyle(Purple).refreshable { for u in urls { await Store.shared.load(u) } }
    }
}
struct Asking: Identifiable { let id = UUID(); let title, text, yes: String; let act: () -> Void; init(_ title: String, _ text: String, _ yes: String, _ act: @escaping () -> Void) { self.title = title; self.text = text; self.yes = yes; self.act = act } }
extension View {
    func ask(_ a: Binding<Asking?>) -> some View { alert(a.wrappedValue?.title ?? "", isPresented: Binding(get: { a.wrappedValue != nil }, set: { if !$0 { a.wrappedValue = nil } }), presenting: a.wrappedValue) { x in Button(x.yes, role: .destructive) { x.act() }; Button("رجوع", role: .cancel) {} } message: { Text($0.text) } }
}
struct ToastView: View {
    var body: some View {
        let s = Store.shared
        ZStack { if !s.toast.isEmpty { Toasted(t: s.toast, warn: s.warn).transition(.move(edge: .bottom).combined(with: .opacity)).onTapGesture { s.toast = "" } } }
            .animation(.spring(response: 0.31, dampingFraction: 0.7), value: s.toast)
    }
}
private struct Toasted: View {
    let t: String, warn: Bool
    private var mark: some View { Icon(warn ? "bell-off" : "check", 17, .white, weight: 2.4).frame(width: 30, height: 30).background(warn ? Color.white.opacity(0.18) : Leafy, in: Circle()) }
    var body: some View {
        HStack(spacing: 11) { mark; Txt(t, .medium, .white) }.padding(.horizontal, 15).padding(.vertical, 13)
            .background(Solid, in: RoundedRectangle(cornerRadius: 24, style: .continuous)).soft(24, hex(0x241A5C), a: 0.4, blur: 18, y: 9).padding(14)
    }
}

// ───── Out of the app ─────
@MainActor func topController() -> UIViewController? { var c = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController; while let n = c?.presentedViewController { c = n }; return c }
@MainActor func share(_ text: String) { guard let top = topController() else { return }; let a = UIActivityViewController(activityItems: [text], applicationActivities: nil); a.popoverPresentationController?.sourceView = top.view; a.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1); top.present(a, animated: true) }
@MainActor func copyText(_ t: String) { UIPasteboard.general.string = t; Store.shared.tell("نُسخت الرسالة.") }
@MainActor func whatsapp(_ phone: String, _ text: String = "") {
    var p = phone.filter { $0.isNumber || $0 == "+" }; if p.hasPrefix("+") { p.removeFirst() } else if p.hasPrefix("00") { p.removeFirst(2) } else if p.hasPrefix("0") { p = "962" + p.dropFirst() }
    var u = URLComponents(string: "https://wa.me/" + p); if !text.isEmpty { u?.queryItems = [URLQueryItem(name: "text", value: text)] }; if let x = u?.url { UIApplication.shared.open(x) }
}
