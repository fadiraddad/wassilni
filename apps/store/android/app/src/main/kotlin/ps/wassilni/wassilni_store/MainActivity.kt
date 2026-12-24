package ps.wassilni.wassilni_store

import android.app.NotificationChannel
import android.content.Context
import android.content.Intent
import android.os.PowerManager
import android.provider.Settings
import android.app.NotificationManager
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannels()
    }

    // «توفير البطارية»: printing a new order while the app is closed needs the
    // phone to let the app wake up. The store owner turns it off once.
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "wassilni/battery").setMethodCallHandler { call, result ->
            when (call.method) {
                "isUnrestricted" -> {
                    val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                    result.success(Build.VERSION.SDK_INT < Build.VERSION_CODES.M || pm.isIgnoringBatteryOptimizations(packageName))
                }
                "openSettings" -> {
                    val tries = listOf(
                        Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS),
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")),
                    )
                    val ok = tries.any { i ->
                        try { startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); true } catch (e: Exception) { false }
                    }
                    result.success(ok)
                }
                else -> result.notImplemented()
            }
        }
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
