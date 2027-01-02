package com.safi.safi_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.os.Build
import android.os.IBinder
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.atomic.AtomicBoolean

/**
 * حالة تنزيل نسخة التحديث.
 *
 * الخدمة بتكتب فيها، والـplugin بيقراها لما الواجهة تسأل عن التقدّم. كائن واحد
 * مشترك أسهل من قناة أحداث: الواجهة بتسأل كل نص ثانية، والقراءة رخيصة.
 */
object UpdateProgress {
    const val IDLE = "idle"
    const val DOWNLOADING = "downloading"
    const val INSTALLING = "installing"
    const val PERMISSION = "permission"
    const val DONE = "done"
    const val FAILED = "failed"

    @Volatile
    var phase: String = IDLE

    @Volatile
    var downloaded: Long = 0

    @Volatile
    var total: Long = 0

    @Volatile
    var error: String? = null

    @Synchronized
    fun begin() {
        phase = DOWNLOADING
        downloaded = 0
        total = 0
        error = null
    }

    @Synchronized
    fun finish(next: String, message: String? = null) {
        phase = next
        error = message
    }

    @Synchronized
    fun reset() {
        phase = IDLE
        downloaded = 0
        total = 0
        error = null
    }
}

/**
 * خدمة أمامية صغيرة بتنزّل نسخة التحديث.
 *
 * سبب وجودها: تنزيل الـAPK كان شغّال على ثريد جوه التطبيق، فأول ما المستخدم
 * يخرج من التطبيق أو يقفل الشاشة النظام ممكن يقتل العملية والتنزيل يضيع من
 * غير ما حد يعرف. هنا التنزيل بيكمّل في خدمة أمامية، والإشعار بيوري النسبة
 * زي أي تنزيل عادي، ولما يخلص بنسلّم الملف لـInstallGate زي الأول بالظبط.
 */
class UpdateDownloadService : Service() {

    companion object {
        private const val CHANNEL_ID = "safi_update"
        private const val NOTIFICATION_ID = 4712

        private const val ACTION_START = "safi.update.START"
        private const val ACTION_CANCEL = "safi.update.CANCEL"
        private const val EXTRA_URL = "url"
        private const val EXTRA_SIZE = "expectedSize"

        /// عدد المحاولات: أول مرة + محاولتين تلقائي بعد فشل التحقق.
        private const val MAX_ATTEMPTS = 3

        private val cancelled = AtomicBoolean(false)

        /** آخر نسبة اتبعتت للإشعار، عشان مانعملش notify مع كل بلوك. */
        private var lastPercent = -1
        private var lastNotifyAt = 0L

        /** رقم المحاولة الحالية، بيظهر في الإشعار لو فيه إعادة محاولة. */
        private var attemptNumber = 1

        /** فيه تنزيل شغّال دلوقتي؟ تنزيل تاني في نفس الوقت بيفسد الملف. */
        @Volatile
        private var running = false

        /** مسار النسخة المنزّلة، في مكان واحد بدل ما يتكرر في كل مكان. */
        private fun targetFile(context: Context): File =
            File(File(context.cacheDir, "updates"), "safi-update.apk")

        /// نسخة نزلت قبل كده وحجمها مطابق للمعلن من GitHub: بتتثبّت على طول
        /// بدل ما تتنزّل تاني.
        private fun cachedApk(context: Context, expected: Long): File? {
            val file = targetFile(context)
            if (!file.exists() || file.length() < 1_000_000L) return null
            if (expected > 0 && file.length() != expected) return null
            return file
        }

        /**
         * يثبّت النسخة المنزّلة من غير أي تنزيل.
         *
         * بيرجّع نفس رموز UpdateInstaller: installing / permission / failed،
         * وزود "missing" لو مفيش ملف.
         */
        fun installCached(context: Context): String {
            val file = targetFile(context)
            if (!file.exists() || file.length() < 1_000_000L) return "missing"
            val status = UpdateInstaller.install(context, file.absolutePath)
            UpdateProgress.finish(
                when (status) {
                    "permission" -> UpdateProgress.PERMISSION
                    "installing" -> UpdateProgress.INSTALLING
                    else -> UpdateProgress.FAILED
                },
                if (status == "failed") "مقدرتش أفتح شاشة التثبيت." else null,
            )
            return status
        }

        fun start(context: Context, url: String, expectedSize: Long) {
            // تنزيل شغّال بالفعل؟ الطلب الجديد بيتجاهل بدل ما يفتح تنزيل
            // تاني على نفس الملف (اللي كان بيخلي الاتنين يفشلوا).
            if (running) return
            // النسخة موجودة ومطابقة؟ مفيش سبب ننزّلها تاني: بنثبّتها.
            val cached = cachedApk(context, expectedSize)
            if (cached != null) {
                installCached(context)
                return
            }
            running = true
            UpdateProgress.begin()
            cancelled.set(false)
            val intent = Intent(context, UpdateDownloadService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_URL, url)
                putExtra(EXTRA_SIZE, expectedSize)
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (t: Throwable) {
                running = false
                UpdateProgress.finish(UpdateProgress.FAILED, "النظام رفض يبدأ التنزيل في الخلفية.")
            }
        }

        fun cancel(context: Context) {
            cancelled.set(true)
            running = false
            try {
                context.startService(
                    Intent(context, UpdateDownloadService::class.java).apply { action = ACTION_CANCEL }
                )
            } catch (t: Throwable) {
                // لو الخدمة مش شغالة أصلًا، مفيش حاجة تتلغي.
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "تحديث التطبيق",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "تقدّم تنزيل نسخة التحديث"
                setShowBadge(false)
            }
            try {
                getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
            } catch (t: Throwable) {
                // القناة موجودة من قبل.
            }
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START -> {
                val url = intent.getStringExtra(EXTRA_URL)
                if (url.isNullOrBlank()) {
                    UpdateProgress.finish(UpdateProgress.FAILED, "مفيش رابط للنسخة.")
                    stopSelf()
                    return START_NOT_STICKY
                }
                // لازم startForeground فورًا بعد startForegroundService، وإلا
                // النظام بيرمي استثناء وبيقتل الخدمة.
                val expected = intent.getLongExtra(EXTRA_SIZE, 0L)
                // نفس اللي DownloadService بيعمله: النظام ممكن يرفض الخدمة
                // الأمامية (تطبيق في الخلفية، أو نوع dataSync ممنوع في الحالة
                // دي). من غير الـtry ده الاستثناء بيقتل العملية كلها، والتطبيق
                // بيقفل لوحده.
                val foreground = try {
                    startForeground(NOTIFICATION_ID, build(0, 0, 0))
                    true
                } catch (t: Throwable) {
                    UpdateProgress.finish(UpdateProgress.FAILED, "النظام رفض تنزيل التحديث في الخلفية.")
                    false
                }
                if (!foreground) {
                    finish()
                    return START_NOT_STICKY
                }
                Thread { download(url, expected) }.start()
            }
            ACTION_CANCEL -> {
                cancelled.set(true)
                UpdateProgress.finish(UpdateProgress.FAILED, "اتلغى التنزيل.")
                finish()
            }
        }
        return START_NOT_STICKY
    }

    /// بينزّل النسخة، ويتأكد إنها كاملة وسليمة، ويعيد المحاولة لوحدها.
    ///
    /// المشكلة اللي الدالة دي بتقفلها: تنزيل بيتقطع في النص، الملف بيبقى ناقص،
    /// وأندرويد بيقول «الحزمة غير صالحة» من غير ما حد يفهم السبب. فالتحقق هنا
    /// مش رفاهية: الحجم لازم يطابق حجم الـasset من GitHub، والملف لازم يتقرأ
    /// كحزمة صالحة، وشهادته لازم تكون نفس شهادة التطبيق المثبّت. لو أي شرط
    /// فشل، الملف بيتحذف والمحاولة بتتكرر، ومفيش رسالة خام من أندرويد بتوصل
    /// للمستخدم.
    private fun download(url: String, expected: Long) {
        var message = "النسخة اللي نزلت مش كاملة. جرّب تنزّلها تاني."
        for (attempt in 1..MAX_ATTEMPTS) {
            if (cancelled.get()) {
                UpdateProgress.finish(UpdateProgress.FAILED, "اتلغى التنزيل.")
                finish()
                return
            }
            attemptNumber = attempt
            var target: File? = null
            try {
                target = fetch(url, attempt)
                val problem = verify(target, expected)
                if (problem == null) {
                    val status = UpdateInstaller.install(this, target.absolutePath)
                    val phase = when (status) {
                        "permission" -> UpdateProgress.PERMISSION
                        "installing" -> UpdateProgress.INSTALLING
                        else -> UpdateProgress.FAILED
                    }
                    UpdateProgress.finish(
                        phase,
                        if (status == "failed") "مقدرتش أفتح شاشة التثبيت." else null,
                    )
                    finish()
                    return
                }
                message = problem
                target.delete()
            } catch (t: Throwable) {
                message = "النسخة اللي نزلت مش كاملة. جرّب تنزّلها تاني."
                try {
                    target?.delete()
                } catch (ignored: Throwable) {
                    // الملف مش موجود أصلًا.
                }
            }
            if (attempt < MAX_ATTEMPTS) {
                UpdateProgress.downloaded = 0
                UpdateProgress.phase = UpdateProgress.DOWNLOADING
                notifyProgress(0, UpdateProgress.total)
                try {
                    Thread.sleep(800)
                } catch (ignored: InterruptedException) {
                    // هنكمّل المحاولة الجاية على طول.
                }
            }
        }
        UpdateProgress.finish(UpdateProgress.FAILED, message)
        finish()
    }

    /// تنزيل واحد من غير تحقق. بيرجّع الملف اللي نزل.
    private fun fetch(url: String, attempt: Int): File {
        val dir = File(cacheDir, "updates").apply { mkdirs() }
        val target = File(dir, "safi-update.apk")
        if (target.exists()) target.delete()
        val connection = (URL(url).openConnection() as HttpURLConnection).apply {
            connectTimeout = 20_000
            readTimeout = 60_000
            instanceFollowRedirects = true
            requestMethod = "GET"
        }
        val length = connection.contentLengthLong
        UpdateProgress.total = if (length > 0) length else 0
        UpdateProgress.downloaded = 0
        UpdateProgress.phase = UpdateProgress.DOWNLOADING
        connection.inputStream.use { input ->
            target.outputStream().use { output ->
                val buffer = ByteArray(64 * 1024)
                var done = 0L
                while (true) {
                    if (cancelled.get()) throw IllegalStateException("cancelled")
                    val read = input.read(buffer)
                    if (read <= 0) break
                    output.write(buffer, 0, read)
                    done += read
                    UpdateProgress.downloaded = done
                    notifyProgress(done, UpdateProgress.total)
                }
            }
        }
        connection.disconnect()
        return target
    }

    /**
     * التحقق قبل التثبيت. بترجّع رسالة عربية لو فيه مشكلة، أو null لو كله تمام.
     *
     * الشروط: الحجم زي ما GitHub قاله، الملف بيتقرأ كحزمة، اسم الحزمة هو نفسه،
     * والشهادة هي نفس شهادة النسخة المثبّتة (يعني ملف مش متعدّل).
     */
    private fun verify(path: File, expected: Long): String? {
        if (!path.exists()) return "النسخة اللي نزلت مش كاملة. جرّب تنزّلها تاني."
        if (path.length() < 1_000_000L) return "النسخة اللي نزلت مش كاملة. جرّب تنزّلها تاني."
        if (expected > 0 && path.length() != expected) {
            return "النسخة اللي نزلت مش كاملة. جرّب تنزّلها تاني."
        }
        val manager = packageManager
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            @Suppress("DEPRECATION")
            PackageManager.GET_SIGNATURES
        }
        val archive = try {
            manager.getPackageArchiveInfo(path.absolutePath, flags)
        } catch (t: Throwable) {
            null
        } ?: return "النسخة اللي نزلت مش سليمة. جرّب تنزّلها تاني."
        if (archive.packageName != packageName) {
            return "النسخة اللي نزلت مش بتاعة التطبيق ده."
        }
        val archiveCerts = certificates(archive)
            ?: return "النسخة اللي نزلت مش سليمة. جرّب تنزّلها تاني."
        val installed = try {
            manager.getPackageInfo(packageName, flags)
        } catch (t: Throwable) {
            null
        } ?: return null
        val installedCerts = certificates(installed) ?: return null
        val same = archiveCerts.isNotEmpty() &&
            installedCerts.isNotEmpty() &&
            archiveCerts[0].contentEquals(installedCerts[0])
        return if (same) null else "النسخة اللي نزلت مش من نفس المصدر. مش هثبتها."
    }

    private fun certificates(info: PackageInfo): List<ByteArray>? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val signing = info.signingInfo ?: return null
            val signers = if (signing.hasMultipleSigners()) {
                signing.apkContentsSigners
            } else {
                signing.signingCertificateHistory
            }
            return signers?.map { it.toByteArray() }
        }
        @Suppress("DEPRECATION")
        val signatures = info.signatures ?: return null
        return signatures.map { it.toByteArray() }
    }

    /** الإشعار بياخد تحديث كل ~٤٠٠ مللي أو كل نسبة جديدة، مش مع كل بلوك. */
    private fun notifyProgress(done: Long, total: Long) {
        val percent = if (total > 0) ((done * 100) / total).toInt().coerceIn(0, 100) else 0
        val now = System.currentTimeMillis()
        if (percent == lastPercent && now - lastNotifyAt < 400) return
        lastPercent = percent
        lastNotifyAt = now
        try {
            getSystemService(NotificationManager::class.java)?.notify(
                NOTIFICATION_ID,
                build(percent, done, total),
            )
        } catch (t: Throwable) {
            // الإشعار مش أساسي للتنزيل.
        }
    }

    private fun build(percent: Int, done: Long, total: Long): Notification {
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val cancelIntent = PendingIntent.getService(
            this,
            1,
            Intent(this, UpdateDownloadService::class.java).apply { action = ACTION_CANCEL },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val sizes = if (total > 0) " · ${megabytes(done)} من ${megabytes(total)}" else ""
        val retry = if (attemptNumber > 1) " · محاولة $attemptNumber من $MAX_ATTEMPTS" else ""
        builder
            .setContentTitle("Safi — بيتنزّل التحديث")
            .setContentText("$percent%$sizes$retry")
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentIntent(open)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .setProgress(100, percent, total <= 0)
        if (percent < 100) {
            @Suppress("DEPRECATION")
            builder.addAction(
                Notification.Action.Builder(
                    android.R.drawable.ic_menu_close_clear_cancel,
                    "إلغاء",
                    cancelIntent,
                ).build()
            )
        }
        return builder.build()
    }

    private fun megabytes(bytes: Long): String {
        val mb = bytes / (1024.0 * 1024.0)
        return String.format("%.1f م.ب", mb)
    }

    private fun finish() {
        running = false
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (t: Throwable) {
            // تجاهل
        }
        lastPercent = -1
        lastNotifyAt = 0L
        stopSelf()
    }
}
