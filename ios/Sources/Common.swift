import SwiftUI

// ───── Before signing in ─────
private func latinDigits(_ s: String) -> String { String(s.compactMap { c in c.wholeNumberValue.map { Character(String($0)) } }) }
private func isToken(_ s: String) -> Bool { s.range(of: "^[A-Za-z0-9_-]{32}$", options: .regularExpression) != nil }
struct Password: View {
    let label: String; @Binding var text: String
    init(_ label: String, _ text: Binding<String>) { self.label = label; _text = text }
    var body: some View { Field(label, $text, secure: true) }
}
struct LoginScreen: View {
    @State private var code = ""; @State private var word = ""; @State private var w = Work()
    var body: some View {
        Gate("", open: true) { Story(f: false).padding(.horizontal, 4); promise; door; form; others }
            .task { if Store.shared.door == nil { await Store.shared.boot() } }
            .onChange(of: code) { _, v in let c = String(latinDigits(v).prefix(6)); if c != v { code = c } }
    }
    private var promise: some View { VStack(spacing: 6) { Slogan("صوتُك يُسمَع فترتقي", "تلاوتُك"); Txt("لقاؤك مع القرآن وشيخك، من أيّ مكان", center: true) }.frame(maxWidth: .infinity) }
    @ViewBuilder private var door: some View {
        if let d = Store.shared.door { Card { Txt("جرّبها بلمسة، ببياناتٍ تجريبية", .medium); Tiles(d["people"].list.map { ($0[1].s, $0[0].s) }, 3, on: { $0 == code && w.busy }, pick: { c in code = c; enter(c, d["word"].s) }) } }
    }
    private var form: some View {
        Card { Field("رقم الدخول", $code, max: 6, type: .numberPad, ltr: true); Password("كلمة المرور", $word)
            Btn(w.busy ? "لحظة…" : "ادخل", icon: "enter", on: !w.busy && code.count == 6 && !word.isEmpty) { enter(code, word) }
            Txt("نسيت كلمة مرورك؟ تعيدها لك إدارة المقرأة.", .caption) }
    }
    private var others: some View {
        Card(pad: 14) { Line("ليس لك حساب؟", "اطلب الانضمام في دقيقة", "plus", true, act: { Store.shared.link = "/app/join#" }); Sep()
            Line("وصلك رابط من الإدارة؟", "افتحه هنا: دعوةٌ أو متابعة وليّ أمر", "send", act: { Store.shared.link = "/app/activate#" }); Sep()
            Line("تحقّق من شهادةٍ أو إجازة", "برقمها المكتوب عليها", "star", act: { Store.shared.link = "/app/verify#" }) }
    }
    private func enter(_ c: String, _ p: String) { w.run { let s = try await Api.post("/auth/start", ["code": c]); let k = try await Secret.derive(p, s["salt"].s, s["iterations"].i); let r = try await Api.post("/auth/login", ["code": c, "key": k]); word = ""; Store.shared.become(r["user"]) } }
}
/// A line of the landing: its last word in green, over a stroke of the pen.
private struct Slogan: View {
    let first, last: String
    init(_ first: String, _ last: String) { self.first = first; self.last = last }
    var body: some View { HStack(spacing: 7) { Txt(first, .headlineM, lines: 1); Penned(last, .headlineM) }.minimumScaleFactor(0.6) }
}
/// Three pages before the first sign-in: what this is, and what it does for you.
struct Welcome: View {
    let done: () -> Void
    @State private var at = 0
    @State private var women = false
    init(_ done: @escaping () -> Void) { self.done = done }
    var body: some View {
        VStack(spacing: 0) {
            HStack { Txt("مقرأة الارتقاء", .medium); Spacer(); LinkBtn("تخطَّ", "", Purple, act: done) }.padding(.horizontal, 18).padding(.vertical, 10)
            TabView(selection: $at) { first.tag(0); second.tag(1); third.tag(2) }.tabViewStyle(.page(indexDisplayMode: .never))
            HStack(spacing: 8) { dots; Spacer(); Btn(at == 2 ? "ابدأ" : "التالي", .go, wide: false, act: next) }.padding(.horizontal, 22).padding(.bottom, 14)
        }.frame(maxWidth: 620).frame(maxWidth: .infinity).environment(\.layoutDirection, .rightToLeft)
    }
    private func next() { if at == 2 { done() } else { withAnimation { at += 1 } } }
    private var dots: some View { HStack(spacing: 7) { ForEach(0..<3, id: \.self) { i in Capsule().fill(i == at ? Solid : Tint2).frame(width: i == at ? 28 : 9, height: 9) } }.animation(.spring(duration: 0.35), value: at).accessibilityHidden(true) }
    private func page<C: View>(@ViewBuilder _ content: () -> C) -> some View { VStack(spacing: 16) { content() }.padding(.horizontal, 22).frame(maxWidth: .infinity, maxHeight: .infinity) }
    private var first: some View {
        page { Story(f: women); Seg([(false, "للرجال شيخ"), (true, "وللنساء معلّمة")], women) { women = $0 }.frame(width: 250); Slogan("صوتُك يُسمَع فترتقي", "تلاوتُك"); Txt("شيخٌ لك وحدك، في وقتك، يسمعك ويصحّح لك في لحظته.", .large, center: true) }
    }
    private var second: some View {
        page { Art("n-headset").frame(width: 230, height: 230); Slogan("وبين اللقاءين", "هاتفك يُسمِّع لك"); Txt("تُستر الآيات وتنكشف كلمةً كلمة وأنت تقرأ، وتعود إليك أخطاؤك حتى تثبت.", .large, center: true) }
    }
    private var third: some View {
        page { Art("s-circle").frame(width: 230, height: 230); Slogan("والباقي", "يمشي وحده"); Txt("يذكّرك بموعدك، ويرتّب يومك، ويحدّث تقويم هاتفك. وقل ما تريد بصوتك يُنفَّذ.", .large, center: true) }
    }
}
struct ActivateScreen: View {
    let token: String
    @State private var t = ""; @State private var paste = ""; @State private var who: J?; @State private var bad = ""; @State private var a = ""; @State private var b = ""; @State private var w = Work()
    init(token: String) { self.token = token }
    private var weak: String { a.isEmpty ? "" : Secret.weakness(a, who?["code"].s ?? "") }
    var body: some View {
        Gate(who.map { "أهلًا \($0["name"].s)" } ?? "تفعيل الحساب", who == nil ? "" : "بقيت كلمة مرورٍ تختارها", back: { Store.shared.link = "" }) {
            if !bad.isEmpty { Warn(bad) }
            if let p = who { number(p); form } else if !t.isEmpty { Wait() } else { pasting }
        }
        .onAppear { if t.isEmpty && isToken(token) { t = token } }
        .task(id: t) { guard !t.isEmpty else { return }; do { who = try await Api.post("/invite/look", ["token": t]) } catch { bad = say(error); t = "" } }
    }
    private var pasting: some View {
        Card { Txt("الصق الرابط الذي وصلك من إدارة المقرأة كاملًا.", .medium); Field("الرابط", $paste, max: 400, type: .URL, ltr: true)
            Btn("افتحه", on: isToken(tail)) { bad = ""; let x = tail; if paste.contains("/follow") { Store.shared.link = "/app/follow#\(x)" } else { t = x } } }
    }
    private var tail: String { String(paste.trimmingCharacters(in: .whitespacesAndNewlines).suffix(32)) }
    private func number(_ p: J) -> some View { Hero { Txt("رقم دخولك، احفظه", .small); Txt(ar(p["code"].s), .display) } }
    private var form: some View {
        Card { Password("اختر كلمة مرور", $a); if !weak.isEmpty { Warn(weak) }; Password("أعد كتابتها", $b)
            if !b.isEmpty && b.count >= a.count && a != b { Warn("الكلمتان مختلفتان.") }
            Btn(w.busy ? "لحظة…" : "احفظ وادخل", .go, on: !w.busy && !a.isEmpty && weak.isEmpty && a == b, act: save) }
    }
    private func save() { w.run { let (s, k) = try await Secret.fresh(a); let r = try await Api.post("/invite/accept", ["token": t, "salt": s, "key": k]); Store.shared.link = ""; Store.shared.become(r["user"]) } }
}
struct Prefs { var days = 127, part = "any", week = 2; var body: [String: Any?] { ["days": days, "part": part, "week": week] } }
struct PrefsPick: View {
    let v: Prefs; let set: (Prefs) -> Void
    init(_ v: Prefs, set: @escaping (Prefs) -> Void) { self.v = v; self.set = set }
    var body: some View {
        Txt("أيّ وقتٍ يناسب؟", .small); Tiles(PARTS, 2, on: { $0 == v.part }, pick: { p in change { $0.part = p } })
        Txt("كم لقاءً في الأسبوع؟", .small); Seg((1...5).map { ($0, ar($0)) }, v.week) { n in change { $0.week = n } }
        Txt("الأيّام المناسبة", .small); Wrap { ForEach(0..<7, id: \.self) { d in Chip(DAYS[d], (v.days >> d) & 1 == 1) { let n = v.days ^ (1 << d); if n != 0 { change { $0.days = n } } } } }
    }
    private func change(_ f: (inout Prefs) -> Void) { var x = v; f(&x); set(x) }
}
let WHO: [(Int, String)] = [(0, "رجل"), (1, "امرأة"), (2, "ولد"), (3, "بنت")]
struct JoinScreen: View {
    @State private var who = -1; @State private var goal = ""; @State private var name = ""; @State private var phone = ""; @State private var guardian = ""; @State private var agreed = false; @State private var prefs = Prefs(); @State private var note = ""; @State private var done = false; @State private var w = Work()
    private var child: Bool { who >= 2 }
    private func long(_ s: String, _ n: Int) -> Bool { s.trimmingCharacters(in: .whitespaces).count > n }
    private var good: Bool { let base = who >= 0 && !goal.isEmpty && long(name, 1) && long(phone, 7); return base && (!child || (agreed && long(guardian, 1))) }
    var body: some View {
        Gate(done ? "وصلنا طلبك" : "طلب الانضمام", done ? "" : "شيخٌ لك وحدك، في الوقت الذي يناسبك", back: { Store.shared.link = "" }) {
            if done { Card { Nothing("check", "نختار لك شيخًا في وقتك", "ثم يصلك على رقمك موعدك ورابطٌ تفتح به حسابك."); Btn("تمّ") { Store.shared.link = "" } } } else { Card { first; people; last } }
        }
    }
    @ViewBuilder private var first: some View {
        Txt("لمن اللقاء؟", .small); Tiles(WHO, 4, on: { $0 == who }, pick: { who = $0 })
        Txt("ماذا تريد؟", .small); Tiles([("hifz", "أحفظ وأضبط تلاوتي"), ("ijazah", "أختم على شيخٍ وأُجاز"), ("tafsir", "أفهم معاني الآيات")], 1, on: { $0 == goal }, pick: { goal = $0 })
    }
    @ViewBuilder private var people: some View {
        Field(child ? "اسم القارئ" : "الاسم", $name, max: 80)
        if child { Field("اسم وليّ الأمر", $guardian, max: 80); Check("أنا وليّ أمره وأوافق على انضمامه", "وعلى أن يلتقي شيخه منفردًا بالصوت. يصلني رابطٌ أتابعه منه، وللإدارة أن تدخل أيّ لقاء.", on: agreed, set: { agreed = $0 }) }
        Field(child ? "هاتف وليّ الأمر (واتساب)" : "الهاتف (واتساب)", $phone, max: 20, type: .phonePad, ltr: true)
    }
    @ViewBuilder private var last: some View {
        PrefsPick(prefs) { prefs = $0 }; Field("كلمةٌ عن تلاوتك (إن شئت)", $note, max: 300, lines: 2)
        Btn("أرسل الطلب", .go, icon: "send", on: good && !w.busy, act: send); Txt("الانضمام مجّانيّ، ورقمك لا يراه إلا إدارة المقرأة.", .caption)
    }
    private func send() {
        var b: [String: Any?] = ["name": name, "phone": phone, "goal": goal == "tafsir" ? "tilawah" : goal, "kind": goal, "gender": who % 2 == 0 ? "m" : "f", "child": child, "note": note, "prefs": prefs.body]
        if child { b["guardian"] = guardian; b["consent"] = agreed; b["solo"] = agreed }
        let out = b; w.run(then: { done = true }) { try await Api.post("/apply", out) }
    }
}
struct VerifyScreen: View {
    let ref: String
    @State private var text = ""; @State private var found: J?; @State private var bad = ""; @State private var w = Work()
    init(ref: String) { self.ref = ref; _text = State(initialValue: String(ref.uppercased().prefix(9))) }
    var body: some View {
        Gate("تحقّق من ورقة", "إجازةٌ أو شهادة إتمامٍ من مقرأة الارتقاء", back: { Store.shared.link = "" }) {
            Card { Field("رقم التحقّق المكتوب عليها", $text, max: 9, type: .asciiCapable, ltr: true); Btn("تحقّق", on: !w.busy && text.filter { $0.isLetter || $0.isNumber }.count == 8, act: look) }
            if !bad.isEmpty { Warn(bad) }
            if let d = found { Hero { Pill("ورقةٌ صحيحة", Wash, Green, icon: "check"); Txt(d["student"].s, .headline); Txt(d["what"].s, .title); Txt("كتبها \(d["supervisor"].s)، \(fullDate(d["at"].i))") } }
        }
    }
    private func look() { found = nil; bad = ""; w.run { do { found = try await Api.post("/verify", ["ref": text.trimmingCharacters(in: .whitespaces)]) } catch let e as ApiError { bad = e.status == 404 ? "لا ورقة عندنا بهذا الرقم. راجعه حرفًا حرفًا." : say(e) } } }
}

// ───── The guardian's page: from their own link they follow their child, with no account ─────
struct FollowScreen: View {
    let token: String
    @State private var t = ""; @State private var d: J?; @State private var bad = ""; @State private var turn = 0; @State private var month: J?; @State private var sorry: Item?; @State private var why = ""; @State private var asking: Asking?; @State private var w = Work()
    init(token: String) { self.token = token }
    var body: some View {
        Gate(d.map { "\($0["name"].s) مع القرآن" } ?? "صفحة وليّ الأمر", back: { if month != nil { month = nil } else { Store.shared.link = "" } }) {
            if !bad.isEmpty { Warn(bad, "lock") }
            if let m = month { MonthPaper(m) } else if let x = d { whole(x) } else if bad.isEmpty { Wait() }
        }
        .task(id: turn) { await load() }.ask($asking)
        .sheet(item: $sorry) { h in SheetBox("اعتذارٌ عن \(whenText(h.j["next"].i))") { Field("السبب (إن شئت)", $why); Btn("أرسل الاعتذار", icon: "send", on: !w.busy) { excuse(h.j) } } }
    }
    @ViewBuilder private func whole(_ x: J) -> some View { report; ForEach(x["places"].list.map { Item($0) }) { place($0.j) }; turns(x); if x["child"].yes { permits(x) } }
    private func load() async {
        if isToken(token) { Keychain.set("follow", token); t = token } else { t = Keychain.get("follow") ?? "" }
        if t.isEmpty { bad = "افتح الرابط الذي وصلك من إدارة المقرأة."; return }
        do { d = try await Api.post("/follow", ["token": t]); bad = "" } catch { bad = say(error) }
    }
    private var report: some View { Card(pad: 14) { Line("تقرير الشهر", "ما قرأه وثبّته، وحضوره", "table", true, act: { w.run { month = try await Api.post("/follow/month", ["token": t]) } }) } }
    @ViewBuilder private func place(_ h: J) -> some View {
        let away = h["excused"].list.contains { $0.i == h["next"].i }, live = h["liveAt"].yes
        Deep { Txt("\(kind(h["kind"].s).label)، مع \(h["supervisor"].s)"); Txt(live ? "لقاؤه جارٍ الآن" : h["next"].yes ? whenText(h["next"].i) : "لم يُحدَّد موعده", .headline)
            if let s = h["portion"].span { Txt("وِرده: \(spanText(s))") }
            if h["next"].yes && !live { if away { Txt("اعتذرتم عنه، ووصل الشيخ", .small) } else { Btn("لن يستطيع الحضور", .light, small: true) { why = ""; sorry = Item(h) } } } }
        if !h["goal"].no { Card { GoalView(h["goal"]) } }
    }
    private func turns(_ x: J) -> some View {
        Card { Head("آخر لقاءاته", "وما قاله شيخه", "voice"); if x["turns"].list.isEmpty { Nothing("voice", "لا لقاءات بعد") }
            Rows(x["turns"].list, key: "at") { u in VStack(alignment: .leading, spacing: 8) { Line(u["span"].span.map(spanText) ?? kind(u["kind"].s).meet, whenText(u["at"].i)) { Rate(u["rating"].i) }; if u["note"].yes { Note(u["note"].s) } } } }
    }
    private func permits(_ x: J) -> some View {
        Card { Head("إذنك", "تسحبه متى شئت، ويُعاد بعد تواصلك مع الإدارة", "shield"); permit(x["solo"].yes, "يلتقي شيخه وحده", false); Sep(); permit(x["camera"].yes, "يفتح كاميرته", true); Txt("للإدارة أن تدخل أيّ لقاءٍ مستمعةً، ويُرى اسمها. ولا تُسجَّل اللقاءات.", .caption) }
    }
    private func permit(_ on: Bool, _ title: String, _ camera: Bool) -> some View {
        Line(title) { if on { LinkBtn("اسحبه") { askWithdraw(camera) } } else { Txt("لم تأذن") } }
    }
    private func askWithdraw(_ camera: Bool) { asking = Asking("سحب إذنك؟", camera ? "لا تُفتح كاميرته في لقاءاته بعد الآن." : "لا يُفتح له لقاءٌ مع شيخه حتى تتواصل مع الإدارة.", "اسحبه") { withdraw(camera) } }
    private func withdraw(_ camera: Bool) { let cam: Bool? = camera ? true : nil; w.run("سُحب إذنك، وأُخبرت الإدارة.", then: { turn += 1 }) { try await Api.post("/follow/withdraw", ["token": t, "camera": cam]) } }
    private func excuse(_ h: J) { w.run("وصل اعتذارك الشيخ.", then: { sorry = nil; turn += 1 }) { try await Api.post("/follow/excuse", ["token": t, "halaqa": h["id"].s, "at": h["next"].i, "reason": why]) } }
}

// ───── Pieces many screens share ─────
struct GoalView: View {
    let x: J; init(_ j: J) { x = j }
    private var p: Int { x["done"].i >= x["all"].i ? 100 : min(99, Int(x["share"].f * 100)) }
    private var line: String {
        if p == 100 { return "بلغتموه، الحمد لله" }
        var t = "\(ar(x["done"].i)) من \(ar(x["all"].i)) آية"; if x["by"].yes { t += "، والموعد \(dayMonth(x["by"].i))" }; if x["eta"].yes { t += ". بهذا القدر يتمّ في \(monthYear(x["eta"].i))" }; return t
    }
    var body: some View { VStack(alignment: .leading, spacing: 10) { HStack { VStack(alignment: .leading) { Txt("الهدف", .caption); Txt(x.span.map(spanText) ?? "", .medium) }; Spacer(); Txt("\(ar(p))٪", .headline, Green) }; Meter(Double(p) / 100); Txt(line, .caption) } }
}
struct MarkBox: View { let m: J; var size: CGFloat = 28; var body: some View { VStack(spacing: 2) { WordAt(m["s"].i, m["a"].i, m["w"].i, size); Txt(markLabel(m["kind"].s), .tiny) }.padding(.horizontal, 11).padding(.vertical, 5).background(m["done"].yes ? Wash : Tint, in: .rect(cornerRadius: 15)) } }
struct TurnCard: View {
    let t: J; init(_ t: J) { self.t = t }
    private var sub: String { var s = "\(day(t["at"].i))، \(t["halaqa"].s)"; if t["seconds"].yes { s += "، \(ar(max(1, t["seconds"].i / 60))) د" }; return s }
    var body: some View {
        Card { Head(t["span"].span.map(spanText) ?? t["halaqa"].s, sub) { Rate(t["rating"].i) }; Details(t["detail"]); if t["note"].yes { Note(t["note"].s) }
            if !t["marks"].list.isEmpty { Side { ForEach(t["marks"].list.map { Item($0) }) { MarkBox(m: $0.j, size: 26) } } } }
    }
}
struct Details: View {
    let d: J; init(_ d: J) { self.d = d }
    private var names: [String] { var out: [String] = []; for k in KINDS { for c in k.criteria where d["c"][c].yes && !out.contains(c) { out.append(c) } }; return out }
    private var counts: [String] { let l: [(String, String)] = [("j", "جليّ"), ("k", "خفيّ"), ("t", "تردّد")]; return l.compactMap { d[$0.0].yes ? "\($0.1) \(ar(d[$0.0].i))" : nil } }
    var body: some View { if !names.isEmpty || !counts.isEmpty { Wrap { ForEach(names, id: \.self) { n in Pill("\(n): \(LEVEL[d["c"][n].i] ?? "")", d["c"][n].i == 3 ? Wash : Tint) }; ForEach(counts, id: \.self) { Pill($0) } } } }
}
struct Skills: View {
    let l: [J]; init(_ l: [J]) { self.l = l }
    var body: some View { ForEach(l.map { Item($0, "name") }) { x in HStack(spacing: 12) { Txt(x.j["name"].s, .small).frame(width: 96, alignment: .leading); Meter(x.j["avg"].f / 3, green: x.j["avg"].f >= 2.3); Txt(LEVEL[Int(x.j["avg"].f.rounded())] ?? "", .tiny) } } }
}
private struct Dot: Identifiable { let id: Int, on: Bool, name: String }
private struct DotRow: View {
    let l: [Dot]
    var body: some View { HStack(spacing: 2) { ForEach(l) { x in cell(x) } } }
    private func cell(_ x: Dot) -> some View { VStack(spacing: 4) { ZStack { Circle().fill(x.on ? Leafy : Tint); if x.on { Icon("check", 16, .white, weight: 2.8) } }.frame(width: 32, height: 32); Txt(x.name, .tiny, lines: 1).minimumScaleFactor(0.7) }.frame(maxWidth: .infinity) }
}
struct WeekDots: View { let l: [J]; init(_ l: [J]) { self.l = l }; var body: some View { DotRow(l: l.map { x in Dot(id: x["day"].i, on: x["on"].yes, name: short(DAYS[(x["day"].i + 4) % 7])) }) } }
struct Came: View {
    let l: [J], title: String; init(_ l: [J], _ title: String = "الحضور") { self.l = l; self.title = title }
    private func when(_ at: Int) -> String { var c = Calendar(identifier: .gregorian); c.timeZone = Zone.zone; let d = Date(timeIntervalSince1970: Double(at) / 1000); return "\(ar(c.component(.day, from: d)))/\(ar(c.component(.month, from: d)))" }
    private var dots: [Dot] { l.suffix(8).map { Dot(id: $0["at"].i, on: $0["present"].yes, name: when($0["at"].i)) } }
    var body: some View { if !l.isEmpty { Card { Head(title, "\(ar(l.filter { $0["present"].yes }.count)) من آخر \(ar(l.count)) لقاءات", "check", true); DotRow(l: dots) } } }
}
/// What is counted, side by side.
struct Sum: View {
    let l: [(String, String)], deep: Bool; init(_ l: [(String, String)], deep: Bool = false) { self.l = l; self.deep = deep }
    private var row: some View { HStack(alignment: .top) { ForEach(l, id: \.1) { x in VStack(spacing: 2) { Txt(x.0, .headline, lines: 1); Txt(x.1, .tiny, center: true) }.frame(maxWidth: .infinity) } } }
    var body: some View { if deep { Deep { row } } else { Hero { row } } }
}

/// A day of meetings on one rail, with the present moment drawn across it.
struct Agenda: View {
    let l: [Meet], sub: (Meet) -> String, name: ((Meet) -> String)?, f: Bool, pick: (Meet) -> Void
    init(_ l: [Meet], sub: @escaping (Meet) -> String, name: ((Meet) -> String)? = nil, f: Bool = false, pick: @escaping (Meet) -> Void) { self.l = l; self.sub = sub; self.name = name; self.f = f; self.pick = pick }
    private var now: Int { Store.shared.tick }
    /// The meeting before which the present moment stands; -1 on another day, or before the first.
    private var gap: Int {
        let t = now, i = l.firstIndex { $0.at > t } ?? -1, today = amman(t)
        return i > 0 && l.contains { amman($0.at) == today } ? i : -1
    }
    var body: some View {
        let g = gap
        VStack(spacing: 0) { ForEach(Array(l.enumerated()), id: \.element.id) { p in if p.offset == g { present }; Button { pick(p.element) } label: { row(p.element, p.offset) }.buttonStyle(.plain) } }
    }
    private var present: some View {
        HStack(spacing: 9) { Txt(clock(now), .tiny, Green, lines: 1).minimumScaleFactor(0.8).frame(width: 60, alignment: .leading); Circle().fill(Leafy).frame(width: 9, height: 9).frame(width: 12); Capsule().fill(Leafy.opacity(0.45)).frame(height: 2) }.padding(.vertical, 3)
    }
    private func row(_ x: Meet, _ i: Int) -> some View {
        let n = name?(x) ?? x.who, tail = x.was != nil ? " · منقول" : x.extra ? " · لقاءٌ زائد" : ""
        return HStack(spacing: 9) {
            Txt(clock(x.at), x.open ? .tiny : .caption, lines: 1).minimumScaleFactor(0.8).frame(width: 60, alignment: .leading)
            rail(x, first: i == 0, last: i == l.count - 1)
            HStack(spacing: 10) { Ava(n, f, 40); VStack(alignment: .leading, spacing: 1) { Txt(n, x.open ? .medium : .large, lines: 2); Txt(sub(x) + tail, .caption) }.frame(maxWidth: .infinity, alignment: .leading); badge(x) }.padding(.vertical, 8)
        }.fixedSize(horizontal: false, vertical: true).contentShape(Rectangle())
    }
    private func dot(_ s: String) -> Color { switch s { case "live", "done": return Leafy; case "late": return Solid; case "next": return Paper; default: return Tint2 } }
    private func rail(_ x: Meet, first: Bool, last: Bool) -> some View {
        let c = dot(x.state), none = Color.clear
        return ZStack {
            VStack(spacing: 0) { Rectangle().fill(first ? none : Tint2); Rectangle().fill(last ? none : Tint2) }.frame(width: 2)
            Circle().fill(x.state == "next" ? Solid : c).frame(width: 11, height: 11); Circle().fill(c).frame(width: 7.2, height: 7.2)
        }.frame(width: 12).frame(maxHeight: .infinity).accessibilityHidden(true)
    }
    @ViewBuilder private func badge(_ x: Meet) -> some View {
        switch x.state {
        case "live": Pill("الآن", Leafy, .white)
        case "late": Pill("حان وقته", Solid, .white)
        case "done": done(x.met ?? J(nil))
        case "next": soon(x.at)
        case "away": Pill(f ? "غابت" : "غاب")
        case "sorry": Pill(f ? "اعتذرت" : "اعتذر")
        case "missed": Pill("لم يُعقد")
        default: Pill("أُلغي")
        }
    }
    @ViewBuilder private func done(_ m: J) -> some View { if m["rating"].yes { Rate(m["rating"].i) } else if m["unrated"].yes { Pill("بلا تقدير") } else { Icon("check", 18, Green, weight: 2.8) } }
    @ViewBuilder private func soon(_ at: Int) -> some View { let u = until(at, Store.shared.tick); if !u.isEmpty && at - Store.shared.tick < 3 * HOUR { Pill(u, Wash) } }
}
/// A strip of seven days, four weeks ahead.
struct DayStrip: View {
    @Binding var week: Int; @Binding var at: Int; let has: (Int) -> Bool
    init(week: Binding<Int>, at: Binding<Int>, has: @escaping (Int) -> Bool) { _week = week; _at = at; self.has = has }
    private var title: String { week == 0 ? "هذا الأسبوع" : week == 1 ? "الأسبوع القادم" : "بعد \(ar(week)) أسابيع" }
    var body: some View {
        VStack(spacing: 9) { HStack { Round("back", "الأسبوع السابق", on: week > 0) { week -= 1 }; Spacer(); Txt(title, .medium); Spacer(); Round("next", "الأسبوع التالي", on: week < 3) { week += 1 } }
            HStack(spacing: 5) { ForEach(0..<7, id: \.self) { cell($0) } } }
    }
    private func cell(_ i: Int) -> some View {
        let d = midnight(Store.shared.tick) + (week * 7 + i) * DAY, on = i == at, c: Color = on ? .white : Purple
        return Button { at = i } label: { VStack(spacing: 3) { Txt(short(DAYS[weekDay(d, AMMAN)]), .tiny, c, lines: 1).minimumScaleFactor(0.6); Txt(dateNo(d, TimeZone(secondsFromGMT: AMMAN / 1000)!), .medium, c); Circle().fill(has(d) ? Green : .clear).frame(width: 5, height: 5) }.frame(maxWidth: .infinity).padding(.vertical, 8).background(on ? Solid : Paper, in: RoundedRectangle(cornerRadius: 17, style: .continuous)) }.buttonStyle(.plain)
    }
}
/// Free hours on real dates, a day at a time.
struct DatesPick: View {
    let l: [Int], v: Int?, set: (Int?) -> Void; @State private var chosen = ""
    init(_ l: [Int], _ v: Int?, set: @escaping (Int?) -> Void) { self.l = l; self.v = v; self.set = set }
    private var names: [String] { var out: [String] = []; for x in l { let n = day(x); if out.last != n { out.append(n) } }; return out }
    var body: some View { if l.isEmpty { Warn("لا وقت خاليًا في الأسبوعين القادمين.") } else { inner(names) } }
    @ViewBuilder private func inner(_ all: [String]) -> some View {
        let d = all.contains(chosen) ? chosen : all[0]
        Side { ForEach(all, id: \.self) { n in Chip(n, n == d) { chosen = n } } }
        Tiles(l.filter { day($0) == d }.map { ($0, clock($0)) }, 3, on: { $0 == v }, pick: { set(v == $0 ? nil : $0) })
    }
}
/// The week's times for one student: from what is free, and for the staff any other hour too.
struct TimesPick: View {
    let free: [Time], v: [Time], any: Bool, set: ([Time]) -> Void; @State private var chosen: Int?; @State private var hour = 1020
    init(_ free: [Time], _ v: [Time], any: Bool = false, set: @escaping ([Time]) -> Void) { self.free = free; self.v = v; self.any = any; self.set = set }
    private var d: Int { chosen ?? v.first?.d ?? free.first?.d ?? 0 }
    private var hours: [Time] { byTime(Array(Set(free + v))).filter { $0.d == d } }
    private var again: [Time] { guard let z = v.last else { return [] }; return Array(free.filter { t in t.m == z.m && !v.contains { $0.d == t.d } }.prefix(4)) }
    private func flip(_ t: Time) { set(v.contains(t) ? v.filter { $0 != t } : Array(byTime(v + [t]).prefix(7))) }
    var body: some View { mine; Side { ForEach(0..<7, id: \.self) { i in Chip(DAYS[i], i == d) { chosen = i } } }; choices; if any { other } }
    @ViewBuilder private var mine: some View { if v.isEmpty { Txt(free.isEmpty ? "لا وقت خاليًا في الأوقات المعلنة" : "اختر يومًا ثم ساعة") } else { Wrap { ForEach(v, id: \.self) { t in Chip("\(DAYS[t.d]) \(minutesClock(t.m))", true, icon: "close") { flip(t) } } } } }
    @ViewBuilder private var choices: some View {
        if hours.isEmpty { Txt("لا وقت خاليًا يوم \(DAYS[d])", .caption) } else { Tiles(hours.map { ($0, minutesClock($0.m)) }, 3, on: { v.contains($0) }, pick: flip) }
        if !again.isEmpty { Txt("والساعة نفسها", .small); Wrap { ForEach(again, id: \.self) { t in Chip(DAYS[t.d], icon: "plus") { flip(t) } } } }
    }
    private var other: some View { HStack { Txt("وقتٌ آخر يوم \(DAYS[d])", .small); TimeField(hour) { hour = $0 }; Btn("أضفه", .soft, wide: false, small: true) { let t = Time(d: d, m: hour); if !v.contains(t) { flip(t) } } } }
}
struct LessonSheet: View {
    let to: [(String, String)], span: Span?, saved: () -> Void
    @State private var who: Set<String>; @State private var x: Span?; @State private var title = ""; @State private var text = ""; @State private var w = Work(); @Environment(\.dismiss) private var dismiss
    init(to: [(String, String)], span: Span?, saved: @escaping () -> Void = {}) { self.to = to; self.span = span; self.saved = saved; _who = State(initialValue: to.count == 1 ? [to[0].0] : []); _x = State(initialValue: span) }
    private var name: String { title.trimmingCharacters(in: .whitespaces) }
    private var good: Bool { !who.isEmpty && (name.count > 1 || (x != nil && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)) }
    var body: some View {
        SheetBox("فائدة", "تبقى في دفتر من تختاره من طلابك") { if to.count > 1 { people }; Field("العنوان", $title, max: 120); Field("الفوائد، كلّ فائدةٍ في سطر", $text, max: 3000, lines: 4)
            if let s = x { SpanPick(s) { x = $0 }; LinkBtn("بلا آيات") { x = nil } } else { Btn("اربطها بآيات", .soft, icon: "mushaf", small: true) { x = Span(1, 1, 1, 7) } }
            Btn("أرسلها", .go, icon: "send", on: good && !w.busy, act: send) }
    }
    private func send() { let t = name.isEmpty ? x.map(spanText) ?? "" : name; w.run("وصلت الفائدة.", then: { saved(); dismiss() }) { try await Api.post("/supervisor/lessons", ["halaqat": Array(who), "title": t, "body": text, "span": x]) } }
    private var people: some View { Wrap { Chip("كلّهم", who.count == to.count) { who = who.count == to.count ? [] : Set(to.map { $0.0 }) }; ForEach(to, id: \.0) { p in Chip(p.1, who.contains(p.0)) { if who.contains(p.0) { who.remove(p.0) } else { who.insert(p.0) } } } } }
}
struct LessonCard: View {
    let l: J, listen: Bool, remove: (() -> Void)?
    init(_ l: J, listen: Bool, remove: (() -> Void)? = nil) { self.l = l; self.listen = listen; self.remove = remove }
    private var lines: [String] { l["body"].s.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
    private var sub: String { "\(day(l["at"].i))، \(l["name"].s)" + (l["span"].span.map { "، \(spanText($0))" } ?? "") }
    var body: some View {
        Card { Head(l["title"].s, sub) { if let remove { Round("close", "احذفها", fill: Tint, size: 38, act: remove) } }
            if lines.count == 1 { Note(lines[0]) } else { ForEach(Array(lines.enumerated()), id: \.offset) { x in HStack(alignment: .top, spacing: 10) { Txt(ar(x.offset + 1), .medium, Green); Txt(x.element, .large) } } }
            if listen, let s = l["span"].span { Listen(s, l["id"].s, "اسمع آيات الدرس") } }
    }
}
struct KnownSheet: View {
    let halaqa: String, saved: () -> Void
    @State private var juz: Set<Int> = []; @State private var own: [Span] = []; @State private var pick: Span?; @State private var was: [Item] = []; @State private var w = Work(); @Environment(\.dismiss) private var dismiss
    init(halaqa: String = "", saved: @escaping () -> Void = {}) { self.halaqa = halaqa; self.saved = saved }
    private var list: [Span] {
        var out: [Span] = [], last = -1
        for j in juz.sorted() { let s = spanOfPages(JUZ_PAGE[j - 1], j == 30 ? 604 : JUZ_PAGE[j] - 1); if j == last + 1, let p = out.last { out[out.count - 1] = Span(p.from, s.to) } else { out.append(s) }; last = j }
        return out + own
    }
    var body: some View {
        SheetBox(halaqa.isEmpty ? "محفوظك السابق" : "محفوظه السابق", "المس الأجزاء المحفوظة، فتدخل المراجعة موزّعةً على شهر") {
            Tiles((1...30).map { ($0, ar($0)) }, 6, on: { juz.contains($0) }, pick: { if juz.contains($0) { juz.remove($0) } else { juz.insert($0) } })
            picking; before
            Btn(list.isEmpty ? "اختر ما تحفظه" : "أضف \(count(list.count, "مقطعًا", "مقطعين", "مقاطع", "مقطعًا"))", .go, on: !list.isEmpty && !w.busy, act: save)
        }.task { if halaqa.isEmpty, let r = try? await Api.get("/student/known") { was = r["known"].list.map { Item($0) } } }
    }
    @ViewBuilder private var picking: some View {
        if let p = pick { SpanPick(p) { pick = $0 }; Btn("أضف \(spanText(p))", .soft, small: true) { own.append(p); pick = nil } } else { LinkBtn("سورةٌ أو آياتٌ بعينها", "plus") { pick = Span(67, 1, 67, 30) } }
        if !own.isEmpty { Wrap { ForEach(own) { s in Chip(spanText(s), icon: "close") { own.removeAll { $0 == s } } } } }
    }
    @ViewBuilder private var before: some View { if !was.isEmpty { Txt("مسجّلٌ من قبل", .small); ForEach(was) { k in Line(k.j["span"].span.map(spanText) ?? "") { LinkBtn("احذفه", on: !w.busy) { drop(k) } } } } }
    private func drop(_ k: Item) { w.run(then: { was.removeAll { $0.id == k.id }; saved() }) { try await Api.post("/student/known/\(k.id)/remove") } }
    private func save() { let l = list; w.run("دخل في المراجعة والاختبار.", then: { saved(); dismiss() }) { try await Api.post(halaqa.isEmpty ? "/student/known" : "/supervisor/halaqat/\(halaqa)/known", ["list": l]) } }
}
struct Tools: View {
    let l: [(String, String, String)], badge: (String) -> Int
    init(_ l: [(String, String, String)], badge: @escaping (String) -> Int = { _ in 0 }) { self.l = l; self.badge = badge }
    var body: some View { LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) { ForEach(l, id: \.0) { cell($0) } } }
    private func cell(_ x: (String, String, String)) -> some View { Button { buzz(); Store.shared.go(x.0) } label: { Card(pad: 14) { HStack { Ico(x.1, true, 40); Spacer(); if badge(x.0) > 0 { Pill(ar(badge(x.0)), Solid, .white) } }; Txt(x.2, .medium) } }.buttonStyle(.plain) }
}
/// Asked once, beside the first meeting, never as a wall.
struct BellAsk: View {
    @State private var show = false
    var body: some View {
        ZStack { Color.clear.frame(height: 0); if show { card } }
            .task { let on = await Notify.allowed(); show = !on && !UserDefaults.standard.bool(forKey: "nobell") }
    }
    private var card: some View {
        Card { Head(g("نذكّرك قبل لقائك", "نذكّركِ قبل لقائكِ"), "يصلك التذكير ولو كان التطبيق مغلقًا، وكلمة شيخك ووِردك الجديد", "bell", true)
            HStack(spacing: 9) { Btn("ذكّرني", .go, small: true, act: ring); Btn("ليس الآن", .soft, small: true, act: hide) } }
    }
    private func ring() { Task { let ok = await Notify.ask(); hide(); if ok { Push.on(); Store.shared.tell("يصلك التذكير على هاتفك.") } } }
    private func hide() { show = false; UserDefaults.standard.set(true, forKey: "nobell") }
}

// ───── Everyone's screens ─────
struct NoticesScreen: View {
    private struct Group_: Identifiable { let id: String; var list: [J] }
    @State private var older: [J] = []; @State private var more: Bool?; @State private var fresh: Set<String> = []; @State private var w = Work()
    var body: some View { Page("/notices") { BellAsk(); Load("/notices") { d in content(d).task(id: d["unread"].i) { await read(d) } } } }
    private func read(_ d: J) async { let n = d["notices"].list.filter { !$0["read"].yes }; if n.isEmpty { return }; fresh.formUnion(n.map { $0["id"].s }); Notify.clear(); if (try? await Api.post("/notices/read")) != nil { await Store.shared.load("/notices") } }
    private func all(_ d: J) -> [J] { var seen = Set<String>(); return (d["notices"].list + older).filter { seen.insert($0["id"].s).inserted } }
    private func days(_ l: [J]) -> [Group_] { var out: [Group_] = []; for n in l { let k = day(n["at"].i); if out.last?.id == k { out[out.count - 1].list.append(n) } else { out.append(Group_(id: k, list: [n])) } }; return out }
    private func content(_ d: J) -> some View {
        let l = all(d)
        return VStack(spacing: 14) { if l.isEmpty { Card { Nothing("bell", "لا إشعارات بعد", "تذكير لقاءاتك وما يجدّ فيها يصلك هنا.") } }
            ForEach(days(l)) { x in Card(pad: 14) { Txt(x.id, .title); Rows(x.list) { row($0) } } }
            if more ?? d["more"].yes { Btn("ما قبلها", .soft, on: !w.busy) { before(l.last?["at"].i ?? 0) } } }
    }
    private func before(_ at: Int) { w.run { let r = try await Api.get("/notices?before=\(at)"); older += r["notices"].list; more = r["more"].yes } }
    private func row(_ n: J) -> some View { Line(n["title"].s, n["body"].s, n["icon"].s, fresh.contains(n["id"].s), act: { if n["href"].s != "/app/notices" { Store.shared.go(n["href"].s) } }) { Txt(clock(n["at"].i), .tiny) } }
}
/// How the app looks: by day, by night, or as the phone is.
private struct ShadeCard: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Card { Head("المظهر", "الليليّ أرفق بالعين في الظلمة", scheme == .dark ? "moon" : "day", true); Seg([(0, "فاتح"), (2, "ليليّ"), (1, "مثل هاتفك")], Shade.shared.mode) { Shade.shared.mode = $0 } }
    }
}
/// What the maqraa does outside its own window: the phone's calendar, the home screen, and a word every day.
private struct AwayCard: View {
    @State private var dates = Dates.on
    @State private var daily = Daily.minute("day")
    private var student: Bool { Store.shared.me?.student == true }
    private var daySub: String { daily >= 0 ? minutesClock(daily) : student ? "بوِردك ومراجعتك" : "بما ينتظرك" }
    var body: some View {
        Card {
            Switch("مواعيدك في تقويم هاتفك", "تُكتب فيه وحدها، وما نُقل أو أُلغي يتغيّر فيه", on: dates, set: calendar); Sep()
            Line("ودجة الشاشة الرئيسية", "موعدك ووِردك أمامك بلا فتح التطبيق", "grid", true, act: { Store.shared.tell("اضغط مطوّلًا على الشاشة الرئيسية، ثم أضف أداةً، واختر المقرأة.") }); Sep()
            Switch("ذكّرني كلّ يوم", daySub, on: daily >= 0, set: { $0 ? ring() : keep(-1) })
            if daily >= 0 { TimeField(daily) { keep($0) } }
        }
    }
    private func calendar(_ yes: Bool) {
        if !yes { Dates.on = false; dates = false; Dates.drop(); return }
        Task {
            guard await Dates.ask() else { Store.shared.tell("اسمح بالتقويم من إعدادات الهاتف.", true); return }
            Dates.on = true; dates = true; let s = Store.shared
            if let me = s.me, let d = s.data[s.home] { Outside.keep(d, me) }
            s.tell("مواعيدك في تقويم هاتفك، وتتحدّث وحدها.")
        }
    }
    /// Without leave to notify, nothing would ring: it is asked for here.
    private func ring() { keep(1200); Task { if !(await Notify.allowed()) { _ = await Notify.ask() } } }
    private func keep(_ m: Int) {
        daily = m; let at: Int? = m < 0 ? nil : m
        Daily.set("day", at, student ? "وِردك اليوم" : "المقرأة اليوم", student ? "دقائق قليلة تحفظ ما حفظت." : "نظرةٌ سريعة تكفي.", "/app")
    }
}
struct MeScreen: View {
    @State private var on = false; @State private var lead = Remind.lead; @State private var word = false; @State private var log = false; @State private var asking: Asking?; @State private var w = Work(); @Environment(\.openURL) private var openURL
    private var me: Me? { Store.shared.me }
    var body: some View {
        Page("/me/devices", "/push") { who; bell; ShadeCard(); if me?.admin == false { AwayCard() }; links; devices; Btn(g("سجّل الخروج", "سجّلي الخروج"), .line, icon: "exit", act: out); Txt("الإصدار \(ar(Api.version))", .caption, center: true).frame(maxWidth: .infinity) }
            .task { on = await Notify.allowed() }.ask($asking).sheet(isPresented: $word) { WordSheet() }.sheet(isPresented: $log) { AuditSheet() }
    }
    private func out() { asking = Asking("تسجيل الخروج؟", "يُمحى ما حُفظ من بياناتك على هذا الجهاز.", "اخرج") { Task { await Store.shared.goodbye() } } }
    private var role: String { me?.student == true ? g("طالب", "طالبة") : me?.sheikh == true ? g("شيخ", "شيخة") : g("مدير", "مديرة") }
    private var who: some View { Hero { HStack(spacing: 14) { Ava(me?.name ?? "", me?.f ?? false, 74); VStack(alignment: .leading) { Txt(me?.name ?? "", .headline); Txt(role); Txt("رقم الدخول \(ar(me?.code ?? ""))", .small) } } } }
    private var bell: some View {
        Card { Head("الإشعارات", on ? "تصل هاتفك ولو كان التطبيق مغلقًا" : "تجدها داخل المقرأة، ولا تصل هاتفك بعد", "bell", true)
            if on { rung } else { Btn("فعّلها", .go, small: true, act: ring) } }
    }
    @ViewBuilder private var rung: some View { if me?.admin == false { leads }; doors; Txt("من العاشرة والنصف ليلًا إلى السادسة والنصف صباحًا لا يصلك إلا ما يخصّ لقاءً قريبًا.", .caption); Btn("جرّبها الآن", .soft, small: true, on: !w.busy) { w.run { try await Api.post("/push/try"); await Notify.look() } } }
    private func ring() { Task { on = await Notify.ask(); if on { Push.on() } else if let u = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(u) } } }
    @ViewBuilder private var leads: some View { Txt("ذكّرني قبل لقائي بـ", .small); Seg([(10, "١٠ د"), (15, "١٥ د"), (30, "٣٠ د"), (60, "ساعة")], lead, pick: setLead) }
    private func setLead(_ n: Int) { lead = n; Remind.lead = n; if let d = Store.shared.data[Store.shared.home], let r = me?.role { Remind.plan(home: d, role: r) } }
    private var kinds: [(String, String, String)] {
        var l = [("halaqa", "اللقاءات ومواعيدها", "التذكير قبلها، وحين تُفتح، وما أُلغي أو نُقل")]; if me?.student == true { l.append(("wird", "الأوراد والمراجعة", "وِردك الجديد، وتقدير قراءتك")) }
        l.append(("talk", "الأسئلة والرسائل", "الجواب والفوائد ورسائل الإدارة")); if me?.admin == true { l.append(("admin", "أمور الإدارة", "الطلبات، وما تأخّر، وموجز الصباح")) }; return l
    }
    private var doors: some View { Load("/push") { d in VStack(spacing: 0) { ForEach(kinds, id: \.0) { k in Switch(k.1, k.2, on: !muted(d).contains(k.0), enabled: !w.busy) { mute(muted(d), k.0, $0) } } } } }
    private func muted(_ d: J) -> [String] { d["mute"].list.map { $0.s } }
    private func mute(_ now: [String], _ k: String, _ v: Bool) { let next = v ? now.filter { $0 != k } : now + [k]; w.run { try await Api.post("/push/mute", ["kinds": next]); await Store.shared.load("/push") } }
    private var links: some View { Card(pad: 14) { Line("تغيير كلمة المرور", "تخرج الأجهزة الأخرى معها", "key", act: { word = true }); Sep(); if me?.admin == true { Line("سجلّ الإدارة", "كلُّ ما غيّرته الإدارة، ومن غيّره", "list", act: { log = true }); Sep() }; Line("صفحة المقرأة", "التعريف بها والأسئلة", "spark", act: { openURL(URL(string: "https://maqraa.alerteqaa.org")!) }) } }
    private var devices: some View { Card { Head("أجهزتك", "من أين دخلتَ إلى حسابك", "phone"); Load("/me/devices") { d in VStack(spacing: 8) { Rows(d["devices"].list, key: "seenAt") { x in Line(x["device"].s, x["here"].yes ? "هذا الجهاز" : day(x["seenAt"].i), "phone", x["here"].yes) }; if d["devices"].list.count > 1 { Btn("أخرج الأجهزة الأخرى", .soft, small: true, on: !w.busy, act: clear) } } } } }
    private func clear() { w.run("خرجت الأجهزة الأخرى.") { try await Api.post("/me/devices/clear"); await Store.shared.load("/me/devices") } }
}
private struct WordSheet: View {
    @State private var a = ""; @State private var b = ""; @State private var w = Work(); @Environment(\.dismiss) private var dismiss
    private var code: String { Store.shared.me?.code ?? "" }
    private var weak: String { b.isEmpty ? "" : Secret.weakness(b, code) }
    var body: some View { SheetBox("تغيير كلمة المرور") { Password("الحالية", $a); Password("الجديدة", $b); if !weak.isEmpty { Warn(weak) }; Btn(w.busy ? "لحظة…" : "احفظ", .go, on: !w.busy && !a.isEmpty && !b.isEmpty && weak.isEmpty, act: save) } }
    private func save() { let c = code; w.run("تغيّرت كلمة المرور، وخرجت الأجهزة الأخرى.", then: { Store.shared.refresh("/me/devices"); dismiss() }) { let s = try await Api.post("/auth/start", ["code": c]); let k = try await Secret.derive(a, s["salt"].s, s["iterations"].i); let (salt, key) = try await Secret.fresh(b); try await Api.post("/me/password", ["key": k, "salt": salt, "next": key]) } }
}
private let ACTION: [String: String] = ["request.accept": "قبل طلبًا:", "request.decline": "اعتذر عن طلب", "person.add": "أضاف", "person.invite": "أنشأ رابطًا لـ", "person.kinds": "غيّر اختصاص", "person.suspend": "أوقف حساب", "person.restore": "أعاد حساب", "guardian.solo_yes": "سجّل إذن وليّ أمر", "guardian.solo_no": "ألغى إذن وليّ أمر", "guardian.camera_yes": "سجّل إذن الكاميرا", "guardian.camera_no": "ألغى إذن الكاميرا", "halaqa.add": "وضع مع شيخ:", "halaqa.edit": "غيّر مواعيد", "halaqa.move": "نقل إلى شيخٍ آخر:", "halaqa.archive": "أنهى متابعة", "guardian.link": "أنشأ رابط وليّ أمر", "guardian.link_off": "أغلق رابط وليّ أمر", "automation": "غيّر العمل التلقائي", "ijazah.give": "كتب إجازةً لـ", "cert.give": "كتب شهادةً لـ", "closure.add": "أعلن إجازةً:", "closure.drop": "ألغى إجازةً:", "want.yes": "أجاب طلب", "want.no": "اعتذر عن طلب"]
private struct AuditSheet: View {
    var body: some View { SheetBox("سجلّ الإدارة") { Load("/admin/audit") { d in VStack(spacing: 0) { ForEach(Array(d["rows"].list.enumerated()), id: \.offset) { x in row(x.element); Sep() } } } } }
    private func row(_ r: J) -> some View { Line("\(ACTION[r["action"].s] ?? r["action"].s) \(r["target"].no ? r["detail"].s : r["target"].s)", "\(r["actor"].s) · \(day(r["at"].i))") }
}

// ───── The month, the certificate, the ijazah ─────
struct MonthScreen: View {
    let path: String; @State private var m = ""
    init(path: String) { self.path = path }
    private var url: String { path + (m.isEmpty ? "" : "?m=\(m)") }
    var body: some View { Page(url) { Load(url) { d in VStack(spacing: 14) { bar(d); MonthPaper(d); Btn("أرسله", icon: "send") { share(monthText(d)) } } }.id(url) } }
    private func bar(_ d: J) -> some View { HStack { Round("back", "الشهر السابق") { step(d, -1) }; Spacer(); Txt(monthYear(d["from"].i + DAY), .title); Spacer(); Round("next", "الشهر التالي", on: d["to"].i < Store.shared.tick) { step(d, 1) } } }
    private func step(_ d: J, _ by: Int) { let p = d["month"].s.split(separator: "-").compactMap { Int($0) }; guard p.count == 2 else { return }; let n = p[0] * 12 + p[1] - 1 + by; m = String(format: "%04d-%02d", n / 12, n % 12 + 1) }
}
/// The month in words, for whoever it is sent to: one by one here, all of them from the pulse.
func monthText(_ d: J) -> String {
    var t = "تقرير \(d["name"].s) في مقرأة الارتقاء، \(monthYear(d["from"].i + DAY))"
    t += "\nحضر \(ar(d["came"].i)) من \(ar(d["meetings"].i)) لقاءات، \(ar(d["minutes"].i)) دقيقة مع شيخه."
    t += "\nقرأ \(ar(d["ayat"].i)) آيةً جديدة، وراجع \(pagesText(d["reviewed"].i))."
    t += "\nثبّت \(ar(d["marks"]["fixed"].i)) من كلماته."
    let s: [String] = d["surahs"].list.map { "سورة " + SURAHS[$0.i - 1] }; if !s.isEmpty { t += "\nأتمّ: " + s.joined(separator: "، ") }; return t
}
struct MonthPaper: View {
    let d: J; init(_ d: J) { self.d = d }
    private var parts: [String] { d["juz"].list.map { "الجزء \(ar($0.i))" } + d["surahs"].list.map { "سورة \(SURAHS[$0.i - 1])" } }
    var body: some View { VStack(spacing: 14) { top; sums; work; if !d["skills"].list.isEmpty { Card { Head("المهارات", "من تقييم الشيخ", "star", true); Skills(d["skills"].list) } }; notes; turns } }
    private var sums: some View { Sum([("\(ar(d["came"].i))/\(ar(d["meetings"].i))", "حضر"), (ar(d["minutes"].i), "دقيقة"), (ar(d["ayat"].i), "آيةً جديدة"), (ar(d["days"].i), "يوم عمل")], deep: true) }
    private var top: some View { Hero { Txt(d["name"].s, .headlineM); Txt("مع القرآن في \(monthYear(d["from"].i + DAY))", .small); if !d["sheikhs"].list.isEmpty { Txt("مع " + d["sheikhs"].list.map { $0.s }.joined(separator: "، ")) } } }
    private var work: some View { Card { Line("راجع \(pagesText(d["reviewed"].i))", "", "swap"); Line("ثبّت \(ar(d["marks"]["fixed"].i)) من كلماته", "وعُلّم عليه \(ar(d["marks"]["made"].i))", "ear", true); if !parts.isEmpty { Txt("أتمّ هذا الشهر", .small); Wrap { ForEach(parts, id: \.self) { Pill($0, Wash, Green, icon: "star") } } } } }
    private var notes: some View { ForEach(d["notes"].list.map { Item($0, "at") }) { n in Card { Txt("\(n.j["sheikh"].s)، \(day(n.j["at"].i))", .small); Note(n.j["note"].s) } } }
    @ViewBuilder private var turns: some View { if !d["turns"].list.isEmpty { Card { Txt("ما قرأه", .title); Rows(d["turns"].list, key: "at") { t in Line(t["span"].span.map(spanText) ?? "", day(t["at"].i)) { Rate(t["rating"].i) } } } } }
}
private func titled(_ n: String, _ f: Bool) -> String { n.range(of: "^(ال)?شيخة?\\s", options: .regularExpression) != nil ? n : "\(f ? "الشيخة" : "الشيخ") \(n)" }
private func refOf(_ id: String) -> String { let r = String(id.dropFirst(2).prefix(8)).uppercased(); return "\(r.prefix(4))-\(r.dropFirst(4))" }
private struct Parchment<C: View>: View {
    @ViewBuilder let content: C
    var body: some View { VStack(spacing: 13) { Txt("مقرأة الارتقاء", .medium, Green); Text("بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ").font(.custom("KFGQPCHAFSUthmanicScript-Regula", size: 23)).foregroundStyle(Purple); content }.multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.horizontal, 22).padding(.vertical, 30).background(Paper, in: RoundedRectangle(cornerRadius: 26, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Tint2, lineWidth: 2).padding(7).allowsHitTesting(false) } }
}
private struct PaperEnd: View { let id: String, at: Int; var body: some View { VStack(spacing: 5) { Txt("\(hijri(at, year: true))، \(fullDate(at))", .small, center: true); Txt("رقم التحقّق  \(refOf(id))", .medium, center: true); Txt("maqraa.alerteqaa.org/app/verify", .caption, center: true) } } }
struct CertScreen: View {
    let id: String; init(id: String) { self.id = id }
    var body: some View { Page("/cert/\(id)") { Load("/cert/\(id)") { d in VStack(spacing: 14) { paper(d); Btn("أرسلها", icon: "send") { share(words(d)) } } } } }
    private func sheikh(_ d: J) -> String { titled(d["supervisor"].s, d["supervisor_gender"].s == "f") }
    private func words(_ d: J) -> String { "\(d["gender"].s == "f" ? "أتمّت" : "أتمّ") \(d["student"].s) \(d["name"].s) على \(sheikh(d)) في مقرأة الارتقاء.\nللتحقّق: https://maqraa.alerteqaa.org/app/verify#\(refOf(id))" }
    private func paper(_ d: J) -> some View { Parchment { top(d); Txt(d["name"].s, .headline, center: true); Txt(prayer(d), .large, center: true); if d["note"].yes { Note(d["note"].s) }; Sep(); PaperEnd(id: id, at: d["at"].i) } }
    private func prayer(_ d: J) -> String { "بين يدي \(sheikh(d))، نسأل الله أن يجعل القرآن \(d["gender"].s == "f" ? "ربيع قلبها ونور صدرها" : "ربيع قلبه ونور صدره")." }
    @ViewBuilder private func top(_ d: J) -> some View { let f = d["gender"].s == "f"; Txt("شهادة إتمام", .display, center: true); Txt("تشهد المقرأة بأنّ \(f ? "الطالبة" : "الطالب")", .large, center: true); Txt(d["student"].s, .headlineM, Green, center: true); Txt(f ? "أتمّت قراءة" : "أتمّ قراءة", .large, center: true) }
}
struct IjazahScreen: View {
    let id: String; init(id: String) { self.id = id }
    var body: some View { Page("/ijazah/\(id)") { Load("/ijazah/\(id)") { d in VStack(spacing: 14) { Parchment { top(d); sanad(d); Sep(); Txt(d["supervisor"].s, .title, center: true); PaperEnd(id: id, at: d["at"].i) }; Btn("أرسلها", icon: "send") { share(words(d)) } } } } }
    private func words(_ d: J) -> String { "أُجيز\(d["gender"].s == "f" ? "ت" : "") \(d["student"].s) ب\(d["riwayah"].s) في مقرأة الارتقاء.\nللتحقّق: https://maqraa.alerteqaa.org/app/verify#\(refOf(id))" }
    private func grant(_ d: J) -> String { let f = d["gender"].s == "f"; return "القرآنَ الكريم كاملًا ب\(d["riwayah"].s)، فأجزت\(f ? "ها" : "ه") بأن \(f ? "تقرأ وتُقرئ" : "يقرأ ويُقرئ") بها، ووصيّتي \(f ? "لها" : "له") تقوى الله وتعاهد القرآن." }
    @ViewBuilder private func top(_ d: J) -> some View {
        Txt("إجازةٌ في القرآن الكريم", .headlineM, center: true); Txt("الحمد لله ربّ العالمين، والصلاة والسلام على سيّدنا محمّدٍ وعلى آله وصحبه أجمعين. وبعد،", .large, center: true); Txt("فقد \(d["gender"].s == "f" ? "قرأت عليّ الطالبة" : "قرأ عليّ الطالب")", .large, center: true); Txt(d["student"].s, .headlineM, Green, center: true)
        Txt(grant(d), .large, center: true); if d["note"].yes { Note(d["note"].s) }
    }
    @ViewBuilder private func sanad(_ d: J) -> some View { let l = d["sanad"].s.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }; if !l.isEmpty { Txt("السند", .title); ForEach(Array(l.enumerated()), id: \.offset) { x in Txt("\(ar(x.offset + 1)). \(x.element)").frame(maxWidth: .infinity, alignment: .leading) } } }
}
