import SwiftUI

// ───── «اختصاراتك»: four tools he keeps near him. They stay on the phone, and leave it when he signs out ─────
struct Handle: Identifiable, Equatable { let id: String, icon: String, t: String; init(_ id: String, _ icon: String, _ t: String) { self.id = id; self.icon = icon; self.t = t } }
@MainActor @Observable final class Handy {
    static let shared = Handy()
    private var turn = 0
    /// Of this account alone, even when a session ended by itself and another signed in after it.
    private static func key(_ me: Me) -> String { "tools." + me.role + "." + me.code }
    static func forget() { for k in UserDefaults.standard.dictionaryRepresentation().keys where k.hasPrefix("tools.") { UserDefaults.standard.removeObject(forKey: k) }; shared.turn += 1 }

    /// Everything that can be kept near, the first four being those he begins with. What the list of tools has and this one does not is added after it.
    static func all(_ me: Me, _ home: J?) -> [Handle] {
        var l: [Handle] = me.student ? student : me.sheikh ? sheikh : admin
        if me.student && !Ear.shared.able { l.removeAll { $0.id == "/app/recite" } }
        if me.sheikh && !(home?["halaqat"].list ?? []).contains(where: { $0["kind"].s == "ijazah" }) { l.removeAll { $0.id == "/app/isnad" } }
        for d in hallsOf(me, home).flatMap({ $0.doors }) where !l.contains(where: { $0.id == d.id }) { l.append(Handle(d.id, d.icon, d.title)) }
        return l
    }
    private static var student: [Handle] {
        [Handle("/app/mushaf", "mushaf", "المصحف"), Handle("/app/voice", "voice", g("سجّل صوتك", "سجّلي صوتك")), Handle("/app/find", "search", g("ابحث", "ابحثي")), Handle("/app/challenge", "tiles", "تحدّي الحفظ"),
         Handle("/app/recite", "mic", "المُسمِّع"), Handle("/app/practice", "phones", "مدرّب الحفظ"), Handle("/app/review", "swap", "المراجعة"), Handle("/app/words", "ear", "كلماتك"),
         Handle("/app/khatma", "day", "ختمتك"), Handle("/app/path", "path", "مسيرتك"), Handle("/app/notebook", "bookmark", "دفترك"), Handle("/app/mirror", "eye", "مرآة التلاوة"),
         Handle("/app/season", "chart", "حصاد الشهر"), Handle("/app/quiz", "spark", g("اختبر نفسك", "اختبري نفسك")), Handle("/app/ready", "phone", "هل هاتفي جاهز؟"), Handle("/app/month", "table", "تقرير الشهر"), Handle("/app/train", "flame", "تدريب اليوم")]
    }
    private static var sheikh: [Handle] {
        [Handle("/app/hours", "clock", "أوقاتي"), Handle("/app/questions", "talk", "الأسئلة"), Handle("/app/announce", "horn", "رسالةٌ لهم"), Handle("/app/mushaf", "mushaf", "المصحف"),
         Handle("/app/deck", "bolt", "القرارات"), Handle("/app/log", "table", "سجلّ اللقاءات"), Handle("/app/lessons", "bookmark", "الفوائد"), Handle("/app/letters", "send", "رسائل جاهزة"),
         Handle("/app/isnad", "star", "الختمات"), Handle("/app/season", "chart", "حصاد الشهر"), Handle("/app/find", "search", g("ابحث", "ابحثي")), Handle("/app/challenge", "tiles", "تحدّي الحفظ"),
         Handle("/app/khatma", "day", "ختمتك"), Handle("/app/ready", "phones", "هل هاتفي جاهز؟")]
    }
    private static var admin: [Handle] {
        [Handle("/app/report", "chart", "نبض المقرأة"), Handle("/app/announce", "horn", "الرسائل"), Handle("/app/people", "people", "الناس"), Handle("/app/board", "table", "لوحة اليوم"),
         Handle("/app/deck", "bolt", "القرارات"), Handle("/app/letters", "send", "رسائل جاهزة"), Handle("/app/automation", "swap", "العمل التلقائي"), Handle("/app/mushaf", "mushaf", "المصحف"), Handle("/app/find", "search", g("ابحث", "ابحثي"))]
    }
    /// What he chose, or `first`, or the first four.
    func near(_ me: Me, _ home: J?, _ first: [String] = []) -> [Handle] {
        _ = turn
        let l: [Handle] = Handy.all(me, home), kept: String = UserDefaults.standard.string(forKey: Handy.key(me)) ?? ""
        let mine: [Handle] = kept.split(separator: ",").compactMap { (k: Substring) -> Handle? in l.first { $0.id == String(k) } }
        if !mine.isEmpty { return Array(mine.prefix(4)) }
        let given: [Handle] = first.compactMap { (k: String) -> Handle? in l.first { $0.id == k } }
        return given.isEmpty ? Array(l.prefix(4)) : given
    }
    func keep(_ l: [String], _ me: Me) {
        if l.isEmpty { UserDefaults.standard.removeObject(forKey: Handy.key(me)) } else { UserDefaults.standard.set(l.joined(separator: ","), forKey: Handy.key(me)) }
        turn += 1
    }
}

/// The section of a home: four round tools. A touch opens, a long touch lets him choose others.
struct HandySection: View {
    let p: SkyPlan, title: String, first: [String], badge: (String) -> Int
    @State private var choosing = false
    init(_ p: SkyPlan, title: String = "اختصاراتك", first: [String] = [], badge: @escaping (String) -> Int = { _ in 0 }) { self.p = p; self.title = title; self.first = first; self.badge = badge }
    var body: some View {
        let s: Store = Store.shared
        if let me = s.me {
            let l: [Handle] = Handy.shared.near(me, s.data[s.home], first)
            VStack(alignment: .leading, spacing: 14) {
                Heading(title, "كلّ الأدوات") { s.go("/app/more") }
                if p.big { stack(l) } else { row(l) }
            }
            .sheet(isPresented: $choosing) { HandySheet(me: me, first: first) }
            .task { if Studio.look("MQ_SHEET") == "tools" { try? await Task.sleep(for: .seconds(4)); choosing = true } }
        }
    }
    private func row(_ l: [Handle]) -> some View {
        let seat: CGFloat = min(76, p.col / 4 - 1)
        return HStack(alignment: .top, spacing: 0) {
            ForEach(Array(l.enumerated()), id: \.element.id) { i, x in
                if i > 0 { Spacer(minLength: 0) }
                ToolSeat(x: x, green: i % 2 == 1, n: badge(x.id), seat: seat, hold: { choosing = true })
            }
            if l.count < 4 { Spacer(minLength: 0) }
        }
    }
    private func stack(_ l: [Handle]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], alignment: .leading, spacing: 14) {
            ForEach(Array(l.enumerated()), id: \.element.id) { i, x in ToolSeat(x: x, green: i % 2 == 1, n: badge(x.id), seat: 0, hold: { choosing = true }) }
        }
    }
}
/// `seat`: how wide it is; at nothing, its word stands beside its circle.
private struct ToolSeat: View {
    let x: Handle, green: Bool, n: Int, seat: CGFloat, hold: () -> Void
    @State private var down = false
    private func open() { buzz(); Store.shared.go(x.id) }
    private func choose() { UIImpactFeedbackGenerator(style: .medium).impactOccurred(); hold() }
    private var circle: some View {
        Icon(x.icon, 25, green ? Green : Purple).frame(width: 62, height: 62).background(green ? Wash : Tint, in: Circle())
            .overlay(alignment: .topTrailing) { if n > 0 { Text(n > 9 ? "٩+" : ar(n)).font(.custom(Plex.semibold.rawValue, fixedSize: 11)).foregroundStyle(.white).padding(.horizontal, 5).frame(minWidth: 19).frame(height: 19).background(Leafy, in: Capsule()).padding(2).background(SheetPaper, in: Capsule()) } }
    }
    @ViewBuilder private var face: some View {
        if seat > 0 { VStack(spacing: 8) { circle; Words(x.t, 13, .medium, lines: 2, center: true).minimumScaleFactor(0.8) }.frame(width: seat) }
        else { HStack(spacing: 11) { circle; Words(x.t, 14, .medium, lines: 3).minimumScaleFactor(0.6); Spacer(minLength: 0) } }
    }
    var body: some View {
        face.scaleEffect(down ? 0.94 : 1).animation(.spring(response: 0.24, dampingFraction: 0.6), value: down).contentShape(Rectangle())
            .onTapGesture { open() }
            .onLongPressGesture(minimumDuration: 0.42, maximumDistance: 12, perform: { choose() }, onPressingChanged: { (on: Bool) in down = on })
            .accessibilityElement(children: .ignore).accessibilityLabel(n > 0 ? x.t + "، " + ar(n) : x.t).accessibilityAddTraits(.isButton)
            .accessibilityAction { open() }.accessibilityAction(named: Text("غيّر اختصاراتك")) { choose() }
    }
}

// ───── Choosing the four ─────
struct HandySheet: View {
    @Environment(\.dismiss) private var dismiss
    let me: Me
    /// The four seats; nothing written in one that is empty.
    @State private var seats: [String]
    init(me: Me, first: [String] = []) {
        self.me = me
        let l: [String] = Handy.shared.near(me, Store.shared.data[Store.shared.home], first).map { $0.id }
        _seats = State(initialValue: l + [String](repeating: "", count: max(0, 4 - l.count)))
    }
    private var all: [Handle] { Handy.all(me, Store.shared.data[Store.shared.home]) }
    private var rest: [Handle] { all.filter { !seats.contains($0.id) } }
    var body: some View {
        SheetBox("اختصاراتك", g("أربعٌ تبقى قريبةً منك. المس لتضيف أو تُزيل", "أربعٌ تبقى قريبةً منكِ. المسي لتضيفي أو تُزيلي"), tall: true) {
            tray
            Txt("كلّ الأدوات", .medium).padding(.top, 8).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem](repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 18) { ForEach(rest) { tool($0) } }
            Btn("تمّ") { dismiss() }.padding(.top, 10)
            Line("كلّ الأدوات بشرحها", "ما تفعله كلُّ أداة", "list", act: { leave() })
        }
    }
    private func leave() { dismiss(); Task { try? await Task.sleep(for: .milliseconds(400)); if Store.shared.here != "/app/more" { Store.shared.go("/app/more") } } }
    private func change(_ f: (inout [String]) -> Void) {
        buzz(); var l: [String] = seats; f(&l)
        withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) { seats = l }
        Handy.shared.keep(l.filter { !$0.isEmpty }, me)
    }
    /// It takes the first empty seat; when none is empty, the last one's.
    private func put(_ id: String) { change { l in if let i = l.firstIndex(of: "") { l[i] = id } else { l[l.count - 1] = id } } }
    private func move(_ id: String, _ to: Int) {
        guard let from = seats.firstIndex(of: id) else { if !id.isEmpty && all.contains(where: { $0.id == id }) { change { l in l[to] = id } }; return }
        if from != to && seats.indices.contains(to) { change { l in let x: String = l.remove(at: from); l.insert(x, at: to) } }
    }

    private var tray: some View {
        HStack(alignment: .top, spacing: 0) { ForEach(0..<4, id: \.self) { i in seat(i) } }
            .padding(.top, 18).padding(.bottom, 16).background(Tint, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
    }
    private func seat(_ i: Int) -> some View {
        let id: String = seats.indices.contains(i) ? seats[i] : "", x: Handle? = all.first { $0.id == id }
        return VStack(spacing: 7) {
            if let x { taken(x, i) } else { Circle().strokeBorder(Purple.opacity(0.4), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [3, 6])).frame(width: 60, height: 60).accessibilityLabel("مكانٌ خالٍ") }
            Words(x?.t ?? " ", 13, .medium, lines: 2, center: true).minimumScaleFactor(0.75).accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity).contentShape(Rectangle())
        .dropDestination(for: String.self) { (l: [String], _: CGPoint) -> Bool in guard let k = l.first else { return false }; move(k, i); return true }
    }
    private func taken(_ x: Handle, _ i: Int) -> some View {
        Button { change { l in l[i] = "" } } label: {
            Icon(x.icon, 25, .white, weight: 1.9).frame(width: 60, height: 60).background { Circle().fill(PurpleFill).shadow(color: Below.opacity(0.26), radius: 8, y: 8) }
                .overlay(alignment: .topLeading) { Icon("minus", 13, Purple, weight: 3).frame(width: 22, height: 22).background { Circle().fill(SheetPaper).shadow(color: Below.opacity(0.3), radius: 3, y: 2) }.offset(x: -3, y: -3) }
                .contentShape(Circle())
        }
        .buttonStyle(Sunk()).draggable(x.id).accessibilityLabel(x.t).accessibilityHint("المس لتزيلها")
        .accessibilityAction(named: Text("قدّمها")) { if i > 0 { move(x.id, i - 1) } }.accessibilityAction(named: Text("أخّرها")) { if i < 3 { move(x.id, i + 1) } }
    }
    private func tool(_ x: Handle) -> some View {
        Button { put(x.id) } label: {
            VStack(spacing: 7) { Icon(x.icon, 23).frame(width: 56, height: 56).background(Tint, in: Circle()); Words(x.t, 13, .medium, lines: 2, center: true).minimumScaleFactor(0.75) }.frame(maxWidth: .infinity).contentShape(Rectangle())
        }.buttonStyle(Sunk()).accessibilityHint("المس لتضيفها")
    }
}
