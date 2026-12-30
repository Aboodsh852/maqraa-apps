import Foundation

/// For the pictures GitHub takes: signs in to the try-out site by the door it shows everyone, then opens one screen.
/// Not in the released app, and useless on the real site, which has no such door.
enum Studio {
    /// The app was opened to be pictured: no welcome pages before the door, and the buttons that listen are shown though a simulator hears nothing.
    static let demo: Bool = {
        #if DEBUG
        return ProcessInfo.processInfo.environment["MQ_DEMO"] != nil
        #else
        return false
        #endif
    }()
    /// What a picture asks of a screen: the hour of the sky, how far down the page, which question. Nothing outside the pictures.
    static func look(_ k: String) -> String {
        #if DEBUG
        return asked[k] ?? ""
        #else
        return ""
        #endif
    }
    #if DEBUG
    private static let asked: [String: String] = ProcessInfo.processInfo.environment.filter { $0.key.hasPrefix("MQ_") }
    #endif
    #if DEBUG
    /// «/app/students/first»: the file of the first of those he has, whose name the pictures do not know.
    @MainActor private static func named(_ h: String) async -> String {
        guard h.hasSuffix("/first") else { return h }
        let s = Store.shared
        if s.kept(s.home) == nil { await s.load(s.home) }
        let l: [J] = s.kept(s.home)?["halaqat"].list ?? []
        let id: String = l.first(where: { !$0["student"].no })?["student"]["id"].s ?? ""
        return String(h.dropLast(5)) + id
    }
    #endif
    @MainActor static func pose() async {
        #if DEBUG
        let e = ProcessInfo.processInfo.environment, s = Store.shared
        if let m = e["MQ_SHADE"], let n = Int(m) { Shade.shared.mode = n }
        guard let code = e["MQ_DEMO"], let word = s.door?["word"].s, !word.isEmpty else { return }
        if s.me?.code != code {
            do {
                if s.me != nil { await s.signOut() }
                let a = try await Api.post("/auth/start", ["code": code]), k = try await Secret.derive(word, a["salt"].s, a["iterations"].i)
                s.become(try await Api.post("/auth/login", ["code": code, "key": k])["user"])
            } catch { s.tell(say(error), true); return }
        }
        if e["MQ_GO"] == "/app/find" { s.text = "ألم يروا إلى الطير" }
        if let x = e["MQ_STEP"] { s.step = x } // the session, opened at one of its steps
        if let h = e["MQ_GO"], h != "/app" { s.go(await named(h)) }
        if let q = e["MQ_ASK"] { try? await Task.sleep(for: .seconds(1)); s.text = "?" + q; s.asked = true } // the sentence itself, as if it had been said
        #endif
    }
}
