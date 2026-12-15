package id.minepro.minepro_app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ContentResolver
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val SOUND_CHANNEL = "id.minepro.minepro_app/sound"
        private const val NOTIF_CHANNEL_ID = "minepro_chat_v2"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ensureNotificationChannel()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SOUND_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "playMessageChime") {
                    playCustomChime()
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(NOTIF_CHANNEL_ID) != null) return

        val soundUri = Uri.parse(
            "${ContentResolver.SCHEME_ANDROID_RESOURCE}://$packageName/${R.raw.minepro_chime}"
        )
        val audioAttrs = AudioAttributes.Builder()
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_COMMUNICATION_INSTANT)
            .build()

        val channel = NotificationChannel(
            NOTIF_CHANNEL_ID,
            "Mine Pro Pesan & Aktivitas",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Notifikasi pesan masuk dan pembaruan Mine Pro"
            setSound(soundUri, audioAttrs)
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 120, 70, 140)
            enableLights(true)
        }
        manager.createNotificationChannel(channel)
    }

    private fun playCustomChime() {
        try {
            val mp = MediaPlayer.create(this, R.raw.minepro_chime) ?: return
            mp.setOnCompletionListener { player ->
                player.release()
            }
            mp.setOnErrorListener { player, _, _ ->
                player.release()
                true
            }
            mp.start()
        } catch (_: Exception) {
            // Ignore audio playback errors on restricted devices.
        }
    }
}
