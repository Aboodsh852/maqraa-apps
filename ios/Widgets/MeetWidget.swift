import SwiftUI
import WidgetKit

/// «لقاؤك القادم»: on the home screen, and on the locked one.
struct MeetWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "meet", provider: MeetReader()) { m in MeetView(m: m) }
            .configurationDisplayName("لقاؤك القادم")
            .description("موعدك ومع من هو، ومعه الوِرد.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryInline, .accessoryRectangular, .accessoryCircular])
            .contentMarginsDisabled()
    }
}
struct MeetView: View {
    @Environment(\.widgetFamily) private var family
    let m: Moment
    var body: some View { shape.arabic().widgetURL(m.link) }
    @ViewBuilder private var shape: some View {
        switch family {
        case .systemMedium: MeetWide(m: m)
        case .accessoryInline: MeetLine(m: m)
        case .accessoryRectangular: MeetBox(m: m)
        case .accessoryCircular: MeetDial(m: m)
        default: MeetSmall(m: m)
        }
    }
}

// ───── On the home screen: the violet night, and the hour in large letters ─────
private struct MeetSmall: View {
    let m: Moment
    var body: some View {
        Fit(158) { k in
            VStack(alignment: .leading, spacing: 0) {
                Caption(t: m.phase == .now ? "حان وقته" : m.title, size: 13 * k)
                MeetWords(m: m, size: 37 * k, small: 13.5 * k)
                Spacer(minLength: 0)
                Foot(m: m, size: 12.5 * k, wide: true)
            }
            .padding(15 * k)
        }
        .foregroundStyle(.white).containerBackground(for: .widget) { Night(step: 30) }
    }
}
private struct MeetWide: View {
    @Environment(\.widgetRenderingMode) private var mode
    let m: Moment
    /// Whom he meets: the student sees his sheikh, and the sheikh sees his student.
    private var seat: String {
        if m.student || m.role.isEmpty { return m.female ? "teacher" : "sheikh" }
        return m.female ? "woman" : "man"
    }
    var body: some View {
        Fit(158) { k in
            HStack(alignment: .bottom, spacing: 6 * k) {
                words(k)
                if mode == .fullColor {
                    Seated(seat).frame(width: 148 * k, height: 148 * k).padding(.trailing, 8 * k).padding(.bottom, 2 * k)
                }
            }
        }
        .foregroundStyle(.white).containerBackground(for: .widget) { Night(step: 36) }
    }
    private func words(_ k: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Caption(t: m.phase == .now ? "حان وقته" : m.title, size: 13.5 * k)
            MeetWords(m: m, size: 44 * k, small: 14.5 * k)
            Spacer(minLength: 0)
            foot(k)
        }
        .padding(.leading, 17 * k).padding(.top, 14 * k).padding(.bottom, 15 * k)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    /// The portion is a door of its own: to the trainer.
    @ViewBuilder private func foot(_ k: CGFloat) -> some View {
        if m.student, m.phase != .now, let u = OutStore.link("/app/practice") {
            Link(destination: u) { Foot(m: m, size: 13 * k, wide: false).foregroundStyle(.white) }
        } else {
            Foot(m: m, size: 13 * k, wide: false)
        }
    }
}
/// The mark of the voice, and what the rest is about.
struct Caption: View {
    let t: String, size: CGFloat
    var body: some View {
        HStack(spacing: size * 0.42) {
            Sign(.voice, size * 1.2, Ink.leaf, 2.3).widgetAccentable()
            Text(t).font(plex(size)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}
/// The hour, or what is left until it, and with whom.
private struct MeetWords: View {
    let m: Moment, size: CGFloat, small: CGFloat
    var body: some View {
        if let x = m.meet { VStack(alignment: .leading, spacing: 0) { large(x); who(x) } } else { nothing }
    }
    private var nothing: some View {
        Text(m.quiet).font(plex(size * 0.52, .bold)).lineLimit(2).minimumScaleFactor(0.7).padding(.top, small)
    }
    @ViewBuilder private func large(_ x: OutMeet) -> some View {
        switch m.phase {
        case .now: Text(m.title).font(plex(size * 0.6, .bold)).lineLimit(1).minimumScaleFactor(0.6)
        case .soon: Trimmed(size: size * 1.08) { Countdown(at: stamp(x.at)).font(plex(size * 1.08, .bold)).multilineTextAlignment(.leading) }
        default: Trimmed(size: size) { hour(x) }
        }
    }
    private func hour(_ x: OutMeet) -> some View {
        HStack(spacing: size * 0.23) {
            Text(m.place.time(x.at)).font(plex(size, .bold)).layoutPriority(1)
            VStack(alignment: .leading, spacing: size * -0.05) { Text(m.place.word(x.at, m.now)); Text(m.place.part(x.at)) }.font(plex(size * 0.36))
        }
    }
    private func who(_ x: OutMeet) -> some View {
        Text("مع " + x.who).font(plex(small, .plain)).lineLimit(1).minimumScaleFactor(0.8).privacySensitive()
    }
}
/// Large letters without the empty air the font keeps above and below them.
struct Trimmed<C: View>: View {
    let size: CGFloat, content: C
    init(size: CGFloat, @ViewBuilder content: () -> C) { self.size = size; self.content = content() }
    var body: some View { content.lineLimit(1).minimumScaleFactor(0.6).padding(.top, size * -0.17).padding(.bottom, size * -0.2) }
}
/// The portion; and when the hour comes, the way in.
private struct Foot: View {
    let m: Moment, size: CGFloat, wide: Bool
    private var wird: String { m.meet?.wird ?? "" }
    var body: some View {
        if m.phase == .now { Enter(t: m.enter, size: size * 1.18, wide: wide) } else if !wird.isEmpty { Pill(t: "الوِرد: " + wird, size: size, wide: wide) }
    }
}
struct Pill: View {
    let t: String, size: CGFloat, wide: Bool
    var body: some View {
        Text(t).font(plex(size)).lineLimit(1).minimumScaleFactor(0.75)
            .padding(.horizontal, size * 0.88).padding(.vertical, size * 0.2)
            .frame(maxWidth: wide ? .infinity : nil, alignment: .leading)
            .background(Color.white.opacity(0.17), in: Capsule())
    }
}
struct Enter: View {
    @Environment(\.widgetRenderingMode) private var mode
    let t: String, size: CGFloat, wide: Bool
    /// On a tinted screen every colour becomes one, and words on a full button would vanish.
    private var fill: AnyShapeStyle { mode == .fullColor ? AnyShapeStyle(Ink.button) : AnyShapeStyle(Color.white.opacity(0.2)) }
    var body: some View {
        HStack(spacing: size * 0.42) { Sign(.enter, size * 1.2); Text(t).font(plex(size)).lineLimit(1) }
            .padding(.horizontal, size * 1.05).padding(.vertical, size * 0.2)
            .frame(maxWidth: wide ? .infinity : nil).background(fill, in: Capsule())
    }
}

// ───── On the locked screen ─────
private struct MeetLine: View {
    let m: Moment
    private var words: Text {
        guard let x = m.meet else { return Text(m.quiet) }
        switch m.phase {
        case .now: return Text(m.title)
        case .soon: return Text(m.title + " ") + Text(timerInterval: stamp(x.at - HOUR)...stamp(x.at), countsDown: true, showsHours: false)
        default: return Text((m.role == "admin" ? "اللقاء " : "لقاؤك ") + m.hour)
        }
    }
    var body: some View { Label { words } icon: { Image(systemName: "waveform") }.containerBackground(for: .widget) { Color.clear } }
}
private struct MeetBox: View {
    let m: Moment
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) { Sign(.voice, 14, .white, 2.4); Text(m.title).font(plex(12.5)) }.widgetAccentable()
            large.font(plex(17, .bold))
            if let x = m.meet { Text("مع " + x.who).font(plex(13, .plain)).privacySensitive() }
        }
        .lineLimit(1).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(for: .widget) { Color.clear }
    }
    @ViewBuilder private var large: some View {
        if m.phase == .soon, let x = m.meet { Countdown(at: stamp(x.at)) } else { Text(m.phase == .now ? "حان وقته" : m.hour) }
    }
}
/// A ring that empties through the last day before the meeting.
private struct MeetDial: View {
    let m: Moment
    var body: some View { ring.containerBackground(for: .widget) { Color.clear } }
    @ViewBuilder private var ring: some View {
        if let x = m.meet, m.phase != .now {
            ProgressView(timerInterval: stamp(x.at - DAY)...stamp(x.at), countsDown: true) { Text(m.title) } currentValueLabel: { inside(x) }
                .progressViewStyle(.circular)
        } else {
            ZStack { AccessoryWidgetBackground(); mark }
        }
    }
    private var mark: some View {
        VStack(spacing: 0) { Sign(.voice, 26, .white, 2.4).widgetAccentable(); if m.phase == .now { Text("الآن").font(plex(11.5)) } }
    }
    private func inside(_ x: OutMeet) -> some View {
        VStack(spacing: -2) {
            Text(m.phase == .soon ? "بعد" : m.place.word(x.at, m.now)).font(plex(10))
            if m.phase == .soon { Countdown(at: stamp(x.at)).font(plex(13.5, .bold)) } else { Text(m.place.time(x.at)).font(plex(16, .bold)) }
        }
        .lineLimit(1).minimumScaleFactor(0.55).multilineTextAlignment(.center)
    }
}
