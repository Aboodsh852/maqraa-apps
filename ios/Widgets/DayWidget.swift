import SwiftUI
import WidgetKit

/// «يومك مع القرآن»: how much of the day is done, how many days in a row, and the portion.
struct DayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "day", provider: DayReader()) { m in DayView(x: DayNow(m)) }
            .configurationDisplayName("يومك مع القرآن")
            .description("ما أتممت من يومك، وأيّامك المتواصلة، والوِرد.")
            .supportedFamilies([.systemSmall, .accessoryCircular])
            .contentMarginsDisabled()
    }
}

/// The day as it stands at one moment. What was counted on an earlier day is not said of this one.
struct DayNow {
    let done: Int, all: Int, run: Int, khatma: Int
    let title: String, sub: String, link: URL?
    /// The steps are known, or the staff's meetings are.
    let known: Bool
    var whole: Bool { known && all > 0 && done >= all }
    var share: Double { known && all > 0 ? Double(done) / Double(all) : 0 }
    var part: String { ar(done) + "/" + ar(all) }

    init(_ m: Moment) {
        let card: OutCard = m.card ?? OutCard()
        let today: Int = Place.amman.day(m.now)
        let fresh: Bool = card.day == today
        khatma = card.khatma
        run = card.day >= today - 1 ? card.run : 0
        if m.student || m.card == nil {
            known = fresh; done = card.done; all = card.all
            let whole: Bool = fresh && card.all > 0 && card.done >= card.all
            title = whole ? "أتممت يومك" : "يومك مع القرآن"
            sub = DayNow.says(card, fresh, whole)
            link = OutStore.link(m.card == nil ? "/app" : "/app/session")
        } else {
            let left: Int = card.meets.filter { Place.amman.day($0.at) == today }.count
            known = true; done = fresh ? card.done : 0; all = fresh ? card.all : left
            title = "لقاءات اليوم"
            sub = all == 0 ? "لا لقاءات اليوم" : "تمّ " + ar(done) + " من " + ar(all)
            link = OutStore.link("/app")
        }
    }
    /// The portion; and once the day is done, what is still due of the khatma.
    private static func says(_ card: OutCard, _ fresh: Bool, _ whole: Bool) -> String {
        if card.role.isEmpty { return "افتح المقرأة" }
        if fresh && card.pages > 0 && (whole || card.wird.isEmpty) { return "الختمة: " + count(card.pages, "صفحةٌ واحدة", "صفحتان", "صفحات", "صفحة") }
        return card.wird.isEmpty ? "افتح المصحف" : card.wird
    }
}

struct DayView: View {
    @Environment(\.widgetFamily) private var family
    let x: DayNow
    var body: some View { shape.arabic().widgetURL(x.link) }
    @ViewBuilder private var shape: some View { if family == .accessoryCircular { DayDial(x: x) } else { DaySmall(x: x) } }
}

private struct DaySmall: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.showsWidgetContainerBackground) private var backed
    let x: DayNow
    /// White on the violet night when the phone is dark, and wherever the phone takes the paper away.
    private var night: Bool { scheme == .dark || mode != .fullColor || !backed }
    private var ink: Color { night ? .white : Ink.purple }
    private var leaf: Color { night ? Ink.leaf : Ink.green }
    private var track: Color { night ? tone(0xFFFFFF, 0.18) : tone(0xE2DAF8) }
    private var book: Color { night ? tone(0xB9AEF6) : tone(0x6A5CC2) }
    private var bookTrack: Color { night ? tone(0xFFFFFF, 0.1) : tone(0xECE7FB) }
    private var digits: CGFloat { x.khatma >= 0 ? 15 : 19 }
    var body: some View {
        Fit(158) { k in
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 0) { rings(k); Spacer(minLength: 0); if x.run > 1 { streak(k) } }
                Spacer(minLength: 0)
                Text(x.title).font(plex(15.5 * k, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                Text(x.sub).font(plex(12.5 * k, .plain)).lineLimit(1).minimumScaleFactor(0.75)
            }
            .padding(15 * k)
        }
        .foregroundStyle(ink)
        .containerBackground(for: .widget) { if scheme == .dark { Night(step: 30) } else { Paper() } }
    }
    /// The day in green; within it, thinner, the khatma in purple.
    private func rings(_ k: CGFloat) -> some View {
        ZStack {
            Dial(v: x.share, weight: 8 * k, on: leaf, off: track).widgetAccentable()
            if x.khatma >= 0 { Dial(v: Double(x.khatma) / 100, weight: 4.5 * k, on: book, off: bookTrack).padding(10.5 * k) }
            middle(k)
        }
        .frame(width: 70 * k, height: 70 * k)
    }
    @ViewBuilder private func middle(_ k: CGFloat) -> some View {
        if x.whole {
            Sign(.check, 26 * k, leaf, 2.8)
        } else if x.known && x.all > 0 {
            Text(x.part).font(plex(digits * k, .bold)).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 12 * k)
        } else {
            Sign(.mushaf, 26 * k, ink)
        }
    }
    private func streak(_ k: CGFloat) -> some View {
        VStack(spacing: 0) {
            Sign(.flame, 26 * k, leaf)
            Text(count(x.run, "يومٌ", "يومان", "أيّام", "يومًا")).font(plex(14 * k, .bold)).foregroundStyle(night ? Color.white : Ink.green).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

/// The same ring on the locked screen.
private struct DayDial: View {
    let x: DayNow
    var body: some View {
        Gauge(value: x.share) { Text(x.title) } currentValueLabel: { middle }
            .gaugeStyle(.accessoryCircularCapacity)
            .containerBackground(for: .widget) { Color.clear }
    }
    @ViewBuilder private var middle: some View {
        if x.whole {
            Sign(.check, 24, .white, 2.8)
        } else if x.known && x.all > 0 {
            Text(x.part).font(plex(15, .bold)).lineLimit(1).minimumScaleFactor(0.6)
        } else {
            Sign(.mushaf, 24)
        }
    }
}
