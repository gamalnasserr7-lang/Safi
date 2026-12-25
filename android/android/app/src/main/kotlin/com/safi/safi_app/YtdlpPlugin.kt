package com.safi.safi_app

import android.content.Context
import android.os.Environment
import android.os.Handler
import android.os.Looper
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
            "probe" -> probe(call.argument<String>("url"), result)
            "download" -> download(call, result)
            "cancel" -> cancel(call.argument<String>("jobId"), result)
            "engine" -> engine(result)
            "defaultFolder" -> defaultFolderSafe(result)
            else -> result.notImplemented()
        }
    }

    private fun ensureInit() {
        if (!initialized) {
            YoutubeDL.getInstance().init(context)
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
        val downloads = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
        return File(downloads, "Safi").apply { mkdirs() }
    }

    private fun probe(url: String?, result: MethodChannel.Result) {
        if (url.isNullOrBlank()) {
            result.error("BAD_URL", "الرابط فاضي.", null)
            return
        }
        worker.execute {
            try {
                ensureInit()
                @Suppress("DEPRECATION")
                val info = YoutubeDL.getInstance().getInfo(url)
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
        val url = call.argument<String>("url")
        if (url.isNullOrBlank()) {
            result.error("BAD_URL", "الرابط فاضي.", null)
            return
        }
        val mode = call.argument<String>("mode") ?: "video"
        val height = call.argument<Int>("height")
        val formatId = call.argument<String>("formatId")
        val audioFormat = call.argument<String>("audioFormat") ?: "mp3"
        val audioQuality = call.argument<String>("audioQuality") ?: "192"
        val folderPath = call.argument<String>("folder")
        val folder = if (folderPath.isNullOrBlank()) defaultFolder() else File(folderPath).apply { mkdirs() }

        val jobId = UUID.randomUUID().toString()
        result.success(jobId)

        worker.execute {
            try {
                ensureInit()
                val request = YoutubeDLRequest(url)
                request.addOption("-o", File(folder, "%(title).150B [%(id)s].%(ext)s").absolutePath)
                request.addOption("--no-playlist")
                request.addOption("--newline")
                request.addOption("--windows-filenames")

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
                YoutubeDL.getInstance().execute(request, jobId) { progress, etaInSeconds, _ ->
                    emit(
                        mapOf(
                            "jobId" to jobId,
                            "status" to "downloading",
                            "percent" to progress.toDouble(),
                            "eta" to etaInSeconds,
                        )
                    )
                }
                emit(mapOf("jobId" to jobId, "status" to "done", "percent" to 100.0))
            } catch (error: Throwable) {
                emit(
                    mapOf(
                        "jobId" to jobId,
                        "status" to "error",
                        "message" to (error.message ?: "فشل التنزيل."),
                    )
                )
            }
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
