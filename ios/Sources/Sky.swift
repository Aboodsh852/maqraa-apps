import SwiftUI
import UIKit

// ───── «سماءٌ وصفحة»: a home is a sky that says what is now, and a white page that rises over it with everything else ─────
func rgbOf(_ v: UInt32, _ a: Double = 1) -> Color {
    let r: Double = Double(v >> 16 & 255) / 255, g: Double = Double(v >> 8 & 255) / 255, b: Double = Double(v & 255) / 255
    return Color(.sRGB, red: r, green: g, blue: b, opacity: a)
}
/// One colour by day and another by night, like the rest of the app's.
func dual(_ day: UInt32, _ night: UInt32) -> Color {
    let a = UIColor(rgbOf(day)), b = UIColor(rgbOf(night))
    return Color(uiColor: UIColor(dynamicProvider: { (t: UITraitCollection) -> UIColor in t.userInterfaceStyle == .dark ? b : a }))
}
/// The page itself, and its foot under the floating bar. By night it is deeper than a card.
let SheetPaper: Color = dual(0xFFFFFF, 0x1A1440), SheetFoot: Color = dual(0xF6F3FE, 0x140F2E)
/// The voice's tick when it is lit, what is written on something done, and the shadow of what floats.
let LitTick: Color = dual(0x78C45C, 0x86CE68), OnDone: Color = dual(0xFFFFFF, 0x140F2E), Below: Color = dual(0x4A3E97, 0x040212)

enum Plex: String { case regular = "IBMPlexSansArabic-Regular", medium = "IBMPlexSansArabic-Medium", semibold = "IBMPlexSansArabic-SemiBold", bold = "IBMPlexSansArabic-Bold" }
/// Words of any size in the app's own letters. They grow with the phone's text.
struct Words: View {
    let t: String, size: CGFloat, face: Plex, color: Color, lines: Int?, center: Bool
    init(_ t: String, _ size: CGFloat, _ face: Plex = .medium, _ color: Color = Purple, lines: Int? = nil, center: Bool = false) { self.t = t; self.size = size; self.face = face; self.color = color; self.lines = lines; self.center = center }
    private var like: Font.TextStyle { size >= 28 ? .largeTitle : size >= 22 ? .title2 : size >= 18 ? .title3 : size >= 15 ? .body : .footnote }
    var body: some View {
        Text(t).font(.custom(face.rawValue, size: size, relativeTo: like)).foregroundStyle(color).lineLimit(lines).multilineTextAlignment(center ? .center : .leading).fixedSize(horizontal: false, vertical: lines == nil)
    }
}
/// How wide a line is when it is written: the sky is measured before it is drawn, so nothing in it jumps.
func wideOf(_ t: String, _ face: Plex, _ size: CGFloat) -> CGFloat {
    guard let f = UIFont(name: face.rawValue, size: size) else { return CGFloat(t.count) * size * 0.5 }
    return ceil((t as NSString).size(withAttributes: [.font: f]).width)
}
extension View {
    /// The line takes the height the drawing gives it. These letters ask for one and a half times their size, and are never made smaller for that.
    func seated(_ high: CGFloat) -> some View { fixedSize(horizontal: false, vertical: true).frame(height: high) }
}
/// What is pressed gives way a little.
struct Sunk: ButtonStyle {
    var to: CGFloat = 0.95
    func makeBody(configuration c: Configuration) -> some View { c.label.scaleEffect(c.isPressed ? to : 1).animation(.spring(response: 0.24, dampingFraction: 0.6), value: c.isPressed) }
}

/// The sky follows the phone's clock within the violet family. Only its colour changes: nothing said is tied to the hour.
enum SkyHour: String {
    case dawn, day, dusk, night
    static func now(_ dark: Bool) -> SkyHour {
        if dark { return .night }
        if let x = SkyHour(rawValue: Studio.look("MQ_HOUR")) { return x }
        let c: DateComponents = Calendar.current.dateComponents([.hour, .minute], from: Date()), m: Int = (c.hour ?? 12) * 60 + (c.minute ?? 0)
        if m >= 270 && m < 420 { return .dawn }
        return m >= 420 && m < 990 ? .day : .dusk
    }
    private var inks: [UInt32] {
        switch self {
        case .dawn: return [0x3D3285, 0x5647AC, 0x6A5BBD, 0xA092EA, 0xD2C9F8, 0xE6DEFD, 0xFBF9FF]
        case .day: return [0x4F41A5, 0x5A4BB6, 0x6E60C4, 0xA497EA, 0xCCC3F6, 0xDCD4FB, 0xF2EEFE]
        case .dusk: return [0x35296F, 0x4A3E97, 0x5D51AA, 0x9285DD, 0xC1B7F0, 0xD3CAF8, 0xEBE6FD]
        case .night: return [0x0E0A22, 0x1A1440, 0x1F1849, 0x2C2362, 0x3D327F, 0x43388A, 0x5648A4]
        }
    }
    /// The step at .47 keeps the light from beginning with a line. `hold`: how far the deep colour lasts, so that white words always stand on it.
    func stops(_ hold: CGFloat) -> [Gradient.Stop] {
        let at: [CGFloat] = [0, 0.36, 0.47, 0.64, 0.77, 0.88, 1], l: [UInt32] = inks
        var out: [Gradient.Stop] = []
        for i in 0..<7 {
            var x: CGFloat = at[i]
            if i > 0 { x = hold + (x - 0.36) / 0.64 * (1 - hold) }
            out.append(Gradient.Stop(color: rgbOf(l[i]), location: min(1, max(0, x))))
        }
        return out
    }
    /// The same light in its upper part alone, cut there and not squeezed: what a low sky shows, for white words stand on all of it. `part`: how much of it, from the top.
    func upper(_ part: CGFloat) -> [Gradient.Stop] {
        let at: [CGFloat] = [0, 0.36, 0.47, 0.64, 0.77, 0.88, 1], l: [UInt32] = inks, end: CGFloat = min(1, max(0.1, part))
        var out: [Gradient.Stop] = [Gradient.Stop(color: rgbOf(l[0]), location: 0)]
        for i in 1..<7 {
            if at[i] < end { out.append(Gradient.Stop(color: rgbOf(l[i]), location: at[i] / end)); continue }
            let t: CGFloat = (end - at[i - 1]) / (at[i] - at[i - 1])
            out.append(Gradient.Stop(color: inkBetween(l[i - 1], l[i], Double(t)), location: 1))
            break
        }
        return out
    }
    /// The bright disc, from its top down.
    var disc: [Gradient.Stop] {
        let a: Double, b: Double
        switch self { case .dawn: a = 0.97; b = 0.83; case .day: a = 0.96; b = 0.83; case .dusk: a = 0.94; b = 0.81; case .night: a = 0.16; b = 0.14 }
        return [Gradient.Stop(color: .white.opacity(a), location: 0), Gradient.Stop(color: .white.opacity(b), location: 0.55), Gradient.Stop(color: .white.opacity(0), location: 1)]
    }
    var halos: [Double] { self == .night ? [0.045, 0.035, 0.03] : [0.08, 0.06, 0.05] }
}

private func inkBetween(_ a: UInt32, _ b: UInt32, _ t: Double) -> Color {
    func part(_ at: UInt32) -> Double {
        let x: Double = Double((a >> at) & 255), y: Double = Double((b >> at) & 255)
        return (x + (y - x) * t) / 255
    }
    return Color(.sRGB, red: part(16), green: part(8), blue: part(0), opacity: 1)
}
/// One curve is at once the sky's edge and the page's shoulders.
struct Seam: Shape {
    let d: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w: CGFloat = r.width, h: CGFloat = r.height
        p.move(to: CGPoint(x: 0, y: d))
        p.addCurve(to: CGPoint(x: w / 2, y: 0), control1: CGPoint(x: 0.03 * w, y: 0.42 * d), control2: CGPoint(x: 0.2 * w, y: 0))
        p.addCurve(to: CGPoint(x: w, y: d), control1: CGPoint(x: 0.8 * w, y: 0), control2: CGPoint(x: 0.97 * w, y: 0.42 * d))
        p.addLine(to: CGPoint(x: w, y: h)); p.addLine(to: CGPoint(x: 0, y: h)); p.closeSubpath()
        return p
    }
}
/// The page: white at its head, the app's pale ground at its foot. Its shadow falls upward, from a short piece of it, so that scrolling stays light.
struct SheetBack: View {
    @Environment(\.colorScheme) private var scheme
    let d: CGFloat
    private var night: Bool { scheme == .dark }
    var body: some View {
        GeometryReader { b in
            let foot: CGFloat = 700 / max(700, b.size.height)
            let fill = LinearGradient(stops: [.init(color: SheetPaper, location: 0), .init(color: SheetPaper, location: 0.35), .init(color: SheetFoot, location: 1)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: foot))
            ZStack(alignment: .top) {
                Seam(d: d).fill(SheetPaper).frame(height: d + 40).shadow(color: rgbOf(night ? 0x040212 : 0x4A3E97, night ? 0.5 : 0.24), radius: night ? 15 : 11, y: night ? -12 : -8)
                Seam(d: d).fill(fill)
            }
        }.accessibilityHidden(true)
    }
}

// ───── What the sky says ─────
struct Figure: Equatable, Identifiable { let n: String, t: String; var id: String { t } }
/// The manager's day: of the whole ring, how much is over and how much goes on now.
struct DayRound: Equatable { var n = "", under = "", done: Double = 0, live: Double = 0, three: [Figure] = [] }
enum SkyMid: Equatable {
    case none
    /// One word alone: «الآن», «قريبًا».
    case word(String)
    /// «بعد», a number, and what it counts.
    case count(String, String, String)
    /// «موعده», a time, «مساءً».
    case clock(String, String, String)
    case round(DayRound)
}
/// One sentence, the line under it, what stands inside the arc, and the one thing to do.
struct SkySay {
    var line = "", sub = ""
    /// The line under the sentence in fewer words, for when a link stands beside it and there is no room for the whole.
    var brief = ""
    /// The small title of the bar once the sky is scrolled away; the sentence itself when nothing is given.
    var title = ""
    var mid = SkyMid.none
    /// The scene in words, for whoever hears the screen instead of seeing it.
    var seen = ""
    var host = true, guest = true, rugs = Rug.both
    /// The other one is waiting: his voice comes along the arc.
    var calls = false
    var link = "", linkIcon = ""
    var go = "", icon = "play"
    /// The button breathes: the meeting is open.
    var live = false
    /// More than one sheikh: the line under the sentence opens the list of them.
    var many = false
    /// The meeting the button opens.
    var meet = ""
    var hint = ""
    /// Nothing is known yet.
    var busy = false
    var act: () -> Void = {}
    var open: (() -> Void)?
    var ease: (() -> Void)?
    var turn: (() -> Void)?
}

/// Every measure of the sky, from the window and from what is written in it.
struct SkyPlan: Equatable {
    var W: CGFloat = 390, H: CGFloat = 844, T: CGFloat = 47, B: CGFloat = 34
    var small = false, wide = false
    /// Over one and a half: the scene leaves the sky, and what stood side by side stands in rows.
    var big = false
    var grow: CGFloat = 1
    var side: CGFloat = 18, barTop: CGFloat = 49, barHigh: CGFloat = 46
    var top: CGFloat = 97, title: CGFloat = 32, lines = 1, titleHigh: CGFloat = 42
    var sub: CGFloat = 16, subHigh: CGFloat = 24, linkHigh: CGFloat = 0
    /// What is written under the sentence, and whether the link stands beside it on the same line.
    var under = "", beside = false
    var scene = true
    var sy: CGFloat = 169, sw: CGFloat = 344
    /// The manager's ring instead of a scene.
    var round = false
    var cy: CGFloat = 251, R: CGFloat = 99, disc: CGFloat = 84, threeTop: CGFloat = 359
    /// The peak of the seam, and its depth.
    var S: CGFloat = 448, D: CGFloat = 42
    var k: CGFloat { sw / 1100 }
    /// How far the words reach, of the whole sky.
    var hold: CGFloat {
        let three: CGFloat = !scene && round ? 14 + 48 * grow : 0, end: CGFloat = top + titleHigh + subHigh + linkHigh + three
        return min(0.86, max(0.36, end / (S + D) - (scene ? 0.04 : 0)))
    }
    /// What is free over the sentence, up to the greeting, and under its words, down to the strokes of the arc or the ring.
    private var free: CGFloat { max(8, top - 2 - (barTop + barHigh / 2 + 10 * min(grow, 1.3))) }
    private var below: CGFloat {
        if !scene { return 40 }
        let foot: CGFloat = top + titleHigh + subHigh + linkHigh - 4, art: CGFloat = round ? cy - R - 8 : sy + 20 * k
        return max(6, art - foot)
    }
    /// The words climb slower than the scene, which climbs at half the page's way: so much slower, that they are gone just before they would touch the greeting, or the arc would touch them. When nothing may move by itself they go with the page, and are gone all the sooner.
    func climb(_ calm: Bool) -> CGFloat { calm ? 1 : 0.5 * free / (free + below) }
    /// How far the page has rolled when they are gone.
    func fade(_ calm: Bool) -> CGFloat { calm ? free : min(90, 2 * (free + below)) }
    /// The width of what is written on the page; two columns when the window is wide.
    var col: CGFloat = 342, columns = false
    /// Where the floating bar begins, and how much the foot of the page leaves for it.
    var dock: CGFloat { H - max(8, B - 6) - 70 }
    /// The highest that stands over the page at its foot: the bar, or the player above it.
    @MainActor var over: CGFloat { dock - (Recite.shared.mini ? 74 : 0) }
    var foot: CGFloat { H - dock + 52 }

    static func growth(_ t: DynamicTypeSize) -> CGFloat {
        switch t {
        case .xSmall: return 0.88
        case .small: return 0.92
        case .medium: return 0.96
        case .large: return 1
        case .xLarge: return 1.1
        case .xxLarge: return 1.2
        case .xxxLarge: return 1.3
        case .accessibility1: return 1.5
        case .accessibility2: return 1.7
        default: return 1.9
        }
    }
    static func of(_ z: CGSize, _ safe: EdgeInsets, _ type: DynamicTypeSize, _ say: SkySay) -> SkyPlan {
        var p = SkyPlan()
        p.W = max(280, z.width); p.T = safe.top; p.B = safe.bottom; p.H = max(320, z.height + safe.top + safe.bottom)
        p.wide = p.W >= 600; p.small = !p.wide && p.H < 700
        p.grow = growth(type); p.big = type.isAccessibilitySize
        p.side = p.wide ? 32 : p.small ? 16 : 18; p.barTop = p.T + (p.wide ? 8 : 2); p.barHigh = p.small ? 44 : 46
        if case .round = say.mid { p.round = true }
        p.page(); p.words(say)
        if p.big || p.H < 480 {
            let end: CGFloat = p.top + p.titleHigh + p.subHigh + p.linkHigh, three: CGFloat = p.round ? 78 * p.grow : 0
            p.scene = false; p.S = end + three + 53
        }
        else if p.round { p.circle() } else { p.seats() }
        return p
    }
    private mutating func page() {
        if W >= 720 { columns = true; col = min(400, (W - 60) / 2) } else { col = W >= 600 ? min(480, W - 48) : W - 48 }
        if W <= 360 || (H < 700 && !wide) { D = 0.1 * W } else if W <= 430 { D = 0.108 * W } else if W >= 1000 { D = 64 } else { D = min(64, 46.4 + (W - 430) * 0.045) }
        if H < 480 { D = 24 }
    }
    /// A sentence wider than the screen shrinks a little, then takes two lines.
    private mutating func words(_ say: SkySay) {
        let base: CGFloat = wide ? 40 : small ? 27 : 32, room: CGFloat = W - 48
        top = T + (wide ? 68 : small ? 51 : 50); title = base * grow
        let long: CGFloat = wideOf(say.line, .bold, title)
        if long > room { title = max(title * 0.81, title * room / long * 0.985) }
        let now: CGFloat = long * title / (base * grow)
        lines = now > room ? min(3, Int((now * 1.08 / room).rounded(.up))) : 1
        titleHigh = lines == 1 ? title * 1.3125 : title * 1.5 * CGFloat(lines)
        sub = (wide ? 19 : small ? 14.5 : 16) * grow
        second(say, room)
    }
    /// The size of the link's own words.
    var linkSize: CGFloat { (wide ? 15 : 13) * grow }
    /// The line under the sentence. A link stands beside it when both have room; if not, its shorter form does; and if even that has none, the link stands alone.
    private mutating func second(_ say: SkySay, _ room: CGFloat) {
        let one: CGFloat = sub * 1.5 + 1, mark: CGFloat = say.many ? 24 : 0
        under = say.sub
        if say.busy { subHigh = round ? 0 : one; return } // the scene stands where it will stand when the answer comes
        if !say.link.isEmpty {
            let left: CGFloat = room - 16 - wideOf(say.link, .semibold, linkSize) - linkSize * 1.15 - 6
            let short: [String] = [say.sub, say.brief].filter { !$0.isEmpty }
            let fits: String? = short.first { wideOf($0, .medium, sub) + mark <= left }
            if let fits { under = fits; beside = true } else if !big && !say.many { under = ""; beside = true }
            if beside { subHigh = one; return }
            linkHigh = 20 * grow // very large words: one under the other
        }
        let across: CGFloat = under.isEmpty ? 0 : wideOf(under, .medium, sub) + mark
        subHigh = under.isEmpty ? 0 : across > room ? one * min(3, (across * 1.08 / room).rounded(.up)) : one
    }
    /// The two and their arc take what the words leave them, so that the seam keeps its place.
    private mutating func seats() {
        let foot: CGFloat = wide ? 74 : small ? 39 : 45, gap: CGFloat = wide ? 11 : small ? 2 : 5
        let least: CGFloat = small ? 230 : 250, most: CGFloat = wide ? 440 : min(W - 46, 384)
        let aim: CGFloat = (wide ? 0.6 : small ? 0.55 : 0.53) * H
        sy = top + titleHigh + subHigh + linkHigh + gap; sw = min(most, max(least, (aim - sy - foot) / 0.66)); S = sy + 726 * k + foot
    }
    private mutating func circle() {
        let more: CGFloat = max(0, titleHigh - (wide ? 52 : small ? 34 : 42)) + subHigh
        let at: CGFloat = wide ? 262 : small ? 168 : 204, three: CGFloat = wide ? 418 : small ? 248 : 312, seam: CGFloat = wide ? 520 : small ? 325 : 398
        R = wide ? 130 : small ? 74 : 99; disc = wide ? 110 : small ? 62 : 84
        cy = T + at + more; threeTop = T + three + more; S = T + seam + more + max(0, grow - 1) * 46
    }
}

// ───── How far the page was pushed, told only to those who need it ─────
@MainActor @Observable final class Slide {
    /// How far the page is pulled down past its rest.
    private(set) var pull: CGFloat = 0
    /// 0 the greeting, 1 the small title.
    private(set) var turn: CGFloat = 0
    /// 0 the sky under the bar, 1 the page.
    private(set) var paper: CGFloat = 0
    private(set) var solid = false
    /// The words of the sky are gone; then the greeting gives way; then the scene is gone.
    private(set) var mute = false
    private(set) var far = false
    private(set) var gone = false
    /// The sky's button is still in sight.
    private(set) var button = true
    /// Pulled past ninety: ask again.
    private(set) var pulls = 0
    @ObservationIgnored private var ready = true
    func put(_ y: CGFloat, _ p: SkyPlan, _ calm: Bool) {
        let s: CGFloat = max(0, y), up: CGFloat = max(0, -y), edge: CGFloat = max(20, p.S - p.T - 60), from: CGFloat = min(120, max(8, edge - 70))
        let t: CGFloat = min(1, max(0, (s - from) / 60)), q: CGFloat = min(1, max(0, (s - edge) / 24))
        if up != pull { pull = up }
        if t != turn { turn = t }
        if q != paper { paper = q }
        let a: Bool = q > 0.5, b: Bool = s > from, c: Bool = s >= 200, d: Bool = s < p.S + 29 - p.T - p.barHigh
        if a != solid { solid = a }
        let m: Bool = s >= p.fade(calm)
        if m != mute { mute = m }
        if b != far { far = b }
        if c != gone { gone = c }
        if d != button { button = d }
        if up > 90 && ready { ready = false; pulls += 1 } else if up < 8 && !ready { ready = true }
    }
}
/// What the rest of the app must know of the home: the floating bar keeps quiet while the sky's button speaks, and the clock above is light over the sky.
@MainActor @Observable final class Sight {
    static let shared = Sight()
    var button = true
    var meet = ""
    var light = true
    /// A sky somewhere else than at home: the end of a challenge.
    var elsewhere = false
    /// The low skies of the inner pages, each by its address: is it still under the clock?
    private(set) var skies: [String: Bool] = [:]
    /// The meeting whose button stands in the sky of this address now.
    private(set) var doors: [String: String] = [:]
    func sky(_ href: String, _ light: Bool, _ meet: String) {
        if skies[href] != light { skies[href] = light }
        let m: String = light ? meet : ""
        if doors[href, default: ""] != m { doors[href] = m }
    }
    /// His own tab touched once more: the page rolls back to its sky.
    var again = 0
    func say(_ button: Bool, _ meet: String, _ light: Bool) {
        if self.button != button { self.button = button }
        if self.meet != meet { self.meet = meet }
        if self.light != light { self.light = light }
    }
}
/// With the phone's own bar hidden, SwiftUI gives no say in the colour of the clock above: a clear window that takes no touch says it instead, only while it is needed.
@MainActor final class ClockInk {
    static let shared = ClockInk()
    private final class Bare: UIViewController {
        var style = UIStatusBarStyle.default
        override var preferredStatusBarStyle: UIStatusBarStyle { style }
    }
    private var window: UIWindow?
    private let bare = Bare()
    /// The window's place among what the phone shows now. It may be another than last time: the phone takes back the place of an app that slept long, and gives it a new one.
    private var scene: UIWindowScene? {
        let l: [UIWindowScene] = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return l.first { $0.activationState == .foregroundActive } ?? l.first { $0.activationState == .foregroundInactive } ?? l.first
    }
    /// Nothing: the app's own window decides, as on every other page.
    func set(_ style: UIStatusBarStyle?) {
        guard let style, let place = scene else { drop(); return }
        if window?.windowScene !== place { drop(); open(place) }
        bare.style = style
        if window?.isHidden == true { window?.isHidden = false }
        UIView.animate(withDuration: 0.2) { self.bare.setNeedsStatusBarAppearanceUpdate() }
    }
    private func open(_ place: UIWindowScene) {
        let w = UIWindow(windowScene: place)
        bare.view.backgroundColor = .clear; bare.view.isUserInteractionEnabled = false
        w.rootViewController = bare; w.backgroundColor = .clear; w.isUserInteractionEnabled = false; w.accessibilityElementsHidden = true
        w.windowLevel = .statusBar; window = w
    }
    /// It is let go altogether, not only hidden: nothing of it stays over another page.
    private func drop() {
        guard let w = window else { return }
        w.isHidden = true; w.rootViewController = nil; w.windowScene = nil; window = nil
        topController()?.setNeedsStatusBarAppearanceUpdate()
    }
}

// ───── Coming in, once for each opening of the app ─────
enum Entrance { nonisolated(unsafe) static var over = false }
/// It rises into its place, `after` so many seconds.
struct Arrive: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var low = !Entrance.over
    let after: Double, rise: CGFloat, time: Double
    init(after: Double = 0, rise: CGFloat = 16, time: Double = 0.46) { self.after = after; self.rise = rise; self.time = time }
    func body(content: Content) -> some View {
        content.opacity(low && !calm ? 0 : 1).offset(y: low && !calm ? rise : 0).onAppear { come() }
    }
    @MainActor private func come() {
        if !low { return }
        if calm { low = false; return }
        Task { @MainActor in withAnimation(Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: time).delay(after)) { low = false } }
    }
}
private struct Pop: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var low = !Entrance.over
    func body(content: Content) -> some View {
        content.scaleEffect(low && !calm ? 0.94 : 1).onAppear { if low { Task { @MainActor in withAnimation(.spring(response: 0.31, dampingFraction: 0.7).delay(0.24)) { low = false } } } }
    }
}
extension View {
    /// The sections of the page come one after another.
    func enter(_ i: Int) -> some View { modifier(Arrive(after: 0.3 + 0.048 * Double(i), rise: 18, time: 0.46)) }
}

// ───── The frame of the three homes ─────
struct HomeFrame<P: View>: View {
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var slide = Slide()
    @State private var asking = false
    let say: SkySay, hello: String, again: () async -> Void, page: (SkyPlan) -> P
    init(_ say: SkySay, hello: String, again: @escaping () async -> Void, @ViewBuilder page: @escaping (SkyPlan) -> P) { self.say = say; self.hello = hello; self.again = again; self.page = page }
    /// Read with every quarter of a minute, so that the colour turns with the hour while the screen is open.
    private var hour: SkyHour { _ = Store.shared.tick; return SkyHour.now(scheme == .dark) }
    var body: some View {
        GeometryReader { g in
            let p: SkyPlan = SkyPlan.of(g.size, g.safeAreaInsets, type, say)
            ZStack(alignment: .top) {
                SkyBack(p: p, hour: hour, slide: slide)
                scroll(p)
                SkyBar(p: p, hello: hello, title: say.title.isEmpty ? say.line : say.title, slide: slide).accessibilitySortPriority(9)
            }
            .frame(width: p.W, height: p.H, alignment: .top).ignoresSafeArea()
        }
        .onChange(of: slide.pulls) { ask() }
        .onChange(of: slide.button, initial: true) { tell() }.onChange(of: slide.solid) { tell() }.onChange(of: say.meet) { tell() }
        .task(id: say.busy) { if say.busy { return }; try? await Task.sleep(for: .seconds(1.8)); if !Task.isCancelled { Entrance.over = true } }
    }
    private func tell() { Sight.shared.say(slide.button, say.meet, !slide.solid) }
    private func ask() {
        if asking { return }
        asking = true; buzz()
        Task { let from: Int = nowMs(); await again(); try? await Task.sleep(for: .milliseconds(max(0, 1400 - nowMs() + from))); asking = false }
    }
    private func scroll(_ p: SkyPlan) -> some View {
        ScrollViewReader { r in
            ScrollView {
                VStack(spacing: 0) {
                    SkyFront(p: p, say: say, hour: hour, slide: slide, calls: asking || say.calls).frame(width: p.W, height: p.S, alignment: .top).id("top")
                    sheet(p)
                    if Studio.demo { Color.clear.frame(height: 1).id("end") }
                }
                .frame(width: p.W).background { meter(p) }
            }
            .scrollIndicators(.hidden).ignoresSafeArea(.container, edges: .vertical)
            .task { await pose(r) }
            .onChange(of: Sight.shared.again) { if Store.shared.here == "/app" { withAnimation(calm ? nil : .easeOut(duration: 0.35)) { r.scrollTo("top", anchor: .top) } } }
        }
    }
    private func meter(_ p: SkyPlan) -> some View {
        GeometryReader { b in
            Color.clear.onChange(of: b.frame(in: .scrollView(axis: .vertical)).minY, initial: true) { _, y in slide.put(-y, p, calm) }
                .onChange(of: p) { slide.put(-b.frame(in: .scrollView(axis: .vertical)).minY, p, calm) }
        }
    }
    private func sheet(_ p: SkyPlan) -> some View {
        let head: CGFloat = (p.columns ? 66 : 46) + max(0, p.grow - 1) * 34, foot: CGFloat = p.foot + (Recite.shared.mini ? 74 : 0)
        return page(p).padding(.top, head).padding(.bottom, foot).frame(width: p.columns ? p.col * 2 + 44 : p.col, alignment: .topLeading)
            .frame(width: p.W).frame(minHeight: max(0, p.H - p.S), alignment: .top)
            .background { SheetBack(d: p.D) }
            .overlay(alignment: .top) { ZStack { if !say.go.isEmpty { button(p) } }.alignmentGuide(.top) { (d: ViewDimensions) -> CGFloat in d.height / 2 } } // outside the «if», which does not hand its guide on: the button's middle stands on the seam
            .modifier(Arrive(after: 0.09, rise: 28, time: 0.52))
    }
    private func button(_ p: SkyPlan) -> some View {
        SeamBtn(say.go, say.icon, live: say.live, still: slide.gone, act: say.act).frame(maxWidth: p.W - 40).modifier(Pop()).accessibilitySortPriority(7)
    }
    /// The pictures GitHub takes of the page further down.
    private func pose(_ r: ScrollViewProxy) async {
        let to: String = Studio.look("MQ_DOWN"); if to.isEmpty { return }
        try? await Task.sleep(for: .seconds(5)); r.scrollTo(to, anchor: to == "end" ? .bottom : .top)
    }
}
struct SkyBack: View {
    let p: SkyPlan, hour: SkyHour, slide: Slide
    var body: some View {
        VStack(spacing: 0) {
            ZStack { LinearGradient(stops: hour.stops(p.hold), startPoint: .top, endPoint: .bottom).id(hour).transition(.opacity) }
                .animation(.easeInOut(duration: 1.2), value: hour).frame(height: p.S + p.D + slide.pull)
            SheetFoot
        }.frame(width: p.W, height: p.H, alignment: .top).clipped().accessibilityHidden(true)
    }
}
/// How far something that began at the top of the page has gone up with it, and what is left of it on the way.
private func gone(_ g: GeometryProxy) -> CGFloat { max(0, -g.frame(in: .scrollView(axis: .vertical)).minY) }
private func left(_ g: GeometryProxy, _ way: CGFloat) -> Double { Double(max(0, 1 - gone(g) / way)) }
/// All that stands in the sky. It goes up at half the page's speed, and fades.
private struct SkyFront: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    let p: SkyPlan, say: SkySay, hour: SkyHour, slide: Slide, calls: Bool
    private var night: Bool { hour == .night }
    private var ink: Color { night ? .white : Tones.ink }
    var body: some View {
        let slow: CGFloat = calm ? 0 : 0.5, held: CGFloat = 1 - p.climb(calm), way: CGFloat = p.fade(calm)
        ZStack(alignment: .top) {
            if p.scene { deep.modifier(Arrive()).visualEffect { c, g in c.offset(y: gone(g) * slow).opacity(left(g, 200)) } }
            words.visualEffect { c, g in c.offset(y: gone(g) * held).opacity(left(g, way)) }
            bell
            if !Studio.look("MQ_DOWN").isEmpty { marks }
        }
        .frame(width: p.W, height: p.S, alignment: .top)
    }
    // The light, the scene and what is written inside it
    private var deep: some View {
        ZStack(alignment: .top) {
            Halos(p: p, hour: hour)
            disc
            if p.round { DayRing(p: p, x: circle, night: night) }
            else { Seats(f: Store.shared.me?.f ?? false, calls ? .call : .rest, host: say.host, guest: say.guest, sky: true, rugs: say.rugs, stop: slide.gone).frame(width: p.sw).padding(.top, p.sy) }
            middle
        }
        .frame(width: p.W, height: p.S, alignment: .top).allowsHitTesting(false)
        .accessibilityElement(children: .ignore).accessibilityLabel(say.seen).accessibilityAddTraits(.isImage).accessibilityHidden(slide.far || say.seen.isEmpty || say.busy).accessibilitySortPriority(4)
    }
    private var circle: DayRound { if case .round(let x) = say.mid { return x }; return DayRound() }
    private var disc: some View {
        let r: CGFloat = p.round ? p.disc : 334 * p.k, y: CGFloat = p.round ? p.cy : p.sy + 418 * p.k
        return Circle().fill(LinearGradient(stops: hour.disc, startPoint: .top, endPoint: .bottom)).frame(width: r * 2, height: r * 2).scaleEffect(calm ? 1 : 1 + slide.pull / 600).padding(.top, y - r)
    }
    /// The sizes inside the arc follow the arc, and the phone's text a little.
    private var z: CGFloat { (p.wide ? 1.24 : p.small ? 0.74 : 1) * min(1.24, max(1, p.grow)) }
    private func inside(_ t: String, _ size: CGFloat, _ high: CGFloat) -> some View {
        Text(t).font(.custom(Plex.semibold.rawValue, fixedSize: size)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.5).seated(high).contentTransition(.opacity).animation(.easeInOut(duration: 0.25), value: t)
    }
    @ViewBuilder private var middle: some View {
        switch say.mid {
        case .none, .round: EmptyView()
        case .word(let t): inside(t, (t.count > 5 ? 38 : 44) * z, 64 * z).frame(maxWidth: p.sw * 0.56).position(x: p.W / 2, y: p.sy + 256 * p.k)
        case .count(let a, let n, let b): column(a, n, b, n.contains { $0.isNumber } ? 50 : 34)
        case .clock(let a, let n, let b): column(a, n, b, 38)
        }
    }
    private func column(_ a: String, _ n: String, _ b: String, _ size: CGFloat) -> some View {
        let word: CGFloat = 14 * (p.small ? 0.9 : p.wide ? 1.28 : 1) * min(1.24, max(1, p.grow))
        return VStack(spacing: 0) {
            if p.grow <= 1.2 { inside(a, word, word * 1.29) } // in large text the number and its unit are enough
            inside(n, size * z, 54 * z * (size < 50 ? 0.9 : 1))
            if !b.isEmpty { inside(b, word, word * 1.29) }
        }.frame(width: p.sw * 0.44).padding(.top, p.sy + 122 * p.k)
    }

    // The sentence
    @ViewBuilder private var words: some View {
        VStack(spacing: 0) {
            if say.busy { bars } else { sentence }
            if !p.scene, p.round { ThreeFigures(l: circle.three, ink: .white, grow: p.grow).padding(.top, 14) }
        }
        .frame(width: p.W).padding(.top, p.top).allowsHitTesting(!slide.mute).accessibilityHidden(slide.mute)
    }
    private var bars: some View {
        VStack(spacing: 14) { Capsule().fill(.white.opacity(0.16)).frame(width: 190, height: 26); Capsule().fill(.white.opacity(0.16)).frame(width: 130, height: 14) }
            .padding(.top, 8).accessibilityElement().accessibilityLabel("لحظة…").accessibilitySortPriority(8)
    }
    /// To the ear the sentence and what is under it are one thing.
    private var whole: String { say.sub.isEmpty || say.many ? say.line : say.line + "، " + say.sub }
    @ViewBuilder private var sentence: some View {
        touch(say.open) { line }.accessibilityLabel(whole).accessibilityAddTraits(.isHeader).accessibilityHint(say.open == nil ? "" : say.hint).accessibilitySortPriority(8)
        if p.beside { HStack(spacing: 16) { under; quiet }.frame(height: p.subHigh) }
        else { under; if !say.link.isEmpty { quiet.frame(height: p.linkHigh) } }
    }
    private var line: some View {
        Text(say.line).font(.custom(Plex.bold.rawValue, fixedSize: p.title)).foregroundStyle(.white).lineLimit(p.lines).minimumScaleFactor(0.7).multilineTextAlignment(.center)
            .frame(maxWidth: p.W - 40).seated(p.titleHigh).contentTransition(.opacity).animation(.easeInOut(duration: 0.25), value: say.line)
    }
    /// Touched, it opens the list of his sheikhs when he has more than one; else it is the sentence's own door.
    @ViewBuilder private var under: some View {
        if p.under.isEmpty { EmptyView() }
        else if say.many { tall(touch(say.turn) { below }).accessibilityHint(g("اختر لقاءً آخر", "اختاري لقاءً آخر")).accessibilitySortPriority(8) }
        else { tall(touch(say.open) { below }).accessibilityHidden(true) }
    }
    private var below: some View {
        let most: CGFloat? = p.beside ? nil : p.W - 40
        return HStack(spacing: 6) {
            Text(p.under).font(.custom(Plex.medium.rawValue, fixedSize: p.sub)).multilineTextAlignment(.center).lineLimit(p.beside ? 1 : 3).minimumScaleFactor(0.8)
            if say.many { Icon("down", 16, .white, weight: 2.2) }
        }.foregroundStyle(.white).frame(maxWidth: most).frame(height: p.subHigh).padding(.vertical, 10)
    }
    /// Small to the eye, and wide enough for the finger: what is around it is touched with it, and takes no room.
    private func tall<V: View>(_ v: V) -> some View { v.padding(.vertical, -10) }
    /// «انقله أو اعتذر», «خطّته»: a quiet door with its sign.
    private var quiet: some View {
        tall(Button { buzz(); say.ease?() } label: {
            HStack(spacing: 6) { Icon(say.linkIcon, p.linkSize * 1.15, .white, weight: 2.1); Text(say.link).font(.custom(Plex.semibold.rawValue, fixedSize: p.linkSize)).foregroundStyle(.white).lineLimit(1) }
                .frame(height: max(24, p.linkSize * 1.5)).padding(.vertical, 10).contentShape(Rectangle())
        }.buttonStyle(Sunk())).accessibilitySortPriority(7)
    }
    @ViewBuilder private func touch<V: View>(_ act: (() -> Void)?, @ViewBuilder _ v: () -> V) -> some View {
        if let act { Button { buzz(); act() } label: { v().contentShape(Rectangle()) }.buttonStyle(Sunk(to: 0.98)) } else { v().accessibilityElement(children: .combine) }
    }
    /// The bell, for whoever hears the screen: after the button and before the page. The one that is seen is in the bar.
    private var bell: some View {
        let n: Int = Store.shared.data["/notices"]?["unread"].i ?? 0
        return Color.clear.frame(width: 44, height: 44).accessibilityElement().accessibilityLabel(n > 0 ? "الإشعارات، \(ar(n)) لم تُقرأ" : "الإشعارات").accessibilityAddTraits(.isButton).accessibilityAction { Store.shared.go("/app/notices") }
            .accessibilityHidden(slide.far).accessibilitySortPriority(6).allowsHitTesting(false).padding(.top, p.barTop + 1).padding(.trailing, p.side).frame(width: p.W, alignment: .trailing)
    }
    private var marks: some View {
        VStack(spacing: 0) {
            Color.clear.frame(width: 1, height: 26); Color.clear.frame(width: 1, height: 1).id("nudge")
            Color.clear.frame(width: 1, height: max(0, min(300, p.S - 2) - 27)); Color.clear.frame(width: 1, height: 1).id("some")
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
/// Three rings of light around the middle of the arc.
struct Halos: View {
    let p: SkyPlan, hour: SkyHour
    var body: some View {
        let c: CGFloat = p.round ? p.cy : p.sy + 418 * p.k, k: CGFloat = p.round ? p.disc / 268 : p.k, l: [Double] = hour.halos
        Canvas { g, z in
            let far: [CGFloat] = [452, 560, 700]
            for i in 0..<3 {
                let r: CGFloat = far[i] * k
                g.fill(Path(ellipseIn: CGRect(x: z.width / 2 - r, y: c - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(l[i])))
            }
        }.frame(width: p.W, height: p.S + p.D)
    }
}
/// The manager's day: the same ticks all around, lit from the top toward the left as the day goes.
private struct DayRing: View {
    let p: SkyPlan, x: DayRound, night: Bool
    private var ink: Color { night ? .white : Tones.ink }
    private var size: CGFloat { (p.wide ? 98 : p.small ? 56 : 76) * (x.n.count > 3 ? 0.7 : 1) }
    var body: some View {
        ZStack(alignment: .top) {
            Canvas { c, z in ticks(c, z) }.frame(width: p.R * 2 + 24, height: p.R * 2 + 24).environment(\.layoutDirection, .leftToRight).padding(.top, p.cy - p.R - 12)
            VStack(spacing: 0) {
                Text(x.n).font(.custom(Plex.semibold.rawValue, fixedSize: size)).minimumScaleFactor(0.5).seated(size * 0.98)
                Text(x.under).font(.custom(Plex.semibold.rawValue, fixedSize: (p.wide ? 18 : p.small ? 13 : 15) * min(1.2, p.grow))).minimumScaleFactor(0.6).seated(22)
            }.foregroundStyle(ink).lineLimit(1).frame(width: p.disc * 1.8, height: p.disc * 2).padding(.top, p.cy - p.disc).contentTransition(.opacity).animation(.easeInOut(duration: 0.25), value: x)
            ThreeFigures(l: x.three, ink: ink, grow: p.grow).padding(.horizontal, 26).frame(maxWidth: 560).padding(.top, p.threeTop)
        }
    }
    private func ticks(_ c: GraphicsContext, _ z: CGSize) {
        let green: Color = rgbOf(night ? 0x97D77B : 0x86CE68), rest: Color = .white.opacity(night ? 0.26 : 0.55), pen = StrokeStyle(lineWidth: 2.6, lineCap: .round)
        for i in 0..<72 {
            let u: Double = Double(i) / 72, a: Double = -Double.pi * (0.5 + 2 * u)
            let done: Bool = u < x.done - 0.0001, now: Bool = !done && u < x.done + x.live - 0.0001
            let long: Double = done ? 5.4 : now ? 8 : 3, r: Double = Double(p.R), mx: Double = Double(z.width) / 2, my: Double = Double(z.height) / 2
            var q = Path()
            q.move(to: CGPoint(x: mx + cos(a) * (r - long), y: my + sin(a) * (r - long))); q.addLine(to: CGPoint(x: mx + cos(a) * (r + long), y: my + sin(a) * (r + long)))
            c.stroke(q, with: .color(done || now ? green : rest), style: pen)
        }
    }
}
private struct ThreeFigures: View {
    let l: [Figure], ink: Color, grow: CGFloat
    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(l) { x in
                VStack(spacing: 0) {
                    Text(x.n).font(.custom(Plex.bold.rawValue, fixedSize: 24 * grow)).minimumScaleFactor(0.6).seated(28 * grow)
                    Text(x.t).font(.custom(Plex.semibold.rawValue, fixedSize: 13.5 * grow)).minimumScaleFactor(0.6).seated(18 * grow)
                }.foregroundStyle(ink).lineLimit(1).frame(maxWidth: .infinity).accessibilityElement(children: .combine)
            }
        }
    }
}

/// Above everything: who he is, the greeting, and the bell. Over the page it takes the page's own paper.
private struct SkyBar: View {
    let p: SkyPlan, hello: String, title: String, slide: Slide
    private var s: Store { Store.shared }
    private var ink: Color { slide.solid ? Purple : .white }
    private var unread: Int { s.data["/notices"]?["unread"].i ?? 0 }
    private var size: CGFloat { 17 * min(1.3, p.grow) }
    var body: some View {
        HStack(spacing: 11) { face; hi.frame(maxWidth: .infinity, alignment: .leading); bell }
            .padding(.horizontal, p.side).frame(height: p.barHigh).padding(.top, p.barTop).padding(.bottom, 8)
            .background { paper.opacity(Double(slide.paper)).allowsHitTesting(slide.solid).accessibilityHidden(true) } // what is hidden under it is not touched through it
            .animation(.easeOut(duration: 0.18), value: slide.solid).accessibilityElement(children: .contain)
    }
    /// Whole, so that no word of the page is half seen behind the name, and soft at its edge.
    private var paper: some View {
        VStack(spacing: 0) { SheetPaper; LinearGradient(colors: [SheetPaper, SheetPaper.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 14) }.padding(.bottom, -14)
    }
    private var face: some View {
        let fill = LinearGradient(colors: [.white, rgbOf(0xE4DCFB)], startPoint: UnitPoint(x: 0, y: 0), endPoint: UnitPoint(x: 1, y: 1))
        return Button { buzz(); s.go("/app/me") } label: {
            Text(initial(s.me?.name ?? "")).font(.custom(Plex.bold.rawValue, fixedSize: 18)).foregroundStyle(Tones.ink).frame(width: 42, height: 42).background(fill, in: Circle()).padding(3).contentShape(Circle())
        }.buttonStyle(Sunk(to: 0.92)).padding(-3).accessibilityLabel("حسابي")
    }
    private var hi: some View {
        ZStack(alignment: .leading) {
            text(hello, size).opacity(Double(1 - slide.turn)).accessibilityHidden(slide.far)
            text(title, size).opacity(Double(slide.turn)).accessibilityHidden(!slide.far)
        }.allowsHitTesting(false) // a finger that begins here scrolls the page
    }
    private func text(_ t: String, _ z: CGFloat) -> some View { Text(t).font(.custom(Plex.semibold.rawValue, fixedSize: z)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6).truncationMode(.tail) }
    private var bell: some View {
        Button { buzz(); s.go("/app/notices") } label: {
            Icon("bell", 22, ink, weight: 1.9).frame(width: 44, height: 44).background { Circle().fill(slide.solid ? Tint : .white.opacity(0.16)) }.overlay(alignment: .topTrailing) { if unread > 0 { count_ } }.contentShape(Circle())
        }.buttonStyle(Sunk(to: 0.92)).accessibilityLabel(unread > 0 ? "الإشعارات، \(ar(unread)) لم تُقرأ" : "الإشعارات").accessibilityHidden(!slide.far)
    }
    private var count_: some View {
        Text(unread > 9 ? "٩+" : ar(unread)).font(.custom(Plex.semibold.rawValue, fixedSize: 11)).foregroundStyle(.white).padding(.horizontal, 4).frame(minWidth: 18, minHeight: 18).frame(height: 18).background(Leafy, in: Capsule()).offset(x: 2, y: -2)
    }
}

// ───── The one button, half in the sky and half on the page ─────
struct SeamBtn: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var once = Once()
    let text: String, icon: String, live: Bool, still: Bool, wide: Bool, act: () -> Void
    /// `wide`: as wide as its place, at the end of a work.
    init(_ text: String, _ icon: String, live: Bool = false, still: Bool = false, wide: Bool = false, act: @escaping () -> Void) { self.text = text; self.icon = icon; self.live = live; self.still = still; self.wide = wide; self.act = act }
    private var night: Bool { scheme == .dark }
    /// White by day, as on every green of the app; dark by night, and wherever the phone asks for more contrast.
    private var ink: Color { night || contrast == .increased ? rgbOf(0x140F2E) : .white }
    private var fill: LinearGradient {
        if !night { return GreenFill }
        return LinearGradient(stops: [.init(color: rgbOf(0xB4EA9C), location: 0), .init(color: rgbOf(0x93D877), location: 0.3), .init(color: rgbOf(0x7ECB62), location: 1)], startPoint: .top, endPoint: .bottom)
    }
    private var glow: Color { night ? rgbOf(0x7ECB62, 0.28) : rgbOf(0x5FAA43, 0.45) }
    var body: some View {
        Button { if once() { buzz(); act() } } label: {
            HStack(spacing: 10) { if !icon.isEmpty { Icon(icon, 22, ink, weight: 2.1) }; Words(text, 19, .bold, ink, center: true) }
                .padding(.horizontal, 30).padding(.vertical, 11).frame(minWidth: 252, maxWidth: wide ? .infinity : nil, minHeight: 58)
                .background { ground }.contentShape(Capsule())
        }.buttonStyle(Sunk(to: 0.97))
    }
    private var ground: some View {
        ZStack {
            if live { Calling(color: rgbOf(night ? 0x93D877 : 0x78C45C), still: still) }
            Capsule().fill(fill).shadow(color: glow, radius: night ? 15 : 11, y: night ? 12 : 10)
            Capsule().fill(.white.opacity(night ? 0.45 : 0.35)).frame(height: 1.4).padding(.horizontal, 20).frame(maxHeight: .infinity, alignment: .top).padding(.top, 1)
        }
    }
}
/// Around the button of an open meeting: a ring that widens and fades.
private struct Calling: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    let color: Color, still: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: calm || still)) { t in
            let v: Double = calm ? 0.58 : (t.date.timeIntervalSinceReferenceDate / 1.8).truncatingRemainder(dividingBy: 1)
            Capsule().fill(color.opacity(calm ? 0.32 : (1 - v) * 0.32)).padding(CGFloat(-12 * v))
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
