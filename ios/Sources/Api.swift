import CommonCrypto
import SwiftUI

struct ApiError: Error { let status: Int; let code: String; var retry = 0 }
enum Keychain {
    static func get(_ k: String) -> String? { var out: AnyObject?; let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "maqraa", kSecAttrAccount: k, kSecReturnData: true]; guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }; return String(data: d, encoding: .utf8) }
    static func set(_ k: String, _ v: String?) { let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "maqraa", kSecAttrAccount: k]; SecItemDelete(q as CFDictionary); guard let v else { return }; var n = q; n[kSecValueData] = Data(v.utf8); n[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly; SecItemAdd(n as CFDictionary, nil) }
}
private func clean(_ v: Any?) -> Any? {
    guard let v else { return nil }
    let m = Mirror(reflecting: v); if m.displayStyle == .optional { return m.children.first.flatMap { clean($0.value) } }
    if let x = v as? Span { return ["from": clean(x.from)!, "to": clean(x.to)!] }; if let x = v as? Ref { return ["s": x.s, "a": x.a] }; if let x = v as? Time { return ["d": x.d, "m": x.m] }
    if let d = v as? [String: Any?] { return d.compactMapValues { clean($0) } }; if let a = v as? [Any] { return a.compactMap { clean($0) } }; return v
}
func json(_ b: [String: Any?]) -> Data { (try? JSONSerialization.data(withJSONObject: clean(b) ?? [:])) ?? Data("{}".utf8) }

/// The site's own API. The session is the same cookie the browser holds, kept here in the phone's Keychain.
enum Api {
    static let host = Bundle.main.object(forInfoDictionaryKey: "MQSite") as? String ?? "maqraa.alerteqaa.org"
    static let site = "https://" + host
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    static let agent = "MaqraaApp/\(version) (\(UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"))"
    static let net: URLSession = { let c = URLSessionConfiguration.default; c.httpShouldSetCookies = false; c.httpCookieAcceptPolicy = .never; c.timeoutIntervalForRequest = 25; c.urlCache = nil; return URLSession(configuration: c) }()
    static var cookie: String? { Keychain.get("cookie") }
    static func request(_ path: String) -> URLRequest { var r = URLRequest(url: URL(string: site + path)!); r.setValue(agent, forHTTPHeaderField: "User-Agent"); return r }
    static func get(_ path: String) async throws -> J { try await call("GET", path, nil) }
    @discardableResult static func post(_ path: String, _ body: [String: Any?] = [:]) async throws -> J { try await call("POST", path, body) }
    private static func call(_ method: String, _ path: String, _ body: [String: Any?]?) async throws -> J {
        var r = request("/api" + path); r.httpMethod = method; if let c = cookie { r.setValue(c, forHTTPHeaderField: "Cookie") }
        if let body { r.httpBody = json(body); r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.setValue(site, forHTTPHeaderField: "Origin") }
        let data: Data, res: URLResponse
        do { (data, res) = try await net.data(for: r) } catch is CancellationError { throw CancellationError() } catch let e as URLError where e.code == .cancelled { throw CancellationError() } catch { throw ApiError(status: 0, code: "offline") }
        guard let h = res as? HTTPURLResponse else { throw ApiError(status: 0, code: "offline") }
        if let set = h.value(forHTTPHeaderField: "Set-Cookie"), let at = set.range(of: "__Host-mq=") { let token = String(set[at.lowerBound...].prefix { $0 != ";" }); Keychain.set("cookie", token.count < 20 ? nil : token) }
        let d = J(try? JSONSerialization.jsonObject(with: data)); if h.statusCode >= 400 { throw ApiError(status: h.statusCode, code: d["error"].s.isEmpty ? "server" : d["error"].s, retry: d["retry"].i) }; return d
    }
    static func file(_ path: String) async throws -> Data { do { let (d, r) = try await net.data(for: request(path)); guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw ApiError(status: 500, code: "server") }; return d } catch let e as ApiError { throw e } catch { throw ApiError(status: 0, code: "offline") } }
}

// ───── The password never leaves the phone: a key is derived from it here ─────
enum Secret {
    static let rounds = 600_000
    private static func b64(_ d: Data) -> String { d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
    private static func unb64(_ s: String) -> Data { var t = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/"); while t.count % 4 != 0 { t += "=" }; return Data(base64Encoded: t) ?? Data() }
    static func derive(_ password: String, _ salt: String, _ n: Int) async throws -> String {
        guard n >= rounds else { throw ApiError(status: 500, code: "server") } // a forged server may ask for few rounds
        return await Task.detached(priority: .userInitiated) { let p = Array(password.precomposedStringWithCompatibilityMapping.utf8), s = [UInt8](unb64(salt)); var out = [UInt8](repeating: 0, count: 32)
            _ = p.withUnsafeBytes { b in CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), b.bindMemory(to: CChar.self).baseAddress, p.count, s, s.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(n), &out, 32) }; return b64(Data(out)) }.value
    }
    static func fresh(_ p: String) async throws -> (String, String) { var b = [UInt8](repeating: 0, count: 16); _ = SecRandomCopyBytes(kSecRandomDefault, 16, &b); let s = b64(Data(b)); return (s, try await derive(p, s, rounds)) }
    static func weakness(_ p: String, _ code: String) -> String { if p.count < 8 { return "ثمانية أحرفٍ أو أرقامٍ على الأقل." }; let easy: Set<String> = ["12345678", "123456789", "1234567890", "87654321", "11111111", "00000000", "password", "qwertyui", "12341234", "aaaaaaaa"]; return easy.contains(p.lowercased()) || Set(p).count < 4 || (!code.isEmpty && p.contains(code)) ? "سهلةٌ على التخمين. اختر غيرها." : "" }
}
private let SAY: [String: String] = ["offline": "لا اتصال بالشبكة. تحقّق منها ثم أعد المحاولة.", "wrong_login": "رقم الدخول أو كلمة المرور غير صحيحة.", "wrong_password": "كلمة المرور الحالية غير صحيحة.", "invite_gone": "هذا الرابط استُعمل أو انتهت مدّته. اطلب رابطًا جديدًا من إدارة المقرأة.", "sign_in": "انتهت جلستك. سجّل دخولك من جديد.", "not_found": "لم نجد ما تبحث عنه.", "wrong_audience": "هذا الشيخ لا يناسب فئته.", "wrong_supervisor": "الطالب والشيخ ليسا من جنسٍ واحد.", "already_decided": "بُتَّ في هذا الطلب من قبل.", "not_yourself": "لا توقف حسابك بنفسك.", "not_open": "لم يُفتح اللقاء بعد.", "removed": "أُخرجت من هذا اللقاء.", "child_alone": "الصغير لا يلتقي شيخه وحده إلا بإذن وليّ أمره. راجع الإدارة.", "busy": "هذا الوقت شُغل. اختر غيره.", "student_busy": "للطالب لقاءٌ آخر في هذا الوقت.", "needs_guardian": "لم يأذن وليّ أمره باللقاء الفرديّ بعد.", "on_leave": "هذا الوقت في إجازتك.", "too_late": "بقي على موعده أقلّ من ساعتين، فلا يُنقل. اعتذر عنه.", "nothing_owed": "لا لقاء لك تعوّضه الآن.", "no_selfbook": "الحجز عند شيخك باليد. راسله.", "many_tasks": "ستّ مهامّ تكفي. أنهِ واحدةً أوّلًا.", "have_kind": "لك شيخٌ في هذا الاختصاص.", "closed_twice": "في هذه المدّة إجازةٌ سُجّلت من قبل.", "not_whole": "لم يُسمع كلّه بعد، فلا تُكتب به شهادة.", "held_twice": "في سجلّكما لقاءٌ في هذا الوقت.", "trip_twice": "سجّلت غيابًا في هذه المدّة من قبل.", "too_many": "المقاطع كثيرة. اجمعها في مقاطع أطول.", "audio_down": "تعذّر الصوت الآن. نعيد المحاولة.", "audio_off": "خادم الصوت غير مفعّل بعد.", "not_here": "خرج الطالب من اللقاء.", "no_camera": "الكاميرا غير مسموحة في هذا اللقاء.", "cameras_full": "الكاميرات المفتوحة كثيرة. أعد بعد قليل.", "camstop": "أغلق الشيخ كاميرتك.", "cam_saving": "الصورة متوقّفة حتى أوّل الشهر، لنبقى ضمن ميزانية المقرأة. والصوت كما هو.", "cam_down": "تعذّرت الصورة الآن. أعد فتح الكاميرا."]
private let FIELD = ["name": "اكتب الاسم بالحروف.", "phone": "رقم الهاتف غير صحيح.", "code": "رقم الدخول ستّة أرقام.", "guardian": "نحتاج اسم وليّ الأمر وموافقته.", "span": "مدى الآيات غير صحيح.", "hours": "في أوقاتك تداخل. راجعها.", "to": "هذا الوقت لا يصلح. اختر غيره.", "at": "تغيّر هذا الموعد. حدّث الصفحة."]
func sayCode(_ c: String) -> String { SAY[c] ?? "" }
func say(_ e: Error) -> String { guard let e = e as? ApiError else { return "حدث خطأ. أعد المحاولة." }; if e.code == "slow_down" { return e.retry > 89 ? "محاولاتٌ كثيرة. أعد بعد \(ar((e.retry + 59) / 60)) دقائق." : "محاولاتٌ كثيرة. أعد بعد دقيقة." }; if e.code.hasPrefix("bad_input:") { return FIELD[String(e.code.dropFirst(10))] ?? "في البيانات خطأ. راجعها." }; return SAY[e.code] ?? "حدث خطأ. أعد المحاولة." }

struct Me { let name, role, gender, code: String; let child: Bool; var f: Bool { gender == "f" }; var student: Bool { role == "student" }; var sheikh: Bool { role == "supervisor" }; var admin: Bool { role == "admin" } }
/// Who I am, and what the screens share.
@MainActor @Observable final class Store {
    static let shared = Store()
    var me: Me?
    var ready = false
    var door: J?
    var offline = false
    var tick = nowMs()
    var toast = ""
    var warn = false
    var data: [String: J] = [:]
    var errors: [String: ApiError] = [:]
    var tab = ""
    var paths: [String: [String]] = [:]
    var live: String?
    var link = ""
    var page = 0
    var straight = ""
    @ObservationIgnored private var toastId = 0
    @ObservationIgnored private var came: [String: Int] = [:]
    private static let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "kept")
    private func worth(_ u: String) -> Bool { u.range(of: "^/(student|supervisor|admin)/(home|progress|notebook|lessons|turns|mushaf|days|words|hours|plans|log)$|^/notices$", options: .regularExpression) != nil }
    private func file(_ u: String) -> URL { Self.dir.appending(path: u.replacingOccurrences(of: "/", with: "_")) }
    var home: String { "/\(me?.role ?? "student")/home" }
    func become(_ u: J) { me = Me(name: u["name"].s, role: u["role"].s, gender: u["gender"].s, code: u["code"].s, child: u["child"].yes); Zone.amman = me!.role != "student"; if tab.isEmpty { tab = "/app" }; if let d = try? JSONSerialization.data(withJSONObject: u.v ?? [:]) { Keychain.set("me", String(data: d, encoding: .utf8)) } }
    func boot() async {
        if Api.cookie != nil, let m = Keychain.get("me"), let o = try? JSONSerialization.jsonObject(with: Data(m.utf8)) { become(J(o)); ready = true } // the last screens show at once
        do { let r = try await Api.get("/me"); offline = false; door = r["door"].orNil; if r["user"].no { if me != nil { forget() } } else { become(r["user"]) } } catch { offline = true }
        ready = true
    }
    func forget() { me = nil; data = [:]; came = [:]; errors = [:]; paths = [:]; tab = ""; live = nil; Keychain.set("me", nil); Keychain.set("cookie", nil); try? FileManager.default.removeItem(at: Self.dir); Notify.clear() }
    func signOut() async { Recite.shared.stop(); await Push.off(); _ = try? await Api.post("/auth/logout"); forget() }
    func tell(_ t: String, _ w: Bool = false) { toast = t; warn = w; toastId += 1; let id = toastId; UINotificationFeedbackGenerator().notificationOccurred(w ? .warning : .success); Task { try? await Task.sleep(for: .seconds(w ? 5 : 3.4)); if id == toastId { toast = "" } } }
    func fail(_ e: Error) { if e is CancellationError { return }; if let a = e as? ApiError, a.status == 401, a.code == "sign_in" { forget() }; tell(say(e), true) }
    func kept(_ u: String) -> J? { if let d = data[u] { return d }; guard worth(u), let d = try? Data(contentsOf: file(u)), let o = try? JSONSerialization.jsonObject(with: d) else { return nil }; return J(o) }
    func load(_ u: String) async {
        do { let d = try await Api.get(u); came[u] = nowMs(); data[u] = d; errors[u] = nil; offline = false; if worth(u), let raw = try? JSONSerialization.data(withJSONObject: d.v ?? [:]) { try? FileManager.default.createDirectory(at: Self.dir, withIntermediateDirectories: true); try? raw.write(to: file(u), options: .completeFileProtectionUntilFirstUserAuthentication) } }
        catch let e as ApiError { errors[u] = e; if e.status == 401 { forget() }; if e.status == 0 { offline = true } } catch {}
    }
    /// When this address last answered, so that an old answer is never taken for a new one; 0 when it never did.
    func answered(_ u: String) -> Int {
        if let t = came[u] { return t }
        guard worth(u), let a = try? FileManager.default.attributesOfItem(atPath: file(u).path), let d = a[.modificationDate] as? Date else { return 0 }
        return Int(d.timeIntervalSince1970 * 1000)
    }
    func refresh(_ u: String...) { Task { for x in u { await load(x) } } }
    /// The same addresses as the site, so a notice opens the very screen it speaks of.
    func go(_ raw: String) { let h = String(raw.prefix { $0 != "?" }); if h.hasPrefix("/app/live/") { live = String(h.dropFirst(10)); return }; if TABS[me?.role ?? ""]?.contains(where: { $0.href == h }) == true { tab = h; paths[h] = [] } else if paths[tab]?.last != h { paths[tab, default: []].append(h) } } // two quick touches open it once
    func open(_ u: URL) { let p = u.path(), f = u.fragment() ?? ""; if ["/app/activate", "/app/follow", "/app/verify", "/app/join"].contains(p) { link = "\(p)#\(f)" } else if p.hasPrefix("/app"), me != nil { link = ""; go(p) } }
}
@MainActor func g(_ m: String, _ f: String) -> String { Store.shared.me?.gender == "f" ? f : m }
struct Tab: Identifiable { let href, icon, label: String; var id: String { href } }
let TABS: [String: [Tab]] = ["student": [Tab(href: "/app", icon: "day", label: "اليوم"), Tab(href: "/app/times", icon: "calendar", label: "مواعيدي"), Tab(href: "/app/mushaf", icon: "mushaf", label: "المصحف"), Tab(href: "/app/turns", icon: "voice", label: "تلاواتي")],
    "supervisor": [Tab(href: "/app", icon: "day", label: "يومي"), Tab(href: "/app/calendar", icon: "calendar", label: "التقويم"), Tab(href: "/app/students", icon: "people", label: "طلابي"), Tab(href: "/app/plan", icon: "spark", label: "الأوراد")],
    "admin": [Tab(href: "/app", icon: "grid", label: "نظرة"), Tab(href: "/app/requests", icon: "inbox", label: "الطلبات"), Tab(href: "/app/calendar", icon: "calendar", label: "المواعيد"), Tab(href: "/app/people", icon: "people", label: "الناس")]]
/// One change at a time: the button rests until the answer comes.
@MainActor @Observable final class Work { var busy = false
    func run(_ done: String = "", then: @escaping () -> Void = {}, _ job: @escaping () async throws -> Void) { if busy { return }; busy = true; Task { do { try await job(); if !done.isEmpty { Store.shared.tell(done) }; then() } catch { Store.shared.fail(error) }; busy = false } } }
