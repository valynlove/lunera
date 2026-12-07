package com.example.ritme

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.ContentValues
import android.content.Intent
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.drawable.Icon
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.SystemClock
import android.provider.MediaStore
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

class MainActivity : FlutterFragmentActivity() {
    private val CHANNEL = "com.example.ritme/app_utils"
    private val toneLock = Any()
    private var activeToneTrack: AudioTrack? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        registerAppShortcuts()

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "openUrl" -> {
                    val url = call.argument<String>("url")?.trim()
                    if (!url.isNullOrEmpty()) {
                        val hasUnsafeChars = url.any {
                            it.isWhitespace() || it.code < 0x20 || it in setOf('&', '|', '^', '%', '<', '>', ';', '`', '"', '\'')
                        }
                        val uri = Uri.parse(url)
                        val scheme = uri.scheme?.lowercase()
                        val host = uri.host?.lowercase() ?: ""
                        val path = (uri.path ?: "").lowercase()
                        val trustedRepo = host == "github.com" &&
                            (path == "/valynlove/lunera" || path.startsWith("/valynlove/lunera/"))
                        val trustedAssetHost = host == "objects.githubusercontent.com" ||
                            host == "release-assets.githubusercontent.com"
                        if (!hasUnsafeChars && scheme == "https" && (trustedRepo || trustedAssetHost)) {
                            val intent = Intent(Intent.ACTION_VIEW, uri).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } else {
                            result.error("UNTRUSTED_URL", "Only official Lunera GitHub HTTPS URLs are allowed", null)
                        }
                    } else {
                        result.error("INVALID_URL", "URL is null or empty", null)
                    }
                }
                "getElapsedRealtimeMs" -> {
                    result.success(SystemClock.elapsedRealtime())
                }
                "setSecureScreen" -> {
                    val secure = call.argument<Boolean>("secure") ?: false
                    if (secure) {
                        window.setFlags(
                            WindowManager.LayoutParams.FLAG_SECURE,
                            WindowManager.LayoutParams.FLAG_SECURE
                        )
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(true)
                }
                "setKeepScreenOn" -> {
                    val keepOn = call.argument<Boolean>("keepOn") ?: false
                    if (keepOn) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                    result.success(true)
                }
                "playReferenceTone" -> {
                    val hz = (call.argument<Number>("hz")?.toDouble() ?: 175.0).coerceIn(65.0, 440.0)
                    val durationMs = (call.argument<Number>("durationMs")?.toInt() ?: 1400).coerceIn(200, 2500)
                    result.success(playGentleSineTone(hz, durationMs))
                }
                "requestPinWidget" -> {
                    val widgetName = call.argument<String>("widgetName")?.trim() ?: ""
                    val allowed = setOf(
                        "HrtWidget",
                        "ScheduleWidget",
                        "LevelWidget",
                        "WorkoutWidget",
                        "CompanionWidget",
                    )
                    if (widgetName !in allowed) {
                        result.error("INVALID_WIDGET", "Unknown widget", null)
                    } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        val mgr = AppWidgetManager.getInstance(this)
                        if (mgr.isRequestPinAppWidgetSupported) {
                            val ok = mgr.requestPinAppWidget(
                                ComponentName(this, "com.example.ritme.$widgetName"),
                                null,
                                null,
                            )
                            result.success(ok)
                        } else {
                            result.success(false)
                        }
                    } else {
                        result.success(false)
                    }
                }
                "saveImageToGallery" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val rawName = call.argument<String>("name")?.trim() ?: ""
                    val sanitized = rawName.replace(Regex("[^A-Za-z0-9._-]"), "_").take(80)
                    val name = if (sanitized.isEmpty()) "lunera_moment.jpg" else sanitized
                    val mime = if (call.argument<String>("mime") == "image/png") {
                        "image/png"
                    } else {
                        "image/jpeg"
                    }
                    if (bytes == null || bytes.isEmpty()) {
                        result.error("INVALID_IMAGE", "Image bytes are null or empty", null)
                    } else if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                        result.success(false)
                    } else {
                        result.success(saveImageToGallery(bytes, name, mime))
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    @androidx.annotation.RequiresApi(Build.VERSION_CODES.Q)
    private fun saveImageToGallery(bytes: ByteArray, name: String, mime: String): Boolean {
        val resolver = applicationContext.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, name)
            put(MediaStore.Images.Media.MIME_TYPE, mime)
            put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/Lunera")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values) ?: return false
        return try {
            val stream = resolver.openOutputStream(uri)
                ?: throw IllegalStateException("Failed to open MediaStore output stream")
            stream.use { it.write(bytes) }
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            true
        } catch (_: Throwable) {
            runCatching { resolver.delete(uri, null, null) }
            false
        }
    }

    private fun registerAppShortcuts() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N_MR1) return
        val manager = getSystemService(ShortcutManager::class.java) ?: return
        val coachIntent = Intent(this, MainActivity::class.java).apply {
            action = "es.antonborri.home_widget.action.LAUNCH"
            data = Uri.parse("lunera://workout/coach")
        }
        val startIntent = Intent(this, MainActivity::class.java).apply {
            action = "es.antonborri.home_widget.action.LAUNCH"
            data = Uri.parse("lunera://workout/start")
        }
        val coachShortcut = ShortcutInfo.Builder(this, "workout_coach")
            .setShortLabel("Movement Coach")
            .setLongLabel("Open Movement Coach")
            .setIcon(Icon.createWithResource(this, R.drawable.coach_greet))
            .setIntent(coachIntent)
            .build()
        val startShortcut = ShortcutInfo.Builder(this, "workout_start")
            .setShortLabel("Start Workout")
            .setLongLabel("Start Today's Workout")
            .setIcon(Icon.createWithResource(this, R.drawable.coach_cheer))
            .setIntent(startIntent)
            .build()
        runCatching {
            manager.dynamicShortcuts = listOf(startShortcut, coachShortcut)
        }
    }

    private fun playGentleSineTone(hz: Double, durationMs: Int): Boolean {
        return try {
            val sampleRate = 44100
            val count = ((sampleRate * durationMs) / 1000.0).roundToInt().coerceAtLeast(1)
            val fadeSamples = min(count / 4, (sampleRate * 0.06).roundToInt().coerceAtLeast(1))
            val pcm = ShortArray(count)
            val amplitude = 0.16 * Short.MAX_VALUE

            for (i in 0 until count) {
                var env = 1.0
                if (i < fadeSamples) {
                    env = 0.5 * (1.0 - cos(PI * i / fadeSamples))
                } else if (i >= count - fadeSamples) {
                    val rem = count - 1 - i
                    env = 0.5 * (1.0 - cos(PI * rem / fadeSamples))
                }
                val sample = sin(2.0 * PI * hz * i / sampleRate) * amplitude * env
                pcm[i] = sample.roundToInt().coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort()
            }

            val bufferBytes = pcm.size * 2
            val track = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                AudioTrack.Builder()
                    .setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_MEDIA)
                            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                            .build()
                    )
                    .setAudioFormat(
                        AudioFormat.Builder()
                            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                            .setSampleRate(sampleRate)
                            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                            .build()
                    )
                    .setTransferMode(AudioTrack.MODE_STATIC)
                    .setBufferSizeInBytes(bufferBytes)
                    .build()
            } else {
                @Suppress("DEPRECATION")
                AudioTrack(
                    AudioManager.STREAM_MUSIC,
                    sampleRate,
                    AudioFormat.CHANNEL_OUT_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    bufferBytes,
                    AudioTrack.MODE_STATIC
                )
            }

            track.write(pcm, 0, pcm.size)

            synchronized(toneLock) {
                stopActiveToneLocked()
                activeToneTrack = track
                track.play()
            }

            thread(isDaemon = true) {
                try {
                    Thread.sleep(durationMs.toLong() + 80L)
                } catch (_: InterruptedException) {
                    return@thread
                }
                synchronized(toneLock) {
                    if (activeToneTrack === track) {
                        stopActiveToneLocked()
                    } else {
                        runCatching {
                            track.stop()
                            track.release()
                        }
                    }
                }
            }
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun stopActiveToneLocked() {
        val current = activeToneTrack ?: return
        activeToneTrack = null
        runCatching {
            if (current.playState == AudioTrack.PLAYSTATE_PLAYING) {
                current.stop()
            }
            current.release()
        }
    }

    override fun onDestroy() {
        synchronized(toneLock) {
            stopActiveToneLocked()
        }
        super.onDestroy()
    }
}
