package com.safi.safi_app

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var shareChannel: MethodChannel? = null

    /// قناة صفحة الأدمن: التأكيد بيتعمل بقفل الشاشة نفسه، مش بكود جوه التطبيق.
    private var adminChannel: MethodChannel? = null
    private var pendingAdminResult: MethodChannel.Result? = null
    private val adminRequestCode = 4411

    /// منتقي مجلد التنزيل: ACTION_OPEN_DOCUMENT_TREE مع صلاحية محفوظة.
    private var pendingFolderResult: MethodChannel.Result? = null
    private val folderRequestCode = 4412

    /// منتقي مجلد النص: منفصل عن مجلد الفيديو، وبنفس الصلاحية المحفوظة.
    private var pendingTextFolderResult: MethodChannel.Result? = null
    private val textFolderRequestCode = 4413

    /// صورة في صورة: الدخول والتحديث والخروج.
    private var pipChannel: MethodChannel? = null
    private var pip: PipController? = null

    /// قفل الخزنة: قفل الشاشة أو البصمة عن طريق النظام.
    private var vaultLock: VaultLock? = null

    /// مسار جاي مع فتح التطبيق (إشعار التحديث مثلًا) قبل ما Flutter يبقى جاهز.
    private var routeChannel: MethodChannel? = null

    /// نص مشترك وصل قبل ما Flutter يبقى جاهز (التطبيق كان مقفول).
    private var pendingSharedText: String? = null

    /// مسار فتح وصل قبل ما Flutter يبقى جاهز.
    private var pendingRoute: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // أي انهيار غير ملتقط بيتكتب في ملف نصي، عشان يتبعت زي ما هو بدل
        // ما نخمّن سببه.
        CrashLog.install(applicationContext)
        // قناة سجل الانهيار: الواجهة بتقرا منه، وبتكتب فيه أخطاء Dart.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "safi/crash",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "read" -> result.success(CrashLog.read(this))
                "write" -> {
                    val source = call.argument<String>("source") ?: "dart"
                    val text = call.argument<String>("text") ?: ""
                    CrashLog.write(this, "source: " + source + "\n" + text)
                    result.success(null)
                }
                "clear" -> {
                    CrashLog.clear(this)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        // جسر التنزيل الوحيد: قناة أوامر وقناة أحداث للتقدّم.
        YtdlpPlugin(this, flutterEngine.dartExecutor.binaryMessenger).register()
        // قناة تحديث التطبيق: تنزيل الـAPK في خدمة أمامية بتقدّم حقيقي.
        UpdatePlugin(this, flutterEngine.dartExecutor.binaryMessenger).register()

        // قفل الخزنة: قفل الشاشة أو البصمة، ومنع لقط الشاشة جوّه الخزنة.
        val lock = VaultLock(this, flutterEngine.dartExecutor.binaryMessenger)
        lock.register()
        vaultLock = lock
        // شاشة إذن التثبيت أو المثبّت نفسه: وقفة بسببنا، مش خروج.
        InstallGate.externalLaunch = { lock.markExternal() }

        // قناة حذف الملفات: حذف حقيقي من الميديا ستور مش إزالة من القائمة.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "safi/files",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "delete" -> {
                    val path = call.argument<String>("path") ?: ""
                    // عملية شغالة على الملف (قص، إظهار، نقل للخزنة، استخراج
                    // صوت): المسح بيشيل الملف من تحت العملية والناتج بيضيع.
                    val busy = ItemOps.busyWith(path)
                    if (busy != null) {
                        result.success("busy")
                        return@setMethodCallHandler
                    }
                    result.success(MediaDeleter.delete(this, path))
                }
                else -> result.notImplemented()
            }
        }

        adminChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "safi/admin",
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "confirm" -> confirmAdmin(result)
                    else -> result.notImplemented()
                }
            }
        }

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

        // مسار الفتح: إشعار «فيه إصدار جديد» بيفتح التطبيق على صف التحديث.
        // نفس فكرة المشاركة: لو التطبيق كان مقفول بنحتفظ بالمسار لحد ما
        // الواجهة تسأل، ولو كان شغّال بنبعته على القناة على طول.
        routeChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "safi/route",
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "initialRoute" -> {
                        result.success(pendingRoute)
                        pendingRoute = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
        pendingRoute = route(intent)

        // مسار التنزيل: منتقي المجلد الرسمي، والصلاحية بتتحفظ فيبقى المجلد
        // مقروء/مكتوب بعد إعادة تشغيل التطبيق.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "safi/folder",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "pick" -> pickFolder(result)
                "current" -> result.success(SafiFolder.tree(this)?.let { SafiFolder.displayPath(it) })
                "reset" -> {
                    SafiFolder.setTree(this, null)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        // مجلد النص («نص فقط»): منفصل عن مجلد الفيديو، بنفس الصلاحية المحفوظة.
        registerTextFolderChannel(flutterEngine)

        // صوت في الخلفية: قناة أوامر الخدمة الأمامية، وأزرار الإشعار
        // بترجع عليها لـFlutter.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "safi/playback",
        ).apply {
            PlaybackService.channel = this
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "start", "update" -> {
                        // أندرويد ١٢+ بيرفض بدء خدمة أمامية من الخلفية.
                        // "update" مش نداء بدء: لو الخدمة مش شغالة، بنرد
                        // false بدل ما نرمي استثناء يختفي في catch.
                        if (call.method == "update" && !PlaybackService.isRunning()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val intent = Intent(this@MainActivity, PlaybackService::class.java).apply {
                            action = if (call.method == "start") {
                                PlaybackService.ACTION_START
                            } else {
                                PlaybackService.ACTION_UPDATE
                            }
                            putExtra("title", call.argument<String>("title") ?: "")
                            putExtra("playing", call.argument<Boolean>("playing") ?: true)
                            putExtra("secret", call.argument<Boolean>("secret") ?: false)
                        }
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                startForegroundService(intent)
                            } else {
                                startService(intent)
                            }
                            result.success(true)
                        } catch (t: Throwable) {
                            result.success(false)
                        }
                    }
                    "state" -> {
                        // الحالة من الخدمة نفسها: قفل الاستيقاظ والتشغيل
                        // والسرية، مش أرقام مكتوبة في الواجهة.
                        result.success(PlaybackService.lastState)
                    }
                    "stop" -> {
                        try {
                            stopService(Intent(this@MainActivity, PlaybackService::class.java))
                        } catch (_: Throwable) {
                        }
                        result.success(true)
                    }
                    // مشغّل الخدمة (المرحلة ٢): لسه الشاشة مابتناديش على
                    // دول، لكن القناة جاهزة والخدمة بتقدر تشغّل لوحدها.
                    "prepare" -> {
                        val intent = Intent(this@MainActivity, PlaybackService::class.java).apply {
                            action = PlaybackService.ACTION_PREPARE
                            putExtra("url", call.argument<String>("url") ?: "")
                            putExtra("title", call.argument<String>("title") ?: "")
                            putExtra("secret", call.argument<Boolean>("secret") ?: false)
                            putExtra("positionMs", (call.argument<Number>("positionMs") ?: 0).toLong())
                            putExtra("speed", (call.argument<Number>("speed") ?: 1f).toFloat())
                            putExtra("playing", call.argument<Boolean>("playing") ?: true)
                        }
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                startForegroundService(intent)
                            } else {
                                startService(intent)
                            }
                            result.success(true)
                        } catch (t: Throwable) {
                            result.success(false)
                        }
                    }
                    "playerPlay", "playerPause", "playerSeek", "playerSpeed" -> {
                        if (!PlaybackService.isRunning()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val intent = Intent(this@MainActivity, PlaybackService::class.java).apply {
                            action = when (call.method) {
                                "playerPlay" -> PlaybackService.ACTION_PLAY
                                "playerPause" -> PlaybackService.ACTION_PAUSE
                                "playerSeek" -> PlaybackService.ACTION_SEEK
                                else -> PlaybackService.ACTION_SPEED
                            }
                            putExtra("positionMs", (call.argument<Number>("positionMs") ?: 0).toLong())
                            putExtra("speed", (call.argument<Number>("speed") ?: 1f).toFloat())
                        }
                        try {
                            startService(intent)
                            result.success(true)
                        } catch (t: Throwable) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }

        // صورة في صورة: الزرار في المشغّل بينادي على القناة دي.
        pipChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "safi/pip",
        ).apply {
            val controller = PipController(this@MainActivity, this)
            pip = controller
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "supported" -> result.success(controller.supported())
                    "state" -> result.success(controller.isActive())
                    "enter" -> {
                        val width = call.argument<Int>("width") ?: 16
                        val height = call.argument<Int>("height") ?: 9
                        val playing = call.argument<Boolean>("playing") ?: false
                        result.success(controller.enter(width, height, playing))
                    }
                    "update" -> {
                        controller.update(call.argument<Boolean>("playing") ?: false)
                        result.success(null)
                    }
                    // الصورة المصغّرة لوحدها لما المستخدم يخرج: أندرويد ١٢+
                    // بيتصرف بنفسه، والأقدم بيتنادى من onUserLeaveHint.
                    "autoEnter" -> {
                        result.success(
                            controller.setAutoEnter(
                                call.argument<Boolean>("on") ?: false,
                                call.argument<Int>("width") ?: 16,
                                call.argument<Int>("height") ?: 9,
                                call.argument<Boolean>("playing") ?: false,
                            ),
                        )
                    }
                    // الشاشة تفضل صاحية طول ما المشغّل مفتوح: من غير العلم
                    // ده الجهاز بيقفل الشاشة وهو شغّال، وبيوقف الفيديو.
                    "keepScreenOn" -> {
                        val on = call.argument<Boolean>("on") ?: false
                        runOnUiThread {
                            if (on) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            }
                        }
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        // فحص التحديث الدوري في الخلفية: بيتجدول هنا عشان يبقى شغّال من أول
        // فتح، وبيتبعت كل مرة (نفس الرقم = تحديث للمهمة مش تكرار).
        UpdateCheckJob.schedule(this)
        UpdateNotifications.ensureChannel(this)
    }

    /// المستخدم خرج من التطبيق (زرار الهوم): على أندرويد أقل من ١٢ إحنا
    /// اللي بندخل PiP، لأن setAutoEnterEnabled مش موجود.
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        val controller = pip
        if (controller != null && controller.wantsAutoEnter()) {
            controller.enter(16, 9, true)
        }
    }

    /// المستخدم رجع للتطبيق (مثلًا بعد ما سمح بتثبيت التطبيقات): لو فيه نسخة
    /// تحديث مستنية الإذن، التثبيت بيكمّل لوحده من غير ما يدوس تاني.
    override fun onResume() {
        super.onResume()
        vaultLock?.onResume()
        InstallGate.resumeIfReady(this)
    }

    /// التطبيق راح للخلفية فعلاً: الخزنة تتقفل (إلا لو اللي حصل إن شاشة
    /// نظام بنفتحها إحنا: قفل الشاشة، منتقي مجلد، شاشة تثبيت).
    override fun onStop() {
        vaultLock?.onStop()
        super.onStop()
    }

    /// المستخدم دخل أو طلع من نافذة PiP: Flutter بيقرر يوقف ولا يكمّل.
    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: android.content.res.Configuration,
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        pipChannel?.invokeMethod("pipMode", isInPictureInPictureMode)
    }

    override fun onDestroy() {
        pip?.dispose()
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        deliverRoute(route(intent))
        val text = sharedText(intent)
        if (text != null) deliverSharedText(text)
    }

    private fun deliverRoute(route: String?) {
        if (route == null) return
        val channel = routeChannel
        if (channel == null) {
            pendingRoute = route
        } else {
            channel.invokeMethod("route", route)
        }
    }

    private fun deliverSharedText(text: String) {
        val channel = shareChannel
        if (channel == null) {
            pendingSharedText = text
        } else {
            channel.invokeMethod("shared", text)
        }
    }

    /// المسار اللي جه مع الـintent (لو فيه).
    private fun route(intent: Intent?): String? {
        return intent?.getStringExtra(UpdateNotifications.EXTRA_ROUTE)
    }

    private fun sharedText(intent: Intent?): String? {
        if (intent?.action != Intent.ACTION_SEND) return null
        val type = intent.type ?: return null
        if (!type.startsWith("text/")) return null
        return intent.getStringExtra(Intent.EXTRA_TEXT)
    }

    /// بيطلب قفل الشاشة (PIN/بصمة/نمط) قبل ما صفحة الأدمن تفتح.
    ///
    /// الحماية هنا مش كود جوه التطبيق: أي حد بيفتح التطبيق على الجهاز ده
    /// لازم يعدّي قفل الشاشة الأول، وده اللي بيخلي الصفحة لصاحب الجهاز بس.
    private fun confirmAdmin(result: MethodChannel.Result) {
        val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
        if (keyguard == null || !keyguard.isDeviceSecure) {
            // مفيش قفل شاشة على الجهاز: مفيش حاجة نتأكد منها، والصفحة مابتفتحش.
            result.success(false)
            return
        }
        if (pendingAdminResult != null) {
            result.success(false)
            return
        }
        val intent = keyguard.createConfirmDeviceCredentialIntent(
            "\u0635\u0641\u062d\u0629 \u0627\u0644\u0623\u062f\u0645\u0646",
            "\u0623\u0643\u062f \u0625\u0646\u0643 \u0635\u0627\u062d\u0628 \u0627\u0644\u062c\u0647\u0627\u0632",
        )
        if (intent == null) {
            result.success(false)
            return
        }
        pendingAdminResult = result
        try {
            startActivityForResult(intent, adminRequestCode)
        } catch (t: Throwable) {
            pendingAdminResult = null
            result.success(false)
        }
    }

    /// بيفتح منتقي المجلد، وبيرجّع المسار بصيغة المستخدم ("Download/Safi").
    private fun pickFolder(result: MethodChannel.Result) {
        if (pendingFolderResult != null) {
            result.success(null)
            return
        }
        pendingFolderResult = result
        vaultLock?.markExternal()
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                        Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
                )
            }
            startActivityForResult(intent, folderRequestCode)
        } catch (t: Throwable) {
            pendingFolderResult = null
            result.success(null)
        }
    }

    /// قناة مجلد النص: pick / reset / current / write.
    private fun registerTextFolderChannel(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "safi/textfolder")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pick" -> pickTextFolder(result)
                    "reset" -> {
                        SafiTextFolder.setTree(this, null)
                        result.success(true)
                    }
                    "current" -> {
                        val tree = SafiTextFolder.tree(this)
                        result.success(tree?.let { SafiTextFolder.displayPath(it) })
                    }
                    "write" -> {
                        val name = call.argument<String>("name") ?: "safi-transcript.txt"
                        val text = call.argument<String>("text") ?: ""
                        Thread {
                            val map = SafiTextFolder.writeText(this, name, text)
                            runOnUiThread { result.success(map) }
                        }.start()
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun pickTextFolder(result: MethodChannel.Result) {
        if (pendingTextFolderResult != null) {
            result.success(null)
            return
        }
        pendingTextFolderResult = result
        vaultLock?.markExternal()
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                        Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
                )
            }
            startActivityForResult(intent, textFolderRequestCode)
        } catch (t: Throwable) {
            pendingTextFolderResult = null
            result.success(null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (vaultLock?.onActivityResult(requestCode, resultCode) == true) return
        if (requestCode == folderRequestCode) {
            val result = pendingFolderResult
            pendingFolderResult = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                result?.success(null)
                return
            }
            // الصلاحية بتتحفظ، والشجرة بتتخزن: النشر بعد كده بيكتب جوّه
            // المجلد ده فعلًا (SafiFolder.publish).
            SafiFolder.takePermission(this, uri)
            SafiFolder.setTree(this, uri)
            result?.success(SafiFolder.displayPath(uri))
            return
        }
        if (requestCode == textFolderRequestCode) {
            val result = pendingTextFolderResult
            pendingTextFolderResult = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                result?.success(null)
                return
            }
            SafiTextFolder.takePermission(this, uri)
            SafiTextFolder.setTree(this, uri)
            result?.success(SafiTextFolder.displayPath(uri))
            return
        }
        if (requestCode == adminRequestCode) {
            val result = pendingAdminResult
            pendingAdminResult = null
            result?.success(resultCode == Activity.RESULT_OK)
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }
}
