package com.safi.safi_app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // جسر التنزيل الوحيد: قناة أوامر وقناة أحداث للتقدّم.
        YtdlpPlugin(this, flutterEngine.dartExecutor.binaryMessenger).register()
    }
}
