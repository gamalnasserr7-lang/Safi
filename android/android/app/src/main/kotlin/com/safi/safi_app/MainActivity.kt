package com.safi.safi_app

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var shareChannel: MethodChannel? = null

    /// نص مشترك وصل قبل ما Flutter يبقى جاهز (التطبيق كان مقفول).
    private var pendingSharedText: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // جسر التنزيل الوحيد: قناة أوامر وقناة أحداث للتقدّم.
        YtdlpPlugin(this, flutterEngine.dartExecutor.binaryMessenger).register()

        shareChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "safi/share",
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    // النص اللي جه مع فتح التطبيق، مرة واحدة وبس.
                    "initialText" -> {
                        result.success(pendingSharedText)
                        pendingSharedText = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
        pendingSharedText = sharedText(intent)
    }

    /// المستخدم رجع للتطبيق (مثلًا بعد ما سمح بتثبيت التطبيقات): لو فيه نسخة
    /// تحديث مستنية الإذن، التثبيت بيكمّل لوحده من غير ما يدوس تاني.
    override fun onResume() {
        super.onResume()
        InstallGate.resumeIfReady(this)
    }

    /// التطبيق شغّال في الخلفية والمستخدم عمل «مشاركة» لتاني.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val text = sharedText(intent) ?: return
        val channel = shareChannel
        if (channel == null) {
            pendingSharedText = text
        } else {
            channel.invokeMethod("shared", text)
        }
    }

    private fun sharedText(intent: Intent?): String? {
        if (intent?.action != Intent.ACTION_SEND) return null
        val type = intent.type ?: return null
        if (!type.startsWith("text/")) return null
        return intent.getStringExtra(Intent.EXTRA_TEXT)
    }
}
