package com.safi.safi_app

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Environment
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors

/**
 * الجانب الأندرويدي من جسر التنزيل.
 *
 * كل الاستدعاءات بتمر عبر youtubedl-android، اللي بيحزم yt-dlp وPython جوّه الـAPK،
 * فالتنزيل بيشتغل أوفلاين من غير أي سيرفر.
 *
 * الـAPI متحقق منه من الـAAR نفسه (library-0.18.1):
 *   YoutubeDL.getInstance().init(context)
 *   getInfo(url: String): VideoInfo
 *   execute(request, processId, callback: (Float, Long, String) -> Unit): YoutubeDLResponse
 *   destroyProcessById(processId): Boolean
 * وVideoInfo.duration / VideoFormat.height من نوع Int، والحجم اسمه fileSize.
 */
class YtdlpPlugin(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val methodChannel = MethodChannel(messenger, "safi/ytdlp")
    private val eventChannel = EventChannel(messenger, "safi/ytdlp/progress")
    private val mainHandler = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private var events: EventChannel.EventSink? = null
    private var initialized = false

    private companion object {
        /// مجلدات التنزيل المؤقتة الأقدم من كده بتتمسح عند بدء التطبيق.
        const val STAGING_MAX_AGE_MS = 24L * 60 * 60 * 1000
    }

    fun register() {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
        events = sink
    }

    override fun onCancel(arguments: Any?) {
        events = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "probe" -> probe(call, result)
            "download" -> download(call, result)
            "cancel" -> cancel(call.argument<String>("jobId"), result)
            "engine" -> engine(result)
            "engineVersion" -> engineVersion(result)
            "updateEngine" -> updateEngine(result)
            "deviceInfo" -> deviceInfo(result)
            "defaultFolder" -> defaultFolderSafe(result)
            else -> result.notImplemented()
        }
    }

    private fun ensureInit() {
        if (!initialized) {
            YoutubeDL.getInstance().init(context)
            // ffmpeg لازم يتفعّل قبل أي دمج: فوق 720p يوتيوب بيبعت الصورة
            // والصوت ملفين، وyt-dlp بيدمجهم بـffmpeg في آخر التنزيل. من غير
            // السطر ده الدمج بيفشل بعد ما التنزيل يخلص.
            FFmpeg.getInstance().init(context)
            cleanupStaleStaging()
            initialized = true
        }
    }

    /// فحص المحرك: بينفّذ init على ثريد العامل ويرجّع نتيجة مفهومة.
    /// كل حاجة متلفّة في Throwable، فمستحيل الفشل هنا يوصل كاستثناء لـFlutter
    /// أو يقتل العملية.
    private fun engine(result: MethodChannel.Result) {
        worker.execute {
            val payload: Map<String, Any?> = try {
                ensureInit()
                mapOf("ok" to true, "error" to null)
            } catch (t: Throwable) {
                mapOf("ok" to false, "error" to describe(t))
            }
            mainHandler.post { result.success(payload) }
        }
    }

    /// تحديث yt-dlp من داخل التطبيق.
    ///
    /// المكتبة بتنزّل أحدث إصدار مستقر من GitHub وتستبدله جوّه التطبيق، فمش
    /// محتاجين ننزّل APK جديد كل ما يوتيوب يتغير. النداء blocking ومفيش نسبة
    /// تقدّم من المكتبة، فالواجهة بتعرض انتظار غير محدد.
    private fun updateEngine(result: MethodChannel.Result) {
        worker.execute {
            val payload: Map<String, Any?> = try {
                ensureInit()
                val status = YoutubeDL.getInstance()
                    .updateYoutubeDL(context, YoutubeDL.UpdateChannel.STABLE)
                val version = try {
                    YoutubeDL.getInstance().version(context)
                } catch (t: Throwable) {
                    null
                }
                mapOf(
                    "ok" to true,
                    "status" to status?.name,
                    "version" to version,
                    "error" to null,
                )
            } catch (t: Throwable) {
                mapOf(
                    "ok" to false,
                    "status" to null,
                    "version" to null,
                    "error" to describe(t),
                )
            }
            mainHandler.post { result.success(payload) }
        }
    }

    private fun engineVersion(result: MethodChannel.Result) {
        worker.execute {
            val version = try {
                ensureInit()
                YoutubeDL.getInstance().version(context)
            } catch (t: Throwable) {
                null
            }
            mainHandler.post { result.success(mapOf("version" to version)) }
        }
    }

    /// معلومة الجهاز اللي بتتحط في تقرير الخطأ: الموديل وإصدار أندرويد وبس.
    private fun deviceInfo(result: MethodChannel.Result) {
        val model = "${Build.MANUFACTURER} ${Build.MODEL}".trim()
        result.success(
            mapOf(
                "model" to model,
                "android" to Build.VERSION.RELEASE,
                "sdk" to Build.VERSION.SDK_INT,
            )
        )
    }

    private fun describe(t: Throwable): String {
        val name = t.javaClass.simpleName.ifBlank { t.javaClass.name }
        val message = t.message?.takeIf { it.isNotBlank() } ?: "بدون تفاصيل"
        return "$name: $message"
    }

    private fun defaultFolderSafe(result: MethodChannel.Result) {
        try {
            result.success(defaultFolder().absolutePath)
        } catch (t: Throwable) {
            result.success("Download/Safi")
        }
    }

    private fun defaultFolder(): File {
        // المكان اللي الملفات بتظهر فيه فعليًا بعد النقل (MediaStore).
        val movies = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES)
        return File(movies, "Safi").apply { mkdirs() }
    }

    private fun probe(call: MethodCall, result: MethodChannel.Result) {
        val target = try {
            UrlValidator.check(call.argument<String>("url"))
        } catch (error: IllegalArgumentException) {
            result.error("BAD_URL", error.message, null)
            return
        }
        // حجب المواقع بيحصل قبل أي اتصال بالشبكة، مش بعد ما المحرك يبدأ.
        val blockSites = call.argument<Boolean>("blockSites") ?: true
        if (blockSites) {
            val blocked = BlockedSources.blockedDomain(target)
            if (blocked != null) {
                result.error("BLOCKED_SOURCE", BlockedSources.REFUSAL_MESSAGE, blocked)
                return
            }
        }
        worker.execute {
            try {
                ensureInit()
                @Suppress("DEPRECATION")
                val info = YoutubeDL.getInstance().getInfo(target)
                val payload = mapOf(
                    "title" to (info.title ?: "بدون عنوان"),
                    "uploader" to (info.uploader ?: ""),
                    "source" to (info.extractor ?: ""),
                    "durationSeconds" to info.duration,
                    "thumbnailUrl" to info.thumbnail,
                    "formats" to buildFormats(info),
                )
                mainHandler.post { result.success(payload) }
            } catch (error: Throwable) {
                // Throwable وليس Exception: لو مكتبة المحرك الأصلية فشلت في التحميل
                // بيطلع UnsatisfiedLinkError وهو Error مش Exception، وكان بيقفل التطبيق.
                mainHandler.post {
                    result.error(
                        "PROBE_FAILED",
                        "${error.javaClass.simpleName}: ${error.message ?: "تعذّر قراءة الرابط."}",
                        null,
                    )
                }
            }
        }
    }

    /**
     * يبني قائمة الجودات اللي الواجهة بتعرضها: فيديو حسب الارتفاع، وصوت ثابت.
     * الأرقام تقديرية لما الموقع مايدّيش حجم الملف.
     */
    private fun buildFormats(info: com.yausername.youtubedl_android.mapper.VideoInfo): List<Map<String, Any?>> {
        val formats = mutableListOf<Map<String, Any?>>()
        val audio = listOf(
            Triple("MP3 320", "320", 320_000),
            Triple("MP3 192", "192", 192_000),
            Triple("MP3 128", "128", 128_000),
        )
        val duration = info.duration.toDouble()
        for ((label, quality, kbps) in audio) {
            formats.add(
                mapOf(
                    "id" to "mp3-$quality",
                    "label" to label,
                    "sub" to "صوت",
                    "kind" to "audio",
                    "sizeBytes" to if (duration > 0) ((kbps / 8) * duration).toLong() else null,
                    "audioFormat" to "mp3",
                    "audioQuality" to quality,
                )
            )
        }
        formats.add(
            mapOf(
                "id" to "m4a",
                "label" to "M4A",
                "sub" to "بدون تحويل",
                "kind" to "audio",
                "audioFormat" to "m4a",
                "audioQuality" to "0",
            )
        )

        val heights = info.formats
            ?.map { it.height }
            ?.filter { it > 0 }
            ?.distinct()
            ?.sortedDescending()
            ?: emptyList()

        for (height in heights.take(8)) {
            val best = info.formats
                ?.filter { it.height in 1..height }
                ?.maxByOrNull { it.height }
            val size = best?.fileSize
            formats.add(
                mapOf(
                    "id" to height.toString(),
                    "label" to "${height}p",
                    "sub" to (best?.formatNote ?: "MP4"),
                    "kind" to "video",
                    "height" to height,
                    "sizeBytes" to if (size != null && size > 0) size else null,
                )
            )
        }
        return formats
    }

    private fun download(call: MethodCall, result: MethodChannel.Result) {
        val target = try {
            UrlValidator.check(call.argument<String>("url"))
        } catch (error: IllegalArgumentException) {
            result.error("BAD_URL", error.message, null)
            return
        }
        val blockSites = call.argument<Boolean>("blockSites") ?: true
        if (blockSites) {
            val blocked = BlockedSources.blockedDomain(target)
            if (blocked != null) {
                result.error("BLOCKED_SOURCE", BlockedSources.REFUSAL_MESSAGE, blocked)
                return
            }
        }
        val wifiOnly = call.argument<Boolean>("wifiOnly") ?: false
        val networkProblem = networkProblem(wifiOnly)
        if (networkProblem != null) {
            result.error("NO_NETWORK", networkProblem, null)
            return
        }
        val mode = call.argument<String>("mode") ?: "video"
        val height = call.argument<Int>("height")
        val formatId = call.argument<String>("formatId")
        val audioFormat = call.argument<String>("audioFormat") ?: "mp3"
        val audioQuality = call.argument<String>("audioQuality") ?: "192"
        val isAudio = mode == "audio"

        // بننزّل في مساحة التطبيق الأول (مضمونة على كل النسخ)، وبعد ما يخلص
        // بننقله لـMediaStore عشان يبان في الجاليري أو تطبيق الموسيقى.
        val staging = File(stagingRoot(), System.currentTimeMillis().toString())
        staging.mkdirs()

        val jobId = UUID.randomUUID().toString()
        result.success(jobId)

        // إشعار التقدّم محتاج صلاحية على أندرويد 13+، ومن غيرها التنزيل شغّال
        // بس من غير إشعار. بنطلبها مرة واحدة وقت أول تنزيل.
        requestNotificationPermission()

        // خدمة أمامية: التنزيل بيكمّل والشاشة مقفولة.
        DownloadService.start(context, jobId)

        worker.execute {
            try {
                ensureInit()
                val request = YoutubeDLRequest(target)
                request.addOption("-o", File(staging, "%(title).150B [%(id)s].%(ext)s").absolutePath)
                request.addOption("--no-playlist")
                request.addOption("--newline")
                request.addOption("--windows-filenames")
                // "--" بيقفل قراءة الأوبشنز، فأي حاجة بعدها رابط وخلاص. حتى لو
                // الرابط بدأ بشرطة مش هيتقرأ كـflag. (buildCommand بيحط
                // الأوبشنز الأول وبعدها الروابط، فالترتيب هنا صح.)
                request.addOption("--")

                if (mode == "audio") {
                    request.addOption("-x")
                    request.addOption("--audio-format", audioFormat)
                    request.addOption("--audio-quality", if (audioFormat == "mp3") "${audioQuality}K" else "0")
                } else {
                    val selector = when {
                        !formatId.isNullOrBlank() -> formatId
                        height != null -> "bv*[height<=$height]+ba/b[height<=$height]/b"
                        else -> "bv*+ba/b"
                    }
                    request.addOption("-f", selector)
                    request.addOption("--merge-output-format", "mp4")
                }

                // Function3: (progress: Float, etaInSeconds: Long, line: String).
                var lastNotified = -1
                YoutubeDL.getInstance().execute(request, jobId) { progress, etaInSeconds, _ ->
                    emit(
                        mapOf(
                            "jobId" to jobId,
                            "status" to "downloading",
                            "percent" to progress.toDouble(),
                            "eta" to etaInSeconds,
                        )
                    )
                    val percent = progress.toInt().coerceIn(0, 100)
                    if (percent != lastNotified && percent % 2 == 0) {
                        lastNotified = percent
                        DownloadService.update(context, jobId, percent)
                    }
                }

                // ننقل كل ملف نزلناه للمكان العام، ونرجّع مساره النهائي.
                val published = mutableListOf<String>()
                staging.listFiles()?.forEach { file ->
                    if (file.isFile && !file.name.endsWith(".part") && !file.name.endsWith(".ytdl")) {
                        published.add(MediaStoreSaver.publish(context, file, isAudio))
                    }
                }

                emit(
                    mapOf(
                        "jobId" to jobId,
                        "status" to "done",
                        "percent" to 100.0,
                        "files" to published,
                    )
                )
            } catch (error: Throwable) {
                emit(
                    mapOf(
                        "jobId" to jobId,
                        "status" to "error",
                        "message" to (error.message ?: "فشل التنزيل."),
                    )
                )
            } finally {
                DownloadService.stop(context)
                try {
                    staging.deleteRecursively()
                } catch (t: Throwable) {
                    // ملفات مؤقتة، مش مشكلة لو فضلت.
                }
            }
        }
    }

    /// المكان اللي التنزيلات بتتجمّع فيه قبل النقل لـMediaStore.
    private fun stagingRoot(): File =
        File(context.getExternalFilesDir(null) ?: context.filesDir, "staging")

    /// بيمسح مجلدات staging الأقدم من ٢٤ ساعة عند بدء التطبيق.
    ///
    /// لو التطبيق اتقفل أو أندرويد قتله وهو بينزّل، المجلد المؤقت بيفضل على
    /// الجهاز للأبد. من غير التنظيف ده الملفات الناقصة بتتراكم وتاكل مساحة.
    private fun cleanupStaleStaging() {
        try {
            val cutoff = System.currentTimeMillis() - STAGING_MAX_AGE_MS
            stagingRoot().listFiles()?.forEach { entry ->
                try {
                    if (entry.isDirectory && entry.lastModified() < cutoff) entry.deleteRecursively()
                } catch (t: Throwable) {
                    // مجلد بيتكتب فيه دلوقتي: بنسيبه للمرة الجاية.
                }
            }
        } catch (t: Throwable) {
            // التنظيف كماليات، ومينفعش يوقف التطبيق.
        }
    }

    /// فحص الشبكة قبل التنزيل. بيرجّع سبب عربي أو null لو الوضع سليم.
    ///
    /// «تنزيل على Wi-Fi فقط» إعداد في الواجهة، لكن الفحص هنا لأن ده المكان
    /// اللي العملية بتبدأ منه فعلًا.
    private fun networkProblem(wifiOnly: Boolean): String? {
        val manager = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            ?: return null
        val network = manager.activeNetwork
            ?: return "مفيش نت دلوقتي. وصّل الجهاز بالشبكة وجرّب تاني."
        val capabilities = manager.getNetworkCapabilities(network)
            ?: return "مفيش نت دلوقتي. وصّل الجهاز بالشبكة وجرّب تاني."
        if (!capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)) {
            return "الشبكة اللي متوصّلة مالهاش نت."
        }
        if (wifiOnly && !capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
            return "إعداد «تنزيل على Wi-Fi فقط» شغّال، والجهاز مش متوصّل بـWi-Fi."
        }
        return null
    }

    private fun requestNotificationPermission() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        try {
            val activity = context as? Activity ?: return
            val granted = context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
            if (!granted) {
                activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 9911)
            }
        } catch (t: Throwable) {
            // الصلاحية كماليات: التنزيل بيكمّل من غيرها.
        }
    }

    private fun cancel(jobId: String?, result: MethodChannel.Result) {
        if (jobId.isNullOrBlank()) {
            result.error("BAD_JOB", "رقم العملية فاضي.", null)
            return
        }
        try {
            YoutubeDL.getInstance().destroyProcessById(jobId)
            result.success(null)
        } catch (error: Throwable) {
            result.error("CANCEL_FAILED", error.message, null)
        }
    }

    private fun emit(payload: Map<String, Any?>) {
        mainHandler.post { events?.success(payload) }
    }
}
