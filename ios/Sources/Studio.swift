import Foundation

/// For the pictures GitHub takes: signs in to the try-out site by the door it shows everyone, then opens one screen.
/// Not in the released app, and useless on the real site, which has no such door.
enum Studio {
    @MainActor static func pose() async {
        #if DEBUG
        let e = ProcessInfo.processInfo.environment, s = Store.shared
        guard let code = e["MQ_DEMO"], let word = s.door?["word"].s, !word.isEmpty else { return }
        if s.me?.code != code {
            do {
                if s.me != nil { await s.signOut() }
                let a = try await Api.post("/auth/start", ["code": code]), k = try await Secret.derive(word, a["salt"].s, a["iterations"].i)
                s.become(try await Api.post("/auth/login", ["code": code, "key": k])["user"])
            } catch { s.tell(say(error), true); return }
        }
        if let h = e["MQ_GO"], h != "/app" { s.go(h) }
        #endif
    }
}
