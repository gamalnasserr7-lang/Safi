package com.safi.safi_app

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/**
 * فحص التحديث في الخلفية.
 *
 * الفحص اللي في الواجهة بيشتغل والتطبيق مفتوح بس، فالإشعار ماكانش هييجي
 * أبدًا والتطبيق مقفول. هنا JobScheduler بيفحص كل ٦ ساعات من غير أي مكتبة
 * جديدة، وبيكمّل بعد إعادة تشغيل الجهاز (setPersisted + مستقبل الإقلاع).
 *
 * الفحص كل ١٥ دقيقة: ده أقل تكرار بيقبله JobScheduler (JobInfo.MIN_PERIODIC_INTERVAL_MILLIS
 * = ١٥ دقيقة، وهو نفس الحد في WorkManager). أي حاجة أسرع محتاجة AlarmManager
 * دقيق أو خدمة في المقدمة أو سيرفر يبعت، وكلهم مش مناسبين هنا.
 *
 * عشان التكرار ده ماياكلش سقف GitHub (٦٠ طلب في الساعة للـIP الواحد)، الطلب
 * بيستخدم ETag: أول مرة بناخد الرد كامل، وبعد كده بنبعت If-None-Match، وGitHub
 * بيرد ٣٠٤، والردود دي مش بتتحسب في السقف أصلًا. أول طلب بعد كل نشر هو الوحيد
 * اللي بيتحسب.
 */
class UpdateCheckJob : JobService() {

    override fun onStartJob(params: JobParameters?): Boolean {
        Thread {
            try {
                check(this)
            } catch (t: Throwable) {
                // فحص فاشل مالوش لازمة يزعج حد.
            }
            jobFinished(params, false)
        }.start()
        return true
    }

    override fun onStopJob(params: JobParameters?): Boolean = false

    companion object {
        private const val JOB_ID = 7411
        /// فحص أول واحد بعد التثبيت أو التحديث: مهمة منفصلة بتتنفّذ مرة واحدة.
        private const val FIRST_JOB_ID = 7412
        /// أقل تكرار بيقبله أندرويد للمهام الدورية.
        private const val INTERVAL_MS = 15L * 60L * 1000L
        private const val RELEASES =
            "https://api.github.com/repos/gamalnasserr7-lang/Safi/releases/latest"
        private const val PREFS = "safi_updates"
        private const val KEY_NOTIFIED = "notified_version"
        private const val KEY_ETAG = "release_etag"

        private val versionPattern = Regex("versionCode:\\s*(\\d+)")

        /** بيتنادى عند كل فتح للتطبيق: إعادة الجدولة بنفس الرقم بتحدّث المهمة مش بتكرّرها. */
        fun schedule(context: Context) {
            try {
                val builder = JobInfo.Builder(
                    JOB_ID,
                    ComponentName(context, UpdateCheckJob::class.java),
                )
                // مدة + مرونة: المرونة بتخلي النظام يجمّع الفحوص مع بعضها بدل ما
                // يصحّي الجهاز كل ربع ساعة بالظبط، فالنتيجة إن الإشعار ممكن
                // يتأخر دقايق قليلة. (الصيغة دي من API 24، وأقل إصدار عندنا 24.)
                builder.setPeriodic(INTERVAL_MS, JobInfo.getMinFlexMillis())
                val job = builder
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setPersisted(true)
                    .build()
                val scheduler = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
                scheduler.schedule(job)
            } catch (t: Throwable) {
                // بعض الأجهزة بترفض setPersisted: الفحص في الواجهة بيفضل شغّال.
            }
        }

        /**
         * فحص واحد بعد شوية: بيتنادى أول ما التطبيق يتثبّت أو يتحدّث.
         *
         * من غير كده الجهاز اللي لسه متثبّت بيستنى دورة كاملة (١٥ دقيقة) قبل
         * ما يعرف إن فيه نسخة جديدة، وده بالظبط الوقت اللي المستخدم بيفتح فيه
         * التطبيق أول مرة.
         */
        fun scheduleFirstCheck(context: Context, delayMs: Long = 0L) {
            try {
                val builder = JobInfo.Builder(
                    FIRST_JOB_ID,
                    ComponentName(context, UpdateCheckJob::class.java),
                ).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                if (delayMs > 0L) {
                    builder.setMinimumLatency(delayMs)
                } else {
                    builder.setOverrideDeadline(0)
                }
                val scheduler = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
                scheduler.schedule(builder.build())
            } catch (t: Throwable) {
                // مهمة اختيارية: الفحص الدوري بيلحقها.
            }
        }

        /** فحص واحد: بيقارن رقم الإصدار اللي في صفحة الإصدارات بالمثبّت. */
        fun check(context: Context) {
            if (!UpdateNotifications.canPost(context)) return
            val remote = versionCodeIn(fetch(context)) ?: return
            val current = installedVersionCode(context)
            if (remote <= current) {
                UpdateNotifications.clear(context)
                return
            }
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            // إشعار واحد لكل إصدار: الفحص بيلف كل ٦ ساعات، ومش عايزين إشعار
            // جديد كل مرة لنفس النسخة.
            if (prefs.getInt(KEY_NOTIFIED, 0) == remote) return
            prefs.edit().putInt(KEY_NOTIFIED, remote).apply()
            UpdateNotifications.showAvailable(context, remote)
        }

        private fun fetch(context: Context): String? {
            var connection: HttpURLConnection? = null
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            return try {
                connection = (URL(RELEASES).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 15_000
                    readTimeout = 20_000
                    setRequestProperty("Accept", "application/vnd.github+json")
                    setRequestProperty("User-Agent", "Safi-Android")
                    // الطلب الشرطي: لو مفيش جديد، GitHub بيرد ٣٠٤، والردود دي
                    // مش بتتحسب في سقف الطلبات. ده اللي بيخلي الفحص كل ربع
                    // ساعة آمن من غير توكن.
                    prefs.getString(KEY_ETAG, null)?.let { setRequestProperty("If-None-Match", it) }
                }
                val code = connection.responseCode
                if (code == HttpURLConnection.HTTP_NOT_MODIFIED) return null
                if (code != 200) return null
                connection.getHeaderField("ETag")?.let { tag ->
                    prefs.edit().putString(KEY_ETAG, tag).apply()
                }
                connection.inputStream.bufferedReader().use { it.readText() }
            } catch (t: Throwable) {
                null
            } finally {
                try {
                    connection?.disconnect()
                } catch (ignored: Throwable) {
                    // مفيش اتصال أصلًا.
                }
            }
        }

        private fun versionCodeIn(raw: String?): Int? {
            if (raw.isNullOrBlank()) return null
            return try {
                val body = JSONObject(raw).optString("body", "")
                versionPattern.find(body)?.groupValues?.get(1)?.toIntOrNull()
            } catch (t: Throwable) {
                null
            }
        }

        private fun installedVersionCode(context: Context): Int {
            return try {
                val info = context.packageManager.getPackageInfo(context.packageName, 0)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    info.longVersionCode.toInt()
                } else {
                    @Suppress("DEPRECATION")
                    info.versionCode
                }
            } catch (t: Throwable) {
                0
            }
        }
    }
}

/**
 * بعد إعادة تشغيل الجهاز المهمة بتضيع، فبنجدولها تاني.
 *
 * ونفس المستقبل بياخد إشعار «التطبيق اتحدّث» (ACTION_MY_PACKAGE_REPLACED)،
 * فبنجدول فحص فوري: الجهاز اللي لسه متثبّت يعرف بالنسخة الجديدة على طول بدل
 * ما يستنى أول دورة.
 */
class UpdateBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context?, intent: Intent?) {
        if (context == null) return
        when (intent?.action) {
            Intent.ACTION_BOOT_COMPLETED -> UpdateCheckJob.schedule(context)
            Intent.ACTION_MY_PACKAGE_REPLACED -> {
                UpdateCheckJob.schedule(context)
                UpdateCheckJob.scheduleFirstCheck(context)
            }
        }
    }
}
