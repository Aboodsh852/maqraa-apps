import ActivityKit
import Foundation

// What the app tells the phone outside its own window. Outside.swift writes it; the widgets in ios/Widgets read it.
// This folder is compiled into both, so nothing here may name anything of the app's own.

/// One meeting, and all that a widget says of it.
struct OutMeet: Codable, Hashable {
    let id: String
    /// Milliseconds, as the server counts time.
    let at: Int
    let minutes: Int
    let who: String
    /// Empty when there is none.
    let wird: String
    var end: Int { at + minutes * 60_000 }
}

/// The last known home page in a few words. The account and its key never leave the app.
struct OutCard: Codable, Hashable {
    var role: String = ""
    var female: Bool = false
    /// The meetings ahead, the nearest first: when one is over the widgets go on to the next by themselves.
    var meets: [OutMeet] = []
    var wird: String = ""
    /// The day in Amman that «done» and «all» speak of: the steps of the student's day, or the staff's meetings.
    var day: Int = 0
    var done: Int = 0
    var all: Int = 0
    /// Days in a row.
    var run: Int = 0
    /// How much of the mushaf is read, in a hundred. Below zero when there is no khatma.
    var khatma: Int = -1
    /// Its pages still to read on that day.
    var pages: Int = 0

    func next(_ now: Int) -> OutMeet? { meets.first { $0.end > now } }
}

enum OutStore {
    static let group: String = "group.org.alerteqaa.maqraa"
    private static let key: String = "card"
    private static var shelf: UserDefaults { UserDefaults(suiteName: group) ?? UserDefaults.standard }
    /// Nothing at all when no one is signed in.
    static func read() -> OutCard? {
        guard let d = shelf.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(OutCard.self, from: d)
    }
    static func write(_ c: OutCard?) {
        guard let c, let d = try? JSONEncoder().encode(c) else { shelf.removeObject(forKey: key); return }
        shelf.set(d, forKey: key)
    }
    /// The address of a screen, as the app understands it (Outside.path).
    static func link(_ path: String) -> URL? { URL(string: "maqraa://open" + path) }
}

/// The nearest meeting, on the locked screen and in the island.
struct MeetAttributes: ActivityAttributes {
    /// It is coming, its hour has come, or its room is open.
    enum Phase: String, Codable, Hashable { case soon, due, open }
    struct ContentState: Codable, Hashable {
        var phase: Phase
        var at: Date
        /// Empty when there is none.
        var wird: String
    }
    var id: String
    var who: String
    /// Of the one who holds the phone.
    var student: Bool
    var female: Bool
}
