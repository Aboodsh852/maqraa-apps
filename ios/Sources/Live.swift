import AVFoundation
import SwiftUI
import WebRTC

/// Everything the engine says arrives on its own threads; it is told on the main one.
private final class Watch: NSObject, RTCPeerConnectionDelegate {
    let state: @MainActor (RTCPeerConnection, RTCPeerConnectionState) -> Void
    init(_ s: @escaping @MainActor (RTCPeerConnection, RTCPeerConnectionState) -> Void) { state = s }
    func peerConnection(_ pc: RTCPeerConnection, didChange newState: RTCPeerConnectionState) { let f = state; Task { @MainActor in f(pc, newState) } }
    func peerConnection(_ pc: RTCPeerConnection, didChange stateChanged: RTCSignalingState) {}
    func peerConnection(_ pc: RTCPeerConnection, didAdd stream: RTCMediaStream) {}
    func peerConnection(_ pc: RTCPeerConnection, didRemove stream: RTCMediaStream) {}
    func peerConnectionShouldNegotiate(_ pc: RTCPeerConnection) {}
    func peerConnection(_ pc: RTCPeerConnection, didChange newState: RTCIceConnectionState) {}
    func peerConnection(_ pc: RTCPeerConnection, didChange newState: RTCIceGatheringState) {}
    func peerConnection(_ pc: RTCPeerConnection, didGenerate candidate: RTCIceCandidate) {}
    func peerConnection(_ pc: RTCPeerConnection, didRemove candidates: [RTCIceCandidate]) {}
    func peerConnection(_ pc: RTCPeerConnection, didOpen dataChannel: RTCDataChannel) {}
}
private struct RtcFault: Error {}
private let plain = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
private func setRemote(_ pc: RTCPeerConnection, _ d: RTCSessionDescription) async throws { try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, Error>) in pc.setRemoteDescription(d) { e in if let e { k.resume(throwing: e) } else { k.resume() } } } }
private func setLocal(_ pc: RTCPeerConnection, _ d: RTCSessionDescription) async throws { try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, Error>) in pc.setLocalDescription(d) { e in if let e { k.resume(throwing: e) } else { k.resume() } } } }
private func makeAnswer(_ pc: RTCPeerConnection) async throws -> RTCSessionDescription { try await withCheckedThrowingContinuation { (k: CheckedContinuation<RTCSessionDescription, Error>) in pc.answer(for: plain) { d, e in if let d { k.resume(returning: d) } else { k.resume(throwing: e ?? RtcFault()) } } } }
private func makeOffer(_ pc: RTCPeerConnection) async throws -> RTCSessionDescription { try await withCheckedThrowingContinuation { (k: CheckedContinuation<RTCSessionDescription, Error>) in pc.offer(for: plain) { d, e in if let d { k.resume(returning: d) } else { k.resume(throwing: e ?? RtcFault()) } } } }

/// One line of the engine's report, read as plain values.
private struct Stat {
    let type: String; let v: [String: NSObject]
    func n(_ k: String) -> Double { (v[k] as? NSNumber)?.doubleValue ?? 0 }
    func t(_ k: String) -> String { (v[k] as? String) ?? "" }
}
private func report(_ pc: RTCPeerConnection) async -> [Stat] { await withCheckedContinuation { (k: CheckedContinuation<[Stat], Never>) in pc.statistics { r in k.resume(returning: r.statistics.values.map { Stat(type: $0.type, v: $0.values) }) } } }

/// The engine, made once. The audio session is ours to open: at the door nothing plays and nothing records.
@MainActor private enum Rtc {
    static let factory: RTCPeerConnectionFactory = {
        RTCInitializeSSL()
        let s = RTCAudioSession.sharedInstance(); s.useManualAudio = true; s.isAudioEnabled = false
        let enc = RTCDefaultVideoEncoderFactory()
        if let vp8 = RTCDefaultVideoEncoderFactory.supportedCodecs().first(where: { $0.name == "VP8" }) { enc.preferredCodec = vp8 }
        return RTCPeerConnectionFactory(encoderFactory: enc, decoderFactory: RTCDefaultVideoDecoderFactory())
    }()
}

/**
 The room from the phone's side, speaking the very protocol the site speaks: a socket for what happens, one line to
 hear, speak and see, and a second line for the camera if its owner opens it. The way is opened at the door, before
 «ادخل» is pressed, and nothing is heard, seen or recorded there.
 */
@MainActor @Observable final class Live {
    var status = "door"
    var ready = false
    var problem = ""
    var room: J?
    var cards: J?
    var about: J?
    var me = ""
    var role: String
    var hasAudio = true
    var mic = "off"
    var muted = false
    var cam = "off"
    var mayShow = false
    var speaker = true
    var willing = false
    var pictures: [String: RTCVideoTrack] = [:]
    var mine: RTCVideoTrack?
    var hostLevel = 0.0
    var readerLevel = 0.0
    var myLevel = 0.0
    var poor = false
    var shaky: [String: Bool] = [:]
    @ObservationIgnored var onPlay: (Int, Int) -> Void = { _, _ in }
    @ObservationIgnored var onPoint: (Ref3) -> Void = { _ in }
    @ObservationIgnored var onCheer: (Int) -> Void = { _ in }
    @ObservationIgnored var onSign: (Int) -> Void = { _ in }
    @ObservationIgnored var onResult: (J) -> Void = { _ in }
    @ObservationIgnored var onQuiz: (Int, Int) -> Void = { _, _ in }
    var reading: Bool { let p = room?["reader"]["p"].s ?? ""; return !p.isEmpty && p == me }

    @ObservationIgnored private let id: String
    @ObservationIgnored private var ws: URLSessionWebSocketTask?
    @ObservationIgnored private var joining = false
    @ObservationIgnored private var greeted = false
    @ObservationIgnored private var wanted = false
    @ObservationIgnored private var stopped = false
    @ObservationIgnored private var tries = 0
    @ObservationIgnored private var retry: Task<Void, Never>?
    @ObservationIgnored private var pulse: Task<Void, Never>?
    @ObservationIgnored private var heardAt = 0
    @ObservationIgnored private var ice: [RTCIceServer] = []
    @ObservationIgnored private var line: RTCPeerConnection?
    @ObservationIgnored private var lineWatch: Watch?
    @ObservationIgnored private var chairs: [String: RTCRtpTransceiver] = [:]
    @ObservationIgnored private var mouth: RTCRtpTransceiver?
    @ObservationIgnored private var gen = 0
    @ObservationIgnored private var lineTries = 0
    @ObservationIgnored private var lineJob: Task<Void, Never>?
    @ObservationIgnored private var shaken: Task<Void, Never>?
    @ObservationIgnored private var chain: Task<Void, Never>?
    @ObservationIgnored private var source: RTCAudioSource?
    @ObservationIgnored private var hush: RTCAudioTrack?
    @ObservationIgnored private var voice: RTCAudioTrack?
    @ObservationIgnored private var eyeLine: RTCPeerConnection?
    @ObservationIgnored private var eyeWatch: Watch?
    @ObservationIgnored private var eye: RTCRtpTransceiver?
    @ObservationIgnored private var camNo = 0
    @ObservationIgnored private var eyeTries = 0
    @ObservationIgnored private var capture: RTCCameraVideoCapturer?
    @ObservationIgnored private var front = true
    @ObservationIgnored private var want = 1
    @ObservationIgnored private var save = false
    @ObservationIgnored private var looking = 1
    @ObservationIgnored private var seen = 0.0
    @ObservationIgnored private var owed = 0.0
    @ObservationIgnored private var toldAt = nowMs()
    @ObservationIgnored private var gaugeAt = 0
    @ObservationIgnored private var net: [Double] = [0, 0, 0, 0]
    @ObservationIgnored private var run = 0
    @ObservationIgnored private var flow: [String: (n: Double, at: Int, asked: Int)] = [:]
    @ObservationIgnored private var watchers: [NSObjectProtocol] = []
    @ObservationIgnored private var quietAt = 0

    init(_ id: String, _ expected: String) { self.id = id; role = expected }
    private var micAllowed: Bool { AVAudioApplication.shared.recordPermission == .granted }

    // ───── The door, going in, going out ─────
    func knock() {
        guard pulse == nil, !stopped else { return }
        pulse = Task { [weak self] in
            var i = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(300)); i += 1
                guard let self, !self.stopped else { return }
                await self.beat(i)
            }
        }
        join()
    }
    private func beat(_ i: Int) async {
        if status == "in" && i % 2 == 0 { await levels() }
        if i % 4 == 0 { await listening(); await gauge() }
        if i % 40 == 0 { say("ping"); if ws != nil && nowMs() - heardAt > 32_000 { gone(1006) } }
    }
    /// Pressed by its owner's own hand, after the microphone was asked about.
    func start() { wanted = true; status = "joining"; route(); breathe(); if greeted { send(["t": "in"]) } else { join() } }
    func online() { if status == "lost" { retry?.cancel(); join() } }
    private func join() {
        if stopped || joining || ws != nil { return }
        joining = true; retry?.cancel()
        Task {
            do { let t = try await Api.post("/live/\(id)/ticket")["ticket"].s; if !stopped { open(t) } }
            catch let e as ApiError {
                if e.status == 0 || e.status == 429 || e.status >= 500 { again() } else if wanted { problem = maqraaSay(e); end(e.code == "removed" ? "removed" : "refused") }
            } catch { again() }
            joining = false
        }
    }
    private func open(_ ticket: String) {
        heardAt = nowMs()
        var r = URLRequest(url: URL(string: "wss://\(Api.host)/api/live/\(id)/socket")!)
        r.setValue(Api.site, forHTTPHeaderField: "Origin"); r.setValue(Api.agent, forHTTPHeaderField: "User-Agent"); r.setValue("mq.v1, tk.\(ticket)", forHTTPHeaderField: "Sec-WebSocket-Protocol")
        if let c = Api.cookie { r.setValue(c, forHTTPHeaderField: "Cookie") }
        let w = Api.net.webSocketTask(with: r); w.maximumMessageSize = 1 << 20; ws = w; w.resume()
        Task { [weak self] in
            while true {
                do {
                    let m = try await w.receive()
                    guard let self, self.ws === w else { return }
                    self.heardAt = nowMs()
                    if case .string(let text) = m, text != "pong", let o = try? JSONSerialization.jsonObject(with: Data(text.utf8)) { self.hear(J(o)) }
                } catch {
                    guard let self, self.ws === w else { return }
                    let code = w.closeCode.rawValue; self.gone(code > 1000 ? code : 1006); return
                }
            }
        }
    }
    private func gone(_ code: Int) {
        let w = ws; ws = nil; greeted = false; w?.cancel(); dropLine(); dropEye()
        if stopped { return }
        if !wanted { if code != 4001 && code != 4003 { again() }; return }
        switch code { case 4004: end("ended"); case 4003: end("removed"); case 4001: end("elsewhere"); case 1008, 1009: end("refused"); default: again() }
    }
    private func again() {
        if stopped { return }
        if wanted { status = "lost" }
        tries += 1; retry?.cancel()
        let ms = min(8000, 500 * pow(1.6, Double(tries))) * Double.random(in: 0.7...1.3)
        retry = Task { try? await Task.sleep(for: .milliseconds(ms)); if !Task.isCancelled { join() } }
    }
    private func end(_ s: String) { bill(); status = s; leave(keep: true) }
    func leave(keep: Bool = false) {
        if stopped { return }
        bill(); stopped = true
        retry?.cancel(); lineJob?.cancel(); shaken?.cancel(); pulse?.cancel(); closeCam(); closeMic(); dropLine()
        let w = ws; ws = nil; w?.cancel(with: .normalClosure, reason: Data("left".utf8))
        if !keep { room = nil }
        hush = nil; source = nil; unroute()
    }
    private func say(_ text: String) { ws?.send(.string(text)) { _ in } }
    func send(_ m: [String: Any?]) { say(String(decoding: json(m), as: UTF8.self)) }

    // ───── What the room says ─────
    private func hear(_ m: J) {
        switch m["t"].s {
        case "hi": hello(m)
        case "wait": status = "waiting"
        case "in": inside(m)
        case "room": roomed(m)
        case "offer": let last = chain; chain = Task { await last?.value; do { try await take(m) } catch { relisten() } }
        case "cam": if m["n"].i == camNo, let pc = eyeLine { Task { do { try await setRemote(pc, RTCSessionDescription(type: .answer, sdp: m["sdp"].s)) } catch { if eyeLine === pc { reopenEye() } } } }
        case "want": wanting(m)
        case "camstop": if cam != "off" { closeCam(true); Store.shared.tell(sayCode("camstop"), true) }
        case "rx": relisten()
        case "bye": gone(m["code"].i)
        case "cards": cards = m["cards"]; about = m["about"].orNil
        case "play": onPlay(m["s"].i, m["a"].i)
        case "point": onPoint(Ref3(s: m["s"].i, a: m["a"].i, w: m["w"].i))
        case "cheer": onCheer(m["k"].i)
        case "sign": onSign(m["k"].i)
        case "result": onResult(m)
        case "quizdone": onQuiz(m["good"].i, m["total"].i)
        case "net": if m["p"].s != me { shaky[m["p"].s] = m["bad"].yes }
        case "no": refused(m["re"].s, m["code"].s)
        default: break
        }
    }
    private func hello(_ m: J) {
        greeted = true; role = m["role"].s; hasAudio = m["audio"].yes; gen = 0
        ice = m["ice"].list.map { s in
            let urls = s["urls"].list.map { $0.s }, u = urls.isEmpty ? [s["urls"].s] : urls
            return s["username"].no ? RTCIceServer(urlStrings: u) : RTCIceServer(urlStrings: u, username: s["username"].s, credential: s["credential"].s)
        }
        if wanted { send(["t": "in"]) }
    }
    private func inside(_ m: J) {
        me = m["me"].s; mayShow = m["cam"].yes; status = "in"; tries = 0; flow = [:]; poor = false; shaky = [:]; run = 0; toldAt = nowMs()
        if looking != 1 { send(["t": "look", "v": looking]) }
        if mine != nil { openEye() }
    }
    private func roomed(_ m: J) {
        let was = reading; room = m
        if was && !reading && role == "student" { closeMic() }
        if !m["camera"].yes && mine != nil { closeCam() }
        if reading && willing && mic == "off" { openMic() }
    }
    private func wanting(_ m: J) {
        want = m["v"].i; save = m["save"].yes; fit()
        if want == 2 { Task { try? await Task.sleep(for: .seconds(64)); if want == 2 { want = 1; fit() } } }
    }
    private func refused(_ re: String, _ code: String) {
        if re == "cam" { if code == "audio_down" { reopenEye(); return }; closeCam(true) }
        if re == "answer" || (code == "audio_down" && re == "resub") { relisten(); return }
        let t = sayCode(code); if !t.isEmpty { Store.shared.tell(t, true) }
    }

    // ───── The line: offers come from the server, each with the meaning of every seat ─────
    private func config() -> RTCConfiguration { let c = RTCConfiguration(); c.iceServers = ice; c.sdpSemantics = .unifiedPlan; c.bundlePolicy = .maxBundle; c.rtcpMuxPolicy = .require; c.audioJitterBufferFastAccelerate = true; return c }
    private func newLine() throws -> RTCPeerConnection {
        let w = Watch { [weak self] pc, s in
            guard let self, self.line === pc else { return }
            self.shaken?.cancel(); self.ready = s == .connected
            switch s {
            case .connected: self.flow = [:]; self.send(["t": "up"])
            case .failed: self.relisten()
            case .disconnected: self.shaken = Task { try? await Task.sleep(for: .seconds(5)); if !Task.isCancelled && self.line === pc { self.relisten() } }
            default: break
            }
        }
        guard let pc = Rtc.factory.peerConnection(with: config(), constraints: plain, delegate: w) else { throw RtcFault() }
        lineWatch = w; line = pc; return pc
    }
    /// The two listening seats breathe a faint silence so the server never forgets them; the voice goes in packets of 40 ms.
    private func thrift(_ sdp: String, _ map: J) -> String {
        func dtx(_ x: String) -> String { x.contains("useinbandfec=1") ? x.replacingOccurrences(of: "useinbandfec=1", with: "useinbandfec=1;usedtx=1") : x }
        let whole = sdp.replacingOccurrences(of: "\r\n", with: "\n"); var parts: [[String]] = [[]]
        for l in whole.components(separatedBy: "\n") where !l.isEmpty { if l.hasPrefix("m=") { parts.append([]) }; parts[parts.count - 1].append(l) }
        var out: [String] = []
        for p in parts {
            let mid = p.first { $0.hasPrefix("a=mid:") }.map { String($0.dropFirst(6)) } ?? "", what = map[mid].s
            if what == "mic" { let q = p.filter { !$0.hasPrefix("a=ptime:") }; out += (role == "host" ? q.map(dtx) : q) + ["a=ptime:40"] }
            else if what == "host" || what == "reader" { out += p.map(dtx) } else { out += p }
        }
        return out.joined(separator: "\r\n") + "\r\n"
    }
    private func turn(_ t: RTCRtpTransceiver, _ d: RTCRtpTransceiverDirection) { var e: NSError?; t.setDirection(d, error: &e) }
    private func take(_ m: J) async throws {
        guard m["g"].i == gen, !stopped else { return }
        let pc = try line ?? newLine(), map = m["map"]
        try await setRemote(pc, RTCSessionDescription(type: .offer, sdp: thrift(m["sdp"].s, map)))
        guard line === pc else { return }
        var now: [String: RTCVideoTrack] = [:], new: RTCRtpTransceiver?
        for t in pc.transceivers {
            let what = map[t.mid].s
            if what == "mic" { new = t } else if what == "host" || what == "reader" { chairs[what] = t; turn(t, .sendRecv) }
            else if what.hasPrefix("v:"), let v = t.receiver.track as? RTCVideoTrack { now[String(what.dropFirst(2))] = v }
        }
        let fresh = new != nil && new?.mid != mouth?.mid
        if fresh, let n = new { shutMouth(); turn(n, .sendRecv); n.sender.track = voice ?? quiet() }
        breathe()
        let a = try await makeAnswer(pc); try await setLocal(pc, a)
        guard line === pc else { return }
        send(["t": "answer", "sdp": pc.localDescription?.sdp ?? a.sdp, "k": m["k"].i])
        pictures = now
        if fresh, let n = new { mouth = n; if role != "host" && !reading { shutMouth(); return }; if let v = voice { n.sender.track = v }; sayLive(n) }
    }
    private func relisten() {
        dropLine(); if stopped { return }
        let wait = lineTries == 0 ? 0 : min(10_000, 1000 << min(lineTries, 5)); lineTries += 1; gen += 1; let g = gen
        lineJob = Task { try? await Task.sleep(for: .milliseconds(wait)); if !Task.isCancelled { send(["t": "resub", "g": g]) } }
    }
    private func dropLine() { lineJob?.cancel(); shaken?.cancel(); let l = line; line = nil; lineWatch = nil; mouth = nil; ready = false; chairs = [:]; pictures = [:]; seen = 0; net = [0, 0, 0, 0]; l?.close() }
    /// Recitation: the phone's own gain and noise removal are asked to rest (they eat the ghunna and the long madd).
    private func track(_ name: String, _ on: Bool) -> RTCAudioTrack {
        let want = ["googEchoCancellation": "true", "googAutoGainControl": "false", "googNoiseSuppression": "false", "googHighpassFilter": "false"]
        let s = source ?? Rtc.factory.audioSource(with: RTCMediaConstraints(mandatoryConstraints: want, optionalConstraints: nil)); source = s
        let t = Rtc.factory.audioTrack(with: s, trackId: name); t.isEnabled = on; return t
    }
    private func quiet() -> RTCAudioTrack? { if hush == nil && wanted && micAllowed { hush = track("hush", false) }; return hush }
    /// Only after «ادخل»: at the door the microphone is never touched.
    private func breathe() { guard wanted, let h = quiet() else { return }; for t in chairs.values where t.sender.track == nil { t.sender.track = h } }
    private func sayLive(_ m: RTCRtpTransceiver) {
        let p = m.sender.parameters; p.encodings.first?.maxBitrateBps = NSNumber(value: role == "host" ? 32_000 : 40_000); m.sender.parameters = p
        let mid = m.mid
        Task {
            for _ in 0..<120 {
                guard mouth?.mid == mid, let pc = line else { return }
                let n = await report(pc).filter { $0.type == "outbound-rtp" && $0.t("mid") == mid }.reduce(0) { $0 + $1.n("packetsSent") }
                if n > 0 { if mouth?.mid == mid { send(["t": "live"]) }; return }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }
    /// A voice is open and nothing of it arrives: ask for the seat again, and if that is not enough, for a new line.
    private func listening() async {
        guard status == "in", hasAudio, let pc = line, let open = room?["open"].list.map({ $0.s }) else { return }
        let all = await report(pc), now = nowMs(); guard line === pc else { return }
        let own = role == "host" ? "host" : reading ? "reader" : ""
        for slot in ["host", "reader"] {
            let mid = chairs[slot]?.mid ?? "", n = all.filter { $0.type == "inbound-rtp" && $0.t("mid") == mid }.reduce(0) { $0 + $1.n("packetsReceived") }
            let f = flow[slot] ?? (n, now, 0)
            if slot == own || !open.contains(slot) || n != f.n { if n > f.n { lineTries = 0 }; flow[slot] = (n, now, 0) }
            else if now - f.at > 10_000 { relisten(); return }
            else if now - f.at > 2500 && now - f.asked > 3500 { flow[slot] = (f.n, f.at, now); send(["t": "seat"]) }
            else { flow[slot] = f }
        }
    }
    /// What was lost on the way, both ways, and what was received: the maqraa's monthly ceiling is kept by honest counting.
    private func gauge() async {
        let now = nowMs(); guard status == "in", now - gaugeAt >= 3000, let pc = line else { return }
        gaugeAt = now; let all = await report(pc); guard line === pc else { return }
        let inn = all.filter { $0.type == "inbound-rtp" }, voices = inn.filter { $0.t("kind") == "audio" }
        var bytes = 0.0; for s in inn { bytes += s.n("bytesReceived") + s.n("headerBytesReceived") + s.n("packetsReceived") * 45 }
        owed += bytes >= seen ? bytes - seen : bytes; seen = bytes; if now - toldAt > 30_000 { bill() }
        var v = [0.0, 0.0, 0.0, 0.0]
        for s in voices { v[0] += s.n("packetsReceived"); v[1] += s.n("packetsLost"); v[2] += s.n("concealedSamples") - s.n("silentConcealedSamples"); v[3] += s.n("totalSamplesReceived") }
        let d = (0..<4).map { v[$0] - net[$0] }, first = net[0] == 0 && net[3] == 0; net = v
        if first || d[0] < 0 || d[3] < 0 { return }
        let up = all.filter { $0.type == "remote-inbound-rtp" && $0.t("kind") == "audio" }.contains { $0.n("fractionLost") > 0.1 || $0.n("roundTripTime") > 0.9 }
        let lost = d[0] + d[1] > 30 && d[1] / (d[0] + d[1]) > 0.1, patched = d[3] > 48_000 && d[2] / d[3] > 0.12, bad = up || lost || patched
        run = bad ? max(1, run + 1) : min(-1, run - 1)
        if poor ? run > -3 : run < 2 { return }
        if poor != bad { poor = bad; send(["t": "net", "bad": bad]) }
    }
    private func bill() { toldAt = nowMs(); let b = Int(owed); if b <= 0 || status != "in" { return }; owed = 0; send(["t": "use", "b": b]) }
    private func levels() async {
        guard let pc = line else { return }
        let all = await report(pc)
        func at(_ slot: String) -> Double { let mid = chairs[slot]?.mid ?? "-"; return min(1, (all.filter { $0.type == "inbound-rtp" && $0.t("mid") == mid }.map { $0.n("audioLevel") }.max() ?? 0) * 3.2) }
        hostLevel = at("host"); readerLevel = at("reader")
        let own = all.filter { $0.type == "media-source" && $0.t("kind") == "audio" }.map { $0.n("audioLevel") }.max() ?? 0
        myLevel = mic == "on" && !muted ? min(1, own * 3.2) : 0
    }

    // ───── Speaking ─────
    func openMic() {
        if mic == "on" { return }
        if !micAllowed { mic = "blocked"; return }
        if stopped || role == "visitor" || (role == "student" && !reading) { return }
        mic = "on"; muted = false; let v = track("voice", true); voice = v; breathe()
        if let m = mouth { m.sender.track = v; sayLive(m) }
    }
    private func shutMouth() { let m = mouth; mouth = nil; if let m { m.sender.track = nil; turn(m, .inactive) } }
    func closeMic() { shutMouth(); voice?.isEnabled = false; voice = nil; myLevel = 0; if mic != "blocked" { mic = "off" } }
    func toggleMute() { guard let v = voice else { return }; muted.toggle(); v.isEnabled = !muted }
    /// A long call silenced us and the server forgot the voice: a new seat.
    private func remic() { guard voice != nil, status == "in" else { return }; shutMouth(); send(["t": "mic"]) }

    // ───── The picture: opened by its owner's hand alone, and sent only as large as it is seen ─────
    private func shape(_ e: RTCRtpEncodingParameters) {
        let r: (Int, Int, Double)
        if want == 0 { r = (14_000, 1, 4) } else if want == 2 { r = save ? (260_000, 15, 1.5) : (450_000, 20, 1) }
        else if role == "host" { r = save ? (32_000, 7, 2.67) : (45_000, 10, 2.67) } else { r = save ? (48_000, 8, 2.67) : (78_000, 12, 2) }
        e.maxBitrateBps = NSNumber(value: r.0); e.maxFramerate = NSNumber(value: r.1); e.scaleResolutionDownBy = NSNumber(value: r.2)
    }
    private func fit() { guard let s = eye?.sender else { return }; let p = s.parameters; if let e = p.encodings.first { shape(e) }; s.parameters = p }
    func openCam() {
        guard status == "in", cam != "on" else { return }
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { cam = "blocked"; return }
        let src = Rtc.factory.videoSource(); capture = RTCCameraVideoCapturer(delegate: src); front = true
        guard film() else { capture = nil; return }
        mine = Rtc.factory.videoTrack(with: src, trackId: "cam"); cam = "on"; eyeTries = 0; openEye()
    }
    private func film() -> Bool {
        let all = RTCCameraVideoCapturer.captureDevices(); guard let c = capture, let d = all.first(where: { $0.position == (front ? .front : .back) }) ?? all.first else { return false }
        func width(_ f: AVCaptureDevice.Format) -> Int { Int(CMVideoFormatDescriptionGetDimensions(f.formatDescription).width) }
        guard let f = RTCCameraVideoCapturer.supportedFormats(for: d).min(by: { abs(width($0) - 640) < abs(width($1) - 640) }) else { return false }
        c.startCapture(with: d, format: f, fps: 24); return true
    }
    func flip() { guard cam == "on" else { return }; front.toggle(); _ = film() }
    var mirrored: Bool { front }
    private func openEye() {
        dropEye()
        let w = Watch { [weak self] pc, s in guard let self, self.eyeLine === pc else { return }; if s == .connected { self.saySeen(pc) } else if s == .failed { self.reopenEye() } }
        guard let pc = Rtc.factory.peerConnection(with: config(), constraints: plain, delegate: w) else { return }
        eyeWatch = w; eyeLine = pc
        let i = RTCRtpTransceiverInit(); i.direction = .sendOnly; let e = RTCRtpEncodingParameters(); e.isActive = true; shape(e); i.sendEncodings = [e]
        eye = pc.addTransceiver(of: .video, init: i); eye?.sender.track = mine
        Task {
            do { let o = try await makeOffer(pc); try await setLocal(pc, o); guard eyeLine === pc else { return }; camNo += 1; send(["t": "cam", "sdp": pc.localDescription?.sdp ?? o.sdp, "n": camNo]) }
            catch { if eyeLine === pc { reopenEye() } }
        }
    }
    private func saySeen(_ pc: RTCPeerConnection) {
        Task {
            for _ in 0..<100 {
                guard eyeLine === pc else { return }
                let n = await report(pc).filter { $0.type == "outbound-rtp" }.reduce(0) { $0 + $1.n("packetsSent") }
                if n > 0 { if eyeLine === pc { eyeTries = 0; send(["t": "camlive"]) }; return }
                try? await Task.sleep(for: .milliseconds(70))
            }
        }
    }
    private func reopenEye() {
        dropEye(); if mine == nil || stopped { return }
        if eyeTries >= 3 { closeCam(); Store.shared.tell(sayCode("cam_down"), true); return }
        let ms = 700 << eyeTries; eyeTries += 1
        Task { try? await Task.sleep(for: .milliseconds(ms)); if mine != nil && !stopped { openEye() } }
    }
    private func dropEye() { let e = eyeLine; eyeLine = nil; eyeWatch = nil; eye = nil; e?.close() }
    func closeCam(_ quietly: Bool = false) { let was = cam == "on"; mine = nil; if cam != "blocked" { cam = "off" }; dropEye(); capture?.stopCapture(); capture = nil; if was && !quietly { send(["t": "camoff"]) } }
    func look(_ v: Int) { if looking == v { return }; looking = v; if status == "in" { send(["t": "look", "v": v]) } }

    // ───── Where the sound goes: the headset if there is one, else the loudspeaker ─────
    private func route() {
        let c = RTCAudioSessionConfiguration.webRTC(); c.category = AVAudioSession.Category.playAndRecord.rawValue; c.mode = AVAudioSession.Mode.voiceChat.rawValue; c.categoryOptions = [.allowBluetooth, .defaultToSpeaker]
        RTCAudioSessionConfiguration.setWebRTC(c)
        let s = RTCAudioSession.sharedInstance(); s.lockForConfiguration(); try? s.setConfiguration(c, active: true); s.unlockForConfiguration(); s.isAudioEnabled = true; aim()
        let nc = NotificationCenter.default
        watchers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            let began = (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue
            Task { @MainActor in self?.interrupted(began) }
        })
        watchers.append(nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] n in
            let why = (n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt) ?? 0
            if why == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue || why == AVAudioSession.RouteChangeReason.newDeviceAvailable.rawValue { Task { @MainActor in self?.aim() } }
        })
        watchers.append(nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.online() } })
    }
    private func interrupted(_ began: Bool) {
        if stopped { return }
        if began { quietAt = nowMs(); return }
        let s = RTCAudioSession.sharedInstance(); s.lockForConfiguration(); try? s.setActive(true); s.unlockForConfiguration(); aim()
        if quietAt > 0 && nowMs() - quietAt > 15_000 { remic() }
        quietAt = 0
    }
    func flipSpeaker() { speaker.toggle(); aim() }
    private func aim() {
        if !wanted || stopped { return }
        let s = RTCAudioSession.sharedInstance(), own: Set<AVAudioSession.Port> = [.builtInSpeaker, .builtInReceiver]
        let ears = s.currentRoute.outputs.contains { !own.contains($0.portType) }
        s.lockForConfiguration(); try? s.overrideOutputAudioPort(speaker && !ears ? .speaker : .none); s.unlockForConfiguration()
    }
    private func unroute() {
        watchers.forEach { NotificationCenter.default.removeObserver($0) }; watchers = []
        if !wanted { return }
        let s = RTCAudioSession.sharedInstance(); s.isAudioEnabled = false; s.lockForConfiguration(); try? s.setActive(false); s.unlockForConfiguration()
    }
}
/// `say` inside Live is the socket's; this is the words' one.
private func maqraaSay(_ e: Error) -> String { say(e) }
