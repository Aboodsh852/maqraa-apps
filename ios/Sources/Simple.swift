import SwiftUI
import UserNotifications

/// «الوضع الميسّر»: larger words, and a first page with only what the day needs. For the young, and for those whose eyes tire.
@Observable final class Ease {
    static let shared = Ease()
    private var kept: Bool = UserDefaults.standard.bool(forKey: "ease")
    var on: Bool { get { kept } set { kept = newValue; UserDefaults.standard.set(newValue, forKey: "ease") } }
    /// Never smaller than what the phone's owner chose.
    var least: DynamicTypeSize { kept ? .xxLarge : .xSmall }
}

struct Doorway: Identifiable { let id, icon, title, sub: String; init(_ id: String, _ icon: String, _ title: String, _ sub: String) { self.id = id; self.icon = icon; self.title = title; self.sub = sub } }
struct Hall: Identifiable { let id: String; let doors: [Doorway] }
/// Everything the app can do, once, under names that say what it is for. Whatever may be a shortcut (`Handy.all`) is here with the same drawing, and what is here may be one.
@MainActor func hallsOf(_ me: Me, _ home: J?) -> [Hall] {
    let challenge: String = g("رتّب الآية، وأكملها، واعرف ما يليها", "رتّبي الآية، وأكمليها، واعرفي ما يليها")
    let reader = Doorway("/app/mushaf", "mushaf", "المصحف", g("اقرأ واستمع", "اقرئي واستمعي"))
    if me.student {
        var learn: [Doorway] = []
        if Ear.shared.able { learn.append(Doorway("/app/recite", "mic", "المُسمِّع", "يستمع إلى قراءتك ويتابعك كلمةً كلمة")) }
        learn.append(Doorway("/app/voice", "voice", g("سجّل واسمع نفسك", "سجّلي واسمعي نفسك"), g("قارن تلاوتك بصوت القارئ", "قارني تلاوتك بصوت القارئ")))
        learn.append(Doorway("/app/practice", "phones", "مدرّب الحفظ", "آيةً آية، بالتكرار والستر"))
        learn.append(Doorway("/app/review", "swap", "مراجعة اليوم", "ما حان وقته من محفوظك"))
        learn.append(Doorway("/app/words", "ear", "كلماتي", g("ما علّم عليه شيخك، حتى يثبت", "ما علّمت عليه معلّمتك، حتى يثبت")))
        learn.append(Doorway("/app/train", "bolt", "تدريب اليوم", "كلماتك وما حان وقت مراجعته"))
        learn.append(Doorway("/app/quiz", "star", g("اختبر نفسك", "اختبري نفسك"), "خمسة مواضع من محفوظك"))
        learn.append(Doorway("/app/challenge", "tiles", "تحدّي الحفظ", challenge))
        learn.append(Doorway("/app/khatma", "day", "ختمة التلاوة", "تقسم المصحف على أيّامك"))
        let far: [Doorway] = [Doorway("/app/path", "path", "مسيرتي", "أيّامك وصفحاتك وحضورك"), Doorway("/app/mirror", "eye", "مرآة التلاوة", "ما يتكرّر من الملاحظات، وهل يقلّ"), Doorway("/app/season", "spark", "حصاد الشهر", "ما جمعته في ثلاثين يومًا"), Doorway("/app/month", "table", "تقرير الشهر", g("صفحةٌ ترسلها لأهلك", "صفحةٌ ترسلينها لأهلك"))]
        let help: [Doorway] = [reader, Doorway("/app/find", "search", "ابحث في القرآن", "بكلمةٍ من آية، بلا إنترنت"), Doorway("/app/ready", "phone", "هل هاتفي جاهز؟", "الشبكة والمايك والسمّاعة")]
        let ask: [Doorway] = [Doorway("/app/notebook", "bookmark", "دفتري وأسئلتي", g("اسأل شيخك، واكتب فوائدك", "اسألي معلّمتك، واكتبي فوائدك"))]
        return [Hall(id: "احفظ وراجع", doors: learn), Hall(id: "تابع تقدّمك", doors: far), Hall(id: "المصحف واللقاء", doors: help), Hall(id: g("شيخك", "معلّمتك"), doors: ask)]
    }
    if me.sheikh {
        let meets: [Doorway] = [Doorway("/app/hours", "clock", "أوقاتي وإجازاتي", "متى تستقبل، ومتى تغيب"), Doorway("/app/log", "table", "سجلّ اللقاءات", "ما مضى منها وما قُرئ فيها")]
        var pupils: [Doorway] = [Doorway("/app/questions", "talk", "الأسئلة", "ما كتبوه لك، وجوابك عنه"), Doorway("/app/letters", "send", "رسائل جاهزة", "كلمةٌ مكتوبة لمن غاب أو أتقن"), Doorway("/app/announce", "horn", g("رسالةٌ لهم", "رسالةٌ لهنّ"), g("تصل هواتفهم دفعةً واحدة", "تصل هواتفهنّ دفعةً واحدة")), Doorway("/app/lessons", "bookmark", "الفوائد", g("ما تكتبه لهم ليرجعوا إليه", "ما تكتبينه لهنّ ليرجعن إليه"))]
        let pairs: [J] = home?["halaqat"].list ?? []
        if pairs.contains(where: { $0["kind"].s == "ijazah" }) { pupils.append(Doorway("/app/isnad", "star", "الختمات والإجازات", "ما أتمّوه عليك")) }
        let own: [Doorway] = [Doorway("/app/season", "spark", "حصاد الشهر", "ما نفع الله به على يديك"), reader, Doorway("/app/find", "search", "ابحث في القرآن", "بكلمةٍ من آية، بلا إنترنت"), Doorway("/app/ready", "phones", "هل هاتفي جاهز؟", "الشبكة والمايك والسمّاعة"), Doorway("/app/khatma", "day", "ختمة التلاوة", "تقسم المصحف على أيّامك"), Doorway("/app/challenge", "tiles", "تحدّي الحفظ", challenge)]
        return [Hall(id: "لقاءاتك", doors: meets), Hall(id: g("طلابك", "طالباتك"), doors: pupils), Hall(id: "لك", doors: own)]
    }
    let daily: [Doorway] = [Doorway("/app/deck", "bolt", "ما ينتظر قرارك", "بطاقةً بطاقة، والمقترح جاهز"), Doorway("/app/letters", "send", "رسائل جاهزة", "تذكير اليوم، ومن يغيب، ومن يُشكر"), Doorway("/app/announce", "horn", "الرسائل", "إلى الطلاب أو المشايخ أو الجميع")]
    let book: [Doorway] = [reader, Doorway("/app/find", "search", "ابحث في القرآن", "بكلمةٍ من آية، بلا إنترنت")]
    let place: [Doorway] = [Doorway("/app/people", "people", "الناس", "الطلاب والمشايخ وحساباتهم"), Doorway("/app/board", "table", "لوحة اليوم", "كلّ شيخٍ وساعاته أمامك"), Doorway("/app/report", "chart", "نبض المقرأة", "الحضور والمقاعد وتقارير الشهر"), Doorway("/app/automation", "swap", "العمل التلقائي", "ما ترسله المقرأة وحدها، ومتى")]
    return [Hall(id: "كلّ يوم", doors: daily), Hall(id: "المقرأة", doors: place), Hall(id: "المصحف", doors: book)]
}
struct MoreScreen: View {
    @State private var find = ""
    @State private var choosing = false
    private var s: Store { Store.shared }
    private var home: J? { s.kept(s.home) }
    private var halls: [Hall] { s.me.map { hallsOf($0, home) } ?? [] }
    private var prompt: String { s.me?.student == true ? g("أداةٌ أو آية، أو قلها بصوتك", "أداةٌ أو آية، أو قوليها بصوتك") : g("أداةٌ أو اسمٌ أو آية، أو قلها", "أداةٌ أو اسمٌ أو آية، أو قوليها") }
    var body: some View {
        // The microphone opens «اطلب»: what is said there is done, not only looked for.
        Page(s.home, sky: Low().sit(52, stays: true) { SeatFind($find, prompt) { s.asked = true } }) { if key.isEmpty { all } else { found } }
            .sheet(isPresented: $choosing) { if let me = s.me { HandySheet(me: me) } }
    }
    private var key: String { Quran.plain(find.trimmingCharacters(in: .whitespaces)) }
    private var who: [J] {
        if s.me?.student == true { return [] }
        var seen = Set<String>(), out: [J] = []
        for h in home?["halaqat"].list ?? [] where !h["student"].no && Quran.plain(h["student"]["name"].s).contains(key) { if out.count < 6 && seen.insert(h["student"]["id"].s).inserted { out.append(h) } }
        return out
    }
    private var tools: [Doorway] { halls.flatMap { $0.doors }.filter { Quran.plain($0.title + " " + $0.sub).contains(key) } }
    private func person(_ h: J) -> some View { Line(h["student"]["name"].s, timesText(h["times"].times), ava: h["student"]["name"].s, act: { s.go((s.me?.sheikh == true ? "/app/students/" : "/app/people/") + h["student"]["id"].s) }) { EmptyView() } }
    private var found: some View {
        VStack(spacing: 0) {
            ForEach(Array(who.enumerated()), id: \.offset) { person($0.element); Sep() }
            ForEach(tools) { door($0); Sep() }
            Line("ابحث عنها في القرآن", "«" + find.trimmingCharacters(in: .whitespaces) + "»", "search", true, act: { s.text = find.trimmingCharacters(in: .whitespaces); s.go("/app/find") }) { EmptyView() }
        }
    }
    /// In the simple look the first page has no shortcuts, but for whoever waits for his first sheikh.
    private var handy: Bool { !(Ease.shared.on && s.me?.student == true) || home?["halaqat"].list.isEmpty == true }
    @ViewBuilder private var all: some View {
        if handy { Line(g("غيّر اختصاراتك", "غيّري اختصاراتك"), "أربعٌ تبقى قريبةً منك", "grid", true, act: { choosing = true }) { EmptyView() } }
        ForEach(halls) { x in VStack(alignment: .leading, spacing: 4) { Heading(x.id); Ruled(x.doors) { door($0) } } }
        VStack(alignment: .leading, spacing: 4) {
            Heading("التطبيق")
            Line("إعدادات الإشعارات", "ما يصلك، ومتى", "bell", act: { s.go("/app/alerts") }) { EmptyView() }; Sep()
            Line("حسابي", "المظهر وكلمة المرور وأجهزتك", "me", act: { s.go("/app/me") }) { EmptyView() }
        }
    }
    /// Every row opens, so none says it with an arrow.
    private func door(_ x: Doorway) -> some View {
        let n: Int = x.id == "/app/questions" ? home?["asks"].i ?? 0 : 0
        return Line(x.title, x.sub, x.icon, act: { s.go(x.id) }) { if n > 0 { Words(ar(n), 17, .bold) } }
    }
}
/// What reaches the phone, when, and whether anything on the phone stands in its way.
struct AlertsScreen: View {
    @Environment(\.scenePhase) private var phase
    @State private var on = true
    @State private var banner = true
    @State private var lead = Remind.lead
    @State private var daily = Daily.minute("day")
    @State private var w = Work()
    private var me: Me? { Store.shared.me }
    private var student: Bool { me?.student == true }
    var body: some View {
        Page("/push", sky: sky) { if on { state; if me?.admin == false { times }; kindsCard } else { Blank("bell") } }
            .task(id: phase) { await look() }
    }
    /// What was allowed in the phone's settings shows as soon as he is back.
    private func look() async {
        on = await Notify.allowed(); let s = await UNUserNotificationCenter.current().notificationSettings()
        banner = s.alertSetting == .enabled && s.soundSetting == .enabled
    }
    private func settings() { if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) } }
    private var sky: Low {
        if on { return Low() }
        let x = Low(say: "الإشعارات مغلقة", line: g("تجدها داخل المقرأة فقط. فعّلها ليصلك تذكير لقائك", "تجدينها داخل المقرأة فقط. فعّليها ليصلك تذكير لقائك"))
        return x.button(g("فعّلها", "فعّليها"), "bell") { Task { on = await Notify.ask(); await look() } }
    }
    private var state: some View {
        Card {
            Head(banner ? "كلّ شيءٍ جاهز" : "تعمل، وبعضها صامت", Push.live ? "تصلك فور حدوثها" : "تذكير اللقاء من هاتفك نفسه، والجديد حين يسمح به هاتفك", "bell", true)
            if !banner { Line("الصوت والظهور", "أحدهما مغلقٌ في إعدادات هاتفك", "sound") { LinkBtn(g("افتحها", "افتحيها"), act: settings) } }
            InkLink(g("جرّبها الآن", "جرّبيها الآن"), "bell") { Notify.show("try", "الإشعارات تعمل", "هكذا يصلك تذكير لقائك.", "/app/notices", meet: true) }
        }
    }
    private var times: some View {
        Card {
            Head("ذكّرني قبل لقائي بـ", "", "clock")
            Seg([(10, "١٠ د"), (15, "١٥ د"), (30, "٣٠ د"), (60, "ساعة")], lead, pick: setLead)
            Switch("وذكّرني كلّ يوم", daySub, on: daily >= 0, set: { keep($0 ? 1200 : -1) })
            if daily >= 0 { TimeField(daily) { keep($0) } }
        }
    }
    private var daySub: String { daily >= 0 ? minutesClock(daily) : student ? "بوِردك ومراجعتك" : "بما ينتظرك" }
    private func setLead(_ n: Int) { lead = n; Remind.lead = n; if let d = Store.shared.data[Store.shared.home], let r = me?.role { Remind.plan(home: d, role: r) } }
    private func keep(_ m: Int) {
        daily = m
        Daily.set("day", m < 0 ? nil : m, student ? "وِردك اليوم" : "المقرأة اليوم", student ? "دقائق قليلة تحفظ ما حفظت." : "نظرةٌ سريعة تكفي.", "/app")
    }
    private var kinds: [Doorway] {
        var l: [Doorway] = [Doorway("halaqa", "", "اللقاءات ومواعيدها", "حين تُفتح، وما أُلغي أو نُقل")]
        if student { l.append(Doorway("wird", "", "الأوراد والمراجعة", "وِردك الجديد، وتقدير قراءتك")) }
        l.append(Doorway("talk", "", "الأسئلة والرسائل", "الجواب والفوائد ورسائل الإدارة"))
        if me?.admin == true { l.append(Doorway("admin", "", "أمور الإدارة", "الطلبات، وما تأخّر، وموجز الصباح")) }
        return l
    }
    private var kindsCard: some View {
        Card {
            Head("ما يصلك", "وما أغلقته تجده في صفحة الإشعارات", "inbox")
            Load("/push") { d in doors(d["mute"].list.map { $0.s }) }
            Txt("من العاشرة والنصف ليلًا إلى السادسة والنصف صباحًا لا يصلك إلا ما يخصّ لقاءً قريبًا.", .caption)
        }
    }
    private func doors(_ mute: [String]) -> some View {
        VStack(spacing: 0) { ForEach(kinds) { k in if k.id != kinds.first?.id { Sep() }; Switch(k.title, k.sub, on: !mute.contains(k.id), enabled: !w.busy, set: { flip(mute, k.id, $0) }) } }
    }
    private func flip(_ now: [String], _ k: String, _ v: Bool) {
        let next: [String] = v ? now.filter { $0 != k } : now + [k]
        w.run { try await Api.post("/push/mute", ["kinds": next]); await Store.shared.load("/push") }
    }
}
