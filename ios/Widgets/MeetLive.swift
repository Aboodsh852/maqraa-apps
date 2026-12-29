import ActivityKit
import SwiftUI
import WidgetKit

/// The nearest meeting while it is near: on the locked screen, and in the island.
struct MeetLive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MeetAttributes.self) { c in
            LiveCard(x: LiveNow(c.attributes, c.state, c.isStale))
                .activityBackgroundTint(Ink.purple).activitySystemActionForegroundColor(Color.white)
        } dynamicIsland: { c in
            let x = LiveNow(c.attributes, c.state, c.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { IslandMark() }
                DynamicIslandExpandedRegion(.trailing) { IslandHour(x: x) }
                DynamicIslandExpandedRegion(.center) { IslandWords(x: x) }
                DynamicIslandExpandedRegion(.bottom) { IslandFoot(x: x) }
            } compactLeading: {
                Sign(.voice, 20, Ink.leaf, 2.4)
            } compactTrailing: {
                IslandEnd(x: x)
            } minimal: {
                Sign(.voice, 20, Ink.leaf, 2.4)
            }
            .widgetURL(x.link).keylineTint(Ink.green)
        }
    }
}

/// What it says now. When what the app last told it grows old, it goes on by itself: its hour comes, and then it is over.
struct LiveNow {
    enum Step { case soon, due, open, over }
    let who: String, wird: String, at: Date, step: Step
    let student: Bool, female: Bool
    let link: URL?
    init(_ a: MeetAttributes, _ s: MeetAttributes.ContentState, _ stale: Bool) {
        who = a.who; wird = s.wird; at = s.at; student = a.student; female = a.female
        link = OutStore.link("/app/live/" + a.id)
        switch s.phase {
        case .soon: step = stale ? .due : .soon
        case .due: step = stale ? .over : .due
        case .open: step = stale ? .over : .open
        }
    }
    var title: String {
        switch step {
        case .soon: return "لقاؤك بعد"
        case .due: return "حان وقت لقائك"
        case .open: return "اللقاء مفتوحٌ الآن"
        case .over: return "انتهى وقت اللقاء"
        }
    }
    var enter: String { female ? "ادخلي" : "ادخل" }
    var seat: String { student ? (female ? "teacher" : "sheikh") : (female ? "woman" : "man") }
}

// ───── On the locked screen ─────
private struct LiveCard: View {
    let x: LiveNow
    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            words
            Seated(x.seat).frame(width: 120, height: 120).padding(.trailing, 12)
        }
        .foregroundStyle(.white).background { Night(step: 36) }
        .dynamicTypeSize(...DynamicTypeSize.large).arabic() // the phone gives it a hundred and sixty points, and no more
    }
    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            top
            Text("مع " + x.who).font(plex(14.5, .plain)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 7)
            foot
        }
        .padding(.leading, 18).padding(.top, 12).padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    @ViewBuilder private var top: some View {
        if x.step == .soon {
            Caption(t: x.title, size: 14)
            Trimmed(size: 38) { Countdown(at: x.at).font(plex(38, .bold)).multilineTextAlignment(.leading) }
        } else {
            Caption(t: "مقرأة الارتقاء", size: 13)
            Text(x.title).font(plex(21, .bold)).lineLimit(1).minimumScaleFactor(0.6)
        }
    }
    private var foot: some View {
        HStack(spacing: 8) {
            if x.step != .over { EnterLink(x: x, size: 14.5) }
            if !x.wird.isEmpty { Pill(t: x.wird, size: 13, wide: false) }
        }
    }
}
private struct EnterLink: View {
    let x: LiveNow, size: CGFloat
    var body: some View {
        if let u = x.link { Link(destination: u) { Enter(t: x.enter, size: size, wide: false).foregroundStyle(.white) } }
    }
}

// ───── In the island: white on its own black ─────
private struct IslandMark: View {
    var body: some View { Sign(.voice, 24, .white, 2.2).frame(width: 42, height: 42).background(Ink.button, in: Circle()).padding(.top, 2) }
}
private struct IslandHour: View {
    let x: LiveNow
    var body: some View {
        if x.step == .soon {
            Countdown(at: x.at).font(plex(25, .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6).multilineTextAlignment(.center).frame(width: 84).arabic()
        }
    }
}
private struct IslandWords: View {
    let x: LiveNow
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { Text(x.title).font(plex(13)); Text("مع " + x.who).font(plex(15)) }
            .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, alignment: .leading).arabic()
    }
}
private struct IslandFoot: View {
    let x: LiveNow
    var body: some View {
        HStack(spacing: 8) {
            if !x.wird.isEmpty { Pill(t: "الوِرد: " + x.wird, size: 13, wide: false) }
            Spacer(minLength: 0)
            if x.step != .over { EnterLink(x: x, size: 14.5) }
        }
        .foregroundStyle(.white).padding(.top, 6).arabic()
    }
}
/// Beside the camera there is room for the count alone, or for one word.
private struct IslandEnd: View {
    let x: LiveNow
    var body: some View {
        inside.font(plex(14.5)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7).multilineTextAlignment(.center).frame(width: 48).arabic()
    }
    @ViewBuilder private var inside: some View {
        switch x.step {
        case .soon: Countdown(at: x.at)
        case .over: Text("انتهى")
        default: Text(x.enter)
        }
    }
}
