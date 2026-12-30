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
    @Environment(\.scenePhase) private var phase
    /// The meeting he is being excused from, as it was when he touched it.
    @State private var from = 0
    @State private var t = ""; @State private var d: J?; @State private var bad = ""; @State private var turn = 0; @State private var month: J?; @State private var sorry: Item?; @State private var why = ""; @State private var asking: Asking?; @State private var w = Work()
    init(token: String) { self.token = token }
    var body: some View {
        Gate(d.map { "\($0["name"].s) مع القرآن" } ?? "صفحة وليّ الأمر", back: { if month != nil { month = nil } else { Store.shared.link = "" } }) {
            if !bad.isEmpty { Warn(bad, "lock") }
            if let m = month { MonthPaper(m) } else if let x = d { whole(x) } else if bad.isEmpty { Wait() }
        }
        .task(id: "\(turn)\(phase == .active)") { await watch() }.ask($asking)
        .sheet(item: $sorry) { h in SheetBox("اعتذارٌ عن " + whenText(from)) { Field("السبب (إن شئت)", $why); Btn("أرسل الاعتذار", icon: "send", on: !w.busy) { excuse(h.j) } } }
    }
    @ViewBuilder private func whole(_ x: J) -> some View { report; ForEach(x["places"].list.map { Item($0) }) { place($0.j) }; turns(x); if x["child"].yes { permits(x) } }
    private var f: Bool { d?["gender"].s == "f" }
    /// The page may be left open for days: it is asked for again every few minutes, and whenever he comes back to it.
    private func watch() async {
        await load()
        while !Task.isCancelled && phase == .active { try? await Task.sleep(for: .seconds(180)); if !Task.isCancelled { await load() } }
    }
    private func load() async {
        if isToken(token) { Keychain.set("follow", token); t = token } else { t = Keychain.get("follow") ?? "" }
        if t.isEmpty { bad = "افتح الرابط الذي وصلك من إدارة المقرأة."; return }
        do { d = try await Api.post("/follow", ["token": t]); bad = "" } catch { if d == nil || (error as? ApiError)?.status != 0 { bad = say(error) } } // what was seen stays when the network goes
    }
    private var report: some View { Card(pad: 14) { Line("تقرير الشهر", fem(f, "ما قرأه وثبّته، وحضوره", "ما قرأته وثبّتته، وحضورها"), "table", true, act: { w.run { month = try await Api.post("/follow/month", ["token": t]) } }) } }
    @ViewBuilder private func place(_ h: J) -> some View {
        let now: Int = Store.shared.tick, at: Int = nextAt(h, now), live: Bool = openNow(h, now) // never one that has gone by
        let away: Bool = h["excused"].list.contains { $0.i == at }
        let when: String = live ? fem(f, "لقاؤه جارٍ الآن", "لقاؤها جارٍ الآن") : at > 0 ? whenText(at, now) : fem(f, "لم يُحدَّد موعده", "لم يُحدَّد موعدها")
        Deep { Txt("\(kind(h["kind"].s).label)، مع \(h["supervisor"].s)"); Txt(when, .headline)
            if let s = h["portion"].span { Txt(fem(f, "وِرده: ", "وِردها: ") + spanText(s)) }
            if at > 0 && !live { if away { Txt(fem(f, "اعتذرتم عنه، ووصل الشيخ", "اعتذرتم عنها، ووصل المعلّمة"), .small) } else { Btn(fem(f, "لن يستطيع الحضور", "لن تستطيع الحضور"), .light, small: true) { why = ""; from = at; sorry = Item(h) } } } }
        if !h["goal"].no { Card { GoalView(h["goal"]) } }
    }
    private func turns(_ x: J) -> some View {
        Card { Head(fem(f, "آخر لقاءاته", "آخر لقاءاتها"), fem(f, "وما قاله شيخه", "وما قالته معلّمتها"), "voice"); if x["turns"].list.isEmpty { Nothing("voice", "لا لقاءات بعد") }
            Rows(x["turns"].list, key: "at") { u in VStack(alignment: .leading, spacing: 8) { Line(u["span"].span.map(spanText) ?? kind(u["kind"].s).meet, whenText(u["at"].i)) { Rate(u["rating"].i) }; if u["note"].yes { Note(u["note"].s) } } } }
    }
    private func permits(_ x: J) -> some View {
        Card { Head("إذنك", "تسحبه متى شئت، ويُعاد بعد تواصلك مع الإدارة", "shield"); permit(x["solo"].yes, fem(f, "يلتقي شيخه وحده", "تلتقي معلّمتها وحدها"), false); Sep(); permit(x["camera"].yes, fem(f, "يفتح كاميرته", "تفتح كاميرتها"), true); Txt("للإدارة أن تدخل أيّ لقاءٍ مستمعةً، ويُرى اسمها. ولا تُسجَّل اللقاءات.", .caption) }
    }
    private func permit(_ on: Bool, _ title: String, _ camera: Bool) -> some View {
        Line(title) { if on { LinkBtn("اسحبه") { askWithdraw(camera) } } else { Txt("لم تأذن") } }
    }
    private func askWithdraw(_ camera: Bool) { asking = Asking("سحب إذنك؟", camera ? fem(f, "لا تُفتح كاميرته في لقاءاته بعد الآن.", "لا تُفتح كاميرتها في لقاءاتها بعد الآن.") : fem(f, "لا يُفتح له لقاءٌ مع شيخه حتى تتواصل مع الإدارة.", "لا يُفتح لها لقاءٌ مع معلّمتها حتى تتواصل مع الإدارة."), "اسحبه") { withdraw(camera) } }
    private func withdraw(_ camera: Bool) { let cam: Bool? = camera ? true : nil; w.run("سُحب إذنك، وأُخبرت الإدارة.", then: { turn += 1 }) { try await Api.post("/follow/withdraw", ["token": t, "camera": cam]) } }
    private func excuse(_ h: J) { let at: Int = from; w.run(fem(f, "وصل اعتذارك الشيخ.", "وصل اعتذارك المعلّمة."), then: { sorry = nil; turn += 1 }) { try await Api.post("/follow/excuse", ["token": t, "halaqa": h["id"].s, "at": at, "reason": why]) } }
}

// ───── Pieces many screens share ─────
struct GoalView: View {
    let x: J; init(_ j: J) { x = j }
    private var p: Int { x["done"].i >= x["all"].i ? 100 : min(99, Int(x["share"].f * 100)) }
    private var line: String {
        if p == 100 { return "بلغتموه، الحمد لله" }
        var t = "\(ar(x["done"].i)) من \(ar(x["all"].i)) آية"; if x["by"].yes { t += "، والموعد \(dayMonth(x["by"].i))" }; if x["eta"].yes { t += ". بهذا القدر يتمّ في \(monthYear(x["eta"].i))" }; return t
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) { VStack(alignment: .leading, spacing: 0) { Words("الهدف", 14, .regular); Words(x.span.map(spanText) ?? "", 16.5, .semibold) }.frame(maxWidth: .infinity, alignment: .leading); Words(percent(p), 19, .bold, lines: 1).fixedSize() }
            Meter(Double(p) / 100); Words(line, 14, .regular)
        }
    }
}
/// A marked word, and under it what was marked. A box holds it only where there are boxes.
struct MarkBox: View {
    @Environment(\.boxed) private var boxed
    let m: J
    var size: CGFloat = 28
    private var word: some View { VStack(spacing: 2) { WordAt(m["s"].i, m["a"].i, m["w"].i, size); HStack(spacing: 4) { if m["done"].yes { Icon("check", 12, Green, weight: 3) }; Words(markLabel(m["kind"].s), 13, .regular, lines: 1) } } }
    var body: some View { if boxed { word.padding(.horizontal, 11).padding(.vertical, 5).background(m["done"].yes ? Wash : Tint, in: .rect(cornerRadius: 15)) } else { word } }
}
/// One reading: the passage, when and how long, how it was, and his words about it. What was counted in it comes when it is touched.
struct TurnCard: View {
    let t: J
    @State private var open = false
    init(_ t: J) { self.t = t }
    private var sub: String {
        var s: String = day(t["at"].i) + "، " + t["halaqa"].s
        if t["seconds"].yes { s += "، " + minutes(max(1, t["seconds"].i / 60)) }
        return s
    }
    private var more: Bool { Details.has(t["detail"]) }
    private var touch: (() -> Void)? {
        if !more { return nil }
        return { withAnimation(.easeOut(duration: 0.2)) { open.toggle() } }
    }
    private var row: some View { Line(t["span"].span.map(spanText) ?? t["halaqa"].s, sub, act: touch) { Rate(t["rating"].i) } }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            row.accessibilityHint(more ? "المس لترى تفصيله" : "")
            if open { Details(t["detail"]) }
            if t["note"].yes { Quote(t["note"].s) }
            if !t["marks"].list.isEmpty { Side { HStack(spacing: 22) { ForEach(t["marks"].list.map { Item($0) }) { MarkBox(m: $0.j, size: 25) } } } }
        }.padding(.bottom, open || t["note"].yes || !t["marks"].list.isEmpty ? 12 : 0)
    }
}
/// The readings one under the other.
struct TurnList: View {
    let l: [Item]
    init(_ l: [J]) { self.l = l.map { Item($0) } }
    var body: some View { Ruled(l) { TurnCard($0.j) } }
}
struct Details: View {
    let d: J; init(_ d: J) { self.d = d }
    private static let kinds: [(String, String)] = [("j", "جليّ"), ("k", "خفيّ"), ("t", "تردّد")]
    static func has(_ d: J) -> Bool { !names(d).isEmpty || kinds.contains { d[$0.0].yes } }
    private static func names(_ d: J) -> [String] { var out: [String] = []; for k in KINDS { for c in k.criteria where d["c"][c].yes && !out.contains(c) { out.append(c) } }; return out }
    private var counts: [String] { Details.kinds.compactMap { d[$0.0].yes ? "\($0.1) \(ar(d[$0.0].i))" : nil } }
    var body: some View {
        let l: [String] = Details.names(d)
        if !l.isEmpty || !counts.isEmpty { Wrap { ForEach(l, id: \.self) { n in Pill("\(n): \(LEVEL[d["c"][n].i] ?? "")", d["c"][n].i == 3 ? Wash : Tint) }; ForEach(counts, id: \.self) { Pill($0) } } }
    }
}
struct Skills: View {
    @ScaledMetric(relativeTo: .body) private var room: CGFloat = 96
    let l: [J]; init(_ l: [J]) { self.l = l }
    var body: some View { VStack(spacing: 0) { ForEach(l.map { Item($0, "name") }) { x in row(x.j) } } }
    /// All in one green: how much is said by the length of the line and by the word at its end.
    private func row(_ x: J) -> some View {
        let v: Double = x["avg"].f, word: String = LEVEL[Int(v.rounded())] ?? ""
        return HStack(spacing: 14) {
            Words(x["name"].s, 15, .medium).frame(width: min(144, room), alignment: .leading)
            Meter(v / 3)
            Words(word, 14, .semibold, lines: 1).fixedSize().frame(minWidth: 40, alignment: .trailing)
        }.frame(minHeight: 42).accessibilityElement(children: .ignore).accessibilityLabel(x["name"].s + "، " + word)
    }
}
struct DaySeat: Identifiable { let id: Int, on: Bool, name: String; var now = false }
/// Seats of days or meetings: a tick in what was, and a ring of ink around today.
struct DaySeats: View {
    let l: [DaySeat]
    var body: some View { HStack(spacing: 2) { ForEach(l) { x in cell(x) } } }
    private func cell(_ x: DaySeat) -> some View {
        VStack(spacing: 6) {
            ZStack { Circle().fill(x.on ? Green : Tint); if x.on { Icon("check", 17, OnDone, weight: 2.8) } }.frame(width: 34, height: 34).overlay { if x.now { Circle().strokeBorder(Purple, lineWidth: 2).padding(-4) } }
            Words(x.name, 13, x.now ? .semibold : .regular, lines: 1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity).accessibilityElement(children: .ignore).accessibilityLabel(x.name + (x.on ? "، نعم" : "، لا"))
    }
}
struct WeekDots: View { let l: [J]; init(_ l: [J]) { self.l = l }; var body: some View { DaySeats(l: l.map { x in DaySeat(id: x["day"].i, on: x["on"].yes, name: short(DAYS[(x["day"].i + 4) % 7]), now: x["day"].i == amman(Store.shared.tick)) }) } }
struct Came: View {
    let l: [J], title: String; init(_ l: [J], _ title: String = "الحضور") { self.l = l; self.title = title }
    private func when(_ at: Int) -> String { var c = Calendar(identifier: .gregorian); c.timeZone = Zone.zone; let d = Date(timeIntervalSince1970: Double(at) / 1000); return "\(ar(c.component(.day, from: d)))/\(ar(c.component(.month, from: d)))" }
    private var dots: [DaySeat] { l.suffix(8).map { DaySeat(id: $0["at"].i, on: $0["present"].yes, name: when($0["at"].i)) } }
    var body: some View { if !l.isEmpty { VStack(alignment: .leading, spacing: 14) { Heading(title, "\(ar(l.filter { $0["present"].yes }.count)) من آخر \(ar(l.count))"); DaySeats(l: dots) } } }
}
/// What is counted, side by side.
struct Sum: View {
    @Environment(\.boxed) private var boxed
    let l: [(String, String)], deep: Bool; init(_ l: [(String, String)], deep: Bool = false) { self.l = l; self.deep = deep }
    private var row: some View { HStack(alignment: .top) { ForEach(l, id: \.1) { x in VStack(spacing: 2) { Txt(x.0, .headline, lines: 1); Txt(x.1, .tiny, center: true) }.frame(maxWidth: .infinity) } } }
    var body: some View { if !boxed { Nums(l, most: deep ? 4 : 3) } else if deep { Deep { row } } else { Hero { row } } }
}

/// A day of meetings, each led by its hour, with the present moment drawn across them.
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
        VStack(spacing: 0) { ForEach(Array(l.enumerated()), id: \.element.id) { p in if p.offset == g { present }; Button { buzz(); pick(p.element) } label: { row(p.element, p.offset, p.offset == g) }.buttonStyle(Sunk(to: 0.98)) } }
    }
    private var present: some View {
        HStack(spacing: 10) { Words(String(clock(now).prefix { $0 != " " }), 13, .bold, Green, lines: 1).frame(width: 50); Circle().fill(Leafy).frame(width: 9, height: 9); Capsule().fill(Leafy.opacity(0.45)).frame(height: 2) }.accessibilityElement(children: .ignore).accessibilityLabel("الآن " + clock(now))
    }
    private func row(_ x: Meet, _ i: Int, _ now: Bool) -> some View {
        let n: String = name?(x) ?? x.who, tail: String = x.was != nil ? "، منقول" : x.extra ? "، لقاءٌ زائد" : ""
        let t: [Substring] = clock(x.at).split(separator: " ")
        return VStack(spacing: 0) {
            if i > 0 && !now { Sep() }
            HStack(spacing: 12) {
                Lead(String(t.first ?? ""), t.count > 1 ? String(t[1]) : "", large: false)
                Ava(n, f, 44)
                VStack(alignment: .leading, spacing: 0) { Words(n, 16.5, .semibold, lines: 2); Words(sub(x) + tail, 14, .regular) }.frame(maxWidth: .infinity, alignment: .leading)
                badge(x)
            }.padding(.vertical, 8).frame(minHeight: 66)
        }.contentShape(Rectangle())
    }
    private func said(_ t: String) -> some View { Words(t, 13.5, .semibold, lines: 1).fixedSize() }
    @ViewBuilder private func badge(_ x: Meet) -> some View {
        switch x.state {
        case "live": HStack(spacing: 6) { Circle().fill(Leafy).frame(width: 8, height: 8); said("الآن") }
        case "late": said("حان وقته")
        case "done": done(x.met ?? J(nil))
        case "next": soon(x.at)
        case "away": said(f ? "غابت" : "غاب")
        case "sorry": said(f ? "اعتذرت" : "اعتذر")
        case "missed": said("لم يُعقد")
        default: said("أُلغي")
        }
    }
    @ViewBuilder private func done(_ m: J) -> some View { if m["rating"].yes { Rate(m["rating"].i) } else if m["unrated"].yes { said("بلا تقدير") } else { Icon("check", 18, Green, weight: 2.8) } }
    @ViewBuilder private func soon(_ at: Int) -> some View { let u = until(at, Store.shared.tick); if !u.isEmpty && at - Store.shared.tick < 3 * HOUR { said(u) } }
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
// ───── Everyone's screens ─────
struct NoticesScreen: View {
    private struct Group_: Identifiable { let id: String; var list: [Item] }
    private let url = "/notices"
    @State private var older: [J] = []
    @State private var more: Bool?
    @State private var fresh: Set<String> = []
    /// The phone does not ring yet, and he was not asked before.
    @State private var silent = false
    @State private var w = Work()
    var body: some View {
        Page(url, sky: lowOf(url) { sky($0) }) { Load(url) { d in content(d).task(id: d["unread"].i) { await read(d) } } }
            .task { let on: Bool = await Notify.allowed(); silent = !on && !UserDefaults.standard.bool(forKey: "nobell") }
    }
    private func sky(_ d: J) -> Low {
        let n: Int = max(d["unread"].i, all(d).filter { fresh.contains($0["id"].s) }.count), none: Bool = d["notices"].list.isEmpty
        let say: String = n > 0 ? manyOf(n, "إشعارٌ جديد", "إشعاران جديدان", "إشعاراتٍ جديدة", "إشعارًا جديدًا") : none ? "لا إشعارات بعد" : "لا جديد"
        var x: Low = Low(say: say, line: none ? "تذكير لقاءاتك وما يجدّ فيها يصلك هنا" : "").end("list", "ما الذي يصلني؟") { Store.shared.go("/app/alerts") }
        if silent {
            x.line = "هاتفك لا يذكّرك"; x.link = "ليس الآن"; x.ease = hide
            return x.button(g("ذكّرني قبل لقائي", "ذكّريني قبل لقائي"), "bell", act: ring)
        }
        return x
    }
    private func ring() { Task { let ok: Bool = await Notify.ask(); hide(); if ok { Push.on(); Store.shared.tell("يصلك التذكير على هاتفك.") } } }
    private func hide() { silent = false; UserDefaults.standard.set(true, forKey: "nobell") }
    private func read(_ d: J) async { let n = d["notices"].list.filter { !$0["read"].yes }; if n.isEmpty { return }; fresh.formUnion(n.map { $0["id"].s }); Notify.clear(); if (try? await Api.post("/notices/read")) != nil { await Store.shared.load("/notices") } }
    private func all(_ d: J) -> [J] { var seen = Set<String>(); return (d["notices"].list + older).filter { seen.insert($0["id"].s).inserted } }
    private func days(_ l: [J]) -> [Group_] { var out: [Group_] = []; for n in l { let k = dayHead(n["at"].i); if out.last?.id == k { out[out.count - 1].list.append(Item(n)) } else { out.append(Group_(id: k, list: [Item(n)])) } }; return out }
    @ViewBuilder private func content(_ d: J) -> some View {
        let l: [J] = all(d)
        if l.isEmpty { Blank("bell") }
        VStack(alignment: .leading, spacing: 30) {
            ForEach(days(l)) { x in VStack(alignment: .leading, spacing: 4) { Heading(x.id); Ruled(x.list) { row($0.j) } } }
            if more ?? d["more"].yes { InkLink("ما قبلها", "down", on: !w.busy) { before(l.last?["at"].i ?? 0) } }
        }
    }
    private func before(_ at: Int) { w.run { let r = try await Api.get("/notices?before=\(at)"); older += r["notices"].list; more = r["more"].yes } }
    private func row(_ n: J) -> some View {
        let new: Bool = fresh.contains(n["id"].s) || !n["read"].yes, hour: String = String(clock(n["at"].i).prefix { $0 != " " })
        let told: String = [new ? "جديد" : "", n["title"].s, n["body"].s, clock(n["at"].i)].filter { !$0.isEmpty }.joined(separator: ". ")
        return Button { if n["href"].s != "/app/notices" { buzz(); Store.shared.go(n["href"].s) } } label: {
            HStack(spacing: 14) {
                Ico(n["icon"].s, new)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) { if new { Circle().fill(Leafy).frame(width: 8, height: 8).padding(.bottom, 2) }; Words(n["title"].s, 16.5, .semibold) }
                    if n["body"].yes { Words(n["body"].s, 14, .regular) }
                }.frame(maxWidth: .infinity, alignment: .leading)
                Words(hour, 13.5, .semibold, lines: 1).fixedSize()
            }.padding(.vertical, 8).frame(minHeight: 66).contentShape(Rectangle())
        }.buttonStyle(Sunk(to: 0.98)).accessibilityLabel(told)
    }
}
struct MeScreen: View {
    @Environment(\.openURL) private var openURL
    @State private var on = false
    @State private var many = false
    @State private var word = false
    @State private var log = false
    @State private var dates = Dates.on
    @State private var asking: Asking?
    @State private var w = Work()
    private var me: Me? { Store.shared.me }
    private var role: String { me?.student == true ? g("طالب", "طالبة") : me?.sheikh == true ? g("شيخ", "شيخة") : g("مدير", "مديرة") }
    var body: some View {
        Page("/me/devices", sky: Low().person(me?.name ?? "", me?.f ?? false, role + "، رقم الدخول " + ar(me?.code ?? ""))) {
            phone
            look
            account
            Words("الإصدار " + ar(Api.version), 13, .regular, center: true).frame(maxWidth: .infinity)
        }
        .task { on = await Notify.allowed() }.ask($asking).sheet(isPresented: $word) { WordSheet() }.sheet(isPresented: $log) { AuditSheet() }
    }
    /// What the maqraa does outside its own window: the phone's notices, its calendar and its home screen.
    private var phone: some View {
        VStack(spacing: 0) {
            Line("الإشعارات", on ? g("تصل هاتفك. اختر ما يصلك ومتى", "تصل هاتفك. اختاري ما يصلك ومتى") : g("مغلقة على هاتفك، افتحها", "مغلقة على هاتفك، افتحيها"), "bell", true, act: { Store.shared.go("/app/alerts") })
            if me?.admin == false {
                Sep(); HStack(spacing: 14) { Ico("calendar"); Switch("مواعيدك في تقويم هاتفك", "وما نُقل أو أُلغي يتغيّر فيه", on: dates, set: calendar) }
                Sep(); Line("ودجة الشاشة الرئيسية", "موعدك ووِردك بلا فتح التطبيق", "grid", act: { Store.shared.tell(g("اضغط مطوّلًا على الشاشة الرئيسية، ثم أضف أداةً، واختر المقرأة.", "اضغطي مطوّلًا على الشاشة الرئيسية، ثم أضيفي أداةً، واختاري المقرأة.")) })
            }
        }
    }
    /// By day, by night, or as the phone is; and larger words for whoever needs them.
    private var look: some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading("المظهر")
            Seg([(0, "فاتح"), (2, "ليليّ"), (1, "مثل هاتفك")], Shade.shared.mode) { Shade.shared.mode = $0 }
            Switch("الوضع الميسّر", me?.student == true ? "خطٌّ أكبر، وصفحةٌ أولى فيها لقاؤك ووِردك" : "خطٌّ أكبر في كلّ الصفحات", on: Ease.shared.on, set: { Ease.shared.on = $0 })
        }
    }
    private var account: some View {
        VStack(alignment: .leading, spacing: 4) {
            Heading("حسابك")
            Line("كلمة المرور", g("إذا غيّرتها خرجت الأجهزة الأخرى", "إذا غيّرتِها خرجت الأجهزة الأخرى"), "key", act: { word = true }); Sep()
            devices; Sep()
            if me?.admin == true { Line("سجلّ الإدارة", "كلُّ ما غيّرته الإدارة، ومن غيّره", "list", act: { log = true }); Sep() }
            Line("صفحة المقرأة", "التعريف بها والأسئلة", "spark", act: { if let u = URL(string: "https://maqraa.alerteqaa.org") { openURL(u) } }); Sep()
            Line(g("سجّل الخروج", "سجّلي الخروج"), "يُمحى ما حُفظ على هذا الجهاز", "exit", act: out)
        }
    }
    private var devices: some View {
        Load("/me/devices") { d in
            let l: [J] = d["devices"].list
            VStack(alignment: .leading, spacing: 4) {
                Line("أجهزتك", l.count > 1 ? g("دخلتَ من ", "دخلتِ من ") + count(l.count, "جهاز", "جهازين", "أجهزة", "جهازًا") : "هذا الجهاز وحده", "phone", act: { withAnimation(.easeOut(duration: 0.2)) { many.toggle() } }) { Icon("down", 17).rotationEffect(.degrees(many ? 180 : 0)) }
                if many {
                    Rows(l, key: "seenAt") { x in Line(x["device"].s, x["here"].yes ? "هذا الجهاز" : day(x["seenAt"].i)) { if x["here"].yes { Icon("check", 18, Green, weight: 2.6) } } }.padding(.leading, 58)
                    if l.count > 1 { InkLink("أخرج الأجهزة الأخرى", "exit", on: !w.busy, act: clear).padding(.leading, 58) }
                }
            }
        }
    }
    private func clear() { w.run("خرجت الأجهزة الأخرى.") { try await Api.post("/me/devices/clear"); await Store.shared.load("/me/devices") } }
    private func out() { asking = Asking("تسجيل الخروج؟", "يُمحى ما حُفظ من بياناتك على هذا الجهاز.", g("اخرج", "اخرجي")) { Task { await Store.shared.goodbye() } } }
    private func calendar(_ yes: Bool) {
        if !yes { Dates.on = false; dates = false; Dates.drop(); return }
        Task {
            guard await Dates.ask() else { Store.shared.tell("اسمح بالتقويم من إعدادات الهاتف.", true); return }
            Dates.on = true; dates = true; let s = Store.shared
            if let me = s.me, let d = s.data[s.home] { Outside.keep(d, me) }
            s.tell("مواعيدك في تقويم هاتفك، وتتحدّث وحدها.")
        }
    }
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
    let path: String
    @State private var m = ""
    init(path: String) { self.path = path }
    private var url: String { path + (m.isEmpty ? "" : "?m=\(m)") }
    /// The month is chosen by the two arrows; what it was, is said by the sky.
    private var sky: Low {
        // While the month he asked for is on its way, its name and the two arrows are already there.
        if Store.shared.kept(url) == nil, Store.shared.errors[url] == nil, let n = asked {
            let now: Int = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: Date()).months
            return Low(say: monthYear(monthAt(n)), line: "لحظة…")
                .turns(LowEnd(icon: "back", about: "الشهر السابق", on: true) { go(n - 1) }, LowEnd(icon: "next", about: "الشهر التالي", on: n < now) { go(n + 1) })
        }
        return lowOf(url) { d in
            let who: [String] = d["sheikhs"].list.map { $0.s }, mine: Bool = Store.shared.me?.student == true
            let line: String = [mine ? "" : d["name"].s, who.isEmpty ? "" : "مع " + who.joined(separator: "، ")].filter { !$0.isEmpty }.joined(separator: "، ")
            return Low(say: monthYear(d["from"].i + DAY), line: line)
                .end("send", g("أرسله", "أرسليه")) { share(monthText(d)) }
                .turns(LowEnd(icon: "back", about: "الشهر السابق", on: true) { step(d, -1) }, LowEnd(icon: "next", about: "الشهر التالي", on: d["to"].i < Store.shared.tick) { step(d, 1) })
        }
    }
    var body: some View { Page(url, sky: sky) { Load(url) { d in MonthPaper(d) }.id(url) } }
    private var asked: Int? { m.isEmpty ? nil : monthsOf(m) }
    private func step(_ d: J, _ by: Int) { if let n = monthsOf(d["month"].s) { go(n + by) } }
    private func go(_ n: Int) { m = String(format: "%04d-%02d", n / 12, n % 12 + 1) }
}
/// «2026-12» as a number of months, and back to a day in the middle of that month.
private func monthsOf(_ t: String) -> Int? { let p: [Int] = t.split(separator: "-").compactMap { Int($0) }; return p.count == 2 ? p[0] * 12 + p[1] - 1 : nil }
private func monthAt(_ n: Int) -> Int {
    var c = DateComponents(); c.year = n / 12; c.month = n % 12 + 1; c.day = 15
    return Int((Calendar(identifier: .gregorian).date(from: c) ?? Date()).timeIntervalSince1970 * 1000)
}
private extension DateComponents { var months: Int { (year ?? 2026) * 12 + (month ?? 1) - 1 } }
private func newAyat(_ n: Int) -> String { count(n, "آيةً واحدةً جديدة", "آيتين جديدتين", "آياتٍ جديدة", "آيةً جديدة") }
/// «راجع صفحتين»: pages as what is done to them.
func byPages(_ n: Int) -> String { count(n, "صفحةً واحدة", "صفحتين", "صفحات", "صفحةً") }
/// The month in words, for whoever it is sent to: one by one here, all of them from the pulse. What there was none of is not said.
func monthText(_ d: J) -> String {
    let f: Bool = d["gender"].s == "f", seen: Int = d["reviewed"].i, fixed: Int = d["marks"]["fixed"].i
    let met: String = count(d["meetings"].i, "لقاءٍ واحد", "لقاءين", "لقاءات", "لقاءً")
    var t: String = "تقرير " + d["name"].s + " في مقرأة الارتقاء، " + monthYear(d["from"].i + DAY)
    t += "\n" + fem(f, "حضر ", "حضرت ") + ar(d["came"].i) + " من " + met
    t += "، " + ar(d["minutes"].i) + " دقيقة مع " + fem(f, "شيخه.", "معلّمتها.")
    t += "\n" + fem(f, "قرأ ", "قرأت ") + newAyat(d["ayat"].i)
    if seen > 0 { t += fem(f, "، وراجع ", "، وراجعت ") + byPages(seen) }
    t += "."
    if fixed > 0 { t += "\n" + fem(f, "ثبّت ", "ثبّتت ") + ar(fixed) + fem(f, " من كلماته.", " من كلماتها.") }
    let s: [String] = d["surahs"].list.map { "سورة " + SURAHS[$0.i - 1] }
    if !s.isEmpty { t += "\n" + fem(f, "أتمّ: ", "أتمّت: ") + s.joined(separator: "، ") }
    return t
}
struct MonthPaper: View {
    @Environment(\.boxed) private var boxed
    let d: J; init(_ d: J) { self.d = d }
    private var parts: [String] { d["juz"].list.map { "الجزء \(ar($0.i))" } + d["surahs"].list.map { "سورة \(SURAHS[$0.i - 1])" } }
    var body: some View {
        VStack(alignment: .leading, spacing: boxed ? 14 : 30) {
            if boxed { top }
            sums; work
            if !d["skills"].list.isEmpty { Card { Head("المهارات", boxed ? "من تقييم الشيخ" : "", "star", true); Skills(d["skills"].list) } }
            notes; turns
        }
    }
    private var f: Bool { d["gender"].s == "f" }
    private var sums: some View { Sum([("\(ar(d["came"].i))/\(ar(d["meetings"].i))", fem(f, "حضر", "حضرت")), (ar(d["minutes"].i), "دقيقة"), (ar(d["ayat"].i), "آيةً جديدة"), (ar(d["days"].i), "يوم عمل")], deep: true) }
    private var top: some View { Hero { Txt(d["name"].s, .headlineM); Txt("مع القرآن في \(monthYear(d["from"].i + DAY))", .small); if !d["sheikhs"].list.isEmpty { Txt("مع " + d["sheikhs"].list.map { $0.s }.joined(separator: "، ")) } } }
    /// What there was none of is not said.
    @ViewBuilder private var work: some View {
        let seen: Int = d["reviewed"].i, fixed: Int = d["marks"]["fixed"].i, made: Int = d["marks"]["made"].i
        if seen + fixed + made > 0 || !parts.isEmpty {
            Card {
                if seen > 0 { Line(fem(f, "راجع ", "راجعت ") + byPages(seen), "", "swap"); if fixed + made > 0 { Sep() } }
                if fixed > 0 { Line(fem(f, "ثبّت ", "ثبّتت ") + ar(fixed) + fem(f, " من كلماته", " من كلماتها"), made > 0 ? marked(made, "و") + ar(made) : "", "ear", true) }
                else if made > 0 { Line(marked(made, "") + count(made, "كلمةٍ واحدة", "كلمتين", "كلمات", "كلمةً"), "", "ear") }
                if !parts.isEmpty { Txt(fem(f, "أتمّ هذا الشهر", "أتمّت هذا الشهر"), .small); Wrap { ForEach(parts, id: \.self) { Pill($0, Wash, boxed ? Green : Purple, icon: "star") } } }
            }
        }
    }
    private func marked(_ n: Int, _ and: String) -> String { and + fem(f, "عُلّم له على ", "عُلّم لها على ") }
    private var notes: some View { ForEach(d["notes"].list.map { Item($0, "at") }) { n in Card { Txt("\(n.j["sheikh"].s)، \(day(n.j["at"].i))", .small); Note(n.j["note"].s) } } }
    @ViewBuilder private var turns: some View { if !d["turns"].list.isEmpty { Card { Txt(fem(f, "ما قرأه", "ما قرأته"), .title); Rows(d["turns"].list, key: "at") { t in Line(t["span"].span.map(spanText) ?? "", day(t["at"].i)) { Rate(t["rating"].i) } } } } }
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
