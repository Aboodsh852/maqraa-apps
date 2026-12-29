import SwiftUI
import WidgetKit

/// Where the phone stands between now and the next meeting: signed out, nothing ahead, a day or more, the last hour, or its hour itself.
enum Phase { case out, none, far, soon, now }

/// What a widget knows at one moment of the day.
struct Moment: TimelineEntry {
    let date: Date
    let card: OutCard?
    var relevance: TimelineEntryRelevance? = nil

    var now: Int { ms(date) }
    var role: String { card?.role ?? "" }
    var student: Bool { role == "student" }
    var female: Bool { card?.female ?? false }
    var place: Place { Place.of(role) }
    var meet: OutMeet? { card?.next(now) }
    var phase: Phase {
        guard card != nil else { return .out }
        guard let m = meet else { return .none }
        if now >= m.at { return .now }
        return m.at - now <= HOUR ? .soon : .far
    }

    /// The manager attends none of them, so they are not called his.
    private var whose: String { role == "admin" ? "اللقاء" : "لقاؤك" }
    var title: String {
        switch phase {
        case .out, .none: return "مقرأة الارتقاء"
        case .far: return whose + " القادم"
        case .soon: return whose + " بعد"
        case .now: return whose + " الآن"
        }
    }
    /// Said when there is no meeting to speak of.
    var quiet: String { phase == .out ? "افتح المقرأة لترى موعدك" : "لا لقاء قريبًا" }
    /// «اليوم ٧:٠٠ مساءً»
    var hour: String {
        guard let m = meet else { return quiet }
        return place.word(m.at, now) + " " + place.time(m.at) + " " + place.part(m.at)
    }
    var enter: String { female ? "ادخلي" : "ادخل" }
    /// The meeting's own door from an hour before it, and the first page before that.
    var link: URL? {
        guard let m = meet, !m.id.isEmpty, phase == .soon || phase == .now else { return OutStore.link("/app") }
        return OutStore.link("/app/live/" + m.id)
    }
}

/// The last hour, counting down by itself.
struct Countdown: View {
    let at: Date
    var body: some View { Text(timerInterval: at.addingTimeInterval(-3600)...at, countsDown: true, showsHours: false) }
}

extension OutCard {
    /// For the gallery, before anyone has signed in.
    static func sample(_ d: Date) -> OutCard {
        let place = Place.of("student"), now = ms(d)
        var at = ms(place.midnight(after: d)) - 5 * HOUR // seven in the evening
        if at - now < 2 * HOUR { at += DAY }
        var c = OutCard()
        c.role = "student"
        c.wird = "الملك " + ar(1) + "–" + ar(15)
        c.meets = [OutMeet(id: "", at: at, minutes: 30, who: "شيخك", wird: c.wird)]
        c.day = Place.amman.day(now)
        c.done = 2
        c.all = 4
        c.run = 6
        return c
    }
}

// ───── When the words must change ─────
/// The next meetings: at midnight «غدًا» becomes «اليوم», an hour before it the count begins, then its hour, then its end.
struct MeetReader: TimelineProvider {
    func placeholder(in context: Context) -> Moment { let d = Date(); return Moment(date: d, card: OutCard.sample(d)) }
    func getSnapshot(in context: Context, completion: @escaping (Moment) -> Void) {
        let d = Date()
        var card = OutStore.read()
        if context.isPreview && card?.next(ms(d)) == nil { card = OutCard.sample(d) }
        completion(Moment(date: d, card: card))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Moment>) -> Void) {
        let d = Date(), card = OutStore.read()
        let list: [Moment] = MeetReader.turns(card, d).map { Moment(date: $0, card: card, relevance: MeetReader.weight(card, $0)) }
        let more: Bool = list.count > 1
        completion(Timeline(entries: list, policy: more ? .atEnd : .after(d.addingTimeInterval(6 * 3600))))
    }
    static func turns(_ card: OutCard?, _ d: Date) -> [Date] {
        let now = ms(d)
        let ahead: [OutMeet] = Array((card?.meets ?? []).filter { $0.end > now }.prefix(3))
        guard let card, let last = ahead.last else { return [d] }
        var at: Set<Int> = []
        for m in ahead { at.formUnion([m.at - HOUR, m.at, m.end]) }
        var night: Date = Place.of(card.role).midnight(after: d)
        var left = 15
        while ms(night) < last.at && left > 0 {
            at.insert(ms(night))
            night = Place.of(card.role).midnight(after: night)
            left -= 1
        }
        return [d] + at.filter { $0 > now }.sorted().map { stamp($0) }
    }
    /// A stack of widgets turns to this one when the meeting is near.
    private static func weight(_ card: OutCard?, _ d: Date) -> TimelineEntryRelevance {
        let now = ms(d)
        guard let m = card?.next(now) else { return TimelineEntryRelevance(score: 0) }
        if m.at - now > HOUR { return TimelineEntryRelevance(score: 10) }
        return TimelineEntryRelevance(score: 100, duration: Double(m.end - now) / 1000)
    }
}

/// The day: it begins again at midnight in Amman, on which the maqraa counts.
struct DayReader: TimelineProvider {
    func placeholder(in context: Context) -> Moment { let d = Date(); return Moment(date: d, card: OutCard.sample(d)) }
    func getSnapshot(in context: Context, completion: @escaping (Moment) -> Void) {
        let d = Date()
        var card = OutStore.read()
        if context.isPreview && (card?.all ?? 0) == 0 { card = OutCard.sample(d) }
        completion(Moment(date: d, card: card))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Moment>) -> Void) {
        let d = Date(), card = OutStore.read()
        let one: Date = Place.amman.midnight(after: d)
        let two: Date = Place.amman.midnight(after: one)
        let list: [Moment] = [d, one, two].map { Moment(date: $0, card: card) }
        completion(Timeline(entries: list, policy: .atEnd))
    }
}
