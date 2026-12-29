import ContactsUI
import SwiftUI

// ───── «نبض المقرأة»: one number, why it is so, and what to do about it ─────
private func pulseWord(_ s: Int) -> String {
    if s >= 90 { return "المقرأة بخيرٍ حال" }
    if s >= 75 { return "حالٌ حسنة، وفيها ما يُصلَح" }
    return s >= 55 ? "تحتاج التفاتة" : "تحتاج عملًا قريبًا"
}
struct PulseCard: View {
    let p: Pulse, act: (() -> Void)?
    init(_ p: Pulse, act: (() -> Void)? = nil) { self.p = p; self.act = act }
    private var room: String { "وتتّسع لنحو " + count(p.seats, "طالبٍ آخر", "طالبين آخرين", "طلابٍ آخرين", "طالبًا آخر") }
    var body: some View {
        Deep {
            top
            HStack(spacing: 9) { box(p.came, "الحضور"); box(p.held, "انعقاد اللقاءات"); box(p.filled, "شغل الأوقات") }
            if let act { Btn("كلّ الأرقام", .light, icon: "chart", small: true, act: act) }
        }
    }
    private var top: some View {
        HStack(spacing: 17) {
            Ring(Double(p.score) / 100, 108, 11, Tones.mint) { VStack(spacing: 0) { CountUp(p.score, .headlineM, .white); Txt("من ١٠٠", .tiny) } }
            VStack(alignment: .leading, spacing: 4) {
                Txt("نبض المقرأة", .small)
                Txt(pulseWord(p.score), .title)
                if p.seats > 0 { Txt(room, .caption) }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func box(_ n: Int, _ t: String) -> some View {
        VStack(spacing: 3) { CountUp(n, .title, .white, end: "٪"); Meter(Double(n) / 100); Txt(t, .tiny, lines: 1).minimumScaleFactor(0.7) }
            .padding(.horizontal, 9).padding(.vertical, 8).frame(maxWidth: .infinity)
            .background(Color.white.opacity(0.11), in: RoundedRectangle(cornerRadius: 19, style: .continuous))
    }
}
/// Where the free hours are: the greener, the more room.
struct FreeMap: View {
    let p: Pulse
    init(_ p: Pulse) { self.p = p }
    private var top: Int { max(60, p.free.values.max() ?? 60) }
    private let parts: [String] = ["صباحًا", "عصرًا", "مساءً"]
    var body: some View {
        Card {
            Head("أين الأوقات الخالية؟", "الأشدّ خضرةً أوسع، بالساعات في الأسبوع", "map", true)
            HStack(alignment: .top, spacing: 5) { names; ForEach(0..<7, id: \.self) { d in column(d) } }
        }
    }
    private var names: some View {
        VStack(alignment: .leading, spacing: 5) {
            Txt(" ", .tiny, lines: 1)
            ForEach(parts, id: \.self) { t in Txt(t, .tiny, lines: 1).minimumScaleFactor(0.7).frame(height: 42) }
        }.frame(width: 46, alignment: .leading)
    }
    private func column(_ d: Int) -> some View {
        VStack(spacing: 5) {
            Txt(String(short(DAYS[d]).prefix(4)), .tiny, lines: 1).minimumScaleFactor(0.6)
            ForEach(0..<3, id: \.self) { k in cell(p.free[[d, k]] ?? 0) }
        }.frame(maxWidth: .infinity)
    }
    private func cell(_ m: Int) -> some View {
        let v: Double = min(1, Double(m) / Double(top)), hours: Int = (m + 30) / 60
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return ZStack {
            shape.fill(m == 0 ? Tint : Wash)
            if m > 0 { shape.fill(Leafy).opacity(v * 0.92) }
            if m >= 30 { Txt(ar(hours), .tiny, v > 0.5 ? .white : Purple, lines: 1) }
        }.frame(maxWidth: .infinity).frame(height: 42)
    }
}
struct Insights: View {
    let l: [Insight]
    init(_ l: [Insight]) { self.l = Array(l.prefix(6)) }
    var body: some View {
        if !l.isEmpty {
            Card {
                Head("ما تقوله الأرقام", "المس أيّها لتعمل فيه", "eye", true)
                VStack(spacing: 0) { ForEach(Array(l.enumerated()), id: \.offset) { x in if x.offset > 0 { Sep() }; row(x.element) } }
            }
        }
    }
    private func row(_ x: Insight) -> some View { Line(x.t, x.sub, x.icon, act: { Store.shared.visit(x.href) }) }
}

// ───── Many students at once ─────
struct Newcomer: Hashable { let name: String; let phone: String }
private func westernDigits(_ s: String) -> String {
    var out = String.UnicodeScalarView()
    for u in s.unicodeScalars {
        var v: UInt32 = u.value
        if v >= 0x660 && v <= 0x669 { v = v - 0x660 + 0x30 } else if v >= 0x6F0 && v <= 0x6F9 { v = v - 0x6F0 + 0x30 } else if v == 0xA0 { v = 0x20 }
        if let x = Unicode.Scalar(v) { out.append(x) }
    }
    return String(out)
}
private func swept(_ s: String, _ pattern: String, _ by: String) -> String { s.replacingOccurrences(of: pattern, with: by, options: .regularExpression) }
/// «أحمد سالم 0791234567» in every line, whatever stands between them.
func peopleIn(_ t: String) -> [Newcomer] {
    var out: [Newcomer] = []
    for line in t.components(separatedBy: .newlines) {
        let s: String = swept(westernDigits(line), "[\u{200E}\u{200F}\u{202A}-\u{202E}\u{2066}-\u{2069}]", "")
        var phone = "", rest: String = s
        if let r = s.range(of: "\\+?[0-9][0-9 \\-()]{6,}", options: .regularExpression) {
            phone = String(s[r]).filter { ($0 >= "0" && $0 <= "9") || $0 == "+" }
            rest = s.replacingCharacters(in: r, with: " ")
        }
        rest = swept(rest, "[0-9.،,;:\\-_|\\t()+]+", " ")
        let name: String = swept(rest, "\\s+", " ").trimmingCharacters(in: .whitespaces)
        if name.count < 2 { continue }
        let x = Newcomer(name: name, phone: phone)
        if !out.contains(x) { out.append(x) }
    }
    return Array(out.prefix(60))
}
/// The phone's own list of people, opened to touch as many as he likes. The app is given those alone, so it asks no leave.
final class ContactsHand: NSObject, CNContactPickerDelegate {
    private var then: (([String]) -> Void)?
    @MainActor func open(_ done: @escaping ([String]) -> Void) {
        then = done
        let p = CNContactPickerViewController()
        p.delegate = self
        p.displayedPropertyKeys = [CNContactPhoneNumbersKey]
        p.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0")
        frontController()?.present(p, animated: true)
    }
    func contactPicker(_ picker: CNContactPickerViewController, didSelect contacts: [CNContact]) {
        var l: [String] = []
        for c in contacts { l.append(ContactsHand.line(c)) }
        then?(l)
    }
    /// His name and his first number, on one line.
    private static func line(_ c: CNContact) -> String {
        var name = "", phone = ""
        if c.areKeysAvailable([CNContactFormatter.descriptorForRequiredKeys(for: .fullName)]) { name = CNContactFormatter.string(from: c, style: .fullName) ?? "" }
        if c.isKeyAvailable(CNContactPhoneNumbersKey) { phone = c.phoneNumbers.first?.value.stringValue ?? "" }
        let digits: String = westernDigits(phone).filter { ($0 >= "0" && $0 <= "9") || $0 == "+" }
        return name + " " + digits
    }
}

/// Names and numbers pasted, or touched in the phone's contacts: everyone added at once, their invitations ready.
struct BulkSheet: View {
    let saved: () -> Void
    @State private var t: String
    @State private var who = 0
    @State private var made: [J] = []
    /// How many are done, while they are being added; -1 at rest.
    @State private var step = -1
    @State private var bad: [String] = []
    @State private var hand = ContactsHand()
    @State private var w = Work()
    @Environment(\.dismiss) private var dismiss
    init(first: String, saved: @escaping () -> Void) { self.saved = saved; _t = State(initialValue: first) }
    var body: some View {
        if made.isEmpty { form } else { Courier(title: "دعواتهم جاهزة", letters: made.map { inviteLetter($0) }, close: { dismiss() }) }
    }
    private var form: some View {
        SheetBox("أضِف طلابًا معًا", "سطرٌ لكلّ واحد: الاسم ثم رقمه") {
            let l: [Newcomer] = peopleIn(t)
            Field("الصقهم هنا، أو أملِهم", $t, max: 6000, lines: 5)
            Txt("مثل: أحمد سالم 0791234567", .caption)
            Btn("من جهات الاتصال", .soft, icon: "people", small: true, act: pick)
            Seg([(0, "رجال"), (1, "نساء")], who) { who = $0 }
            if !l.isEmpty { preview(l) }
            ForEach(bad, id: \.self) { b in Warn(b) }
            foot(l)
        }
    }
    private func preview(_ l: [Newcomer]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Txt("قرأتُ " + count(l.count, "اسمًا واحدًا", "اسمين", "أسماء", "اسمًا"), .small)
            ForEach(l.prefix(8), id: \.self) { x in HStack { Txt(x.name, .small, lines: 1).frame(maxWidth: .infinity, alignment: .leading); Txt(x.phone.isEmpty ? "بلا رقم" : x.phone, .caption) } }
            if l.count > 8 { Txt("و" + ar(l.count - 8) + " غيرهم", .caption) }
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(Tint, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
    private func label(_ all: Int) -> String {
        if step < 0 { return "أضفهم وجهّز دعواتهم" }
        return ar(step) + " من " + ar(all) + "…"
    }
    @ViewBuilder private func foot(_ l: [Newcomer]) -> some View {
        if step >= 0 { Meter(Double(step) / Double(max(1, l.count))) }
        Btn(label(l.count), .go, icon: "check", on: !l.isEmpty && !w.busy) { add(l) }
        Txt("للصغار نحتاج إذن وليّ الأمر، فأضفهم واحدًا واحدًا.", .caption)
    }
    private func pick() {
        hand.open { l in
            let all: [String] = [t.trimmingCharacters(in: .whitespacesAndNewlines)] + l
            t = all.filter { !$0.isEmpty }.joined(separator: "\n")
        }
    }
    private func add(_ l: [Newcomer]) {
        let gender: String = who == 0 ? "m" : "f"
        bad = []; step = 0
        w.run {
            defer { step = -1 }
            var out: [J] = []
            for p in l {
                let body: [String: Any?] = ["role": "student", "name": p.name, "gender": gender, "phone": p.phone, "goal": "hifz", "prefs": Prefs().body, "child": false]
                do { out.append(try await Api.post("/admin/people", body)) } catch let e as ApiError { if e.status == 401 { throw e }; bad.append(p.name + ": " + say(e)) }
                step += 1
            }
            if out.isEmpty { return }
            if !bad.isEmpty { Store.shared.tell(bad.prefix(3).joined(separator: "\n"), true) }
            made = out
            saved()
        }
    }
}

/// The month's page for every family: written by itself, sent one after another.
struct ReportsSheet: View {
    @State private var kids = true
    @State private var step = -1
    @State private var mail: [Letter] = []
    @State private var w = Work()
    @Environment(\.dismiss) private var dismiss
    private let url = "/admin/people?role=student"
    var body: some View {
        if mail.isEmpty { form } else { Courier(title: "تقارير الشهر", letters: mail, close: { dismiss() }) }
    }
    private var form: some View {
        SheetBox("تقارير الشهر للأهل", "ما قرأه كلٌّ وحضوره وكلمة شيخه، في رسالةٍ واحدة") {
            Seg([(true, "أولياء الصغار"), (false, "الطلاب كلّهم")], kids) { kids = $0 }
            Load(url) { d in list(whom(d)) }
        }
    }
    private func whom(_ d: J) -> [J] { d["people"].list.filter { $0["status"].s == "active" && (!kids || $0["child"].yes) } }
    private func label(_ all: Int) -> String {
        if step < 0 { return "اكتبها كلّها" }
        return "نكتب " + ar(step) + " من " + ar(all) + "…"
    }
    @ViewBuilder private func list(_ l: [J]) -> some View {
        if l.isEmpty { Warn("لا أحد في هذه القائمة.") } else {
            Txt(studentsText(l.count) + "، وتُكتب الرسائل ممّا في السجلّ.", .small)
            if step >= 0 { Meter(Double(step) / Double(l.count)) }
            Btn(label(l.count), .go, icon: "edit", on: !w.busy) { write(l) }
        }
    }
    private func write(_ l: [J]) {
        step = 0
        w.run {
            defer { step = -1 }
            var out: [Letter] = []
            for p in l.prefix(80) {
                if let x = await letter(p) { out.append(x) }
                step += 1
            }
            if out.isEmpty { Store.shared.tell("لا لقاءات هذا الشهر بعد.", true) } else { mail = out }
        }
    }
    /// To the guardian of a child, or to the student himself; nothing for whom no meeting came this month.
    private func letter(_ p: J) async -> Letter? {
        let path: String = "/admin/people/" + p["id"].s
        guard let m = try? await Api.get(path + "/month"), m["meetings"].i > 0 else { return nil }
        guard let d = try? await Api.get(path) else { return nil }
        let x: J = d["person"], kin: Bool = x["child"].yes && x["guardian_phone"].yes
        return Letter(name: p["name"].s, f: p["gender"].s == "f", phone: kin ? x["guardian_phone"].s : x["phone"].s, text: "السلام عليكم\n" + monthText(m))
    }
}
