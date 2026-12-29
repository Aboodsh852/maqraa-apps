import SwiftUI

let ADMIN_TOOLS: [(String, String, String)] = [("/app/report", "chart", "نبض المقرأة"), ("/app/announce", "horn", "الرسائل"), ("/app/automation", "bolt", "العمل التلقائي")]
private struct Col<C: View>: View { @ViewBuilder var content: () -> C; var body: some View { VStack(alignment: .leading, spacing: 15) { content() } } }
@MainActor private func homeAgain() { Store.shared.refresh(Store.shared.home) }
private func hoursText(_ ms: Int) -> String { ar(Double(ms / 360_000) / 10) }

// ───── The maqraa today ─────
struct AdminToday: View {
    private let requests = "/admin/requests", wants = "/admin/wants", report = "/admin/report?days=30"
    var body: some View {
        Page(Store.shared.home, requests, wants, report) { Load(Store.shared.home) { d in AdminDay(d: d) } }
            .task { await Store.shared.load(requests); await Store.shared.load(wants); await Store.shared.load(report) }
    }
}
private struct Want { let title, sub, icon, href: String }
private struct AdminDay: View {
    let d: J
    @State private var all = false
    @State private var whole = false
    private var now: Int { Store.shared.tick }
    private var list: [Meet] { agenda(d["halaqat"].list, midnight(now), midnight(now) + DAY, now, d["met"].list, d["excuses"].list) }
    var body: some View {
        let l = list
        Col { banner; facts(l); needsCard(needs(l)); line(l); pulse; StartCard(d: d); LettersLine(title: "رسائل اليوم جاهزة", sub: "تذكير اللقاءات، ومن يغيب، ومن يُشكر"); MoreLine() }
    }
    /// What waits for his decision, the answers already chosen.
    private var banner: some View {
        let asked: [J] = Store.shared.data["/admin/requests"]?["requests"].list ?? []
        let wanted: [J] = Store.shared.data["/admin/wants"]?["wants"].list ?? []
        let alone: Int = d["unplaced"].list.count
        let fit: Int = wanted.filter { !$0["suggest"].no }.count
        var names: [String] = []
        if !asked.isEmpty { names.append("طلبات") }
        if alone > 0 { names.append("بلا شيخ") }
        if !wanted.isEmpty { names.append("يريدون شيخًا آخر") }
        return DeckBanner(asked.count + fit + alone, names.joined(separator: "، ") + ". والمقترح جاهز")
    }
    @ViewBuilder private var pulse: some View {
        if let r = Store.shared.data["/admin/report?days=30"] { PulseLine(n: pulseOf(r, nil).score) }
    }
    private func facts(_ l: [Meet]) -> some View {
        let held: Int = l.filter { $0.state != "off" }.count
        let live: Int = l.filter { $0.state == "live" }.count
        let done: Int = l.filter { $0.state == "done" || $0.state == "away" }.count
        var f: [Fact] = []
        f.append(Fact(ar(held), "لقاءات اليوم", "calendar", act: { Store.shared.go("/app/calendar") }))
        f.append(Fact(ar(live), "تجري الآن", "live", true))
        f.append(Fact(ar(done), "تمّت", "check", true))
        f.append(Fact(ar(d["counts"]["students"].i), "طالبًا", "people", act: { Store.shared.go("/app/people") }))
        return Facts(f)
    }
    private func needs(_ l: [Meet]) -> [Want] {
        let c = d["counts"], late = c["supervisors"].i - c["ready"].i, inv = c["invited"].i
        var out: [Want] = []
        for x in l where x.state == "late" && now - x.at > 5 * MIN { out.append(Want(title: "لم يُفتح لقاء \(x.who)", sub: "\(x.h["supervisor"].s)، مضى \(minutes((now - x.at) / MIN))", icon: "clock", href: "/app/people/\(x.h["student"]["id"].s)")) }
        let alone: Int = d["unplaced"].list.count
        if alone > 0 { out.append(Want(title: count(alone, "طالبٌ بلا شيخ", "طالبان بلا شيخ", "طلابٌ بلا شيخ", "طالبًا بلا شيخ"), sub: "اختر لهم من «الناس»", icon: "people", href: "/app/people?alone")) }
        for h in d["halaqat"].list where !h["student"].no && h["times"].list.isEmpty && h["next"].no { out.append(Want(title: "\(h["student"]["name"].s) بلا موعد", sub: "مع \(h["supervisor"].s)", icon: "calendar", href: "/app/people/\(h["student"]["id"].s)")) }
        if late > 0 { out.append(Want(title: count(late, "شيخٌ لم يحدّد أوقاته", "شيخان لم يحدّدا أوقاتهما", "مشايخ لم يحدّدوا أوقاتهم", "شيخًا لم يحدّدوا أوقاتهم"), sub: "بأوقاتهم تُقترح المواعيد", icon: "clock", href: "/app/people")) }
        if inv > 0 { out.append(Want(title: count(inv, "حسابٌ لم يُفعَّل", "حسابان لم يُفعَّلا", "حسابات لم تُفعَّل", "حسابًا لم يُفعَّل"), sub: "أعد إرسال رابط الدعوة", icon: "key", href: "/app/people?new")) }
        for x in d["leaves"].list { let one = x["id"].yes; out.append(Want(title: x["name"].s + (one ? " في إجازة" : ""), sub: "من \(day(x["from"].i)) إلى \(day(x["to"].i - 1))", icon: "calendar", href: one ? "/app/people/\(x["id"].s)" : "/app/calendar")) }
        return out
    }
    @ViewBuilder private func needsCard(_ l: [Want]) -> some View { if !l.isEmpty { Card { Head("انظر في هذه", "", "eye", true); WantRows(l: all ? l : Array(l.prefix(3))); if l.count > 3 && !all { LinkBtn("وغيرها \(ar(l.count - 3))") { all = true } } } } }
    private func line(_ l: [Meet]) -> some View {
        let from = max(0, (l.firstIndex { $0.open } ?? 0) - 2), shown = whole || l.count <= 9 ? l : Array(l.dropFirst(from).prefix(9))
        return Card {
            Head(l.isEmpty ? "لا لقاءات اليوم" : meetingsText(l.count), "كلّ طالبٍ مع شيخه", "day")
            if !l.isEmpty { Agenda(shown, sub: { $0.h["supervisor"].yes ? $0.h["supervisor"].s : "بلا شيخ" }, pick: { Store.shared.go("/app/people/\($0.h["student"]["id"].s)") }) }
            if shown.count < l.count { Btn("اليوم كلّه، \(meetingsText(l.count))", .soft, small: true) { whole = true } }
            if l.count > 1 { Btn("اعرضه لوحةً لكلّ شيخ", .soft, icon: "table", small: true) { Store.shared.go("/app/board") } }
        }
    }
}
private struct WantRows: View {
    let l: [Want]
    var body: some View { VStack(spacing: 0) { ForEach(Array(l.enumerated()), id: \.offset) { x in if x.offset > 0 { Sep() }; row(x.element) } } }
    private func row(_ x: Want) -> some View { Line(x.title, x.sub, x.icon, act: { if let q = x.href.split(separator: "?").dropFirst().first { Store.shared.text = "=" + String(q) }; Store.shared.go(x.href) }) }
}
/// The pulse in one line; the rest of it on its own page.
private struct PulseLine: View {
    let n: Int
    var body: some View {
        TapCard(pad: 14, act: { Store.shared.go("/app/report") }) {
            HStack(spacing: 14) { Ring(Double(n) / 100, 56, 6) { Txt(ar(n), .small) }; VStack(alignment: .leading, spacing: 1) { Txt("نبض المقرأة", .medium); Txt("الحضور والمقاعد وتقارير الشهر", .caption) }.frame(maxWidth: .infinity, alignment: .leading); Icon("next", 17) }
        }
    }
}

/// A specialty, then a sheikh from those suggested, then the times free with him. The best is already chosen.
struct PlaceSheet: View {
    let who, name, label: String
    let pair: J?
    let later: (() -> Void)?
    let save: ([String: Any?]) async throws -> Void
    @State private var k: String
    @State private var sheikh: String
    @State private var len: Int
    @State private var v: [Time]
    @State private var choosing = false
    @State private var w = Work()
    @Environment(\.dismiss) private var dismiss
    init(who: String, name: String, first: String = "hifz", pair: J? = nil, label: String, later: (() -> Void)? = nil, save: @escaping ([String: Any?]) async throws -> Void) {
        self.who = who; self.name = name; self.label = label; self.pair = pair; self.later = later; self.save = save
        _k = State(initialValue: pair?["kind"].s ?? first); _sheikh = State(initialValue: pair?["supervisorId"].s ?? "")
        _len = State(initialValue: pair?["duration"].i ?? 0); _v = State(initialValue: pair?["times"].times ?? [])
    }
    private var url: String { "/admin/match?student=\(who)&kind=\(k)" + (len > 0 ? "&len=\(len)" : "") + (pair.map { "&except=\($0["id"].s)" } ?? "") }
    var body: some View {
        SheetBox(name, "اختصاصٌ، ثم شيخٌ، ثم مواعيده") {
            Seg(KINDS.map { ($0.key, $0.label) }, k) { k = $0; sheikh = ""; v = []; len = 0 }
            Load(url) { d in content(d).onAppear { best(d) } }.id(k)
            if let later { Btn("اقبله الآن وضعه لاحقًا", .soft) { dismiss(); later() } }
        }
    }
    private func best(_ d: J) { if sheikh.isEmpty, let s = d["sheikhs"].list.first(where: { !$0["other"].yes }) { pick(s) } }
    private func pick(_ s: J) { sheikh = s["id"].s; if len == 0 { len = s["lesson"].i }; v = s["times"].times; choosing = false }
    private func content(_ d: J) -> some View {
        let l = d["sheikhs"].list
        return VStack(alignment: .leading, spacing: 13) {
            if !d["guardian"].yes { Warn("لم يأذن وليّ أمره بأن يلتقي شيخه منفردًا. سجّل إذنه في ملفّه أوّلًا.", "shield") }
            else if l.isEmpty { Warn("لا شيخ في هذا الاختصاص بعد. أضِف من «الناس».") }
            else if let s = l.first(where: { $0["id"].s == sheikh }), !choosing { chosen(s, l.count > 1) }
            else { Rows(l) { option($0) } }
        }
    }
    @ViewBuilder private func chosen(_ s: J, _ many: Bool) -> some View {
        Line(s["name"].s, "\(studentsText(s["students"].i))، والخالي عنده \(ar(s["free"].i))", ava: s["name"].s) { if many { LinkBtn("غيّره") { choosing = true } } }
        Seg(LENGTHS.map { ($0, "\(ar($0)) د") }, len) { len = $0 }
        TimesPick(s["weekly"].times, v, any: true, set: { v = $0 })
        Btn(v.isEmpty ? "اختر مواعيده" : "\(label): \(timesText(v))", .go, on: (!v.isEmpty || pair != nil) && !w.busy, act: send)
    }
    private func send() { let b: [String: Any?] = ["supervisor": sheikh, "kind": k, "duration": len, "times": v], job = save; w.run("", then: { dismiss() }) { try await job(b) } }
    private func option(_ s: J) -> some View {
        let t = s["other"].yes ? "ليس في اختصاصه المسجّل" : s["times"].list.isEmpty ? "لا وقت عنده يناسبه" : timesText(s["times"].times)
        return Line(s["name"].s, "\(t)\n\(studentsText(s["students"].i))، والخالي \(ar(s["free"].i))", ava: s["name"].s, act: { pick(s) }) { if s["fit"].yes { Pill("يناسبه", Wash) } }
    }
}

// ───── Invitations: a link that works once ─────
private struct Invites: Identifiable { let id = UUID(); let list: [J] }
func inviteText(_ x: J) -> String {
    let f = x["gender"].s == "f"
    var t = "السلام عليكم \(x["name"].s)\n\(f ? "قُبلتِ" : "قُبلتَ") في مقرأة الارتقاء."
    if !x["times"].list.isEmpty { t += "\nموعدك: \(timesText(x["times"].times)) (توقيت الأردن)." }
    t += "\nرقم \(f ? "دخولكِ" : "دخولك"): \(x["code"].s)"
    t += "\n\(f ? "افتحي الرابط واختاري كلمة مروركِ" : "افتح الرابط واختر كلمة مرورك") (يعمل مرّةً واحدة):"
    return t + "\n\(Api.site)/app/activate#\(x["token"].s)"
}
/// One invitation on its page; several, one after another.
private struct InvitesSheet: View {
    let list: [J], title: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        if list.count > 1 { Courier(title: title, letters: list.map { inviteLetter($0) }, close: { dismiss() }) } else { InviteSheet(list: list) }
    }
}
struct InviteSheet: View {
    let list: [J]
    @Environment(\.dismiss) private var dismiss
    init(list: [J]) { self.list = list }
    var body: some View {
        SheetBox(list.count > 1 ? "دعواتهم جاهزة" : "دعوة \(list.first?["name"].s ?? "") جاهزة", "كلّ رابطٍ يعمل مرّةً واحدة، ولن يظهر هنا ثانيةً") {
            ForEach(list.map { Item($0) }) { card($0.j) }
            Btn("أرسلتها كلّها", .soft) { dismiss() }
        }.interactiveDismissDisabled()
    }
    private func card(_ x: J) -> some View {
        let phone = x["phone"].s
        return Card(pad: 13) {
            Line(x["name"].s, "رقم الدخول \(ar(x["code"].s))", ava: x["name"].s, f: x["gender"].s == "f")
            HStack(spacing: 9) {
                Btn("انسخ رسالته", .soft, icon: "copy", small: true) { copyText(inviteText(x)) }
                Btn(phone.isEmpty ? "أرسل" : "واتساب", .go, icon: "send", small: true) { if phone.isEmpty { share(inviteText(x)) } else { whatsapp(phone, inviteText(x)) } }
            }
        }
    }
}

// ───── Requests ─────
struct RequestsScreen: View {
    private let url = "/admin/requests", wants = "/admin/wants"
    @State private var place: Item?
    @State private var want: Item?
    @State private var made: Invites?
    @State private var asking: Asking?
    @State private var w = Work()
    private func again() { Store.shared.refresh(url, wants, Store.shared.home) }
    private func suggested(_ r: J) -> [String: Any?] { let s = r["suggest"]; return ["supervisor": s["supervisor"].s, "kind": r["kind"].s, "duration": s["duration"].i, "times": s["times"].times] }
    var body: some View {
        Page(url, wants) {
            WantsCard(url: wants, choose: { want = $0 }, refuse: refuse)
            Load(url) { d in list(d["requests"].list) }
        }
        .ask($asking)
        .sheet(item: $made) { InvitesSheet(list: $0.list, title: "أرسل دعواتهم") }
        .sheet(item: $place) { placing($0) }
        .sheet(item: $want) { wanting($0) }
    }
    private func placing(_ r: Item) -> some View {
        PlaceSheet(who: r.id, name: r.j["name"].s, first: r.j["kind"].s, label: "اقبله", later: { accept([(r.j, nil)]) }) { p in let x = try await Api.post("/admin/requests/\(r.id)/accept", ["place": p]); Task { await show([x]) } }
    }
    private func wanting(_ s: Item) -> some View {
        let student = s.j["student"].s
        return PlaceSheet(who: student, name: s.j["name"].s, first: s.j["kind"].s, label: "ضعه") { p in
            var b = p; b["student"] = student
            try await Api.post("/admin/halaqat", b); try await Api.post("/admin/wants/\(s.id)", ["ok": true]); await placed()
        }
    }
    @MainActor private func placed() { Store.shared.tell("وُضع مع شيخه، ووصلهما الخبر."); again() }
    /// The sheet that was open leaves first, then the invitations come.
    @MainActor private func show(_ l: [J]) async { again(); if l.isEmpty { return }; try? await Task.sleep(for: .milliseconds(700)); made = Invites(list: l) }
    private func accept(_ l: [(J, [String: Any?]?)]) {
        w.run {
            var out: [J] = []
            for (r, p) in l {
                do { out.append(try await Api.post("/admin/requests/\(r["id"].s)/accept", ["place": p])) } catch { let t = "\(r["name"].s): \(say(error))"; await Store.shared.tell(t, true) }
            }
            await show(out)
        }
    }
    private func list(_ l: [J]) -> some View {
        let fit = l.filter { $0["suggest"]["fit"].yes }
        return Col {
            if fit.count > 1 { Btn("اقبل \(ar(fit.count)) بمواعيدهم المقترحة", icon: "bolt", on: !w.busy) { accept(fit.map { ($0, suggested($0)) }) } }
            if l.isEmpty { Card { Nothing("inbox", "لا طلبات جديدة") } }
            ForEach(l.map { Item($0) }) { r in RequestCard(r: r.j, busy: w.busy, change: { place = r }, accept: { yes(r) }, decline: { no(r) }) }
        }
    }
    private func yes(_ r: Item) { if !r.j["suggest"].no { accept([(r.j, suggested(r.j))]) } else if r.j["child"].yes && !r.j["solo_ok"].yes { accept([(r.j, nil)]) } else { place = r } }
    private func no(_ r: Item) { asking = Asking("رفض طلب \(r.j["name"].s)؟", "لا يصله شيء من المقرأة، فراسله إن شئت.", "ارفضه") { w.run("", then: again) { try await Api.post("/admin/requests/\(r.id)/decline") } } }
    private func refuse(_ s: Item) { asking = Asking("الاعتذار عن طلب \(s.j["name"].s)؟", "يصله الخبر.", "اعتذر") { w.run("وصله الخبر.", then: again) { try await Api.post("/admin/wants/\(s.id)", ["ok": false]) } } }
}
private struct WantsCard: View {
    let url: String
    let choose: (Item) -> Void, refuse: (Item) -> Void
    var body: some View {
        let l = Store.shared.data[url]?["wants"].list ?? []
        VStack(spacing: 0) { if !l.isEmpty { Card { Head("يريدون شيخًا آخر", "طلابٌ عندنا، في اختصاصٍ ثانٍ", "plus", true); ForEach(l.map { Item($0) }) { row($0) } } } }
            .task { await Store.shared.load(url) }
    }
    private func about(_ x: J) -> String {
        let s = x["suggest"].orNil.map { "\($0["name"].s)، \(timesText($0["times"].times))" } ?? "لا شيخ خاليًا في وقته الآن"
        return x["note"].yes ? "\(s). قال: \(x["note"].s)" : s
    }
    @ViewBuilder private func row(_ s: Item) -> some View {
        Sep()
        Line("\(s.j["name"].s): \(kind(s.j["kind"].s).label)", about(s.j), ava: s.j["name"].s, f: s.j["gender"].s == "f")
        HStack(spacing: 9) { Btn("اختر له", .go, small: true) { choose(s) }; Btn("اعتذر", .soft, small: true) { refuse(s) } }
    }
}
private struct RequestCard: View {
    let r: J, busy: Bool
    let change: () -> Void, accept: () -> Void, decline: () -> Void
    private var wish: String {
        let p = r["prefs"], days: Int = p["days"].i, key: String = p["part"].s
        let part: String = PARTS.first { $0.0 == key }?.1 ?? ""
        let often: String = count(p["week"].i, "مرّةً", "مرّتين", "مرّات", "مرّةً")
        var t: String = "يريد " + kind(r["kind"].s).label + ". يناسبه " + part
        t += "، " + often + " في الأسبوع"
        if days != 127 {
            var names: [String] = []
            for d in 0..<7 where (days >> d) & 1 == 1 { names.append(DAYS[d]) }
            t += "، " + names.joined(separator: "، ")
        }
        return t + "."
    }
    var body: some View {
        Card {
            person
            Txt(wish)
            if r["child"].yes { Txt(guardian) }
            if r["note"].yes { Note(r["note"].s) }
            suggestion
            choices
        }
    }
    private var person: some View {
        let name = r["name"].s, f = r["gender"].s == "f", phone = r["phone"].s
        let sub: String = audience(r["gender"].s, r["child"].yes) + "، " + whenText(r["created_at"].i)
        return Line(name, sub, ava: name, f: f) { Round("send", "واتساب", fill: Tint) { whatsapp(phone) } }
    }
    private var guardian: String { "وليّ أمره " + r["guardian_name"].s + (r["solo_ok"].yes ? "، وأذن باللقاء الفرديّ" : "، ولم يأذن باللقاء الفرديّ بعد") }
    private var choices: some View {
        let yes: String = r["suggest"].no ? "اقبله" : "اقبله بهذا"
        return HStack(spacing: 9) { Btn(yes, .go, small: true, on: !busy, act: accept); Btn("اعتذر", .soft, small: true, act: decline) }
    }
    @ViewBuilder private var suggestion: some View {
        if let s = r["suggest"].orNil { Button(action: change) { suggested(s) }.buttonStyle(.plain) }
        else { Warn(r["child"].yes && !r["solo_ok"].yes ? "اللقاء فرديّ، فيُطلب إذن وليّ أمره قبل أن يوضع مع شيخ." : "لا شيخ خاليًا في وقته واختصاصه الآن.") }
    }
    private func suggested(_ s: J) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) { Txt(s["fit"].yes ? "المقترح له" : "أقرب ما وُجد له", .caption); Txt(s["name"].s, .medium); Txt("\(timesText(s["times"].times))، \(ar(s["duration"].i)) د", .caption) }
            Spacer()
            Icon("edit", 19)
        }.padding(14).background(Tint, in: RoundedRectangle(cornerRadius: 18))
    }
}

// ───── Every sheikh's calendar ─────
struct AdminCalendar: View {
    @State private var who = "first"
    @State private var closing = false
    private var url: String { "/admin/halaqat?s=\(who)" }
    var body: some View {
        Page(url) {
            Btn("إجازة المقرأة", .soft, icon: "calendar", small: true) { closing = true }
            Load(url, every: 120) { d in content(d).onAppear { if who == "first", let s = d["sheikhs"].list.first { who = s["id"].s } } }
        }
        .sheet(isPresented: $closing) { ClosureSheet(saved: { Store.shared.refresh(url, Store.shared.home) }) }
    }
    private func content(_ d: J) -> some View {
        let l = d["sheikhs"].list
        return Col {
            if l.isEmpty { Card { Nothing("people", "لا مشايخ بعد", "أضِف شيخًا من «الناس»، ثم يحدّد أوقاته.") } }
            else { Side { ForEach(l.map { Item($0) }) { x in Chip(x.j["name"].s, x.id == who) { who = x.id } } } }
            if let s = l.first(where: { $0["id"].s == who }) { week(d, s) }
        }
    }
    @ViewBuilder private func week(_ d: J, _ s: J) -> some View {
        let mine = d["halaqat"].list.filter { $0["supervisorId"].s == s["id"].s }
        Txt(s["hours"].list.isEmpty ? "لم يحدّد أوقاته بعد." : "\(studentsText(mine.count))، والخالي \(ar(freeCount(s["hours"].list, mine, s["lesson"].i)))", .small)
        WeekView(pairs: mine, hours: s["hours"].list, leaves: s["leaves"].list, lesson: s["lesson"].i, met: d["met"].list, sorry: d["excuses"].list, sub: { kind($0.h["kind"].s).label }, f: s["gender"].s == "f", pick: { Store.shared.go("/app/people/\($0.h["student"]["id"].s)") })
            .id(s["id"].s)
    }
    private struct Busy { let d: Int, a: Int, b: Int }
    /// How many of his usual meetings still fit in a week.
    private func freeCount(_ hours: [J], _ mine: [J], _ len: Int) -> Int {
        guard len > 0 else { return 0 }
        var taken: [Busy] = [], n = 0
        for h in mine { for t in h["times"].times { taken.append(Busy(d: t.d, a: t.m, b: t.m + h["duration"].i)) } }
        for x in hours {
            let a = x["a"].i, b = x["b"].i, busy = taken.filter { $0.d == x["d"].i && $0.b > a && $0.a < b }.sorted { $0.a < $1.a }
            var at = a
            for y in busy + [Busy(d: 0, a: b, b: b)] { while at + len <= y.a { n += 1; at += len }; at = max(at, (y.b + 4) / 5 * 5) }
        }
        return n
    }
}
private struct ClosureSheet: View {
    let saved: () -> Void
    private let url = "/admin/closures"
    @State private var t = ""
    @State private var a = midnight(nowMs()) + DAY
    @State private var b = midnight(nowMs()) + 3 * DAY
    @State private var w = Work()
    @Environment(\.dismiss) private var dismiss
    init(saved: @escaping () -> Void) { self.saved = saved }
    var body: some View {
        SheetBox("إجازة المقرأة", "تسقط لقاءات المشايخ كلّهم فيها، ويصل الخبر") {
            Load(url) { d in Rows(d["closures"].list) { x in Line(x["title"].s, "من \(day(x["from"].i)) إلى \(day(x["to"].i - 1))", "calendar") { LinkBtn("ألغِها", on: !w.busy) { drop(x["id"].s) } } } }
            Wrap { ForEach(["عيد الفطر", "عيد الأضحى", "عطلةٌ رسميّة", "إجازةٌ بين الفصلين"], id: \.self) { x in Chip(x, t == x) { t = x } } }
            Field("المناسبة", $t, max: 80)
            HStack(spacing: 9) { DateField("من", a) { a = $0; if b < $0 { b = $0 } }; DateField("إلى", b) { b = $0 } }
            Btn("سجّلها وأخبرهم", .go, on: t.trimmingCharacters(in: .whitespaces).count > 1 && b >= a && !w.busy, act: send)
        }
    }
    private func send() { let body: [String: Any?] = ["title": t.trimmingCharacters(in: .whitespaces), "from": a, "to": b + DAY]; w.run("سُجّلت، ووصل الخبر أصحابها.", then: { saved(); dismiss() }) { try await Api.post("/admin/closures", body) } }
    private func drop(_ id: String) { w.run("عادت اللقاءات إلى مواعيدها.", then: { Store.shared.refresh(url); saved() }) { try await Api.post("/admin/closures/\(id)/remove") } }
}

// ───── The people ─────
struct PeopleScreen: View {
    private struct Bulk: Identifiable { let id = UUID(); let text: String }
    @State private var role = "student"
    @State private var find = ""
    @State private var only = ""
    @State private var ways = false
    @State private var adding = false
    @State private var bulk: Bulk?
    @State private var made: Invites?
    @State private var w = Work()
    private var url: String { "/admin/people?role=\(role)" }
    private var addText: String { role == "student" ? "طالبٌ جديد" : role == "supervisor" ? "شيخٌ جديد" : "مديرٌ جديد" }
    var body: some View {
        Page(url) {
            Seg([("student", "الطلاب"), ("supervisor", "المشايخ"), ("admin", "الإدارة")], role) { role = $0; find = ""; only = "" }
            Field("ابحث بالاسم أو الرقم", $find)
            Btn(addText, icon: "plus") { if role == "student" { ways = true } else { adding = true } }
            if role == "student" { sieve }
            Load(url) { d in list(d["people"].list) }
        }
        .onAppear { take() }.onChange(of: Store.shared.text) { take() }
        .sheet(isPresented: $ways) { waysSheet }
        .sheet(isPresented: $adding) { AddPerson(role: role, title: addText, done: added) }
        .sheet(item: $bulk) { b in BulkSheet(first: b.text, saved: { Store.shared.refresh(url) }) }
        .sheet(item: $made) { InvitesSheet(list: $0.list, title: "دعواتهم جاهزة") }
    }
    /// Those who were invited and have not come in yet.
    private var waiting: [J] { (Store.shared.data[url]?["people"].list ?? []).filter { $0["status"].s == "invited" } }
    private static func held(_ p: J, _ k: String) -> Bool { k == "alone" ? !p["places"].yes : k == "new" ? p["status"].s == "invited" : true }
    /// Those who need something, one touch away.
    private var sieve: some View {
        let l: [J] = Store.shared.data[url]?["people"].list ?? [], ways: [(String, String)] = [("", "الكلّ"), ("alone", "بلا شيخ"), ("new", "لم يُفعَّل")]
        return Side { ForEach(ways, id: \.0) { k in Chip(k.0.isEmpty || l.isEmpty ? k.1 : k.1 + " " + ar(l.filter { Self.held($0, k.0) }.count), only == k.0) { only = k.0 } } }
    }
    private var waysSheet: some View {
        let out: [J] = waiting
        return SheetBox("إضافة طلاب") {
            Line("طالبٌ واحد", "اسمه وهاتفه، وتُجهَّز دعوته", "plus", true, act: { after { adding = true } }); Sep()
            Line("عدّةٌ معًا", "الصق الأسماء والأرقام دفعةً واحدة", "people", act: { after { bulk = Bulk(text: "") } })
            if !out.isEmpty { Sep(); Line("أعد " + count(out.count, "دعوةً واحدة", "دعوتين", "دعوات", "دعوة"), "لمن لم يفعّل حسابه بعد", "send", act: { after { if !w.busy { again(out) } } }) }
        }
    }
    /// This sheet must be gone before the next one comes.
    private func after(_ then: @escaping @MainActor () -> Void) { ways = false; Task { @MainActor in try? await Task.sleep(for: .milliseconds(600)); then() } }
    /// A new link closes the old one, so what was made is shown even if the rest could not be.
    private func again(_ l: [J]) {
        w.run {
            var out: [J] = []
            for p in l.prefix(30) {
                let path: String = "/admin/people/" + p["id"].s + "/invite"
                do { out.append(try await Api.post(path)) } catch { if out.isEmpty { throw error }; Store.shared.tell(say(error), true); break }
            }
            made = Invites(list: out)
        }
    }
    /// «أضف طلابًا …», said to the helper: its sheet must be gone before this one comes.
    private func take() {
        let t: String = Store.shared.text
        if t.hasPrefix("=") { Store.shared.text = ""; role = "student"; only = String(t.dropFirst()); return }
        if !t.hasPrefix("+") { return }
        Store.shared.text = ""
        Task { try? await Task.sleep(for: .milliseconds(600)); bulk = Bulk(text: String(t.dropFirst())) }
    }
    private func added(_ x: J) { Store.shared.refresh(url); Task { try? await Task.sleep(for: .milliseconds(700)); made = Invites(list: [x]) } }
    private func list(_ all: [J]) -> some View {
        let raw = find.trimmingCharacters(in: .whitespaces), k = Quran.plain(raw), some = role == "student" ? all.filter { Self.held($0, only) } : all
        let l = raw.isEmpty ? some : some.filter { Quran.plain($0["name"].s).contains(k) || $0["code"].s.contains(raw) }
        return LazyVStack(spacing: 12) {
            if l.isEmpty { Card { Nothing("people", find.isEmpty ? "لا أحد بعد" : "لا أحد بهذا الاسم") } }
            ForEach(l.map { Item($0) }) { PersonRow(p: $0.j, role: role) }
        }
    }
}
private struct PersonRow: View {
    let p: J, role: String
    private var sub: String {
        if role == "admin" { return "الإدارة" }
        if role == "student" { return p["places"].yes ? "مع \(p["places"].s)" : "بلا شيخ" }
        let k = kindsOf(p["kinds"].s).map { $0.label }.joined(separator: "، "), time = p["open"].yes ? "، شُغل \(ar(min(100, pct(p["booked"].i, p["open"].i))))٪ من وقته" : "، لم يحدّد أوقاته"
        return "\(k.isEmpty ? "لم يُحدَّد اختصاصه" : k)\n\(studentsText(p["students"].i))\(time)"
    }
    private var state: String { switch p["status"].s { case "suspended": return "موقوف"; case "invited": return "لم يُفعَّل"; default: return role == "student" ? audience(p["gender"].s, p["child"].yes) : ar(p["code"].s) } }
    var body: some View { Card(pad: 12) { Line(p["name"].s, sub, ava: p["name"].s, f: p["gender"].s == "f", act: { Store.shared.go("/app/people/\(p["id"].s)") }) { Pill(state) } } }
}
private struct AddPerson: View {
    let role, title: String
    let done: (J) -> Void
    @State private var who = 0
    @State private var name = ""
    @State private var phone = ""
    @State private var guardian = ""
    @State private var consent = false
    @State private var solo = false
    @State private var kinds: Set<String> = []
    @State private var prefs = Prefs()
    @State private var w = Work()
    @Environment(\.dismiss) private var dismiss
    init(role: String, title: String, done: @escaping (J) -> Void) { self.role = role; self.title = title; self.done = done }
    private var student: Bool { role == "student" }
    private var child: Bool { student && who >= 2 }
    private var whos: [(Int, String)] { let all = [(0, "رجل"), (1, "امرأة"), (2, "ولد"), (3, "بنت")]; return student ? all : Array(all.prefix(2)) }
    private func long(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespaces).count > 1 }
    private var ready: Bool { long(name) && (!child || (consent && long(guardian))) && !w.busy }
    var body: some View {
        SheetBox(title, "يصله رابطٌ يضع به كلمة مروره بنفسه") {
            Tiles(whos, whos.count, on: { $0 == who }, pick: { who = $0 })
            Field("الاسم", $name, max: 80)
            Field("الهاتف (واتساب)", $phone, max: 20, type: .phonePad, ltr: true)
            if role == "supervisor" { specialties }
            if child { family }
            if student { PrefsPick(prefs, set: { prefs = $0 }) }
            Btn("أضف وأنشئ الدعوة", .go, on: ready, act: add)
        }
    }
    @ViewBuilder private var specialties: some View { Txt("الاختصاص", .small); Wrap { ForEach(KINDS, id: \.key) { x in Chip(x.label, kinds.contains(x.key), icon: x.icon) { flip(x.key) } } } }
    private func flip(_ k: String) { if kinds.contains(k) { kinds.remove(k) } else { kinds.insert(k) } }
    @ViewBuilder private var family: some View {
        Field("اسم وليّ الأمر", $guardian, max: 80)
        Check("وافق وليّ أمره على انضمامه", on: consent, set: { consent = $0 })
        Check("وأذن أن يلتقي شيخه وحده", on: solo, set: { solo = $0 })
    }
    private func add() {
        var b: [String: Any?] = ["role": role, "name": name, "gender": who % 2 == 0 ? "m" : "f", "phone": phone]
        if role == "supervisor" { b["kinds"] = Array(kinds) }
        if student { b["goal"] = "hifz"; b["prefs"] = prefs.body; b["child"] = child }
        if child { b["guardian"] = guardian; b["consent"] = consent; b["solo"] = solo }
        let body = b
        w.run { let x = try await Api.post("/admin/people", body); await finish(x) }
    }
    @MainActor private func finish(_ x: J) { dismiss(); done(x) }
}

// ───── One person's file ─────
struct PersonScreen: View {
    let id: String
    private var url: String { "/admin/people/\(id)" }
    var body: some View { Page(url) { Load(url) { d in content(d) } } }
    private func content(_ d: J) -> some View {
        let p = d["person"], role = p["role"].s
        return Col {
            PersonTop(p: p)
            if role == "student" { StudentFile(id: id, d: d) }
            if role == "supervisor" { SheikhFile(id: id, d: d) }
            AccountActs(id: id, p: p)
        }
    }
}
private struct PersonTop: View {
    let p: J
    private var what: String { let f = p["gender"].s == "f"; switch p["role"].s { case "student": return audience(p["gender"].s, p["child"].yes); case "supervisor": return f ? "شيخة" : "شيخ"; default: return "الإدارة" } }
    var body: some View {
        Hero {
            HStack(spacing: 14) { Ava(p["name"].s, p["gender"].s == "f", 66); VStack(alignment: .leading) { Txt(p["name"].s, .headline); Txt("\(what)، رقم الدخول \(ar(p["code"].s))") }; Spacer() }
            if p["status"].s != "active" { Pill(p["status"].s == "suspended" ? "موقوف" : "لم يُفعَّل", Solid, .white) }
            if p["phone"].yes { Btn(p["phone"].s, .light, icon: "send", small: true) { whatsapp(p["phone"].s) } }
        }
    }
}
private struct StudentFile: View {
    let id: String, d: J
    @State private var place: Item?
    @State private var fresh = false
    @State private var asking: Asking?
    @State private var w = Work()
    init(id: String, d: J) { self.id = id; self.d = d }
    private var p: J { d["person"] }
    private func again() { Store.shared.refresh("/admin/people/\(id)", Store.shared.home) }
    var body: some View {
        let l = d["halaqat"].list
        Col {
            ForEach(l.map { Item($0) }) { pair($0) }
            Btn(l.isEmpty ? "ضعه مع شيخ" : "أضف له شيخًا آخر", l.isEmpty ? .main : .soft, icon: "plus") { fresh = true }
            Tools([("/app/people/\(id)/month", "table", "تقرير الشهر")])
            if p["child"].yes { GuardianCard(id: id, p: p, again: again) }
            Came(d["meetings"].list)
            ForEach(d["turns"].list.map { Item($0) }) { TurnCard($0.j) }
        }
        .ask($asking)
        .sheet(item: $place) { h in PlaceSheet(who: id, name: p["name"].s, pair: h.j, label: "احفظ") { b in try await Api.post("/admin/halaqat/\(h.id)", b); await told("حُفظت، ووصلهما الخبر.") } }
        .sheet(isPresented: $fresh) { PlaceSheet(who: id, name: p["name"].s, label: "ضعه") { x in var b = x; b["student"] = id; try await Api.post("/admin/halaqat", b); await told("وُضع مع شيخه، ووصلهما الخبر.") } }
    }
    @MainActor private func told(_ t: String) { Store.shared.tell(t); again() }
    private func pair(_ x: Item) -> some View {
        let h = x.j, k = kind(h["kind"].s), live = h["liveAt"].yes
        return Card {
            Head(h["supervisor"].yes ? h["supervisor"].s : "بلا شيخ", "\(k.label)، \(minutes(h["duration"].i))", k.icon, true) { if live { Pill("الآن", Leafy, .white) } }
            Txt(timesText(h["times"].times), .medium)
            Txt(h["next"].yes ? "القادم \(whenText(h["next"].i))" : "لا لقاء قادم", .caption)
            if live && Store.shared.me?.gender == p["gender"].s { Btn("ادخل مستمعًا", .go, icon: "ear", small: true) { Store.shared.go("/app/live/\(x.id)") } }
            HStack(spacing: 9) { Btn("الشيخ والمواعيد", .soft, icon: "edit", small: true) { place = x }; Btn("أنهِ المتابعة", .soft, small: true) { end(x.id) } }
        }
    }
    private func end(_ h: String) { asking = Asking("إنهاء متابعة \(p["name"].s)؟", "يخلو وقته، ويبقى سجلّه محفوظًا.", "أنهِها") { w.run("انتهت المتابعة، وخلا وقتها.", then: again) { try await Api.post("/admin/halaqat/\(h)/archive") } } }
}
/// The guardian's consents, and the private link by which they follow their child.
private struct GuardianCard: View {
    let id: String, p: J
    let again: () -> Void
    @State private var link: Item?
    @State private var w = Work()
    init(id: String, p: J, again: @escaping () -> Void) { self.id = id; self.p = p; self.again = again }
    private var state: String { p["link_at"].no ? "يتابع ولده برابطٍ خاصّ بلا حساب" : p["link_seen"].yes ? "فتح رابطه \(day(p["link_seen"].i))" : "أُنشئ رابطه ولم يفتحه بعد" }
    var body: some View {
        Card {
            Head("وليّ أمره: \(p["guardian_name"].s)", state, "shield", true)
            Switch("أذن أن يلتقي شيخه وحده", "لا يُوضع مع شيخٍ بلا هذا الإذن", on: p["solo_ok"].yes, enabled: !w.busy, set: { allow("solo", $0) })
            Switch("أذن أن يفتح كاميرته", on: p["camera_ok"].yes, enabled: !w.busy, set: { allow("camera", $0) })
            Btn(p["link_at"].no ? "أنشئ رابط المتابعة" : "رابطٌ جديد يُبطل القديم", .soft, icon: "send", small: true, on: !w.busy, act: make)
            if p["link_at"].yes { LinkBtn("أغلق الرابط", on: !w.busy, act: close) }
        }.sheet(item: $link) { linkSheet($0.j) }
    }
    private func make() { let i = id; w.run("", then: again) { let r = try await Api.post("/admin/people/\(i)/follow"); await show(r) } }
    private func close() { let i = id; w.run("أُغلق الرابط.", then: again) { try await Api.post("/admin/people/\(i)/follow", ["off": true]) } }
    @MainActor private func show(_ r: J) { link = Item(r, "token") }
    private func allow(_ what: String, _ on: Bool) { let i = id; w.run("حُفظ.", then: again) { try await Api.post("/admin/people/\(i)/\(what)", ["allowed": on]) } }
    private func linkSheet(_ x: J) -> some View {
        let t = "السلام عليكم\nمن هذا الرابط ترى مواعيد \(x["name"].s) في مقرأة الارتقاء، وما قرأ، وكلمة شيخه بعد كل لقاء، وتعتذر عنه إن تعذّر حضوره:\n\(Api.site)/app/follow#\(x["token"].s)\nالرابط خاصٌّ بك، فلا ترسله لأحد."
        return SheetBox("رابط وليّ أمر \(x["name"].s)", "لن يظهر هنا ثانيةً. من فتحه رأى حال الطالب، فأرسله لوليّه وحده") {
            if x["phone"].yes { Btn("أرسله على واتساب", .go, icon: "send") { whatsapp(x["phone"].s, t) } }
            Btn("انسخ الرسالة", .soft, icon: "copy") { copyText(t) }
        }
    }
}
private struct SheikhFile: View {
    let id: String, d: J
    @State private var w = Work()
    init(id: String, d: J) { self.id = id; self.d = d }
    private var p: J { d["person"] }
    private var mine: [String] { kindsOf(p["kinds"].s).map { $0.key } }
    var body: some View { Col { hours; pupils; specialties } }
    private func windows(_ i: Int) -> String { d["hours"].list.filter { $0["d"].i == i }.map { "\(minutesClock($0["a"].i)) إلى \($0["b"].i == 1440 ? "١٢ ليلًا" : minutesClock($0["b"].i))" }.joined(separator: "، ") }
    private var hours: some View {
        let open = (0..<7).filter { !windows($0).isEmpty }, leaves = Array(d["leaves"].list.enumerated())
        return Card {
            Head("أوقاته", open.isEmpty ? "لم يحدّدها بعد" : "اللقاء المعتاد \(minutes(p["lesson"].i))", "clock")
            ForEach(open, id: \.self) { i in Txt("\(DAYS[i]): \(windows(i))") }
            ForEach(leaves, id: \.offset) { x in Warn("إجازة من \(day(x.element["from"].i)) إلى \(day(x.element["to"].i - 1))", "calendar") }
        }
    }
    private var pupils: some View { Card { Head("طلابه", studentsText(d["halaqat"].list.count), "people", true); Rows(d["halaqat"].list) { h in Line(h["student"]["name"].s, timesText(h["times"].times), act: { Store.shared.go("/app/people/\(h["student"]["id"].s)") }) } } }
    private var specialties: some View {
        Card {
            Head("اختصاصاته", "بها وبمن يستقبل يُقترح للطلاب", "star", true)
            Wrap { ForEach(KINDS, id: \.key) { k in Chip(k.label, mine.contains(k.key), icon: k.icon) { flip(k.key) } } }
            Seg([("both", "الكبار والصغار"), ("adults", "الكبار"), ("kids", "الصغار")], p["serves"].s) { save(mine, $0) }
        }
    }
    private func flip(_ k: String) { save(mine.contains(k) ? mine.filter { $0 != k } : mine + [k], nil) }
    private func save(_ k: [String], _ serves: String?) { let i = id; w.run("حُفظ.", then: { Store.shared.refresh("/admin/people/\(i)") }) { try await Api.post("/admin/people/\(i)/kinds", ["kinds": k, "serves": serves]) } }
}
private struct AccountActs: View {
    let id: String, p: J
    @State private var made: Invites?
    @State private var asking: Asking?
    @State private var w = Work()
    init(id: String, p: J) { self.id = id; self.p = p }
    private var off: Bool { p["status"].s == "suspended" }
    var body: some View {
        VStack(spacing: 10) { if p["code"].s != Store.shared.me?.code { buttons } }
            .ask($asking).sheet(item: $made) { InviteSheet(list: $0.list) }
    }
    @ViewBuilder private var buttons: some View {
        if !off { Btn(p["status"].s == "invited" ? "أرسل الدعوة" : "رابطٌ لكلمة مرورٍ جديدة", .soft, icon: "key", on: !w.busy, act: invite) }
        Btn(off ? "أعد الحساب" : "أوقف الحساب", .line, on: !w.busy) { if off { set(false) } else { asking = Asking("إيقاف حساب \(p["name"].s)؟", "يخرج من كل أجهزته فورًا.", "أوقفه") { set(true) } } }
    }
    private func invite() { let i = id; w.run { let x = try await Api.post("/admin/people/\(i)/invite"); await show(x) } }
    @MainActor private func show(_ x: J) { made = Invites(list: [x]) }
    private func set(_ s: Bool) { let i = id; w.run(s ? "أُوقف الحساب." : "عاد الحساب.", then: { Store.shared.refresh("/admin/people/\(i)", Store.shared.home) }) { try await Api.post("/admin/people/\(i)/status", ["suspended": s]) } }
}

// ───── The pulse of the maqraa: one number, why it is so, and all the rest beneath it ─────
struct ReportScreen: View {
    private let places = "/admin/halaqat?s=first"
    @State private var days = 30
    @State private var tab = "s"
    @State private var mail = false
    private var url: String { "/admin/report?days=\(days)" }
    var body: some View {
        Page(url, places) { Seg([(7, "أسبوع"), (30, "شهر"), (90, "ثلاثة أشهر")], days) { days = $0 }; Load(url) { d in content(d) } }
            .task { await Store.shared.load(places) }
            .onAppear { take() }.onChange(of: Store.shared.text) { take() }
            .sheet(isPresented: $mail) { ReportsSheet() }
    }
    /// «تقارير الشهر للأهل», said to the helper: its sheet must be gone before this one comes.
    private func take() {
        if Store.shared.text != "reports" { return }
        Store.shared.text = ""
        Task { try? await Task.sleep(for: .milliseconds(600)); mail = true }
    }
    private func content(_ d: J) -> some View {
        let book: J? = Store.shared.data[places]
        let p: Pulse = pulseOf(d, book)
        return Col {
            PulseCard(p)
            sums(d["sheikhs"].list, p.seats)
            Insights(p.say)
            Btn("تقارير الشهر للأهل", .go, icon: "send") { mail = true }
            if book != nil { FreeMap(p) }
            SoundCard(l: d["sound"]["bad"].list)
            WeeksCard(weeks: d["weeks"].list)
            MediaCard(m: d["media"])
            people(d)
        }
    }
    @ViewBuilder private func people(_ d: J) -> some View {
        Seg([("s", "المشايخ"), ("t", "الطلاب")], tab) { tab = $0 }
        LazyVStack(spacing: 12) {
            if tab == "s" { ForEach(d["sheikhs"].list.map { Item($0) }) { sheikh($0.j) } } else { ForEach(Array(d["students"].list.enumerated()), id: \.offset) { x in student(x.element) } }
        }
    }
    private func sums(_ s: [J], _ seats: Int) -> some View {
        func sum(_ k: String) -> Int { s.reduce(0) { $0 + $1[k].i } }
        var f: [Fact] = []
        f.append(Fact(ar(sum("meetings")), "لقاءً", "live", true))
        f.append(Fact(hoursText(sum("spent")), "ساعة", "clock"))
        f.append(Fact(ar(sum("lost")), "لم تُعقد", "bell-off"))
        f.append(Fact(ar(seats), "مقعدًا خاليًا", "seat", true))
        return Facts(f)
    }
    private func sheikh(_ x: J) -> some View {
        let late = x["late"].no ? "" : x["late"].i < 4 ? "، يبدأ في الموعد" : "، يتأخّر \(minutes(x["late"].i)) في المتوسّط"
        let sub = "\(meetingsText(x["meetings"].i))، \(hoursText(x["spent"].i)) ساعة\n\(studentsText(x["students"].i))\(late)"
        return Card(pad: 12) { Line(x["name"].s, sub, ava: x["name"].s, f: x["gender"].s == "f", act: { Store.shared.go("/app/people/\(x["id"].s)") }) { if x["meetings"].yes { Pill("\(ar(pct(x["came"].i, x["meetings"].i)))٪", Wash) } } }
    }
    private func student(_ x: J) -> some View {
        let came = x["meetings"].yes ? "حضر \(ar(x["came"].i)) من \(ar(x["meetings"].i))" : "بلا لقاءات"
        return Card(pad: 12) { Line(x["student"].s, "\(kind(x["kind"].s).label)، مع \(x["supervisor"].s)\n\(came)", ava: x["student"].s, f: x["gender"].s == "f", act: { Store.shared.go("/app/people/\(x["student_id"].s)") }) { Rate(Int(x["rating"].f.rounded())) } }
    }
}
private struct SoundCard: View {
    let l: [J]
    private var rows: [Want] {
        var out: [Want] = []
        for x in l.prefix(3) {
            let title: String = "الصوت " + (SOUND[x["sound"].i] ?? "") + " في لقاء " + x["student"].s
            let sub: String = day(x["at"].i) + "، مع " + x["supervisor"].s
            out.append(Want(title: title, sub: sub, icon: "sound", href: "/app/people/" + x["studentId"].s))
        }
        return out
    }
    var body: some View { if !l.isEmpty { Card { Head("الصوت", "ما اشتكى منه أحد الطرفين", "sound"); WantRows(l: rows) } } }
}
private struct WeeksCard: View {
    let weeks: [J]
    private var bars: [(String, Int)] { weeks.map { (dateNo($0["from"].i), $0["n"].i) } }
    var body: some View {
        if weeks.contains(where: { $0["n"].i > 0 }) { Card { Head("اللقاءات أسبوعًا أسبوعًا", "آخر اثني عشر أسبوعًا، والأخضر هذا الأسبوع", "chart"); Bars(bars) } }
    }
}
private struct MediaCard: View {
    let m: J
    private var mode: String { ["ضمن الميزانية، والصورة كاملة", "خُفّفت الصورة لتكفي الشهر كلّه", "الصوت وحده حتى أوّل الشهر"][min(2, max(0, m["saving"].i))] }
    var body: some View {
        if !m.no {
            Card {
                Head("البثّ هذا الشهر", mode, "live", true) { Txt("\(ar(m["cost"].s))$", .title) }
                Meter(m["gb"].f / max(1, m["limit"].f))
                Txt("\(ar(m["gb"].s)) من \(ar(m["limit"].s)) غيغابايت، في \(ar(m["hours"].s)) ساعة. والسقف \(ar(m["cap"].s))$ لا يُتجاوز.", .caption)
            }
        }
    }
}

// ───── What the maqraa does by itself ─────
struct AutomationScreen: View {
    private struct Job: Identifiable { let id, title, text: String }
    private let url = "/admin/automation"
    @State private var w = Work()
    private let jobs = [
        Job(id: "soon", title: "التذكير قبل اللقاء", text: "يصل الطالبَ قبل لقائه ومعه وِرده، والشيخَ قبل أوّل لقاءاته المتتالية."),
        Job(id: "late", title: "تنبيه التأخّر", text: "مضت خمس دقائق ولم يُفتح اللقاء: يُنبَّه الشيخ، وبعد عشرٍ تُنبَّه أنت."),
        Job(id: "call", title: "نداء من لم يحضر", text: "فتح الشيخ اللقاء والطالب لم يدخل: يصله نداءٌ بعد دقيقتين."),
        Job(id: "wird", title: "الوِرد التالي بعد كل لقاء", text: "من قرأ وِرده وُضع له ما يليه بقدره. والشيخ يغيّره، أو يوقفه."),
        Job(id: "after", title: "نتيجة اللقاء", text: "يصل الطالبَ تقديره وكلمة شيخه، ووِرده القادم وموعده."),
        Job(id: "away", title: "السؤال عمّن غاب", text: "رسالةٌ لطيفة لمن غاب بلا اعتذار، وبعد غيابين يُنبَّه شيخه وتُنبَّه أنت."),
        Job(id: "review", title: "مراجعة اليوم", text: "لكل حافظٍ ما حان موعد مراجعته، وللشيخ ما بقي من أسئلة."),
        Job(id: "week", title: "حصاد الأسبوع", text: "كم حضر كلٌّ وقرأ وراجع."),
        Job(id: "month", title: "تقرير الشهر", text: "أوّل كلّ شهر: صفحةٌ واحدة لكل طالب."),
        Job(id: "digest", title: "موجز الصباح للمدير", text: "لقاءات اليوم وما ينتظر قرارك."),
    ]
    init() {}
    var body: some View { Page(url) { Load(url) { d in Col { top(d); part("قبل اللقاء", 0..<3, d); part("بعده", 3..<6, d); part("في مواعيدها", 6..<10, d) } } } }
    private func part(_ t: String, _ r: Range<Int>, _ d: J) -> some View { Card { Txt(t, .title); ForEach(Array(jobs[r])) { j in if j.id != jobs[r.lowerBound].id { Sep() }; row(j, d["on"][j.id].yes) } } }
    private func row(_ j: Job, _ on: Bool) -> some View { Switch(j.title, j.text, on: on, enabled: !w.busy, set: { save(["name": j.id, "on": $0]) }) }
    private func top(_ d: J) -> some View {
        Hero {
            Txt(d["ready"].yes ? "\(ar(d["ready"].i)) من \(ar(d["people"].i))" : "لم يفعّلها أحدٌ بعد", .display)
            Txt("تصلهم الإشعارات على أجهزتهم، والباقون يجدونها داخل المقرأة.")
            Txt("التذكير قبل اللقاء بـ", .small)
            Seg([(15, "١٥ دقيقة"), (30, "٣٠ دقيقة"), (60, "ساعة")], d["lead"].i) { save(["lead": String($0)], "حُفظ.") }
        }
    }
    private func save(_ b: [String: Any?], _ done: String = "") { w.run(done, then: { Store.shared.refresh(url) }) { try await Api.post("/admin/automation", b) } }
}
