import SwiftUI

private func hoursText(_ ms: Int) -> String { ar(Double(ms / 360_000) / 10) }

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
            if let later { Btn("اقبل الطلب، واختر الشيخ لاحقًا", .soft) { dismiss(); later() } }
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
        let t = s["other"].yes ? "ليس في الاختصاص المسجّل" : s["times"].list.isEmpty ? "لا وقت خاليًا يناسب" : timesText(s["times"].times)
        return Line(s["name"].s, "\(t)\n\(studentsText(s["students"].i))، والخالي \(ar(s["free"].i))", ava: s["name"].s, act: { pick(s) }) { if s["fit"].yes { Pill("مناسب", Wash) } }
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
        return Card(pad: 13, box: true) {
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
    private var more: [J] { Store.shared.kept(wants)?["wants"].list ?? [] }
    var body: some View {
        Page(url, wants, sky: lowOf(url, tall: 58) { sky($0["requests"].list) }) { Load(url) { d in list(d["requests"].list) } }
        .task { await Store.shared.load(wants) }
        .ask($asking)
        .sheet(item: $made) { InvitesSheet(list: $0.list, title: "أرسل دعواتهم") }
        .sheet(item: $place) { placing($0) }
        .sheet(item: $want) { wanting($0) }
    }
    /// How many wait, since when, and whether a time was found for each.
    private func sky(_ l: [J]) -> Low {
        let n: Int = l.count + more.count
        if n == 0 { return Low(say: "لا طلبات جديدة", line: "من يطلب الانضمام تجده هنا بموعدٍ مقترح") }
        let fit: [J] = l.filter { $0["suggest"]["fit"].yes }, had: Int = l.filter { !$0["suggest"].no }.count
        var line: String = ""
        if let old = l.map({ $0["created_at"].i }).filter({ $0 > 0 }).min() {
            let days: Int = amman(Store.shared.tick) - amman(old), one: Bool = l.count == 1
            if days <= 0 { line = one ? "وصل اليوم" : "وصلوا اليوم" } else { line = (one ? "ينتظر منذ " : "أقدمهم منذ ") + manyOf(days, "أمس", "يومين", "أيّام", "يومًا") }
            if had == l.count { line += one ? "، وله موعدٌ مقترح" : "، ولكلٍّ موعدٌ مقترح" } else if had > 0 { line += "، ولـ" + ar(had) + " منهم موعدٌ مقترح" }
        } else if l.isEmpty { line = "طلابٌ عندنا، في اختصاصٍ ثانٍ" }
        let x = Low(say: theseOf(n, "واحدٌ ينتظر جوابك", "اثنان ينتظران جوابك", "ينتظرون جوابك", "ينتظرون جوابك"), line: line)
        return fit.count > 1 ? x.button("اقبل " + ar(fit.count) + " بمواعيدهم", "bolt", on: !w.busy) { accept(fit.map { ($0, suggested($0)) }) } : x
    }
    private func placing(_ r: Item) -> some View {
        PlaceSheet(who: r.id, name: r.j["name"].s, first: r.j["kind"].s, label: fem(r.j["gender"].s == "f", "اقبله", "اقبلها"), later: { accept([(r.j, nil)]) }) { p in let x = try await Api.post("/admin/requests/\(r.id)/accept", ["place": p]); Task { await show([x]) } }
    }
    private func wanting(_ s: Item) -> some View {
        let student = s.j["student"].s
        return PlaceSheet(who: student, name: s.j["name"].s, first: s.j["kind"].s, label: fem(s.j["gender"].s == "f", "ضعه", "ضعها")) { p in
            var b = p; b["student"] = student
            try await Api.post("/admin/halaqat", b); try await Api.post("/admin/wants/\(s.id)", ["ok": true]); await placed()
        }
    }
    @MainActor private func placed() { Store.shared.tell("حُدّد الموعد، ووصلهما الخبر."); again() }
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
    @ViewBuilder private func list(_ l: [J]) -> some View {
        if l.isEmpty && more.isEmpty { Blank("inbox", "أضف طالبًا بنفسك", "plus") { Store.shared.text = "=add"; Store.shared.go("/app/people") } }
        if !l.isEmpty { Ruled(l.map { Item($0) }) { r in RequestRow(r: r.j, busy: w.busy, change: { place = r }, accept: { yes(r) }, decline: { no(r) }) } }
        if !more.isEmpty { VStack(alignment: .leading, spacing: 4) { Heading("يريدون شيخًا آخر"); Words("طلابٌ عندنا، في اختصاصٍ ثانٍ", 14, .regular); Ruled(more.map { Item($0) }) { wanted($0) } } }
    }
    private func about(_ x: J) -> String {
        let f: Bool = x["gender"].s == "f"
        let s: String = x["suggest"].orNil.map { $0["name"].s + "، " + timesText($0["times"].times) } ?? fem(f, "لا شيخ خاليًا في وقته الآن", "لا شيخة خاليةً في وقتها الآن")
        return x["note"].yes ? s + fem(f, ". قال: ", ". قالت: ") + x["note"].s : s
    }
    private func wanted(_ s: Item) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Line("\(s.j["name"].s): \(kind(s.j["kind"].s).label)", about(s.j), ava: s.j["name"].s, f: s.j["gender"].s == "f")
            HStack(spacing: 10) { Btn(fem(s.j["gender"].s == "f", "اختر له", "اختر لها"), .soft, small: true) { want = s }; Btn("اعتذر", .line, small: true) { refuse(s) } }
        }.padding(.bottom, 14)
    }
    private func yes(_ r: Item) { if !r.j["suggest"].no { accept([(r.j, suggested(r.j))]) } else if r.j["child"].yes && !r.j["solo_ok"].yes { accept([(r.j, nil)]) } else { place = r } }
    private func no(_ r: Item) { asking = Asking("رفض طلب \(r.j["name"].s)؟", fem(r.j["gender"].s == "f", "لا يصله شيء من المقرأة، فراسله إن شئت.", "لا يصلها شيء من المقرأة، فراسلها إن شئت."), "ارفضه") { w.run("", then: again) { try await Api.post("/admin/requests/\(r.id)/decline") } } }
    private func refuse(_ s: Item) { asking = Asking("الاعتذار عن طلب \(s.j["name"].s)؟", fem(s.j["gender"].s == "f", "يصله الخبر.", "يصلها الخبر."), "اعتذر") { w.run("وصل الخبر.", then: again) { try await Api.post("/admin/wants/\(s.id)", ["ok": false]) } } }
}
private struct RequestRow: View {
    let r: J, busy: Bool
    let change: () -> Void, accept: () -> Void, decline: () -> Void
    private var wish: String {
        let p = r["prefs"], days: Int = p["days"].i, key: String = p["part"].s
        let part: String = PARTS.first { $0.0 == key }?.1 ?? ""
        let often: String = count(p["week"].i, "مرّةً", "مرّتين", "مرّات", "مرّةً")
        let f: Bool = r["gender"].s == "f"
        var t: String = fem(f, "يريد ", "تريد ") + kind(r["kind"].s).label
        t += fem(f, ". يناسبه ", ". يناسبها ") + part
        t += "، " + often + " في الأسبوع"
        if days != 127 {
            var names: [String] = []
            for d in 0..<7 where (days >> d) & 1 == 1 { names.append(DAYS[d]) }
            t += "، " + names.joined(separator: "، ")
        }
        return t + "."
    }
    private var guardian: String { fem(r["gender"].s == "f", "وليّ أمره ", "وليّ أمرها ") + r["guardian_name"].s + (r["solo_ok"].yes ? "، وأذن باللقاء الفرديّ" : "، ولم يأذن باللقاء الفرديّ بعد") }
    var body: some View {
        let name = r["name"].s, f = r["gender"].s == "f", phone = r["phone"].s
        VStack(alignment: .leading, spacing: 10) {
            Line(name, audience(r["gender"].s, r["child"].yes) + "، " + whenText(r["created_at"].i), ava: name, f: f) { Round("send", "واتساب", fill: Tint) { whatsapp(phone) } }
            Words(wish, 15.5, .regular)
            if r["child"].yes { Words(guardian, 15, .regular) }
            if r["note"].yes { Quote(r["note"].s) }
            suggestion
            HStack(spacing: 10) { Btn(r["suggest"].no ? fem(f, "اقبله", "اقبلها") : fem(f, "اقبله بهذا", "اقبلها بهذا"), .soft, small: true, on: !busy, act: accept); Btn("اعتذر", .line, small: true, act: decline) }
        }.padding(.vertical, 14)
    }
    /// Touched as one thing, to change it: so it stays in a tray.
    @ViewBuilder private var suggestion: some View {
        let f: Bool = r["gender"].s == "f"
        if let s = r["suggest"].orNil {
            Button { buzz(); change() } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) { Words(s["fit"].yes ? fem(f, "المقترح له", "المقترح لها") : fem(f, "أقرب ما وُجد له", "أقرب ما وُجد لها"), 14, .regular); Words(s["name"].s, 16.5, .bold); Words(timesText(s["times"].times) + "، " + minutes(s["duration"].i), 14, .regular) }.frame(maxWidth: .infinity, alignment: .leading)
                    Icon("edit", 19)
                }.padding(.horizontal, 18).padding(.vertical, 12).background(Tint, in: RoundedRectangle(cornerRadius: 26, style: .continuous)).contentShape(Rectangle())
            }.buttonStyle(Sunk(to: 0.98)).accessibilityHint("المس لتغيّره")
        } else { Words(why(f), 15, .semibold) }
    }
    private func why(_ f: Bool) -> String {
        if r["child"].yes && !r["solo_ok"].yes { return fem(f, "اللقاء فرديّ، فيُطلب إذن وليّ أمره قبل أن يوضع مع شيخ.", "اللقاء فرديّ، فيُطلب إذن وليّ أمرها قبل أن توضع مع شيخة.") }
        return fem(f, "لا شيخ خاليًا في وقته واختصاصه الآن.", "لا شيخة خاليةً في وقتها واختصاصها الآن.")
    }
}

// ───── Every sheikh's calendar ─────
struct AdminCalendar: View {
    @State private var who = ""
    @State private var week = 0
    @State private var at = 0
    @State private var closing = false
    @State private var choosing = false
    private let first = "/admin/halaqat?s=first"
    private var url: String { who.isEmpty ? first : "/admin/halaqat?s=" + who }
    private var now: Int { Store.shared.tick }
    private var start: Int { midnight(now) + week * 7 * DAY }
    /// While another sheikh's page comes, what is known of him from the first is shown.
    private var known: J? { Store.shared.kept(url) ?? Store.shared.kept(first) }
    private func sheikh(_ d: J) -> J? { let l: [J] = d["sheikhs"].list; return l.first { $0["id"].s == who } ?? l.first }
    private func mine(_ d: J, _ s: J) -> [J] { d["halaqat"].list.filter { $0["supervisorId"].s == s["id"].s } }
    private func meets(_ d: J, _ s: J) -> [Meet] { agenda(mine(d, s), start, start + 7 * DAY, now, d["met"].list, d["excuses"].list) }
    private func away(_ s: J, _ d: Int) -> Bool { s["leaves"].list.contains { d + DAY / 2 >= $0["from"].i && d + DAY / 2 < $0["to"].i } }
    private func turn(_ w: Int) { if w >= 0 && w <= 3 { withAnimation(.easeOut(duration: 0.2)) { week = w } } }
    var body: some View {
        Page(url, sky: sky) {
            Load(url, every: 120) { d in day(d) }.id(who)
        }
        .sheet(isPresented: $closing) { ClosureSheet(saved: { Store.shared.refresh(url, Store.shared.home) }) }
        .sheet(isPresented: $choosing) { sheikhs }
    }
    private var sky: Low {
        guard let d = known else { return lowOf(url, high: 82, tall: 52) { _ in Low() } }
        guard let s = sheikh(d) else { return Low(say: "لا مشايخ بعد", line: "أضِف شيخًا من «الناس»، ثم يحدّد أوقاته") }
        let l: [WeekDay] = weekDays(week, meets(d, s)), many: Bool = d["sheikhs"].list.count > 1
        var x = Low()
        if away(s, start + at * DAY) { x.say = "يومُ إجازة"; x.line = fem(s["gender"].s == "f", "لا لقاءات له فيه", "لا لقاءات لها فيه") }
        x.from = url
        return x.live(82, must: true) { Week(l, at, swipe: { turn(week + $0) }) { at = $0 } }.weeks(week) { turn($0) }
            .sit(52) { SheikhSeat(s: s, many: many) { choosing = true } }
    }
    private var sheikhs: some View {
        SheetBox("المشايخ") {
            VStack(spacing: 0) {
                ForEach(Array((known?["sheikhs"].list ?? []).map { Item($0) }.enumerated()), id: \.element.id) { i, x in
                    if i > 0 { Sep() }
                    Line(x.j["name"].s, load(x.j), ava: x.j["name"].s, f: x.j["gender"].s == "f", act: { who = x.id; choosing = false }) { if x.id == known.flatMap({ sheikh($0) })?["id"].s { Icon("check", 20, Green, weight: 2.6) } }
                }
            }
        }
    }
    private func load(_ s: J) -> String { known.map { full($0, s) } ?? "" }
    /// How many are with him, and how many of his usual meetings still fit in his week.
    private func full(_ d: J, _ s: J) -> String {
        let f: Bool = s["gender"].s == "f"
        if s["hours"].list.isEmpty { return fem(f, "لم يحدّد أوقاته بعد", "لم تحدّد أوقاتها بعد") }
        let l: [J] = mine(d, s), n: Int = freeCount(s["hours"].list, l, s["lesson"].i)
        return studentsText(l.count, f) + (n > 0 ? "، والخالي " + count(n, "وقتٌ واحد", "وقتان", "أوقات", "وقتًا") : "، ولا وقت خاليًا")
    }
    @ViewBuilder private func day(_ d: J) -> some View {
        if let s = sheikh(d) {
            let day: Int = start + at * DAY, list: [Meet] = meets(d, s).filter { $0.at >= day && $0.at < day + DAY }
            DayPart(day: day, list: list, sub: { kind($0.h["kind"].s).label + "، " + minutes($0.h["duration"].i) }, f: s["gender"].s == "f", end: "", go: {}, pick: { Store.shared.go("/app/people/\($0.h["student"]["id"].s)") }, under: full(d, s))
        } else { Blank("people") }
        Line("إجازة المقرأة", "تسقط لقاءات المشايخ كلّهم، ويصل الخبر", "calendar", act: { closing = true })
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
/// Whose week it is; touched, the others come.
private struct SheikhSeat: View {
    let s: J, many: Bool, act: () -> Void
    var body: some View {
        Button { if many { buzz(); act() } } label: {
            HStack(spacing: 12) {
                Ava(s["name"].s, s["gender"].s == "f", 34); Words(s["name"].s, 16.5, .semibold, lines: 1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, alignment: .leading)
                if many { Icon("down", 18, weight: 2) }
            }.padding(.leading, 9).padding(.trailing, 20).frame(height: 52).background { Capsule().fill(SheetPaper).shadow(color: Below.opacity(0.22), radius: 11, y: 9) }.contentShape(Capsule())
        }.buttonStyle(Sunk(to: 0.98)).accessibilityHint(many ? "المس لتختار غيره" : "")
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
    private var everyone: [J] { Store.shared.data[url]?["people"].list ?? [] }
    var body: some View {
        Page(url, sky: sky) { Load(url) { d in list(d["people"].list) }.id(url) }
        .onAppear { take() }.onChange(of: Store.shared.text) { take() }
        .sheet(isPresented: $ways) { waysSheet }
        .sheet(isPresented: $adding) { AddPerson(role: role, title: addText, done: added) }
        .sheet(item: $bulk) { b in BulkSheet(first: b.text, saved: { Store.shared.refresh(url) }) }
        .sheet(item: $made) { InvitesSheet(list: $0.list, title: "دعواتهم جاهزة") }
    }
    /// How many of them, and how many need something. The three roles stay under the bar while the list rolls.
    private var sky: Low {
        let x: Low = lowOf(url, tall: 48) { d in said(d["people"].list) }
        if x.failed { return x }
        return x.choose([("student", "الطلاب"), ("supervisor", "المشايخ"), ("admin", "الإدارة")], role, stays: true) { role = $0; find = ""; only = "" }
            .end("plus", addText) { if role == "student" { ways = true } else { adding = true } }
    }
    private func said(_ l: [J]) -> Low {
        let new: Int = l.filter { Self.held($0, "new") }.count, late: String = new > 0 ? theseOf(new, "واحدٌ لم يفعّل حسابه", "اثنان لم يفعّلا حسابيهما", "لم يفعّلوا حساباتهم", "لم يفعّلوا حساباتهم") : ""
        if role == "student" {
            let alone: Int = l.filter { Self.held($0, "alone") }.count
            var parts: [String] = []
            if alone > 0 { parts.append(theseOf(alone, "واحدٌ بلا شيخ", "اثنان بلا شيخ", "بلا شيخ", "بلا شيخ")) }
            if !late.isEmpty { parts.append(late) }
            return Low(say: l.isEmpty ? "لا طلاب بعد" : studentsText(l.count), line: l.isEmpty ? "أضفهم واحدًا واحدًا، أو دفعةً واحدة" : parts.isEmpty ? "وكلٌّ مع شيخه" : parts.joined(separator: "، و"))
        }
        if role == "supervisor" {
            let none: Int = l.filter { !$0["open"].yes }.count
            return Low(say: l.isEmpty ? "لا مشايخ بعد" : count(l.count, "شيخٌ واحد", "شيخان", "مشايخ", "شيخًا"), line: none > 0 ? theseOf(none, "واحدٌ لم يحدّد أوقاته", "اثنان لم يحدّدا أوقاتهما", "لم يحدّدوا أوقاتهم", "لم يحدّدوا أوقاتهم") : late.isEmpty ? "حدّدوا أوقاتهم كلّهم" : late)
        }
        return Low(say: count(l.count, "مديرٌ واحد", "مديران", "مديرين", "مديرًا"), line: late)
    }
    /// Those who were invited and have not come in yet.
    private var waiting: [J] { everyone.filter { $0["status"].s == "invited" } }
    private static func held(_ p: J, _ k: String) -> Bool { k == "alone" ? !p["places"].yes : k == "new" ? p["status"].s == "invited" : true }
    /// Those who need something, one touch away.
    private func sieve(_ l: [J]) -> some View {
        let all: [(String, String)] = [("", "الكلّ"), ("alone", "بلا شيخ"), ("new", "لم يُفعَّل")]
        return Filters(all.map { (k: (String, String)) -> (String, String) in (k.0, k.0.isEmpty ? k.1 : k.1 + " " + ar(l.filter { Self.held($0, k.0) }.count)) }, only) { only = $0 }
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
        if t == "=add" { Store.shared.text = ""; role = "student"; Task { @MainActor in try? await Task.sleep(for: .milliseconds(500)); ways = true }; return }
        if t.hasPrefix("=") { Store.shared.text = ""; role = "student"; only = String(t.dropFirst()); return }
        if !t.hasPrefix("+") { return }
        Store.shared.text = ""
        Task { try? await Task.sleep(for: .milliseconds(600)); bulk = Bulk(text: String(t.dropFirst())) }
    }
    private func added(_ x: J) { Store.shared.refresh(url); Task { try? await Task.sleep(for: .milliseconds(700)); made = Invites(list: [x]) } }
    @ViewBuilder private func list(_ all: [J]) -> some View {
        let raw = find.trimmingCharacters(in: .whitespaces), k = Quran.plain(raw), some_ = role == "student" ? all.filter { Self.held($0, only) } : all
        let l: [J] = raw.isEmpty ? some_ : some_.filter { Quran.plain($0["name"].s).contains(k) || $0["code"].s.contains(raw) }
        if all.isEmpty { Blank("people", "أضف " + (role == "student" ? "طالبًا" : role == "supervisor" ? "شيخًا" : "مديرًا"), "plus") { if role == "student" { ways = true } else { adding = true } } } else {
            VStack(alignment: .leading, spacing: 8) {
                PageFind($find, "ابحث بالاسم أو الرقم")
                if role == "student" { sieve(all) }
                Ruled(l.map { Item($0) }) { PersonRow(p: $0.j, role: role) }
                if l.isEmpty { Words("لا أحد بهذا", 16.5, .semibold, center: true).frame(maxWidth: .infinity).padding(.top, 30) }
            }
        }
    }
}
private struct PersonRow: View {
    let p: J, role: String
    private var sub: String {
        if role == "admin" { return "رقم الدخول " + ar(p["code"].s) }
        if role == "student" { return p["places"].yes ? "مع \(p["places"].s)" : "بلا شيخ" }
        let f: Bool = p["gender"].s == "f", k: String = kindsOf(p["kinds"].s).map { $0.label }.joined(separator: "، ")
        let full: String = percent(min(100, pct(p["booked"].i, p["open"].i)))
        let time: String = p["open"].yes ? "، شُغل " + full + fem(f, " من وقته", " من وقتها") : fem(f, "، لم يحدّد أوقاته", "، لم تحدّد أوقاتها")
        let what: String = k.isEmpty ? fem(f, "لم يُحدَّد اختصاصه", "لم يُحدَّد اختصاصها") : k
        return what + "\n" + studentsText(p["students"].i, f) + time
    }
    /// What stands in the way of his account, or else who he is.
    private var state: String { switch p["status"].s { case "suspended": return "موقوف"; case "invited": return "لم يُفعَّل"; default: return role == "student" ? audience(p["gender"].s, p["child"].yes) : role == "admin" ? "" : ar(p["code"].s) } }
    var body: some View { Line(p["name"].s, sub, ava: p["name"].s, f: p["gender"].s == "f", act: { Store.shared.go("/app/people/\(p["id"].s)") }) { Words(state, 13.5, .semibold, lines: 1).fixedSize() } }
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
    private var she: Bool { who % 2 == 1 }
    private var student: Bool { role == "student" }
    private var child: Bool { student && who >= 2 }
    private var whos: [(Int, String)] { let all = [(0, "رجل"), (1, "امرأة"), (2, "ولد"), (3, "بنت")]; return student ? all : Array(all.prefix(2)) }
    private func long(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespaces).count > 1 }
    private var ready: Bool { long(name) && (!child || (consent && long(guardian))) && !w.busy }
    var body: some View {
        SheetBox(title, fem(she, "يصله رابطٌ يضع به كلمة مروره بنفسه", "يصلها رابطٌ تضع به كلمة مرورها بنفسها")) {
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
        Check(fem(she, "وافق وليّ أمره على انضمامه", "وافق وليّ أمرها على انضمامها"), on: consent, set: { consent = $0 })
        Check(fem(she, "وأذن أن يلتقي شيخه وحده", "وأذن أن تلتقي شيختها وحدها"), on: solo, set: { solo = $0 })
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
    /// Of him what the lists already know, so that his face is there at once.
    private var known: J? {
        for r in ["student", "supervisor", "admin"] { if let x = Store.shared.data["/admin/people?role=" + r]?["people"].list.first(where: { $0["id"].s == id }) { return x } }
        return nil
    }
    var body: some View { Page(url, sky: sky) { Load(url) { d in content(d) } } }
    private var sky: Low {
        guard let d = Store.shared.kept(url) else {
            if Store.shared.errors[url] != nil || known == nil { return lowOf(url) { _ in Low() } }
            return Low().person(known?["name"].s ?? "", known?["gender"].s == "f", " ")
        }
        let p: J = d["person"], state: String = stands(p["status"].s, p["gender"].s == "f"), phone: String = p["phone"].s
        let x: Low = Low().person(p["name"].s, p["gender"].s == "f", what(p) + "، رقم الدخول " + ar(p["code"].s) + state)
        return phone.isEmpty ? x : x.end("send", "واتساب") { whatsapp(phone) }
    }
    private func stands(_ s: String, _ f: Bool) -> String {
        if s == "suspended" { return fem(f, "، وحسابه موقوف", "، وحسابها موقوف") }
        return s == "invited" ? fem(f, "، ولم يُفعَّل حسابه", "، ولم يُفعَّل حسابها") : ""
    }
    private func what(_ p: J) -> String { let f = p["gender"].s == "f"; switch p["role"].s { case "student": return audience(p["gender"].s, p["child"].yes); case "supervisor": return f ? "شيخة" : "شيخ"; default: return "الإدارة" } }
    @ViewBuilder private func content(_ d: J) -> some View {
        let p = d["person"], role = p["role"].s
        if role == "student" { StudentFile(id: id, d: d) }
        if role == "supervisor" { SheikhFile(id: id, d: d) }
        AccountActs(id: id, p: p)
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
    private var f: Bool { p["gender"].s == "f" }
    private func again() { Store.shared.refresh("/admin/people/\(id)", Store.shared.home) }
    var body: some View {
        let l: [J] = d["halaqat"].list, phone: String = p["phone"].s
        var ways: [Entry] = [Entry("تقرير الشهر", "table") { Store.shared.go("/app/people/\(id)/month") }]
        if !phone.isEmpty { ways.append(Entry(phone, "send") { whatsapp(phone) }) }
        return VStack(alignment: .leading, spacing: 30) {
            if l.isEmpty { VStack(alignment: .leading, spacing: 12) { Heading("بلا شيخ"); Btn(fem(f, "ضعه مع شيخ", "ضعها مع شيخة"), icon: "plus") { fresh = true } } }
            else { ForEach(l.map { Item($0) }) { pair($0) } }
            Ways(l: ways + (l.isEmpty ? [] : [Entry(fem(f, "أضف له شيخًا آخر", "أضف لها شيخةً أخرى"), "plus") { fresh = true }]))
            if p["child"].yes { GuardianPart(id: id, p: p, again: again) }
            Came(d["meetings"].list)
            if !d["turns"].list.isEmpty { VStack(alignment: .leading, spacing: 4) { Heading(fem(f, "تلاواته", "تلاواتها")); TurnList(d["turns"].list) } }
        }
        .ask($asking)
        .sheet(item: $place) { h in PlaceSheet(who: id, name: p["name"].s, pair: h.j, label: "احفظ") { b in try await Api.post("/admin/halaqat/\(h.id)", b); await told("حُفظت، ووصلهما الخبر.") } }
        .sheet(isPresented: $fresh) { PlaceSheet(who: id, name: p["name"].s, label: fem(f, "ضعه", "ضعها")) { x in var b = x; b["student"] = id; try await Api.post("/admin/halaqat", b); await told(fem(p["gender"].s == "f", "وُضع مع شيخه، ووصلهما الخبر.", "وُضعت مع شيختها، ووصلهما الخبر.")) } }
    }
    @MainActor private func told(_ t: String) { Store.shared.tell(t); again() }
    private func pair(_ x: Item) -> some View {
        let h: J = x.j, k: Kind = kind(h["kind"].s), live: Bool = openNow(h, Store.shared.tick)
        let soon: Int = nextAt(h, Store.shared.tick), next: String = soon > 0 ? "والقادم " + whenText(soon) : "ولا لقاء قادم"
        let about: String = [k.label, minutes(h["duration"].i), next].joined(separator: "، ")
        return VStack(alignment: .leading, spacing: 2) {
            Heading(h["supervisor"].yes ? "مع " + h["supervisor"].s : "بلا شيخ", live ? "اللقاء الآن" : "")
            Words(timesText(h["times"].times), 16.5, .semibold).padding(.top, 4)
            Words(about, 14, .regular)
            if live && Store.shared.me?.gender == p["gender"].s { Btn("ادخل مستمعًا", icon: "ear") { Store.shared.go("/app/live/\(x.id)") }.padding(.top, 10) }
            Ways(l: [Entry(fem(f, "الشيخ والمواعيد", "الشيخة والمواعيد"), "edit") { place = x }, Entry("أنهِ المتابعة", "close") { end(x.id) }])
        }
    }
    private func end(_ h: String) { asking = Asking("إنهاء متابعة \(p["name"].s)؟", fem(f, "يخلو وقته، ويبقى سجلّه محفوظًا.", "يخلو وقتها، ويبقى سجلّها محفوظًا."), "أنهِها") { w.run("انتهت المتابعة، وخلا وقتها.", then: again) { try await Api.post("/admin/halaqat/\(h)/archive") } } }
}
/// The guardian's consents, and the private link by which they follow their child.
private struct GuardianPart: View {
    let id: String, p: J
    let again: () -> Void
    @State private var link: Item?
    @State private var w = Work()
    init(id: String, p: J, again: @escaping () -> Void) { self.id = id; self.p = p; self.again = again }
    private var f: Bool { p["gender"].s == "f" }
    private var state: String { p["link_at"].no ? fem(f, "يتابع ولده برابطٍ خاصّ بلا حساب", "يتابع ابنته برابطٍ خاصّ بلا حساب") : p["link_seen"].yes ? "فتح رابطه \(day(p["link_seen"].i))" : "أُنشئ رابطه ولم يفتحه بعد" }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Heading(fem(f, "وليّ أمره: ", "وليّ أمرها: ") + p["guardian_name"].s); Words(state, 14, .regular)
            Switch(fem(f, "أذن أن يلتقي شيخه وحده", "أذن أن تلتقي شيختها وحدها"), fem(f, "لا يُوضع مع شيخٍ بلا هذا الإذن", "لا تُوضع مع شيخةٍ بلا هذا الإذن"), on: p["solo_ok"].yes, enabled: !w.busy, set: { allow("solo", $0) }); Sep()
            Switch(fem(f, "أذن أن يفتح كاميرته", "أذن أن تفتح كاميرتها"), on: p["camera_ok"].yes, enabled: !w.busy, set: { allow("camera", $0) }); Sep()
            Line(p["link_at"].no ? "أنشئ رابط المتابعة" : "أنشئ رابطًا جديدًا", p["link_at"].no ? "ترسله لوليّه وحده" : "يُبطل القديم", "send", act: { if !w.busy { make() } })
            if p["link_at"].yes { Sep(); Line("أغلق الرابط", "لا يفتح بعدها", "lock", act: { if !w.busy { close() } }) }
        }.sheet(item: $link) { linkSheet($0.j) }
    }
    private func make() { let i = id; w.run("", then: again) { let r = try await Api.post("/admin/people/\(i)/follow"); await show(r) } }
    private func close() { let i = id; w.run("أُغلق الرابط.", then: again) { try await Api.post("/admin/people/\(i)/follow", ["off": true]) } }
    @MainActor private func show(_ r: J) { link = Item(r, "token") }
    private func allow(_ what: String, _ on: Bool) { let i = id; w.run("حُفظ.", then: again) { try await Api.post("/admin/people/\(i)/\(what)", ["allowed": on]) } }
    private func linkSheet(_ x: J) -> some View {
        let read: String = fem(f, "وما قرأ، وكلمة شيخه بعد كلّ لقاء، وتعتذر عنه إن تعذّر حضوره:", "وما قرأت، وكلمة شيختها بعد كلّ لقاء، وتعتذر عنها إن تعذّر حضورها:")
        let link: String = Api.site + "/app/follow#" + x["token"].s
        var t: String = "السلام عليكم\nمن هذا الرابط ترى مواعيد " + x["name"].s + " في مقرأة الارتقاء، " + read
        t += "\n" + link + "\nالرابط خاصٌّ بك، فلا ترسله لأحد."
        let text: String = t
        return SheetBox("رابط وليّ أمر \(x["name"].s)", fem(f, "لن يظهر هنا ثانيةً. من فتحه رأى حال الطالب، فأرسله لوليّه وحده", "لن يظهر هنا ثانيةً. من فتحه رأى حال الطالبة، فأرسله لوليّها وحده")) {
            if x["phone"].yes { Btn("أرسله على واتساب", .go, icon: "send") { whatsapp(x["phone"].s, text) } }
            Btn("انسخ الرسالة", .soft, icon: "copy") { copyText(text) }
        }
    }
}
private struct SheikhFile: View {
    let id: String, d: J
    @State private var w = Work()
    init(id: String, d: J) { self.id = id; self.d = d }
    private var p: J { d["person"] }
    private var f: Bool { p["gender"].s == "f" }
    private var mine: [String] { kindsOf(p["kinds"].s).map { $0.key } }
    var body: some View {
        hours
        VStack(alignment: .leading, spacing: 4) { Heading(fem(f, "طلابه", "طالباتها"), studentsText(d["halaqat"].list.count, f)); Rows(d["halaqat"].list) { h in Line(h["student"]["name"].s, timesText(h["times"].times), ava: h["student"]["name"].s, f: p["gender"].s == "f", act: { Store.shared.go("/app/people/\(h["student"]["id"].s)") }) } }
        specialties
        if p["phone"].yes { InkLink(p["phone"].s, "send") { whatsapp(p["phone"].s) } }
    }
    private func windows(_ i: Int) -> String { d["hours"].list.filter { $0["d"].i == i }.map { "\(minutesClock($0["a"].i)) إلى \($0["b"].i == 1440 ? "١٢ ليلًا" : minutesClock($0["b"].i))" }.joined(separator: "، ") }
    private var hours: some View {
        let open = (0..<7).filter { !windows($0).isEmpty }, leaves = Array(d["leaves"].list.enumerated())
        return VStack(alignment: .leading, spacing: 6) {
            Heading(fem(f, "أوقاته", "أوقاتها"), open.isEmpty ? fem(f, "لم يحدّدها بعد", "لم تحدّدها بعد") : "اللقاء " + minutes(p["lesson"].i))
            ForEach(open, id: \.self) { i in HStack(alignment: .firstTextBaseline, spacing: 12) { Words(DAYS[i], 15, .semibold).frame(width: 74, alignment: .leading); Words(windows(i), 15, .regular).frame(maxWidth: .infinity, alignment: .leading) } }
            ForEach(leaves, id: \.offset) { x in Warn("إجازة من \(day(x.element["from"].i)) إلى \(day(x.element["to"].i - 1))", "calendar") }
        }
    }
    private var specialties: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) { Heading(fem(f, "اختصاصاته", "اختصاصاتها")); Words(fem(f, "بها وبمن يستقبل يُقترح للطلاب", "بها وبمن تستقبل تُقترح للطالبات"), 14, .regular) }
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
        Btn(off ? "أعد الحساب" : "أوقف الحساب", .line, on: !w.busy) { if off { set(false) } else { asking = Asking("إيقاف حساب \(p["name"].s)؟", fem(p["gender"].s == "f", "يخرج من كلّ أجهزته فورًا.", "تخرج من كلّ أجهزتها فورًا."), "أوقفه") { set(true) } } }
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
        Page(url, places, sky: sky) { Load(url) { d in content(d) }.id(url) }
            .task { await Store.shared.load(places) }
            .onAppear { take() }.onChange(of: Store.shared.text) { take() }
            .sheet(isPresented: $mail) { ReportsSheet() }
    }
    /// The word of the pulse is parted: how things stand, then what is to be done and how much room there is. Fifty ticks, two points in each.
    private var sky: Low {
        let x: Low = lowOf(url, high: 30, tall: 48) { d in
            let p: Pulse = pulseOf(d, Store.shared.data[places]), all: [String] = pulseWord(p.score).components(separatedBy: "، ")
            var line: [String] = Array(all.dropFirst())
            if p.seats > 0 { line.append("تتّسع لـ" + count(p.seats, "طالبٍ آخر", "طالبين آخرين", "طلابٍ آخرين", "طالبًا آخر")) }
            let lit: Int = max(0, min(50, (p.score + 1) / 2))
            let beats: [Stick] = (0..<50).map { (i: Int) -> Stick in i >= lit ? Stick(.rest, 9) : i == lit - 1 ? Stick(.lit, 30) : Stick(.done, i % 5 == 0 ? 24 : 17) }
            return Low(say: all.first ?? "", line: line.joined(separator: line.count > 1 && line[0].hasPrefix("و") ? "، و" : "، "), number: ar(p.score), heard: ar(p.score) + " من مئة").ticks(beats)
        }
        return x.failed ? x : x.choose([(7, "أسبوع"), (30, "شهر"), (90, "ثلاثة أشهر")], days) { days = $0 }
    }
    /// «تقارير الشهر للأهل», said to the helper: its sheet must be gone before this one comes.
    private func take() {
        if Store.shared.text != "reports" { return }
        Store.shared.text = ""
        Task { try? await Task.sleep(for: .milliseconds(600)); mail = true }
    }
    @ViewBuilder private func content(_ d: J) -> some View {
        let book: J? = Store.shared.data[places], p: Pulse = pulseOf(d, book)
        VStack(spacing: 0) { ShareLine("الحضور", p.came); ShareLine("انعقاد اللقاءات", p.held); ShareLine("شغل الأوقات", p.filled) }
        sums(d["sheikhs"].list)
        Insights(p.say)
        Line("تقارير الشهر للأهل", "رسالةٌ لكلّ طالبٍ أو وليّه", "send", act: { mail = true })
        if book != nil { FreeMap(p) }
        SoundPart(l: d["sound"]["bad"].list)
        WeeksPart(weeks: d["weeks"].list)
        MediaPart(m: d["media"])
        VStack(alignment: .leading, spacing: 10) {
            Seg([("s", "المشايخ"), ("t", "الطلاب")], tab) { tab = $0 }
            if tab == "s" { Ruled(d["sheikhs"].list.map { Item($0) }) { sheikh($0.j) } } else { LazyVStack(spacing: 0) { ForEach(Array(d["students"].list.enumerated()), id: \.offset) { x in if x.offset > 0 { Sep() }; student(x.element) } } }
        }
    }
    private func sums(_ s: [J]) -> some View {
        func sum(_ k: String) -> Int { s.reduce(0) { $0 + $1[k].i } }
        let n: Int = sum("meetings")
        return Nums([(ar(n), wordOf(n, "لقاء", "لقاءان", "لقاءات", "لقاءً")), (sum("spent") < 360_000 ? "٠" : hoursText(sum("spent")), "ساعة"), (ar(sum("lost")), "لم تُعقد")])
    }
    private func sheikh(_ x: J) -> some View {
        let f: Bool = x["gender"].s == "f", slow: String = fem(f, "، يتأخّر ", "، تتأخّر ") + minutes(x["late"].i) + " في المتوسّط"
        let late: String = x["late"].no ? "" : x["late"].i < 4 ? fem(f, "، يبدأ في الموعد", "، تبدأ في الموعد") : slow
        let met: String = meetingsText(x["meetings"].i) + "، " + hoursText(x["spent"].i) + " ساعة"
        let sub: String = met + "\n" + studentsText(x["students"].i, f) + late
        return Line(x["name"].s, sub, ava: x["name"].s, f: x["gender"].s == "f", act: { Store.shared.go("/app/people/\(x["id"].s)") }) { if x["meetings"].yes { Words(percent(pct(x["came"].i, x["meetings"].i)), 15, .semibold, lines: 1).fixedSize().accessibilityLabel("الحضور \(ar(pct(x["came"].i, x["meetings"].i)))٪") } }
    }
    private func student(_ x: J) -> some View {
        let came: String = x["meetings"].yes ? fem(x["gender"].s == "f", "حضر ", "حضرت ") + ar(x["came"].i) + " من " + ar(x["meetings"].i) : "بلا لقاءات"
        return Line(x["student"].s, "\(kind(x["kind"].s).label)، مع \(x["supervisor"].s)\n\(came)", ava: x["student"].s, f: x["gender"].s == "f", act: { Store.shared.go("/app/people/\(x["student_id"].s)") }) { Rate(Int(x["rating"].f.rounded())) }
    }
}
private struct SoundPart: View {
    let l: [J]
    var body: some View {
        if !l.isEmpty { VStack(alignment: .leading, spacing: 4) { Heading("الصوت"); Words("ما اشتكى منه أحد الطرفين", 14, .regular); VStack(spacing: 0) { ForEach(Array(l.prefix(3).enumerated()), id: \.offset) { x in if x.offset > 0 { Sep() }; row(x.element) } } } }
    }
    private func row(_ x: J) -> some View {
        let how: String = SOUND[x["sound"].i] ?? "", title: String = "الصوت \(how) في لقاء \(x["student"].s)", sub: String = "\(day(x["at"].i))، مع \(x["supervisor"].s)"
        return Line(title, sub, act: { Store.shared.go("/app/people/" + x["studentId"].s) })
    }
}
private struct WeeksPart: View {
    let weeks: [J]
    private var bars: [(String, Int)] { weeks.map { (dateNo($0["from"].i), $0["n"].i) } }
    var body: some View {
        if weeks.contains(where: { $0["n"].i > 0 }) { VStack(alignment: .leading, spacing: 6) { Heading("اللقاءات أسبوعًا أسبوعًا"); Bars(bars); Words("آخر اثني عشر أسبوعًا، والأخضر هذا الأسبوع", 14, .regular) } }
    }
}
private struct MediaPart: View {
    let m: J
    private var mode: String { ["ضمن الميزانية، والصورة كاملة", "خُفّفت الصورة لتكفي الشهر كلّه", "الصوت وحده حتى أوّل الشهر"][min(2, max(0, m["saving"].i))] }
    var body: some View {
        if !m.no {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) { Heading("البثّ هذا الشهر", "\(ar(m["cost"].s))$"); Words(mode, 14, .regular) }
                Meter(m["gb"].f / max(1, m["limit"].f))
                Words("\(ar(m["gb"].s)) من \(ar(m["limit"].s)) غيغابايت، في \(ar(m["hours"].s)) ساعة. والسقف \(ar(m["cap"].s))$ لا يُتجاوز.", 14, .regular)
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
    var body: some View { Page(url, sky: Low()) { Load(url) { d in top(d); part("قبل اللقاء", 0..<3, d); part("بعده", 3..<6, d); part("في مواعيدها", 6..<10, d) } } }
    private func part(_ t: String, _ r: Range<Int>, _ d: J) -> some View { VStack(alignment: .leading, spacing: 4) { Heading(t); ForEach(Array(jobs[r])) { j in if j.id != jobs[r.lowerBound].id { Sep() }; row(j, d["on"][j.id].yes) } } }
    private func row(_ j: Job, _ on: Bool) -> some View { Switch(j.title, j.text, on: on, enabled: !w.busy, set: { save(["name": j.id, "on": $0]) }) }
    private func top(_ d: J) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Heading(d["ready"].yes ? "تصل " + ar(d["ready"].i) + " من " + ar(d["people"].i) : "لم يفعّلها أحدٌ بعد")
                Words("على أجهزتهم، والباقون يجدونها داخل المقرأة", 14, .regular)
            }
            Words("التذكير قبل اللقاء بـ", 15, .semibold)
            Seg([(15, "١٥ دقيقة"), (30, "٣٠ دقيقة"), (60, "ساعة")], d["lead"].i) { save(["lead": String($0)], "حُفظ.") }
        }
    }
    private func save(_ b: [String: Any?], _ done: String = "") { w.run(done, then: { Store.shared.refresh(url) }) { try await Api.post("/admin/automation", b) } }
}
