package com.safi.safi_app

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.os.Environment
import android.os.StatFs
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
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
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

    /// التنزيلات بتشتغل على pool حقيقي.
    ///
    /// الطابور في الواجهة بيسمح بحد أقصى ٣ تنزيلات في نفس الوقت، ولو كلهم
    /// على ثريد واحد الرقم ده مالوش معنى: كل عملية بتنزّل في عملية yt-dlp
    /// لوحدها، فمفيش سبب يخلّيهم يستنوا بعض. البحث ليه ثريد لوحده أصلًا.
    private val downloadPool = Executors.newFixedThreadPool(MAX_PARALLEL_DOWNLOADS)

    /// ثريد تاني للبحث.
    ///
    /// البحث والـprobe والتنزيل كلهم على نفس المكتبة، ولو استخدموا نفس الثريد
    /// البحث هيقف مستني تنزيل شغّال. الفصل ده بيخلي البحث يرجّع على طول.
    private val searchWorker = Executors.newSingleThreadExecutor()
    private var events: EventChannel.EventSink? = null

    /// نتيجة آخر فحص (probe) للنص اللي في التقرير التشخيصي.
    @Volatile
    private var lastProbeReport: String = ""
    private var initialized = false

    /// العمليات الشغّالة دلوقتي. الخدمة الأمامية بتفضل عايشة طول ما فيها واحدة،
    /// وبعد آخر واحدة بتتقفل.
    private val activeJobs = java.util.Collections.synchronizedSet(mutableSetOf<String>())

    /// العمليات اللي وقفها المستخدم، وسبب الوقفة: "paused" أو "cancelled".
    ///
    /// محتاجينها عشان نعرف نفرّق بين الفشل الحقيقي ووقف المستخدم، ونعرف
    /// مجلد التنزيل المؤقت يتشال ولا يفضل للتكميل.
    private val stoppedJobs = java.util.concurrent.ConcurrentHashMap<String, String>()

    private companion object {
        /// مجلدات التنزيل المؤقتة الأقدم من كده بتتمسح عند بدء التطبيق.
        const val STAGING_MAX_AGE_MS = 24L * 60 * 60 * 1000

        /// الخيارات الإضافية المسموحة. أي مفتاح تاني بيتجاهل.
        val allowedExtraOptions = setOf(
            "--write-subs",
            "--write-auto-subs",
            "--sub-langs",
            "--embed-subs",
            "--download-sections",
            "--force-keyframes-at-cuts",
        )

        /// أقصى عدد تنزيلات في نفس الوقت. الواجهة بتحصر الاختيار في ١ إلى ٥،
        /// والرقم هنا لازم يفضل مساوي أو أكبر.
        const val MAX_PARALLEL_DOWNLOADS = 5

    }

    fun register() {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
        // زرار «إلغاء» في الإشعار بيرجع هنا، لأن الـplugin هو اللي عارف
        // العمليات الشغّالة.
        DownloadCancelBridge.handler = { jobId -> cancelFromNotification(jobId) }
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
            "pause" -> pause(call.argument<String>("jobId"), result)
            "search" -> search(call, result)
            "playlist" -> playlist(call, result)
            "openFile" -> openFile(call, result)
            "shareFile" -> shareFile(call, result)
            "engine" -> engine(result)
            "engineVersion" -> engineVersion(result)
            "updateEngine" -> updateEngine(result)
            "deviceInfo" -> deviceInfo(result)
            "appInfo" -> appInfo(result)
            "installApk" -> installApk(call, result)
            "defaultFolder" -> defaultFolderSafe(result)
            "saveFolders" -> saveFoldersSafe(result)
            "storage" -> storage(result)
            "openFolder" -> openFolder(call.argument<Boolean>("isAudio") ?: false, result)
            else -> result.notImplemented()
        }
    }

    @Synchronized
    private fun ensureInit() {
        if (!initialized) {
            // ffmpeg الأول قبل YoutubeDL: المكتبة بتحسب مكان ffmpeg وقت
            // التهيئة، فلو المحرك بدأ قبل ما الأركايف يتفك بيفضل من غير مسار.
            prepareFfmpeg()
            YoutubeDL.getInstance().init(context)
            cleanupStaleStaging()
            initialized = true
        }
    }

    /// أخطاء معناها إن المشكلة في الفيديو نفسه مش في طريقة التنزيل.
    private fun hopeless(message: String?): Boolean {
        val text = message?.lowercase() ?: return false
        return listOf(
            "private video",
            "video unavailable",
            "not available in your country",
            "geo restricted",
            "sign in to confirm",
            "http error 404",
            "is not a valid url",
            "unsupported url",
        ).any { text.contains(it) }
    }

    /// بيفك أركايف ffmpeg (حوالي ٣٥ م.ب) قبل تشغيل المحرك.
    ///
    /// المكتبة نفسها هي اللي بتقول للمحرك مكان ffmpeg (`--ffmpeg-location` في
    /// YoutubeDL.executeImpl) وبتحدد `LD_LIBRARY_PATH` على مجلد المكتبات اللي
    /// بيتفك هنا. فكل اللي علينا إن الفك يحصل قبل التهيئة، وإلا المجلد يبقى
    /// لسه مش موجود وقت التشغيل وffmpeg مايشتغلش خالص — لا دمج ولا تحويل صوت.
    ///
    /// لو الفك فشل (مساحة ناقصة مثلًا) بنحاول تاني، ولو فشل برضه بنكمّل من غير
    /// ffmpeg بدل ما نوقف المحرك كله.
    private fun prepareFfmpeg() {
        try {
            FFmpeg.getInstance().init(context)
        } catch (t: Throwable) {
            try {
                FFmpeg.getInstance().init(context)
            } catch (again: Throwable) {
                // مفيش ffmpeg: هنشتغل من غيره، والتنزيل بملف واحد بيفضل شغّال.
            }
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

    /// فتح الملف اللي خلص في تطبيق المشاهدة أو الموسيقى.
    private fun openFile(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        val isAudio = call.argument<Boolean>("isAudio") ?: false
        val uri = resolveMediaUri(path, isAudio)
        if (uri == null) {
            result.success(false)
            return
        }
        try {
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, mimeForPath(path, isAudio))
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
            result.success(true)
        } catch (t: Throwable) {
            result.success(false)
        }
    }

    /// مشاركة الملف اللي خلص مع تطبيق تاني.
    private fun shareFile(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        val isAudio = call.argument<Boolean>("isAudio") ?: false
        val uri = resolveMediaUri(path, isAudio)
        if (uri == null) {
            result.success(false)
            return
        }
        try {
            val send = Intent(Intent.ACTION_SEND).apply {
                type = mimeForPath(path, isAudio)
                putExtra(Intent.EXTRA_STREAM, uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            val chooser = Intent.createChooser(send, "مشاركة الملف").apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(chooser)
            result.success(true)
        } catch (t: Throwable) {
            result.success(false)
        }
    }

    /// بيحوّل مسار الملف لـcontent URI من MediaStore.
    ///
    /// الملفات بتتحفظ في Movies/Safi أو Music/Safi عن طريق MediaStore، فمفيش
    /// FileProvider هنا: بنسأل MediaStore عن الاسم والمجلد وناخد الـid.
    private fun resolveMediaUri(path: String?, isAudio: Boolean): Uri? {
        if (path.isNullOrBlank()) return null
        val name = File(path).name
        if (name.isEmpty()) return null
        val relative = path.substringBeforeLast('/', "")
        val relativePath = when {
            relative.isEmpty() -> null
            relative.endsWith("/") -> relative
            else -> "$relative/"
        }
        val collection = if (isAudio) {
            MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        } else {
            MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        }
        val projection = arrayOf(MediaStore.MediaColumns._ID)
        val selection = if (relativePath == null) {
            "${MediaStore.MediaColumns.DISPLAY_NAME}=?"
        } else {
            "${MediaStore.MediaColumns.DISPLAY_NAME}=? AND ${MediaStore.MediaColumns.RELATIVE_PATH}=?"
        }
        val args = if (relativePath == null) arrayOf(name) else arrayOf(name, relativePath)
        val fromStore = try {
            context.contentResolver.query(collection, projection, selection, args, null)?.use { cursor ->
                if (cursor.moveToFirst()) ContentUris.withAppendedId(collection, cursor.getLong(0)) else null
            }
        } catch (t: Throwable) {
            null
        }
        if (fromStore != null) return fromStore
        // مش في MediaStore: الملف ممكن يكون في مجلد التطبيق (خطة الاحتياط لما
        // الحفظ العام يرفض). بنسلّمه بالـFileProvider، وإلا «فتح» و«مشاركة»
        // كانوا بيقولوا «الملف مش موجود» وهو موجود.
        return try {
            val file = File(path)
            if (!file.isFile) return null
            androidx.core.content.FileProvider.getUriForFile(
                context,
                context.packageName + ".fileprovider",
                file,
            )
        } catch (t: Throwable) {
            null
        }
    }

    private fun mimeForPath(path: String?, isAudio: Boolean): String {
        return when (File(path ?: "").extension.lowercase()) {
            "mp4" -> "video/mp4"
            "mkv" -> "video/x-matroska"
            "webm" -> "video/webm"
            "m4a" -> "audio/mp4"
            "mp3" -> "audio/mpeg"
            "opus" -> "audio/opus"
            "ogg" -> "audio/ogg"
            "aac" -> "audio/aac"
            else -> if (isAudio) "audio/*" else "video/*"
        }
    }

    /// بحث جوّه يوتيوب بـytsearch، بيرجّع نتائج بسيطة للواجهة.
    ///
    /// `--flat-playlist` بيخلي yt-dlp مابيحلّش جودات كل فيديو، فالبحث بيبقى
    /// طلب واحد سريع بدل عشر عمليات كاملة.
    private fun search(call: MethodCall, result: MethodChannel.Result) {
        val query = call.argument<String>("query")?.trim().orEmpty()
        if (query.isEmpty()) {
            result.error("BAD_QUERY", "اكتب كلمة أو اسم للبحث.", null)
            return
        }
        val limit = (call.argument<Int>("limit") ?: 10).coerceIn(1, 25)
        searchWorker.execute {
            val payload: Map<String, Any?> = try {
                ensureInit()
                val request = YoutubeDLRequest("ytsearch$limit:$query")
                request.addOption("--flat-playlist")
                request.addOption("--dump-single-json")
                request.addOption("--no-warnings")
                val response = YoutubeDL.getInstance().execute(request, null)
                mapOf(
                    "ok" to true,
                    "results" to parseSearchResults(response?.out.orEmpty()),
                    "error" to null,
                )
            } catch (t: Throwable) {
                val message = (t.message ?: "") + " " + (t.cause?.message ?: "")
                val botChallenge = message.contains("confirm you", true) ||
                    message.contains("not a bot", true) ||
                    message.contains("Sign in to confirm", true) ||
                    message.contains("cookies", true)
                mapOf(
                    "ok" to false,
                    "results" to emptyList<Map<String, Any?>>(),
                    "botChallenge" to botChallenge,
                    "error" to if (botChallenge) {
                        "يوتيوب طلب تأكيد إنك مش بوت. حدّث المحرك من الإعدادات، واستنى شوية، وجرّب تاني."
                    } else {
                        describe(t)
                    },
                )
            }
            mainHandler.post { result.success(payload) }
        }
    }

    /// عناصر playlist أو قناة.
    ///
    /// نفس أسلوب البحث: `--flat-playlist --dump-single-json` على
    /// `searchWorker`، فالقايمة بتتقري والتنزيلات الشغّالة مكمّلة في مكانها.
    private fun playlist(call: MethodCall, result: MethodChannel.Result) {
        val target = try {
            UrlValidator.check(call.argument<String>("url"))
        } catch (error: IllegalArgumentException) {
            result.error("BAD_URL", error.message, null)
            return
        }
        val limit = (call.argument<Int>("limit") ?: 200).coerceIn(1, 500)
        searchWorker.execute {
            val payload: Map<String, Any?> = try {
                ensureInit()
                val request = YoutubeDLRequest(target)
                request.addOption("--flat-playlist")
                request.addOption("--dump-single-json")
                request.addOption("--no-warnings")
                request.addOption("--playlist-end", limit.toString())
                val response = YoutubeDL.getInstance().execute(request, null)
                val raw = response?.out.orEmpty()
                val parsed = parsePlaylistItems(raw)
                mapOf(
                    "ok" to true,
                    "title" to playlistTitle(raw),
                    "items" to parsed,
                    "error" to null,
                )
            } catch (t: Throwable) {
                val message = (t.message ?: "") + " " + (t.cause?.message ?: "")
                val botChallenge = message.contains("confirm you", true) ||
                    message.contains("not a bot", true) ||
                    message.contains("Sign in to confirm", true) ||
                    message.contains("cookies", true)
                mapOf(
                    "ok" to false,
                    "items" to emptyList<Map<String, Any?>>(),
                    "title" to "",
                    "botChallenge" to botChallenge,
                    "error" to if (botChallenge) {
                        "يوتيوب طلب تأكيد إنك مش بوت. حدّث المحرك من الإعدادات، واستنى شوية، وجرّب تاني."
                    } else {
                        describe(t)
                    },
                )
            }
            mainHandler.post { result.success(payload) }
        }
    }

    /// اسم القائمة أو القناة، ولو مش موجود بنسيب الواجهة تسميه.
    private fun playlistTitle(raw: String): String {
        return try {
            JSONObject(raw.trim()).optString("title").ifEmpty {
                JSONObject(raw.trim()).optString("uploader")
            }
        } catch (t: Throwable) {
            ""
        }
    }

    /// بيقرأ JSON بتاع playlist ويطلّع عناصره. نفس حقول البحث بالظبط، عشان
    /// الواجهة تتعامل مع الاتنين بنفس الشكل.
    private fun parsePlaylistItems(raw: String): List<Map<String, Any?>> {
        val text = raw.trim()
        if (text.isEmpty()) return emptyList()
        val items = mutableListOf<Map<String, Any?>>()
        try {
            val root = JSONObject(text)
            val entries = root.optJSONArray("entries") ?: JSONArray()
            for (index in 0 until entries.length()) {
                val entry = entries.optJSONObject(index) ?: continue
                val id = entry.optString("id")
                if (id.isEmpty()) continue
                val thumbnails = entry.optJSONArray("thumbnails")
                val thumb = if (thumbnails != null && thumbnails.length() > 0) {
                    thumbnails.optJSONObject(thumbnails.length() - 1)?.optString("url").orEmpty()
                } else {
                    ""
                }
                val url = entry.optString("url").ifEmpty { "https://www.youtube.com/watch?v=$id" }
                items.add(
                    mapOf(
                        "id" to id,
                        "title" to entry.optString("title", "بدون عنوان"),
                        "duration" to if (entry.has("duration")) entry.optInt("duration") else null,
                        "thumbnail" to thumb.ifEmpty { "https://i.ytimg.com/vi/$id/mqdefault.jpg" },
                        "url" to if (url.startsWith("http")) url else "https://www.youtube.com/watch?v=$id",
                    )
                )
            }
        } catch (t: Throwable) {
            return emptyList()
        }
        return items
    }

    /// بيقرأ JSON بتاع ytsearch ويطلّع منه اللي الواجهة محتاجاه.
    private fun parseSearchResults(raw: String): List<Map<String, Any?>> {
        val text = raw.trim()
        if (text.isEmpty()) return emptyList()
        val results = mutableListOf<Map<String, Any?>>()
        try {
            val entries = JSONObject(text).optJSONArray("entries") ?: JSONArray()
            for (index in 0 until entries.length()) {
                val entry = entries.optJSONObject(index) ?: continue
                val id = entry.optString("id")
                if (id.isEmpty()) continue
                val thumbnails = entry.optJSONArray("thumbnails")
                val thumb = if (thumbnails != null && thumbnails.length() > 0) {
                    thumbnails.optJSONObject(thumbnails.length() - 1)?.optString("url").orEmpty()
                } else {
                    ""
                }
                val channel = entry.optString("uploader").ifEmpty { entry.optString("channel") }
                results.add(
                    mapOf(
                        "id" to id,
                        "title" to entry.optString("title", "بدون عنوان"),
                        "duration" to if (entry.has("duration")) entry.optInt("duration") else null,
                        "uploader" to channel,
                        "thumbnail" to thumb.ifEmpty { "https://i.ytimg.com/vi/$id/mqdefault.jpg" },
                        "url" to entry.optString("url").ifEmpty { "https://www.youtube.com/watch?v=$id" },
                    )
                )
            }
        } catch (t: Throwable) {
            return emptyList()
        }
        return results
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

    /// إصدار التطبيق اللي شغّال، اللي بيتقارن بيه إصدار GitHub.
    private fun appInfo(result: MethodChannel.Result) {
        try {
            val info = context.packageManager.getPackageInfo(context.packageName, 0)
            val code = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.P) {
                info.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                info.versionCode.toLong()
            }
            result.success(mapOf("versionName" to (info.versionName ?: ""), "versionCode" to code))
        } catch (t: Throwable) {
            result.success(mapOf("versionName" to "", "versionCode" to 0L))
        }
    }

    /// بينزّل نسخة التحديث ويسلّمها لمثبّت النظام.
    ///
    /// التنزيل على ثريد تاني، والملف بيروح في الكاش. التثبيت نفسه في
    /// InstallGate: لو إذن «تثبيت تطبيقات غير معروفة» ناقص، بيفتح شاشة السماح
    /// وبيكمّل أول ما المستخدم يرجع.
    private fun installApk(call: MethodCall, result: MethodChannel.Result) {
        val rawUrl = call.argument<String>("url")
        val url = try {
            UrlValidator.check(rawUrl)
        } catch (error: IllegalArgumentException) {
            result.error("BAD_URL", error.message, null)
            return
        }
        if (!url.startsWith("https://")) {
            result.error("BAD_URL", "تحديث التطبيق لازم يكون من https.", null)
            return
        }
        worker.execute {
            var failure: String? = null
            var status = "failed"
            try {
                val dir = File(context.cacheDir, "updates").apply { mkdirs() }
                val target = File(dir, "safi-update.apk")
                val connection = (URL(url).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 20_000
                    readTimeout = 60_000
                    instanceFollowRedirects = true
                    requestMethod = "GET"
                }
                connection.inputStream.use { input ->
                    target.outputStream().use { output -> input.copyTo(output) }
                }
                connection.disconnect()
                if (!target.exists() || target.length() < 1_000_000L) {
                    throw IllegalStateException("الملف اللي نزل مش نسخة تطبيق صالحة.")
                }
                // InstallGate بيتعامل مع إذن «تثبيت تطبيقات غير معروفة»:
                // لو ناقص بيفتح شاشة السماح، والتثبيت بيكمّل أول ما المستخدم
                // يرجع (MainActivity.onResume).
                status = InstallGate.install(context, target.absolutePath)
            } catch (t: Throwable) {
                failure = describe(t)
            }
            mainHandler.post {
                if (failure == null) {
                    result.success(status)
                } else {
                    result.error("INSTALL_FAILED", failure, null)
                }
            }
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

    /// فتح مجلد الملفات في تطبيق الملفات على الجهاز.
    ///
    /// بنجرّب الأول مجلد MediaStore نفسه عن طريق DocumentsProvider (ده اللي
    /// بيفتح تطبيق «الملفات» على المجلد بالظبط)، ولو الجهاز مش عنده، بنفتح
    /// مجموعة الفيديو أو الصوت في المعرض أو تطبيق الموسيقى.
    private fun openFolder(isAudio: Boolean, result: MethodChannel.Result) {
        val folder = if (isAudio) "Music/Safi" else "Movies/Safi"
        val attempts = listOf<() -> Unit>(
            {
                val uri = DocumentsContract.buildDocumentUri(
                    "com.android.externalstorage.documents",
                    "primary:$folder",
                )
                context.startActivity(
                    Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(uri, DocumentsContract.Document.MIME_TYPE_DIR)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                )
            },
            {
                val collection = if (isAudio) {
                    MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
                } else {
                    MediaStore.Video.Media.EXTERNAL_CONTENT_URI
                }
                val mime = if (isAudio) "vnd.android.cursor.dir/audio" else "vnd.android.cursor.dir/video"
                context.startActivity(
                    Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(collection, mime)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                )
            },
        )
        for (attempt in attempts) {
            try {
                attempt()
                result.success(true)
                return
            } catch (t: Throwable) {
                // جرّب اللي بعده.
            }
        }
        result.success(false)
    }

    /// المساحة الفاضية والكلية على مساحة التطبيق الخارجية.
    ///
    /// StatFs على نفس المجلد اللي التنزيل بيتم فيه، فالرقم اللي المستخدم
    /// شايفه هو اللي بيتأثر بالتنزيل فعلًا.
    private fun storage(result: MethodChannel.Result) {
        val payload: Map<String, Any?> = try {
            val path = context.getExternalFilesDir(null)?.absolutePath ?: context.filesDir.absolutePath
            val stats = StatFs(path)
            mapOf(
                "ok" to true,
                "free" to stats.availableBytes,
                "total" to stats.totalBytes,
                "error" to null,
            )
        } catch (t: Throwable) {
            mapOf("ok" to false, "free" to 0L, "total" to 0L, "error" to describe(t))
        }
        result.success(payload)
    }

    /// أسماء مكان الحفظ اللي المستخدم بيدوّر فيه فعليًا.
    private fun saveFoldersSafe(result: MethodChannel.Result) {
        try {
            result.success(saveFolders())
        } catch (t: Throwable) {
            result.success(mapOf("video" to "Movies/Safi", "audio" to "Music/Safi"))
        }
    }

    /// الفيديو بيتسلّم لـMediaStore في Movies/Safi، والصوت في Music/Safi.
    /// قبل أندرويد 10 مفيش MediaStore عام، فالملفات بتفضل في مجلد التطبيق،
    /// وبنقول المكان الحقيقي بدل ما نعدّي معلومة غلط.
    private fun saveFolders(): Map<String, String> {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            return mapOf("video" to "Movies/Safi", "audio" to "Music/Safi")
        }
        val movies = context.getExternalFilesDir(Environment.DIRECTORY_MOVIES) ?: context.filesDir
        val music = context.getExternalFilesDir(Environment.DIRECTORY_MUSIC) ?: context.filesDir
        return mapOf(
            "video" to File(movies, "Safi").absolutePath,
            "audio" to File(music, "Safi").absolutePath,
        )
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
                lastProbeReport = "probe ok: title=" + (info.title ?: "") +
                    " formats=" + (info.formats?.size ?: 0)
                mainHandler.post { result.success(payload) }
            } catch (error: Throwable) {
                // Throwable وليس Exception: لو مكتبة المحرك الأصلية فشلت في التحميل
                // بيطلع UnsatisfiedLinkError وهو Error مش Exception، وكان بيقفل التطبيق.
                lastProbeReport = "probe FAILED: " + error.javaClass.name + ": " +
                    (error.message ?: "").take(20000)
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
    /// بيبني قائمة الجودات من بيانات الموقع الحقيقية: أعلى جودة لكل ارتفاع،
    /// بالحجم الحقيقي وعدد الإطارات والكوديك، والصوت منفصل بأحجامه.
    private fun buildFormats(info: com.yausername.youtubedl_android.mapper.VideoInfo): List<Map<String, Any?>> {
        val formats = mutableListOf<Map<String, Any?>>()
        val all = info.formats.orEmpty()
        val duration = info.duration.toDouble()

        // ---- فيديو: أعلى معدل بت لكل ارتفاع ----
        val video = all
            .filter { it.height > 0 && !it.vcodec.isNullOrEmpty() && it.vcodec != "none" }
            .groupBy { it.height }
            .mapNotNull { (_, list) -> list.maxByOrNull { videoScore(it) } }
            .sortedByDescending { it.height }

        for (format in video.take(8)) {
            val size = format.fileSize ?: format.fileSizeApproximate
            val parts = mutableListOf("${format.height}p")
            if (size != null && size > 0) parts.add(formatSize(size))
            if ((format.fps ?: 0) > 0) parts.add("${format.fps} إطار/ث")
            if (!format.vcodec.isNullOrEmpty() && format.vcodec != "none") parts.add(format.vcodec!!)
            formats.add(
                mapOf(
                    "id" to (format.formatId ?: format.height.toString()),
                    "label" to "${format.height}p",
                    "sub" to parts.joinToString(" · "),
                    "kind" to "video",
                    "height" to format.height,
                    "formatId" to format.formatId,
                    "fps" to format.fps,
                    "vcodec" to format.vcodec,
                    "acodec" to format.acodec,
                    "sizeBytes" to size,
                )
            )
        }

        // ---- صوت ----
        // أحسن بث صوتي موجود: حجمه الحقيقي معروف، وده اللي بيتحفظ زي ما هو في M4A.
        val bestAudio = all
            .filter {
                (it.vcodec.isNullOrEmpty() || it.vcodec == "none") &&
                    !it.acodec.isNullOrEmpty() && it.acodec != "none"
            }
            .maxByOrNull { audioScore(it) }
        val realAudioSize = bestAudio?.fileSize ?: bestAudio?.fileSizeApproximate

        formats.add(
            mapOf(
                "id" to "m4a",
                "label" to "M4A",
                "sub" to buildString {
                    append("بدون تحويل")
                    if (realAudioSize != null && realAudioSize > 0) {
                        append(" · ")
                        append(formatSize(realAudioSize))
                    }
                },
                "kind" to "audio",
                "sizeBytes" to realAudioSize,
                "audioFormat" to "m4a",
                "audioQuality" to "0",
            )
        )

        // MP3 بيتحوّل، فالحجم تقديري من مدة الفيديو ومعدل البت.
        val mp3 = listOf(
            Triple("MP3 320", "320", 320_000),
            Triple("MP3 192", "192", 192_000),
            Triple("MP3 128", "128", 128_000),
        )
        for ((label, quality, kbps) in mp3) {
            val estimated = if (duration > 0) ((kbps / 8) * duration).toLong() else null
            formats.add(
                mapOf(
                    "id" to "mp3-$quality",
                    "label" to label,
                    "sub" to if (estimated != null) "تقديري · ${formatSize(estimated)}" else "تحويل",
                    "kind" to "audio",
                    "sizeBytes" to estimated,
                    "audioFormat" to "mp3",
                    "audioQuality" to quality,
                )
            )
        }

        return formats
    }

    /// معدل بت الفيديو، وإلا صفر.
    private fun videoScore(format: com.yausername.youtubedl_android.mapper.VideoFormat): Double =
        format.tbr?.toDouble() ?: 0.0

    /// معدل بت الصوت: abr لو موجود، وإلا tbr، وإلا صفر.
    private fun audioScore(format: com.yausername.youtubedl_android.mapper.VideoFormat): Double {
        val abr = format.abr?.toDouble() ?: 0.0
        if (abr > 0) return abr
        return format.tbr?.toDouble() ?: 0.0
    }

    /// حجم مقروء بالعربي، بنفس الوحدات اللي الواجهة بتستخدمها.
    private fun formatSize(bytes: Long): String {
        if (bytes <= 0) return "—"
        val units = listOf("بايت", "ك.ب", "م.ب", "ج.ب")
        var value = bytes.toDouble()
        var unit = 0
        while (value >= 1024 && unit < units.size - 1) {
            value /= 1024
            unit++
        }
        val digits = if (value >= 100 || unit == 0) 0 else 1
        return String.format("%.${digits}f %s", value, units[unit])
    }

    private fun download(call: MethodCall, result: MethodChannel.Result) {
        val target = try {
            UrlValidator.check(call.argument<String>("url"))
        } catch (error: IllegalArgumentException) {
            result.error("BAD_URL", error.message, null)
            return
        }
        val wifiOnly = call.argument<Boolean>("wifiOnly") ?: false
        val networkProblem = networkProblem(wifiOnly)
        if (networkProblem != null) {
            result.error("NO_NETWORK", networkProblem, null)
            return
        }
        val mode = call.argument<String>("mode") ?: "video"
        // مساحة كفاية قبل ما نبدأ. الفيديو بيتنزّل صورة وصوت وبعدين بيتدمجوا،
        // فالمحتاج ضعف الحجم تقريبًا؛ الصوت محتاج هامش أقل.
        val diskProblem =
            diskProblem((call.argument<Number>("expectedBytes"))?.toLong(), mode != "audio")
        if (diskProblem != null) {
            result.error("NO_SPACE", diskProblem, null)
            return
        }
        val height = call.argument<Int>("height")
        val formatId = call.argument<String>("formatId")
        val audioFormat = call.argument<String>("audioFormat") ?: "mp3"
        val audioQuality = call.argument<String>("audioQuality") ?: "192"
        val isAudio = mode == "audio"

        // بننزّل في مساحة التطبيق الأول (مضمونة على كل النسخ)، وبعد ما يخلص
        // بننقله لـMediaStore عشان يبان في الجاليري أو تطبيق الموسيقى.
        //
        // اسم المجلد بييجي من الواجهة، فالتكميل بعد الإيقاف المؤقت (أو بعد
        // إعادة تشغيل التطبيق) بيرجع لنفس المجلد بدل ما يبدأ من الأول.
        val resume = call.argument<Boolean>("resume") ?: false
        val requestedKey = call.argument<String>("stagingKey")
        val stagingKey = requestedKey?.takeIf { it.matches(Regex("[0-9]{6,20}")) }
            ?: System.currentTimeMillis().toString()
        val staging = File(stagingRoot(), stagingKey)
        staging.mkdirs()

        val jobId = UUID.randomUUID().toString()
        result.success(jobId)

        // إشعار التقدّم محتاج صلاحية على أندرويد 13+، ومن غيرها التنزيل شغّال
        // بس من غير إشعار. بنطلبها مرة واحدة وقت أول تنزيل.
        requestNotificationPermission()

        // خدمة أمامية: التنزيل بيكمّل والشاشة مقفولة.
        activeJobs.add(jobId)
        DownloadService.start(context, jobId)

        downloadPool.execute {
            // لو الملف فضل في مجلد التنزيل المؤقت (نقل لـMediaStore فشل)،
            // مابنمسحش المجلد: مسحه معناه إن المستخدم يشوف «تم» والملف مش موجود.
            var keepStaging = false
            // تقرير التشخيص: بيتكتب في ملف لما المحاولة تفشل، عشان يتبعت زي ما هو
            // بدل لقطة شاشة.
            val report = StringBuilder()
            fun note(line: String) {
                if (report.length < 400_000) report.append(line).append('\n')
            }
            try {
                ensureInit()
                note(environmentReport())
                note("--- last probe ---")
                note(lastProbeReport.ifEmpty { "(no probe in this session)" })
                // أهم سطر في التقرير: هل Python وyt-dlp بيشتغلوا على الجهاز؟
                // من غير السطر ده أي فشل تاني مش معروف سببه.
                try {
                    val versionRun = YoutubeDL.getInstance()
                        .execute(YoutubeDLRequest("https://example.com").addOption("--version"))
                    note(
                        "selftest --version: exit=" + versionRun.exitCode +
                            " out=" + versionRun.out.trim() +
                            " err=" + versionRun.err.trim().take(2000),
                    )
                } catch (t: Throwable) {
                    note("selftest --version FAILED: " + t.javaClass.name + ": " + t.message?.take(2000))
                }
                note(
                    "request: url=$target mode=$mode formatId=$formatId height=$height " +
                        "audioFormat=$audioFormat audioQuality=$audioQuality resume=$resume " +
                        "expectedBytes=${call.argument<Number>("expectedBytes")} " +
                        "staging=${staging.absolutePath}",
                )
                // الطلب بيتبني في دالة محلية لأننا ممكن نعيد المحاولة بملف
                // واحد جاهز لو الدمج فشل.
                fun makeRequest(forceSingle: Boolean, outDir: File): YoutubeDLRequest {
                    val request = YoutubeDLRequest(target)
                    request.addOption("-o", File(outDir, "%(title).150B [%(id)s].%(ext)s").absolutePath)
                    request.addOption("--no-playlist")
                    request.addOption("--newline")
                    request.addOption("--windows-filenames")
                    // تكميل: نفس مجلد التنزيل المؤقت، وyt-dlp بيكمّل من آخر
                    // بايت اتكتب بدل ما يعيد من الأول.
                    if (resume) request.addOption("--continue")
                    if (mode == "audio" && forceSingle) {
                        // محاولة تانية بعد فشل التحويل: بننزّل الصوت زي ما هو
                        // من غير أي ffmpeg، عشان ملف صوت ينزل في كل الأحوال.
                        request.addOption("-f", "ba[ext=m4a]/ba")
                    } else if (mode == "audio") {
                        request.addOption("-x")
                        request.addOption("--audio-format", audioFormat)
                        request.addOption("--audio-quality", if (audioFormat == "mp3") "${audioQuality}K" else "0")
                        // الصورة والبيانات جوّه الملف، عشان يبان في تطبيق الموسيقى
                        // بالغلاف واسم الفنان مش ملف مجهول.
                        request.addOption("--embed-thumbnail")
                        request.addOption("--add-metadata")
                    } else if (forceSingle) {
                        // محاولة تانية بعد فشل الدمج: ملف واحد فيه الصورة
                        // والصوت مع بعض، من غير أي خطوة دمج.
                        request.addOption("-f", "b[ext=mp4]/b")
                    } else {
                        // ١) H.264 مع M4A لو متاحين: دول بيدخلوا mp4 على طول.
                        // ٢) أي ستريم تاني بنفس الجودة، والحاوية بتتحدد حسب
                        //    الكوديك (mp4 أو mkv): يوتيوب بيبعت 1080p و1280p
                        //    بـVP9/AV1، والاتنين مش مسموحين في mp4، وده اللي
                        //    كان بيوقّف الدمج.
                        val selector = when {
                            !formatId.isNullOrBlank() -> "$formatId+ba/$formatId"
                            height != null ->
                                "bv*[height<=$height][vcodec^=avc1]+ba[ext=m4a]/" +
                                    "bv*[height<=$height]+ba/b[height<=$height]/b"
                            else -> "bv*[vcodec^=avc1]+ba[ext=m4a]/bv*+ba/b"
                        }
                        request.addOption("-f", selector)
                        request.addOption("--merge-output-format", "mp4/mkv")
                    }

                    // خيارات إضافية من الواجهة (ترجمة، أو جزء محدد). بتتبني في
                    // دالة نقية في Dart، وهنا بنقبل المفاتيح المسموحة بس، فأي
                    // حاجة تانية بتتجاهل بدل ما توصل للمحرك.
                    val extras = call.argument<List<Map<String, String>>>("extraOptions")
                    if (extras != null) {
                        for (extra in extras) {
                            val key = extra["key"]
                            if (key == null || !allowedExtraOptions.contains(key)) continue
                            val value = extra["value"]
                            if (value == null) request.addOption(key) else request.addOption(key, value)
                        }
                    }

                    // ممنوع "--" هنا. المكتبة (YoutubeDL.executeImpl) بتضيف
                    // خياراتها هي على نفس الطلب بعد خياراتنا: --js-runtimes
                    // و--ffmpeg-location (سطر ٢٠٢ في 0.18.1). وbuildCommand
                    // بيحط الخيارات بترتيب الإضافة وبعدها الرابط، فأي "--" من
                    // عندنا بيخلّي خيارات المكتبة تتقرأ كروابط وتتجاهل —
                    // وده اللي كان بيخلّي المحرك من غير ffmpeg خالص.
                    return request
                }

                fun runRequest(request: YoutubeDLRequest, label: String) {
                    note("=== $label ===")
                    note("args (ours): " + request.buildCommand().joinToString(" "))
                    // Function3: (progress: Float, etaInSeconds: Long, line: String).
                    var lastNotified = -1
                    val response = YoutubeDL.getInstance().execute(request, jobId) { progress, etaInSeconds, line ->
                        if (line.isNotBlank()) note("engine> " + line)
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
                            DownloadService.update(context, jobId, percent, etaInSeconds)
                        }
                    }
                    // الأمر الكامل زي ما اتنفّذ فعلًا: المكتبة بتضيف خياراتها
                    // (--js-runtimes و--ffmpeg-location) بعد خياراتنا.
                    note("args (full, with the library's own): " + response.command.joinToString(" "))
                    note("exitCode: " + response.exitCode)
                    note("stdout:")
                    note(response.out.takeLast(200_000))
                    note("stderr:")
                    note(response.err.takeLast(200_000))
                }

                /// ملفات المحاولة اللي خلصت فعلًا (من غير المؤقتات).
                fun stagedFiles(dir: File): List<File> =
                    dir.listFiles()?.filter {
                        it.isFile && !it.name.endsWith(".part") && !it.name.endsWith(".ytdl")
                    } ?: emptyList()

                // المحاولة الأولى: اللي المستخدم اختاره بالظبط.
                var firstError: Throwable? = null
                try {
                    runRequest(makeRequest(false, staging), "attempt 1 (as chosen)")
                } catch (t: Throwable) {
                    // المستخدم وقف: ده مش فشل، ومفيش داعي لأي محاولة تانية.
                    if (stoppedJobs[jobId] != null) throw t
                    firstError = t
                }

                // لو المشكلة في الفيديو نفسه (خاص، محجوب، مش موجود)، إعادة
                // المحاولة بملف واحد مش هتغيّر حاجة، فبنرجّع الفشل على طول.
                if (firstError != null) note("attempt 1 threw: " + firstError.javaClass.name + ": " + firstError.message)
                if (firstError != null && hopeless(firstError.message)) throw firstError

                // المحاولة التانية (ملف واحد جاهز، من غير دمج ولا ffmpeg) لما:
                // ١) المحاولة الأولى تفشل، أو
                // ٢) الفيديو ينزل ستريمين منفصلين لأن الدمج مش متاح — وده
                //    مش ملف يتفتح، فبنعتبره فشل حتى لو yt-dlp رجّع نجاح.
                val single = File(staging, "single")
                // ملف الستريم الواحد بيبان في اسمه رقم الفورمات: "…f137.mp4".
                // الملف المدموج أو الجاهز مابيبانش كده، فلو الاسم فيه ".f<رقم>."
                // يبقى ده جزء مش فيلم يتفرج عليه.
                fun looksLikeStreamPiece(file: File): Boolean =
                    Regex("\\.f\\d+\\.[A-Za-z0-9]+$").containsMatchIn(file.name)
                val staged = stagedFiles(staging)
                val needsFallback = firstError != null ||
                    (mode != "audio" && (staged.size != 1 || looksLikeStreamPiece(staged.first())))
                if (needsFallback) {
                    // ملفات المحاولة الأولى الناقصة بتاكل مساحة، والاحتياطي محتاجها.
                    stagedFiles(staging).forEach { file ->
                        if (file.name.endsWith(".part") || file.name.endsWith(".ytdl")) {
                            file.delete()
                        }
                    }
                    single.mkdirs()
                    emit(
                        mapOf(
                            "jobId" to jobId,
                            "status" to "downloading",
                            "percent" to 0.0,
                            "eta" to 0L,
                            "fallback" to true,
                        )
                    )
                    try {
                        runRequest(makeRequest(true, single), "attempt 2 (single file)")
                    } catch (t: Throwable) {
                        if (stoppedJobs[jobId] != null) throw t
                        // الاحتياطي فشل كمان: لو فيه أي ملف من المحاولة الأولى
                        // بننشره، ومابنرجّعش فشل غير لما مفيش أي ملف خالص.
                        if (stagedFiles(staging).isEmpty() && stagedFiles(single).isEmpty()) {
                            throw firstError ?: t
                        }
                    }
                }

                // ننقل اللي نزل للمكان العام، ونرجّع مساره النهائي.
                val publishFrom = if (stagedFiles(single).isNotEmpty()) single else staging
                val published = mutableListOf<String>()
                stagedFiles(publishFrom).forEach { file ->
                    published.add(MediaStoreSaver.publish(context, file, isAudio))
                }
                if (published.isEmpty()) {
                    throw firstError ?: IllegalStateException("التنزيل خلص من غير أي ملف.")
                }
                keepStaging = published.any { it.startsWith(staging.absolutePath) }
                note("staged before publish: " + stagedFiles(publishFrom).joinToString { it.name })
                note("published: " + published.joinToString(", "))

                emit(
                    mapOf(
                        "jobId" to jobId,
                        "status" to "done",
                        "percent" to 100.0,
                        "files" to published,
                    )
                )
            } catch (error: Throwable) {
                val stopReason = stoppedJobs[jobId]
                if (stopReason != null) {
                    // وقف المستخدم بيفصل العملية، وده مش فشل.
                    emit(mapOf("jobId" to jobId, "status" to stopReason))
                } else {
                    note("RESULT: failed")
                    note("exception: " + error.javaClass.name + ": " + error.message)
                    note("stack:")
                    note(error.stackTraceToString().take(8000))
                    // نفس الرابط من غير تنزيل: بيفرّق بين «الفورمات مش موجودة»
                    // و«الملف نفسه مرفوض وقت التنزيل».
                    try {
                        val check = YoutubeDLRequest(target)
                        check.addOption("--simulate")
                        check.addOption("--dump-json")
                        check.addOption("--no-playlist")
                        val selector = if (mode == "audio") {
                            "ba[ext=m4a]/ba"
                        } else if (!formatId.isNullOrBlank()) {
                            "$formatId+ba/$formatId"
                        } else {
                            null
                        }
                        if (selector != null) check.addOption("-f", selector)
                        val run = YoutubeDL.getInstance().execute(check)
                        note("simulate: exit=" + run.exitCode + " jsonBytes=" + run.out.length + " selector=" + selector)
                        note("simulate stderr:")
                        note(run.err.takeLast(20000))
                    } catch (t: Throwable) {
                        note("simulate FAILED: " + t.javaClass.name + ": " + t.message?.take(4000))
                    }
                    val where = writeDiagnostic(report.toString())
                    note("report written to: " + where)
                    emit(
                        mapOf(
                            "jobId" to jobId,
                            "status" to "error",
                            "message" to uiMessage(error),
                            "reportPath" to where,
                        )
                    )
                }
            } finally {
                activeJobs.remove(jobId)
                // إشعار العملية دي بيتشال لوحده، والخدمة بتتقفل بعد آخر واحدة.
                DownloadService.forget(context, jobId)
                if (activeJobs.isEmpty()) DownloadService.stop(context)
                // المتوقف مؤقتًا بيسيب مجلده، والباقي بيتنضف — إلا لو ملف
                // النتيجة لسه جوّه المجلد ده.
                if (stoppedJobs.remove(jobId) != "paused" && !keepStaging) {
                    try {
                        staging.deleteRecursively()
                    } catch (t: Throwable) {
                        // ملفات مؤقتة، مش مشكلة لو فضلت.
                    }
                }
            }
        }
    }

    /// أول سطور التقرير: إصدار التطبيق، الجهاز، المحرك، وffmpeg.
    private fun environmentReport(): String = buildString {
        val info = try {
            context.packageManager.getPackageInfo(context.packageName, 0)
        } catch (t: Throwable) {
            null
        }
        val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info?.longVersionCode ?: 0L
        } else {
            (info?.versionCode ?: 0).toLong()
        }
        append("safi ").append(info?.versionName ?: "?").append(" (versionCode ").append(code).append(")\n")
        append("android ").append(Build.VERSION.RELEASE).append(" (sdk ").append(Build.VERSION.SDK_INT)
        append("), ").append(Build.MANUFACTURER).append(' ').append(Build.MODEL)
        append(", abi=").append(Build.SUPPORTED_ABIS.joinToString(",")).append("\n")
        append("yt-dlp: ").append(try { YoutubeDL.version(context) } catch (t: Throwable) { "?" }).append("\n")
        val bin = File(context.applicationInfo.nativeLibraryDir)
        for (name in listOf("libpython.so", "libpython.zip.so", "libffmpeg.so", "libffmpeg.zip.so", "libqjs.so")) {
            val file = File(bin, name)
            append(name).append(": exists=").append(file.exists()).append(" size=").append(file.length()).append("\n")
        }
        val packages = File(File(context.noBackupFilesDir, "youtubedl-android"), "packages")
        val ffmpegDir = File(packages, "ffmpeg")
        append("ffmpeg extracted: ").append(ffmpegDir.absolutePath)
        append(" exists=").append(ffmpegDir.exists()).append("\n")
        append("ffmpeg usr/bin: ").append(File(ffmpegDir, "usr/bin").list()?.joinToString(",") ?: "missing").append("\n")
        append("ffmpeg usr/lib: ").append(File(ffmpegDir, "usr/lib").list()?.joinToString(",") ?: "missing").append("\n")
        val pythonDir = File(packages, "python")
        append("python extracted: exists=").append(pythonDir.exists())
        append(" usr=").append(File(pythonDir, "usr").exists()).append("\n")
        val stagingDir = stagingRoot()
        append("staging root: ").append(stagingDir.absolutePath)
        append(" free=").append(try { StatFs(stagingDir.absolutePath).availableBytes } catch (t: Throwable) { -1L })
        append("\n")
    }

    /// الرسالة اللي بتظهر في الواجهة: آخر جزء من الخطأ، لأن التفاصيل الكاملة
    /// بتبقى في الملف.
    private fun uiMessage(error: Throwable): String {
        val full = error.message?.trim().orEmpty()
        if (full.isEmpty()) return "فشل التنزيل."
        return if (full.length > 1200) "…" + full.takeLast(1200) else full
    }

    /// بيكتب التقرير في Downloads العام، ولو مش ممكن في مجلد التطبيق.
    private fun writeDiagnostic(text: String): String {
        val name = "safi-last-error.txt"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                val resolver = context.contentResolver
                val collection = MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                try {
                    resolver.delete(collection, MediaStore.MediaColumns.DISPLAY_NAME + "=?", arrayOf(name))
                } catch (t: Throwable) {
                    // مفيش نسخة قديمة، أو مش مسموح يمسحها: هنكتب نسخة جديدة.
                }
                val values = ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                    put(MediaStore.MediaColumns.MIME_TYPE, "text/plain")
                    put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                    put(MediaStore.MediaColumns.IS_PENDING, 1)
                }
                val uri = resolver.insert(collection, values)
                if (uri != null) {
                    resolver.openOutputStream(uri)?.use { it.write(text.toByteArray()) }
                    val done = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
                    resolver.update(uri, done, null, null)
                    return "Download/$name"
                }
            } catch (t: Throwable) {
                // بنكمّل للخطة الاحتياطية.
            }
        }
        return try {
            val dir = context.getExternalFilesDir(null) ?: context.filesDir
            val out = File(dir, name)
            out.writeText(text)
            out.absolutePath
        } catch (t: Throwable) {
            ""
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

    /// فحص المساحة قبل التنزيل.
    ///
    /// الفيديو بيتنزّل صورة وصوت في ملفين، وبعدين ffmpeg بيكتب الملف المدموج
    /// في نفس المجلد قبل ما الملفين المؤقتين يتشالوا، فالمساحة المطلوبة
    /// حوالي ضعف الحجم + هامش ثابت. لو الحجم مش معروف مابنحجزش.
    private fun diskProblem(expectedBytes: Long?, merging: Boolean): String? {
        if (expectedBytes == null || expectedBytes <= 0) return null
        return try {
            val stat = StatFs(stagingRoot().absolutePath)
            val available = stat.availableBytes
            // الفيديو ممكن ينزل كملف واحد جاهز بدل الدمج، والملف الواحد أصغر من
            // الصورة + الصوت + المدموج. فبنرفض بس لما حتى الملف الواحد مش هيدخل:
            // الرفض على تقدير الدمج كان بيمنع تنزيلات كانت هتنجح.
            val needed =
                if (merging) (expectedBytes * 1.2).toLong() + 48L * 1024 * 1024
                else (expectedBytes * 1.5).toLong()
            if (available < needed) {
                "المساحة مش كفاية: محتاج ${formatSize(needed)} وفاضي ${formatSize(available)}. " +
                    "فضّي مساحة (الدمج بيحتاج ضعف حجم الفيديو مؤقتًا) وجرّب تاني."
            } else {
                null
            }
        } catch (t: Throwable) {
            // لو القياس فشل مابنمنعش التنزيل.
            null
        }
    }

    /// فحص الشبكة قبل التنزيل. بيرجّع سبب عربي أو null لو الوضع سليم.
    ///
    /// «تنزيل على Wi-Fi فقط» إعداد في الواجهة، لكن الفحص هنا لأن ده المكان
    /// اللي العملية بتبدأ منه فعلًا.
    /// فحص الشبكة قبل التنزيل.
    ///
    /// الاستعلام ده بيحتاج `ACCESS_NETWORK_STATE`. لو الصلاحية مش موجودة أو
    /// النظام رفض الاستعلام لأي سبب، بيرجع `null` (يعني «مفيش مشكلة معروفة»)
    /// بدل ما يرمي استثناء يوقف التنزيل. الفحص هنا مساعدة للمستخدم، مش حاجز:
    /// الأولوية إن التنزيل يشتغل.
    private fun networkProblem(wifiOnly: Boolean): String? {
        return try {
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
            null
        } catch (t: Throwable) {
            // صلاحية ناقصة أو استعلام مرفوض: منمنعش التنزيل بسببها.
            null
        }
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

    /// إيقاف مؤقت: بنعلّم العملية إنها متوقفة (فمجلدها يفضل)، وبعدها بنفصلها.
    /// التكميل بعد كده بينادي download تاني بنفس stagingKey وresume=true.
    private fun pause(jobId: String?, result: MethodChannel.Result) {
        if (jobId.isNullOrBlank()) {
            result.error("BAD_JOB", "رقم العملية فاضي.", null)
            return
        }
        stoppedJobs[jobId] = "paused"
        try {
            YoutubeDL.getInstance().destroyProcessById(jobId)
            result.success(null)
        } catch (error: Throwable) {
            stoppedJobs.remove(jobId)
            result.error("PAUSE_FAILED", error.message, null)
        }
    }

    private fun cancel(jobId: String?, result: MethodChannel.Result) {
        if (jobId.isNullOrBlank()) {
            result.error("BAD_JOB", "رقم العملية فاضي.", null)
            return
        }
        stoppedJobs[jobId] = "cancelled"
        try {
            YoutubeDL.getInstance().destroyProcessById(jobId)
            result.success(null)
        } catch (error: Throwable) {
            result.error("CANCEL_FAILED", error.message, null)
        }
    }

    /// إلغاء من زرار الإشعار: نفس مسار الإلغاء من التطبيق، عشان العنصر
    /// يتعلّم «ملغي» مش «فشل»، والخدمة الأمامية تقفل صح.
    private fun cancelFromNotification(jobId: String) {
        stoppedJobs[jobId] = "cancelled"
        try {
            YoutubeDL.getInstance().destroyProcessById(jobId)
        } catch (t: Throwable) {
            // العملية خلصت قبل كده.
        }
    }

    private fun emit(payload: Map<String, Any?>) {
        mainHandler.post { events?.success(payload) }
    }
}
