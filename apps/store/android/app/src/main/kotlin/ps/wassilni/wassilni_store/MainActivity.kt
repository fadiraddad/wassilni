package ps.wassilni.wassilni_store

import android.app.NotificationChannel
import android.app.NotificationManager
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannels()
    }

    // Push notifications pick a channel by id (see supabase/functions/push).
    // On Android 8+ the channel decides the sound, also when the app is closed.
    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        fun channel(id: String, name: String, about: String, sound: Boolean) {
            val c = NotificationChannel(id, name, NotificationManager.IMPORTANCE_HIGH)
            c.description = about
            c.enableVibration(true)
            if (sound) {
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
                c.setSound(Uri.parse("android.resource://$packageName/raw/new_order"), attrs)
            }
            manager.createNotificationChannel(c)
        }
        channel("new_orders", "طلبات جديدة", "صوت «هناك طلب من وصّللي قيد الانتظار»", sound = true)
        channel("general", "إشعارات وصّللي", "تحديثات الطلبات", sound = false)
    }
}
