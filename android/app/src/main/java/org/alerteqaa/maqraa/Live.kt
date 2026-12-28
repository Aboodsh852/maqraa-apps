package org.alerteqaa.maqraa

import android.Manifest
import android.app.Notification
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONObject
import org.webrtc.*
import org.webrtc.audio.JavaAudioDeviceModule
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

/** Keeps the voice alive when the phone is locked or another app is opened, and says so plainly in the status bar. */
class MeetingService : Service() {
    companion object { const val CHANNEL = "live"
        fun start(c: Context, id: String, name: String) = runCatching { ContextCompat.startForegroundService(c, Intent(c, MeetingService::class.java).putExtra("id", id).putExtra("name", name)) }
        fun stop(c: Context) { c.stopService(Intent(c, MeetingService::class.java)) } }
    override fun onBind(i: Intent?): IBinder? = null
    override fun onStartCommand(i: Intent?, f: Int, s: Int): Int {
        val n: Notification = NotificationCompat.Builder(this, CHANNEL).setSmallIcon(R.drawable.ic_note).setColor(0xFF4A3E97.toInt()).setContentTitle("أنت في لقاءٍ الآن").setContentText(i?.getStringExtra("name") ?: "").setOngoing(true).setUsesChronometer(true).setContentIntent(Notify.tap(this, "/app/live/${i?.getStringExtra("id")}")).build()
        val mic = ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
        try { ServiceCompat.startForeground(this, 41, n, if (Build.VERSION.SDK_INT >= 30 && mic) ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE else if (Build.VERSION.SDK_INT >= 29) ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK else 0) } catch (e: Exception) { stopSelf() }
        return START_NOT_STICKY
    }
}

private suspend fun sdp(run: (SdpObserver) -> Unit): SessionDescription? = suspendCancellableCoroutine { k ->
    run(object : SdpObserver { override fun onCreateSuccess(d: SessionDescription?) { if (k.isActive) k.resume(d) }; override fun onSetSuccess() { if (k.isActive) k.resume(null) }; override fun onCreateFailure(e: String?) { if (k.isActive) k.resumeWithException(IllegalStateException(e)) }; override fun onSetFailure(e: String?) { if (k.isActive) k.resumeWithException(IllegalStateException(e)) } })
}
private open class Watch(val state: (PeerConnection.PeerConnectionState) -> Unit) : PeerConnection.Observer {
    override fun onConnectionChange(s: PeerConnection.PeerConnectionState) = state(s)
    override fun onSignalingChange(s: PeerConnection.SignalingState?) {}; override fun onIceConnectionChange(s: PeerConnection.IceConnectionState?) {}; override fun onIceConnectionReceivingChange(b: Boolean) {}; override fun onIceGatheringChange(s: PeerConnection.IceGatheringState?) {}; override fun onIceCandidate(c: IceCandidate?) {}; override fun onIceCandidatesRemoved(c: Array<out IceCandidate>?) {}; override fun onAddStream(s: MediaStream?) {}; override fun onRemoveStream(s: MediaStream?) {}; override fun onDataChannel(d: DataChannel?) {}; override fun onRenegotiationNeeded() {}; override fun onAddTrack(r: RtpReceiver?, s: Array<out MediaStream>?) {}
}

/** The engine, made once: sound for recitation, so the phone's noise removal and gain are off (they eat the ghunna and the long madd). */
object Rtc {
    private var made: PeerConnectionFactory? = null; val egl: EglBase by lazy { EglBase.create() }
    fun get(c: Context): PeerConnectionFactory = made ?: run {
        PeerConnectionFactory.initialize(PeerConnectionFactory.InitializationOptions.builder(c.applicationContext).createInitializationOptions())
        val adm = JavaAudioDeviceModule.builder(c.applicationContext).setUseHardwareAcousticEchoCanceler(JavaAudioDeviceModule.isBuiltInAcousticEchoCancelerSupported()).setUseHardwareNoiseSuppressor(false).createAudioDeviceModule()
        PeerConnectionFactory.builder().setAudioDeviceModule(adm).setVideoEncoderFactory(DefaultVideoEncoderFactory(egl.eglBaseContext, true, false)).setVideoDecoderFactory(DefaultVideoDecoderFactory(egl.eglBaseContext)).createPeerConnectionFactory().also { made = it }
    }
}

/**
 * The room from the phone's side, speaking the very protocol the site speaks: a socket for what happens, one line to
 * hear, speak and see, and a second line for the camera if its owner opens it. The way is opened at the door, before
 * «ادخل» is pressed, and nothing is heard, seen or recorded there.
 */
class Live(private val c: Context, private val id: String, expected: String) {
    var status by mutableStateOf("door"); var ready by mutableStateOf(false); var problem by mutableStateOf(""); var room by mutableStateOf<J?>(null)
    var cards by mutableStateOf<J?>(null); var about by mutableStateOf<J?>(null); var me by mutableStateOf(""); var role by mutableStateOf(expected); var hasAudio by mutableStateOf(true)
    var mic by mutableStateOf("off"); var muted by mutableStateOf(false); var cam by mutableStateOf("off"); var mayShow by mutableStateOf(false); var speaker by mutableStateOf(true)
    val pictures = mutableStateMapOf<String, VideoTrack>(); var mine by mutableStateOf<VideoTrack?>(null)
    var hostLevel by mutableFloatStateOf(0f); var readerLevel by mutableFloatStateOf(0f); var myLevel by mutableFloatStateOf(0f); var weak by mutableStateOf(false); val shaky = mutableStateMapOf<String, Boolean>()
    var willing by mutableStateOf(false)
    var onPlay: (Int, Int) -> Unit = { _, _ -> }; var onPoint: (Triple<Int, Int, Int>) -> Unit = {}; var onCheer: (Int) -> Unit = {}; var onSign: (Int) -> Unit = {}; var onResult: (J) -> Unit = {}; var onQuiz: (Int, Int) -> Unit = { _, _ -> }
    val reading get() = room?.get("reader")?.get("p")?.s?.let { it.isNotEmpty() && it == me } == true

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate); private val rtc by lazy { Rtc.get(c) }; private val chain = Mutex()
    private val sockets = Api.http.newBuilder().readTimeout(0, TimeUnit.MILLISECONDS).build(); private var ws: WebSocket? = null
    private var joining = false; private var greeted = false; private var wanted = false; private var stopped = false; private var tries = 0; private var retry: Job? = null; private var pulse: Job? = null; private var heardAt = 0L
    private var ice = listOf<PeerConnection.IceServer>(); private var line: PeerConnection? = null; private val chairs = HashMap<String, RtpTransceiver>(); private var mouth: RtpTransceiver? = null; private var gen = 0; private var lineTries = 0; private var lineJob: Job? = null
    private var source: AudioSource? = null; private var hush: AudioTrack? = null; private var voice: AudioTrack? = null
    private var eyeLine: PeerConnection? = null; private var eye: RtpTransceiver? = null; private var camNo = 0; private var eyeTries = 0; private var capture: CameraVideoCapturer? = null; private var helper: SurfaceTextureHelper? = null; private var want = 1; private var save = false; private var looking = 1
    private var seen = 0.0; private var owed = 0.0; private var toldAt = System.currentTimeMillis(); private var gaugeAt = 0L; private var net = DoubleArray(4); private var run = 0; private val flow = HashMap<String, LongArray>()
    private val audio = c.getSystemService(AudioManager::class.java); private var focus: android.media.AudioFocusRequest? = null; private var oldMode = AudioManager.MODE_NORMAL
    private fun has(p: String) = ContextCompat.checkSelfPermission(c, p) == PackageManager.PERMISSION_GRANTED

    // ───── The door, going in, going out ─────
    fun knock() { if (pulse != null) return; pulse = scope.launch { var i = 0; while (true) { delay(300); i++; if (status == "in") levels(); if (i % 4 == 0) { listening(); gauge() }; if (i % 40 == 0) { ws?.send("ping"); if (System.currentTimeMillis() - heardAt > 32_000 && ws != null) gone(1006) } } }; join() }
    fun start(name: String) { wanted = true; status = "joining"; route(); breathe(); MeetingService.start(c, id, name); if (greeted) send("t" to "in") else join() }
    fun online() { if (status == "lost") { retry?.cancel(); join() } }
    private fun join() { if (stopped || joining || ws != null) return; joining = true; retry?.cancel()
        scope.launch { try { val t = Api.post("/live/$id/ticket")["ticket"].s; if (!stopped) open(t) } catch (e: ApiError) { if (e.status == 0 || e.status == 429 || e.status >= 500) again() else if (wanted) { problem = say(e); end(if (e.code == "removed") "removed" else "refused") } }; joining = false } }
    private fun open(ticket: String) {
        heardAt = System.currentTimeMillis()
        ws = sockets.newWebSocket(Request.Builder().url("${Api.site.replaceFirst("https", "wss")}/api/live/$id/socket").header("origin", Api.site).header("cookie", Api.cookie ?: "").header("user-agent", Api.agent).header("sec-websocket-protocol", "mq.v1, tk.$ticket").build(), object : WebSocketListener() {
            override fun onMessage(w: WebSocket, text: String) { scope.launch { if (ws === w) { heardAt = System.currentTimeMillis(); if (text != "pong") runCatching { hear(J(JSONObject(text))) } } } }
            override fun onClosing(w: WebSocket, code: Int, reason: String) { w.close(1000, null); scope.launch { if (ws === w) gone(code) } }
            override fun onFailure(w: WebSocket, t: Throwable, r: Response?) { scope.launch { if (ws === w) gone(1006) } }
        })
    }
    private fun gone(code: Int) { val w = ws; ws = null; greeted = false; w?.cancel(); dropLine(); dropEye(); if (stopped) return; if (!wanted) { if (code != 4001 && code != 4003) again(); return }; when (code) { 4004 -> end("ended"); 4003 -> end("removed"); 4001 -> end("elsewhere"); 1008, 1009 -> end("refused"); else -> again() } }
    private fun again() { if (wanted) status = "lost"; tries++; retry?.cancel(); retry = scope.launch { delay((min(8000.0, 500 * 1.6.pow(tries)) * (.7 + Math.random() * .6)).toLong()); join() } }
    private fun end(s: String) { status = s; leave(true) }
    fun leave(keep: Boolean = false) { if (stopped) return; bill(); stopped = true; retry?.cancel(); lineJob?.cancel(); pulse?.cancel(); closeCam(); closeMic(); dropLine(); val w = ws; ws = null; w?.close(1000, "left"); if (!keep) room = null; hush?.dispose(); hush = null; source?.dispose(); source = null; unroute(); if (wanted) MeetingService.stop(c); scope.cancel() }
    fun send(vararg p: Pair<String, Any?>) { ws?.send(obj(*p).toString()) }

    // ───── What the room says ─────
    private fun hear(m: J) { when (m["t"].s) {
        "hi" -> { greeted = true; role = m["role"].s; hasAudio = m["audio"].yes; gen = 0; ice = m["ice"].list.map { s -> PeerConnection.IceServer.builder(s["urls"].list.map { it.s }.ifEmpty { listOf(s["urls"].s) }).setUsername(s["username"].s).setPassword(s["credential"].s).createIceServer() }; if (wanted) send("t" to "in") }
        "wait" -> status = "waiting"
        "in" -> { me = m["me"].s; mayShow = m["cam"].yes; status = "in"; tries = 0; flow.clear(); weak = false; shaky.clear(); run = 0; toldAt = System.currentTimeMillis(); if (looking != 1) send("t" to "look", "v" to looking); if (mine != null) openEye() }
        "room" -> { val was = reading; room = m; if (was && !reading && role == "student") closeMic(); if (!m["camera"].yes && mine != null) closeCam(); if (reading && willing && mic == "off") openMic() }
        "offer" -> scope.launch { chain.withLock { runCatching { take(m) }.onFailure { relisten() } } }
        "cam" -> if (m["n"].i == camNo) scope.launch { runCatching { sdp { eyeLine!!.setRemoteDescription(it, SessionDescription(SessionDescription.Type.ANSWER, m["sdp"].s)) } }.onFailure { reopenEye() } }
        "want" -> { want = m["v"].i; save = m["save"].yes; fit(); if (want == 2) scope.launch { delay(64_000); if (want == 2) { want = 1; fit() } } }
        "camstop" -> if (cam != "off") { closeCam(true); App.tell(sayCode("camstop"), true) }
        "rx" -> relisten()
        "bye" -> gone(m["code"].i)
        "cards" -> { cards = m["cards"]; about = m["about"].orNull }
        "play" -> onPlay(m["s"].i, m["a"].i); "point" -> onPoint(Triple(m["s"].i, m["a"].i, m["w"].i)); "cheer" -> onCheer(m["k"].i); "sign" -> onSign(m["k"].i); "result" -> onResult(m); "quizdone" -> onQuiz(m["good"].i, m["total"].i)
        "net" -> if (m["p"].s != me) shaky[m["p"].s] = m["bad"].yes
        "no" -> { val re = m["re"].s; val code = m["code"].s; if (re == "cam") { if (code == "audio_down") return reopenEye(); closeCam(true) }; if (re == "answer" || (code == "audio_down" && re == "resub")) return relisten(); sayCode(code).let { if (it.isNotEmpty()) App.tell(it, true) } }
    } }

    // ───── The line: offers come from the server, each with the meaning of every seat ─────
    private fun config() = PeerConnection.RTCConfiguration(ice).apply { sdpSemantics = PeerConnection.SdpSemantics.UNIFIED_PLAN; bundlePolicy = PeerConnection.BundlePolicy.MAXBUNDLE; rtcpMuxPolicy = PeerConnection.RtcpMuxPolicy.REQUIRE; audioJitterBufferFastAccelerate = true }
    private fun newLine(): PeerConnection { lateinit var pc: PeerConnection; var shaken: Job? = null
        pc = rtc.createPeerConnection(config(), Watch { s -> scope.launch { if (line !== pc) return@launch; shaken?.cancel(); ready = s == PeerConnection.PeerConnectionState.CONNECTED; when (s) { PeerConnection.PeerConnectionState.CONNECTED -> { flow.clear(); send("t" to "up") }; PeerConnection.PeerConnectionState.FAILED -> relisten(); PeerConnection.PeerConnectionState.DISCONNECTED -> shaken = scope.launch { delay(5000); if (line === pc) relisten() }; else -> {} } } })!!
        return pc }
    /** The two listening seats breathe a faint silence so the server never forgets them; the voice goes in packets of 40 ms. */
    private fun thrift(t: String, map: J) = t.split(Regex("(?=^m=)", RegexOption.MULTILINE)).joinToString("") { part ->
        val what = map[Regex("^a=mid:(\\S+)", RegexOption.MULTILINE).find(part)?.groupValues?.get(1) ?: ""].s; fun dtx(x: String) = x.replace(Regex("^(a=fmtp:\\d+ .*useinbandfec=1)", RegexOption.MULTILINE), "$1;usedtx=1")
        when (what) { "mic" -> (part.replace(Regex("^a=ptime:.*\\r?\\n", RegexOption.MULTILINE), "").trimEnd('\r', '\n') + "\r\na=ptime:40\r\n").let { if (role == "host") dtx(it) else it }; "host", "reader" -> dtx(part); else -> part } }
    private suspend fun take(m: J) {
        if (m["g"].i != gen) return; val pc = line ?: newLine().also { line = it }; val map = m["map"]
        sdp { pc.setRemoteDescription(it, SessionDescription(SessionDescription.Type.OFFER, thrift(m["sdp"].s, map))) }
        val now = HashMap<String, VideoTrack>(); var new: RtpTransceiver? = null
        for (t in pc.transceivers) { val what = map[t.mid ?: ""].s; when { what == "mic" -> new = t; what == "host" || what == "reader" -> { chairs[what] = t; t.direction = RtpTransceiver.RtpTransceiverDirection.SEND_RECV; (t.receiver.track() as? AudioTrack)?.setEnabled(status == "in" || !wanted || true) }; what.startsWith("v:") -> (t.receiver.track() as? VideoTrack)?.let { now[what.drop(2)] = it } } }
        val fresh = new != null && new.mid != mouth?.mid; if (fresh) { shutMouth(); new!!.direction = RtpTransceiver.RtpTransceiverDirection.SEND_RECV; new.sender.setTrack(voice ?: quiet(), false) }
        breathe(); val a = sdp { pc.createAnswer(it, MediaConstraints()) }!!; sdp { pc.setLocalDescription(it, a) }; if (line !== pc) return
        send("t" to "answer", "sdp" to pc.localDescription.description, "k" to m["k"].n); pictures.keys.filter { it !in now }.forEach { pictures.remove(it) }; pictures.putAll(now)
        if (fresh) { mouth = new; if (role != "host" && !reading) return shutMouth(); sayLive(new!!) }
    }
    private fun relisten() { dropLine(); val wait = if (lineTries == 0) 0L else min(10_000L, 1000L shl min(lineTries, 5)); lineTries++; val g = ++gen; lineJob?.cancel(); lineJob = scope.launch { delay(wait); send("t" to "resub", "g" to g) } }
    private fun dropLine() { lineJob?.cancel(); val l = line; line = null; mouth = null; ready = false; chairs.clear(); pictures.clear(); seen = 0.0; net = DoubleArray(4); l?.let { runCatching { it.dispose() } } }
    private fun quiet(): AudioTrack? { if (hush == null && has(Manifest.permission.RECORD_AUDIO)) hush = track("hush", false); return hush }
    private fun track(name: String, on: Boolean): AudioTrack { val s = source ?: rtc.createAudioSource(MediaConstraints().apply { listOf("googEchoCancellation" to "true", "googAutoGainControl" to "false", "googNoiseSuppression" to "false", "googHighpassFilter" to "false").forEach { (k, v) -> mandatory.add(MediaConstraints.KeyValuePair(k, v)) } }).also { source = it }; return rtc.createAudioTrack(name, s).apply { setEnabled(on) } }
    /** Only after «ادخل»: at the door the microphone is never touched. */
    private fun breathe() { if (!wanted) return; val h = quiet() ?: return; for (t in chairs.values) if (t.sender.track() == null) runCatching { t.sender.setTrack(h, false) } }
    private suspend fun stats(): RTCStatsReport? { val pc = line ?: return null; return suspendCancellableCoroutine { k -> runCatching { pc.getStats { r -> if (k.isActive) k.resume(r) } }.onFailure { if (k.isActive) k.resume(null) } } }
    private fun RTCStats.num(k: String) = (members[k] as? Number)?.toDouble() ?: 0.0
    private fun sayLive(m: RtpTransceiver) = scope.launch { runCatching { m.sender.parameters.let { p -> p.encodings.firstOrNull()?.maxBitrateBps = if (role == "host") 32_000 else 40_000; m.sender.parameters = p } }
        repeat(120) { if (mouth !== m) return@launch; if ((stats()?.statsMap?.values?.filter { it.type == "outbound-rtp" && it.members["mid"] == m.mid }?.sumOf { it.num("packetsSent") } ?: 0.0) > 0) { send("t" to "live"); return@launch }; delay(50) } }
    /** A voice is open and nothing of it arrives: ask for the seat again, and if that is not enough, for a new line. */
    private suspend fun listening() { if (status != "in" || !hasAudio || line == null) return; val own = if (role == "host") "host" else if (reading) "reader" else ""; val open = room?.get("open")?.list?.map { it.s } ?: return; val all = stats()?.statsMap?.values ?: return; val now = System.currentTimeMillis()
        for (slot in listOf("host", "reader")) { val n = all.filter { it.type == "inbound-rtp" && it.members["mid"] == chairs[slot]?.mid }.sumOf { it.num("packetsReceived") }.toLong(); val f = flow.getOrPut(slot) { longArrayOf(n, now, 0) }
            if (slot == own || slot !in open || n != f[0]) { if (n > f[0]) lineTries = 0; flow[slot] = longArrayOf(n, now, 0) } else if (now - f[1] > 10_000) { relisten(); return } else if (now - f[1] > 2500 && now - f[2] > 3500) { f[2] = now; send("t" to "seat") } } }
    /** What was lost on the way, both ways, and what was received: the maqraa's monthly ceiling is kept by honest counting. */
    private suspend fun gauge() { val now = System.currentTimeMillis(); if (status != "in" || now - gaugeAt < 3000) return; gaugeAt = now; val all = stats()?.statsMap?.values ?: return; val inn = all.filter { it.type == "inbound-rtp" }; val voices = inn.filter { it.members["kind"] == "audio" }
        val bytes = inn.sumOf { it.num("bytesReceived") + it.num("headerBytesReceived") + it.num("packetsReceived") * 45 }; owed += if (bytes >= seen) bytes - seen else bytes; seen = bytes; if (now - toldAt > 30_000) bill()
        val v = doubleArrayOf(voices.sumOf { it.num("packetsReceived") }, voices.sumOf { it.num("packetsLost") }, voices.sumOf { it.num("concealedSamples") - it.num("silentConcealedSamples") }, voices.sumOf { it.num("totalSamplesReceived") }); val d = DoubleArray(4) { v[it] - net[it] }; val first = net[0] == 0.0 && net[3] == 0.0; net = v; if (first || d[0] < 0 || d[3] < 0) return
        val up = all.filter { it.type == "remote-inbound-rtp" && it.members["kind"] == "audio" }; val bad = up.any { it.num("fractionLost") > .1 || it.num("roundTripTime") > .9 } || (d[0] + d[1] > 30 && d[1] / (d[0] + d[1]) > .1) || (d[3] > 48_000 && d[2] / d[3] > .12)
        run = if (bad) max(1, run + 1) else min(-1, run - 1); if (if (weak) run > -3 else run < 2) return; if (weak != bad) { weak = bad; send("t" to "net", "bad" to bad) } }
    private fun bill() { toldAt = System.currentTimeMillis(); val b = owed.toLong(); if (b <= 0 || status != "in") return; owed = 0.0; send("t" to "use", "b" to b) }
    private suspend fun levels() { val all = stats()?.statsMap?.values ?: return; fun at(slot: String) = all.filter { it.type == "inbound-rtp" && it.members["mid"] == chairs[slot]?.mid }.maxOfOrNull { it.num("audioLevel") }?.toFloat() ?: 0f
    fun up(x: Float) = min(1f, x * 3.2f)
        hostLevel = up(at("host")); readerLevel = up(at("reader")); myLevel = if (mic == "on" && !muted) up(all.filter { it.type == "media-source" && it.members["kind"] == "audio" }.maxOfOrNull { it.num("audioLevel") }?.toFloat() ?: 0f) else 0f }

    // ───── Speaking ─────
    fun openMic() { if (mic == "on") return; if (!has(Manifest.permission.RECORD_AUDIO)) { mic = "blocked"; return }; if (stopped || role == "visitor" || (role == "student" && !reading)) return
        mic = "on"; muted = false; voice = track("voice", true); breathe(); mouth?.let { runCatching { it.sender.setTrack(voice, false) }; sayLive(it) } }
    private fun shutMouth() { val m = mouth; mouth = null; m?.let { runCatching { it.sender.setTrack(null, false); it.direction = RtpTransceiver.RtpTransceiverDirection.INACTIVE } } }
    fun closeMic() { shutMouth(); voice?.let { runCatching { it.setEnabled(false); it.dispose() } }; voice = null; if (mic != "blocked") mic = "off" }
    fun toggleMute() { val v = voice ?: return; muted = !muted; v.setEnabled(!muted) }

    // ───── The picture: opened by its owner's hand alone, and sent only as large as it is seen ─────
    private fun shape(e: RtpParameters.Encoding) { val host = role == "host"; val (b, f, s) = when { want == 0 -> Triple(14_000, 1, 4.0); want == 2 -> if (save) Triple(260_000, 15, 1.5) else Triple(450_000, 20, 1.0); host -> if (save) Triple(32_000, 7, 2.67) else Triple(45_000, 10, 2.67); save -> Triple(48_000, 8, 2.67); else -> Triple(78_000, 12, 2.0) }; e.maxBitrateBps = b; e.maxFramerate = f; e.scaleResolutionDownBy = s }
    private fun fit() { eye?.sender?.let { s -> runCatching { s.parameters = s.parameters.also { p -> p.encodings.firstOrNull()?.let(::shape) } } } }
    fun toggleCam() { if (cam == "on") closeCam() else openCam() }
    fun openCam() { if (status != "in") return; if (!has(Manifest.permission.CAMERA)) { cam = "blocked"; return }
        val names = Camera2Enumerator(c); val name = names.deviceNames.firstOrNull { names.isFrontFacing(it) } ?: names.deviceNames.firstOrNull() ?: return; val cap = names.createCapturer(name, null) ?: return
        val src = rtc.createVideoSource(false); helper = SurfaceTextureHelper.create("camera", Rtc.egl.eglBaseContext); cap.initialize(helper, c, src.capturerObserver); cap.startCapture(640, 480, 24); capture = cap; mine = rtc.createVideoTrack("cam", src); cam = "on"; eyeTries = 0; openEye() }
    fun flip() { capture?.switchCamera(null) }
    private fun openEye() { dropEye(); lateinit var pc: PeerConnection; pc = rtc.createPeerConnection(config(), Watch { s -> scope.launch { if (eyeLine !== pc) return@launch; if (s == PeerConnection.PeerConnectionState.CONNECTED) saySeen(pc) else if (s == PeerConnection.PeerConnectionState.FAILED) reopenEye() } }) ?: return; eyeLine = pc
        eye = pc.addTransceiver(MediaStreamTrack.MediaType.MEDIA_TYPE_VIDEO, RtpTransceiver.RtpTransceiverInit(RtpTransceiver.RtpTransceiverDirection.SEND_ONLY, emptyList(), listOf(RtpParameters.Encoding(null, true, 1.0).also(::shape)))); eye?.sender?.setTrack(mine, false)
        scope.launch { runCatching { val o = sdp { pc.createOffer(it, MediaConstraints()) }!!; sdp { pc.setLocalDescription(it, o) }; if (eyeLine === pc) send("t" to "cam", "sdp" to pc.localDescription.description, "n" to ++camNo) }.onFailure { reopenEye() } } }
    private fun saySeen(pc: PeerConnection) = scope.launch { repeat(100) { if (eyeLine !== pc) return@launch; val n = suspendCancellableCoroutine { k -> runCatching { pc.getStats { r -> if (k.isActive) k.resume(r.statsMap.values.filter { it.type == "outbound-rtp" }.sumOf { it.num("packetsSent") }) } }.onFailure { if (k.isActive) k.resume(0.0) } }; if (n > 0) { eyeTries = 0; send("t" to "camlive"); return@launch }; delay(70) } }
    private fun reopenEye() { dropEye(); if (mine == null) return; if (eyeTries >= 3) { closeCam(); App.tell(sayCode("cam_down"), true); return }; scope.launch { delay(700L shl eyeTries++); if (mine != null) openEye() } }
    private fun dropEye() { val e = eyeLine; eyeLine = null; eye = null; e?.let { runCatching { it.dispose() } } }
    fun closeCam(quietly: Boolean = false) { val was = cam == "on"; val m = mine; mine = null; cam = "off"; dropEye(); runCatching { capture?.stopCapture(); capture?.dispose() }; capture = null; helper?.dispose(); helper = null; m?.let { Handler(Looper.getMainLooper()).post { runCatching { it.dispose() } } }; if (was && !quietly) send("t" to "camoff") }
    fun look(v: Int) { if (looking == v) return; looking = v; if (status == "in") send("t" to "look", "v" to v) }

    // ───── Where the sound goes: the headset if there is one, else the loudspeaker ─────
    private val devices = object : AudioDeviceCallback() { override fun onAudioDevicesAdded(a: Array<out AudioDeviceInfo>?) = aim(); override fun onAudioDevicesRemoved(a: Array<out AudioDeviceInfo>?) = aim() }
    private fun route() { oldMode = audio.mode; audio.mode = AudioManager.MODE_IN_COMMUNICATION; focus = android.media.AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN).setAudioAttributes(android.media.AudioAttributes.Builder().setUsage(android.media.AudioAttributes.USAGE_VOICE_COMMUNICATION).setContentType(android.media.AudioAttributes.CONTENT_TYPE_SPEECH).build()).build().also { audio.requestAudioFocus(it) }; audio.registerAudioDeviceCallback(devices, Handler(Looper.getMainLooper())); aim() }
    fun flipSpeaker() { speaker = !speaker; aim() }
    @Suppress("DEPRECATION") private fun aim() { if (!wanted || stopped) return
        if (Build.VERSION.SDK_INT >= 31) { val l = audio.availableCommunicationDevices; val ears = l.firstOrNull { it.type in setOf(AudioDeviceInfo.TYPE_BLUETOOTH_SCO, AudioDeviceInfo.TYPE_BLE_HEADSET, AudioDeviceInfo.TYPE_WIRED_HEADSET, AudioDeviceInfo.TYPE_WIRED_HEADPHONES, AudioDeviceInfo.TYPE_USB_HEADSET) }; (ears ?: l.firstOrNull { it.type == if (speaker) AudioDeviceInfo.TYPE_BUILTIN_SPEAKER else AudioDeviceInfo.TYPE_BUILTIN_EARPIECE })?.let { runCatching { audio.setCommunicationDevice(it) } } }
        else { val out = audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS); val blue = out.any { it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO }; val wire = out.any { it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET || it.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES }; if (blue) { audio.startBluetoothSco(); audio.isBluetoothScoOn = true } else audio.isSpeakerphoneOn = speaker && !wire } }
    @Suppress("DEPRECATION") private fun unroute() { if (!wanted) return; audio.unregisterAudioDeviceCallback(devices); if (Build.VERSION.SDK_INT >= 31) audio.clearCommunicationDevice() else { audio.isSpeakerphoneOn = false; if (audio.isBluetoothScoOn) audio.stopBluetoothSco() }; focus?.let { audio.abandonAudioFocusRequest(it) }; audio.mode = oldMode }
}
