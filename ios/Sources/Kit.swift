import SwiftUI
import UIKit

// ───── The logo's two colours, exactly, on pale lavender ground ─────
private func hex(_ v: UInt32) -> Color { Color(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255) }
let Purple = hex(0x4A3E97), Green = hex(0x5FAA43), Wash = hex(0xE9F5E3), Tint = hex(0xF1EFFA), Tint2 = hex(0xE4E0F4), Ground = hex(0xF6F5FB), Hair = hex(0xECE9F5)
let PurpleFill = LinearGradient(colors: [hex(0x5B4DB3), Purple], startPoint: .top, endPoint: .bottom)
let GreenFill = LinearGradient(colors: [hex(0x6DB953), Green], startPoint: .top, endPoint: .bottom)
let DeepFill = LinearGradient(colors: [hex(0x5F51B8), Purple, hex(0x41358A)], startPoint: .topLeading, endPoint: .bottomTrailing)
let HeroFill = LinearGradient(colors: [.white, hex(0xF5F3FC), Wash], startPoint: .topLeading, endPoint: .bottomTrailing)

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

// ───── Icons: the site's own drawings ─────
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
    for c in ICONS[name] ?? "" { if "MLCZ".contains(c) { run(); op = c } else if c == " " || c == "," { number() } else { num.append(c) } }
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

func buzz() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
private struct Press: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.scaleEffect(c.isPressed ? 0.97 : 1).animation(.spring(duration: 0.25, bounce: 0.35), value: c.isPressed) } }

enum Look { case main, go, soft, light, line }
struct Btn: View {
    let text: String, look: Look, icon: String, wide: Bool, small: Bool, on: Bool, act: () -> Void
    init(_ text: String, _ look: Look = .main, icon: String = "", wide: Bool = true, small: Bool = false, on: Bool = true, act: @escaping () -> Void) { self.text = text; self.look = look; self.icon = icon; self.wide = wide; self.small = small; self.on = on; self.act = act }
    private var filled: Bool { on && (look == .main || look == .go) }
    private var fill: AnyShapeStyle { if !on { return AnyShapeStyle(Tint) }; switch look { case .main: return AnyShapeStyle(PurpleFill); case .go: return AnyShapeStyle(GreenFill); case .soft: return AnyShapeStyle(Tint); default: return AnyShapeStyle(Color.white) } }
    var body: some View {
        let ink: Color = filled ? .white : Purple, shape = RoundedRectangle(cornerRadius: small ? 14 : 18, style: .continuous)
        Button { buzz(); act() } label: {
            HStack(spacing: 9) { if !icon.isEmpty { Icon(icon, small ? 18 : 21, ink) }; Txt(text, small ? .label : .medium, ink, center: true) }
                .padding(.horizontal, small ? 14 : 20).padding(.vertical, 8).frame(maxWidth: wide ? .infinity : nil, minHeight: small ? 44 : 54)
                .background { shape.fill(fill).shadow(color: filled ? (look == .go ? Green : Purple).opacity(0.28) : .clear, radius: 8, y: 6) }.overlay { if look == .line { shape.stroke(Hair, lineWidth: 1.5) } }.contentShape(shape)
        }.buttonStyle(Press()).disabled(!on)
    }
}
struct LinkBtn: View {
    let text: String, icon: String, color: Color, on: Bool, act: () -> Void
    init(_ text: String, _ icon: String = "", _ color: Color = Green, on: Bool = true, act: @escaping () -> Void) { self.text = text; self.icon = icon; self.color = color; self.on = on; self.act = act }
    var body: some View { Button(action: act) { HStack(spacing: 6) { if !icon.isEmpty { Icon(icon, 18, color) }; Txt(text, .label, color) }.frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(Press()).disabled(!on) }
}
struct Round: View {
    let icon: String, about: String, on: Bool, fill: Color, size: CGFloat, act: () -> Void
    init(_ icon: String, _ about: String, on: Bool = true, fill: Color = .white, size: CGFloat = 44, act: @escaping () -> Void) { self.icon = icon; self.about = about; self.on = on; self.fill = fill; self.size = size; self.act = act }
    var body: some View { Button { buzz(); act() } label: { Icon(icon, 21).frame(width: size, height: size).background(fill, in: Circle()).opacity(on ? 1 : 0.45) }.buttonStyle(Press()).disabled(!on).accessibilityLabel(about) }
}
struct Chip: View {
    let text: String, on: Bool, icon: String, act: () -> Void
    init(_ text: String, _ on: Bool = false, icon: String = "", act: @escaping () -> Void) { self.text = text; self.on = on; self.icon = icon; self.act = act }
    var body: some View {
        Button { buzz(); act() } label: { HStack(spacing: 7) { if !icon.isEmpty { Icon(icon, 17, on ? .white : Purple) }; Txt(text, .label, on ? .white : Purple) }.padding(.horizontal, 15).padding(.vertical, 8).frame(minHeight: 42).background(on ? Purple : .white, in: Capsule()).overlay { if !on { Capsule().stroke(Hair, lineWidth: 1.2) } } }
            .buttonStyle(Press()).animation(.easeOut(duration: 0.2), value: on).accessibilityAddTraits(on ? .isSelected : [])
    }
}
struct Pill: View {
    let text: String, fill: Color, color: Color, icon: String
    init(_ text: String, _ fill: Color = Tint, _ color: Color = Purple, icon: String = "") { self.text = text; self.fill = fill; self.color = color; self.icon = icon }
    var body: some View { HStack(spacing: 6) { if !icon.isEmpty { Icon(icon, 15, color) }; Txt(text, .tiny, color) }.padding(.horizontal, 11).padding(.vertical, 5).background(fill, in: Capsule()) }
}
struct Rate: View { let r: Int; init(_ r: Int) { self.r = r }; var body: some View { if let t = RATING[r] { Pill(t, r == 4 ? Wash : r == 3 ? Tint2 : Tint, r == 4 ? Green : Purple) } } }
struct Ava: View {
    let name: String, f: Bool, size: CGFloat
    init(_ name: String, _ f: Bool = false, _ size: CGFloat = 46) { self.name = name; self.f = f; self.size = size }
    var body: some View { Text(initial(name)).font(.custom("IBMPlexSansArabic-Bold", fixedSize: size * 0.4)).foregroundStyle(Purple).frame(width: size, height: size).background(LinearGradient(colors: f ? [hex(0xEEF8E8), hex(0xD7EDCA)] : [hex(0xEFEDFA), hex(0xE2DEF3)], startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle()).accessibilityHidden(true) }
}
struct Ico: View {
    let icon: String, green: Bool, size: CGFloat
    init(_ icon: String, _ green: Bool = false, _ size: CGFloat = 44) { self.icon = icon; self.green = green; self.size = size }
    var body: some View { Icon(icon, 22, green ? Green : Purple).frame(width: size, height: size).background(green ? Wash : Tint, in: RoundedRectangle(cornerRadius: 15, style: .continuous)) }
}

// ───── Cards ─────
struct Card<C: View>: View {
    let pad: CGFloat, content: C
    init(pad: CGFloat = 18, @ViewBuilder content: () -> C) { self.pad = pad; self.content = content() }
    var body: some View { VStack(alignment: .leading, spacing: 11) { content }.padding(pad).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(Purple).background { RoundedRectangle(cornerRadius: 26, style: .continuous).fill(.white).shadow(color: Purple.opacity(0.09), radius: 10, y: 6) } }
}
struct Hero<C: View>: View {
    let content: C
    init(@ViewBuilder content: () -> C) { self.content = content() }
    var body: some View { VStack(alignment: .leading, spacing: 13) { content }.padding(21).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(Purple).background { RoundedRectangle(cornerRadius: 30, style: .continuous).fill(HeroFill).shadow(color: Purple.opacity(0.12), radius: 14, y: 9) } }
}
/// The meeting's card, with circles of sound in its corner.
struct Deep<C: View>: View {
    let content: C
    init(@ViewBuilder content: () -> C) { self.content = content() }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        VStack(alignment: .leading, spacing: 12) { content }.padding(21).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(.white)
            .background { ZStack(alignment: .bottomTrailing) { Rectangle().fill(DeepFill); Rings() }.clipShape(shape).compositingGroup().shadow(color: Purple.opacity(0.3), radius: 14, y: 10) }
    }
}
private struct Rings: View { var body: some View { Canvas { c, s in for i in 1...6 { let r = CGFloat(i) * 34; c.stroke(Path(ellipseIn: CGRect(x: s.width - r, y: s.height - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.11 - Double(i) * 0.013)), lineWidth: 1.3) } }.allowsHitTesting(false).accessibilityHidden(true) } }

struct Head<E: View>: View {
    let title: String, sub: String, icon: String, green: Bool, end: E
    init(_ title: String, _ sub: String = "", _ icon: String = "", _ green: Bool = false, @ViewBuilder end: () -> E) { self.title = title; self.sub = sub; self.icon = icon; self.green = green; self.end = end() }
    var body: some View { HStack(spacing: 12) { if !icon.isEmpty { Ico(icon, green) }; VStack(alignment: .leading, spacing: 1) { Txt(title, .title); if !sub.isEmpty { Txt(sub, .caption) } }.frame(maxWidth: .infinity, alignment: .leading); end } }
}
extension Head where E == EmptyView { init(_ title: String, _ sub: String = "", _ icon: String = "", _ green: Bool = false) { self.init(title, sub, icon, green) { EmptyView() } } }
struct Line<E: View>: View {
    let title: String, sub: String, icon: String, green: Bool, ava: String, f: Bool, act: (() -> Void)?, end: E
    init(_ title: String, _ sub: String = "", _ icon: String = "", _ green: Bool = false, ava: String = "", f: Bool = false, act: (() -> Void)? = nil, @ViewBuilder end: () -> E) { self.title = title; self.sub = sub; self.icon = icon; self.green = green; self.ava = ava; self.f = f; self.act = act; self.end = end() }
    private var row: some View {
        HStack(spacing: 12) {
            if !ava.isEmpty { Ava(ava, f) } else if !icon.isEmpty { Ico(icon, green) }
            VStack(alignment: .leading, spacing: 1) { Txt(title, .medium); if !sub.isEmpty { Txt(sub, .caption) } }.frame(maxWidth: .infinity, alignment: .leading)
            end
        }.padding(.vertical, 7).frame(minHeight: 58).contentShape(Rectangle())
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
struct Note: View { let t: String; init(_ t: String) { self.t = t }; var body: some View { Txt(t, .large, Purple).padding(15).frame(maxWidth: .infinity, alignment: .leading).background(Wash, in: UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: 6, topTrailingRadius: 20, style: .continuous)) } }
struct Warn: View {
    let t: String, icon: String
    init(_ t: String, _ icon: String = "") { self.t = t; self.icon = icon }
    var body: some View { HStack(alignment: .top, spacing: 10) { if !icon.isEmpty { Icon(icon, 19) }; Txt(t, .body, Purple) }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(Tint, in: RoundedRectangle(cornerRadius: 18, style: .continuous)) }
}
struct Nothing: View {
    let icon: String, title: String, sub: String
    init(_ icon: String, _ title: String, _ sub: String = "") { self.icon = icon; self.title = title; self.sub = sub }
    var body: some View { VStack(spacing: 8) { Icon(icon, 30, Green).frame(width: 66, height: 66).background(Wash, in: Circle()); Txt(title, .title, center: true); if !sub.isEmpty { Txt(sub, center: true) } }.padding(.vertical, 14).frame(maxWidth: .infinity) }
}
struct Meter: View {
    let v: Double, green: Bool
    init(_ v: Double, green: Bool = true) { self.v = v.isFinite ? min(1, max(0, v)) : 0; self.green = green }
    var body: some View { GeometryReader { b in ZStack(alignment: .leading) { Capsule().fill(Tint); Capsule().fill(green ? GreenFill : PurpleFill).frame(width: b.size.width * v) } }.frame(height: 8).animation(.easeOut(duration: 0.5), value: v).accessibilityElement().accessibilityValue("\(ar(Int(v * 100)))٪") }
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
struct Side<C: View>: View { let content: C; init(@ViewBuilder content: () -> C) { self.content = content() }; var body: some View { ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { content }.padding(.vertical, 2) }.scrollClipDisabled() } }
struct Seg<X: Hashable>: View {
    let list: [(X, String)], value: X, pick: (X) -> Void
    init(_ list: [(X, String)], _ value: X, pick: @escaping (X) -> Void) { self.list = list; self.value = value; self.pick = pick }
    var body: some View {
        HStack(spacing: 3) {
            ForEach(list, id: \.0) { k, t in
                Button { buzz(); pick(k) } label: { Txt(t, .label, Purple, center: true, lines: 1).minimumScaleFactor(0.7).padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 42).background(k == value ? .white : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityAddTraits(k == value ? .isSelected : [])
            }
        }.padding(4).background(Tint, in: RoundedRectangle(cornerRadius: 18, style: .continuous)).animation(.easeOut(duration: 0.2), value: value)
    }
}
struct Tiles<X: Hashable>: View {
    let list: [(X, String)], cols: Int, on: (X) -> Bool, pick: (X) -> Void
    init(_ list: [(X, String)], _ cols: Int, on: @escaping (X) -> Bool, pick: @escaping (X) -> Void) { self.list = list; self.cols = cols; self.on = on; self.pick = pick }
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: max(1, cols)), spacing: 8) {
            ForEach(list, id: \.0) { k, t in
                let sel = on(k)
                Button { buzz(); pick(k) } label: { Txt(t, .label, sel ? .white : Purple, center: true).padding(8).frame(maxWidth: .infinity, minHeight: 52).background(sel ? Purple : Tint, in: RoundedRectangle(cornerRadius: 18, style: .continuous)) }
                    .buttonStyle(Press()).accessibilityAddTraits(sel ? .isSelected : [])
            }
        }
    }
}
struct Switch: View {
    let title: String, sub: String, on: Bool, enabled: Bool, set: (Bool) -> Void
    init(_ title: String, _ sub: String = "", on: Bool, enabled: Bool = true, set: @escaping (Bool) -> Void) { self.title = title; self.sub = sub; self.on = on; self.enabled = enabled; self.set = set }
    var body: some View { Toggle(isOn: Binding(get: { on }, set: { set($0) })) { VStack(alignment: .leading, spacing: 1) { Txt(title, .medium); if !sub.isEmpty { Txt(sub, .caption) } } }.tint(Green).disabled(!enabled).frame(minHeight: 54) }
}
struct Check: View {
    let title: String, sub: String, on: Bool, set: (Bool) -> Void
    init(_ title: String, _ sub: String = "", on: Bool, set: @escaping (Bool) -> Void) { self.title = title; self.sub = sub; self.on = on; self.set = set }
    var body: some View {
        Button { buzz(); set(!on) } label: {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(on ? Green : Tint).frame(width: 28, height: 28).overlay { if on { Icon("check", 18, .white, weight: 2.8) } }
                VStack(alignment: .leading, spacing: 1) { Txt(title, .medium); if !sub.isEmpty { Txt(sub, .caption) } }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(minHeight: 50).contentShape(Rectangle())
        }.buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
    }
}

// ───── Asking for words, days and hours ─────
struct Field: View {
    let label: String, max: Int, lines: Int, type: UIKeyboardType, ltr: Bool, secure: Bool
    @Binding var text: String
    @State private var show = false
    @FocusState private var focused: Bool
    init(_ label: String, _ text: Binding<String>, max: Int = 200, lines: Int = 1, type: UIKeyboardType = .default, ltr: Bool = false, secure: Bool = false) { self.label = label; _text = text; self.max = max; self.lines = lines; self.type = type; self.ltr = ltr; self.secure = secure }
    @ViewBuilder private var input: some View { if secure && !show { SecureField("", text: $text) } else if lines > 1 { TextField("", text: $text, axis: .vertical).lineLimit(lines...(lines + 6)) } else { TextField("", text: $text) } }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Txt(label, .small, Purple)
            HStack { input.font(TS.large.font).foregroundStyle(Purple).keyboardType(type).textInputAutocapitalization(.never).autocorrectionDisabled(ltr || secure).focused($focused).environment(\.layoutDirection, ltr ? .leftToRight : .rightToLeft).accessibilityLabel(label)
                if secure { Button { show.toggle() } label: { Icon(show ? "eye-off" : "eye", 21).frame(width: 34, height: 34) }.buttonStyle(.plain).accessibilityLabel("إظهار كلمة المرور") } }
                .padding(.horizontal, 15).padding(.vertical, 12).frame(minHeight: 54).background(focused ? .white : Tint, in: RoundedRectangle(cornerRadius: 18, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(focused ? hex(0xB8B0E3) : .clear, lineWidth: 1.5) }.contentShape(Rectangle()).onTapGesture { focused = true }
        }.onChange(of: text) { _, v in if v.count > max { text = String(v.prefix(max)) } }
    }
}
private struct Boxed<C: View>: View { let label: String, content: C; init(_ label: String, @ViewBuilder content: () -> C) { self.label = label; self.content = content() }; var body: some View { VStack(alignment: .leading, spacing: 6) { Txt(label, .small, Purple, lines: 1); content.padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).background(Tint, in: RoundedRectangle(cornerRadius: 18, style: .continuous)) } } }
struct Pick<X: Hashable>: View {
    let label: String, list: [(X, String)], value: X, pick: (X) -> Void
    init(_ label: String, _ list: [(X, String)], _ value: X, pick: @escaping (X) -> Void) { self.label = label; self.list = list; self.value = value; self.pick = pick }
    var body: some View {
        Boxed(label) {
            Menu { Picker(label, selection: Binding(get: { value }, set: { pick($0) })) { ForEach(list, id: \.0) { k, t in Text(t).tag(k) } } } label: { HStack { Txt(list.first { $0.0 == value }?.1 ?? "اختر", .medium, Purple, lines: 1).frame(maxWidth: .infinity, alignment: .leading); Icon("down", 16) }.contentShape(Rectangle()) }
        }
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
    let title: String, sub: String, content: C
    init(_ title: String, _ sub: String = "", @ViewBuilder content: () -> C) { self.title = title; self.sub = sub; self.content = content() }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) { VStack(alignment: .leading, spacing: 2) { Txt(title, .headline); if !sub.isEmpty { Txt(sub) } }.frame(maxWidth: .infinity, alignment: .leading); Round("close", "إغلاق", fill: Tint, size: 38) { dismiss() } }
                content
            }.padding(18).padding(.top, 8).foregroundStyle(Purple)
        }.scrollDismissesKeyboard(.interactively).background(.white).overlay(alignment: .bottom) { ToastView() }
            .environment(\.layoutDirection, .rightToLeft).presentationDetents([.medium, .large]).presentationDragIndicator(.visible).presentationCornerRadius(30)
    }
}
struct Load<C: View>: View {
    let url: String, every: Double, content: (J) -> C
    @State private var turn = 0
    @Environment(\.scenePhase) private var phase
    init(_ url: String, every: Double = 0, @ViewBuilder content: @escaping (J) -> C) { self.url = url; self.every = every; self.content = content }
    var body: some View {
        Group { if let d = Store.shared.kept(url) { content(d) } else if let e = Store.shared.errors[url] { Card { Nothing("refresh", say(e)); Btn("أعد المحاولة", .soft) { turn += 1 } } } else { ProgressView().tint(Purple).controlSize(.large).frame(maxWidth: .infinity, minHeight: 170) } }
            .task(id: "\(url)\(turn)") { await Store.shared.load(url); while every > 0 && !Task.isCancelled { try? await Task.sleep(for: .seconds(every)); if Task.isCancelled { return }; if UIApplication.shared.applicationState == .active { await Store.shared.load(url) } } }
            .onChange(of: phase) { old, new in if new == .active && old != .active { turn += 1 } }
    }
}
struct Page<C: View>: View {
    let urls: [String], content: C
    init(_ urls: String..., @ViewBuilder content: () -> C) { self.urls = urls; self.content = content() }
    var body: some View { ScrollView { VStack(alignment: .leading, spacing: 14) { content }.padding(14).padding(.bottom, 20).frame(maxWidth: 720).frame(maxWidth: .infinity) }.scrollDismissesKeyboard(.interactively).background(Ground).foregroundStyle(Purple).refreshable { for u in urls { await Store.shared.load(u) } } }
}
struct Asking: Identifiable { let id = UUID(); let title, text, yes: String; let act: () -> Void; init(_ title: String, _ text: String, _ yes: String, _ act: @escaping () -> Void) { self.title = title; self.text = text; self.yes = yes; self.act = act } }
extension View {
    func ask(_ a: Binding<Asking?>) -> some View { alert(a.wrappedValue?.title ?? "", isPresented: Binding(get: { a.wrappedValue != nil }, set: { if !$0 { a.wrappedValue = nil } }), presenting: a.wrappedValue) { x in Button(x.yes, role: .destructive) { x.act() }; Button("رجوع", role: .cancel) {} } message: { Text($0.text) } }
}
struct ToastView: View {
    var body: some View {
        let s = Store.shared
        ZStack { if !s.toast.isEmpty { HStack(spacing: 11) { Icon(s.warn ? "bell-off" : "check", 19, .white, weight: 2.4); Txt(s.toast, .medium, .white) }.padding(.horizontal, 16).padding(.vertical, 13).background(Purple, in: RoundedRectangle(cornerRadius: 20, style: .continuous)).shadow(color: Purple.opacity(0.35), radius: 14, y: 8).padding(14).transition(.move(edge: .bottom).combined(with: .opacity)).onTapGesture { s.toast = "" } } }.animation(.spring(duration: 0.35), value: s.toast)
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
