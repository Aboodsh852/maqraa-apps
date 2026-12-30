package org.alerteqaa.maqraa

import android.content.ComponentName
import android.content.Context
import android.net.Uri
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.session.MediaController
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import androidx.media3.session.SessionToken
import com.google.common.util.concurrent.MoreExecutors

/** Verses in the voice of a master reciter (human recordings, EveryAyah), one after another. It goes on with the screen off. */
class ReciteService : MediaSessionService() {
    private var session: MediaSession? = null
    override fun onCreate() { super.onCreate(); session = MediaSession.Builder(this, ExoPlayer.Builder(this).setAudioAttributes(AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_SPEECH).build(), true).setHandleAudioBecomingNoisy(true).build()).build() }
    override fun onGetSession(info: MediaSession.ControllerInfo) = session
    override fun onTaskRemoved(i: android.content.Intent?) { session?.player?.stop(); stopSelf() }
    override fun onDestroy() { session?.run { player.release(); release() }; session = null; super.onDestroy() }
}
object Recite {
    val VOICES = listOf("Husary_128kbps" to "الحصري", "Minshawy_Murattal_128kbps" to "المنشاوي", "Alafasy_128kbps" to "العفاسي")
    var key by mutableStateOf(""); var playing by mutableStateOf(false); var at by mutableIntStateOf(0); var size by mutableIntStateOf(0)
    var speed by mutableStateOf(1f); var sleepAt by mutableStateOf(0L); private var sleeping: kotlinx.coroutines.Job? = null; var voice by mutableIntStateOf(0); var loop by mutableStateOf(false); var label by mutableStateOf("")
    private var app: Context? = null; private var c: MediaController? = null; private var last: Pair<Span, Int>? = null
    fun start(x: Context) { app = x.applicationContext; voice = Api.plain.getInt("voice", 0); loop = Api.plain.getBoolean("loop", false); speed = Api.plain.getFloat("speed", 1f) }
    private fun pad(n: Int) = "%03d".format(java.util.Locale.ROOT, n)
    fun address(v: Int, file: String) = "https://everyayah.com/data/${VOICES[v].first}/$file.mp3"
    /** The files of a passage, a basmala before the surah that has one. */
    fun names(x: Span): List<String> = (x.from.index..minOf(x.to.index, x.from.index + 400)).flatMap { i -> val r = refAt(i); listOfNotNull(if (r.a == 1 && r.s != 1 && r.s != 9) "001001" else null, pad(r.s) + pad(r.a)) }
    private fun items(x: Span): List<MediaItem> { val out = ArrayList<MediaItem>()
        fun add(file: String, title: String) { out += MediaItem.Builder().setUri(Shelf.local(voice, file)?.let(Uri::fromFile) ?: Uri.parse(address(voice, file))).setMediaId(title).setMediaMetadata(MediaMetadata.Builder().setTitle(title).setArtist(VOICES[voice].second).setAlbumTitle("مقرأة الارتقاء").build()).build() }
        for (i in x.from.index..minOf(x.to.index, x.from.index + 400)) { val r = refAt(i); if (r.a == 1 && r.s != 1 && r.s != 9) add("001001", "البسملة"); add(pad(r.s) + pad(r.a), "${SURAHS[r.s - 1]}، الآية ${ar(r.a)}") }; return out }
    private fun with(act: (MediaController) -> Unit) { c?.let { return act(it) }; val a = app ?: return
        val f = MediaController.Builder(a, SessionToken(a, ComponentName(a, ReciteService::class.java))).buildAsync()
        f.addListener({ runCatching { f.get() }.onSuccess { p -> c = p; p.addListener(object : Player.Listener { override fun onIsPlayingChanged(on: Boolean) { playing = on }; override fun onMediaItemTransition(m: MediaItem?, r: Int) { at = p.currentMediaItemIndex; label = m?.mediaId ?: "" }; override fun onPlaybackStateChanged(s: Int) { if (s == Player.STATE_ENDED) stop() }; override fun onPlayerError(e: PlaybackException) { App.tell("تعذّر الصوت. تحقّق من الشبكة.", true); stop() } }); act(p) } }, MoreExecutors.directExecutor()) }
    fun play(x: Span, k: String, times: Int = 1) { if (key == k) { toggle(); return }; last = x to times; key = k; at = 0
        val l = if (times > 1) List(times) { items(x).last() } else items(x); size = l.size; with { it.setMediaItems(l); it.repeatMode = if (loop && times == 1) Player.REPEAT_MODE_ALL else Player.REPEAT_MODE_OFF; it.setPlaybackSpeed(speed); it.prepare(); it.play() } }
    fun toggle() = with { if (it.isPlaying) it.pause() else it.play() }
    fun stop() { sleeping?.cancel(); sleepAt = 0L; key = ""; playing = false; label = ""; c?.run { stop(); clearMediaItems() } }
    fun chooseVoice(i: Int) { voice = i; Api.plain.edit().putInt("voice", i).apply(); val k = key; val l = last; if (k.isNotEmpty() && l != null) { key = ""; play(l.first, k, l.second) } }
    fun fast(v: Float) { speed = v; Api.plain.edit().putFloat("speed", v).apply(); c?.setPlaybackSpeed(v) }
    /** «حتى أنام»: it fades to silence by itself. */
    fun sleep(minutes: Int) { sleeping?.cancel(); sleepAt = if (minutes == 0) 0L else System.currentTimeMillis() + minutes * MIN; if (minutes > 0) sleeping = App.scope.launch { delay(minutes * MIN - 12_000L); for (i in 11 downTo 0) { c?.volume = i / 12f; delay(1000) }; stop(); c?.volume = 1f } }
    fun step(by: Int) = with { if (by > 0) it.seekToNextMediaItem() else it.seekToPreviousMediaItem() }
    fun loopOn(on: Boolean) { loop = on; Api.plain.edit().putBoolean("loop", on).apply(); c?.repeatMode = if (on) Player.REPEAT_MODE_ALL else Player.REPEAT_MODE_OFF }
}
@Composable fun Listen(x: Span, key: String, label: String = g("اسمعه", "اسمعيه")) {
    var open by remember { mutableStateOf(false) }; val mine = Recite.key == key
    Row { Chip(if (mine) Recite.label.ifEmpty { "لحظة…" } else label, mine, if (mine && Recite.playing) "pause" else if (mine) "play" else "sound") { Recite.play(x, key) }; if (mine) Round("more", "القارئ والتكرار", fill = Color.Transparent) { open = true } }
    if (open) SoundSheet { open = false }
}
@Composable fun SoundSheet(close: () -> Unit) = Sheet("الصوت", Recite.label, close) { Txt("القارئ", T.titleSmall); Tiles(Recite.VOICES.mapIndexed { i, v -> i to v.second }, 3, { it == Recite.voice }) { Recite.chooseVoice(it) }; Txt("السرعة", T.titleSmall); Seg(listOf(.75f to "٠٫٧٥×", 1f to "١×", 1.25f to "١٫٢٥×", 1.5f to "١٫٥×"), Recite.speed) { Recite.fast(it) }; Toggle(g("أعد المقطع كلّما انتهى", "أعيدي المقطع كلّما انتهى"), on = Recite.loop) { Recite.loopOn(it) }
    Txt("يتوقّف وحده بعد", T.titleSmall); val left = if (Recite.sleepAt == 0L) 0 else ((Recite.sleepAt - App.tick) / MIN).toInt() + 1; Seg(listOf(0 to "لا يتوقّف", 10 to "١٠ د", 20 to "٢٠ د", 40 to "٤٠ د"), if (left == 0) 0 else listOf(10, 20, 40).first { left <= it + 1 || it == 40 }) { Recite.sleep(it) }; Btn(g("أوقفه الآن", "أوقفيه الآن"), Look.Soft, "stop") { Recite.stop(); close() } }
/** It stays with him wherever he goes in the app. */
@Composable fun MiniPlayer() { var open by remember { mutableStateOf(false) }; val on = Recite.key.isNotEmpty() && !Recite.key.startsWith("room") && !Recite.key.startsWith("game")
    AnimatedVisibility(on, enter = fadeIn() + slideInVertically { it }, exit = fadeOut() + slideOutVertically { it }) { Row(Modifier.padding(horizontal = 16.dp).fillMaxWidth().soft(26.dp, androidx.compose.ui.graphics.Color(0xFF241A5C), .3f, 16.dp, 8.dp).clip(RoundedCornerShape(26.dp)).background(Solid).clickable { open = true }.padding(9.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        Box(Modifier.size(44.dp).clip(CircleShape).background(Color.White.copy(alpha = .16f)).clickable { Recite.toggle() }, Alignment.Center) { Icon(if (Recite.playing) "pause" else "play", 21.dp, Color.White, about = if (Recite.playing) g("أوقف", "أوقفي") else g("شغّل", "شغّلي")) }; Column(Modifier.weight(1f)) { Txt(Recite.label.ifEmpty { "لحظة…" }, T.titleSmall, Color.White, lines = 1); Txt(Recite.VOICES[Recite.voice].second + if (Recite.sleepAt > 0) "، يتوقّف وحده" else "", T.labelSmall, Color.White, lines = 1) }; Wave({ if (Recite.playing) .55f else 0f }, Modifier.size(46.dp, 26.dp), Recite.playing, Color(0xFFB7E3A2), 9)
        Box(Modifier.size(38.dp).clip(CircleShape).clickable { Recite.stop() }, Alignment.Center) { Icon("close", 17.dp, Color.White, about = g("أغلق الصوت", "أغلقي الصوت")) } } }
    if (open) SoundSheet { open = false } }
