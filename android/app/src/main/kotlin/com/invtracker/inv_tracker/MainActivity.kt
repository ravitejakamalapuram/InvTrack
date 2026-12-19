package com.invtracker.inv_tracker

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.content.Intent
import android.os.SystemClock
import androidx.core.content.FileProvider
import java.io.File
import android.view.WindowManager

// FlutterFragmentActivity is required for local_auth biometric dialogs to work
class MainActivity : FlutterFragmentActivity() {
    private val CHANNEL = "com.invtracker/security"
    private val SHARE_CHANNEL = "com.invtracker/share"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Screenshot restriction disabled by default globally - users can take screenshots generally.
        // We enable FLAG_SECURE dynamically for sensitive screens via MethodChannel.

        // Opens WhatsApp itself with a picture and a caption; false when it is
        // not installed, so Dart falls back to the system share sheet.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "shareImageToWhatsApp" -> {
                    val path = call.argument<String>("path")
                    val text = call.argument<String>("text") ?: ""
                    result.success(path != null && shareImageToWhatsApp(path, text))
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "setSecureMode" -> {
                    val secure = call.argument<Boolean>("secure") ?: false
                    if (secure) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(null)
                }
                // Milliseconds since boot, deep sleep included. Unlike the
                // wall clock, the user cannot change it, so auto-lock and the
                // PIN lockout measure time with it.
                "elapsedRealtime" -> result.success(SystemClock.elapsedRealtime())
                else -> result.notImplemented()
            }
        }

        // Home-screen widget: the app sends the few strings it draws.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.invtracker/home_widget")
            .setMethodCallHandler { call, result ->
                if (call.method == "update") {
                    val values = (call.arguments as? Map<*, *>)
                        ?.entries
                        ?.associate { it.key.toString() to it.value.toString() }
                        ?: emptyMap()
                    InvWidgetProvider.store(applicationContext, values)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun shareImageToWhatsApp(path: String, text: String): Boolean = try {
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", File(path))
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = "image/png"
            putExtra(Intent.EXTRA_STREAM, uri)
            putExtra(Intent.EXTRA_TEXT, text)
            setPackage("com.whatsapp")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(intent)
        true
    } catch (e: Exception) {
        false
    }
}
