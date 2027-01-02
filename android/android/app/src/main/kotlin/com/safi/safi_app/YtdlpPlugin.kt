package com.safi.safi_app

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.ClipData
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.MediaStore
import java.text.Normalizer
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
/// الـUser-Agent اللي media3 بيبعته افتراضيًا (ExoPlayerLibraryInfo).
/// النسخة من اللي video_player_android بيثبّتها: exoplayerVersion = 1.9.2.
private const val EXO_PLAYER_USER_AGENT = "ExoPlayerLib/1.9.2"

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
    // عملاء يوتيوب بالترتيب. قايمة واحدة بتتبعت للمحرك مرة واحدة، وهو
    // بيجرّبها بالترتيب لوحده.
    //
    // `web` اتشال بقرار المستخدم: يوتيوب بقى بيطلب PO Token لطلبات
    // الفيديو (GVS) من عميل web، والتوكن محتاج مولّد BotGuard — حاجة
    // مستحيلة جوه تطبيق أندرويد من غير خدمة مدفوعة أو كوكيز أو بروكسي.
    // الرابط اللي جاي من web كان ممكن يرجع 403 وقت التشغيل بعد استخراج
    // ناجح. android_vr وtv مش مطلوب منهم توكن (PO Token Guide، جدول
    // العملاء)، فالقايمة كلها بقت من غير web.
    private val clientChain = "android"

    /// مجلد الترجمات والنصوص: Documents/Safi/الترجمات (اسم عربي، ومجلد
    /// Documents مش مجلد وسائط فبيحتاج MediaStore.Downloads).
    private val TRANSCRIPTS_DIR = "Movies/Safi/ترجمات"
    private val EXTERNAL_STORAGE_AUTHORITY = "com.android.externalstorage.documents"

    /// سطر فحص المحرك (`--version`) للتقرير. الفحص بيشغّل بايثون كامل،
    /// وكان بيتشغّل مع كل تنزيل — بداية بايثون زيادة قبل كل ملف. النتيجة
    /// ثابتة في نفس تشغيل التطبيق، فبتتحسب مرة واحدة.
    @Volatile
    private var selfTestLine: String? = null

    /// المحاولة التانية: web، بس كبديل مش كندّ.
    ///
    /// بيتنادى بس لما القايمة المفضّلة ترجع من غير أي جودات صالحة، لأن
    /// يوتيوب بيطلب PO Token من web لطلبات الفيديو (GVS) ومابنطلبوش من
    /// android_vr/tv. مش "" (إعدادات المكتبة الافتراضية): الافتراضي بيرجّع
    /// web في القايمة من غير ما نقصد.
    private val fallbackChain = YoutubeClientRouting.fallbackChain

    // كاش الاستخراج في الذاكرة، بوقت مع كل مدخل: نتيجة أقدم من نص ساعة
    // بتبقى بايتة (روابط التشغيل وقوايم الجودات بتتغيّر)، فبنرميها ونسأل
    // المحرك تاني بدل ما نستخدمها.
    private val infoCache = java.util.concurrent.ConcurrentHashMap<String, ProbeEntry>()
    private val infoCacheTtlMs = 30 * 60 * 1000L

    private data class ProbeEntry(val root: JSONObject, val client: String, val at: Long)

    // ميزانية الفحص: أول محاولة قصيرة لوحدها، والبدائل بعدها بمهلة لكل واحدة،
    // والكل تحت سقف واحد. الأرقام دي بالمللي ثانية.
    // الأرقام بقت في ProbeBudget (دوال صافية ومتستة). القديم كان فيه ثابت
    // `probeFirstBudgetMs = 9_000` مش مستخدم خالص، والمحاولة الأولى بتاخد
    // سقف الفحص كله — يعني الميزانية كانت مكتوبة ومش مطبّقة.
    private val probeTotalBudgetMs: Long = ProbeBudget.TOTAL_MS
    // المصادر غير يوتيوب: أول عملية بايثون باردة بتاخد وقت أطول من كده بكتير
    // على جهاز متوسط، ومفيش عميل تاني نجرب عليه، فالميزانية أوسع.
    private val otherSourceBudgetMs = 25_000L

    // عملاء بيرجّعوا قايمة الترجمات في نفس استخراج الفيديو. العميل اللي بيكسب
    // الفحص بسرعة (android_vr مثلاً) مابيرجّعهاش، فبنسأل واحد من دول بعديه.
    private val captionClientOrder = listOf("tv", "web", "mweb")
    private val captionClientBudgetMs = 7_000L
    private val captionTotalBudgetMs = 20_000L
    // كل محاولة بتاخد ثريد لوحدها، عشان المهلة تبقى من عندنا: اللي بيعدّي
    // وقته بنسيبه ونبدأ اللي بعده فورًا.
    // فحصين في نفس الوقت بالكتير: الفحص بيشغّل بايثون، وأكتر من اتنين على
    // جهاز متوسط بيخلص بالجهاز وهو بينفد الذاكرة.
    private val probePool = java.util.concurrent.Executors.newFixedThreadPool(2)

    /// تنفيذ المحرك نفسه (بايثون/yt-dlp) على مجمّع منفصل عن مجمّع الفحص.
    ///
    /// ليه: قبل كده `attemptWithDeadline` كان بيسلّم الشغل لنفس `probePool`
    /// اللي شغّال عليه الفحص، والفحص بيستنى الـfuture. مع فحصين في نفس الوقت
    /// (٢ ثريد) الاتنين بيقعدوا يستنوا شغل مصفوف وراهم في نفس المجمّع، فمافيش
    /// ثريد فاضي يشغّله — يعني الفحصين بيقعدوا للمهلة كلها وبعدين يفشلوا.
    /// الفصل ده بيمنع الاستنى الدائري من أصله: المستدعي في مجمّع، والمنفّذ في
    /// مجمّع تاني، ومحدش بيستنى شغل مصفوف وراه.
    /// ٦ ثريدات: أقصى شغل متزامن = ٢ فحص + ٢ ترجمات + مسار المكتبة، وفوقهم
    /// واحد احتياطي. المحرك نفسه لسه بيمنع أكتر من تنزيلين في نفس الوقت
    /// (`MAX_PARALLEL_DOWNLOADS`)، وده مسار منفصل.
    private val enginePool = java.util.concurrent.Executors.newFixedThreadPool(6)

    /// الإلغاء على ثريد لوحده: `cancelProbe` و`killJob` كانوا على `probePool`،
    /// فطلب الإلغاء كان بيصطف ورا الشغل اللي المفروض يلغيه.
    private val cancelPool = java.util.concurrent.Executors.newSingleThreadExecutor()

    /// مسار المكتبة القديم (`getInfo`): المكتبة مابتقبلش معرّف عملية، فمفيش
    /// طريقة نقتل بيها بايثون بعد المهلة (الفرق عن `dumpJson` اللي بيتقتل
    /// بمعرّفه). عشان كده ليه ثريد واحد لوحده، ومابنحطش عليه أكتر من محاولة
    /// واحدة في نفس الوقت: ثريد عالق هنا مايقدرش ياكل ثريدات الفحص التانية.
    private val libraryPool = java.util.concurrent.Executors.newSingleThreadExecutor()
    private val libraryBusy = java.util.concurrent.atomic.AtomicBoolean(false)

    /// شغل الترجمات: ثريدين بالكتير، ونفس الفيديو مايتكررش.
    private val captionPool = java.util.concurrent.Executors.newFixedThreadPool(2)

    /// آخر ٥ سطور من مخرجات المحرك للمحاولة الجارية: من غيرها محاولة اتقتلت
    /// بالمهلة بتسيبنا نخمّن.
    private val engineTail = java.util.ArrayDeque<String>()

    /// كود خروج آخر عملية محرك.
    private var lastEngineExit: Int = -1
    private val captionJobs: MutableSet<String> = java.util.concurrent.ConcurrentHashMap.newKeySet()
    /// أزمنة آخر فحص لكل عميل، بتظهر في صفحة الأدمن.
    @Volatile
    private var probeTimings: String = ""

    /// نوع فشل آخر محاولة فحص (من [ProbeFailure]). بيتفضّى مع كل محاولة.
    @Volatile
    private var lastAttemptKind: String = ""

    /// بداية الجلسة: التقرير بيفصل بين سطور النهارده وسطور أقدم.
    private val sessionStartedAt: Long = System.currentTimeMillis()

    /// سجل محاولات الفحص: عميل، مدة، نتيجة، وسبب مختصر منظّف.
    /// محدود (٢٠ محاولة) عشان مايكبرش مع الاستخدام، ومنفصل عن الملخص النهائي
    /// اللي بيتكتب فوقه في `lastProbeReport` — قبل كده الملخص كان بيمسح تفاصيل
    /// المحاولات، وكل مرة نحتاج نعرف مين فشل وليه ماكانش فيه أثر.
    private data class ProbeAttempt(
        val at: Long,
        val client: String,
        val ms: Long,
        val outcome: String,
        val reason: String,
        val kind: String,
    )

    private val probeHistory: MutableList<ProbeAttempt> =
        java.util.Collections.synchronizedList(ArrayList<ProbeAttempt>())

    private fun recordAttempt(
        client: String,
        ms: Long,
        outcome: String,
        reason: String = "",
        kind: String = "",
    ) {
        try {
            probeHistory.add(
                ProbeAttempt(
                    at = System.currentTimeMillis(),
                    client = client,
                    ms = ms,
                    outcome = outcome,
                    reason = Redact.text(reason).take(300),
                    // الفئة (شبكة/رفض/توكن/تحليل/محتوى) هي اللي بتجاوب
                    // «المشكلة دي شبكة ولا يوتيوب رافض ولا توكن ناقص».
                    kind = if (kind.isEmpty()) "" else ProbeFailure.describe(kind),
                )
            )
            while (probeHistory.size > 20) {
                probeHistory.removeAt(0)
            }
        } catch (t: Throwable) {
            // سجل التشخيص مايوقفش الفحص أبدًا.
        }
    }

    private fun probeHistoryText(): String {
        val copy = synchronized(probeHistory) { probeHistory.toList() }
        // التوقيت الكامل (تاريخ + ساعة) وفاصل واضح بين الجلسة والقديم: قبل
        // كده كان الساعة بس، وسطر من إمبارح كان شكله سطر من دلوقتي.
        val format = java.text.SimpleDateFormat("yyyy-MM-dd HH:mm:ss", java.util.Locale.US)
        val header = "session started " + format.format(java.util.Date(sessionStartedAt))
        if (copy.isEmpty()) {
            // فحص لسه ماوصلش للسجل؟ بنقول إحنا واقفين فين بدل «مفيش فحص».
            return header + "\n(no probe attempt recorded this session; last stage: " +
                lastStage.ifEmpty { "-" } + ")"
        }
        return header + "\n" + copy.joinToString("\n") { attempt ->
            format.format(java.util.Date(attempt.at)) + " " + attempt.client +
                " " + attempt.ms + "ms " + attempt.outcome +
                (if (attempt.kind.isEmpty()) "" else " [" + attempt.kind + "]") +
                (if (attempt.reason.isEmpty()) "" else " :: " + attempt.reason)
        }
    }

    // خط زمني لمسار «شاهد دلوقتي» بس: كل مرحلة ووقتها من أول الطلب.
    // الهدف قياس، مش تغيير سلوك: من غير الأرقام دي أي كلام عن البطء تخمين.
    @Volatile
    private var prepareTimeline: String = ""

    /// آخر محاولة تنزيل: المرحلة اللي وقفت عندها، الـselector اللي اتستخدم،
    /// والخطأ الخام. صفحة الأدمن هي اللي بتقرا التلاتة دول.
    @Volatile
    private var lastStage: String = ""
    @Volatile
    private var lastSelector: String = ""
    @Volatile
    private var lastErrorText: String = ""

    /// آخر سطر طلع من المحرك أثناء الفحص. لما المهلة تقتل العملية، السطر ده
    /// هو اللي بيقول السبب الحقيقي (رفض، بوت تشيك، شبكة) بدل «timeout».
    @Volatile
    private var lastEngineLine: String = ""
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

        /// تسامح مدة القص بالنسخ: النسخ بيبدأ من أقرب keyframe، فالثواني
        /// الزيادة طبيعية؛ أكتر من كده معناه إن الملف مش اللي طلبناه.
        const val COPY_TOLERANCE_SECONDS = 3

        /// الخيارات الإضافية المسموحة. أي مفتاح تاني بيتجاهل.
        ///
        /// فلاجز الترجمة رجعت هنا بعد ما اتأكدنا من جهازه إن مسار التطبيق
        /// لوحده مابينزّلش ملف الترجمة: تنزيل كامل خلص ومفيش .srt على الجهاز.
        /// المحرك هو اللي بينزّل الملف، و--ignore-errors هي اللي بتمنع 429
        /// على الترجمة إنه يرمي الفيديو اللي نزل.
        // القص اتشال من المحرك خلاص: التنزيل دايمًا كامل والتطبيق بيقص
        // محليًا على ملف الـ00:00 بتاعه. الشريحة المبدوءة من الصفر اللي
        // كان المحرك بيرجّعها كانت بتخلّي أي قص بعدها يقص حتة تانية.
        val allowedExtraOptions = setOf(
            "--write-subs",
            "--write-auto-subs",
            "--sub-langs",
            "--convert-subs",
            "--sub-format",
        )

        /// أقصى عدد تنزيلات في نفس الوقت. الواجهة بتحصر الاختيار في ١ إلى ٥،
        /// والرقم هنا لازم يفضل مساوي أو أكبر.
        // تنزيلين في نفس الوقت بالكتير: كل تنزيل فيه بايثون وffmpeg، وأكتر
        // من كده على جهاز متوسط بيخلّي النظام يقتل العملية (OOM).
        // سقف المحرك. المستخدم بيظبطه من إعدادات التنزيل (١..٥)، والقيمة
        // دي هي الحد الأقصى اللي الطابور بيبعته.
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
            // فحص يوتيوب من غير المحرك: NewPipeExtractor بيقرأ الصفحة بنفسه.
            "nativeProbe" -> nativeProbe(call, result)
            // تشخيص رابط ميديا فشل المشغّل فيه (طلب واحد صغير، مش مسار تشغيل).
            "probeStream" -> probeStream(call, result)
            "networkType" -> networkType(result)
            // تنزيل صف من رد InnerTube: مسارين + دمج بـffmpeg + نشر.
            "downloadMerged" -> downloadMerged(call, result)
            "download" -> download(call, result)
            "cancel" -> cancel(call.argument<String>("jobId"), result)
            // إلغاء الفحص الشغّال من زرار «إلغاء» في بلوك الانتظار: بيقتل
            // عملية الفحص بس، ومابيقربش أي تنزيل.
            "cancelProbe" -> {
                // بنلغي كل الفحوص الشغالة (واحد في العادي): كل واحد ليه
                // معرّفه، فالإلغاء مايقدرش يلمس فحص تاني ولا تنزيل.
                val ids = activeProbeIds.toList()
                if (ids.isNotEmpty()) {
                    cancelPool.execute {
                        for (id in ids) {
                            try {
                                YoutubeDL.getInstance().destroyProcessById(id)
                            } catch (t: Throwable) {
                                lastProbeReport += "\ncancelProbe failed: " + (t.message ?: "")
                            }
                        }
                    }
                }
                result.success(null)
            }
            "pause" -> pause(call.argument<String>("jobId"), result)
            "search" -> search(call, result)
            "playlist" -> playlist(call, result)
            "openFile" -> openFile(call, result)
            "shareFile" -> shareFile(call, result)
            // مشاركة نص (تقرير الأدمن) من غير ملف: المستخدم بيبعته زي أي نص.
            "shareText" -> shareText(call, result)
            "engine" -> engine(result)
            "engineVersion" -> engineVersion(result)
            // تسخين المحرك: python + ffmpeg بيتجهزوا قبل ما المستخدم يدوس
            // تنزيل، عشان أول حدث تقدّم ييجي بدري بدل صف واقف على 0%.
            "warmup" -> warmup(result)
            "updateEngine" -> updateEngine(result)
            "deviceInfo" -> deviceInfo(result)
            "appInfo" -> appInfo(result)
            "installApk" -> installApk(call, result)
            "defaultFolder" -> defaultFolderSafe(result)
            "saveFolders" -> saveFoldersSafe(result)
            // ترجمة نزلت مع الفيديو: بنحطها جنب الملف في Movies/Safi.
            "publishSubtitle" -> publishSubtitle(call, result)
            "embedSidecar" -> embedSidecar(call, result)
            "publishFile" -> publishFile(call, result)
            // نص الترجمة الكامل كملف .txt في Documents/Safi، مش في مجلد
            // الفيديو: ده مستند بيتقرا، مش وسائط.
            "publishText" -> publishText(call, result)
            "publishTextTo" -> publishTextTo(call, result)
            // فتح ملف نصي بمساره أو بالـcontent URI اللي رجع من publishText.
            "openTextFile" -> openTextFile(call, result)
            // قراءة ملف نصي (مسار عادي أو content URI) للقارئ جوّه التطبيق.
            "readTextFile" -> readTextFile(call, result)
            "burnSubtitles" -> burnSubtitles(call, result)
            "trimVideo" -> trimVideo(call, result)
            // حفظ النص والترجمة كملف في Download/«مجلد الترجمات».
            "exportSubtitle" -> exportSubtitle(call, result)
            // مدة ملف على القرص: القص بعد التنزيل بيتأكد بيها إن المقطع
            // اتقص فعلًا، مش بيفترض إن المحرك نفّذ الأقسام.
            "fileDurationSeconds" -> {
                val path = call.argument<String>("path") ?: ""
                val seconds = if (path.isEmpty()) null else probeDurationSeconds(File(path))
                result.success(seconds)
            }
            // أبعاد الصورة الفعلية: الكابشن المرسوم بيتعمل بمقاسها بالظبط.
            // صورة من الملف نفسه: بعد القص الملف بقى غيره، والصورة اللي
            // على الصف كانت أول فريم الفيديو الكامل. مقاسها وأول فريم منها
            // مش بتاع المقطع.
            "videoThumbnail" -> {
                val path = call.argument<String>("path") ?: ""
                result.success(if (path.isEmpty()) null else videoThumbnail(File(path)))
            }
            // مسار الملف الحقيقي لمرجع content://، أو null. المشغّل جوه
            // التطبيق محتاج مسار؛ لو العمود _data مش متاح (SAF) بنرجع null
            // والواجهة بتفتح المرجع في تطبيق تاني بدل ما تفشل.
            "resolvePath" -> {
                val reference = call.argument<String>("path") ?: ""
                val resolved = when {
                    reference.startsWith("content://") ->
                        mediaDataPath(reference).ifEmpty { null }
                    // مسار نسبي من نسخة قديمة (Movies/Safi/x.mp4): بنحلّه
                    // على جذر التخزين الخارجي. قبل كده كان بيرجّع null
                    // والواجهة تفتحه في تطبيق تاني بدل المشغّل.
                    !reference.startsWith("/") && reference.isNotBlank() -> {
                        val absolute = File(
                            android.os.Environment.getExternalStorageDirectory(),
                            reference,
                        )
                        if (absolute.exists()) absolute.absolutePath else null
                    }
                    else -> null
                }
                result.success(resolved)
            }
            // وجود الملف بأي مرجع، لفحص الخزنة.
            "fileExists" -> {
                result.success(fileExistsAny(call.argument<String>("path") ?: ""))
            }
            "videoSize" -> {
                val path = call.argument<String>("path") ?: ""
                val size = if (path.isEmpty()) null else probeVideoSize(File(path))
                result.success(size)
            }
            "extractAudio" -> extractAudio(call, result)
            "vaultMove" -> vaultMove(call, result)
            "vaultRestore" -> vaultRestore(call, result)
            "cancelBurn" -> { hardSubCancelled = true; result.success(null) }
            "storage" -> storage(result)
            // Dart بيبلّغ الأثر بمعرّف المحاولة، عشان سطور الجافا والسطور
            // الأصلية تتجمع تحت نفس trace.
            "setPlayTraceId" -> {
                PlayTraceNative.begin(call.argument<String>("id") ?: "-")
                result.success(null)
            }
            // سطر جاهز من Dart: بيتحط في نفس أثر التشغيل، فالتقرير يبقى صورة
            // كاملة (Dart + Kotlin) بدل نص الصورة.
            "appendPlayTrace" -> {
                PlayTraceNative.appendRaw(call.argument<String>("line") ?: "")
                result.success(null)
            }
            "diagnostics" -> diagnostics(result)
            "exportDiagnostics" -> exportDiagnostics(result)
            "cleanupTemp" -> cleanupTemp(result)
            "openFolder" -> openFolder(
                call.argument<Boolean>("isAudio") ?: false,
                call.argument<String>("target") ?: "",
                result,
            )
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
        // دول نفس حالات «الفيديو مش متاح» اللي في الواجهة: إعادة المحاولة
        // عليهم مالهاش معنى. «sign in to confirm» مش منهم: ده تقييد مؤقت من
        // يوتيوب وبيتحل بمحرك أحدث أو بانتظار، فسايبينه يجرب تاني.
        return listOf(
            "private video",
            "video unavailable",
            "this video is unavailable",
            "has been removed",
            "no longer available",
            "members-only",
            "members only",
            "age-restricted",
            "age restricted",
            "not available in your country",
            "geo restricted",
            "geo-restricted",
            "http error 404",
            "is not a valid url",
            "unsupported url",
        ).any { text.contains(it) }
    }

    /// هل ffmpeg متفكّك وجاهز فعلًا؟ الدمج بيعتمد عليه، والفحص هنا قبل ما
    /// نبدأ تنزيل كبير بدل ما نكتشف المشكلة بعد جيجابايت.
    /// ffmpeg جاهز للدمج فعلًا؟
    ///
    /// المكتبة بتحط `--ffmpeg-location` على `packages/ffmpeg/usr/bin`، والـAAR
    /// بيفك `usr/lib` بس. على جهاز المستخدم (تقرير الأدمن) المجلد ده مفيهوش
    /// أي ملف تنفيذي، فالمحرك بياخد مسار فاضي والدمج مستحيل — والتطبيق كان
    /// بيقول «ffmpeg: true» لأنه بيبص على `libffmpeg.so` في مجلد المكتبات.
    /// دلوقتي بنتأكد من المسار اللي المكتبة بتستخدمه فعلًا.
    private fun ffmpegReady(): Boolean = ensureLibraryFfmpegBinary()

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
        // على بعض الأجهزة الفك بيوقف في النص: usr/lib بيتفك كله وusr/bin
        // مايتفكّش، والمكتبة بعد كده بتفتكر إنها فكّت خلاص (المجلد موجود) فمش
        // بتحاول تاني. لو الملف التنفيذي مش موجود، بنمسح المجلد ونفكّه من جديد.
        val packages = File(File(context.noBackupFilesDir, "youtubedl-android"), "packages")
        val ffmpegDir = File(packages, "ffmpeg")
        // أرشيف المكتبة (libffmpeg.zip.so في الـAAR) بيفك `usr/lib` بس — مفيش
        // `usr/bin` خالص. الفحص القديم كان بيدوّر على usr/bin، فكان بيفشل كل
        // مرة، وبنمسح ٧٥ ميجا ونفكّهم من جديد مع كل تشغيل للتطبيق.
        // العلامة الصح هي مكتبة فك الترميز نفسها.
        val libDir = File(ffmpegDir, "usr/lib")
        // الفك خلص فعلًا؟ لازم المكتبات (usr/lib) *و* الملف التنفيذي اللي
        // بنشغّله. الاعتماد على المكتبات لوحدها كان بيخلّينا نفكّر إن كل حاجة
        // تمام والدمج مستحيل.
        val hasBinary = try {
            libDir.list()?.any { it.startsWith("libavcodec.so") } == true &&
                ffmpegBinary() != null
        } catch (t: Throwable) {
            false
        }
        if (ffmpegDir.exists() && !hasBinary) {
            try {
                ffmpegDir.deleteRecursively()
            } catch (t: Throwable) {
                // مش قادرين نمسح: هنحاول نفكّ فوق الموجود.
            }
        }
        try {
            FFmpeg.getInstance().init(context)
        } catch (t: Throwable) {
            try {
                FFmpeg.getInstance().init(context)
            } catch (again: Throwable) {
                // مفيش ffmpeg: هنشتغل من غيره، والتنزيل بملف واحد بيفضل شغّال.
            }
        }
        // المجلد اللي المكتبة بتشاور عليه بيفضل من غير ملف تنفيذي على أجهزة
        // كتير: بنحط الملف اللي التطبيق شايله فيه.
        ensureLibraryFfmpegBinary()
    }

    /// الملف التنفيذي لـffmpeg: نفس الملف اللي المكتبة بتوصّله للمحرك
    /// بـ`--ffmpeg-location`.
    ///
    /// قبل كده كنا بندوّر في `packages/ffmpeg/usr/bin` بس، والحزمة
    /// (`youtubedl-android:ffmpeg`) بتفكّ `usr/lib` بس — فالدالة كانت بترجّع
    /// null دايمًا، و`muxSubtitleInto` كانت بترجع «مش مدعوم» والترجمة
    /// مابتتدمجش أبدًا. المصدر الحقيقي هو `libffmpeg.so` في مجلد المكتبات
    /// الأصلية للتطبيق (اللي جاي من jni في الـAAR).
    ///
    /// وبنضمن إنه قابل للتنفيذ: بعض الأجهزة بتفكّ المكتبات بصلاحية قراءة بس.
    /// الملف التنفيذي الوحيد اللي أندرويد بيسمح بتشغيله: اللي جوه
    /// `nativeLibraryDir`. أندرويد ١٠+ مع targetSdk ٢٩+ بيمنع `execve` على
    /// أي ملف تحت `/data/user/0/...` (SELinux W^X)، فالنسخة اللي تحت
    /// `packages/ffmpeg/usr/bin` بتفشل بـ EACCES في حدود ٥٠ مللي — وده
    /// بالظبط اللي كان بيوقّع الإظهار والدمج. مكتبة youtubedl-android نفسها
    /// بتنجح لأنها بتشغّل الملف اللي في مجلد المكتبات الأصلية.
    private fun ffmpegExecutable(): File? {
        val native = try {
            // النسخة اللي جنبها مكتباتها: السكربت بيحطها في jniLibs باسم
            // libffmpeg_pp.so عشان AGP يحزمها (بيحزم `*.so` بس) وبتطلب
            // المكتبات بأسماء موجودة في نفس المجلد.
            val patched = File(context.applicationInfo.nativeLibraryDir, "libffmpeg_pp.so")
            if (patched.isFile && patched.length() > 0L) {
                patched
            } else {
                File(context.applicationInfo.nativeLibraryDir, "libffmpeg.so")
            }
        } catch (_: Throwable) {
            null
        }
        if (native != null) {
            try {
                if (native.isFile && native.length() > 0L &&
                    (native.canExecute() || native.setExecutable(true))
                ) {
                    return native
                }
            } catch (_: Throwable) {
            }
        }
        return ffmpegBinary()
    }

    /// مسار المكتبات لـffmpeg.
    ///
    /// **حزمة ffmpeg لوحدها مش كفاية.** readelf على اللي بيتنزّل فعلًا بيقول
    /// إن libavformat/libavcodec/libavfilter بيعتمدوا على مكتبات **مش موجودة
    /// في أرشيف ffmpeg خالص**:
    ///   libexpat.so.1      ← libfontconfig ← libbluray ← libavformat
    ///   libcrypto.so.3     ← libssh ← libavformat
    ///   libc++_shared.so   ← libx265 ← libavcodec
    ///   libandroid-support.so        ← libunistring ← libgnutls
    ///   libandroid-posix-semaphore.so ← libx265
    /// الخمسة دول موجودين في **حزمة python** (`packages/python/usr/lib`) لأن
    /// youtubedl-android بيفكّها في نفس المكان. من غيرهم اللينكر بيفشل بـ
    /// `CANNOT LINK EXECUTABLE … library "libexpat.so.1" not found` والإظهار
    /// والدمج مايشتغلوش أبدًا. فالمسار بقى فيه الاتنين.
    private fun ffmpegLibraryPath(): String {
        // الترتيب مهم: nativeLibraryDir الأول. المكتبات اللي فحصناها (16 ك.ب
        // وتغطية رموز) هي اللي في المجلد ده، ومكتبة youtubedl-android بتفك
        // نسخة libc++_shared.so خاصة بيها في packages/python/usr/lib وقت
        // التشغيل — لو المسار ده جه الأول، العملية بتاخد نسخة تانية غير اللي
        // اتفحصت. المجلدات التانية بتفضل بعده للمكتبات اللي مش بنشحنها.
        val parts = ArrayList<String>(3)
        try {
            parts.add(context.applicationInfo.nativeLibraryDir)
        } catch (_: Throwable) {
        }
        for (dir in libraryDirs()) {
            if (dir.isDirectory && dir.absolutePath !in parts) {
                parts.add(dir.absolutePath)
            }
        }
        return parts.joinToString(":")
    }

    /// مجلدات `usr/lib` اللي اللينكر محتاجها: ffmpeg الأول (النسخ الصح من
    /// مكتباته) وبعده python (المكتبات المشتركة الناقصة).
    private fun libraryDirs(): List<File> {
        val packages = File(File(context.noBackupFilesDir, "youtubedl-android"), "packages")
        return listOf(
            File(File(packages, "ffmpeg"), "usr/lib"),
            File(File(packages, "python"), "usr/lib"),
        )
    }

    /// معدل البت لمشفّر الجهاز: mediacodec مابياخدش crf، فبنختار رقم معقول
    /// حسب الدقة. الهدف جودة قريبة من crf23 لـx264 مش مطابقة ليها.
    private val burnBitrate: String
        get() {
            val h = burnTargetHeight
            return when {
                h >= 1080 -> "8M"
                h >= 720 -> "5M"
                h >= 480 -> "2500k"
                else -> "1500k"
            }
        }

    /// آخر دقة مطلوبة من الواجهة (طول الجودة المختارة)، ٠ لو مش معروفة.
    @Volatile private var burnTargetHeight = 0

    /// ffprobe: نفس فكرة ffmpeg — الملف التنفيذي في nativeLibraryDir وبس
    /// (أندرويد بيمنع التنفيذ من مساحة التطبيق).
    private fun ffprobeBinary(): File? {
        val patched = File(context.applicationInfo.nativeLibraryDir, "libffprobe_pp.so")
        if (patched.isFile && patched.length() > 0L) return patched
        val native = File(context.applicationInfo.nativeLibraryDir, "libffprobe.so")
        return if (native.isFile) native else null
    }

    private fun ffmpegBinary(): File? {
        val candidates = ArrayList<File>(4)
        // الملف التنفيذي في nativeLibraryDir الأول: أندرويد بيمنع تنفيذ أي
        // ملف من مساحة التطبيق (W^X)، فمسار المكتبة تحت no_backup بيتفتح
        // للقراءة بس ومابيتنفذش، حتى لو canExecute قال آه.
        candidates.add(File(context.applicationInfo.nativeLibraryDir, "libffmpeg_pp.so"))
        candidates.add(File(context.applicationInfo.nativeLibraryDir, "libffmpeg.so"))
        candidates.add(libraryFfmpegPath())
        val packages = File(File(context.noBackupFilesDir, "youtubedl-android"), "packages")
        val ffmpegDir = File(packages, "ffmpeg")
        // مسار المكتبة الحديث + مسار قديم فكّ تنفيذي في usr/bin.
        candidates.add(File(ffmpegDir, "ffmpeg"))
        try {
            File(ffmpegDir, "usr/bin").listFiles()?.sortedBy { it.name }?.let { candidates.addAll(it) }
        } catch (t: Throwable) {
            // مجلد مش موجود: بنكمل بالمرشحين التانيين.
        }
        for (file in candidates) {
            try {
                if (!file.isFile || file.length() <= 0L) continue
                if (!file.canExecute() && !file.setExecutable(true)) continue
                return file
            } catch (t: Throwable) {
                continue
            }
        }
        return null
    }

    /// مرشّحو ffmpeg للتنفيذ من عندنا، مرتّبين: الملف اللي في
    /// `nativeLibraryDir` هو الوحيد اللي أندرويد بيسمح بتشغيله من مساحة
    /// التطبيق (منع W^X على أندرويد ١٠+). مسار المكتبة تحت `no_backup`
    /// موجود و`canExecute` بيرجّع true عليه، لكن `exec` بيفشل عليه بـ
    /// EACCES — وده اللي كان بيوقّع الإظهار والدمج مع إن ffmpeg شغّال جوه
    /// المحرك. فبنحاول كل المرشّحين بالترتيب بدل ما نصدّق أول واحد.
    private fun ffmpegCandidates(): List<File> {
        val out = ArrayList<File>(4)
        ffmpegExecutable()?.let { out.add(it) }
        try {
            out.add(File(context.applicationInfo.nativeLibraryDir, "libffmpeg.so"))
        } catch (_: Throwable) {
        }
        val packages = File(File(context.noBackupFilesDir, "youtubedl-android"), "packages")
        val ffmpegDir = File(packages, "ffmpeg")
        out.add(File(ffmpegDir, "ffmpeg"))
        try {
            File(ffmpegDir, "usr/bin").listFiles()?.sortedBy { it.name }?.let { out.addAll(it) }
        } catch (_: Throwable) {
        }
        return out.filter { file ->
            try {
                file.isFile && file.length() > 0L && (file.canExecute() || file.setExecutable(true))
            } catch (_: Throwable) {
                false
            }
        }
    }

    /// وصف كامل للاستثناء مع سلسلة أسبابه: الرسالة المقطوعة كانت بتخفي
    /// السبب الحقيقي (Permission denied / No such file / error=13).
    private fun describeThrowable(t: Throwable): String {
        val parts = ArrayList<String>(4)
        var current: Throwable? = t
        var depth = 0
        while (current != null && depth < 4) {
            val message = current.message ?: "-"
            parts.add(current.javaClass.simpleName + ": " + message)
            val next = current.cause
            current = if (next === current) null else next
            depth++
        }
        return parts.joinToString(" <- ").take(500)
    }

    private fun ffmpegPackageDir(): File =
        File(File(File(context.noBackupFilesDir, "youtubedl-android"), "packages"), "ffmpeg")

    /// أرشيف ffmpeg اللي المكتبة بتفكّه فيه ملفات soname صغيرة (٢١-٢٤ بايت)
    /// بدل ما تكون لينكات: `libavdevice.so.61` بيبقى ملف نصي جوّاه اسم الملف
    /// الحقيقي `libavdevice.so.61.3.100`. اللينكر بيقرا الملف الصغير ويلاقيه
    /// مش ELF فيقول «library not found» — وده سبب فشل الإظهار والدمج على
    /// أندرويد. بنستبدل كل ملف صغير بالنسخة الحقيقية منه مرة واحدة.
    @Volatile private var ffmpegLibsRepaired = false

    private fun repairFfmpegLibs(): Int {
        if (ffmpegLibsRepaired) return 0
        synchronized(this) {
            if (ffmpegLibsRepaired) return 0
            var fixed = 0
            val libDir = File(ffmpegPackageDir(), "usr/lib")
            // نفس المشكلة بتحصل في حزمة python (libexpat.so.1 و libcrypto.so
            // فيها ملفات soname صغيرة)، والاتنين بيتصلّحوا مع بعض.
            for (dir in libraryDirs()) repairPlaceholders(dir)
            try {
                libDir.listFiles()?.forEach { file ->
                    try {
                        // أي ملف صغير جدًا (أقل من ٢٥٦ بايت) نصّه اسم ملف
                        // تاني موجود جنبه: ده العنصر الناقص اللي كان بيخلي
                        // الرابط يفشل. الحد واسع عن قصد عشان يشمل أي مكتبة
                        // تانية (libx264.so.164، libz.so.1 …) مش الأسماء
                        // الثمانية اللي كنا عارفينها.
                        if (!file.isFile || file.length() >= 256L) return@forEach
                        val targetName = file.readText(Charsets.UTF_8).trim()
                        if (targetName.isEmpty() || targetName.length > 120) return@forEach
                        if (targetName.contains('/') || targetName.contains('\n')) return@forEach
                        // ملف بيشاور على نفسه: كتابة نفسه جواه بتلفّ وتضيّع
                        // الملف. بنتخطاه.
                        if (targetName == file.name) return@forEach
                        val target = File(libDir, targetName)
                        if (!target.isFile || target.length() < 4096L) return@forEach
                        file.writeBytes(target.readBytes())
                        file.setReadable(true, false)
                        fixed++
                    } catch (_: Throwable) {
                    }
                }
            } catch (_: Throwable) {
            }
            ffmpegLibsRepaired = true
            if (fixed > 0) {
                PlayTraceNative.mark(
                    "FFMPEG_LIBS_REPAIRED",
                    mapOf("fixed" to fixed.toString(), "dir" to libDir.absolutePath),
                )
            }
            return fixed
        }
    }

    /// بيمشي على مكتبات مجلد واحد: كل ملف أقل من ٢٥٦ بايت نصّه اسم ملف تاني
    /// موجود جنبه (نتيجة إن الـunzip كتب اللينكات كنص) بيتستبدل بنسخة من
    /// الملف الحقيقي. بيرجّع عدد اللي اتصلّح.
    private fun repairPlaceholders(libDir: File): Int {
        if (!libDir.isDirectory) return 0
        var fixed = 0
        try {
            libDir.listFiles()?.forEach { file ->
                try {
                    if (!file.isFile || file.length() >= 256L) return@forEach
                    val targetName = file.readText(Charsets.UTF_8).trim()
                    if (targetName.isEmpty() || targetName.length > 120) return@forEach
                    if (targetName.contains('/') || targetName.contains('\n')) return@forEach
                    if (targetName == file.name) return@forEach
                    val target = File(libDir, targetName)
                    if (!target.isFile || target.length() < 4096L) return@forEach
                    file.writeBytes(target.readBytes())
                    file.setReadable(true, false)
                    fixed++
                } catch (_: Throwable) {
                }
            }
        } catch (_: Throwable) {
        }
        if (fixed > 0) {
            PlayTraceNative.mark(
                "FFMPEG_LIBS_REPAIRED",
                mapOf("fixed" to fixed.toString(), "dir" to libDir.absolutePath),
            )
        }
        return fixed
    }

    /// أول مرشّح بيتنفّذ فعلًا ويرد `ffmpeg version`: بيتجرّب مرة واحدة في
    /// العمر، وبيرجّع كمان سبب فشل الباقي (بما فيه اسم المكتبة الناقصة).
    @Volatile private var ffmpegWorking: File? = null
    @Volatile private var ffmpegChecked = false
    @Volatile private var ffmpegCheckError: String = "-"

    @Synchronized
    private fun workingFfmpeg(): File? {
        if (ffmpegChecked) return ffmpegWorking
        val fixed = repairFfmpegLibs()
        val failures = StringBuilder()
        for (candidate in ffmpegCandidates()) {
            val log = File(context.cacheDir, "ffmpeg-check-" + System.currentTimeMillis() + ".log")
            try {
                val builder = ProcessBuilder(candidate.absolutePath, "-version")
                    .redirectErrorStream(true)
                    .redirectOutput(log)
                builder.environment()["LD_LIBRARY_PATH"] = ffmpegLibraryPath()
                val process = builder.start()
                val done = process.waitFor(8, java.util.concurrent.TimeUnit.SECONDS)
                if (!done) process.destroyForcibly()
                val output = readTextOrEmpty(log)
                val version = output.contains("ffmpeg version")
                if (done && process.exitValue() == 0 && version) {
                    ffmpegWorking = candidate
                    ffmpegChecked = true
                    PlayTraceNative.mark(
                        "FFMPEG_EXEC",
                        mapOf(
                            "ok" to "1",
                            "path" to candidate.absolutePath,
                            "repaired" to fixed.toString(),
                        ),
                    )
                    return candidate
                }
                val missing = Regex("library \"([^\"]+)\"").find(output)?.groupValues?.get(1)
                if (failures.isNotEmpty()) failures.append(" | ")
                failures.append(candidate.absolutePath)
                    .append(" exit=").append(if (done) process.exitValue().toString() else "timeout")
                    .append(" lib=").append(missing ?: "-")
                    .append(" head=").append(lastMeaningfulLine(output).take(120))
            } catch (t: Throwable) {
                if (failures.isNotEmpty()) failures.append(" | ")
                failures.append(candidate.absolutePath).append(" → ").append(describeThrowable(t))
            } finally {
                log.delete()
            }
        }
        ffmpegChecked = true
        ffmpegWorking = null
        ffmpegCheckError = failures.toString().take(1200)
        PlayTraceNative.mark(
            "FFMPEG_EXEC",
            mapOf("ok" to "0", "repaired" to fixed.toString(), "detail" to ffmpegCheckError.take(900)),
        )
        return null
    }

    private class FfmpegRun(val process: Process?, val error: String)

    /// بيشغّل ffmpeg من أول مرشّح يقبل التنفيذ. مفيش `directory()` خالص:
    /// كل مسار بيتبعت مطلق، عشان `ProcessBuilder.directory` كان بيخلّي
    /// التنفيذ يفشل على أندرويد.
    private fun startFfmpeg(
        args: List<String>,
        logFile: File,
        env: Map<String, String> = emptyMap(),
    ): FfmpegRun {
        // المرشّح اللي بيتنفّذ فعلًا: بيتحدد مرة واحدة بنداء `ffmpeg -version`،
        // وفشل اللينكر (مكتبة ناقصة) بيبان هناك بدل ما يبان كأن ffmpeg
        // اشتغل وطلع بكود ١.
        val binary = workingFfmpeg() ?: return FfmpegRun(null, ffmpegCheckError)
        return try {
            val builder = ProcessBuilder(listOf(binary.absolutePath) + args)
                .redirectErrorStream(true)
                .redirectOutput(logFile)
            builder.environment()["LD_LIBRARY_PATH"] = ffmpegLibraryPath()
            for ((key, value) in env) builder.environment()[key] = value
            FfmpegRun(builder.start(), "")
        } catch (t: Throwable) {
            FfmpegRun(null, describeThrowable(t))
        }
    }

    /// بيقرأ ملف تقدّم ffmpeg ويبعت نسبة على الصف طول ما العملية شغالة.
    ///
    /// القص بالنسخ بلا إعادة ترميز بيخلص في ثانية، لكن إعادة الترميز أو
    /// ظهور الترجمة ممكن ياخدوا دقايق، والشريط الواقف على ٩٩ كان بيبان
    /// كأن التطبيق علّق.
    private fun watchTrimProgress(
        progressFile: File,
        process: Process,
        jobId: String,
        targetSeconds: Int,
    ) {
        if (jobId.isEmpty() || targetSeconds <= 0) return
        val watcher = Thread {
            var lastPercent = -1.0
            try {
                while (process.isAlive) {
                    try {
                        Thread.sleep(250)
                    } catch (_: InterruptedException) {
                        Thread.currentThread().interrupt()
                        return@Thread
                    }
                    try {
                        if (!progressFile.isFile) continue
                        // القارئ بيتعامل مع out_time_us وout_time_ms (الاتنين
                        // ميكروثانية) ومع N/A اللي ffmpeg بيكتبها في الأول.
                        val micros =
                            TrimProgress.parseMicros(readTextOrEmpty(progressFile)) ?: continue
                        val percent = TrimProgress.percent(micros, targetSeconds) ?: continue
                        if (percent - lastPercent < 1.0) continue
                        lastPercent = percent
                        val clamped = percent.coerceIn(0.0, 99.0)
                        // القناة لازم تتنادى من الـmain looper: النداء من
                        // ثريد تاني بيرمي في وقت التشغيل.
                        mainHandler.post {
                            events?.success(
                                mapOf(
                                    "jobId" to jobId,
                                    "status" to "processing",
                                    "stage" to "trim",
                                    "percent" to clamped,
                                )
                            )
                        }
                    } catch (_: Throwable) {
                        // ملف بيتمسح أو سطر ناقص: بنكمّل، مفيش داعي نفشل القص.
                    }
                }
            } finally {
                // الثريد بيقف مع العملية (أو مع الإلغاء)، والـfinally بتسجّل
                // آخر نسبة وصلت: لو القص طال والصف وقف في مكان، الرقم ده
                // بيقول فين بالظبط.
                PlayTraceNative.mark(
                    "TRIM_PROGRESS_END",
                    mapOf(
                        "jobId" to jobId,
                        "last" to lastPercent.toInt().toString(),
                        "alive" to (if (process.isAlive) "1" else "0"),
                    ),
                )
            }
        }
        watcher.isDaemon = true
        watcher.start()
    }

    /// مسار جوّه فلتر ffmpeg: النقطتين والشرطة المايلة بيقسموا الخيارات.
    private fun filterPath(file: File): String = file.absolutePath
        .replace("\\", "\\\\")
        .replace(":", "\\:")
        .replace("'", "\\'")

    /// المسار اللي المكتبة بتحط عليه `--ffmpeg-location`: لازم يكون فيه
    /// ملف تنفيذي اسمه `ffmpeg`.
    private fun libraryFfmpegPath(): File {
        val packages = File(File(context.noBackupFilesDir, "youtubedl-android"), "packages")
        return File(File(packages, "ffmpeg"), "usr/bin/ffmpeg")
    }

    /// بينشئ `usr/bin/ffmpeg` من الملف التنفيذي اللي التطبيق شايله أصلًا.
    ///
    /// ليه مش بنضيف إحنا `--ffmpeg-location`؟ لأن المكتبة بتضيف خيارها بعد
    /// خياراتنا (executeImpl)، فاللي بياخده المحرك هو بتاعها. فبنصلّح مكانه
    /// بدل ما نتخانق معاه.
    private fun ensureLibraryFfmpegBinary(): Boolean {
        val target = libraryFfmpegPath()
        try {
            if (target.isFile && target.length() > 0L && target.canExecute()) return true
            val source = File(context.applicationInfo.nativeLibraryDir, "libffmpeg.so")
            if (!source.isFile || source.length() <= 0L) return false
            target.parentFile?.mkdirs()
            source.copyTo(target, overwrite = true)
            target.setExecutable(true)
            val ok = target.isFile && target.length() > 0L && target.canExecute()
            lastProbeReport += "\nffmpeg: materialised " + target.absolutePath + " ok=" + ok
            return ok
        } catch (t: Throwable) {
            lastProbeReport += "\nffmpeg: materialise failed: " + (t.message ?: "").take(200)
            return false
        }
    }

    /// بيدمج الترجمة جوّه الفيديو بنسخ مباشر (من غير إعادة ترميز).
    ///
    /// mp4 → mov_text، mkv → srt. webm وأي حاوية تانية بترجّع null، وساعتها
    /// الترجمة بتتنشر كملف جنب الفيديو. الملف الأصلي بيتبدّل بالنسخة
    /// المدمجة بنفس الاسم، فالنشر بيطلع بنفس الاسم اللي المستخدم متوقعه.
    private fun muxSubtitleInto(video: File, subtitle: File): File? {
        val ext = video.extension.lowercase()
        if (ext != "mp4" && ext != "mkv") return null
        if (ffmpegExecutable() == null) return null
        val temp = File(video.parentFile, video.nameWithoutExtension + ".mux." + ext)
        if (temp.exists()) temp.delete()
        val subtitleCodec = if (ext == "mp4") "mov_text" else "srt"
        val command = listOf(
            "-y",
            "-loglevel", "error",
            "-i", video.absolutePath,
            "-i", subtitle.absolutePath,
            "-map", "0",
            "-map", "1",
            "-c:v", "copy",
            "-c:a", "copy",
            "-c:s", subtitleCodec,
            temp.absolutePath,
        )
        val muxLog = File(context.cacheDir, "mux-" + System.currentTimeMillis() + ".log")
        return try {
            val started = startFfmpeg(command, muxLog)
            val process = started.process
            if (process == null) {
                lastProbeReport += "\nmux exec failed: " + started.error
                muxLog.delete()
                temp.delete()
                return null
            }
            val finished = process.waitFor(25, java.util.concurrent.TimeUnit.SECONDS)
            if (!finished) {
                process.destroyForcibly()
                temp.delete()
                return null
            }
            if (process.exitValue() != 0 || !temp.exists() || temp.length() == 0L) {
                temp.delete()
                return null
            }
            // التبديل بقى في SafeReplace: الأصل بيتنقل لاسم احتياطي، والجديد
            // بياخد مكانه، ولو أي خطوة فشلت الأصل بيرجع. مفيش مسح قبل ما
            // النسخة الجديدة تتأكد.
            val replaced = SafeReplace.replace(video, temp)
            if (!replaced.ok) {
                if (replaced.note.isNotEmpty()) lastProbeReport += "\nmux: " + replaced.note
                try {
                    temp.delete()
                } catch (ignored: Throwable) {
                    // ملف مؤقت، مش مشكلة.
                }
                return null
            }
            video
        } catch (t: Throwable) {
            try {
                temp.delete()
            } catch (ignored: Throwable) {
                // ملف مؤقت، مش مشكلة.
            }
            null
        }
    }

    /// الفشل ده معناه إن يوتيوب رفض الطلب، وغالبًا المحرك قديم؟
    private fun looksLikeStaleEngine(message: String?): Boolean {
        val text = message?.lowercase() ?: return false
        return listOf(
            "http error 403",
            "403: forbidden",
            "sabr",
            "unable to download video data",
            "older than 90 days",
            "some web client",
            "nsig",
            "player response",
        ).any { text.contains(it) }
    }

    /// بيحدّث yt-dlp مرة واحدة. بيرجّع true لو الإصدار اتغيّر فعلًا.
    private fun refreshEngine(): Boolean {
        return try {
            val before = try {
                YoutubeDL.getInstance().version(context)
            } catch (t: Throwable) {
                null
            }
            YoutubeDL.getInstance().updateYoutubeDL(context, YoutubeDL.UpdateChannel.STABLE)
            val after = try {
                YoutubeDL.getInstance().version(context)
            } catch (t: Throwable) {
                null
            }
            before == null || after == null || before != after
        } catch (t: Throwable) {
            false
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
    /// نص كامل كملف `text/plain` في `Documents/Safi/<stem>.txt`.
    ///
    /// بيرجّع الـcontent URI كسلسلة، أو "" لو فشل. الفشل هنا مابيوقفش أي
    /// حاجة: الفيديو والترجمة اتحفظوا خلاص.
    /// نص كامل في مجلد النص المختار (SAF) أو الافتراضي.
    ///
    /// بيرجّع Map: ok = المسار (أو ""), err = سبب واضح (revoked/failed/empty),
    /// dir = المجلد اللي اتكتب فيه. الفشل هنا بيتقال للمستخدم بالعربي،
    /// ومفيش كتابة صامتة في مكان تاني.
    private fun publishTextTo(call: MethodCall, result: MethodChannel.Result) {
        val name = call.argument<String>("name") ?: "safi-transcript.txt"
        val text = call.argument<String>("text") ?: ""
        worker.execute {
            val map = try {
                SafiTextFolder.writeText(context, name, text)
            } catch (t: Throwable) {
                lastProbeReport += "\npublishTextTo failed: " + describeThrowable(t)
                mapOf("ok" to "", "err" to SafiTextFolder.FAILED, "dir" to "")
            }
            mainHandler.post { result.success(map) }
        }
    }

    private fun publishText(call: MethodCall, result: MethodChannel.Result) {
        val name = call.argument<String>("name") ?: "safi-transcript.txt"
        val text = call.argument<String>("text") ?: ""
        if (text.isBlank()) {
            result.success("")
            return
        }
        worker.execute {
            var uri: Uri? = null
            try {
                val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                } else {
                    MediaStore.Files.getContentUri("external")
                }
                val values = ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                    put(MediaStore.MediaColumns.MIME_TYPE, "text/plain")
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        // نفس مجلد الترجمات اللي المستخدم شايفه: Documents/
                        // Safi/الترجمات. قبل كده كان Documents/Safi، فالنص
                        // كان بيتحط جنب ملفات تانية في نفس المجلد.
                        put(MediaStore.MediaColumns.RELATIVE_PATH, TRANSCRIPTS_DIR)
                        put(MediaStore.MediaColumns.IS_PENDING, 1)
                    }
                }
                uri = context.contentResolver.insert(collection, values)
                if (uri == null) {
                    mainHandler.post { result.success("") }
                    return@execute
                }
                context.contentResolver.openOutputStream(uri)?.use { out ->
                    out.write(text.toByteArray(Charsets.UTF_8))
                    out.flush()
                } ?: run {
                    mainHandler.post { result.success("") }
                    return@execute
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    val done = ContentValues().apply {
                        put(MediaStore.MediaColumns.IS_PENDING, 0)
                    }
                    context.contentResolver.update(uri, done, null, null)
                }
                mainHandler.post { result.success(uri.toString()) }
            } catch (t: Throwable) {
                lastProbeReport += "\npublishText failed: " + describeThrowable(t)
                try {
                    uri?.let { context.contentResolver.delete(it, null, null) }
                } catch (_: Throwable) {
                }
                mainHandler.post { result.success("") }
            }
        }
    }

    /// قراءة ملف نصي: مسار عادي أو content URI من MediaStore. بيرجّع النص،
    /// أو "" لو الملف مش موجود/مش مقروء.
    private fun readTextFile(call: MethodCall, result: MethodChannel.Result) {
        val target = call.argument<String>("path") ?: ""
        if (target.isEmpty()) {
            result.success("")
            return
        }
        worker.execute {
            val text = try {
                if (target.startsWith("content://")) {
                    context.contentResolver.openInputStream(Uri.parse(target))
                        ?.bufferedReader(Charsets.UTF_8)
                        ?.use { it.readText() }
                        ?: ""
                } else {
                    val file = File(target)
                    if (file.isFile && file.canRead()) {
                        file.readText(Charsets.UTF_8)
                    } else {
                        ""
                    }
                }
            } catch (t: Throwable) {
                ""
            }
            mainHandler.post { result.success(text) }
        }
    }

    /// فتح ملف نصي (.txt) في أي تطبيق بيعرض نص: content URI من MediaStore،
    /// وإلا FileProvider. بيرجّع {ok, err, detail} زي openFile، فالواجهة
    /// بتقول السبب الحقيقي بدل «مش لاقي تطبيق» في كل حال.
    private fun openTextFile(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        val uri = resolveTextUri(path)
        if (uri == null) {
            result.success(
                mapOf(
                    "ok" to false,
                    "err" to "no_uri",
                    "detail" to describePathFailure(path, false),
                )
            )
            return
        }
        try {
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "text/plain")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
            result.success(mapOf("ok" to true, "err" to "", "detail" to "text/plain"))
        } catch (t: Throwable) {
            result.success(
                mapOf(
                    "ok" to false,
                    "err" to if (t is android.content.ActivityNotFoundException) "no_app" else t.javaClass.simpleName,
                    "detail" to describeThrowable(t).take(400),
                )
            )
        }
    }

    /// رابط لملف نصي: content URI جاهز، أو صف MediaStore، أو FileProvider.
    private fun resolveTextUri(path: String?): Uri? {
        if (path.isNullOrBlank()) return null
        if (path.startsWith("content://")) {
            return try {
                Uri.parse(path)
            } catch (t: Throwable) {
                null
            }
        }
        val file = File(path)
        val name = file.name
        if (name.isEmpty()) return null
        val collections = listOf(
            MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
            MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
        )
        for (collection in collections) {
            try {
                context.contentResolver.query(
                    collection,
                    arrayOf(MediaStore.MediaColumns._ID),
                    "${MediaStore.MediaColumns.DISPLAY_NAME}=?",
                    arrayOf(name),
                    null,
                )?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        return ContentUris.withAppendedId(collection, cursor.getLong(0))
                    }
                }
            } catch (t: Throwable) {
                // جرّب اللي بعده.
            }
        }
        return try {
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

    private fun openFile(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        val isAudio = call.argument<Boolean>("isAudio") ?: false
        // سبب واضح بدل «false» الصامتة: الواجهة كانت بتقول «مش لاقي تطبيق»
        // في كل الحالات، حتى لما الملف نفسه مش موجود أو الرابط غلط.
        val uri = resolveMediaUri(path, isAudio)
        if (uri == null) {
            result.success(
                mapOf(
                    "ok" to false,
                    "err" to "no_uri",
                    "detail" to describePathFailure(path, isAudio),
                )
            )
            return
        }
        val mime = mimeForPath(path, isAudio)
        try {
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, mime)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
            result.success(mapOf("ok" to true, "err" to "", "detail" to mime))
        } catch (t: Throwable) {
            result.success(
                mapOf(
                    "ok" to false,
                    "err" to if (t is android.content.ActivityNotFoundException) "no_app" else t.javaClass.simpleName,
                    "detail" to describeThrowable(t).take(400),
                )
            )
        }
    }

    /// ليه ماقدرناش نطلّع رابط للملف: موجود؟ نوعه؟ ولا المسار نفسه مش مقروء؟
    private fun describePathFailure(path: String?, isAudio: Boolean): String {
        if (path.isNullOrBlank()) return "empty_path"
        val file = File(path)
        if (!file.exists()) return "missing_file"
        if (!file.isFile) return "not_a_file"
        return "no_uri mime=" + mimeForPath(path, isAudio) + " size=" + file.length()
    }

    /// مشاركة نص جاهز (تقرير التشخيص) بشيت المشاركة بتاع النظام.
    ///
    /// المستخدم عايز يبعتلنا اللي حصل، ومن غير الزرار الواحد ده كان لازم
    /// ينسخ ويلزق في تطبيق تاني. النص نفسه هو اللي بيتشارك، مفيش ملف.
    private fun shareText(call: MethodCall, result: MethodChannel.Result) {
        val text = call.argument<String>("text").orEmpty()
        if (text.isBlank()) {
            result.success(false)
            return
        }
        try {
            val send = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, text)
            }
            val chooser = Intent.createChooser(send, "ابعت التقرير").apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(chooser)
            result.success(true)
        } catch (t: Throwable) {
            result.success(false)
        }
    }

    /// مشاركة الملف اللي خلص مع تطبيق تاني.
    /// مشاركة الملف مع تطبيق تاني.
    ///
    /// الرد خريطة `{ok, err, detail}` مش بوليان: «مش لاقي الملف» كانت بتظهر
    /// لأي فشل (مفيش تطبيق، الصلاحية اترفضت، استثناء) فالمستخدم كان بيشوف
    /// سبب غلط. الكود بيقول السبب الحقيقي، والواجهة تترجمه.
    private fun shareFile(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        val isAudio = call.argument<Boolean>("isAudio") ?: false
        if (path.isNullOrBlank()) {
            result.success(shareReply("no_path", "path empty"))
            return
        }
        val uri = resolveMediaUri(path, isAudio)
        if (uri == null) {
            result.success(shareReply("no_uri", "not in MediaStore and not a file: " + path))
            return
        }
        try {
            val mime = mimeForPath(path, isAudio)
            val send = Intent(Intent.ACTION_SEND).apply {
                type = mime
                putExtra(Intent.EXTRA_STREAM, uri)
                // السطر ده هو الإصلاح: من غير ClipData الصلاحية
                // (FLAG_GRANT_READ_URI_PERMISSION) مابتوصلش للتطبيق اللي
                // المستخدم بيختاره على أندرويد ١٠+، فبيفتح على «الملف مش
                // موجود» والملف موجود. الـchooser بيقرا الـgrant من الـclip
                // data مش من الـextra.
                clipData = ClipData.newRawUri("", uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            val chooser = Intent.createChooser(send, "مشاركة الملف").apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            context.startActivity(chooser)
            PlayTraceNative.mark(
                "SHARE",
                mapOf("ok" to "1", "mime" to mime, "uri" to uri.toString().take(160)),
            )
            result.success(shareReply("", uri.toString()))
        } catch (t: Throwable) {
            val code = when (t) {
                is android.content.ActivityNotFoundException -> "no_app"
                is SecurityException -> "grant_failed"
                else -> "error"
            }
            PlayTraceNative.mark(
                "SHARE",
                mapOf("ok" to "0", "err" to code, "detail" to describe(t).take(160)),
            )
            result.success(shareReply(code, describe(t)))
        }
    }

    /// رد المشاركة الموحّد. `err` فاضي معناه نجحت.
    private fun shareReply(err: String, detail: String): Map<String, Any?> = mapOf(
        "ok" to if (err.isEmpty()) "1" else "0",
        "err" to err,
        "detail" to detail.take(200),
    )

    /// بيحوّل مسار الملف لـcontent URI من MediaStore.
    ///
    /// الملفات بتتحفظ في Movies/Safi أو Music/Safi عن طريق MediaStore، فمفيش
    /// FileProvider هنا: بنسأل MediaStore عن الاسم والمجلد وناخد الـid.
    /// فحص وجود الملف من أي مرجع: مسار مطلق، مسار نسبي، أو content://.
    ///
    /// الفحص بيفشل مابيتحسبش «مش موجود»: الملف اللي مش قادرين نتأكد منه
    /// بيفضل موجود في نظر التطبيق. العكس هو اللي كان بيعلّم ملف سليم
    /// «مش موجود على الجهاز».
    private fun fileExistsAny(reference: String): Boolean {
        if (reference.isBlank()) return true
        if (reference.startsWith("content://")) {
            return try {
                context.contentResolver.openInputStream(Uri.parse(reference))?.use { stream ->
                    stream.read(ByteArray(1)) >= 0
                } ?: false
            } catch (_: Throwable) {
                true
            }
        }
        val file = if (reference.startsWith("/")) {
            File(reference)
        } else {
            File(Environment.getExternalStorageDirectory(), reference)
        }
        return try {
            file.exists()
        } catch (_: Throwable) {
            true
        }
    }

    private fun resolveMediaUri(path: String?, isAudio: Boolean): Uri? {
        if (path.isNullOrBlank()) return null
        // رابط content جاهز (من نسخة قديمة أو من publish): بنستخدمه زي ما هو.
        if (path.startsWith("content://")) {
            return try {
                Uri.parse(path)
            } catch (t: Throwable) {
                null
            }
        }
        val name = File(path).name
        if (name.isEmpty()) return null
        val relative = path.substringBeforeLast('/', "")
        // MediaStore بيسجّل RELATIVE_PATH نسبة لجذر التخزين ("Movies/Safi/")،
        // والمسار اللي عندنا مطلق ("/storage/emulated/0/Movies/Safi/").
        // قبل كده كنا بنبعت المطلق، فالسؤال ماكانش بيلاقي حاجة أبدًا — وده
        // كان سبب إن «مشغّل خارجي» بيقول «مش لاقي تطبيق» والملف موجود.
        val relativePath = normaliseRelativePath(relative)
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
        // محاولة تانية بالاسم لوحده: الملف ممكن يكون MediaStore سجّله في
        // مجلد تاني (أو الصف اتعمل قبل ما نصلّح المسار النسبي).
        val byName = try {
            context.contentResolver.query(collection, projection, "${MediaStore.MediaColumns.DISPLAY_NAME}=?", arrayOf(name), null)?.use { cursor ->
                if (cursor.moveToFirst()) ContentUris.withAppendedId(collection, cursor.getLong(0)) else null
            }
        } catch (t: Throwable) {
            null
        }
        if (byName != null) return byName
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

    /// "Movies/Safi/" من "/storage/emulated/0/Movies/Safi" — أو null لو
    /// المسار مش جوّه التخزين المشترك أصلًا.
    private fun normaliseRelativePath(absolute: String): String? {
        if (absolute.isEmpty()) return null
        var rel = absolute
        val root = try {
            Environment.getExternalStorageDirectory().absolutePath
        } catch (t: Throwable) {
            "/storage/emulated/0"
        }
        for (prefix in listOf(root, "/sdcard", "/storage/self/primary", "/mnt/sdcard")) {
            if (rel == prefix) {
                rel = ""
                break
            }
            if (rel.startsWith("$prefix/")) {
                rel = rel.removePrefix("$prefix/")
                break
            }
        }
        rel = rel.trim('/')
        if (rel.isEmpty() || rel.startsWith("Android/") || rel.startsWith("data/")) return null
        return "$rel/"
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
            "srt" -> "application/x-subrip"
            "vtt" -> "text/vtt"
            "txt" -> "text/plain"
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
        // سقف البحث في الواجهة ٦٠ نتيجة (search_window.dart)؛ القص هنا كان
        // ٢٥ فكان بيقطع الصفحة الأولى قبل ما تخلص ويوقف «هات كمان».
        val limit = (call.argument<Int>("limit") ?: 10).coerceIn(1, 60)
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
                        "viewCount" to if (entry.has("view_count")) entry.optLong("view_count") else null,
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

    /// تجهيز المحرك في الخلفية: نفس `ensureInit` اللي التنزيل بينداها، بس
    /// من غير أي شغل شبكة. النتيجة مش مهمة — المهم إن الوقت عدّى.
    private fun warmup(result: MethodChannel.Result) {
        worker.execute {
            val ok = try {
                ensureInit()
                true
            } catch (t: Throwable) {
                CrashLog.record(context, "warmup", t)
                false
            }
            mainHandler.post { result.success(ok) }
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

    /// تشخيص رابط ميديا: طلب واحد بمدى بايتين وبيرجّع الحالة والنوع
    /// والمضيف — من غير ما يسجّل الرابط نفسه في أي مكان.
    ///
    /// ليه: لما ExoPlayer بيفشل، الرسالة اللي بتوصل للتطبيق هي
    /// `PlaybackException.getMessage()` بس (Source error / Remote error /
    /// Unexpected runtime error). كود الخطأ واسمه والحالة اللي السيرفر رد
    /// بيها مش موجودين فيها، فالتقرير كان بيقول «فشل» من غير سبب. السؤال
    /// المباشر للرابط بيرجّع الحالة (403 ولا 404 ولا 200) والنوع، وده اللي
    /// بيفرّق بين توكن مرفوض ومضيف ميت وصيغة مش مدعومة.
    private fun probeStream(call: MethodCall, result: MethodChannel.Result) {
        val rawUrl = call.argument<String>("url")
        // مين اللي بيبعت الطلب: ua=ours (زي ما إحنا)، exoplayer (زي ما المشغّل
        // بيبعت)، none (من غير UA). الفرق بينهم هو اللي بيفسّر ليه السؤال
        // بيرجّع 206 والمشغّل بيفشل.
        val ua = call.argument<String>("ua") ?: "ours"
        // قد إيه نقرأ فعلًا: بايتين للتشخيص السريع، وميجا لقياس السرعة
        // قبل ما نفتح المشغّل. 206 على بايتين مش دليل إن الستريم بيتحرك.
        val want = (call.argument<Int>("bytes") ?: 2).coerceIn(2, 4 * 1024 * 1024)
        val url = try {
            UrlValidator.check(rawUrl)
        } catch (error: IllegalArgumentException) {
            result.success(mapOf("status" to 0, "error" to "bad_url"))
            return
        }
        worker.execute {
            var status = 0
            var type = ""
            var bytes = 0L
            var read = 0L
            var error = ""
            var headText = ""
            val started = System.currentTimeMillis()
            var connection: HttpURLConnection? = null
            try {
                connection = (URL(url).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 4_000
                    readTimeout = 5_000
                    instanceFollowRedirects = true
                    requestMethod = "GET"
                    setRequestProperty("Range", "bytes=0-" + (want - 1))
                    when (ua) {
                        "exoplayer" -> setRequestProperty("User-Agent", EXO_PLAYER_USER_AGENT)
                        "none" -> setRequestProperty("User-Agent", "")
                        else -> Unit
                    }
                }
                status = connection.responseCode
                type = connection.contentType ?: ""
                bytes = connection.getHeaderField("Content-Length")?.toLongOrNull() ?: 0L
                val stream = if (status in 200..299) connection.inputStream else connection.errorStream
                if (stream != null) {
                    // بنقرا لحد المطلوب أو ٥ ثواني، أيهما أسبق: القياس
                    // لازم يقول السرعة الحقيقية، مش بس إن الرد جه.
                    val buffer = ByteArray(64 * 1024)
                    val head = java.io.ByteArrayOutputStream()
                    val deadline = System.currentTimeMillis() + 5_000
                    while (read < want && System.currentTimeMillis() < deadline) {
                        val chunk = stream.read(buffer)
                        if (chunk <= 0) break
                        if (head.size() < 64) {
                            head.write(buffer, 0, minOf(chunk, 64 - head.size()))
                        }
                        read += chunk
                    }
                    stream.close()
                    headText = String(head.toByteArray(), Charsets.ISO_8859_1)
                }
            } catch (t: Throwable) {
                // الرسالة بتتقص وبتشيل أي رابط: الحالة بتتسجل، الرابط لأ.
                error = describe(t).replace(Regex("https?://\\S+"), "<url>").take(80)
            } finally {
                try {
                    connection?.disconnect()
                } catch (_: Throwable) {
                }
            }
            val elapsed = (System.currentTimeMillis() - started).toInt()
            mainHandler.post {
                result.success(
                    mapOf(
                        "status" to status,
                        "type" to type,
                        "bytes" to bytes,
                        "read" to read,
                        "want" to want,
                        // أول ٦٤ بايت: منها بنعرف مانيفست HLS/DASH من ميديا.
                        "head" to headText,
                        "ms" to elapsed,
                        "ua" to ua,
                        "error" to error,
                    )
                )
            }
        }
    }

    /// تنزيل صف من رد InnerTube: الفيديو والصوت على نفس الاتصال، دمج
    /// بـffmpeg (نسخ بدون إعادة ترميز)، ونشر في MediaStore.
    ///
    /// ليه: رد /player بيدّي الصورة والصوت منفصلين. صف الجودة في الشيت معناه
    /// «ملف فيه صوت وصورة»، فلازم المسارين يتنزّلوا ويتدمجوا. ffmpeg محزوم
    /// جوّه التطبيق واتأكد شغّال على الجهاز.
    ///
    /// أكواد الفشل للواجهة: TOKEN_BLOCKED (403/410 على أي مسار)،
    /// MERGE_FAILED، NO_SPACE، IO_ERROR، CANCELLED.
    private fun downloadMerged(call: MethodCall, result: MethodChannel.Result) {
        val videoUrl = call.argument<String>("videoUrl")
        val audioUrl = call.argument<String>("audioUrl")
        val title = call.argument<String>("title") ?: ""
        val quality = call.argument<String>("quality") ?: ""
        val jobId = call.argument<String>("jobId") ?: UUID.randomUUID().toString()
        val audioOnly = call.argument<Boolean>("audio") ?: false
        // صفحة الفيديو: المحرك هو اللي بينزّل منها، مش رابط الميديا.
        val pageUrl = call.argument<String>("pageUrl") ?: ""
        // ارتفاع الصف المختار: بيبني سلسلة بدائل لو المحرك ماعندهوش
        // نفس الـitag اللي اخترناه من رد InnerTube.
        val height = call.argument<Int>("height") ?: 0
        // المسار السريع: UA العميل اللي جاب الرابط، وأصل الاستخراج للتقرير.
        val userAgent = call.argument<String>("userAgent") ?: ""
        val clientSet = call.argument<String>("clientSet") ?: ""
        val clientTier = (call.argument<String>("clientTier") ?: "")
            .ifEmpty { ClientPolicy.tierOf(clientSet) }
        val fastAllowed = call.argument<Boolean>("fastPath") ?: true
        val wifiOnly = call.argument<Boolean>("wifiOnly") ?: false
        // سقف السرعة: صفر = مفيش سقف (مفيش إعداد في الواجهة لسه).
        val speedLimitKbps = call.argument<Int>("speedLimitKbps") ?: 0
        // الرفض ده بيحصل قبل ما العامل يبدأ، فمن غير السطور دي الفشل كان
        // بيبان «واقف» من غير أي أثر في التقرير.
        if (videoUrl.isNullOrBlank()) {
            lastStage = "merged: failed (BAD_ARGS)"
            lastErrorText = "videoUrl empty"
            recordAttempt(
                client = "merged",
                ms = 0,
                outcome = "fail BAD_ARGS",
                reason = "video url empty",
            )
            result.error("BAD_ARGS", "مفيش رابط فيديو.", null)
            return
        }
        if (!audioOnly && audioUrl.isNullOrBlank()) {
            lastStage = "merged: failed (NO_AUDIO_ROW)"
            lastSelector = "merged video=" + itagOf(videoUrl) + " audio=-"
            lastErrorText = "audioUrl empty"
            recordAttempt(
                client = "merged",
                ms = 0,
                outcome = "fail NO_AUDIO_ROW",
                reason = "audio row missing at tap",
            )
            result.error("BAD_ARGS", "مفيش مسار صوت يندمج مع الفيديو.", null)
            return
        }
        worker.execute {
            val dir = File(File(context.cacheDir, "merged"), jobId)
            val startedAt = System.currentTimeMillis()
            // نفس حقول التقرير اللي مسار المحرك بيكتبها: من غيرها فشل التنزيل
            // المباشر كان بيبان «متوقف» من غير سبب في التقرير.
            lastStage = "merged: start"
            lastSelector = "merged video=" + itagOf(videoUrl) + " audio=" + itagOf(audioUrl)
            lastErrorText = ""
            // سطر واحد بيقول المحرك بيشغّل مين: المستخرج اللي المحرك اختاره
            // من الرابط، والعميل اللي الاستخراج طلع منه، وأصل التنزيل صفحة
            // ولا رابط ميديا. الوقوف عند ٠٪ بعد 403 من غير السطر ده مالوش
            // معنى في التقرير.
            PlayTraceNative.mark(
                "ENGINE_START",
                mapOf(
                    "extractor" to engineExtractorFor(pageUrl.ifEmpty { videoUrl ?: "" }),
                    "client" to (clientSet.ifEmpty { "auto" }),
                    "tier" to clientTier,
                    "ua" to (if (userAgent.isEmpty()) "none" else "set"),
                    "fast" to (if (fastAllowed) "1" else "0"),
                    "source" to (if (pageUrl.isEmpty()) "media_url" else "page_url"),
                ),
            )
            try {
                dir.mkdirs()
                // التنزيل على المحرك نفسه، مش على HttpURLConnection عريان من
                // عندنا: المحرك هو اللي بيتعامل مع الـUA والـn والـpoToken
                // وإعادة المحاولة. النداء العريان كان بياخد 403 على الميديا
                // نفسها بعد استخراج ناجح، وده اللي كسر التنزيل.
                val selector = if (audioOnly) {
                    itagOf(videoUrl) + "/ba/b"
                } else {
                    buildMergedSelector(
                        video = itagOf(videoUrl),
                        audio = itagOf(audioUrl),
                        height = height,
                    )
                }
                // المسار السريع الأول: تنزيل مباشر بـHTTP من googlevideo.
                // لو مش مناسب أو السيرفر رفض، بيرجع null والمحرك يكمّل —
                // من غير أي كلام للمستخدم.
                // عميل المسار السريع اللي اترفض بـ403: المحرك لازم يختار
                // عميله بنفسه في المحاولة دي، مش يتقفل على العميل اللي
                // فشل. المتغيّر ده بيتبعت لـdownloadThroughEngine.
                var engineClientLabel = clientSet
                val fastProduced = tryFastHttp(
                    jobId = jobId,
                    videoUrl = videoUrl,
                    audioUrl = audioUrl,
                    audioOnly = audioOnly,
                    dir = dir,
                    userAgent = userAgent,
                    clientSet = clientSet,
                    clientTier = clientTier,
                    fastAllowed = fastAllowed,
                    wifiOnly = wifiOnly,
                    speedLimitKbps = speedLimitKbps,
                )
                // لو المسار السريع سقط بـ403، العميل اللي جاب الروابط
                // بقى مرفوض: بنبلّغ المحرك بسلسلة فاضية عشان يسيب
                // player_client لنفسه ويجرّب عميله وPO token بتاعه، بدل ما
                // نثبّته على العميل اللي يوتيوب رفضه. أي سبب تاني
                // (not_mp4، شبكة) مابيغيّرش حاجة.
                val fastForbidden = clientSet.isNotEmpty() && forbiddenClients.contains(clientSet)
                if (fastForbidden) engineClientLabel = ""
                val produced = fastProduced ?: downloadThroughEngine(
                    jobId = jobId,
                    pageUrl = pageUrl.ifBlank { videoUrl },
                    selector = selector,
                    dir = dir,
                    merge = !audioOnly,
                    subtitleLang = call.argument<String>("subtitleLang") ?: "",
                    // العميل اللي جاب الروابط، مش سلسلة فاضية.
                    clientLabel = engineClientLabel,
                    speedLimitKbps = speedLimitKbps,
                )
                // النقل خلص: من هنا الشغل محلي (فحص الصوت، الدمج، النشر).
                emit(
                    mapOf(
                        "jobId" to jobId,
                        "status" to "processing",
                        "stage" to "merge",
                        "percent" to 99.0,
                    )
                )
                if (!audioOnly) {
                    // الملف اللي المحرك سلمه لازم يكون فيه صوت فعلاً. المسار
                    // الأخير في سلسلة الاختيار "/b" ممكن يجيب صيغة فيديو بس
                    // (يوتيوب بيرجّعها لبعض الفيديوهات)، وكانت بتتنشر كأنها
                    // نجحت والمستخدم يلاقي فيديو من غير صوت.
                    if (!hasAudioTrack(produced)) {
                        try {
                            produced.delete()
                        } catch (_: Throwable) {
                        }
                        throw NoAudioStreamException(lastSelector)
                    }
                    val merged = File(dir, mergedName(title, quality))
                    val subtitle = subtitleBeside(dir)
                    if (subtitle != null) {
                        // الشغل المحلي بيطول هنا (نسخ التراكين)، والشريط
                        // واقف على ٩٩: الكلمة لازم تقول بيعمل إيه بالظبط.
                        emit(
                            mapOf(
                                "jobId" to jobId,
                                "status" to "processing",
                                "stage" to "subtitle",
                                "percent" to 99.0,
                            )
                        )
                    }
                    // الترجمة جوّه الفيديو لو فيه ملف ترجمة نزل معاه. لو
                    // المزج فشل، الفيديو بيتنشر زي ما هو والملف الجنبي بيفضل.
                    val embedded = subtitle != null &&
                        embedSubtitle(
                            video = produced,
                            subtitle = subtitle,
                            output = merged,
                            language = iso6392(
                                subtitle.name.split('.').let { parts ->
                                    if (parts.size >= 3) parts[parts.size - 2] else ""
                                },
                            ),
                        )
                    if (!embedded) {
                        if (!produced.renameTo(merged)) produced.copyTo(merged, overwrite = true)
                    } else {
                        // الملف الجنبي بيفضل: المستخدم يقدر يشيله أو يستخدمه.
                        lastStage = "merged: subtitle embedded"
                    }
                    lastStage = "merged: publish"
                    // النشر نفسه بياخد وقت على الملفات الكبيرة (نسخة كاملة
                    // لـMediaStore): مرحلة لوحدها، بدل ٩٩ ساكتة.
                    emit(
                        mapOf(
                            "jobId" to jobId,
                            "status" to "processing",
                            "stage" to "publish",
                            "percent" to 99.0,
                        )
                    )
                    val published = try {
                        MediaStoreSaver.publish(context, merged, isAudio = false)
                    } catch (t: Throwable) {
                        PlayTraceNative.mark(
                            "PUBLISH_FAIL",
                            mapOf(
                                "where" to "download",
                                "err" to (t.javaClass.simpleName + ": " + (t.message ?: "")).take(300),
                            ),
                        )
                        throw t
                    }
                    // هل الفيديو ظاهر في الجاليري فعلًا؟ السؤال ده بيتسأل
                    // بعد النشر وبيتسجّل بجوابه، بدل ما المستخدم يدوّر
                    // بنفسه ويقول «مش بيظهر».
                    PlayTraceNative.mark(
                        "GALLERY_VISIBLE",
                        mapOf(
                            "ok" to (if (indexedInMediaStore(published, isAudio = audioOnly)) "1" else "0"),
                            "path" to published.takeLast(80),
                            "audio" to (if (audioOnly) "1" else "0"),
                        ),
                    )
                    // صورة الغلاف: الملف اللي المحرك كتبه جنبه، وإلا الرابط
                    // اللي الفحص رجّعه (المسار السريع مابينزّلش صورة).
                    val thumbPath = saveThumbnail(
                        dirs = listOf(dir),
                        baseNames = listOf(merged.nameWithoutExtension),
                        mediaPath = published,
                    ).ifEmpty {
                        fetchThumbnail(call.argument<String>("thumbUrl") ?: "", published)
                    }
                    // `files` مطلوبة: الواجهة بتاخد منها مسار الملف المحفوظ.
                    emit(
                        mapOf(
                            "jobId" to jobId,
                            "status" to "done",
                            "percent" to 100.0,
                            "files" to listOf(published),
                            "thumb" to thumbPath,
                        )
                    )
                    lastStage = "merged: done"
                    recordAttempt(
                        client = "merged",
                        ms = System.currentTimeMillis() - startedAt,
                        outcome = "ok " + quality,
                        reason = lastSelector + " mux=" + (directMuxers[jobId] ?: "?"),
                    )
                    mainHandler.post { result.success(published) }
                    return@execute
                }
                // تاب الصوت: مسار واحد بس، ومكانه Music/Safi.
                val audioOut = File(dir, mergedName(title, quality).removeSuffix(".mp4") + ".m4a")
                if (!produced.renameTo(audioOut)) {
                    produced.copyTo(audioOut, overwrite = true)
                }
                lastStage = "merged: publish"
                val published = MediaStoreSaver.publish(context, audioOut, isAudio = true)
                emit(
                    mapOf(
                        "jobId" to jobId,
                        "status" to "done",
                        "percent" to 100.0,
                        "files" to listOf(published),
                    )
                )
                lastStage = "merged: done"
                recordAttempt(
                    client = "merged",
                    ms = System.currentTimeMillis() - startedAt,
                    outcome = "ok audio",
                    reason = lastSelector,
                )
                mainHandler.post { result.success(published) }
            } catch (t: Throwable) {
                val code = when {
                    stoppedJobs[jobId] != null -> "CANCELLED"
                    t is TokenBlockedException -> "TOKEN_BLOCKED"
                    t is MergeFailedException -> "MERGE_FAILED"
                    t is NoAudioStreamException -> "NO_AUDIO_STREAM"
                    isNoSpace(t) -> "NO_SPACE"
                    else -> "IO_ERROR"
                }
                // الفشل بيتسجل في نفس سجل المحاولات اللي التقرير بيقراه.
                lastStage = "merged: failed (" + code + ")"
                lastErrorText = describe(t)
                recordAttempt(
                    client = "merged",
                    ms = System.currentTimeMillis() - startedAt,
                    outcome = "fail " + code,
                    reason = describe(t) + " :: " + lastSelector +
                        " mux=" + (directMuxers[jobId] ?: "none"),
                    kind = code,
                )
                mainHandler.post { result.error(code, describe(t), null) }
            } finally {
                // الانقطاع مابيمسحش الشغل الناقص. قبل كده كان المجلد بيتشال
                // كله في كل الحالات، فالمحاولة اللي بعدها (نفس معرّف الصف)
                // كانت بتلاقي مجلد فاضي وتبدأ من صفر — وده اللي المستخدم
                // شافه لما فصل النت عند ٥٠٪ ورجّعه.
                // اللي بيتشال: كل حاجة إلا .part و.ytdl، والملفات دي بتفضل
                // لحد ما تنجح العملية أو المستخدم يلغيها.
                try {
                    if (stoppedJobs[jobId] != null) {
                        dir.deleteRecursively()
                    } else {
                        val files = dir.listFiles() ?: emptyArray()
                        var kept = 0
                        val mediaExt = setOf("mp4", "m4a", "webm", "mkv", "mp3")
                        for (file in files) {
                            val keep = file.isFile && (
                                isResumableArtifact(file.name) ||
                                    file.extension.lowercase() in mediaExt
                                )
                            if (keep) {
                                kept++
                                continue
                            }
                            if (file.isDirectory) file.deleteRecursively() else file.delete()
                        }
                        if (kept == 0) dir.delete()
                    }
                } catch (_: Throwable) {
                }
            }
        }
    }

    /// الـitag من رابط googlevideo، للتقرير بس (مفيش رابط كامل في السجل).
    private fun itagOf(url: String?): String {
        if (url.isNullOrBlank()) return "-"
        return try {
            val query = Uri.parse(url).getQueryParameter("itag")
            if (query.isNullOrEmpty()) "-" else query
        } catch (t: Throwable) {
            "-"
        }
    }

    private class TokenBlockedException(message: String) : Exception(message)

    private /// فيديو نزل من غير مسار صوت رغم إن المستخدم طلب فيديو + صوت.
///
/// الرسالة بتقول له يعمل إيه، مش بس إنه فشل: الفيديو موجود في يوتيوب
/// بصوت، فالطريق هو إعادة المحاولة بجودة تانية.
class NoAudioStreamException(selector: String) : Exception(
    "الفيديو نزل من غير صوت، فمش هنحفظه ناقص. جرّب جودة تانية، أو نزّله " +
        "كصوت. (" + selector + ")",
)

class MergeFailedException(message: String) : Exception(message)

    private fun isNoSpace(t: Throwable): Boolean {
        val text = (t.message ?: "") + " " + (t.cause?.message ?: "")
        return text.contains("ENOSPC", ignoreCase = true) || text.contains("No space", ignoreCase = true)
    }

    /// اسم الملف الناتج: العنوان والجودة، من غير حروف يرفضها التخزين.
    private fun mergedName(title: String, quality: String): String {
        val clean = title.replace(Regex("[\\\\/:*?\"<>|\n\r\t]"), " ")
            .replace(Regex("\\s+"), " ")
            .trim()
            .ifEmpty { "فيديو" }
        val base = if (clean.length <= 80) clean else clean.substring(0, 80).trim()
        val label = quality.trim()
        return if (label.isEmpty()) "$base.mp4" else "$base $label.mp4"
    }

    /// معرّفات التنزيل الشغالة: الإلغاء بيقتل العملية بمعرّفها.
    private val activeDownloadIds =
        java.util.concurrent.ConcurrentHashMap<String, String>()

    /// الـmime من رابط googlevideo (`mime=video%2Fmp4`).
    private fun mimeOfUrl(url: String?): String {
        if (url.isNullOrBlank()) return ""
        val query = url.substringAfter('?', "")
        for (pair in query.split('&')) {
            if (pair.startsWith("mime=")) {
                return try {
                    java.net.URLDecoder.decode(pair.removePrefix("mime="), "UTF-8")
                } catch (_: Throwable) {
                    ""
                }
            }
        }
        return ""
    }

    private fun isGooglevideo(url: String?): Boolean {
        if (url.isNullOrBlank()) return false
        val host = try {
            URL(url).host ?: ""
        } catch (_: Throwable) {
            return false
        }
        return host.endsWith("googlevideo.com")
    }

    /// المسار السريع: تنزيل الميديا نفسها بـHTTP مباشر، والفيديو والصوت في
    /// نفس الوقت، ودمج نسخًا. بيرجّع الملف الجاهز، أو null لما المسار مش
    /// مناسب — والمحرك هو اللي ينزّل ساعتها.
    ///
    /// شرط الجودة: mp4 بس. الموكسر بياخد تراك H.264/AAC زي ما هو، وwebm
    /// (vp9/opus) محتاج إعادة ترميز — يعني مش مسار سريع أصلًا.
    private fun tryFastHttp(
        jobId: String,
        videoUrl: String,
        audioUrl: String?,
        audioOnly: Boolean,
        dir: File,
        userAgent: String,
        clientSet: String,
        clientTier: String,
        fastAllowed: Boolean,
        wifiOnly: Boolean,
        speedLimitKbps: Int,
    ): File? {
        // المسار السريع بيبدأ من الصفر دايمًا (مفيش Range استكمال فيه).
        // لو فيه بقايا من محاولة سابقة لنفس الصف، تشغيله معناه تنزيل من
        // الأول وضياع اللي اتنزّل. بنسلّم للمحرك، وهو بيستكمل بـ--continue.
        val leftover = dir.listFiles()
            ?.filter { it.isFile && (it.name.startsWith("fast.") || it.name.startsWith("out.")) }
            ?.sumOf { it.length() }
            ?: 0L
        if (leftover > 0L) {
            // الصيغة مختلفة: المسار السريع بيكتب fast.video وfast.audio،
            // والمحرك بيستكمل out.<ext>.part. البايتات دي مش صالحة
            // للاستكمال، فبتتشال والمحرك بيبدأ نضيف — والسبب مكتوب.
            var cleared = 0L
            dir.listFiles()?.forEach { file ->
                if (file.isFile && (file.name.startsWith("fast.") || file.name.startsWith("out."))) {
                    cleared += file.length()
                    try {
                        file.delete()
                    } catch (_: Throwable) {
                    }
                }
            }
            PlayTraceNative.mark(
                "RESUME_CHECK",
                mapOf(
                    "jobId" to jobId,
                    "existingBytes" to leftover.toString(),
                    "mode" to "ytdlp",
                    "action" to "fresh",
                    "reason" to "format_mismatch",
                    "cleared" to cleared.toString(),
                ),
            )
            return null
        }
        if (clientSet.isNotEmpty() && forbiddenClients.contains(clientSet)) {
            emit(
                mapOf(
                    "jobId" to jobId,
                    "status" to "preparing",
                    "stage" to "fallback",
                    "path" to "yt_dlp",
                    "reason" to "client_403",
                    "client" to clientSet,
                    "tier" to clientTier,
                )
            )
            lastStage = "fast: skip client_403 " + clientSet
            return null
        }
        val videoMime = mimeOfUrl(videoUrl)
        val audioMime = mimeOfUrl(audioUrl)
        val networkIssue = networkProblem(wifiOnly)
        // العميل اللي جاب الرابط لازم يكون معروف: المسار السريع بيفتح رابط
        // googlevideo بنفسه، ورابط من غير عميل مربوط بيه بيرجع 403 من
        // يوتيوب (ده اللي حصل في تقرير الجهاز: client=unknown ثم 403 على
        // 134/139). المحرك بيعرف يختار عميله ويجيب رابط مقبول، فبنروح له
        // على طول بدل ما نضيّع محاولة كاملة على مسار محكوم عليه.
        val clientKnown = clientSet.isNotBlank()
        val eligible = fastAllowed &&
            clientKnown &&
            networkIssue == null &&
            isGooglevideo(videoUrl) &&
            videoMime == "video/mp4" &&
            (if (audioOnly) {
                audioMime == "audio/mp4"
            } else {
                isGooglevideo(audioUrl) && audioMime == "audio/mp4"
            })
        if (!eligible) {
            val reason = when {
                !fastAllowed -> "off"
                !clientKnown -> "unknown_client"
                networkIssue != null -> "network"
                !isGooglevideo(videoUrl) -> "not_youtube"
                videoMime != "video/mp4" -> "not_mp4"
                else -> "no_audio_row"
            }
            emit(
                mapOf(
                    "jobId" to jobId,
                    "status" to "preparing",
                    "stage" to "fallback",
                    "path" to "yt_dlp",
                    "reason" to reason,
                    "client" to clientSet.ifEmpty { "unknown" },
                    "tier" to clientTier,
                )
            )
            lastStage = "fast: skip " + reason
            return null
        }
        val startedAt = System.currentTimeMillis()
        emit(
            mapOf(
                "jobId" to jobId,
                "status" to "preparing",
                "stage" to "resolve",
                "path" to "fast_http",
                "client" to clientSet.ifEmpty { "unknown" },
                "tier" to clientTier,
            )
        )
        val videoFile = File(dir, if (audioOnly) "fast.audio" else "fast.video")
        val audioFile = if (audioOnly) null else File(dir, "fast.audio")
        val fast = YoutubeFast(
            userAgent = userAgent,
            speedLimitBytesPerSecond = if (speedLimitKbps > 0) speedLimitKbps * 1024L else 0L,
            isStopped = { stoppedJobs[jobId] != null },
            onProgress = { percent, speed, eta, downloaded, total ->
                emit(
                    mapOf(
                        "jobId" to jobId,
                        "status" to "downloading",
                        "percent" to percent,
                        "speed" to speed,
                        "eta" to eta,
                        "downloaded" to downloaded,
                        "total" to total,
                        "path" to "fast_http",
                    )
                )
            },
            onNote = { note -> lastProbeReport += "\nfast: " + note },
        )
        return try {
            val bytes = fast.download(videoUrl, videoFile, audioUrl, audioFile)
            lastStage = "fast: downloaded " + bytes
            if (audioOnly) {
                emit(
                    mapOf(
                        "jobId" to jobId,
                        "status" to "preparing",
                        "stage" to "fast_done",
                        "path" to "fast_http",
                        "bytes" to bytes,
                        "ms" to (System.currentTimeMillis() - startedAt),
                        "client" to clientSet.ifEmpty { "unknown" },
                        "tier" to clientTier,
                    )
                )
                videoFile
            } else {
                emit(
                    mapOf(
                        "jobId" to jobId,
                        "status" to "processing",
                        "stage" to "fast_mux",
                        "percent" to 99.0,
                    )
                )
                val out = File(dir, "out.fast.mp4")
                val muxed = muxParts(jobId, videoFile, audioFile!!, out) { note ->
                    lastErrorText = note
                }
                if (muxed == null) throw YoutubeFast.Fallback("mux_failed")
                emit(
                    mapOf(
                        "jobId" to jobId,
                        "status" to "preparing",
                        "stage" to "fast_done",
                        "path" to "fast_http",
                        "bytes" to bytes,
                        "ms" to (System.currentTimeMillis() - startedAt),
                        "client" to clientSet.ifEmpty { "unknown" },
                        "tier" to clientTier,
                    )
                )
                muxed
            }
        } catch (cancelled: YoutubeFast.Cancelled) {
            throw IllegalStateException("cancelled")
        } catch (fallback: YoutubeFast.Fallback) {
            // 403 على الميديا: العميل ده اتقفل في الجلسة دي، والمحاولة
            // الجاية بتبدأ من عميل تاني بدل ما تجرّبه تاني.
            if (fallback.reason.contains("403") || fallback.reason.contains("forbidden", true)) {
                if (clientSet.isNotEmpty()) forbiddenClients.add(clientSet)
                PlayTraceNative.mark(
                    "FAST_403_SKIP",
                    mapOf("client" to clientSet.ifEmpty { "unknown" }, "reason" to fallback.reason.take(120)),
                )
            }
            lastStage = "fast: fallback " + fallback.reason
            emit(
                mapOf(
                    "jobId" to jobId,
                    "status" to "preparing",
                    "stage" to "fallback",
                    "path" to "yt_dlp",
                    "reason" to fallback.reason,
                    "ms" to (System.currentTimeMillis() - startedAt),
                    "client" to clientSet.ifEmpty { "unknown" },
                    "tier" to clientTier,
                )
            )
            null
        }
    }

    /// تنزيل بالمحرك (مسار أو مسارين مدموجين) وترجيع الملف الناتج.
    ///
    /// الإلغاء بيقتل العملية نفسها بـdestroyProcessById، مش بيسيبها تكمل في
    /// الخلفية تاكل من جهاز المستخدم وبياناته.
    /// اختيار صف الفيديو والصوت للمحرك: الـitag اللي اخترناه من رد
    /// InnerTube هو **تفضيل** مش شرط. عميل المحرك (tv/visionos) كتير
    /// مابيجيبش AV1 خالص، وساعتها «Requested format is not available»
    /// كانت هتضيّع التنزيل تاني. عشان كده سلسلة بدائل بنفس الارتفاع.
    private fun buildMergedSelector(video: String, audio: String, height: Int): String {
        val pair = "$video+$audio"
        if (height <= 0) return "$pair/bv*+ba/b"
        // آخر بديل لازم يكون فيديو + صوت مع بعض. "/b" لوحده ممكن يجيب
        // صيغة فيديو بس (يوتيوب بيرجّعها لبعض الفيديوهات)، والنتيجة ملف
        // من غير صوت بيتنشر كأنه نجح.
        return "$pair" +
            "/bv*[height<=$height][ext=mp4]+ba[ext=m4a]" +
            "/bv*[height<=$height]+ba" +
            "/bv*+ba"
    }

    private fun downloadThroughEngine(
        jobId: String,
        pageUrl: String,
        selector: String,
        dir: File,
        merge: Boolean,
        subtitleLang: String = "",
        clientLabel: String = "",
        speedLimitKbps: Int = 0,
        retried: Boolean = false,
    ): File {
        val request = baseRequest(pageUrl)
        // --ignore-errors **بس** في مسار الدمج: الدمج هو الخطوة اللي ممكن
        // تفشل بعد ما الصورة والصوت نزلوا فعلًا، وساعتها الفشل بيضيّع
        // الملفين. في المسار المفرد مابنستخدمهاش: كانت بتخفي أخطاء فيديو
        // حقيقية، والملف الناقص كان بيتنشر كأنه نجاح.
        if (merge) request.addOption("--ignore-errors")
        // مفيش --write-subs هنا: طلب الترجمة من المحرك كان بيخلّيه يطلب
        // لغة مترجمة آليًا (ar-en-GB) وياخد 429 على كل محاولة. الترجمة
        // بقت من خدمة النص + الترجمة في التطبيق، والمحرك مابيسألش عنها.
        // subtitleLang بقيت للتوافق بس، مش بتتحوّل لأي فلاج.
        request.addOption("-f", selector)
        // نفس العميل اللي جاب الرابط في المسار السريع. من غير السطر ده
        // المحرك بيستخرج من عميل تاني، والـitag اللي اخترناه بيبقى مش موجود
        // عنده («Requested format is not available»).
        if (clientLabel.isNotBlank() && isYouTubeHost(pageUrl)) {
            // التقييد بعميل المسار السريع كان بيخلّي المحرك يسأل عميل
            // SABR-only عن itag مالوش رابط. بنقيّد بس بعميل لسه بيرجّع
            // روابط، وأي عميل تاني بياخد السلسلة الاحتياطية.
            // القرار في YoutubeClientRouting: دالة صغيرة متختبرة، مش
            // شرط متكتب جوه بناء الأمر.
            val pinned = YoutubeClientRouting.pinnedClient(clientLabel)
            if (pinned != null) {
                request.addOption("--extractor-args", "youtube:player_client=" + pinned)
            }
        }
        // حد السرعة من إعدادات التنزيل: نفس الرقم اللي المسار السريع بيستخدمه،
        // بس هنا للمحرك (المحرك بيفهمه كـ--limit-rate).
        if (speedLimitKbps > 0) {
            request.addOption("--limit-rate", speedLimitKbps.toString() + "K")
        }
        if (merge) request.addOption("--merge-output-format", "mp4")
        request.addOption("-o", File(dir, "out.%(ext)s").absolutePath)
        // الاستكمال: نفس الاسم لكل عملية (out.%(ext)s جوّه مجلد العمل الخاص
        // بالصف)، و--continue بيبني على الملف الناقص. --no-part كان بيمسحه،
        // فأي انقطاع كان بيرجع من الصفر.
        request.addOption("--continue")
        // الشبكة بتقطع وترجع: ١٠ محاولات للفيديو و١٠ للقطعة. الرقم القديم
        // (٣) كان بيخلّي انقطاع قصير يفشّل التنزيل كله.
        request.addOption("--retries", "10")
        request.addOption("--fragment-retries", "10")
        // ملف نهائي من محاولة قبل كده (إيقاف مؤقت وسط الدمج) بيفضل باسم
        // out.mp4، و--continue بيشوفه ويقول «متنزّل خلاص» ويكمّل من غير ما
        // ينزّل حاجة — فالملف المقطوع كان بيتنشر كأنه كامل. بنتأكد إنه
        // بيتفتح فعلًا، ولو لأ بنمسحه (والقطع الناقصة) وبننزّل من جديد.
        try {
            dir.listFiles()?.forEach { file ->
                val lower = file.name.lowercase()
                if (file.isFile &&
                    file.name.startsWith("out.") &&
                    !lower.endsWith(".part") &&
                    !lower.endsWith(".ytdl") &&
                    !Regex("^out\\.f\\d+\\.").containsMatchIn(file.name) &&
                    file.length() > 0L &&
                    !mediaLooksComplete(file)
                ) {
                    PlayTraceNative.mark(
                        "RESUME_RESET",
                        mapOf(
                            "jobId" to jobId,
                            "reason" to "truncated_final_before_resume",
                            "bytes" to file.length().toString(),
                            "name" to file.name,
                        ),
                    )
                    discard(file)
                    deleteStaleFragments(dir)
                }
            }
        } catch (_: Throwable) {
        }
        // اللي في المجلد فعلًا قبل ما المحرك يبدأ: أسماء وأحجام. من غير
        // السطر ده، RESUME_CHECK existingBytes=0 مش بيقول إن المجلد فاضي
        // ولا إن المحاسبة غلط.
        PlayTraceNative.mark(
            "STAGING_LIST",
            mapOf(
                "jobId" to jobId,
                "files" to (dir.listFiles()
                    ?.filter { it.isFile }
                    ?.sortedBy { it.name }
                    ?.joinToString(",") { it.name + ":" + it.length() }
                    ?: ""),
            ),
        )
        // البقايا اللي --continue هيبني عليها، وسبب القرار. السطر ده هو
        // اللي بيقول للمستخدم (ولينا) إن الانقطاع كمّل ولا بدأ من الأول.
        val existing = dir.listFiles()
            ?.filter { it.isFile && isResumableArtifact(it.name) }
            ?.sumOf { it.length() }
            ?: 0L
        PlayTraceNative.mark(
            "RESUME_CHECK",
            mapOf(
                "jobId" to jobId,
                "existingBytes" to existing.toString(),
                "mode" to "ytdlp",
                "action" to (if (existing > 0L) "resume" else "fresh"),
                "reason" to (if (existing > 0L) "partial_on_disk" else "no_partial"),
            ),
        )
        val processId = "dl_" + jobId
        val engineStartedAt = System.currentTimeMillis()
        var firstByteLogged = false
        activeDownloadIds[jobId] = processId
        lastStage = "merged: engine"
        // مسارين لما يكون فيه دمج (فيديو + صوت)، ومسار واحد غير كده:
        // النسبة بتتقسم على حدود محفوظة، والمسار الأول مايوصلش ٩٩ قبل
        // التاني. المصدر هو معامل merge اللي الدالة دي بتستقبله.
        val progressTrack = EngineProgressTrack(
            expectedStreams = if (merge) 2 else 1,
        )
        val run = try {
            YoutubeDL.getInstance().execute(request, processId) { progress, _, line ->
                if (stoppedJobs[jobId] != null) {
                    try {
                        YoutubeDL.getInstance().destroyProcessById(processId)
                    } catch (_: Throwable) {
                    }
                }
                // ٠..٩٩ خلال النقل. السقف القديم كان ٩٠ وبعده مفيش حاجة
                // تملأ الـ١٠ الباقية، فالشريط كان بيقف عند ٩٠ لحد ما الملف
                // يخلص. الـ١٠٠ بقت للحظة النشر بس.
                // النسبة من سطر المحرك نفسه (حجم/سرعة/وقت)، والمسارين
                // بيتجمعوا في رقم واحد بدل ما النسبة ترجع صفر عند الصوت
                // والصف يقف عند السقف المونوتوني ويقفز بعدها.
                val sample = EngineProgress.parse(line, progress)
                val combined = progressTrack.update(
                    sample ?: EngineProgress.Sample(
                        fraction = progress.toDouble().coerceIn(0.0, 1.0),
                        totalBytes = 0L,
                        doneBytes = 0L,
                        speed = 0.0,
                        etaSeconds = -1,
                    ),
                )
                val event = mutableMapOf<String, Any?>(
                    "jobId" to jobId,
                    "status" to "downloading",
                    "percent" to combined,
                )
                if (sample != null && sample.totalBytes > 0) {
                    event["total"] = sample.totalBytes
                    event["downloaded"] = sample.doneBytes
                }
                if (sample != null && sample.speed > 0.0) event["speed"] = sample.speed
                if (sample != null && sample.etaSeconds >= 0) event["eta"] = sample.etaSeconds
                // أول بايت من المحرك: الوقت من بداية المحرك لحد أول تقدّم
                // حقيقي. ده اللي بيقول إن الـ٣٠ ثانية دي استخراج ولا زحمة.
                if (!firstByteLogged && sample != null && sample.doneBytes > 0L) {
                    firstByteLogged = true
                    PlayTraceNative.mark(
                        "ENGINE_FIRST_BYTE",
                        mapOf(
                            "jobId" to jobId,
                            "ms" to (System.currentTimeMillis() - engineStartedAt).toString(),
                            "resumed" to (existing > 0L).toString(),
                        ),
                    )
                }
                emit(event)
                if (line.isNotBlank()) {
                    synchronized(engineTail) {
                        engineTail.addLast(line.trim().take(300))
                        while (engineTail.size > 5) engineTail.removeFirst()
                    }
                }
            }
        } finally {
            activeDownloadIds.remove(jobId)
        }
        lastEngineExit = run.exitCode
        lastStage = "merged: engine exit " + run.exitCode
        if (stoppedJobs[jobId] != null) throw IllegalStateException("cancelled")
        // النقل خلص: من هنا الشغل محلي (دمج/نشر)، والشريط بيثبت على ٩٩
        // والصف بيقول المرحلة بدل ما يبان واقف.
        emit(
            mapOf(
                "jobId" to jobId,
                "status" to "processing",
                "stage" to "merge",
                "percent" to 99.0,
            )
        )
        // الملف النهائي بس: مش جزء (out.f396.mp4)، مش مؤقت (.part/.ytdl)،
        // ولازم امتداد نهائي. لو فيه أكتر من واحد، الأكبر هو المدموج.
        val finalExts = setOf("mp4", "mkv", "webm", "m4a", "mp3")
        val produced = dir.listFiles()
            ?.filter { file ->
                file.isFile &&
                    file.name.startsWith("out.") &&
                    file.extension.lowercase() in finalExts &&
                    !Regex("^out\\.f\\d+\\.").containsMatchIn(file.name)
            }
            ?.maxByOrNull { it.length() }
        if (produced != null && produced.length() > 32 * 1024 &&
            (run.exitCode == 0 || mediaLooksComplete(produced))
        ) {
            if (run.exitCode != 0) {
                // الملف نزل: خطأ بعد التنزيل بيتسجل تحذير ومش بيرميه.
                lastErrorText = "warning: " + run.err.takeLast(300)
                lastProbeReport += "\nmerged: exit " + run.exitCode + " but the file plays"
            }
            return produced
        }
        if (produced != null && produced.length() > 32 * 1024) {
            // الملف موجود بس مش سليم (دمج اتقطع): ممنوع يتنشر كأنه كامل.
            // بنمسحه هو والقطع الناقصة، وبنعيد من الأول مرة واحدة.
            PlayTraceNative.mark(
                "RESUME_RESET",
                mapOf("reason" to "truncated_output", "bytes" to produced.length().toString()),
            )
            discard(produced)
            deleteStaleFragments(dir)
            lastProbeReport += "\nmerged: truncated output discarded"
        }
        // الاستكمال فشل لسبب حقيقي (المدى انتهى، 416، ملف ناقص بايظ):
        // بنمسح البقايا ونبدأ نضيف، وبنقولها في التقرير والواجهة.
        val failureText = run.err.ifEmpty { run.out }
        if (!retried && resumeImpossible(failureText)) {
            lastProbeReport += "\nengine: resume impossible, starting fresh"
            PlayTraceNative.mark(
                "RESUME_RESET",
                mapOf("reason" to failureText.takeLast(160)),
            )
            dir.listFiles()?.forEach { file ->
                if (file.name.startsWith("out.") &&
                    (file.extension.lowercase() == "part" || file.extension.lowercase() == "ytdl")
                ) {
                    try {
                        file.delete()
                    } catch (_: Throwable) {
                    }
                }
            }
            deleteStaleFragments(dir)
            emit(
                mapOf(
                    "jobId" to jobId,
                    "status" to "running",
                    "percent" to 0.0,
                    "message" to "الاستكمال ماقدرش يكمّل، بننزّل من الأول.",
                ),
            )
            return downloadThroughEngine(
                jobId = jobId,
                pageUrl = pageUrl,
                selector = selector,
                dir = dir,
                merge = merge,
                subtitleLang = subtitleLang,
                clientLabel = clientLabel,
                speedLimitKbps = speedLimitKbps,
                retried = true,
            )
        }
        if (YoutubeClientRouting.shouldRetryOnce(
                retried = retried,
                clientLabel = clientLabel,
                exitCode = run.exitCode,
            )
        ) {
            // العميل اللي نجح مع الـHTTP المباشر مش شرط يكون متاح في
            // المحرك. محاولة واحدة بس، بالسلسلة الاحتياطية اللي لسه
            // بترجّع روابط مباشرة، بدل ما التنزيل يموت.
            lastProbeReport += "\nengine: retry with player_client=" + fallbackChain
            return downloadThroughEngine(
                jobId = jobId,
                pageUrl = pageUrl,
                selector = selector,
                dir = dir,
                merge = merge,
                subtitleLang = subtitleLang,
                clientLabel = fallbackChain,
                speedLimitKbps = speedLimitKbps,
                retried = true,
            )
        }
        if (run.exitCode != 0) {
            val text = run.err.ifEmpty { run.out }.trim()
            if (DownloadFailure.isTokenBlocked(text)) {
                throw TokenBlockedException(text.take(300))
            }
            throw IllegalStateException(
                text.take(300).ifEmpty { "المحرك خرج بكود " + run.exitCode }
            )
        }
        throw IllegalStateException("المحرك خلص من غير ملف.")
    }

    /// الخطأ ده معناه إن الاستكمال نفسه مش ممكن، مش مشكلة شبكة.
    /// الملف الناتج بيتفتح فعلًا كميديا؟ (مدة/مسارات مقروءة)
    ///
    /// الدمج اللي اتقطع بيسيب ملف بحجم معقول ومش بيتشغّل، وكان بيتنشر
    /// كأنه كامل. MediaExtractor هو نفس اللي بيتحقق بيه في مكان تاني في
    /// التطبيق، ومابيحتاجش ffprobe.
    private fun mediaLooksComplete(file: File): Boolean {
        val extractor = android.media.MediaExtractor()
        return try {
            extractor.setDataSource(file.absolutePath)
            var tracks = 0
            var durationUs = 0L
            for (index in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(index)
                if (format.containsKey(android.media.MediaFormat.KEY_MIME)) tracks += 1
                val trackDuration = if (format.containsKey(android.media.MediaFormat.KEY_DURATION)) {
                    format.getLong(android.media.MediaFormat.KEY_DURATION)
                } else {
                    0L
                }
                if (trackDuration > durationUs) durationUs = trackDuration
            }
            tracks > 0 && durationUs > 0L
        } catch (_: Throwable) {
            false
        } finally {
            try {
                extractor.release()
            } catch (_: Throwable) {
            }
        }
    }

    /// ملف مقطوع بيتشال من قدام المحرك، لكن بيتحفظ باسم .discarded بدل
    /// المسح: لو الفحص غلط (ملف سليم مااتقريش) البايتس موجودة، والمجلد
    /// كله بيتنضف لما التنزيل ينجح.
    private fun discard(file: File) {
        try {
            val parked = File(file.parentFile, file.name + ".discarded")
            if (parked.exists()) parked.delete()
            if (!file.renameTo(parked)) file.delete()
        } catch (_: Throwable) {
            try {
                file.delete()
            } catch (_: Throwable) {
            }
        }
    }

    /// قطع yt-dlp الناقصة (.part-Frag*) من محاولة اتقتلت: مش قابلة
    /// للاستكمال، وإعادة المحاولة عليها بتفشل بنفس الشكل.
    private fun deleteStaleFragments(dir: File) {
        try {
            dir.listFiles()?.forEach { file ->
                if (file.isFile && file.name.contains(".part-Frag")) {
                    try {
                        file.delete()
                    } catch (_: Throwable) {
                    }
                }
            }
        } catch (_: Throwable) {
        }
    }

    private fun resumeImpossible(text: String): Boolean {
        if (text.isBlank()) return false
        val lower = text.lowercase()
        return listOf(
            "unable to resume",
            "does not support resume",
            "http error 416",
            "requested range not satisfiable",
            "corrupt",
            "invalid data found",
            // قطع ناقصة من محاولة قتلت في النص: yt-dlp بيعيد المحاولة على
            // نفس القطعة المكسورة ويفشل تاني، فلازم تتمسح الأول.
            "fragment",
            "unable to download fragment",
        ).any { lower.contains(it) }
    }

    /// تنزيل مسار واحد على ملف، بتقدّم محوّل للمدى [from, to].
    private fun fetchStream(url: String, target: File, jobId: String, from: Double, to: Double) {
        var connection: HttpURLConnection? = null
        try {
            connection = (URL(url).openConnection() as HttpURLConnection).apply {
                connectTimeout = 15_000
                readTimeout = 20_000
                instanceFollowRedirects = true
                requestMethod = "GET"
            }
            val status = connection.responseCode
            if (status == 403 || status == 410) {
                throw TokenBlockedException("HTTP $status")
            }
            if (status !in 200..299) {
                throw IllegalStateException("HTTP $status")
            }
            val total = connection.getHeaderField("Content-Length")?.toLongOrNull() ?: 0L
            var written = 0L
            connection.inputStream.use { input ->
                target.outputStream().use { output ->
                    val buffer = ByteArray(64 * 1024)
                    var lastPercent = -1
                    while (true) {
                        if (stoppedJobs[jobId] != null) throw IllegalStateException("cancelled")
                        val read = input.read(buffer)
                        if (read <= 0) break
                        output.write(buffer, 0, read)
                        written += read
                        if (total > 0) {
                            val share = written.toDouble() / total.toDouble()
                            val percent = (from + (to - from) * share).coerceIn(0.0, 100.0)
                            val rounded = percent.toInt()
                            if (rounded != lastPercent) {
                                lastPercent = rounded
                                emit(
                                    mapOf(
                                        "jobId" to jobId,
                                        "status" to "downloading",
                                        "percent" to percent,
                                    )
                                )
                            }
                        }
                    }
                }
            }
            if (written <= 0L) throw IllegalStateException("ملف فاضي")
        } finally {
            try {
                connection?.disconnect()
            } catch (_: Throwable) {
            }
        }
    }

    /// دمج المسارين: نسخ بدون إعادة ترميز، والـmoov قدام.
    /// أي أداة دمجت آخر ملف مباشر: `MediaMuxer` أو `ffmpeg` أو `none`.
    private val directMuxers = java.util.Collections.synchronizedMap(HashMap<String, String>())

    /// عملاء رجّعوا 403 على الميديا في نفس الجلسة. المحاولة التانية بنفس
    /// العميل بتضيّع وقت المستخدم وبتوصل لنفس الرفض، فالمسار السريع
    /// بيتخطى ليهم والاختيار بيروح لعميل تاني.
    private val forbiddenClients = java.util.concurrent.ConcurrentHashMap.newKeySet<String>()

    /// دمج الصورة مع الصوت بنسخ مباشر من غير إعادة ترميز.
    ///
    /// الترتيب مقصود: `MediaMuxer` الأول، لأنه بينسخ التراكين جوّه أندرويد في
    /// ثواني ومش محتاج ملف ffmpeg تنفيذي. الأرشيف اللي المكتبة بتفكّه على
    /// أندرويد ١٠+ مافيهوش `usr/bin/ffmpeg` أصلًا، واللي بنعمله إحنا نسخة من
    /// `libffmpeg.so` في مسار اسمه ffmpeg — مكتبة مشتركة مش برنامج.
    /// ffmpeg بيفضل ورا الموكسر كاحتياطي (أجهزة قديمة، وملفات مش mp4).
    private fun muxParts(
        jobId: String,
        video: File,
        audio: File,
        out: File,
        note: (String) -> Unit,
    ): File? {
        if (out.exists()) out.delete()
        if (FastMediaMuxer.muxMp4(
                video,
                audio,
                out,
                isStopped = { stoppedJobs[jobId] != null },
                onError = { reason -> note("muxer: " + reason) },
            )
        ) {
            directMuxers[jobId] = "MediaMuxer"
            return out
        }
        // المستخدم وقف أو ألغى: ffmpeg على ملف نصه ناقص مش هيدّي حاجة.
        if (stoppedJobs[jobId] != null) {
            directMuxers[jobId] = "none"
            return null
        }
        // مفيش خيار تالت: ffmpeg اتشال من مسار الدمج خلاص، لأن اللي على
        // الجهاز مكتبة مش برنامج. لو الموكسر ماعرفش، العنصر بيفشل ويقول
        // السبب بدل ما يجرب حاجة مابتعملش حاجة.
        directMuxers[jobId] = "none"
        return null
    }

    /// ملف ترجمة جوّه الفيديو نفسه: نسخ بدون إعادة ترميز، والترجمة بقت
    /// mov_text بلغتها. المشغّل بتاع التطبيق وVLC ومشغّل النظام بيلاقوها
    /// من غير ما يدوّروا على ملف جنبه.
    ///
    /// بيرجّع true لو الفيديو الناتج جاهز. أي فشل بيرجّع false، وساعتها
    /// بننشر الفيديو زي ما هو — الترجمة الزيادة مش سبب لضيّاع تنزيل.
    /// استخراج الصوت من فيديو نزّلناه بنفسنا (مسار سريع): ffmpeg محلي،
    /// من غير أي محرك. بينشر الملف في مجموعة الصوت.
    private fun extractAudio(call: MethodCall, result: MethodChannel.Result) {
        val videoPath = call.argument<String>("videoPath") ?: ""
        val name = call.argument<String>("name") ?: "safi-audio"
        if (videoPath.isEmpty()) {
            result.success(mapOf("ok" to "0", "err" to "missing_path", "path" to ""))
            return
        }
        val busy = ItemOps.begin(videoPath, "audio_export")
        if (busy != null) {
            result.success(
                mapOf("ok" to "0", "err" to "item_busy", "detail" to busy, "path" to ""),
            )
            return
        }
        hardSubPool.execute {
            val work = File(context.cacheDir, "audio-" + System.currentTimeMillis())
            try {
                if (!work.mkdirs()) {
                    result.success(mapOf("ok" to "0", "err" to "workdir_failed", "path" to ""))
                    return@execute
                }
                val staged = stageFile(videoPath, "audio-in")
                if (staged == null) {
                    result.success(mapOf("ok" to "0", "err" to "video_missing", "path" to ""))
                    return@execute
                }
                val input = File(work, "in." + staged.file.extension.ifEmpty { "mp4" })
                staged.file.copyTo(input, overwrite = true)
                staged.copy?.delete()
                if (ffmpegExecutable() == null) {
                    result.success(mapOf("ok" to "0", "err" to "no_ffmpeg", "path" to ""))
                    return@execute
                }
                // مفيش مسار صوت أصلًا؟ ffmpeg كان بيرجع ملف فاضي والرسالة
                // «ffmpeg_failed» وهي مش السبب. الفحص من MediaExtractor قبل
                // أي تشغيل، والسبب الحقيقي بيتبعت للواجهة.
                if (!hasAudioTrack(input)) {
                    PlayTraceNative.mark(
                        "AUDIO_EXPORT",
                        mapOf("ok" to "0", "err" to "no_audio_stream", "name" to input.name.take(60)),
                    )
                    result.success(
                        mapOf(
                            "ok" to "0",
                            "err" to "no_audio_stream",
                            "detail" to "MediaExtractor: no audio track",
                            "path" to "",
                        ),
                    )
                    return@execute
                }
                // نسخ بلا إعادة ترميز لما الصيغة تسمح، وإلا mp3.
                // المهلة على طول الفيديو: ٢٥ ثانية كانت بتفشل فيديو طويل
                // وهو بيتحوّل لـmp3 على جهاز بطيء، والرسالة كانت "timeout".
                val audioSeconds = probeDurationSeconds(input) ?: 0
                val audioLimit = maxOf(25, 20 + audioSeconds / 2)
                val m4a = File(work, "out.m4a")
                var ok = runFfmpeg(
                    work,
                    limitSeconds = audioLimit,
                    args = listOf(
                        "-y",
                        "-i", input.absolutePath,
                        "-vn",
                        "-c:a", "copy",
                        m4a.absolutePath,
                    ),
                )
                var output = m4a
                if (!ok || !m4a.exists() || m4a.length() < 1024L) {
                    val mp3 = File(work, "out.mp3")
                    ok = runFfmpeg(
                        work,
                        limitSeconds = audioLimit,
                        args = listOf(
                            "-y",
                            "-i", input.absolutePath,
                            "-vn",
                            "-c:a", "libmp3lame",
                            "-q:a", "4",
                            mp3.absolutePath,
                        ),
                    )
                    output = mp3
                }
                if (!ok || !output.exists() || output.length() < 1024L) {
                    val stage = when {
                        lastAudioError.contains("timeout", ignoreCase = true) -> "timeout"
                        lastAudioError.isBlank() || lastAudioError == "-" -> "ffmpeg_failed"
                        else -> "ffmpeg_failed"
                    }
                    PlayTraceNative.mark(
                        "AUDIO_EXPORT",
                        mapOf(
                            "ok" to "0",
                            "err" to stage,
                            "secs" to audioSeconds.toString(),
                            "limit" to audioLimit.toString(),
                            "detail" to lastAudioError.take(300),
                        ),
                    )
                    result.success(
                        mapOf(
                            "ok" to "0",
                            "err" to stage,
                            "detail" to lastAudioError,
                            "path" to "",
                        ),
                    )
                    return@execute
                }
                // اسم نضيف: العنوان ممكن يكون فيه إيموجي أو # أو يكون فاضي.
                // safeDisplayName بيمسك المسارات والمحارف الممنوعة، والتسمية
                // هنا بتمنع الاسم الفاضي.
                val stem = name.trim().ifBlank { "safi-audio" }
                val named = File(work, stem + "." + output.extension)
                output.renameTo(named)
                val published = try {
                    MediaStoreSaver.publish(context, named, true)
                } catch (t: Throwable) {
                    ""
                }
                if (published.isNullOrEmpty()) {
                    PlayTraceNative.mark(
                        "AUDIO_EXPORT",
                        mapOf("ok" to "0", "err" to "publish_failed", "name" to named.name.take(80)),
                    )
                    result.success(mapOf("ok" to "0", "err" to "publish_failed", "path" to ""))
                    return@execute
                }
                // نداء اختياري: بعض تطبيقات الملفات بتقرا الفهرس القديم لحد
                // ما المسح يمشي، فالمقطع المقصوص يفضل مستخبي دقايق.
                try {
                    val scanPath = if (published.startsWith("content://")) {
                        Uri.parse(published).path ?: ""
                    } else {
                        published
                    }
                    if (scanPath.isNotEmpty()) {
                        MediaScannerConnection.scanFile(context, arrayOf(scanPath), null, null)
                    }
                } catch (_: Throwable) {
                }
                result.success(mapOf("ok" to "1", "err" to "-", "path" to published))
            } catch (t: Throwable) {
                result.success(
                    mapOf("ok" to "0", "err" to (t.message ?: "exception"), "path" to ""),
                )
            } finally {
                ItemOps.end(videoPath, "audio_export")
                try {
                    work.deleteRecursively()
                } catch (_: Throwable) {
                }
            }
        }
    }

    /// آخر سبب فشل من ffmpeg الصوت، بيتبعت في الرد بدل كلمة عامة.
    @Volatile
    private var lastAudioError: String = "-"

    /// ffmpeg بمهلة ٢٥ ثانية، بنفس مسار التشغيل المشترك: مفيش مجلد عمل،
    /// وكل المسارات مطلقة.
    private fun runFfmpeg(
        work: File,
        args: List<String>,
        limitSeconds: Int = 25,
    ): Boolean {
        val logFile = File(work, "ffmpeg-audio.log")
        val run = startFfmpeg(args, logFile)
        val process = run.process
        if (process == null) {
            lastAudioError = run.error
            logFile.delete()
            return false
        }
        return try {
            val finished = process.waitFor(limitSeconds.toLong(), java.util.concurrent.TimeUnit.SECONDS)
            if (!finished) {
                process.destroyForcibly()
                lastAudioError = "timeout ${limitSeconds}s"
                false
            } else {
                val ok = process.exitValue() == 0
                if (!ok) lastAudioError = lastMeaningfulLine(readTextOrEmpty(logFile))
                ok
            }
        } catch (t: Throwable) {
            lastAudioError = describeThrowable(t)
            false
        } finally {
            logFile.delete()
        }
    }

    /// قص مقطع من فيديو منزّل.
    ///
    /// **سبب وجوده:** القص كان بيتبعت للمحرك كـ`--download-sections` بس، وده
    /// بيخص مسار yt-dlp لوحده. مسار InnerTube المدموج ومسار التنزيل السريع
    /// ماكانوش بيبصّوا على `extras` خالص، فالمقطع كان بيتقص في مسار وبيتجاهل
    /// في التانيين — وده اللي كان المستخدم شايفه «القص مش شغال».
    ///
    /// الطريقة: نسخ بلا إعادة ترميز الأول (سريع، والجودة زي ما هي). لو النسخ
    /// فشل أو طلع ملف مقطوع/مدته غلط، إعادة ترميز دقيقة. و`-avoid_negative_ts
    /// make_zero` عشان الملف مايبدأش بطوابع سالبة بعد `-ss`.
    /// حفظ نص الترجمة وترجمتها: PDF منسّق أو نص عادي، في مجلد «مجلد الترجمات».
    private fun exportSubtitle(call: MethodCall, result: MethodChannel.Result) {
        val title = call.argument<String>("title") ?: ""
        val meta = call.argument<List<String>>("meta") ?: emptyList()
        val paragraphs = call.argument<List<String>>("paragraphs") ?: emptyList()
        if (paragraphs.isEmpty()) {
            result.success(mapOf("ok" to "0", "err" to "empty"))
            return
        }
        val saved = try {
            SubtitleExport.save(
                context,
                SubtitleExport.Request(
                    title = title,
                    meta = meta,
                    paragraphs = paragraphs,
                ),
            )
        } catch (t: Throwable) {
            null
        }
        PlayTraceNative.mark(
            "SUBTITLE_EXPORT",
            mapOf(
                "paragraphs" to paragraphs.size.toString(),
                "saved" to (if (saved == null) "0" else "1"),
                "name" to (saved ?: "-").take(80),
            ),
        )
        result.success(
            mapOf(
                "ok" to (if (saved == null) "0" else "1"),
                "name" to (saved ?: ""),
                "folder" to "التنزيلات/مجلد الترجمات",
            ),
        )
    }

    private fun trimVideo(call: MethodCall, result: MethodChannel.Result) {
        val videoPath = call.argument<String>("videoPath") ?: ""
        val start = (call.argument<Int>("startSeconds") ?: -1)
        val end = (call.argument<Int>("endSeconds") ?: -1)
        val language = call.argument<String>("language") ?: "und"
        // رقم الصف اللي في التطبيق: القص الطويل (إعادة ترميز) بيبعت تقدّم
        // حقيقي على الأحداث بالرقم ده.
        val trimJobId = call.argument<String>("jobId") ?: ""
        // قص دقيق مطلوب؟ التطبيق بيطلبه لما يكون في ترجمة هتظهر على المقطع:
        // النسخ بيبدأ من أقرب keyframe قبل الوقت المطلوب، والكيوات بتتزح على
        // الوقت المطلوب، فالترجمة كانت بتطلع بدري. الترميز الدقيق مابيقدّيش.
        val accurate = call.argument<Boolean>("accurate") ?: false

        // لازم قبل done(): الدالة المحلية بتقرا المتغيّر ده، والكوتلن
        // مابيسمحش لدالة محلية تقرا متغيّر معرّف بعدها في نفس البلوك —
        // وده كان خطأ الترجمة اللي وقّف البناء.
        var replaced = false

        fun done(
            ok: Boolean,
            stage: String,
            detail: String,
            path: String = "",
            mode: String = "-",
            durIn: Int = -1,
            durOut: Int = -1,
        ) {
            PlayTraceNative.mark(
                "TRIM_RESULT",
                mapOf(
                    "ok" to (if (ok) "1" else "0"),
                    "lang" to language,
                    "start" to start.toString(),
                    "end" to end.toString(),
                    "target" to (end - start).toString(),
                    "dur_in" to durIn.toString(),
                    "dur_out" to durOut.toString(),
                    "mode" to mode,
                    "err" to stage,
                    "detail" to detail.take(900),
                ),
            )
            result.success(
                mapOf(
                    "ok" to (if (ok) "1" else "0"),
                    "err" to stage,
                    "detail" to detail.take(1500),
                    "linkLib" to (Regex("library \"([^\"]+)\"").find(detail)?.groupValues?.get(1) ?: "-"),
                    "mode" to mode,
                    "durIn" to durIn.toString(),
                    "durOut" to durOut.toString(),
                    "target" to (end - start).toString(),
                    "videoPath" to path,
                    // الأصل اتشال فعلًا ولا لسه؟ الواجهة بتقول للمستخدم
                    // الحقيقة، مش «اتقص» وسايب الملفين.
                    "replaced" to replaced.toString(),
                    "oldPath" to videoPath,
                ),
            )
        }

        if (videoPath.isEmpty()) {
            done(false, "missing_path", "-")
            return
        }
        if (start < 0 || end <= start) {
            done(false, "bad_bounds", "start=$start end=$end")
            return
        }
        val busy = ItemOps.begin(videoPath, "trim")
        if (busy != null) {
            done(false, "item_busy", busy)
            return
        }
        hardSubPool.execute {
            val work = File(context.cacheDir, "trim-" + System.currentTimeMillis())
            activeTrimInputs.add(videoPath)
            try {
                if (!work.mkdirs()) {
                    done(false, "workdir_failed", "-")
                    return@execute
                }
                val staged = stageFile(videoPath, "trim-in")
                if (staged == null) {
                    done(false, "video_missing", videoPath.takeLast(80))
                    return@execute
                }
                val input = File(work, "in." + staged.file.extension.ifEmpty { "mp4" })
                staged.file.copyTo(input, overwrite = true)
                staged.copy?.delete()
                if (ffmpegExecutable() == null) {
                    done(false, "no_ffmpeg", "-")
                    return@execute
                }
                // النهاية ممكن تكون بعد آخر الفيديو. المقارنة بعد القص لازم
                // تكون مع الطول اللي ممكن يطلع فعلًا، مش مع الطلب الخام، وإلا
                // مقطع سليم بيترفض كأنه غلط.
                val sourceSeconds = probeDurationSeconds(input)
                val effectiveEnd =
                    if (sourceSeconds != null && sourceSeconds > start) {
                        minOf(end, sourceSeconds)
                    } else {
                        end
                    }
                val duration = (effectiveEnd - start).coerceAtLeast(1)
                val logFile = File(work, "ffmpeg-trim.log")
                val libPath = ffmpegLibraryPath()

                fun attempt(args: List<String>, out: File): Pair<Boolean, String> {
                    if (out.exists()) out.delete()
                    val started = System.currentTimeMillis()
                    // ffmpeg بيكتب تقدّمه في ملف، والقارئ تحت بيحوّله لنسبة
                    // على الصف. الملف جوّه مجلد العمل فبيتشال معاه.
                    val progressFile = File(work, "progress.txt")
                    if (progressFile.exists()) progressFile.delete()
                    val run = startFfmpeg(
                        args + listOf(
                            "-progress",
                            progressFile.absolutePath,
                            "-nostats",
                        ),
                        logFile,
                        mapOf("LD_LIBRARY_PATH" to libPath),
                    )
                    val process = run.process
                        ?: return false to ("exec: " + run.error)
                    watchTrimProgress(progressFile, process, trimJobId, duration)
                    // الحد بيتحسب من طول المقطع: إعادة ترميز مقطع طويل على
                    // جهاز بطيء بتعدي ١٨٠ ثانية وهي شغالة صح، وكانت
                    // بتتقص وتتبلّغ "timeout" كأنها فشلت.
                    val limitSeconds = maxOf(180L, 60L + duration.toLong() * 6L)
                    val finished = process.waitFor(limitSeconds, java.util.concurrent.TimeUnit.SECONDS)
                    if (!finished) {
                        process.destroyForcibly()
                        return false to "timeout"
                    }
                    val code = process.exitValue()
                    // الحد الأدنى كان 16 ك.ب، فمقطع سليم قصير كان بيتقري
                    // فاشل ويروح لإعادة ترميز مش محتاجها. الشرط الحقيقي:
                    // العملية نجحت والملف مش فاضي.
                    val ok = code == 0 && out.exists() && out.length() > 0L
                    val ms = System.currentTimeMillis() - started
                    return ok to ("code=$code ms=$ms " + ffmpegFailureTail(readTextOrEmpty(logFile)))
                }

                // ١) نسخ: سريع وبلا خسارة جودة.
                val copyOut = File(work, "copy.mp4")
                fun copyArgsFrom(from: Int) = listOf(
                    "-y",
                    "-ss", from.toString(),
                    "-i", input.absolutePath,
                    "-t", duration.toString(),
                    "-c", "copy",
                    "-avoid_negative_ts", "make_zero",
                    "-movflags", "+faststart",
                    copyOut.absolutePath,
                )
                val copyArgs = copyArgsFrom(start)
                var mode = "copy"
                var output = copyOut
                var ok = false
                var info = "-"
                if (accurate) {
                    // ترجمة هتظهر على المقطع: سيب النسخ وروح على الترميز
                    // الدقيق من الأول، عشان بداية المقطع تطابق الوقت المطلوب
                    // والكيوات ماتطلعش بدري.
                    mode = "accurate"
                } else {
                    val copied = attempt(copyArgs, copyOut)
                    ok = copied.first
                    info = copied.second
                    // القياس اللي بيحدد مصير النسخة. قبل كده كان بيتقاس
                    // ومايتكتبش، فالتقرير يقول «النسخ فشل» والحقيقة إن
                    // النسخة نجحت والمقارنة هي اللي رفضتها.
                    val measured = if (ok) probeDurationSeconds(copyOut) else null
                    PlayTraceNative.mark(
                        "TRIM_COPY_CHECK",
                        mapOf(
                            "ok" to (if (ok) "1" else "0"),
                            "expected" to duration.toString(),
                            "actual" to (measured?.toString() ?: "-"),
                            "tolerance" to COPY_TOLERANCE_SECONDS.toString(),
                            "info" to info.take(200),
                        ),
                    )
                    // النسخة أطول من المطلوب: بدأت من keyframe قبل الوقت.
                    // إعادة نسخ من نقطة متقدّمة بمقدار الزيادة أسرع بكتير
                    // من إعادة ترميز كاملة، وبتوصل لنفس الطول.
                    val overshoot = if (measured != null) measured - duration else 0
                    if (ok && overshoot in 1..60) {
                        val retry = attempt(copyArgsFrom(start + overshoot), copyOut)
                        PlayTraceNative.mark(
                            "TRIM_COPY_RETRY",
                            mapOf(
                                "from" to (start + overshoot).toString(),
                                "ok" to (if (retry.first) "1" else "0"),
                                "info" to retry.second.take(160),
                            ),
                        )
                        if (retry.first) {
                            ok = true
                            info = retry.second
                        }
                    }
                }
                // ٢) النسخ طلع ملف مقطوع أو فاضي: إعادة ترميز دقيقة.
                // النسخ بيبدأ من أقرب keyframe قبله، فالملف ممكن يطلع أطول
                // من المطلوب بشوية (أو أقصر). التسامح هنا ٣ ثواني في
                // الاتجاهين؛ برّاها إعادة ترميز دقيقة بدل مقطع غلط.
                if (!ok || !durationLooksRight(output, duration, COPY_TOLERANCE_SECONDS)) {
                    val encodeOut = File(work, "encode.mp4")
                    val encodeArgs = listOf(
                        "-y",
                        "-ss", start.toString(),
                        "-i", input.absolutePath,
                        "-t", duration.toString(),
                        "-c:v", "libx264",
                        "-preset", "veryfast",
                        "-crf", "23",
                        "-c:a", "aac",
                        "-avoid_negative_ts", "make_zero",
                        "-movflags", "+faststart",
                        encodeOut.absolutePath,
                    )
                    val second = attempt(encodeArgs, encodeOut)
                    mode = "encode"
                    if (!second.first) {
                        done(false, "ffmpeg_failed", second.second + " | copy: " + info, mode = mode)
                        return@execute
                    }
                    ok = true
                    output = encodeOut
                    info = second.second
                    // إعادة الترميز بتبدأ من غير محاذاة على keyframe، فالمفروض
                    // تطابق المطلوب. الفرق الصغير بيتسجّل، والكبير (أكتر من
                    // ٢ ثانية أو ١٥٪ من الطول) بيفشل القص: مقطع بطول غلط
                    // أسوأ من رسالة خطأ، ومدة صفر أو مفيش مدة أسوأ من الاتنين.
                    val encoded = probeDurationSeconds(encodeOut)
                    val drift = encoded?.let { kotlin.math.abs(it - duration) } ?: -1
                    // العتبة: clamp(max(1s، 5٪ من المطلوب)، 1s، 5s). الانحراف
                    // اللي بيعدي نص ثانية بيتسجّل تحذير، واللي بيعدي العتبة
                    // بيفشل القص.
                    val allowed = maxOf(1, duration * 5 / 100).coerceIn(1, 5)
                    PlayTraceNative.mark(
                        "TRIM_DURATION",
                        mapOf(
                            "mode" to "encode",
                            "target" to duration.toString(),
                            "actual" to (encoded?.toString() ?: "-"),
                            "drift" to drift.toString(),
                            "allowed" to allowed.toString(),
                        ),
                    )
                    if (encoded == null || encoded <= 0) {
                        done(false, "duration_missing", info, mode = mode)
                        return@execute
                    }
                    if (drift in 1..allowed) {
                        PlayTraceNative.mark(
                            "TRIM_DRIFT_WARN",
                            mapOf("drift" to drift.toString(), "allowed" to allowed.toString()),
                        )
                    }
                    if (drift > allowed) {
                        done(
                            false,
                            "duration_off",
                            "actual=$encoded target=$duration allowed=$allowed",
                            mode = mode,
                        )
                        return@execute
                    }
                }
                if (!ok) {
                    done(false, "ffmpeg_failed", info, mode = mode)
                    return@execute
                }
                var publishError = ""
                val published = try {
                    MediaStoreSaver.publish(context, output, false)
                } catch (t: Throwable) {
                    publishError = t.javaClass.simpleName + ": " + (t.message ?: "")
                    ""
                }
                if (published.isNullOrEmpty()) {
                    PlayTraceNative.mark(
                        "PUBLISH_FAIL",
                        mapOf(
                            "where" to "trim",
                            "err" to publishError.take(300),
                        ),
                    )
                    done(false, "publish_failed", info, mode = mode)
                    return@execute
                }
                val newFile = File(published)
                if (!newFile.exists() || newFile.length() <= 0L) {
                    try {
                        MediaDeleter.delete(context, published)
                    } catch (_: Throwable) {
                    }
                    done(false, "verify_failed", newFile.length().toString(), mode = mode)
                    return@execute
                }
                // التحقق قبل أي حذف، وبالترتيب ده بالظبط:
                //   ١) الملف مقروء من التطبيق (فتح ستريم وقراءة بايت).
                //   ٢) الصف ظاهر في MediaStore (الجاليري)، أو المسار في
                //      مجموعة الفيديو لما النشر رجّع مسار مطلق.
                //   ٣) الفهرس بيتحدّث بـscanFile.
                // أي واحدة تفشل: الأصل بيفضل مكانه والقص بيقول إنه فشل.
                val readable = canReadFromStart(newFile)
                // النشر بيرجع مساحة التطبيق الخاصة لما MediaStore يرفض
                // (وده مقصود: الملف يفضل مع المستخدم بدل ما يضيع). الملف
                // وقتها مش في الفهرس لأن مكانه مش مشترك، وده مش فشل قص:
                // القص نجح والملف مقروء. قبل كده كان بيترمي ويرجع الخطأ
                // للمستخدم مع إن الشغل خلص.
                val shared = published.startsWith(
                    android.os.Environment.getExternalStorageDirectory().absolutePath,
                )
                val indexed = !shared || indexedInMediaStore(published, isAudio = false)
                if (!shared) {
                    PlayTraceNative.mark(
                        "TRIM_APPDIR",
                        mapOf("path" to published.takeLast(80)),
                    )
                }
                if (!readable || !indexed) {
                    PlayTraceNative.mark(
                        "TRIM_VERIFY",
                        mapOf(
                            "readable" to (if (readable) "1" else "0"),
                            "indexed" to (if (indexed) "1" else "0"),
                            "path" to published.takeLast(80),
                        ),
                    )
                    try {
                        MediaDeleter.delete(context, published)
                    } catch (_: Throwable) {
                    }
                    done(
                        false,
                        if (!readable) "trimmed_unreadable" else "trimmed_not_indexed",
                        "readable=$readable indexed=$indexed " + published.takeLast(60),
                        mode = mode,
                    )
                    return@execute
                }
                scanPath(published)
                // القديم بيتشال بعد ما الجديد اتأكد، وبس.
                val deletedOld = try {
                    MediaDeleter.delete(context, videoPath) == MediaDeleter.DELETED
                } catch (_: Throwable) {
                    false
                }
                replaced = deletedOld
                PlayTraceNative.mark(
                    "TRIM_REPLACE",
                    mapOf(
                        "new" to published.takeLast(80),
                        "old" to videoPath.takeLast(80),
                        "deleted_old" to (if (deletedOld) "1" else "0"),
                    ),
                )
                // المرجع النهائي نص، مش File: إعادة التسمية بترجّع أحيانًا
                // content://، وFile("content://…") مسار nonsense بيتحوّل
                // لملف اسمه "content:" في الشغل. بنبني File بس لما يكون
                // مسار حقيقي.
                var finalRef: String = published
                // الاسم القديم بيتاخد بس لو الملف القديم اتشال فعلًا. لو
                // لسه موجود، الاسم متسجّل لصف تاني، وإعادة التسمية بتعمل
                // صفين بنفس الاسم أو بتفشل — فالمقطع بيفضل باسمه المميز،
                // والمسار ده هو اللي بيرجع للواجهة.
                if (deletedOld) {
                    val newUri = mediaUriFor(newFile)
                    if (newUri != null) {
                        val renamed = renameRow(newUri, File(videoPath).name)
                        if (!renamed.isNullOrEmpty()) finalRef = renamed
                    }
                } else {
                    PlayTraceNative.mark(
                        "TRIM_RENAME",
                        mapOf(
                            "skipped" to "1",
                            "reason" to "original_still_there",
                            "kept" to newFile.name.take(80),
                        ),
                    )
                }
                scanPath(finalRef)
                // المدد اللي بيقارنها التقرير: طول الأصل، وطول المقطع الناتج،
                // والمطلوب. من غيرها «القص نجح» كانت بتتقال على ملف كامل.
                // المسار النسبي (مجلد اختاره المستخدم) بيتحوّل لمسار مطلق
                // قبل ما يرجع للواجهة: «فتح» في التطبيق بيفتح أي حاجة مش
                // بادئة بـ/ في تطبيق تاني، فالفيديو يبان كأنه مش بيفتح.
                if (!finalRef.startsWith("/") && !finalRef.startsWith("content://")) {
                    val absolute = File(
                        android.os.Environment.getExternalStorageDirectory(),
                        finalRef,
                    )
                    if (absolute.exists()) finalRef = absolute.absolutePath
                }
                val finalFile = if (finalRef.startsWith("content://")) newFile else File(finalRef)
                val durIn = probeDurationSeconds(input)
                val durOut = probeDurationSeconds(finalFile)
                done(
                    true,
                    "-",
                    finalFile.name + " " + info,
                    finalRef,
                    mode,
                    durIn ?: -1,
                    durOut ?: -1,
                )
            } catch (t: Throwable) {
                done(false, "exception", describeThrowable(t))
            } finally {
                activeTrimInputs.remove(videoPath)
                ItemOps.end(videoPath, "trim")
                try {
                    work.deleteRecursively()
                } catch (_: Throwable) {
                }
            }
        }
    }

    /// صورة JPEG من أول الفيديو، في الكاش، وبترجّع مسارها.
    ///
    /// من MediaMetadataRetriever: جزء من النظام ومش بيتحزم مع التطبيق.
    private fun videoThumbnail(file: File): String? {
        if (!file.exists() || file.length() <= 0L) return null
        val retriever = android.media.MediaMetadataRetriever()
        return try {
            retriever.setDataSource(file.absolutePath)
            val frame = retriever.getFrameAtTime(
                0,
                android.media.MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
            ) ?: return null
            val out = File(context.cacheDir, "thumb-" + System.currentTimeMillis() + ".jpg")
            java.io.FileOutputStream(out).use { stream ->
                frame.compress(android.graphics.Bitmap.CompressFormat.JPEG, 82, stream)
            }
            frame.recycle()
            if (out.length() > 0L) out.absolutePath else null
        } catch (_: Throwable) {
            null
        } finally {
            try {
                retriever.release()
            } catch (_: Throwable) {
            }
        }
    }

    /// الملف مقروء فعلًا من التطبيق؟ مش `exists` بس: النشر ممكن يرجّع مسار
    /// وصفّه، والقراءة تفشل (صلاحية، ملف صفري، مورد اتقفل).
    private fun canReadFromStart(file: File): Boolean {
        if (!file.exists() || !file.canRead() || file.length() <= 0L) return false
        return try {
            java.io.FileInputStream(file).use { stream ->
                val head = ByteArray(16)
                stream.read(head) > 0
            }
        } catch (_: Throwable) {
            false
        }
    }

    /// الملف ظاهر في فهرس الوسائط (الجاليري)؟ بالـURI اللي رجع من النشر لو
    /// كان `content://`، وبالمسار لو كان مسار.
    private fun indexedInMediaStore(published: String, isAudio: Boolean): Boolean {
        if (published.isBlank()) return false
        val resolver = context.contentResolver
        if (published.startsWith("content://")) {
            return try {
                resolver.openInputStream(Uri.parse(published))?.use { stream ->
                    val head = ByteArray(16)
                    stream.read(head) > 0
                } ?: false
            } catch (_: Throwable) {
                false
            }
        }
        val file = File(published)
        if (!file.exists()) return false
        val collection = if (isAudio) {
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        } else {
            MediaStore.Video.Media.EXTERNAL_CONTENT_URI
        }
        // الصف بيتدوّر بالمسار (أندرويد ١٠+) أو بالاسم (الأقدم).
        val projection = arrayOf(MediaStore.MediaColumns._ID)
        val selection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.MediaColumns.RELATIVE_PATH + " LIKE ? AND " +
                MediaStore.MediaColumns.DISPLAY_NAME + "=?"
        } else {
            MediaStore.MediaColumns.DATA + " LIKE ?"
        }
        val args = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            arrayOf("%Safi%", file.name)
        } else {
            arrayOf("%/" + file.name)
        }
        return try {
            resolver.query(collection, projection, selection, args, null)?.use { cursor ->
                cursor.moveToFirst()
            } ?: false
        } catch (_: Throwable) {
            // الاستعلام فشل: بنعتبر الفهرس مش متأكد، والمسار مقروء كفاية.
            true
        }
    }

    /// تحديث فهرس الوسائط للمسار ده. بعض تطبيقات الملفات بتقرا فهرس قديم
    /// لحد ما المسح يمشي.
    private fun scanPath(path: String) {
        try {
            // Uri.path على content:// بيرجّع مسار افتراضي زي
            // /external/video/media/1234 — مش ملف على الجهاز، وscanFile
            // بيه بيدوّر على حاجة مش موجودة. بنقرا عمود _data بدل كده،
            // ولو مش متاح بنتخطى المسح (الصف متسجل أصلًا).
            val scan = if (path.startsWith("content://")) {
                mediaDataPath(path)
            } else {
                path
            }
            if (scan.isNotEmpty()) {
                android.media.MediaScannerConnection.scanFile(context, arrayOf(scan), null, null)
            }
        } catch (_: Throwable) {
            // المسح مش شرط للنجاح: الملف موجود والصف متسجل.
        }
    }

    /// أثر من محاولة سابقة بيستحق إنه يفضل: اللي --continue بيبني عليه،
    /// واللي المسار السريع بيكتبه. المجموعة دي هي المرجع الوحيد، فالسطر
    /// اللي بيحسب البقايا واللي بينضّف بيمشوا على نفس القاعدة.
    private fun isResumableArtifact(name: String): Boolean =
        name.endsWith(".part") ||
            name.endsWith(".ytdl") ||
            name.startsWith("out.") ||
            name.startsWith("fast.")

    /// مسار الملف الحقيقي لصف MediaStore، أو "" لو مش متاح.
    private fun mediaDataPath(uri: String): String {
        return try {
            context.contentResolver.query(
                Uri.parse(uri),
                arrayOf(MediaStore.MediaColumns.DATA),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) ?: "" else ""
            } ?: ""
        } catch (_: Throwable) {
            ""
        }
    }

    /// ملفات القص الشغالة دلوقتي. نقل ملف للخزنة وهو بيتقص معناه إن القص
    /// بيقرا ملف اتشال من مكانه، فالنقل بيترفض بدل ما يضيّع الشغل.
    private val activeTrimInputs = java.util.concurrent.ConcurrentHashMap.newKeySet<String>()

    /// مدة الملف المقطوع قريبة من المطلوب؟
    ///
    /// النسخ على حدود مش keyframe بيرجّع ملف أطول أو أقصر بشكل واضح، وساعتها
    /// بنعيد الترميز بدل ما نسيب المستخدم بمقطع غلط. التسامح ثابت بالثواني
    /// (مش نسبة من الطول): القص ثانيتين كان بيتسامح فيه ٢ ثانية، والقص
    /// دقيقة كان بيتسامح فيه ١٥ — وده كان بيخلّي مقطع غلط يعدّي.
    private fun durationLooksRight(
        file: File,
        expectedSeconds: Int,
        toleranceSeconds: Int,
    ): Boolean = TrimProgress.durationLooksRight(
        probeDurationSeconds(file),
        expectedSeconds,
        toleranceSeconds,
    )

    /// مدة الملف بالثواني من ffprobe (المحزوم في نفس الحزمة).
    /// رقم الجودة اللي بيتقال للمستخدم: الضلع الأصغر لما العرض معروف.
    ///
    /// فيديو رأسي 1080×1920 كان بيتسمى 1920p لأن الكود كان بياخد الارتفاع
    /// الخام، والاسم ده مش موجود في يوتيوب ولا في دماغ المستخدم.
    private fun qualityLabel(width: Int, height: Int): Int {
        if (width <= 0 || height <= 0) return height
        return kotlin.math.min(width, height)
    }

    /// فيه مسار صوت جوّه الملف؟
    ///
    /// الحكم من MediaExtractor، لأنه جزء من النظام ومش بيتحزم مع التطبيق.
    /// ffprobe مش مضمون إنه موجود: تقرير الجهاز بيقول إن مجلد المكتبات فيه
    /// ffmpeg بس، ففحص بيعتمد عليه كان بيتخطى نفسه في صمت.
    private fun hasAudioTrack(file: File): Boolean {
        var extractor: android.media.MediaExtractor? = null
        try {
            extractor = android.media.MediaExtractor()
            extractor.setDataSource(file.absolutePath)
            for (index in 0 until extractor.trackCount) {
                val mime = extractor.getTrackFormat(index)
                    .getString(android.media.MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("audio/")) return true
            }
            return false
        } catch (_: Throwable) {
            // مقدرناش نقرا الحاوية: بنجرّب ffprobe لو موجود، وإلا بنسيب
            // التنزيل يمشي بدل ما نرفض ملف سليم على فحص مش متاح.
            return hasStream(file, "audio")
        } finally {
            try {
                extractor?.release()
            } catch (_: Throwable) {
            }
        }
    }

    /// فيه مسار من النوع المطلوب (audio/video) جوّه الملف؟ ffprobe هو
    /// الحكم، مش امتداد الملف ولا حجمه.
    private fun hasStream(file: File, kind: String): Boolean {
        val probe = ffprobeBinary() ?: return true
        return try {
            val builder = ProcessBuilder(
                probe.absolutePath,
                "-v", "error",
                "-show_entries", "stream=codec_type",
                "-of", "default=nw=1:nk=1",
                file.absolutePath,
            ).redirectErrorStream(true)
            builder.environment()["LD_LIBRARY_PATH"] = ffmpegLibraryPath()
            val process = builder.start()
            val output = process.inputStream.bufferedReader().readText()
            process.waitFor()
            output.lineSequence().any { it.trim() == kind }
        } catch (_: Throwable) {
            // مفيش ffprobe: مش هنوقف تنزيل سليم على فحص مش متاح.
            true
        }
    }

    private fun probeDurationSeconds(file: File): Int? {
        val probe = ffprobeBinary()
        if (probe == null) return mediaDurationSeconds(file)
        return try {
            val builder = ProcessBuilder(
                probe.absolutePath,
                "-v", "error",
                "-show_entries", "format=duration",
                "-of", "default=nw=1:nk=1",
                file.absolutePath,
            ).redirectErrorStream(true)
            builder.environment()["LD_LIBRARY_PATH"] = ffmpegLibraryPath()
            val process = builder.start()
            val output = process.inputStream.bufferedReader().readText()
            process.waitFor()
            output.trim().toDoubleOrNull()?.toInt() ?: mediaDurationSeconds(file)
        } catch (_: Throwable) {
            // ffprobe موجود ومش قادر: بنقيس بطريقة النظام بدل ما نرجّع null.
            mediaDurationSeconds(file)
        }
    }

    /// مدة الملف من MediaMetadataRetriever: جزء من النظام، ومش بيتحزم مع
    /// التطبيق. من غيره (مفيش ffprobe) كل الأمداد كانت بترجع null، وده اللي
    /// خلّى dur_in و dur_out يطلعوا -1 في تقرير القص.
    private fun mediaDurationSeconds(file: File): Int? {
        val retriever = android.media.MediaMetadataRetriever()
        return try {
            retriever.setDataSource(file.absolutePath)
            val ms = retriever
                .extractMetadata(android.media.MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull() ?: return null
            if (ms <= 0) null else (ms / 1000L).toInt()
        } catch (_: Throwable) {
            null
        } finally {
            try {
                retriever.release()
            } catch (_: Throwable) {
            }
        }
    }

    /// صورة الغلاف اللي المحرك نزّلها مع الفيديو (--write-thumbnail).
    ///
    /// بتتحفظ في مساحة التطبيق الدائمة مش في الكاش: الصف لازم يفضل شايف
    /// الصورة بعد إعادة التشغيل ومن غير نت. الاسم مشتق من مسار الفيديو
    /// المنشور، فصف واحد = صورة واحدة مفيش تعارض.
    private fun saveThumbnail(
        dirs: List<File>,
        baseNames: List<String>,
        mediaPath: String,
    ): String {
        if (mediaPath.isEmpty()) return ""
        val imageExt = setOf("jpg", "jpeg", "png", "webp")
        val candidates = mutableListOf<File>()
        for (dir in dirs) {
            val files = dir.listFiles() ?: continue
            for (file in files) {
                if (!file.isFile || file.length() < 512L) continue
                if (!imageExt.contains(file.extension.lowercase())) continue
                val base = file.nameWithoutExtension
                if (baseNames.any { it.isNotEmpty() && base.startsWith(it) }) {
                    candidates.add(file)
                }
            }
        }
        val source = candidates.firstOrNull() ?: return ""
        return try {
            val outDir = File(context.filesDir, "thumbs").apply { mkdirs() }
            val out = File(
                outDir,
                Integer.toHexString(mediaPath.hashCode()) + "." + source.extension.lowercase(),
            )
            source.copyTo(out, overwrite = true)
            out.absolutePath
        } catch (_: Throwable) {
            ""
        }
    }

    /// صورة الغلاف لما المسار السريع هو اللي نزّل الملف: مفيش ملف صورة
    /// جنبه، فبننزّل الرابط اللي الفحص رجّعه (مش رابط مخمّن) بنفس الشروط.
    private fun fetchThumbnail(url: String, mediaPath: String): String {
        if (url.isEmpty() || mediaPath.isEmpty()) return ""
        return try {
            val outDir = File(context.filesDir, "thumbs").apply { mkdirs() }
            val ext = when {
                url.contains(".png", true) -> "png"
                url.contains(".webp", true) -> "webp"
                else -> "jpg"
            }
            val out = File(outDir, Integer.toHexString(mediaPath.hashCode()) + "." + ext)
            val connection = java.net.URL(url).openConnection() as java.net.HttpURLConnection
            connection.connectTimeout = 8000
            connection.readTimeout = 8000
            connection.instanceFollowRedirects = true
            connection.setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android 13)")
            connection.inputStream.use { input ->
                out.outputStream().use { output -> input.copyTo(output) }
            }
            connection.disconnect()
            if (out.length() < 512L) {
                out.delete()
                ""
            } else {
                out.absolutePath
            }
        } catch (_: Throwable) {
            ""
        }
    }

    /// الخزنة: نقل الملف لمساحة التطبيق الخاصة وإخفاؤه من النظام.
    ///
    /// علامة في قاعدة بيانات التطبيق مش خزنة: الملف بيفضل في الجاليري
    /// والتنزيلات وأي تطبيق ملفات بيلاقيه. فالنقل هنا حقيقي:
    ///   ١) نسخة في filesDir/vault (مساحة التطبيق، مش مقروءة لتطبيق تاني
    ///      على أندرويد ١٠+).
    ///   ٢) صف MediaStore بيتشال، والملف العام بيتحذف — فالملف بيختفي من
    ///      الجاليري ومن مجلد التنزيلات.
    /// مفيش حذف قبل ما النسخة الخاصة تتأكد: الفشل في النص بيسيب الملف
    /// العام زي ما هو بدل ما يضيّعه.
    private fun vaultMove(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path") ?: ""
        val isAudio = call.argument<Boolean>("isAudio") ?: false
        if (path.isEmpty()) {
            result.success(mapOf("ok" to "0", "err" to "missing_path", "path" to ""))
            return
        }
        // أي عملية شغالة على الملف ده: النقل بيشيل الملف من تحتها.
        val busy = ItemOps.begin(path, "vault_move")
        if (busy != null) {
            result.success(mapOf("ok" to "0", "err" to "item_busy", "detail" to busy, "path" to ""))
            return
        }
        Thread {
            try {
                val source = File(path)
                if (!source.exists() || source.length() < 1024L) {
                    result.success(mapOf("ok" to "0", "err" to "missing_file", "path" to ""))
                    return@Thread
                }
                val vault = File(context.filesDir, "vault").apply { mkdirs() }
                // علامة إن المجلد ده مش وسائط: أي فاحص ميديا بيتخطاه.
                try {
                    val marker = File(vault, ".nomedia")
                    if (!marker.exists()) marker.writeText("")
                } catch (_: Throwable) {
                    // العلامة مش شرط لشغل الخزنة: الملفات في مساحة خاصة أصلًا.
                }
                val target = File(
                    vault,
                    Integer.toHexString(path.hashCode()) + "_" + source.name,
                )
                source.copyTo(target, overwrite = true)
                if (!target.exists() || target.length() < 1024L) {
                    result.success(mapOf("ok" to "0", "err" to "copy_failed", "path" to ""))
                    return@Thread
                }
                // بعد النسخة المؤكدة بس: الملف العام وصفّه في MediaStore.
                val deleted = MediaDeleter.delete(context, path)
                PlayTraceNative.mark(
                    "VAULT_MOVE",
                    mapOf(
                        "bytes" to target.length().toString(),
                        "deleted" to deleted,
                        "audio" to (if (isAudio) "1" else "0"),
                    ),
                )
                result.success(
                    mapOf(
                        "ok" to "1",
                        "err" to "-",
                        "path" to target.absolutePath,
                        "deleted" to deleted,
                    ),
                )
            } catch (t: Throwable) {
                result.success(
                    mapOf("ok" to "0", "err" to (t.message ?: "exception"), "path" to ""),
                )
            } finally {
                // القفل بيتفكّ في كل الحالات، وإلا الملف يفضل مقفول للأبد
                // بعد أول فشل.
                ItemOps.end(path, "vault_move")
            }
        }.start()
    }

    /// رجوع الملف من الخزنة: بينشر من جديد في MediaStore (فبيرجع للجاليري
    /// والتنزيلات)، وبعد النشر بس بيتشال من مساحة التطبيق.
    private fun vaultRestore(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path") ?: ""
        val isAudio = call.argument<Boolean>("isAudio") ?: false
        if (path.isEmpty()) {
            result.success(mapOf("ok" to "0", "err" to "missing_path", "path" to ""))
            return
        }
        val busy = ItemOps.begin(path, "vault_restore")
        if (busy != null) {
            result.success(mapOf("ok" to "0", "err" to "item_busy", "detail" to busy, "path" to ""))
            return
        }
        Thread {
            try {
                val source = File(path)
                if (!source.exists()) {
                    result.success(mapOf("ok" to "0", "err" to "missing_file", "path" to ""))
                    return@Thread
                }
                // المصدر مايتشالش هنا: التحقق بيحصل بعدين، والملف لازم
                // يفضل في الخزنة لو النشر طلع مرجع مش مقروء.
                val published = MediaStoreSaver.publish(
                    context = context,
                    source = source,
                    isAudio = isAudio,
                    deleteSource = false,
                )
                if (published.isNullOrEmpty()) {
                    result.success(mapOf("ok" to "0", "err" to "publish_failed", "path" to ""))
                    return@Thread
                }
                // النسخة الجديدة بتتأكد قبل ما الخاصة تتشال. قبل كده كان
                // الحذف بيحصل على طول: لو النشر رجّع URI والنسخة فاضية أو
                // ناقصة، الملف يضيع من الاتنين.
                // المرجع اللي رجع من النشر ممكن يكون: مسار مطلق، مسار
                // نسبي جوّه مجلد اختاره المستخدم، أو content URI. المسار
                // النسبي هو اللي كان بيرجع للواجهة ويحفظ في الصف، وبعدها
                // «فتح» و«مشاركة» بيفشلوا والملف باين للمستخدم إنه رجع
                // وهو مش راجع. بنحوّله لمرجع مقروء، ولو مش قادرين الملف
                // بيفضل في الخزنة بدل ما يضيع.
                val resolved = resolveRestored(published)
                if (resolved == null) {
                    PlayTraceNative.mark(
                        "VAULT_RESTORE",
                        mapOf("published" to "0", "err" to "unverified"),
                    )
                    result.success(
                        mapOf("ok" to "0", "err" to "unverified_restore", "path" to ""),
                    )
                    return@Thread
                }
                source.delete()
                PlayTraceNative.mark(
                    "VAULT_RESTORE",
                    mapOf(
                        "published" to "1",
                        "audio" to (if (isAudio) "1" else "0"),
                        "via" to restoredVia,
                    ),
                )
                result.success(mapOf("ok" to "1", "err" to "-", "path" to resolved))
            } catch (t: Throwable) {
                result.success(
                    mapOf("ok" to "0", "err" to (t.message ?: "exception"), "path" to ""),
                )
            } finally {
                ItemOps.end(path, "vault_restore")
            }
        }.start()
    }

    /// مرجع مقروء للملف اللي رجع من النشر، أو null لو مش مقروء.
    private var restoredVia = "-"

    private fun resolveRestored(published: String): String? {
        // ١) content URI: بنقرا بايت واحد، والحجم مش مضمون إنه معروف.
        if (published.startsWith("content://")) {
            val readable = try {
                context.contentResolver.openInputStream(Uri.parse(published))?.use { input ->
                    input.read() >= 0
                } ?: false
            } catch (_: Throwable) {
                false
            }
            restoredVia = if (readable) "uri" else "uri_unreadable"
            return if (readable) published else null
        }
        // ٢) مسار مطلق.
        if (published.startsWith("/")) {
            val file = File(published)
            val ok = file.isFile && file.length() > 0L
            restoredVia = if (ok) "absolute" else "absolute_missing"
            return if (ok) published else null
        }
        // ٣) مسار نسبي (مجلد اختاره المستخدم): بنجرّبه على التخزين المشترك،
        // وبعدها بندوّر عليه في الميديا ستور بالاسم.
        val absolute = File(android.os.Environment.getExternalStorageDirectory(), published)
        if (absolute.isFile && absolute.length() > 0L) {
            restoredVia = "relative_to_absolute"
            return absolute.absolutePath
        }
        val uri = mediaUriForName(absolute)
        restoredVia = if (uri != null) "relative_to_uri" else "relative_unresolved"
        return uri?.toString()
    }

    /// حجم الملف المنشور من الـURI بتاعه، أو null لو مش معروف.
    private fun publishedSize(published: String): Long? {
        return try {
            val uri = Uri.parse(published)
            context.contentResolver.openAssetFileDescriptor(uri, "r")?.use { it.length }
        } catch (_: Throwable) {
            null
        }
    }

    /// عرض وطول أول ستريم صورة في الملف.
    ///
    /// الصندوق المدوّر بيتعمل صورة بنفس مقاس الإطار، وأي رقم مخمّن هنا
    /// بيطلّع الصندوق مزوّغ أو في مكانه الغلط على الفيديو الرأسي.
    private fun probeVideoSize(file: File): Map<String, Int>? {
        return try {
            val probe = ffprobeBinary() ?: return null
            val builder = ProcessBuilder(
                probe.absolutePath,
                "-v", "error",
                "-select_streams", "v:0",
                "-show_entries", "stream=width,height",
                "-of", "csv=p=0:s=x",
                file.absolutePath,
            ).redirectErrorStream(true)
            builder.environment()["LD_LIBRARY_PATH"] = ffmpegLibraryPath()
            val process = builder.start()
            val output = process.inputStream.bufferedReader().readText()
            process.waitFor()
            val parts = output.trim().split("x")
            if (parts.size != 2) return null
            val width = parts[0].trim().toIntOrNull() ?: return null
            val height = parts[1].trim().toIntOrNull() ?: return null
            if (width <= 0 || height <= 0) null else
                mapOf("width" to width, "height" to height)
        } catch (_: Throwable) {
            null
        }
    }

    /// إظهار الترجمة في الصورة: تنفيذ منفصل تمامًا (ثريد لوحده) عشان إعادة
    /// ترميز ٦٠-١٢٠ ثانية ماتسدّش الفحص ولا التنزيل.
    private val hardSubPool = Executors.newSingleThreadExecutor()
    @Volatile private var hardSubCancelled = false

    private fun burnSubtitles(call: MethodCall, result: MethodChannel.Result) {
        val videoPath = call.argument<String>("videoPath") ?: ""
        val assText = call.argument<String>("assText") ?: ""
        val language = call.argument<String>("language") ?: "und"
        // مسار ملف الصور المرسومة (زوايا مدورة). موجود = الإظهار بالـoverlay،
        // مش موجود = مسار ass القديم (مستطيل).
        val captionsList = call.argument<String>("captionsList") ?: ""
        // طول الجودة المختارة (لو الواجهة بعتته) بيحدد معدل بت المشفّر الصلب.
        burnTargetHeight = call.argument<Int>("height") ?: 0

        fun done(ok: Boolean, stage: String, detail: String, path: String = "") {
            PlayTraceNative.mark(
                "SUBTITLE_HARDSUB",
                mapOf(
                    "ok" to (if (ok) "1" else "0"),
                    "lang" to language,
                    "err" to stage,
                    "detail" to detail.take(900),
                ),
            )
            result.success(
                mapOf(
                    "ok" to (if (ok) "1" else "0"),
                    "err" to stage,
                    "detail" to detail.take(1500),
                    "linkLib" to (Regex("library \"([^\"]+)\"").find(detail)?.groupValues?.get(1) ?: "-"),
                    "videoPath" to path,
                ),
            )
        }

        if (videoPath.isEmpty() || assText.isEmpty()) {
            done(false, "missing_args", "-")
            return
        }
        // مساحة كافية قبل أي شغل: إعادة الترميز بتكتب نسخة كاملة.
        try {
            val stat = StatFs(context.cacheDir.absolutePath)
            val free = stat.availableBytes
            if (free < 250L * 1024L * 1024L) {
                done(false, "low_storage", free.toString())
                return
            }
        } catch (_: Throwable) {
        }
        hardSubCancelled = false
        // نفس قفل الملف: الإظهار بيقرأ الفيديو، فمينفعش قص أو نقل للخزنة
        // أو مسح يمشي عليه في نفس الوقت. ده اللي كان بيطلّع video_missing
        // على ملف موجود.
        val burnBusy = ItemOps.begin(videoPath, "burn")
        if (burnBusy != null) {
            done(false, "item_busy", burnBusy)
            return
        }
        hardSubPool.execute {
            val work = File(context.cacheDir, "burn-" + System.currentTimeMillis())
            try {
                if (!work.mkdirs()) {
                    done(false, "workdir_failed", "-")
                    return@execute
                }
                val staged = stageFile(videoPath, "burn-in")
                if (staged == null) {
                    done(false, "video_missing", videoPath.takeLast(80))
                    return@execute
                }
                // أسماء بسيطة جوه مجلد العمل: فلتر ass بيتعبّى من المسارات
                // اللي فيها مسافات أو نقطتين.
                val input = File(work, "in." + staged.file.extension.ifEmpty { "mp4" })
                staged.file.copyTo(input, overwrite = true)
                staged.copy?.delete()
                val ass = File(work, "sub.ass")
                ass.writeText(assText, Charsets.UTF_8)
                // fontconfig على أندرويد مفيش عنده fonts.conf أصلاً، فlibass
                // بيفشل بـ"Cannot load default config file" أو بيرسم مربعات.
                // مسار فيه & أو < بيكسر الـXML، والملف كله بيبقى غير صالح
                // وساعتها libass بيرجع لمربعات.
                fun xmlEscape(value: String): String = value
                    .replace("&", "&amp;")
                    .replace("<", "&lt;")
                    .replace(">", "&gt;")
                val fontsConf = File(work, "fonts.conf")
                fontsConf.writeText(
                    "<?xml version=\"1.0\"?>\n" +
                        "<fontconfig>" +
                        "<dir>" + xmlEscape(work.absolutePath) + "</dir>" +
                        "<dir>/system/fonts</dir>" +
                        "<cachedir>" + xmlEscape(File(work, "cache").absolutePath) + "</cachedir>" +
                        "</fontconfig>\n",
                    Charsets.UTF_8,
                )
                val font = File(work, "NotoSansArabic-SemiBold.ttf")
                try {
                    context.assets.open("flutter_assets/assets/fonts/NotoSansArabic-SemiBold.ttf").use { stream ->
                        font.outputStream().use { out -> stream.copyTo(out) }
                    }
                } catch (t: Throwable) {
                    done(false, "font_missing", t.message ?: "-")
                    return@execute
                }
                // مش كل روم فيها عيلة الخط العربي بنفس الاسم. بنسجّل اللي
                // اتلاقى فعلًا: الملف المرفق، وأقرب خط عربي على الجهاز،
                // واللي force_style بيعتمد عليه.
                val systemArabic = try {
                    File("/system/fonts").listFiles()?.firstOrNull { candidate ->
                        val name = candidate.name.lowercase()
                        name.contains("arabic") || name.contains("naskh")
                    }?.absolutePath ?: "-"
                } catch (_: Throwable) {
                    "-"
                }
                val fontOk = font.length() > 1024L
                PlayTraceNative.mark(
                    "BURN_FONT",
                    mapOf(
                        "bundled" to font.absolutePath,
                        "bytes" to font.length().toString(),
                        "system" to systemArabic,
                        "used" to (if (fontOk) "bundled" else "system"),
                    ),
                )
                val ffmpeg = ffmpegBinary()
                if (ffmpeg == null) {
                    done(false, "no_ffmpeg", "-")
                    return@execute
                }
                val logFile = File(work, "ffmpeg.log")
                val outFile = File(work, "out.mp4")
                // نفس مسار المكتبات بتاع الفحص: ffmpeg + python مع بعض.
                // قبل كده كان مجلد الملف التنفيذي بس، فمكتبات libav* (ومكتبات
                // python المشتركة) ماكانوش على المسار خالص.
                val libPath = ffmpegLibraryPath()
                // الفلتر واحد للاتنين: مسار ass ومجلد الخطوط كاملين.
                // force_style بتثبّت عيلة الخط العربي بالاسم اللي جوه الملف
                // اللي اتنسخ فوق. من غيرها libass بياخد خط النظام، والخط
                // الافتراضي على أندرويد مالوش عربي في بعض الإصدارات.
                val filterArg =
                    "ass=" + filterPath(ass) +
                        ":fontsdir=" + filterPath(work) +
                        ":force_style='FontName=Noto Sans Arabic'"

                // الكابشن المرسوم: ملف concat فيه صورة لكل كيو وصورة شفافة
                // للفواصل. بيتقرأ كستريم تاني فوق الفيديو، فالصندوق المدوّر
                // بيظهر بكسلاته بالظبط زي ما اترسم.
                val captionInput =
                    captionsList.takeIf { it.isNotEmpty() }?.let { File(it) }
                var useOverlay = captionInput != null &&
                    captionInput.exists() && captionInput.length() > 16L
                val overlayFilter =
                    "[1:v]format=rgba[c];[0:v][c]overlay=0:H-h:eof_action=pass:format=auto[v]"

                // MediaCodec بيرفض عرض مش متوافق مع محاذاة ١٦ (٦٣٨ مثلًا)،
                // والرفض ده كان بيخلّي كل إظهار يقع على libx264 البطيء.
                // الحل الوحيد الآمن: حشو (pad) لحد أقرب مضاعف ١٦ — بيتضاف
                // شريط أسود أقل من ١٦ بكسل على اليمين/تحت، والصورة نفسها
                // مابتتكبّرش ولا تتصغّر. الحشو للمشفّر الصلب بس؛ لو رجع
                // لـlibx264 الأبعاد الأصلية بترجع زي ما هي.
                val padFilter = "pad=ceil(iw/16)*16:ceil(ih/16)*16:0:0"

                fun burnArgs(encoder: String): List<String> {
                    val hardware = encoder != "libx264"
                    val head = mutableListOf("-y", "-i", input.absolutePath)
                    if (useOverlay && captionInput != null) {
                        val chain = if (hardware) {
                            overlayFilter.replace("format=auto[v]", "format=auto,$padFilter,format=yuv420p[v]")
                        } else {
                            overlayFilter
                        }
                        head.addAll(
                            listOf(
                                "-f", "concat", "-safe", "0",
                                "-i", captionInput.absolutePath,
                                "-filter_complex", chain,
                                "-map", "[v]", "-map", "0:a?",
                            ),
                        )
                    } else {
                        val chain = if (hardware) "$filterArg,$padFilter,format=yuv420p" else filterArg
                        head.addAll(listOf("-vf", chain))
                    }
                    head.addAll(listOf("-c:v", encoder))
                    if (encoder == "libx264") {
                        // أسرع بريسيت مع جودة مقبولة: الإظهار على الموبايل
                        // إعادة ترميز كاملة، والوقت هو اللي المستخدم بيشوفه.
                        head.addAll(listOf("-preset", "superfast", "-crf", "24", "-pix_fmt", "yuv420p"))
                    } else {
                        // mediacodec مابيعرفش crf ولا preset: بياخد معدل بت
                        // صريح. الرقم بيتسجل في BURN_ENC عشان يبقى معروف.
                        head.addAll(listOf("-b:v", burnBitrate))
                    }
                    head.addAll(
                        listOf(
                            "-c:a", "copy",
                            "-movflags", "+faststart",
                            outFile.absolutePath,
                        )
                    )
                    return head
                }

                fun runBurn(encoder: String): Triple<Boolean, Int, String> {
                    if (outFile.exists()) outFile.delete()
                    val started = System.currentTimeMillis()
                    val run = startFfmpeg(
                        burnArgs(encoder),
                        logFile,
                        mapOf(
                            "FONTCONFIG_FILE" to fontsConf.absolutePath,
                            "LD_LIBRARY_PATH" to libPath,
                        ),
                    )
                    val process = run.process
                    if (process == null) {
                        return Triple(false, -1, run.error)
                    }
                    val deadline = System.currentTimeMillis() + 300_000L
                    var finished = false
                    while (System.currentTimeMillis() < deadline) {
                        if (hardSubCancelled) break
                        if (process.waitFor(500, java.util.concurrent.TimeUnit.MILLISECONDS)) {
                            finished = true
                            break
                        }
                    }
                    if (!finished) {
                        process.destroyForcibly()
                        val stage = if (hardSubCancelled) "cancelled" else "timeout"
                        return Triple(false, -2, stage)
                    }
                    val code = process.exitValue()
                    val ok = code == 0 && outFile.exists() && outFile.length() >= 1024L
                    val ms = System.currentTimeMillis() - started
                    return Triple(ok, code, "$ms|" + lastMeaningfulLine(readTextOrEmpty(logFile)))
                }

                // ١) المشفّر الصلب بتاع الجهاز: أسرع بكتير في إعادة ترميز كاملة.
                // ٢) لو مش موجود أو فشل: libx264 زي الأول. الفشل هنا مش فشل
                //    للمستخدم، هو مجرد تبديل مسار.
                var usedHw = false
                var fallback = false
                var msUsed = 0L
                var encoderUsed = "h264_mediacodec"
                val hw = runBurn("h264_mediacodec")
                if (hw.first) {
                    usedHw = true
                    msUsed = hw.third.substringBefore('|').toLongOrNull() ?: 0L
                } else {
                    fallback = true
                    // ليه المشفّر الصلب اترفض: كود الخروج وآخر سطر من
                    // ffmpeg. من غير السطر ده، hw=0 في التقرير مش بيقول
                    // إن المشفّر مش موجود في البناء ولا إنه فشل وقت
                    // التشغيل — وده فرق كبير في اللي نعمله.
                    PlayTraceNative.mark(
                        "BURN_HW_PAD",
                        mapOf("pad" to padFilter),
                    )
                    PlayTraceNative.mark(
                        "BURN_HW_FAIL",
                        mapOf(
                            "code" to hw.second.toString(),
                            "err" to hw.third.substringAfter('|').take(300),
                        ),
                    )
                    var sw = runBurn("libx264")
                    if (!sw.first && useOverlay) {
                        // مسار الصور فشل (concat/overlay): منرجّعش فشل
                        // للمستخدم — بنرجع لمسار ass، الترجمة مستطيل أحسن
                        // من إنها ماتظهرش خالص.
                        useOverlay = false
                        PlayTraceNative.mark(
                            "BURN_OVERLAY_FALLBACK",
                            mapOf("err" to sw.third.substringAfter('|').take(300)),
                        )
                        sw = runBurn("libx264")
                    }
                    encoderUsed = "libx264"
                    msUsed = sw.third.substringBefore('|').toLongOrNull() ?: 0L
                    if (!sw.first) {
                        val stage = when (sw.second) {
                            -1 -> "ffmpeg_exec"
                            -2 -> sw.third
                            else -> "ffmpeg_exit_" + sw.second
                        }
                        done(false, stage, sw.third.substringAfter('|'))
                        return@execute
                    }
                }
                // الرقم الحقيقي بيتسجل هنا: مشفّر، مللي ثانية، المدة، الأبعاد.
                PlayTraceNative.mark(
                    "BURN_ENC",
                    mapOf(
                        "caption" to (if (useOverlay) "overlay" else "ass"),
                        "enc" to encoderUsed,
                        "hw" to (if (usedHw) "1" else "0"),
                        "fallback" to (if (fallback) "1" else "0"),
                        "ms" to msUsed.toString(),
                        "bitrate" to (if (usedHw) burnBitrate else "crf24"),
                        "res" to (Regex("(\\d{2,4})x(\\d{2,4})").find(
                            readTextOrEmpty(logFile),
                        )?.value ?: "-"),
                        "out_bytes" to outFile.length().toString(),
                    ),
                )
                val out = outFile
                // نشر الصف الجديد والتأكد منه قبل مسح القديم.
                val published = try {
                    MediaStoreSaver.publish(context, out, false)
                } catch (t: Throwable) {
                    ""
                }
                if (published.isNullOrEmpty()) {
                    done(false, "publish_failed", lastProbeReport.takeLast(80))
                    return@execute
                }
                val newFile = File(published)
                if (!newFile.exists() || newFile.length() < 1024L) {
                    try {
                        MediaDeleter.delete(context, published)
                    } catch (_: Throwable) {
                    }
                    done(false, "verify_failed", newFile.length().toString())
                    return@execute
                }
                try {
                    MediaDeleter.delete(context, videoPath)
                } catch (_: Throwable) {
                }
                var finalVideo = newFile
                val newUri = mediaUriFor(newFile)
                if (newUri != null) {
                    val renamed = renameRow(newUri, File(videoPath).name)
                    if (!renamed.isNullOrEmpty()) finalVideo = File(renamed)
                }
                // المدد الفعلية بتتبعت في TRIM_RESULT: من غيرها التقرير
                // بيقول dur_in=- dur_out=- ومستحيل نتأكد إن النسخ أو
                // الترميز طلع بالطول المطلوب.
                // done هنا هو بتاع burnSubtitles: (ok, stage, detail, path).
                // mode/durIn/durOut بتاعة trimVideo، ومكانها هناك مش هنا.
                done(
                    ok = true,
                    stage = "-",
                    detail = finalVideo.name,
                    path = finalVideo.absolutePath,
                )
            } catch (t: Throwable) {
                done(false, "exception", describeThrowable(t))
            } finally {
                ItemOps.end(videoPath, "burn")
                try {
                    work.deleteRecursively()
                } catch (_: Throwable) {
                }
            }
        }
    }

    private fun readTextOrEmpty(file: File): String = try {
        if (file.exists()) file.readText() else ""
    } catch (_: Throwable) {
        ""
    }

    /// نشر ملف نزّلناه بمسار سريع (فيسبوك/تيك توك) في MediaStore.
    private fun publishFile(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path") ?: ""
        val isAudio = call.argument<Boolean>("isAudio") ?: false
        if (path.isEmpty()) {
            result.success(null)
            return
        }
        Thread {
            try {
                val file = File(path)
                if (!file.exists() || file.length() < 1024L) {
                    result.success(null)
                    return@Thread
                }
                // نفس فحص المسار المدموج: مسار التنزيل المباشر (فيسبوك/تيك
                // توك) كان بينشر الملف زي ما هو، فلو الملف طلع فيديو من غير
                // صوت كان بيتحفظ صامت والمستخدم يكتشف ده بعدين.
                if (!isAudio && !hasAudioTrack(file)) {
                    PlayTraceNative.mark(
                        "PUBLISH_FILE",
                        mapOf("ok" to "0", "err" to "NO_AUDIO_STREAM", "name" to file.name.take(60)),
                    )
                    result.success(null)
                    return@Thread
                }
                result.success(MediaStoreSaver.publish(context, file, isAudio))
            } catch (t: Throwable) {
                lastProbeReport += "\npublish file failed: " + (t.message ?: "")
                result.success(null)
            }
        }.start()
    }

    /// دمج ملف ترجمة جوّه فيديو منزّل خلاص. الأصل مابيتلمسش غير لما الملف
    /// الجديد يبقى كامل، وفيه نسخة احتياطية بترجع لو أي خطوة فشلت.
    private fun embedSidecar(call: MethodCall, result: MethodChannel.Result) {
        val videoPath = call.argument<String>("videoPath") ?: ""
        val subtitlePath = call.argument<String>("subtitlePath") ?: ""
        val language = call.argument<String>("language") ?: "und"

        fun fail(stage: String, detail: String) {
            PlayTraceNative.mark(
                "SUBTITLE_EMBED",
                mapOf("ok" to "0", "lang" to language, "err" to stage, "detail" to detail.take(900)),
            )
            result.success(
                mapOf(
                    "ok" to "0",
                    "err" to stage,
                    "detail" to detail.take(1500),
                    "linkLib" to (Regex("library \"([^\"]+)\"").find(detail)?.groupValues?.get(1) ?: "-"),
                    "videoPath" to "",
                    "videoStem" to "",
                    "subtitlePath" to "",
                ),
            )
        }

        if (videoPath.isEmpty() || subtitlePath.isEmpty()) {
            fail("missing_path", videoPath + "|" + subtitlePath)
            return
        }
        Thread {
            var videoCopy: File? = null
            var subCopy: File? = null
            try {
                // ١) الوصول: مسار مباشر لو الملف مقروء، وإلا من MediaStore.
                // ملفات منشورة في مجموعة بتبقى مش مقروءة بالمسار على أندرويد
                // ١٠+، وكانت دي اللي بتخلّي الدمج يفشل في ٤٦ ملّي.
                val videoStage = stageFile(videoPath, "video")
                if (videoStage == null) {
                    fail("video_missing", videoPath.takeLast(80))
                    return@Thread
                }
                videoCopy = videoStage.copy
                val videoFile = videoStage.file
                if (videoFile.length() < 1024L) {
                    fail("video_too_small", videoFile.length().toString())
                    return@Thread
                }
                val subStage = stageFile(subtitlePath, "sub")
                if (subStage == null) {
                    fail("subtitle_missing", subtitlePath.takeLast(80))
                    return@Thread
                }
                subCopy = subStage.copy
                val subFile = subStage.file

                // ٢) الدمج في ملف مؤقت جوه مساحة التطبيق.
                val temp = File(
                    context.cacheDir,
                    "embed-" + System.currentTimeMillis() + "." + videoFile.extension.ifEmpty { "mp4" },
                )
                if (!embedSubtitleRaw(videoFile, subFile, temp, language)) {
                    val stage = lastEmbedStage.ifEmpty { "ffmpeg_failed" }
                    temp.delete()
                    fail(stage, lastEmbedDetail)
                    return@Thread
                }
                if (!temp.exists() || temp.length() < 1024L) {
                    temp.delete()
                    fail("temp_missing", "-")
                    return@Thread
                }

                // ٣) نشر الصف الجديد، والتأكد منه قبل أي مسح.
                val published = try {
                    MediaStoreSaver.publish(context, temp, false)
                } catch (t: Throwable) {
                    ""
                }
                if (published.isNullOrEmpty()) {
                    temp.delete()
                    fail("publish_failed", lastProbeReport.takeLast(80))
                    return@Thread
                }
                val newFile = File(published)
                if (!newFile.exists() || newFile.length() < 1024L) {
                    try {
                        MediaDeleter.delete(context, published)
                    } catch (_: Throwable) {
                    }
                    fail("verify_failed", newFile.length().toString())
                    return@Thread
                }
                temp.delete()
                // ٤) مسح القديم بعد تأكيد الجديد.
                try {
                    MediaDeleter.delete(context, videoPath)
                } catch (_: Throwable) {
                }
                // ٥) الاسم النظيف: الصف القديم اتمسح، فمفيش «(1)».
                var finalVideo = newFile
                val newUri = mediaUriFor(newFile)
                if (newUri != null) {
                    val renamedPath = renameRow(newUri, File(videoPath).name)
                    if (renamedPath.isNullOrEmpty()) {
                        lastProbeReport += "\nrename row failed"
                    } else {
                        finalVideo = File(renamedPath)
                    }
                }
                val finalStem = finalVideo.nameWithoutExtension
                var finalSubtitle = File(subtitlePath)
                try {
                    val subUri = mediaUriFor(
                        File(subtitlePath),
                        MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
                    )
                    if (subUri != null) {
                        val ext = File(subtitlePath).extension.ifEmpty { "srt" }
                        val renamedSub = renameRow(subUri, finalStem + "." + ext)
                        if (renamedSub.isNullOrEmpty()) {
                            lastProbeReport += "\nrename subtitle failed"
                        } else {
                            finalSubtitle = File(renamedSub)
                        }
                    }
                } catch (t: Throwable) {
                    lastProbeReport += "\nrename subtitle failed: " + (t.message ?: "")
                }
                PlayTraceNative.mark(
                    "SUBTITLE_EMBED",
                    mapOf("ok" to "1", "lang" to language, "err" to "-", "detail" to finalStem),
                )
                result.success(
                    mapOf(
                        "ok" to "1",
                        "err" to "-",
                        "detail" to "-",
                        "videoPath" to finalVideo.absolutePath,
                        "videoStem" to finalStem,
                        "subtitlePath" to finalSubtitle.absolutePath,
                    ),
                )
            } catch (t: Throwable) {
                fail("exception", describeThrowable(t))
            } finally {
                videoCopy?.delete()
                subCopy?.delete()
            }
        }.start()
    }

    /// ملف قابل للقراءة لـffmpeg: المسار زي ما هو لو مقروء، وإلا نسخة من
    /// صف MediaStore في الكاش (المسار لملف منشور مش مقروء على أندرويد ١٠+).
    private class StagedFile(val file: File, val copy: File?)

    private fun stageFile(path: String, prefix: String): StagedFile? {
        val direct = File(path)
        try {
            if (direct.isFile && direct.canRead() && direct.length() > 0L) {
                markStageRoute(prefix, "direct")
                return StagedFile(direct, null)
            }
        } catch (_: Throwable) {
        }
        // مسار الميديا ستور الأول (نفس المسار الحرفي)، وبعده البحث بالاسم
        // جوّه نفس المجلد: ملف اتعاد إنشاؤه أو اتسمّى من برّه، أو الاسم
        // جاي بـUnicode مختلف (عربي مركّب NFC/NFD)، بيسيب المقارنة الحرفية
        // على DATA من غير نتيجة والملف موجود — وده اللي كان بيطلع
        // "video_missing" على الجهاز.
        val byData = mediaUriFor(direct)
        val uri = byData ?: mediaUriForName(direct)
        if (uri == null) {
            markStageRoute(prefix, "miss")
            return null
        }
        markStageRoute(prefix, if (byData != null) "data" else "name")
        return try {
            val copy = File(context.cacheDir, prefix + "-" + System.currentTimeMillis() + "." + direct.extension.ifEmpty { "bin" })
            context.contentResolver.openInputStream(uri)?.use { input ->
                copy.outputStream().use { output -> input.copyTo(output) }
            } ?: return null
            if (copy.length() <= 0L) {
                copy.delete()
                null
            } else {
                StagedFile(copy, copy)
            }
        } catch (_: Throwable) {
            null
        }
    }

    /// غلاف مسار المحرك: بيسجّل النتيجة ويرجّعها.
    private fun embedSubtitle(
        video: File,
        subtitle: File,
        output: File,
        language: String,
    ): Boolean {
        val ok = try {
            embedSubtitleRaw(video, subtitle, output, language)
        } catch (t: Throwable) {
            lastEmbedStage = "throw"
            lastEmbedDetail = t.message ?: "-"
            false
        }
        val stage = if (ok) "-" else lastEmbedStage.ifEmpty { "failed" }
        lastProbeReport += "\nSAFI_SUBTITLE_EMBED ok=" + (if (ok) "1" else "0") +
            " lang=" + language + " err=" + stage
        PlayTraceNative.mark(
            "SUBTITLE_EMBED",
            mapOf("ok" to (if (ok) "1" else "0"), "lang" to language, "err" to stage),
        )
        return ok
    }

    private fun embedSubtitleRaw(
        video: File,
        subtitle: File,
        output: File,
        language: String,
    ): Boolean {
        lastEmbedStage = ""
        lastEmbedDetail = "-"
        val ffmpeg = ffmpegBinary()
        if (ffmpeg == null) {
            lastEmbedStage = "no_ffmpeg"
            return false
        }
        val ext = video.extension.lowercase()
        if (ext != "mp4" && ext != "mov") {
            lastEmbedStage = "container_" + ext
            return false
        }
        val logFile = File(context.cacheDir, "embed-" + System.currentTimeMillis() + ".log")
        return try {
            val run = startFfmpeg(
                listOf(
                    "-y",
                    "-i", video.absolutePath,
                    // -sub_charenc قبل مدخل الترجمة: هو خيار للمدخل اللي بعده.
                    "-sub_charenc", "UTF-8",
                    "-i", subtitle.absolutePath,
                    "-map", "0:v",
                    "-map", "0:a?",
                    "-map", "1:0",
                    "-c:v", "copy",
                    "-c:a", "copy",
                    "-c:s", "mov_text",
                    "-metadata:s:s:0", "language=" + language,
                    "-disposition:s:0", "default",
                    "-movflags", "+faststart",
                    output.absolutePath,
                ),
                logFile,
                // نفس المسار بالحرف اللي الإظهار والفحص بيستخدموه.
                mapOf("LD_LIBRARY_PATH" to ffmpegLibraryPath()),
            )
            val process = run.process
            if (process == null) {
                lastEmbedStage = "ffmpeg_exec"
                lastEmbedDetail = run.error
                logFile.delete()
                output.delete()
                return false
            }
            val finished = process.waitFor(25, java.util.concurrent.TimeUnit.SECONDS)
            val log = try {
                if (logFile.exists()) logFile.readText() else ""
            } catch (_: Throwable) {
                ""
            }
            logFile.delete()
            if (!finished) {
                process.destroyForcibly()
                lastEmbedStage = "ffmpeg_timeout"
                lastEmbedDetail = log.takeLast(120)
                output.delete()
                return false
            }
            val code = process.exitValue()
            if (code != 0 || !output.exists() || output.length() < 1024L) {
                lastEmbedStage = "ffmpeg_exit_" + code
                lastEmbedDetail = lastMeaningfulLine(log)
                output.delete()
                return false
            }
            true
        } catch (t: Throwable) {
            lastEmbedStage = "ffmpeg_throw"
            lastEmbedDetail = describeThrowable(t)
            output.delete()
            false
        }
    }

    /// آخر سطر مفهوم من مخرجات ffmpeg (بيتخطى سطور الإصدار والتهيئة).
    /// آخر عشرة سطور مفيدة من لوج ffmpeg، وكمان أي سطر فيه سبب واضح.
    ///
    /// سطر واحد (lastMeaningfulLine) بيقول "Conversion failed!" وبس، والسبب
    /// الحقيقي قبله بسطرين: اسم الكوديك، أو إعداد مش مدعوم، أو نفاد ذاكرة.
    /// من غير السطور دي أي تشخيص بره الجهاز بيبقى تخمين.
    private fun ffmpegFailureTail(log: String): String {
        val lines = log.split('\n')
            .map { it.trim() }
            .filter { it.isNotEmpty() && !it.startsWith("frame=") && !it.startsWith("size=") }
        val causes = lines.filter { line ->
            val lower = line.lowercase()
            FFMPEG_REASONS.any { lower.contains(it) }
        }
        val merged = LinkedHashSet<String>()
        merged.addAll(causes.takeLast(6))
        merged.addAll(lines.takeLast(10))
        return merged.joinToString(" ; ").take(1200)
    }

    private val FFMPEG_REASONS = listOf(
        "error",
        "invalid",
        "not supported",
        "could not",
        "cannot",
        "unable",
        "no such",
        "out of memory",
        "killed",
        "conversion failed",
    )

    /// اسم المستخرج اللي المحرك هيمشي عليه، من الرابط.
    ///
    /// المحرك بيختار المستخرج من دومين الرابط؛ السطر ده بيكتب نفس التقسيم
    /// اللي إحنا بنعتمد عليه، عشان التقرير يقول «يوتيوب» ولا «عام» بدل ما
    /// يفضل ساكت.
    private fun engineExtractorFor(url: String): String {
        val lower = url.lowercase()
        return when {
            lower.isEmpty() -> "none"
            lower.contains("youtube.com") || lower.contains("youtu.be") ->
                "youtube"
            lower.contains("facebook.com") || lower.contains("fb.watch") ->
                "facebook"
            lower.contains("tiktok.com") -> "tiktok"
            lower.contains("instagram.com") -> "instagram"
            else -> "generic"
        }
    }

    private fun lastMeaningfulLine(log: String): String {
        val lines = log.split('\n').map { it.trim() }.filter { it.isNotEmpty() }
        val interesting = lines.lastOrNull { line ->
            line.contains("rror", true) || line.contains("nvalid", true) ||
                line.contains("ailed", true) || line.contains("ot found", true) ||
                line.contains("ncoding", true)
        }
        return (interesting ?: lines.lastOrNull() ?: "-").take(140)
    }

    /// صف MediaStore اللي بيخص الملف ده، لو الملف منشور.
    private fun mediaUriFor(
        file: File,
        collection: Uri = MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
    ): Uri? {
        return try {
            context.contentResolver.query(
                collection,
                arrayOf(MediaStore.MediaColumns._ID),
                MediaStore.MediaColumns.DATA + "=?",
                arrayOf(file.absolutePath),
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val id = cursor.getLong(0)
                    ContentUris.withAppendedId(collection, id)
                } else {
                    null
                }
            }
        } catch (t: Throwable) {
            null
        }
    }

    /// سطر واحد في التقرير يقول أي طريق لقى الملف: direct / data / name / miss.
    private fun markStageRoute(prefix: String, route: String) {
        PlayTraceNative.mark(
            "STAGE_ROUTE",
            mapOf("prefix" to prefix, "route" to route),
        )
    }

    /// مسار تالت: البحث بالاسم داخل نفس المجلد، بمقارنة NFC.
    ///
    /// RELATIVE_PATH + DISPLAY_NAME بتشتغل من غير صلاحية تخزين كاملة على
    /// أندرويد ١٠+، وبتلاقي الملف حتى لو صفّه اتغيّر أو اسمه اتطبّع بشكل
    /// Unicode تاني.
    private fun mediaUriForName(file: File): Uri? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return null
        val parent = file.parentFile ?: return null
        val wanted = Normalizer.normalize(file.name, Normalizer.Form.NFC)
        val relative = relativePathFor(parent)
        val collections = listOf(
            MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
            MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
        )
        for (collection in collections) {
            try {
                context.contentResolver.query(
                    collection,
                    arrayOf(MediaStore.MediaColumns._ID, MediaStore.MediaColumns.DISPLAY_NAME),
                    MediaStore.MediaColumns.RELATIVE_PATH + "=?",
                    arrayOf(relative),
                    null,
                )?.use { cursor ->
                    while (cursor.moveToNext()) {
                        val name = cursor.getString(1) ?: continue
                        val normal = Normalizer.normalize(name, Normalizer.Form.NFC)
                        if (normal == wanted) {
                            return ContentUris.withAppendedId(collection, cursor.getLong(0))
                        }
                    }
                }
            } catch (_: Throwable) {
                // مجموعة مش متاحة على النسخة دي: بنجرّب اللي بعدها.
            }
        }
        return null
    }

    /// "Movies/Safi/" من مجلد مطلق تحت التخزين المشترك.
    private fun relativePathFor(dir: File): String {
        val absolute = dir.absolutePath
        val marker = "/storage/emulated/0/"
        val rest = if (absolute.startsWith(marker)) {
            absolute.substring(marker.length)
        } else {
            absolute.trimStart('/')
        }
        return if (rest.endsWith("/")) rest else rest + "/"
    }

    /// مسار الملف الفعلي بعد أي إعادة تسمية عملها MediaStore.
    private fun dataForUri(uri: Uri): String? {
        return try {
            context.contentResolver.query(
                uri,
                arrayOf(MediaStore.MediaColumns.DATA),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) else null
            }
        } catch (_: Throwable) {
            null
        }
    }

    /// بيرجّع الصف لاسمه الأصلي بعد ما الصف القديم اتمسح، فمافيش «(1)».
    /// فشل التسمية مش فشل دمج: الاسم بيتبلّغ في السطر والسطر بس.
    private fun renameRow(uri: Uri, displayName: String): String? {
        return try {
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, displayName)
            }
            context.contentResolver.update(uri, values, null, null)
            dataForUri(uri)
        } catch (t: Throwable) {
            lastProbeReport += "\nrename row failed: " + (t.message ?: "")
            null
        }
    }

    /// مرحلة الفشل وسطر ffmpeg اللي بيشرحها.
    private var lastEmbedStage: String = ""
    private var lastEmbedDetail: String = "-"
    /// ملف الترجمة اللي المحرك كتبه جنب الفيديو، لو موجود.
    private fun subtitleBeside(dir: File): File? =
        dir.listFiles()?.firstOrNull {
            it.isFile && it.extension.lowercase() in setOf("srt", "vtt", "ass")
        }

    /// الجزء الأساسي من وسم BCP-47: `ar_AR` و`ar-en-GB` و`ar` كلهم `ar`.
    ///
    /// قبل كده `take(2)` كان بيشتغل بالصدفة على `ar_AR`، وأي شكل تاني
    /// (شرطة سفلية في مكان غلط، مسافة، وسم من ٣ حروف) كان بيطلع `und`.
    private fun primarySubtag(code: String): String {
        val cleaned = code.trim().lowercase().replace('_', '-')
        if (cleaned.isEmpty()) return ""
        val first = cleaned.split('-').firstOrNull { it.isNotEmpty() } ?: ""
        return first
    }

    /// كود اللغة بصيغة ISO 639-2 اللي ffmpeg بيتوقعها في الميتاداتا.
    private fun iso6392(code: String): String {
        val primary = primarySubtag(code)
        return when (primary) {
            "ar", "ara", "arb" -> "ara"
            "en", "eng" -> "eng"
            "fr", "fre", "fra" -> "fre"
            "de", "ger", "deu" -> "ger"
            "es", "spa" -> "spa"
            "tr", "tur" -> "tur"
            "ru", "rus" -> "rus"
            "hi", "hin" -> "hin"
            "ur", "urd" -> "urd"
            "id", "ind" -> "ind"
            else -> "und"
        }
    }

    private fun mergeWithFfmpeg(video: File, audio: File, output: File) {
        if (ffmpegExecutable() == null) throw MergeFailedException("ffmpeg مش جاهز")
        val mergeLog = File(context.cacheDir, "merge-" + System.currentTimeMillis() + ".log")
        val started = startFfmpeg(
            listOf(
                "-y",
                "-i", video.absolutePath,
                "-i", audio.absolutePath,
                "-map", "0:v:0",
                "-map", "1:a:0",
                "-c", "copy",
                "-movflags", "+faststart",
                output.absolutePath,
            ),
            mergeLog,
        )
        val process = started.process
            ?: throw MergeFailedException("ffmpeg exec: " + started.error)
        val log = try {
            process.inputStream.bufferedReader().use { it.readText() }
        } catch (_: Throwable) {
            ""
        }
        mergeLog.delete()
        val code = process.waitFor()
        if (code != 0 || !output.exists() || output.length() < 1024L) {
            throw MergeFailedException("ffmpeg exit=$code " + Redact.text(log).take(160))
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
    private fun openFolder(isAudio: Boolean, target: String, result: MethodChannel.Result) {
        // المجلد المطلوب: مجلد الترجمات، أو مجلد الملف حسب نوعه.
        val wanted = when (target) {
            // «مجلد صافي»: مجلد الفيديو اللي فيه ملفات التطبيق. أندرويد
            // بيرفض مجلد واحد في أول التخزين للفيديو والصوت مع بعض (كل
            // مجموعة ليها مجلدات مسموحة)، فالباب بيفتح المكان اللي فيه
            // الأغلبية: Movies/Safi.
            "safi" -> "Movies/Safi"
            "transcripts" -> TRANSCRIPTS_DIR
            "documents" -> "Documents/Safi"
            else -> if (isAudio) "Music/Safi" else "Movies/Safi"
        }
        // السلسلة: المطلوب → Documents/Safi → Documents → false بسبب واضح.
        val chain = LinkedHashSet<String>()
        chain.add(wanted)
        // المجلد القديم: الملفات اللي اتحفظت قبل تغيير الاسم لسه هناك،
        // والزرار لازم يوصلها بدل ما يفتح مجلد جديد فاضي.
        if (wanted == TRANSCRIPTS_DIR) chain.add("Download/صافي بي دي اف")
        // الأصل المباشر للمجلد قبل أي مجلد تاني: مجلد الفيديو اللي المستخدم
        // بيدوّر عليه هو Movies، والملفات اللي في Movies/Safi جوّاه.
        val parent = when {
            wanted.startsWith("Movies") -> "Movies"
            wanted.startsWith("Movies") -> "Movies"
            wanted.startsWith("Music") -> "Music"
            wanted.startsWith("Download") -> "Download"
            else -> ""
        }
        if (parent.isNotEmpty()) chain.add(parent)
        chain.add("Documents/Safi")
        chain.add("Documents")
        val tried = StringBuilder()
        for (folder in chain) {
            if (folder.isBlank()) continue
            val attempts = listOf<Pair<String, () -> Unit>>(
                "document" to {
                    val uri = DocumentsContract.buildDocumentUri(
                        EXTERNAL_STORAGE_AUTHORITY,
                        "primary:$folder",
                    )
                    context.startActivity(
                        Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, DocumentsContract.Document.MIME_TYPE_DIR)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                    )
                },
                "tree" to {
                    val uri = DocumentsContract.buildTreeDocumentUri(
                        EXTERNAL_STORAGE_AUTHORITY,
                        "primary:$folder",
                    )
                    context.startActivity(
                        Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, DocumentsContract.Document.MIME_TYPE_DIR)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                    )
                },
            )
            for ((name, attempt) in attempts) {
                try {
                    attempt()
                    // السجل بيقول إيه اللي نجح فعلًا: أندرويد ١٠–١٥ فيهم
                    // أجهزة ملفات كتير، والنتيجة مختلفة من جهاز لجهاز.
                    PlayTraceNative.mark(
                        "OPEN_FOLDER",
                        mapOf("ok" to "1", "where" to folder, "via" to name),
                    )
                    result.success(
                        mapOf(
                            "ok" to true,
                            "err" to "",
                            "where" to folder,
                            "via" to name,
                            "detail" to tried.toString(),
                        )
                    )
                    return
                } catch (t: Throwable) {
                    tried.append(folder).append('/').append(name).append(':')
                        .append(t.javaClass.simpleName).append(' ')
                }
            }
        }
        // قبل الفشل: منتقي المجلدات بتاع النظام (SAF). موجود على أندرويد
        // ٥ وطالع ومابيعتمدش على أي تطبيق ملفات مثبّت، فبيشتغل على ١٠–١٥
        // حتى لو مفيش مدير ملفات. المستخدم بيتنقّل بنفسه للمجلد.
        try {
            context.startActivity(
                Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
            )
            PlayTraceNative.mark(
                "OPEN_FOLDER",
                mapOf("ok" to "1", "where" to wanted, "via" to "saf_tree"),
            )
            result.success(
                mapOf(
                    "ok" to true,
                    "err" to "",
                    "where" to wanted,
                    "via" to "saf_tree",
                    "detail" to tried.toString(),
                )
            )
            return
        } catch (t: Throwable) {
            tried.append("saf_tree:").append(t.javaClass.simpleName)
        }
        // آخر محاولة: مجموعة الفيديو/الصوت في المعرض أو تطبيق الموسيقى.
        try {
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
            PlayTraceNative.mark(
                "OPEN_FOLDER",
                mapOf("ok" to "1", "where" to "media_collection", "via" to "mediastore"),
            )
            result.success(
                mapOf(
                    "ok" to true,
                    "err" to "",
                    "where" to "media_collection",
                    "via" to "mediastore",
                    "detail" to tried.toString(),
                )
            )
            return
        } catch (t: Throwable) {
            tried.append("media:").append(t.javaClass.simpleName)
        }
        result.success(
            mapOf(
                "ok" to false,
                "err" to "no_folder_app",
                "where" to wanted,
                "via" to "",
                "detail" to tried.toString().take(400),
            )
        )
    }

    /// تنضيف بقايا الشغل المؤقت: ملفات المانيفست (.mpd) ومجلدات الإظهار
    /// والتنزيل السريع اللي فضلت من تشغيلات سابقة. مجلدات staging ليها
    /// منظّفها (cleanupStaleStaging) بنافذة ٢٤ ساعة، فمش بنلمسها هنا.
    private fun cleanupTemp(result: MethodChannel.Result) {
        worker.execute {
            var removed = 0
            var bytes = 0L
            val cutoff = System.currentTimeMillis() - 12L * 60L * 60L * 1000L
            // مجلد المحاولة (cacheDir/merged/<jobId>) بيفضل عشان الاستكمال،
            // فلو المستخدم ساب التنزيل خالص من غير ما يمسح الصف، البقايا
            // بتقعد للأبد. السقف هنا سبعة أيام من آخر تعديل.
            val staleJobCutoff = System.currentTimeMillis() - 7L * 24L * 60L * 60L * 1000L
            try {
                File(context.cacheDir, "merged").listFiles()?.forEach { folder ->
                    if (folder.isDirectory && folder.lastModified() < staleJobCutoff) {
                        var size = 0L
                        folder.walkTopDown().forEach { if (it.isFile) size += it.length() }
                        if (folder.deleteRecursively()) {
                            removed++
                            bytes += size
                        }
                    }
                }
            } catch (_: Throwable) {
            }
            try {
                context.cacheDir.listFiles()?.forEach { file ->
                    try {
                        val looksTemp = file.name.endsWith(".mpd") ||
                            file.name.startsWith("burn-") ||
                            file.name.startsWith("fast-") ||
                            file.name.startsWith("ffmpeg-check-")
                        if (looksTemp && file.lastModified() < cutoff) {
                            val size = if (file.isDirectory) dirSize(file) else file.length()
                            if (file.deleteRecursively()) {
                                removed++
                                bytes += size
                            }
                        }
                    } catch (_: Throwable) {
                    }
                }
            } catch (_: Throwable) {
            }
            if (removed > 0) {
                PlayTraceNative.mark(
                    "TEMP_CLEANUP",
                    mapOf("removed" to removed.toString(), "bytes" to bytes.toString()),
                )
            }
            mainHandler.post { result.success(removed) }
        }
    }

    private fun dirSize(dir: File): Long {
        var total = 0L
        try {
            dir.walkTopDown().forEach { if (it.isFile) total += it.length() }
        } catch (_: Throwable) {
        }
        return total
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
    /// نشر ملف ترجمة اتكتب في مساحة التطبيق جنب الفيديو.
    ///
    /// بياخد مسار الملف المؤقت وبيرجّع المسار النسبي اللي اتحفظ بيه، أو null
    /// لو الملف مش موجود.
    /// وسم اللغة من اسم ملف الترجمة اللي المحرك كتبه: `<العنوان>.<اللغة>.<الامتداد>`.
    /// بترجّع null لو الاسم مفيهوش وسم مفهوم.
    private fun subtitleTag(file: File): String? {
        val parts = file.nameWithoutExtension.split('.')
        if (parts.size < 2) return null
        val tag = parts.last().trim().lowercase()
        if (tag.length < 2 || tag.length > 12) return null
        if (!tag.all { it.isLetterOrDigit() || it == '-' || it == '_' }) return null
        return tag
    }

    /// عدد سطور الترجمة في الملف: أي سطر فيه `-->` هو سطر توقيت.
    /// صفر معناه إن الملف مش ترجمة حقيقية حتى لو حجمه مش صفر.
    private fun subtitleCueCount(file: File): Int {
        return try {
            file.useLines { lines -> lines.count { it.contains(" --> ") } }
        } catch (t: Throwable) {
            0
        }
    }

    private fun publishSubtitle(call: MethodCall, result: MethodChannel.Result) {
        val rawPath = call.argument<String>("path")
        val mime = call.argument<String>("mime") ?: "application/x-subrip"
        // اسم ملف الفيديو المحفوظ فعلًا: الترجمة بتاخد نفس الاسم عشان أي
        // مشغّل يلاقيها، حتى لو MediaStore غيّر اسم الفيديو (« (1)» مثلًا).
        val videoName = call.argument<String>("videoName")
        if (rawPath.isNullOrBlank()) {
            result.success(null)
            return
        }
        val source = File(rawPath)
        if (!source.exists() || source.length() == 0L) {
            result.success(null)
            return
        }
        try {
            result.success(MediaStoreSaver.publishText(context, source, mime, videoName))
        } catch (t: Throwable) {
            result.success(null)
        }
    }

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

    /**
     * نفس الطلب اللي مسار التنزيل بيستخدمه: نفس الرابط، ونفس الخيارات
     * الأساسية. الفحص والترجمة لازم يشوفوا نفس اللي التنزيل بيشوفه، وإلا
     * الفحص بيرجع ناقص والتنزيل بيشتغل على نفس الفيديو.
     */
    private fun baseRequest(target: String): YoutubeDLRequest {
        val request = YoutubeDLRequest(target)
        request.addOption("--no-playlist")
        // IPv4 بس: شبكات الموبايل بترجع IPv6 بيرد ببطء أو بيفشل.
        request.addOption("--force-ipv4")
        return request
    }

    /**
     * بيانات الفيديو من المحرك نفسه (JSON). المحاولة التانية جوّه الفحص،
     * عشان أول فشل شبكة عابر مايوصلش للمستخدم.
     */
    /// معرّفات الفحص الحالية: `probe_<uuid>`. التنزيلات `dl_<uuid>`، فإلغاء
    /// فحص قديم مستحيل يلمس تنزيل شغّال.
    private var activeProbeId: String? = null

    /// كل الفحوص الشغالة دلوقتي بمعرّفاتها. قبل كده كان فيه معرّف واحد مشترك،
    /// ففحصين في نفس الوقت كانوا بياخدوا نفس المعرّف: الإلغاء بيروح للغلط،
    /// وقتل واحد بيقتل التاني، والتقرير بيخلط الاتنين.
    private val activeProbeIds: MutableSet<String> =
        java.util.concurrent.ConcurrentHashMap.newKeySet()

    /// بيبدأ جلسة فحص جديدة بمعرّفها. مابنلغيش الفحص اللي قبله: كل جلسة
    /// مستقلة، وسقف وقتها بيقفلها لوحدها. القتل المتبادل كان بيخلّي دوسة على
    /// فيديو تاني تلغي طلب المستخدم الأول من غير ما يعرف.
    private fun startProbe(): String {
        val id = "probe_" + UUID.randomUUID().toString()
        activeProbeIds.add(id)
        activeProbeId = id
        return id
    }

    private fun finishProbe(id: String) {
        activeProbeIds.remove(id)
    }

    private fun currentProbeId(): String =
        activeProbeId ?: ("probe_" + UUID.randomUUID().toString()).also { activeProbeId = it }

    /// استدعاء المكتبة القديم بمهلة: نفس أسلوب attemptWithDeadline، لكن من
    /// غير معرّف عملية (المكتبة مش بتقبل واحد هنا)، فبنوقف الاستنى بس.
    private fun libraryInfoWithDeadline(
        target: String,
        budgetMs: Long = 12_000,
    ): com.yausername.youtubedl_android.mapper.VideoInfo? {
        // محاولة واحدة بس على المسار ده. لو اللي قبلها لسه عالق، بنرجّع
        // «مفيش» فورًا بدل ما نصطف عليه: المستخدم بياخد رسالة، والفحص
        // العادي بيفضل شغّال.
        if (!libraryBusy.compareAndSet(false, true)) {
            lastProbeReport += "\ngetInfo skipped: the previous library call is still running"
            return null
        }
        try {
            val future = libraryPool.submit(
                java.util.concurrent.Callable {
                    @Suppress("DEPRECATION")
                    YoutubeDL.getInstance().getInfo(target)
                }
            )
            return try {
                future.get(budgetMs, java.util.concurrent.TimeUnit.MILLISECONDS)
            } catch (timeout: java.util.concurrent.TimeoutException) {
                // cancel(true) بيوقف الاستنى بس: المكتبة مابتقبلش معرّف
                // عملية، فبايثون بيكمّل لحد ما يخلص لوحده. الثريد بتاعه هنا
                // لوحده، فمابيأثرش على باقي الفحص.
                future.cancel(true)
                lastProbeReport += "\ngetInfo timeout after " + budgetMs + "ms"
                null
            } catch (error: java.util.concurrent.ExecutionException) {
                lastProbeReport += "\ngetInfo failed: " + (error.cause?.message ?: "").take(400)
                null
            } catch (interrupted: InterruptedException) {
                Thread.currentThread().interrupt()
                null
            }
        } finally {
            libraryBusy.set(false)
        }
    }

    private fun dumpJson(
        target: String,
        client: String = "",
        attempts: Int = 2,
        id: String = "",
        verbose: Boolean = true,
    ): JSONObject {
        var lastError: Throwable? = null
        for (attempt in 0 until attempts) {
            try {
                val request = baseRequest(target)
                request.addOption("--skip-download")
                request.addOption("--dump-json")
                // عميل بطيء مايعلّقش الشيت: بنقطع الاتصال بعد ١٠ ثواني بدل
                // ٢٠. الاتصال اللي ساكت ٢٠ ثانية ميت أصلًا، وكل ثانية منه
                // بتاكل من ميزانية العميل اللي بعده في نفس العملية.
                // فحص: مهل قصيرة ومحاولة واحدة. الفحص مش وعد.
                request.addOption("--socket-timeout", "8")
                request.addOption("--retries", "1")
                request.addOption("--extractor-retries", "1")
                // --verbose بيضيف سطور تشخيص على كل خطوة: مفيد جدًا ليوتيوب
                // (بنقرا منه آخر سطر لما يفشل)، ومكلف على مسار مش يوتيوب
                // اللي مابيحتاجش السطور دي أصلًا.
                if (verbose) request.addOption("--verbose")
                // عميل محدّد: نفس الفيديو من عميل تاني، عشان لو واحد رجّع
                // قايمة جودات ناقصة نجرب اللي بعده.
                if (client.isNotEmpty()) {
                    request.addOption("--extractor-args", "youtube:player_client=$client")
                }
                lastEngineLine = ""
                synchronized(engineTail) { engineTail.clear() }
                val run = YoutubeDL.getInstance().execute(
                    request,
                    id.ifEmpty { currentProbeId() },
                ) { _, _, line ->
                    if (line.isNotBlank()) {
                        val text = line.trim().take(300)
                        lastEngineLine = text
                        synchronized(engineTail) {
                            engineTail.addLast(text)
                            while (engineTail.size > 5) engineTail.removeFirst()
                        }
                    }
                }
                lastEngineExit = run.exitCode
                val text = run.out.trim()
                if (text.isEmpty()) {
                    throw IllegalStateException("مفيش رد من المحرك.")
                }
                return JSONObject(text)
            } catch (error: Throwable) {
                lastError = error
                lastProbeReport += "\n" + (client.ifEmpty { "default" }) + " attempt " + (attempt + 1) +
                    " failed: " + error.javaClass.simpleName + ": " + (error.message ?: "").take(1200)
                if (attempt == 0 && attempts > 1) {
                    try {
                        Thread.sleep(1200)
                    } catch (t: InterruptedException) {
                        // بنكمل على طول.
                    }
                }
            }
        }
        throw lastError ?: IllegalStateException("مفيش رد من المحرك.")
    }

    /**
     * الاستخراج رجّع صورة كاملة للفيديو؟ قايمة قصيرة أو أحجام مجهولة كلها
     * معناها إن العميل ده شايف الفيديو ناقص، فبنجرب العميل اللي بعده.
     */
    private fun richEnough(root: JSONObject): Boolean {
        val formats = root.optJSONArray("formats") ?: return false
        var heights = 0
        var sized = 0
        for (index in 0 until formats.length()) {
            val format = formats.optJSONObject(index) ?: continue
            if (format.optInt("height", 0) > 0) heights++
            val size = maxOf(format.optLong("filesize", -1L), format.optLong("filesize_approx", -1L))
            if (size > 0) sized++
        }
        return heights >= 4 || sized >= 2
    }

    /**
     * استخراج واحد في المرة، بالترتيب، وبمهلة صارمة لكل عملية.
     *
     * ليه؟ كل عميل = عملية محرك كاملة (بايثون + yt-dlp) بتاكل معالج ورام
     * وشبكة. تشغيل أربعة مع بعض على الموبايل بيخليهم يتخانقوا، واللي
     * المستخدم بيشوفه إن الشيت قعد دقايق بدل ثواني. فبنجرب العميل الافتراضي
     * لوحده بمهلة قصيرة، ولو رجع صورة ناقصة أو فشل أو عدّى مهلته، بنجرّب
     * اللي بعده، والكل جوه ميزانية واحدة.
     */
    private fun resolveFast(
        target: String,
        sessionId: String = currentProbeId(),
        forcedClients: String = "",
    ): Pair<JSONObject, String> {
        // إعادة استخراج بعميل معيّن لازم تروح للمحرك: الكاش ممكن يكون جاي
        // من العميل التاني، وهو ده اللي بنحاول نهرب منه.
        if (forcedClients.isEmpty()) cached(target)?.let { return it }
        // يوتيوب ليه عملاء وقايمة جودات معروفة، والباقي (فيسبوك، إنستجرام،
        // تيك توك…) بيتحل باستخراج عادي. إحنا كنا بنبعت لفيسبوك نفس ميزانية
        // يوتيوب وأول عملية بايثون باردة (تهيئة المحرك + الاستخراج) بتعدّيها،
        // فكان فيديو ٥٥ ثانية بيرجع «الاستخراج أخد وقت أطول من المسموح».
        if (!isYouTubeHost(target)) return resolveOther(target, sessionId)
        // مجموعة العملاء للمحاولة دي: المفضّلة، أو اللي اتطلب صريح (إعادة
        // استخراج محدودة بعميل تاني بعد 403 وقت التشغيل).
        // المحاولة الأولى بإعداد yt-dlp الافتراضي (قايمة عملاء yt-dlp نفسها).
        // قايمتنا بقت الاحتياطي: الإعداد الافتراضي هو اللي yt-dlp بيصونه.
        val primaryChain = forcedClients.ifEmpty { "" }
        val primaryLabel = primaryChain.ifEmpty { "default" }
        val startedAt = System.currentTimeMillis()
        // محاولة واحدة بس، بقايمة عملاء جوه المحرك نفسه: yt-dlp بيجرّبهم
        // بالترتيب لوحده. قبل كده كنا بنشغّل عملية بايثون جديدة لكل عميل
        // (٤ عمليات)، وكل واحدة بتاكل ١-٣ ثواني في البداية لوحدها — وده كان
        // السبب الحقيقي في إن الرابط بياخد وقت طويل، وبيزوّد طلبات يوتيوب.
        val first = attemptWithDeadline(target, primaryChain, ProbeBudget.firstBudget(), sessionId)
        val elapsed = System.currentTimeMillis() - startedAt
        // نتيجة ناقصة (قايمة جودات قصيرة) مش بتتكاش ومش بتقفل البحث: بنكمل
        // على الافتراضي، وبنسيبها كاحتياطي لو الافتراضي فشل.
        val partial = first?.takeIf { !richEnough(it) }
        if (first != null && partial == null) {
            probeTimings = "chain=" + primaryLabel + " " + elapsed + "ms"
            lastProbeReport = "probe plan: " + probeTimings
            val pair = first to primaryChain
            remember(target, pair)
            return pair
        }
        // فشل بطيء: مفيش فايدة من عملية تانية. بنوقف هنا بتقرير واضح بدل
        // ما ناكل ١٤ ثانية كمان على الفاضي.
        // فشل بطيء (الأولى قعدت للمهلة) = المشكلة في الشبكة/الحجب، مش في
        // العميل → مفيش محاولة تانية. نتيجة ناقصة = العميل شاف الفيديو
        // ناقص، فالتجربة التانية لسه ليها معنى طالما فيه وقت في السقف.
        val firstKind = lastAttemptKind
        // إعادة استخراج محدودة: محاولة واحدة بمجموعة عملاء واحدة، من غير
        // سلسلة بدائل. الطلب جه بسبب 403 وقت التشغيل، مش للاستكشاف.
        if (forcedClients.isNotEmpty()) {
            probeTimings = "chain=" + primaryChain + " " + elapsed + "ms(fail) forced=stop"
            lastProbeReport = "probe plan: " + probeTimings
            throw EngineFailure(
                firstKind.ifEmpty { ProbeFailure.ENGINE },
                "المحرك مش راضي يرجّع بيانات الفيديو. جرّب تاني بعد شوية.",
            )
        }
        val wantRetry = if (first == null) {
            ProbeBudget.shouldRetry(true, elapsed)
        } else {
            ProbeBudget.fallbackBudget(elapsed) > 0L
        }
        if (!wantRetry) {
            probeTimings = "chain=" + primaryLabel + " " + elapsed + "ms(fail) retry=skipped"
            lastProbeReport = "probe plan: " + probeTimings
            throw EngineFailure(
                firstKind.ifEmpty { ProbeFailure.ENGINE },
                "المحرك مش راضي يرجّع بيانات الفيديو. جرّب تاني بعد شوية.",
            )
        }
        // الشبكة اتقطعت والمحاولة الأولى عدّت: محاولة تانية على شبكة ميتة
        // مش هتنجح، وبتضيّع ١٢ ثانية من وقت المستخدم.
        if (!hasValidatedNetwork()) {
            probeTimings = "chain=" + primaryLabel + " " + elapsed + "ms(fail) retry=skipped(no network)"
            lastProbeReport = "probe plan: " + probeTimings
            recordAttempt("retry", 0L, "skipped", "no validated network", ProbeFailure.NO_NETWORK)
            throw EngineFailure(
                ProbeFailure.NO_NETWORK,
                "مفيش نت. اتأكد من الاتصال وجرّب تاني.",
            )
        }
        // محاولة تانية بإعداد مختلف ليها سبب بس لو الفشل ممكن يكون خاص
        // بالعميل. يوتيوب رافض الطلب أو طالب توكن أو بيعمل throttle؟
        // تغيير العميل مش هيصلّح ده، وكل محاولة طلب زيادة على يوتيوب.
        if (!ProbeFailure.retryCanHelp(firstKind)) {
            probeTimings = "chain=" + primaryLabel + " " + elapsed + "ms(fail) retry=skipped(not client-specific)"
            lastProbeReport = "probe plan: " + probeTimings
            recordAttempt("retry", 0L, "skipped", "not client-specific", firstKind)
            throw EngineFailure(
                firstKind,
                "المحرك مش راضي يرجّع بيانات الفيديو. جرّب تاني بعد شوية.",
            )
        }
        // المحرك فشل بالقايمة دي بسرعة: محاولة تانية بقايمة عملاء تانية
        // (ترتيب مختلف، ومن غير web كمان).
        val retryStart = System.currentTimeMillis()
        val retryBudget = ProbeBudget.fallbackBudget(elapsed)
        val second = attemptWithDeadline(target, clientChain, retryBudget, sessionId)
        val retryElapsed = System.currentTimeMillis() - retryStart
        probeTimings = "chain=" + primaryLabel + " " + elapsed + "ms(fail) retry=" +
            clientChain + " " + retryElapsed + "ms"
        lastProbeReport = "probe plan: " + probeTimings
        if (second != null && richEnough(second)) {
            // اسم العميل اللي نجح بيتحفظ مع النتيجة: التنزيل بياخده من هنا
            // عشان مايدفعش تمن سلسلة العملاء الافتراضية من الأول.
            val pair = second to clientChain
            remember(target, pair)
            return pair
        }
        // مفيش نتيجة كاملة: بنستخدم أحسن اللي وصل، بس من غير ما نكاشه
        // كأنه كامل.
        val fallback = when {
            second != null -> second to ""
            partial != null -> partial to primaryChain
            else -> null
        }
        if (fallback != null) return fallback
        throw EngineFailure(
            lastAttemptKind.ifEmpty { ProbeFailure.ENGINE },
            "المحرك مش راضي يرجّع بيانات الفيديو. جرّب تاني بعد شوية.",
        )
    }

    /// يوتيوب بس هو اللي محتاج قايمة العملاء: الباقي استخراج واحد عادي.
    private fun isYouTubeHost(target: String): Boolean {
        val host = try {
            java.net.URI(target).host?.lowercase().orEmpty()
        } catch (t: Throwable) {
            ""
        }
        return host == "youtu.be" || host.endsWith("youtube.com") ||
            host.endsWith("youtube-nocookie.com")
    }

    /// استخراج لغير يوتيوب: محاولة واحدة بالإعداد الافتراضي، بميزانية أطول،
    /// ومحاولة تانية قصيرة بعدها، وأخيرًا مسار المكتبة. الكاش هنا للنتيجة
    /// الكاملة بس.
    private fun resolveOther(target: String, sessionId: String = currentProbeId()): Pair<JSONObject, String> {
        val startedAt = System.currentTimeMillis()
        // محاولة واحدة بس: الرابط اللي مش يوتيوب (فيسبوك مثلًا) استخراجه
        // نفسه هو الوقت، ومحاولة تانية بتضاعف الانتظار بدل ما تحل حاجة.
        // السقف واحد سخي (٢٥ ثانية) عشان الرابط البطيء الشغّال مايفشلش.
        val only = attemptWithDeadline(
            target,
            "",
            otherSourceBudgetMs,
            sessionId,
            verbose = false,
        )
        val elapsed = System.currentTimeMillis() - startedAt
        if (only != null) {
            probeTimings = "other=" + elapsed + "ms"
            lastProbeReport = "probe plan: " + probeTimings
            val pair = only to ""
            remember(target, pair)
            return pair
        }
        probeTimings = "other=" + elapsed + "ms(fail)"
        lastProbeReport = "probe plan: " + probeTimings
        throw IllegalStateException("ماعرفتش أجيب بيانات الفيديو ده. جرّب تاني بعد شوية.")
    }

    /**
     * محاولة استخراج واحدة بمهلة صارمة. المهلة من عندنا مش من المكتبة:
     * بنشغّل العملية في ثريد لوحدها، ولو عدّت الوقت بنسيبها ونرجّع فشل
     * بدل ما نستنى. عشان كده عميل بطيء بيتحسب عليه وقته بس.
     */
    private fun attemptWithDeadline(
        target: String,
        client: String,
        budgetMs: Long,
        id: String = currentProbeId(),
        verbose: Boolean = true,
    ): JSONObject? {
        val name = client.ifEmpty { "default" }
        // نوع فشل آخر محاولة: `resolveFast` بيقراه عشان يقرر هل محاولة تانية
        // ليها سبب. قبل كده النوع كان بيضيع جوه مهلة/استثناء ويترجع يخمّن.
        lastAttemptKind = ""
        // المعرّف بنفسه للنداء وللقتل: Future.cancel بيقطع الثريد بس،
        // والعملية بتفضل شغالة في الخلفية لحد ما تتقتل بالمعرّف ده. المعرّف
        // بييجي من الجلسة صراحةً، مش من حقل مشترك.

        // مجموعة العملاء بتتكتب في التقرير وفي سجل المحاولات: أي تقرير من
        // جهازه لازم يبان فيه إحنا سألنا مين.
        lastProbeReport += "\nclients=" + name
        val future = enginePool.submit(
            java.util.concurrent.Callable {
                dumpJson(target, client, attempts = 1, id = id, verbose = verbose)
            }
        )
        val attemptStarted = System.currentTimeMillis()
        return try {
            val result = future.get(budgetMs, java.util.concurrent.TimeUnit.MILLISECONDS)
            recordAttempt(name, System.currentTimeMillis() - attemptStarted, "ok")
            result
        } catch (timeout: java.util.concurrent.TimeoutException) {
            future.cancel(true)
            // قتل حقيقي للعملية: من غير كده بايثون بيكمّل في الخلفية وياكل
            // من الجهاز والبيانات.
            try {
                YoutubeDL.getInstance().destroyProcessById(id)
            } catch (t: Throwable) {
                lastProbeReport += "\nkill after timeout failed: " + (t.message ?: "")
            }
            lastAttemptKind = ProbeFailure.TIMEOUT
            recordAttempt(
                name,
                System.currentTimeMillis() - attemptStarted,
                "timeout",
                lastEngineLine.ifEmpty { "no engine output" },
                ProbeFailure.TIMEOUT,
            )
            lastProbeReport += "\nclient " + name + " timeout after " + budgetMs + "ms"
            lastProbeReport += attemptReport(
                name,
                System.currentTimeMillis() - attemptStarted,
                "TIMEOUT",
                "timeout after " + budgetMs + "ms",
            )
            // المهلة كانت بتطمس سبب الرفض: بنحط آخر سطر من المحرك في
            // lastError، فالتقرير يقول «Sign in to confirm» أو «Read timed
            // out» بدل ما يقول timeout وبس.
            if (lastEngineLine.isNotEmpty()) {
                lastErrorText = "timeout after " + budgetMs + "ms; last engine line: " +
                    Redact.text(lastEngineLine)
            }
            null
        } catch (error: java.util.concurrent.ExecutionException) {
            val reason = (error.cause?.message ?: error.message ?: "")
            val kind = ProbeFailure.kindOf(reason)
            lastAttemptKind = kind
            recordAttempt(name, System.currentTimeMillis() - attemptStarted, "error", reason, kind)
            lastProbeReport += "\nclient " + name + " failed: " + reason.take(400)
            lastProbeReport += attemptReport(
                name,
                System.currentTimeMillis() - attemptStarted,
                error.cause?.javaClass?.simpleName ?: "ExecutionException",
                reason,
            )
            null
        } catch (interrupted: InterruptedException) {
            Thread.currentThread().interrupt()
            null
        }
    }

    /// سطر مكتمل لكل محاولة فاشلة: المجموعة، الوقت، كود الخروج، نوع الخطأ،
    /// أول سطر خطأ، وآخر ٥ سطور من المحرك — منقّاة من أي سر.
    private fun attemptReport(
        chain: String,
        wallMs: Long,
        errorClass: String,
        firstError: String,
    ): String {
        val tail = synchronized(engineTail) { engineTail.toList() }
        val first = firstError.lineSequence().firstOrNull { it.isNotBlank() } ?: "-"
        return "\n  attempt chain=" + chain +
            " wallMs=" + wallMs +
            " exitCode=" + lastEngineExit +
            " errorClass=" + errorClass +
            "\n  firstError=" + Redact.text(first).take(240) +
            "\n  tail=" + if (tail.isEmpty()) "(none)" else tail.joinToString(" | ") { Redact.text(it) }
    }

    /// المدخل الصالح من الكاش، أو null لو مش موجود أو عدّى نص ساعة.
    private fun cached(target: String): Pair<JSONObject, String>? {
        val entry = infoCache[target] ?: return null
        if (System.currentTimeMillis() - entry.at > infoCacheTtlMs) {
            infoCache.remove(target)
            return null
        }
        return entry.root to entry.client
    }

    private fun remember(target: String, pair: Pair<JSONObject, String>) {
        synchronized(infoCache) {
            if (infoCache.size > 20) infoCache.clear()
            infoCache[target] = ProbeEntry(pair.first, pair.second, System.currentTimeMillis())
        }
    }

    /// قايمة الجودات من JSON المحرك: نفس المنطق القديم بس على البيانات الخام،
    /// والأحجام الحقيقية بتيجي من نفس الاستخراج اللي التنزيل بيستخدمه.
    private fun formatsFromJson(root: JSONObject): List<Map<String, Any?>> {
        val formats = mutableListOf<Map<String, Any?>>()
        val array = root.optJSONArray("formats") ?: JSONArray()
        val all = (0 until array.length()).mapNotNull { array.optJSONObject(it) }
        val duration = root.optDouble("duration", 0.0)

        fun hasAudio(f: JSONObject): Boolean {
            val codec = f.optString("acodec")
            return codec.isNotEmpty() && codec != "none"
        }

        fun sizeOf(f: JSONObject): Long? {
            val exact = f.optLong("filesize", -1L)
            if (exact > 0) return exact
            val approx = f.optLong("filesize_approx", -1L)
            return if (approx > 0) approx else null
        }

        fun videoScore(f: JSONObject): Double =
            f.optDouble("tbr", 0.0) + if (hasAudio(f)) 0.5 else 0.0

        val video = all
            .filter { it.optInt("height", 0) > 0 && it.optString("vcodec").let { v -> v.isNotEmpty() && v != "none" } }
            .groupBy { it.optInt("height") }
            .mapNotNull { (height, list) ->
                val progressive = list.filter { hasAudio(it) }.maxByOrNull { videoScore(it) }
                if (height <= 480 && progressive != null) progressive
                else list.maxByOrNull { videoScore(it) }
            }
            .sortedByDescending { it.optInt("height") }

        for (format in video.take(8)) {
            val height = format.optInt("height")
            // الضلع الأصغر هو اللي بيتقال: فيديو رأسي 1080×1920 اسمه 1080p،
            // مش 1920p. المحرك بيرجّع العرض كمان، فبنستخدمه لما موجود.
            val label = qualityLabel(format.optInt("width", 0), height)
            val size = sizeOf(format)
            val parts = mutableListOf("${label}p")
            if (size != null) parts.add(formatSize(size))
            val fps = format.optInt("fps", 0)
            if (fps > 0) parts.add("$fps إطار/ث")
            val codec = format.optString("vcodec")
            if (codec.isNotEmpty() && codec != "none") parts.add(codec)
            formats.add(
                mapOf(
                    "id" to format.optString("format_id").ifEmpty { height.toString() },
                    "label" to "${label}p",
                    "sub" to parts.joinToString(" · "),
                    "kind" to "video",
                    "height" to height,
                    "formatId" to format.optString("format_id"),
                    "fps" to fps,
                    "vcodec" to codec,
                    "acodec" to format.optString("acodec"),
                    "hasAudio" to hasAudio(format),
                    "sizeBytes" to size,
                    // رابط التشغيل المباشر للستريم اللي جواه صوت: ده اللي
                    // بيسمح بالمشاهدة قبل التنزيل. بينتهي بعد ساعات، فمش
                    // بيتحفظ ولا بيتخزن.
                    "playUrl" to if (hasAudio(format)) format.optString("url") else "",
                )
            )
        }

        val audioOnly = all.filter {
            it.optString("vcodec").let { v -> v.isEmpty() || v == "none" } &&
                it.optString("acodec").let { a -> a.isNotEmpty() && a != "none" }
        }
        // الأصلي الأول: المدبلج بيتشال من الاختيار الافتراضي، وبيرجع بس لو
        // مفيش أصلًا صوت غير مدبلج.
        val originalAudio = audioOnly
            .filter {
                val note = it.optString("format_note").lowercase()
                val id = it.optString("format_id").lowercase()
                !note.contains("dub") && !id.contains("dubbed")
            }
            .ifEmpty { audioOnly }
        val bestAudio = originalAudio
            .maxByOrNull { it.optDouble("abr", it.optDouble("tbr", 0.0)) }
        val realAudioSize = bestAudio?.let { sizeOf(it) }

        formats.add(
            mapOf(
                "id" to "m4a",
                "label" to "M4A",
                "sub" to buildString {
                    append("بدون تحويل")
                    if (realAudioSize != null) {
                        append(" · ")
                        append(formatSize(realAudioSize))
                    }
                },
                "kind" to "audio",
                "sizeBytes" to realAudioSize,
                "audioFormat" to "m4a",
                "audioQuality" to "0",
                // مثبّت على مسار الصوت الأصلي: من غير كده التنزيل بيروح
                // لـbestaudio، وده اللي بيختار المدبلج لو جودته أعلى.
                "formatId" to bestAudio?.optString("format_id"),
            )
        )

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

    /// تحديث قايمة الجودات للواجهة وهي مفتوحة: بيتبعت لما عميل تاني يرجّع
    /// صورة أكمل من اللي اتعرضت أول مرة.
    /**
     * ترجمات الفيديو من نفس استخراج الجودات: مفيش أي نداء تاني للمحرك، فلو
     * الفحص نجح الترجمة جاية معاه، ولو فشل مفيش ترجمة أصلًا.
     * العربي الأول، وبعده الإنجليزي، وبعده الباقي، والتلقائي معلّم.
     */
    /// ترتيب اللغات: عربي، إنجليزي، وبعدهم أي لغة تانية.
    private fun subtitlePriority(code: String): Int = when {
        code.startsWith("ar") -> 0
        code.startsWith("en") -> 1
        else -> 2
    }

    private fun subtitleTracksFrom(root: JSONObject): List<Map<String, Any?>> {
        val tracks = mutableListOf<Map<String, Any?>>()
        val seen = mutableSetOf<String>()
        // اللغة اللي اتعرضت مرفوعة، عشان التلقائي مايعرضهاش تاني.
        val uploadedLangs = mutableSetOf<String>()
        fun baseLang(code: String): String = code.lowercase().split('-', '_').first()
        fun collect(source: JSONObject?, automatic: Boolean) {
            if (source == null) return
            val keys = source.keys()
            while (keys.hasNext()) {
                val code = keys.next()
                // نفس اللغة بأكواد مختلفة (فيسبوك بيرجّع en وen_US مع بعض)
                // بتتحسب تركة واحدة: القايمة للمستخدم، مش للمحرك.
                if (code.isNullOrBlank() || seen.contains(code) || seen.contains(baseLang(code))) continue
                val entry = bestCaptionEntry(source.optJSONArray(code))
                val url = entry?.optString("url").orEmpty()
                // اللغة بتتعرض حتى لو مفيش لينك مباشر: التنزيل بقى المحرك
                // بيعمله بـ--sub-langs، ومش محتاج اللينك بتاعنا. واللينك
                // بيفضل للاحتياطي بس. (قبل كده كنا بنشيلها، وده اللي خلّى
                // القايمة تطلع فاضية على عملاء بيرجّعوا hls_timedtext.)
                // نفس اللغة موجودة مرفوعة ومتلقائية؟ المرفوعة هي اللي تتعرض.
                if (automatic && uploadedLangs.contains(baseLang(code))) continue
                if (!seen.add(code)) continue
                seen.add(baseLang(code))
                if (!automatic) uploadedLangs.add(baseLang(code))
                val name = entry?.optString("name").orEmpty().ifBlank { code }
                tracks.add(
                    mapOf(
                        "code" to code,
                        "name" to name,
                        "auto" to automatic,
                        "url" to url.ifEmpty { null },
                    )
                )
            }
        }
        collect(root.optJSONObject("subtitles"), false)
        collect(root.optJSONObject("automatic_captions"), true)
        return tracks.sortedWith(
            compareBy({ subtitlePriority(it["code"] as String) }, { it["code"] as String })
        )
    }

    /**
     * المحرك بيرجّع لكل لغة كذا صيغة في نفس القايمة، والأول مش دايماً vtt:
     * بيبدأ بـ json3 وبعده srv1/srv2/srv3 وttml، والـvtt بييجي في الآخر.
     * وأحيانًا الـvtt نفسه بيكون قايمة تشغيل HLS (`hls_timedtext`) مش ملف
     * ترجمة، فتحميلها بيرجّع `#EXTM3U` ومفيش ولا سطر كلام.
     *
     * فبنختار أول صيغة تتقرأ على طول: vtt اللي مش قايمة تشغيل، وبعدها srt،
     * وبعدها json3 (والتطبيق فاهمه)، وأخيرًا أول عنصر زي ما هو.
     */
    private fun bestCaptionEntry(list: JSONArray?): JSONObject? {
        if (list == null) return null
        val entries = (0 until list.length()).mapNotNull { list.optJSONObject(it) }
        if (entries.isEmpty()) return null
        fun isPlaylist(entry: JSONObject) =
            entry.optString("url").orEmpty().contains("hls_timedtext")
        fun pick(ext: String) = entries.firstOrNull {
            it.optString("ext") == ext && !isPlaylist(it)
        }
        return pick("vtt") ?: pick("srt") ?: pick("json3") ?: entries.first()
    }

    /**
     * الترجمات لوحدها، بعد ما الفحص بيرجّع للواجهة.
     *
     * ليه استخراج تاني؟ لأن العميل اللي بيكسب الفحص (السرعة) مش دايمًا بيرجّع
     * ترجمات، ومهما كان مين كسب، الترجمات لازم تتسأل من عميل بيعرف يرجّعها.
     *
     * والرد بيتبعت للواجهة دايمًا، ومعه `checked`:
     * - عميل رد فعلًا (بقايمة فاضية أو مليانة) → checked=true، يعني «الإجابة
     *   النهائية: مفيش ترجمة» لو القايمة فاضية.
     * - كل العملاء فشلوا → checked=false، عشان الشيت مايقولش «مفيش ترجمة»
     *   وهو مش عارف، ويقول «ماعرفتش أجيب الترجمات».
     * والسطر ده بيتكتب في تقرير الفحص اللي بيتشاف في صفحة الأدمن.
     */
    private fun fetchCaptionsInBackground(probeUrl: String, finalUrl: String) {
        // ثريد خام لكل فحص كان بيعني إن كل دوسة سريعة على نتيجة بتفتح ثريد
        // بيشغّل بايثون ويعيش لحد ما ميزانيته تخلص. بقى مجمّع محدود،
        // ونفس الفيديو مرة واحدة بس.
        if (!captionJobs.add(finalUrl)) return
        captionPool.execute {
            try {
                fetchCaptions(probeUrl, finalUrl)
            } catch (t: Throwable) {
                lastProbeReport += "\ncaption job failed: " + (t.message ?: "").take(400)
            } finally {
                captionJobs.remove(finalUrl)
            }
        }
    }

    private fun fetchCaptions(probeUrl: String, finalUrl: String) {
        run {
            val started = System.currentTimeMillis()
            val plan = StringBuilder()
            var answered = false
            var budgetOut = false
            var tracks: List<Map<String, Any?>> = emptyList()
            for (client in captionClientOrder) {
                val left = captionTotalBudgetMs - (System.currentTimeMillis() - started)
                if (left <= 0L) {
                    budgetOut = true
                    plan.append("(budget out) ")
                    break
                }
                val budget = minOf(captionClientBudgetMs, left)
                val clientStarted = System.currentTimeMillis()
                val root = attemptWithDeadline(finalUrl, client, budget)
                val elapsed = System.currentTimeMillis() - clientStarted
                if (root == null) {
                    plan.append(client).append('=').append(elapsed).append("ms(fail) ")
                    continue
                }
                // رد فيه JSON مش معناه إنه جاوب على سؤال الترجمات: لازم
                // يكون فيه مفتاح ترجمات (فاضي أو مليان).
                val spokeAboutCaptions = root.has("subtitles") || root.has("automatic_captions")
                if (spokeAboutCaptions) answered = true
                val found = subtitleTracksFrom(root)
                plan.append(client).append('=').append(elapsed).append("ms:").append(found.size).append(' ')
                tracks = found
                if (found.isNotEmpty()) break
            }
            // نتيجة صريحة بدل بولين واحد: فيه فرق بين «مفيش ترجمة» و«معرفناش»
            // و«المحرك فشل» و«خلصت ميزانية الوقت».
            val state = when {
                tracks.isNotEmpty() -> "AVAILABLE"
                answered -> "CONFIRMED_NONE"
                budgetOut -> "TIMED_OUT"
                else -> "TEMPORARY_FAILURE"
            }
            lastProbeReport += "\ncaptions: " + plan.toString().trim() +
                " answered=" + answered + " tracks=" + tracks.size + " state=" + state
            mainHandler.post {
                events?.success(
                    mapOf(
                        "type" to "subtitles",
                        "url" to probeUrl,
                        "subtitles" to tracks,
                        "checked" to answered,
                        "captionsState" to state,
                    )
                )
            }
        }
    }

    /// فحص يوتيوب بالجافا: مفيش بايثون ومفيش yt-dlp في المسار ده.
    private fun nativeProbe(call: MethodCall, result: MethodChannel.Result) {
        val target = try {
            UrlValidator.check(call.argument<String>("url"))
        } catch (error: IllegalArgumentException) {
            result.error("BAD_URL", error.message, null)
            return
        }
        NativeYoutubeExtractor.probe(target) { payload, failure ->
            if (payload != null) {
                result.success(payload)
            } else {
                lastProbeReport += "\nnativeProbe: " + (failure ?: "ماعرفتش أقرأ الفيديو.")
                result.error("NATIVE_FAILED", failure ?: "ماعرفتش أقرأ الفيديو.", null)
            }
        }
    }

    private fun probe(call: MethodCall, result: MethodChannel.Result) {
        val target = try {
            UrlValidator.check(call.argument<String>("url"))
        } catch (error: IllegalArgumentException) {
            result.error("BAD_URL", error.message, null)
            return
        }
        // مفيش شبكة خالص؟ بنقولها على طول بدل ما نستنى مهلة المحرك ونسيب
        // المستخدم يشوف خطأ استخراج مالوش معنى.
        if (!hasNetwork()) {
            // نفس سبب رفض التنزيل بالظبط، فالواجهة بتعرضه زي ما هو.
            result.error("NO_NETWORK", "مفيش نت. اتأكد من الاتصال وجرّب تاني.", null)
            return
        }
        // إعادة استخراج محدودة بعميل تاني: بتتطلب صريح من الواجهة بعد 403
        // وقت التشغيل، وبتمشي بمحاولة واحدة بس.
        val forcedClients = (call.argument<String>("clients") ?: "").trim()
        // الفحص على مجمّع الفحص (اتنين) مش على العامل الواحد: فحص بطيء كان
        // بيحبس كل الفحوص اللي بعده في الطابور، والمستخدم بيدوس على فيديو
        // تاني ويستنى اللي قبله يخلص.
        probePool.execute {
            // الجلسة قبل الـtry: معرّفها لازم يبان في finally.
            val sessionId = startProbe()
            try {
                // نبضة قبل أي شغل: من غيرها فحص بيعمل تعليق بيسيب صفحة
                // الأدمن تعرض نتيجة أمس، والمستخدم يقول «لسه من امبارح»
                // وإحنا مش عارفين هو واقف فين.
                lastStage = "probe: starting"
                probeTimings = "started " + java.text.SimpleDateFormat(
                    "HH:mm:ss",
                    java.util.Locale.US,
                ).format(java.util.Date()) + " host=" + (java.net.URI(target).host ?: "?")
                ensureInit()
                lastStage = "probe: engine ready"
                // الترجمات بتبدأ مع الفحص مش بعده: لو الإجابة وصلت الأول،
                // الشيت بيلاقيها جاهزة وقت ما يفتح. عملاء الترجمات بتوع
                // يوتيوب بس: فيسبوك/إنستجرام/تيك توك مالهمش ترجمات عندهم،
                // فالسؤال بيهم مضيعة وقت ورد «مش عارف».
                // مفيش عملية بايثون تانية للترجمات قبل الاستخراج: بنسأل عميل
                // الترجمات بس لو الاستخراج خلص وماعندوش قايمة.
                var captionsAsked = false
                // مش يوتيوب (فيسبوك وغيره): الترجمات بتيجي في نفس استخراج
                // الفيديو (subtitles / automatic_captions)، فمفيش عملية
                // إضافية ولا سؤال زيادة. بنقراها بعد ما الاستخراج يرجع —
                // تحت، بعد resolveFast. قبل كده كنا بنقول
                // «UNSUPPORTED_PROVIDER» ونشيل كل الترجمات اللي المحرك
                // بيرجّعها لفيسبوك. 
                val resolved = try {
                    resolveFast(target, sessionId, forcedClients)
                } catch (error: Throwable) {
                    lastProbeReport = "resolve failed: " + error.javaClass.simpleName + ": " +
                        (error.message ?: "").take(2000)
                    null
                }
                // فيسبوك/غيره: نفس استخراج الفيديو فيه قايمة الترجمات.
                if (!isYouTubeHost(target)) {
                    val root = resolved?.first
                    val spoke = root != null &&
                        (root.has("subtitles") || root.has("automatic_captions"))
                    val tracks = if (root == null) {
                        emptyList<Map<String, Any?>>()
                    } else {
                        subtitleTracksFrom(root)
                    }
                    val state = when {
                        tracks.isNotEmpty() -> "AVAILABLE"
                        spoke -> "CONFIRMED_NONE"
                        else -> "UNKNOWN_PROVIDER"
                    }
                    lastProbeReport += "\ncaptions(other): tracks=" + tracks.size +
                        " spoke=" + spoke + " state=" + state
                    mainHandler.post {
                        events?.success(
                            mapOf(
                                "type" to "subtitles",
                                "url" to target,
                                "subtitles" to tracks,
                                "checked" to spoke,
                                "captionsState" to state,
                            )
                        )
                    }
                }
                if (!captionsAsked && isYouTubeHost(target)) {
                    val root = resolved?.first
                    val known = root != null &&
                        (root.has("subtitles") || root.has("automatic_captions"))
                    if (!known) {
                        captionsAsked = true
                        fetchCaptionsInBackground(target, target)
                    }
                }
                val payload: Map<String, Any?>
                if (resolved != null) {
                    val root = resolved.first
                    val client = resolved.second
                    // الرابط النهائي بعد أي تحويل: لو نطاق مرفوض، بنرفض هنا
                    // كمان، عشان المختصرات اللي بتحوّل لموقع مرفوض ماتعديش.
                    val finalUrl = root.optString("webpage_url").ifEmpty { target }
                    if (BlockedSources.blockedDomain(finalUrl) != null) {
                        synchronized(infoCache) { infoCache.remove(target) }
                        mainHandler.post {
                            result.error("BLOCKED", BlockedSources.REFUSAL_MESSAGE, null)
                        }
                        return@execute
                    }
                    // عميل الفيديو بيرجّع أحيانًا من غير ترجمات. وخد بالك:
                    // المفتاح `automatic_captions` بيبقى موجود فاضي في الرد
                    // حتى لما العميل مايكونش شايف ترجمات أصلًا، فوجوده مش
                    // دليل على حاجة. الحقيقة هي القايمة نفسها: لو فاضية،
                    // لسه معندناش إجابة، والشيت بيستنى بدل ما يقول «مفيش».
                    val tracksFromWinner = subtitleTracksFrom(root)
                    val captionsKnown = tracksFromWinner.isNotEmpty()
                    // حالة صريحة: فيه ترجمات، ولا المحرك رد وقال مفيش، ولا
                    // الرد مفيهوش كلام عن الترجمات أصلًا (يعني مش عارفين).
                    // مصدر مش يوتيوب: مسار الترجمات عندنا يوتيوب بس، فلو
                    // المحرك رد ومجابش تركات يبقى دي إجابة نهائية («مفيش
                    // ترجمة متاحة»)، مش «لسه بنسأل» — وإلا الشيت يستنى ٢٥
                    // ثانية على سؤال مفيش له مسار أصلًا.
                    val captionsCheckedHere = captionsKnown || !isYouTubeHost(target)
                    val captionsState = when {
                        captionsKnown -> "AVAILABLE"
                        captionsCheckedHere -> "CONFIRMED_NONE"
                        root.has("subtitles") || root.has("automatic_captions") -> "CONFIRMED_NONE"
                        else -> "UNKNOWN"
                    }

                    val limited = !richEnough(root)
                    val jsonFormats = root.optJSONArray("formats")?.length() ?: 0
                    lastProbeReport = "probe json: client=" + client + " formats=" + jsonFormats +
                        " limited=" + limited
                    payload = mapOf(
                        "title" to root.optString("title").ifEmpty { "بدون عنوان" },
                        "uploader" to root.optString("uploader"),
                        "source" to root.optString("extractor"),
                        "durationSeconds" to root.optLong("duration", 0L),
                        "thumbnailUrl" to root.optString("thumbnail"),
                        "formats" to formatsFromJson(root),
                        "limited" to limited,
                        "client" to client,
                        // أصل كل رابط تشغيل في الاستخراج ده: الواجهة بتعرف
                        // منه إن الرابط من web أقل ثقة.
                        "clientTier" to ClientPolicy.tierOf(client),
                        "subtitles" to tracksFromWinner,
                        // false معناها «لسه بنسأل عميل تاني»: الشيت بيقول
                        // «بندوّر على ترجمة…» بدل «مفيش ترجمة».
                        "captionsChecked" to captionsCheckedHere,
                        "captionsState" to captionsState,
                    )
                } else {
                    // getInfo القديم من غير مهلة: بيتنادى في ثريد لوحده
                    // وبمهلة صريحة، وإلا كان بيقدر يعلّق الشيت للأبد بعد ما
                    // المهلة الأصلية خلصت.
                    val info = libraryInfoWithDeadline(target) ?: throw IllegalStateException(
                        "الاستخراج أخد وقت أطول من المسموح. جرّب تاني بعد شوية."
                    )
                    lastProbeReport = "probe fallback getInfo: formats=" + (info.formats?.size ?: 0)
                    payload = mapOf(
                        "title" to (info.title ?: "بدون عنوان"),
                        "uploader" to (info.uploader ?: ""),
                        "source" to (info.extractor ?: ""),
                        "durationSeconds" to info.duration,
                        "thumbnailUrl" to info.thumbnail,
                        "formats" to buildFormats(info),
                        "limited" to ((info.formats?.size ?: 0) <= 3),
                        "client" to "library",
                        "subtitles" to emptyList<Map<String, Any?>>(),
                        // مسار المكتبة هنا مابيرجّعش ترجمات: بنقول «لسه
                        // مافيش إجابة» ونسأل عميل يعرف يرجّعها.
                        "captionsChecked" to false,
                    )
                    fetchCaptionsInBackground(target, target)
                }
                // استخراج نجح بس مفيش ولا جودة تتشغّل: دي مش «بطء اتصال»
                // ومش نجاح. من غير الحالة دي، الواجهة بتستنى مؤقت الشيت ٤٥
                // ثانية وبعدها تقول «الاتصال بطيء أو محجوب» — والمستخدم
                // متصل تمام والرد وصل.
                val usableFormats = (payload["formats"] as? List<*>)?.size ?: 0
                if (usableFormats == 0) {
                    recordAttempt("formats", 0L, "no_formats")
                    lastProbeReport = "probe NO_FORMATS: " + lastProbeReport
                    mainHandler.post {
                        result.error(
                            "NO_FORMATS",
                            "الاستخراج رجع صفر جودات.",
                            mapOf("kind" to "NO_FORMATS"),
                        )
                    }
                    return@execute
                }
                mainHandler.post { result.success(payload) }
            } catch (error: Throwable) {
                // Throwable وليس Exception: لو مكتبة المحرك الأصلية فشلت في التحميل
                // بيطلع UnsatisfiedLinkError وهو Error مش Exception، وكان بيقفل التطبيق.
                lastProbeReport = "probe FAILED: " + error.javaClass.name + ": " +
                    (error.message ?: "").take(20000)
                // شبكة ميتة (مفيش تحقّق فعلي) والخطأ شكله شبكة؟ دي مش
                // بطء سيرفر، دي «مفيش نت». بنقولها للمستخدم بصراحة بدل
                // «خد وقت أطول».
                val raw = error.message ?: ""
                // النوع جاي من `resolveFast` نفسه لو عرفه، وإلا بنصنّفه من
                // نص الخطأ. قبل كده كان بيترجع يخمّن النص العربي اللي رميناه.
                val kind = (error as? EngineFailure)?.kind ?: ProbeFailure.kindOf(raw)
                val deadNetwork = !hasValidatedNetwork() && looksLikeNetworkFailure(raw)
                lastProbeReport = (lastProbeReport + "\nprobe failure: " +
                    (if (deadNetwork) "no route (unvalidated network)" else "engine") +
                    " :: " + raw.take(400)).trim()
                mainHandler.post {
                    if (deadNetwork) {
                        result.error("NO_NETWORK", "مفيش نت. اتأكد من الاتصال وجرّب تاني.", null)
                    } else {
                        result.error(
                            "PROBE_FAILED",
                            // الرسالة للمستخدم: من غير اسم كلاس الاستثناء.
                            // الاسم التقني بيفضل في تقرير التشخيص بس.
                            raw.ifBlank { "تعذّر قراءة الرابط." },
                            // نوع الفشل بيوصل للواجهة عشان كل حالة تبقى
                            // جملة مختلفة، مش «بطء» للكل.
                            mapOf(
                                "kind" to kind,
                                // آخر سطر من المحرك. لو مفيش سطر اتقري (المهلة
                                // بتقتل العملية قبل ما تكتب)، بنبعت آخر سطر
                                // من تقرير المحاولات، وإلا علامة صريحة — عشان
                                // الحقل مايفضلش فاضي أبدًا في التقرير.
                                "engineLine" to Redact.text(engineReasonLine()).take(240),
                                // yt-dlp محتاج JS runtime لـnsig. وجود الملف
                                // نفسه مش دليل إنه شغّال، بس غيابه دليل قاطع.
                                "jsRuntime" to if (hasJsRuntime()) "present" else "missing",
                            ),
                        )
                    }
                }
            } finally {
                // الجلسة اتقفلت: معرّفها مابقاش شغّال، فإلغاء بعد كده
                // مايلاقيهوش ومابيلمسش فحص تاني.
                finishProbe(sessionId)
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
            .mapNotNull { (height, list) ->
                // جودة واطية: لو فيه ستريم جاهز فيه صورة وصوت، بناخده بدل ما
                // نفتعل دمج مش محتاجينه. الدمج هو أكتر حاجة بتفشل على أجهزة
                // ضعيفة أو مساحة قليلة.
                val progressive = list.filter { hasAudio(it) }.maxByOrNull { videoScore(it) }
                if (height <= 480 && progressive != null) progressive
                else list.maxByOrNull { videoScore(it) }
            }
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
                    "hasAudio" to hasAudio(format),
                    "sizeBytes" to size,
                )
            )
        }

        // ---- صوت ----
        // أحسن بث صوتي موجود: حجمه الحقيقي معروف، وده اللي بيتحفظ زي ما هو في M4A.
        val audioOnly = all.filter {
            (it.vcodec.isNullOrEmpty() || it.vcodec == "none") &&
                !it.acodec.isNullOrEmpty() && it.acodec != "none"
        }
        val originalAudio = audioOnly.filter { !isDubbed(it) }.ifEmpty { audioOnly }
        val bestAudio = originalAudio.maxByOrNull { audioScore(it) }
        val realAudioSize = bestAudio?.fileSize ?: bestAudio?.fileSizeApproximate
        // المسارات المدبلجة بتتعرض كاختيار صريح، مش بتتختار لوحدها: اللي
        // عايز نسخة مدبلجة بيدوس عليها، وغيره بياخد الأصلية.
        val dubbed = audioOnly
            .filter { isDubbed(it) }
            .filter { it.formatId != null && it.formatId!!.isNotBlank() }
            .distinctBy { it.formatId }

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

        for (track in dubbed) {
            val note = track.formatNote?.trim().orEmpty()
            formats.add(
                mapOf(
                    "id" to "dub-${track.formatId}",
                    "label" to (if (note.isEmpty()) "مدبلج" else note),
                    "sub" to "صوت مدبلج",
                    "kind" to "audio",
                    "sizeBytes" to (track.fileSize ?: track.fileSizeApproximate),
                    "audioFormat" to "m4a",
                    "audioQuality" to "0",
                    "formatId" to track.formatId,
                )
            )
        }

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
    /// الستريم ده جواه صوت؟ لو أيوه، مش محتاج دمج مع مسار صوت منفصل.
    /// تركة صوت مدبلجة آليًا؟ يوتيوب بيحط مسارات صوت مدبلجة على بعض
    /// الفيديوهات، وبتيجي بجودة أعلى ساعات، فـ«أحسن صوت» بيختارها من غير
    /// ما المستخدم يطلب. العلامة في format_note أو format_id.
    private fun isDubbed(
        format: com.yausername.youtubedl_android.mapper.VideoFormat,
    ): Boolean {
        val note = format.formatNote?.lowercase() ?: ""
        val id = format.formatId?.lowercase() ?: ""
        return note.contains("dub") || id.contains("dubbed")
    }

    private fun hasAudio(format: com.yausername.youtubedl_android.mapper.VideoFormat): Boolean {
        val codec = format.acodec
        return !codec.isNullOrEmpty() && codec != "none"
    }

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
        // مشاهدة قبل التنزيل: نفس التنزيل والدمج، بس الملف بيفضل في مساحة
        // الكاش بدل ما يتنشر في الجاليري، وبيرجع مساره للتشغيل.
        val prepareOnly = call.argument<Boolean>("prepareOnly") ?: false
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

        // المعرّف متسمّى بالنوع: فحص قديم بيتلغي مايقدرش يلمس تنزيل شغّال.
        val jobId = "dl_" + UUID.randomUUID().toString()
        result.success(jobId)

        // إشعار التقدّم محتاج صلاحية على أندرويد 13+، ومن غيرها التنزيل شغّال
        // بس من غير إشعار. بنطلبها مرة واحدة وقت أول تنزيل.
        requestNotificationPermission()

        // خدمة أمامية: التنزيل بيكمّل والشاشة مقفولة.
        activeJobs.add(jobId)
        DownloadService.start(context, jobId)

        downloadPool.execute {
            // إلغاء وصل قبل ما العملية تبدأ؟ مفيش محرك يتقتل، فبنقفلها هنا
            // بدل ما التنزيل يكمل والمستخدم فاكر إنه اتلغى.
            if (stoppedJobs[jobId] != null) {
                stoppedJobs.remove(jobId)
                activeJobs.remove(jobId)
                DownloadService.forget(context, jobId)
                if (activeJobs.isEmpty()) DownloadService.stop(context)
                emit(mapOf("jobId" to jobId, "status" to "cancelled"))
                return@execute
            }
            // أي استثناء بيطلع من اللامبدا دي (من غير ما يتمسك) بيقفل التطبيق
            // كله: في أندرويد الاستثناء غير الملتقط في أي ثريد بيقتل العملية.
            try {
            // لو الملف فضل في مجلد التنزيل المؤقت (نقل لـMediaStore فشل)،
            // مابنمسحش المجلد: مسحه معناه إن المستخدم يشوف «تم» والملف مش موجود.
            var keepStaging = false
            // تقرير التشخيص: بيتكتب في ملف لما المحاولة تفشل، عشان يتبعت زي ما هو
            // بدل لقطة شاشة.
            val report = StringBuilder()
            fun note(line: String) {
                if (report.length < 400_000) report.append(line).append('\n')
            }
            // قياس مسار المشاهدة: نفس النقاط اللي المستخدم بيحس بيها.
            val timelineStart = System.currentTimeMillis()
            val timeline = StringBuilder()
            fun mark(stage: String) {
                // نفس المرحلة على الساعة الأصلية، بنفس trace id.
                PlayTraceNative.mark(
                    "PREPARE_" + stage.uppercase(java.util.Locale.US),
                    mapOf("clock" to "elapsedRealtimeNanos"),
                )
                if (!prepareOnly) return
                if (timeline.isNotEmpty()) timeline.append(" | ")
                timeline.append(stage).append(' ').append(System.currentTimeMillis() - timelineStart)
                    .append("ms")
                prepareTimeline = timeline.toString()
            }
            if (prepareOnly) {
                mark("request")
                lastStage = "prepare: request accepted"
            }
            try {
                ensureInit()
                mark("engine")
                if (prepareOnly) lastStage = "prepare: engine ready"
                // التحويلات: الفحص بيحل الرابط لآخره وبيحفظه. بنعيد الفحص
                // هنا كمان، لأن إعادة المحاولة من السجل ممكن تبدأ من غير
                // فحص جديد، وممنوع نطاق محجوب يعدي من باب التحويل.
                val knownInfo = cached(target)?.first
                val finalUrl = knownInfo?.optString("webpage_url").orEmpty()
                if (finalUrl.isNotEmpty()) {
                    if (BlockedSources.blockedDomain(finalUrl) != null) {
                        throw IllegalStateException(BlockedSources.REFUSAL_MESSAGE)
                    }
                    val finalProblem = UrlValidator.problem(finalUrl)
                    if (finalProblem != null) throw IllegalStateException(finalProblem)
                }
                note(environmentReport())
                note("--- last probe ---")
                note(lastProbeReport.ifEmpty { "(no probe in this session)" })
                // أهم سطر في التقرير: هل Python وyt-dlp بيشتغلوا على الجهاز؟
                // من غير السطر ده أي فشل تاني مش معروف سببه.
                if (selfTestLine == null) {
                    selfTestLine = try {
                        val versionRun = YoutubeDL.getInstance()
                            .execute(YoutubeDLRequest("https://example.com").addOption("--version"))
                        "selftest --version: exit=" + versionRun.exitCode +
                            " out=" + versionRun.out.trim() +
                            " err=" + versionRun.err.trim().take(2000)
                    } catch (t: Throwable) {
                        "selftest --version FAILED: " + t.javaClass.name + ": " + t.message?.take(2000)
                    }
                }
                note(selfTestLine ?: "selftest --version: (not run)")
                note(
                    "request: url=" + Redact.url(target) + " mode=$mode formatId=$formatId height=$height " +
                        "audioFormat=$audioFormat audioQuality=$audioQuality resume=$resume " +
                        "expectedBytes=${call.argument<Number>("expectedBytes")} " +
                        "staging=${staging.absolutePath}",
                )
                // الطلب بيتبني في دالة محلية لأننا ممكن نعيد المحاولة بملف
                // واحد جاهز لو الدمج فشل.
                // الترجمة: اللغات المطلوبة (لو فيه) ولو المستخدم طالب تثبيتها.
                // بنقراها من نفس الخيارات اللي الواجهة بعتتها، عشان مايبقاش
                // فيه عقد تاني بين Dart وKotlin.
                val extraList = call.argument<List<Map<String, String>>>("extraOptions")
                // المستخدم طالب ترجمة مع الفيديو؟ الفلاجز نفسها هي الدليل.
                val subtitleRequested = (extraList ?: emptyList())
                    .any { it["key"] == "--write-subs" }
                // اللغة المطلوبة نفسها اللي الواجهة بعتتها للمحرك. بنستخدمها
                // عشان نتأكد إن الملف اللي المحرك كتبه فعلًا للغة دي، مش
                // مجرد أول ملف ترجمة لقيناه في المجلد.
                val requestedSubLang = (extraList ?: emptyList())
                    .firstOrNull { it["key"] == "--sub-langs" }
                    ?.get("value")?.trim()?.lowercase()
                    ?.split(',')?.firstOrNull()?.trim()
                    ?.takeIf { it.isNotEmpty() }
                // الستريم المختار جواه صوت خلاص؟ ساعتها مفيش دمج خالص.
                val formatHasAudio = call.argument<Boolean>("hasAudio") == true

                // العميل اللي الفحص نجح بيه لنفس الفيديو. بنستخدمه لما
                // الاختيار بالطول/الصوت (مفيش formatId)، لأن ساعتها مفيش
                // صف معرّف ممكن يترفض. لو مفيش عميل محفوظ، السلوك زي ما هو.
                val knownClient = cached(target)?.second.orEmpty()
                val reuseClient = knownClient.isNotEmpty() && isYouTubeHost(target)
                fun makeRequest(
                    forceSingle: Boolean,
                    outDir: File,
                    useClient: Boolean = reuseClient,
                ): YoutubeDLRequest {
                    // نفس الأساس اللي الفحص والترجمة بيستخدموه.
                    val request = baseRequest(target)
                    // العميل اللي الفحص نجح بيه لنفس الفيديو: من غيره التنزيل
                    // بيدفع تمن سلسلة العملاء الافتراضية من الأول. لو الصف
                    // فيه formatId والعميل رفضه، فيه محاولة تانية بالافتراضي
                    // تحت — للرابط ده بس.
                    if (useClient && !forceSingle) {
                        request.addOption(
                            "--extractor-args",
                            "youtube:player_client=$knownClient",
                        )
                    }
                    request.addOption("-o", File(outDir, "%(title).150B [%(id)s].%(ext)s").absolutePath)
                    request.addOption("--no-playlist")
                    request.addOption("--newline")
                    request.addOption("--windows-filenames")
                    // صورة الغلاف: المحرك بينزّلها جنب الفيديو في نفس
                    // مجلد العمل. بعد النشر بننقلها لمكان دائم ونربطها
                    // بالصف، فالواجهة بتقراها من القرص مش من النت.
                    if (mode != "audio") request.addOption("--write-thumbnail")
                    // يوتيوب بيقسّم الفيديو لقطع، وyt-dlp بينزّل قطعة واحدة في
                    // المرة افتراضيًا. أربع قطع متوازية أسرع في العادي، وأكتر
                    // من كده بيبدأ يضر (سيرفرات بتحدّ الاتصالات، واحتمال
                    // تقييد أعلى). ٤ هي اللي بنستقر عليها.
                    request.addOption("--concurrent-fragments", "4")
                    // خطأ في خطوة تانية (ترجمة، صورة غلاف، post-processor)
                    // مايخليش المحرك يخرج بكود فشل بعد ما الملف نزل. مع فحص
                    // «الملف موجود» ده حزام تاني مستقل.
                    request.addOption("--ignore-errors")
                    // تنزيل: مهل سخية. تبديل برج شبكة في نص التنزيل مش سبب
                    // لضيّاع الملف.
                    request.addOption("--socket-timeout", "15")
                    request.addOption("--retries", "3")
                    request.addOption("--fragment-retries", "5")
                    // تكميل: نفس مجلد التنزيل المؤقت، وyt-dlp بيكمّل من آخر
                    // بايت اتكتب بدل ما يعيد من الأول.
                    if (resume) request.addOption("--continue")
                    if (mode == "audio" && forceSingle) {
                        // محاولة تانية بعد فشل التحويل: بننزّل الصوت زي ما هو
                        // من غير أي ffmpeg، عشان ملف صوت ينزل في كل أحوال.
                        request.addOption("-f", "ba[ext=m4a]/ba")
                        lastSelector = "ba[ext=m4a]/ba"
                    } else if (mode == "audio") {
                        // المدبلج مستثنى هنا كمان: نفس سبب اختيار الصوت
                        // الافتراضي.
                        lastSelector = "bestaudio[format_note!*=dubbed]/bestaudio (-x " + audioFormat + ")"
                        // صف مثبّت (زي M4A اللي بيمسك الصوت الأصلي) بيتنزّل
                        // بمعرّفه بالظبط؛ وغيره بيدوّر على أحسن صوت غير
                        // مدبلج.
                        request.addOption(
                            "-f",
                            if (!formatId.isNullOrBlank()) formatId
                            else "ba[format_note!*=dubbed]/ba",
                        )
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
                        lastSelector = "b[ext=mp4]/b"
                    } else {
                        // ١) H.264 مع M4A لو متاحين: دول بيدخلوا mp4 على طول.
                        // ٢) أي ستريم تاني بنفس الجودة، والحاوية بتتحدد حسب
                        //    الكوديك (mp4 أو mkv): يوتيوب بيبعت 1080p و1280p
                        //    بـVP9/AV1، والاتنين مش مسموحين في mp4، وده اللي
                        //    كان بيوقّف الدمج.
                        val selector = when {
                            !formatId.isNullOrBlank() && formatHasAudio -> formatId
                            !formatId.isNullOrBlank() ->
                                "$formatId+ba[format_note!*=dubbed]/$formatId+ba/$formatId"
                            height != null ->
                                "bv*[height<=$height][vcodec^=avc1]+ba[format_note!*=dubbed][ext=m4a]/" +
                                    "bv*[height<=$height][vcodec^=avc1]+ba[format_note!*=dubbed]/" +
                                    "bv*[height<=$height][vcodec^=avc1]+ba[ext=m4a]/" +
                                    "bv*[height<=$height]+ba/b[height<=$height]/b"
                            else ->
                                "bv*[vcodec^=avc1]+ba[format_note!*=dubbed][ext=m4a]/" +
                                    "bv*[vcodec^=avc1]+ba[format_note!*=dubbed]/bv*[vcodec^=avc1]+ba[ext=m4a]/bv*+ba/b"
                        }
                        request.addOption("-f", selector)
                        lastSelector = selector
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

                /// الخطأ ده شكله «العميل ده مش مقبول» مش «الفيديو نفسه مش متاح»؟
    ///
    /// الحالات اللي بتظهر لما player_client مختلف يرفض صف أو استخراج:
    /// format not available، unable to extract، nsig/signature، و403/429
    /// بعد استخراج ناجح.
    fun clientRejected(message: String?): Boolean {
        val text = message?.lowercase() ?: return false
        if (text.isBlank()) return false
        return listOf(
            "requested format is not available",
            "requested format not available",
            "unable to extract",
            "nsig",
            "signature",
            "http error 403",
            "http error 429",
            "player response",
        ).any { text.contains(it) }
    }

    /// الخطأ ده بسبب الشبكة؟ نفس حالات «مفيش نت» في الواجهة.
                fun isNetworkError(message: String?): Boolean {
                    val text = message?.lowercase() ?: return false
                    return listOf(
                        "urlopen error",
                        "name or service not known",
                        "temporary failure",
                        "network is unreachable",
                        "connection reset",
                        "connection refused",
                        "unable to download webpage",
                        "timed out",
                        "timeout",
                        "getaddrinfo",
                        "enotfound",
                        "errno -2",
                        "errno -3",
                        "ssl",
                        "handshake",
                    ).any { text.contains(it) }
                }

                /// بيستنى رجوع الشبكة، لحد ٣٠ دقيقة.
                ///
                /// السبب: انقطاع النت في نص تنزيل مش فشل، هو وقفة. بنقول
                /// للواجهة «مستني الشبكة» ونفضل ناسيين، وأول ما ترجع بنكمّل
                /// نفس الطلب في نفس المجلد بـ--continue.
                fun waitForNetwork(): Boolean {
                    if (networkProblem(false) == null) return true
                    lastStage = "waiting network"
                    emit(mapOf("jobId" to jobId, "status" to "waitingNetwork"))
                    val deadline = System.currentTimeMillis() + 30L * 60L * 1000L
                    while (System.currentTimeMillis() < deadline) {
                        if (stoppedJobs[jobId] != null) return false
                        try {
                            Thread.sleep(3_000)
                        } catch (t: InterruptedException) {
                            return false
                        }
                        if (networkProblem(false) == null) return true
                    }
                    return false
                }

                fun runRequest(request: YoutubeDLRequest, label: String, retried: Boolean = false) {
                    note("=== $label ===")
                    note("args (ours): " + Redact.text(request.buildCommand().joinToString(" ")))
                    // Function3: (progress: Float, etaInSeconds: Long, line: String).
                    var lastNotified = -1
                    // نفس الجمع: مسارين لما الفورمات المختار مفيهوش صوت
                    // (ساعتها yt-dlp بينزّل صورة وصوت ويدمجهم)، ومسار واحد
                    // لو الصوت جوه الملف أو الوضع صوت بس.
                    val progressTrack = EngineProgressTrack(
                        expectedStreams = if (isAudio || formatHasAudio) 1 else 2,
                    )
                    var mergeNotified = false
                    var impersonationNoted = false
                    val response = try {
                    YoutubeDL.getInstance().execute(request, jobId) { progress, etaInSeconds, line ->
                        if (line.isNotBlank()) {
                            // تحذير التمثيل بيتكرر في كل محاولة وملوش لازمة
                            // في التقرير: بيتكتب مرة واحدة، وباقي التحذيرات
                            // زي ما هي.
                            if (line.contains("impersonate target", ignoreCase = true)) {
                                if (!impersonationNoted) {
                                    impersonationNoted = true
                                    note("impersonation: no target available (warning only)")
                                }
                            } else {
                                note("engine> " + Redact.text(line))
                            }
                        }
                        // الدمج بيحصل بعد التنزيل، والنسبة بتقف عند ١٠٠٪.
                        // بنقول للواجهة إنه بيدمج بدل ما تبان واقفة.
                        if (!mergeNotified &&
                            (line.contains("[Merger]") || line.contains("Merging formats") ||
                                line.contains("[ffmpeg]"))
                        ) {
                            mergeNotified = true
                            lastStage = "merge"
                            emit(
                                mapOf(
                                    "jobId" to jobId,
                                    "status" to "processing",
                                    "stage" to "merge",
                                    "percent" to 99.0,
                                )
                            )
                        }
                        // ٠..٩٩ خلال النقل: ١٠٠ بقت للحظة النشر بعد التحقق.
                        // النسبة من السطر (حجم/سرعة/وقت) ومجمّعة على
                        // المسارين، مش نسبة الملف الحالي لوحده.
                        val sample = EngineProgress.parse(line, progress / 100f)
                        val combined = progressTrack.update(
                            sample ?: EngineProgress.Sample(
                                fraction = (progress / 100f).toDouble().coerceIn(0.0, 1.0),
                                totalBytes = 0L,
                                doneBytes = 0L,
                                speed = 0.0,
                                etaSeconds = -1,
                            ),
                        )
                        val event = mutableMapOf<String, Any?>(
                            "jobId" to jobId,
                            "status" to "downloading",
                            "percent" to combined,
                            "eta" to if (sample != null && sample.etaSeconds >= 0) {
                                sample.etaSeconds
                            } else {
                                etaInSeconds.toInt()
                            },
                        )
                        if (sample != null && sample.totalBytes > 0) {
                            event["total"] = sample.totalBytes
                            event["downloaded"] = sample.doneBytes
                        }
                        if (sample != null && sample.speed > 0.0) event["speed"] = sample.speed
                        emit(event)
                        val percent = progress.toInt().coerceIn(0, 100)
                        if (percent != lastNotified && percent % 2 == 0) {
                            lastNotified = percent
                            DownloadService.update(context, jobId, percent, etaInSeconds)
                        }
                    }
                    } catch (t: Throwable) {
                        if (stoppedJobs[jobId] != null) throw t
                        if (!retried && isNetworkError(t.message)) {
                            if (waitForNetwork()) {
                                note("network is back: continuing " + label)
                                // --continue بيكمّل من آخر بايت اتكتب، فمفيش
                                // إعادة تنزيل من الأول.
                                request.addOption("--continue")
                                emit(mapOf("jobId" to jobId, "status" to "downloading"))
                                runRequest(request, label + " (after network)", retried = true)
                                return
                            }
                            // الشبكة مارجعتش في الـ٣٠ دقيقة: بنسيب الملف الناقص
                            // مكانه، فأي محاولة يدوية بعد كده تكمّل منه.
                            keepStaging = true
                        }
                        throw t
                    }
                    // الأمر الكامل زي ما اتنفّذ فعلًا: المكتبة بتضيف خياراتها
                    // (--js-runtimes و--ffmpeg-location) بعد خياراتنا.
                    note("args (full, with the library's own): " + Redact.text(response.command.joinToString(" ")))
                    note("exitCode: " + response.exitCode)
                    note("stdout:")
                    note(Redact.text(response.out.takeLast(200_000)))
                    note("stderr:")
                    note(Redact.text(response.err.takeLast(200_000)))
                }

                /// ملفات المحاولة اللي خلصت فعلًا (من غير المؤقتات).
                fun stagedFiles(dir: File): List<File> =
                    dir.listFiles()?.filter {
                        it.isFile && !it.name.endsWith(".part") && !it.name.endsWith(".ytdl")
                    } ?: emptyList()

                /// امتدادات ملفات الترجمة. أي ملف ترجمة مش فيديو، ولو اتحسب
                /// فيدio كان التطبيق افتكر إن الدمج فشل ونزّل الفيديو مرتين.
                fun isSubtitleFile(file: File): Boolean =
                    file.extension.lowercase() in setOf("vtt", "srt", "ass", "ssa", "lrc", "json3")

                /// ملفات الفيديو/الصوت بس: دي اللي بتتحسب في قرار الدمج
                /// وبتتنشر في المعرض.
                fun mediaFiles(dir: File): List<File> = stagedFiles(dir).filter { !isSubtitleFile(it) }

                // الدمج محتاج ffmpeg. لو مش جاهز، بنحاول نفكّه مرة واحدة،
                // ولو لسه مش جاهز **بننزّل ملف واحد جاهز** بدل ما نفشّل
                // التنزيل: التنزيل هو الغرض من التطبيق، وجودة أقل أهون من فشل.
                val formatHasAudioArg = call.argument<Boolean>("hasAudio") == true
                val chosenFormatId = call.argument<String>("formatId")
                val mergeNeeded = mode != "audio" &&
                    !(formatHasAudioArg && !chosenFormatId.isNullOrBlank())
                var singleOnly = false
                if (mergeNeeded && !ffmpegReady()) {
                    prepareFfmpeg()
                    if (!ffmpegReady()) {
                        singleOnly = true
                        note("ffmpeg not ready: falling back to a single progressive file")
                        emit(mapOf("jobId" to jobId, "status" to "downloading", "fallback" to true))
                    }
                }

                // المحاولة الأولى: اللي المستخدم اختاره بالظبط.
                mark("extract")
                if (prepareOnly) lastStage = "prepare: extraction done"
                lastStage = "download"
                lastErrorText = ""
                var firstError: Throwable? = null
                try {
                    runRequest(makeRequest(singleOnly, staging), "attempt 1 (as chosen)")
                } catch (t: Throwable) {
                    // المستخدم وقف: ده مش فشل، ومفيش داعي لأي محاولة تانية.
                    if (stoppedJobs[jobId] != null) throw t
                    firstError = t
                }

                // فشل والعميل المعاد استخدامه هو المشتبه فيه؟ محاولة واحدة
                // بالعميل الافتراضي، بنفس الصف المختار (مش بنفس الطلب
                // الأعمى). الصف اللي فيه formatId ممكن يترفض من عميل تاني،
                // وده بالظبط اللي بنغطّيه هنا.
                if (firstError != null && reuseClient && clientRejected(firstError.message)) {
                    note("reused client rejected: " + knownClient + " -> retry with default client")
                    PlayTraceNative.mark(
                        "DOWNLOAD_CLIENT_FALLBACK",
                        mapOf(
                            "client" to knownClient,
                            "format" to (formatId ?: "auto"),
                            "reason" to (firstError.message ?: "").take(120),
                        ),
                    )
                    try {
                        runRequest(
                            makeRequest(singleOnly, staging, useClient = false),
                            "attempt 1c (default client)",
                        )
                        firstError = null
                    } catch (t: Throwable) {
                        if (stoppedJobs[jobId] != null) throw t
                        firstError = t
                    }
                }

                // يوتيوب رفض الطلب؟ ده غالبًا محرك قديم. بنحدّثه مرة واحدة
                // وبنعيد المحاولة بنفس الطلب بدل ما نقول للمستخدم فشل.
                if (firstError != null && looksLikeStaleEngine(firstError.message)) {
                    note("stale engine suspected: updating yt-dlp and retrying once")
                    emit(mapOf("jobId" to jobId, "status" to "updatingEngine"))
                    if (refreshEngine()) {
                        try {
                            runRequest(makeRequest(singleOnly, staging), "attempt 1b (after engine update)")
                            firstError = null
                        } catch (t: Throwable) {
                            if (stoppedJobs[jobId] != null) throw t
                            firstError = t
                        }
                    }
                }

                // لو المشكلة في الفيديو نفسه (خاص، محجوب، مش موجود)، إعادة
                // المحاولة بملف واحد مش هتغيّر حاجة، فبنرجّع الفشل على طول.
                if (firstError != null) note("attempt 1 threw: " + firstError.javaClass.name + ": " + firstError.message)
                // الجلب اترفض بعد استخراج ناجح؟ دي سياسة توكن على روابط
                // الميديا، مش فشل محرك ولا شبكة: سطر مميز يتقرا لوحده.
                if (firstError != null) {
                    val kind = DownloadFailure.classify(firstError.message ?: "")
                    note("download classification: " + DownloadFailure.describe(firstError.message ?: ""))
                    if (kind == DownloadFailure.TOKEN_BLOCKED) {
                        PlayTraceNative.mark(
                            DownloadFailure.TOKEN_BLOCKED,
                            mapOf("stage" to "media_fetch", "policy" to "gvs_po_token"),
                        )
                        lastStage = "download: token blocked (media fetch refused after a successful extraction)"
                    }
                    // أي itag اتنزّل فعلًا: لو الفشل في الجلب، ده يثبت إن
                    // الاستخراج كان سليم والاختيار كان سليم.
                    val names = mediaFiles(staging).map { it.name }
                    note("staged after attempt 1: " + (if (names.isEmpty()) "(none)" else names.joinToString(",")))
                }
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
                // ملف ميديا كامل نزل فعلًا؟ يبقى التنزيل نجح، وأي خطأ بعد
                // التنزيل (ترجمة 429، دمج، تحذير) بيتسجل تحذير ومش بيرمي
                // الشغل. قبل كده كان خطأ الترجمة بيضيّع الفيديو اللي نزل.
                if (firstError != null) {
                    // الملف النهائي بس: مش جزء (f396.mp4)، مش مؤقت، ولازم
                    // امتداد نهائي. الأصلح هو الأكبر.
                    val finalExts = setOf("mp4", "mkv", "webm", "m4a", "mp3")
                    val done = mediaFiles(staging)
                        .filter {
                            !looksLikeStreamPiece(it) &&
                                it.extension.lowercase() in finalExts &&
                                it.length() > 32 * 1024
                        }
                        .maxByOrNull { it.length() }
                    if (done != null) {
                        note("output exists despite the engine error: " + done.name)
                        lastStage = "download: published despite engine error"
                        lastErrorText = "warning: " + (firstError?.message ?: "").take(300)
                        firstError = null
                    }
                }
                val staged = mediaFiles(staging)
                val needsFallback = firstError != null ||
                    (mode != "audio" && (staged.size != 1 || looksLikeStreamPiece(staged.first())))
                // لو المحاولة الأولى كانت أصلًا بملف واحد ومفيش أي ملف نزل،
                // إعادة نفس الطلب مش هتغيّر حاجة: بنرجّع الخطأ الحقيقي.
                if (needsFallback && singleOnly && firstError != null &&
                    stagedFiles(staging).isEmpty() && stagedFiles(single).isEmpty()
                ) {
                    throw firstError
                }
                if (needsFallback && !singleOnly) {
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
                    lastStage = "download (single file)"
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

                // إلغاء وصل بعد ما المحرك خلص وقبل النشر؟ ممنوع الملف
                // ينشر ويتبعت «تم» بعد ما المستخدم لغى.
                stoppedJobs[jobId]?.let { reason ->
                    stoppedJobs.remove(jobId)
                    activeJobs.remove(jobId)
                    DownloadService.forget(context, jobId)
                    if (activeJobs.isEmpty()) DownloadService.stop(context)
                    emit(mapOf("jobId" to jobId, "status" to reason))
                    return@execute
                }
                // ننقل اللي نزل للمكان العام، ونرجّع مساره النهائي.
                val publishFrom = if (mediaFiles(single).isNotEmpty()) single else staging

                // الترجمة: مفيش أي فحص قبل التنزيل، فالفيديو بينزل على طول.
                // بعد ما ينزل، لو مطلوب ترجمة ومفيش ملف ترجمة منشور، بنعمل
                // الترجمة جوّه الفيديو: دمج بنسخ مباشر على الملف اللي في
                // مساحة التطبيق، قبل النشر. لو فشل، الفيديو بيفضل زي ما هو
                // والترجمة بتتنشر كملف جنبه — مش بنضيّع الفيديو عشان ترجمة.
                val embedWanted = call.argument<Boolean>("embedSubtitle") == true
                var subtitleEmbedded = false
                if (embedWanted && subtitleRequested && !prepareOnly) {
                    val videoFile = mediaFiles(publishFrom).firstOrNull()
                    val subFile = stagedFiles(publishFrom)
                        .firstOrNull { isSubtitleFile(it) && it.length() > 0L }
                    if (videoFile == null || subFile == null) {
                        note("embed: no video or no subtitle file to mux")
                    } else {
                        val muxed = muxSubtitleInto(videoFile, subFile)
                        if (muxed != null) {
                            subtitleEmbedded = true
                            note("embed: subtitle muxed into " + muxed.name)
                        } else {
                            note("embed: mux failed, publishing the sidecar instead")
                        }
                    }
                }

                mark("format")
                val published = mutableListOf<String>()
                if (prepareOnly) {
                    mediaFiles(publishFrom).forEach { file -> published.add(file.absolutePath) }
                } else {
                    mediaFiles(publishFrom).forEach { file ->
                        published.add(MediaStoreSaver.publish(context, file, isAudio))
                    }
                }
                if (published.isEmpty()) {
                    throw firstError ?: IllegalStateException("التنزيل خلص من غير أي ملف.")
                }
                mark("ready")
                if (prepareOnly) lastStage = "prepare: file ready"
                keepStaging = published.any { it.startsWith(staging.absolutePath) }
                note("staged before publish: " + stagedFiles(publishFrom).joinToString { it.name })
                note("published: " + published.joinToString(", "))

                // الترجمة: المحرك هو اللي نزّل ملفها مع الفيديو (--write-subs)،
                // فبنلاقي الملف اللي كتبه وننشره جنب الفيديو، وبنقول للواجهة
                // بالظبط إيه اللي حصل: اتنشر، ولا المحرك ماكتبش ملف، ولا اتنزل
                // ومامشيش. مفيش تخمين هنا.
                var subtitlePath: String? = null
                var subtitleOutcome = "none"
                var subtitleMessage: String? = null
                if (subtitleRequested && !prepareOnly && !subtitleEmbedded) {
                    val candidates = (stagedFiles(publishFrom) + stagedFiles(staging))
                        .filter { isSubtitleFile(it) && it.length() > 0L }
                    // الملف اللي اسمه بيحمل اللغة المطلوبة الأول، وبعده أي ملف.
                    // yt-dlp بيكتب الاسم بصيغة <العنوان>.<اللغة>.<الامتداد>.
                    val wantedTag = requestedSubLang?.substringBefore('-')
                    val matching = candidates.firstOrNull { file ->
                        val tag = subtitleTag(file) ?: return@firstOrNull false
                        wantedTag != null && tag.startsWith(wantedTag)
                    }
                    val subFile = matching ?: candidates.firstOrNull()
                    if (subFile == null) {
                        subtitleOutcome = "none"
                        note("subtitle: the engine wrote no subtitle file")
                    } else {
                        note(
                            "subtitle file: " + subFile.absolutePath + " bytes=" + subFile.length() +
                                " tag=" + (subtitleTag(subFile) ?: "?") + " wanted=" + (requestedSubLang ?: "?"),
                        )
                        // التحقق قبل النشر: ملف بلا سطر توقيت واحد مش ترجمة،
                        // وملف بلغة تانية مش اللي المستخدم اختاره. الحالتين
                        // بيتقالوا بصراحة بدل ما ننشر ملف ونقول «تم».
                        val cues = subtitleCueCount(subFile)
                        val tag = subtitleTag(subFile)
                        val wrongLanguage = matching == null && wantedTag != null && tag != null &&
                            !tag.startsWith(wantedTag)
                        if (cues <= 0) {
                            subtitleOutcome = "empty"
                            subtitleMessage = "الملف اللي اتنزل مفيهوش سطور ترجمة."
                            note("subtitle: file has no cues, not publishing")
                        } else if (wrongLanguage) {
                            subtitleOutcome = "wrong_language"
                            subtitleMessage = "اللي اتنزل لغة تانية غير اللي اخترتها."
                            note("subtitle: wrong language tag, not publishing")
                        } else {
                            val mime =
                                if (subFile.extension.equals("vtt", true)) "text/vtt"
                                else "application/x-subrip"
                            note("subtitle: cues=" + cues + " mime=" + mime)
                            try {
                                val moved = MediaStoreSaver.publishText(
                                    context,
                                    subFile,
                                    mime,
                                    // ملف الترجمة جنب الفيديو نفسه (VLC
                                    // بيلاقيه لوحده)، والنص لوحده في
                                    // مجلد الترجمات.
                                    relativeDir = "Movies/Safi",
                                )
                                if (moved != null && moved.isNotEmpty()) {
                                    subtitlePath = moved
                                    subtitleOutcome = "published"
                                } else {
                                    subtitleOutcome = "move_failed"
                                    subtitleMessage = "الملف مش موجود بعد النشر."
                                }
                            } catch (t: Throwable) {
                                subtitleOutcome = "move_failed"
                                subtitleMessage = t.message?.take(400)
                            }
                        }
                    }
                    lastStage = "subtitle " + subtitleOutcome
                    // الملف اللي مامشيش لازم يفضل في المجلد المؤقت عشان يتحرك
                    // بعدين، فمابنمسحش المجلد في الحالة دي.
                    if (subtitleOutcome == "move_failed") keepStaging = true
                }
                note("subtitle outcome: " + subtitleOutcome)

                // آخر selector بيفضل معروف بعد الخلاص: كان بيتفرّغ مع
                // نجاح العملية، والتقرير بعد كده يقول «—» كأن مفيش اختيار
                // حصل أصلًا. السطر ده بيثبّت اللي اشتغل فعلًا.
                if (lastSelector.isBlank()) lastSelector = "done: " + lastStage
                // صورة الغلاف اللي المحرك كتبها جنب الفيديو (--write-thumbnail).
                val thumbPath = if (prepareOnly) {
                    ""
                } else {
                    saveThumbnail(
                        dirs = listOf(publishFrom, staging),
                        baseNames = mediaFiles(publishFrom).map { it.nameWithoutExtension },
                        mediaPath = published.firstOrNull() ?: "",
                    )
                }
                if (thumbPath.isNotEmpty()) note("thumbnail: " + thumbPath)
                emit(
                    mapOf(
                        "jobId" to jobId,
                        "status" to "done",
                        "percent" to 100.0,
                        "selector" to lastSelector,
                        "files" to published,
                        "thumb" to thumbPath,
                        "lowerQuality" to singleOnly,
                        "subtitlePath" to subtitlePath,
                        "subtitleOutcome" to subtitleOutcome,
                        "subtitleEmbedded" to subtitleEmbedded,
                        "subtitleMessage" to subtitleMessage,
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
                    lastErrorText = error.message?.take(8000) ?: ""
                    val where = writeDiagnostic(report.toString())
                    note("report written to: " + where)
                    emit(
                        mapOf(
                            "jobId" to jobId,
                            "status" to "error",
                            "message" to uiMessage(error),
                            "reportPath" to where,
                            "stage" to lastStage,
                            "selector" to lastSelector,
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
            } catch (t: Throwable) {
                // شبكة أمان أخيرة: بنكتب الانهيار في الملف بدل ما التطبيق يقفل،
                // وبنقول للواجهة إن العملية فشلت.
                lastErrorText = t.message?.take(8000) ?: ""
                CrashLog.record(context, "download", t)
                emit(
                    mapOf(
                        "jobId" to jobId,
                        "status" to "error",
                        "message" to uiMessage(t),
                        // الفشل بعد ١٠٠٪ (دمج/نشر) كان بيوصل برسالة عامة
                        // من غير مرحلة: المرحلة والذيل بيقولوا السبب.
                        "stage" to lastStage,
                        "detail" to (lastStage + " | " + synchronized(engineTail) { engineTail.joinToString(" ; ") }).take(400),
                    )
                )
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
        // اللي في lib/arm64 هو اللي اللينكر بيشوفه وقت تنفيذ ffmpeg. التقرير
        // كان بيوري packages/ffmpeg/usr/lib بس، فالمشكلة كانت مخفية.
        val nativeSo = bin.listFiles { file -> file.isFile && file.name.endsWith(".so") }
            ?.sortedBy { it.name } ?: emptyList()
        append("nativeLibraryDir so count: ").append(nativeSo.size).append("\n")
        for (name in listOf("libavdevice61.so", "libwebp.so", "libwebpmux.so", "libsharpyuv.so", "libc++_shared.so")) {
            val file = File(bin, name)
            append("nativeLibraryDir ").append(name).append(": exists=").append(file.exists())
                .append(" size=").append(file.length()).append("\n")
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
        // أحجام ملفات المكتبات: الحجم لوحده مش دليل على إغلاق DT_NEEDED،
        // بس ملف .so أصغر من ٢٥٦ بايت = فك ناقص مؤكد، وده اللي بيتأكد من
        // التقرير نفسه على الجهاز.
        append(soSizes("ffmpeg", File(ffmpegDir, "usr/lib")))
        append(soSizes("python", File(pythonDir, "usr/lib")))
        append(ffmpegExecStatus())
        val stagingDir = stagingRoot()
        append("staging root: ").append(stagingDir.absolutePath)
        append(" free=").append(try { StatFs(stagingDir.absolutePath).availableBytes } catch (t: Throwable) { -1L })
        append("\n")
    }

    /// أسطر أحجام .so في مجلد واحد، وأي ملف أقل من ٢٥٦ بايت بيتعلّم SHORT.
    private fun soSizes(label: String, dir: File): String = buildString {
        val files = try {
            dir.listFiles()?.filter { it.isFile && it.name.endsWith(".so") }
                ?.sortedBy { it.name }
        } catch (t: Throwable) {
            null
        }
        if (files.isNullOrEmpty()) {
            append(label).append(" so: missing\n")
            return@buildString
        }
        var short = 0
        for (file in files) {
            val size = file.length()
            if (size < 256L) short += 1
            append(label).append(" so: ").append(file.name)
                .append(" bytes=").append(size)
            if (size < 256L) append(" SHORT")
            append('\n')
        }
        append(label).append(" so summary: count=").append(files.size)
            .append(" short=").append(short).append('\n')
    }

    /// حالة تنفيذ ffmpeg فعلًا: الأحجام لوحدها ماتثبتش إن الـclosure مقفول.
    private fun ffmpegExecStatus(): String {
        // نفس بيئة المسار الحقيقي: الإصلاح بيتنادى، و LD_LIBRARY_PATH
        // بيتحط على العملية. قبل كده الفحص كان بيشغّل الملف في بيئة فاضية،
        // فمكتبة من غير وسم مسار (زي نسخ WebP المبنية بـ16 ك.ب) كانت
        // بتفشل هنا وتنجح في المسار الحقيقي: تقرير غلط عن حالة الجهاز.
        val repaired = repairFfmpegLibs()
        val binary = ffmpegBinary()
        if (binary == null) return "FFMPEG_EXEC ok=0 err=no_binary\n"
        return try {
            val builder = ProcessBuilder(binary.absolutePath, "-version")
                .redirectErrorStream(true)
            builder.environment()["LD_LIBRARY_PATH"] = ffmpegLibraryPath()
            val process = builder.start()
            val out = process.inputStream.bufferedReader().use { it.readText() }
            val finished = process.waitFor(6, java.util.concurrent.TimeUnit.SECONDS)
            val code = if (finished) process.exitValue() else -1
            if (!finished) {
                try {
                    process.destroyForcibly()
                } catch (_: Throwable) {
                }
            }
            // ٦٠ حرف كانوا بيقفوا عند نص المسار في سطر CANNOT LINK EXECUTABLE،
            // والمكتبة اللي ناقصة بتيجي بعد المسار. السطر ده هو اللي بيحل المشكلة.
            val first = out.lineSequence().firstOrNull()?.take(400) ?: "-"
            "FFMPEG_EXEC ok=" + (if (code == 0) "1" else "0") +
                " code=" + code + " repaired=" + repaired +
                " out=" + first.replace('\n', ' ') + "\n"
        } catch (t: Throwable) {
            "FFMPEG_EXEC ok=0 err=" + t.javaClass.simpleName + "\n"
        }
    }

    /// الرسالة اللي بتظهر في الواجهة: آخر جزء من الخطأ، لأن التفاصيل الكاملة
    /// بتبقى في الملف.
    private fun uiMessage(error: Throwable): String {
        val full = error.message?.trim().orEmpty()
        if (full.isEmpty()) return "فشل التنزيل."
        return if (full.length > 1200) "…" + full.takeLast(1200) else full
    }

    /// بيكتب التقرير في Downloads العام، ولو مش ممكن في مجلد التطبيق.
    private fun writeDiagnostic(text: String): String = writeDiagnosticNamed("safi-last-error.txt", text)

    /// تقرير لصفحة الأدمن: إصدار المحرك، حالة ffmpeg، المساحة، آخر selector
    /// وآخر مرحلة وقفت. كلها من الجهاز نفسه، مش من الذاكرة.
    private fun diagnostics(result: MethodChannel.Result) {
        val packages = File(File(context.noBackupFilesDir, "youtubedl-android"), "packages")
        val ffmpegDir = File(packages, "ffmpeg")
        val bin = File(ffmpegDir, "usr/bin")
        val staging = stagingRoot()
        val free = try {
            StatFs(staging.absolutePath).availableBytes
        } catch (t: Throwable) {
            -1L
        }
        result.success(
            mapOf(
                "ytdlp" to try { YoutubeDL.version(context) } catch (t: Throwable) { null },
                "ffmpegBinary" to ffmpegReady(),
                "ffmpegDir" to ffmpegDir.exists(),
                "ffmpegBinList" to (bin.list()?.joinToString(",") ?: ""),
                "freeBytes" to free,
                "stagingPath" to staging.absolutePath,
                "lastStage" to lastStage,
                "lastSelector" to lastSelector,
                "lastError" to lastErrorText,
                "probeTimings" to probeTimings,
                "probeHistory" to probeHistoryText(),
                "ffmpegPath" to (ffmpegBinary()?.absolutePath ?: ""),
                "prepareTimings" to prepareTimeline,
                "playTraceNative" to PlayTraceNative.text(),
                "report" to environmentReport(),
            )
        )
    }

    /// بيصدّر التقرير كامل لملف في Downloads ويرجّع مساره.
    private fun exportDiagnostics(result: MethodChannel.Result) {
        val stamp = java.text.SimpleDateFormat("yyyyMMdd-HHmmss", java.util.Locale.US)
            .format(java.util.Date())
        val text = buildString {
            append(environmentReport())
            append("last stage: ").append(lastStage).append('\n')
            append("last selector: ").append(lastSelector).append('\n')
            append("last error: ").append(lastErrorText).append('\n')
            append("probe timings: ").append(probeTimings.ifEmpty { "(no probe yet)" }).append('\n')
            append("--- probe attempts (newest last) ---\n").append(probeHistoryText()).append('\n')
            append("ffmpeg binary: ").append(ffmpegBinary()?.absolutePath ?: "(none)").append('\n')
            append("prepare timings: ").append(prepareTimeline.ifEmpty { "(no watch attempt yet)" })
                .append('\n')
            val nativeTrace = PlayTraceNative.text()
            if (nativeTrace.isNotEmpty()) {
                append("--- play trace (native clock) ---\n").append(nativeTrace).append('\n')
                // صفر هنا معناه إن الأثر الأصلي مش واصل خالص (setPlayTraceId
                // وmark)، مش إن الساعة الأصلية غلط.
                append("(native marks: ").append(PlayTraceNative.nativeCount())
                    .append(", total lines: ").append(nativeTrace.lines().size)
                    .append(")\n")
            }
        }
        result.success(writeDiagnosticNamed("safi-diagnostic-" + stamp + ".txt", text))
    }

    private fun writeDiagnosticNamed(name: String, text: String): String {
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
            // الدمج بيكتب ملف جديد والصورة والصوت لسه موجودين، فالمحتاج
            // وقت الدمج ضعف حجم الملف تقريبًا. الرقم القديم (١.٢) كان بيسمح
            // بتنزيل يبدأ وبعد جيجابايت يفشل في الدمج.
            val needed =
                if (merging) (expectedBytes * 2.2).toLong() + 64L * 1024 * 1024
                else (expectedBytes * 1.5).toLong()
            if (available < needed) {
                "مفيش مساحة كفاية."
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
    /// فيه اتصال شبكة أصلًا؟
    /// الشبكة موصولة، لكن هل فعلاً بتوصل للإنترنت؟
    ///
    /// NET_CAPABILITY_INTERNET معناها إن الشبكة «بتقول» إن عندها نت، مش إنها
    /// وصلت فعلًا؛ اللي بيثبت ده NET_CAPABILITY_VALIDATED. شبكة ميتة (واي
    /// فاي من غير راوتر، أو باقة خلصت، أو بوابة تسجيل) بتعدّي الأولى وتفشل
    /// في التانية — وده اللي كان بيخلي المستخدم يشوف «خد وقت أطول» بدل
    /// «مفيش نت».
    /// سبب فشل المحرك كنص واحد غير فاضي.
    private fun engineReasonLine(): String {
        // كل حالة ليها بادئة صريحة: captured / report / none. عشان اللي
        // بيقرا التقرير يعرف من أول كلمة الحقل جه منين.
        if (lastEngineLine.isNotBlank()) return "captured: " + lastEngineLine
        val fromReport = lastProbeReport.lineSequence().map { it.trim() }.lastOrNull { it.isNotEmpty() }
        if (!fromReport.isNullOrBlank()) return "report: " + fromReport
        return "none: no engine output captured, stage=" + lastStage.ifEmpty { "-" } +
            ", clients=" + clientChain + ", budget=" + ProbeBudget.TOTAL_MS + "ms"
    }

    /// فيه JS runtime محزوم؟ (yt-dlp بيستخدمه لـnsig.)
    private fun hasJsRuntime(): Boolean {
        val dir = context.applicationInfo.nativeLibraryDir ?: return false
        return try {
            File(dir).listFiles()?.any { it.name.startsWith("libqjs") || it.name.startsWith("libnode") } == true
        } catch (t: Throwable) {
            false
        }
    }

    private fun hasValidatedNetwork(): Boolean {
        return try {
            val manager = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            val network = manager.activeNetwork ?: return false
            val caps = manager.getNetworkCapabilities(network) ?: return false
            caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
        } catch (t: Throwable) {
            // مش قادرين نتأكد: مانتهمش الشبكة بالعطل.
            true
        }
    }

    /// الخطأ ده شكله مشكلة شبكة (مش سيرفر بطيء)؟
    ///
    /// المحرك بيرمي رسائل زي «Unable to download webpage: timed out» أو
    /// «getaddrinfo failed» لما مفيش اتصال أصلًا، ونفس الشكل بيتقري في
    /// الواجهة كأنه «بطيء». بنفرّقهم هنا، مش في الواجهة.
    private fun looksLikeNetworkFailure(message: String): Boolean {
        val text = message.lowercase()
        return listOf(
            "timed out",
            "timeout",
            "unable to download",
            "connection",
            "resolve",
            "getaddrinfo",
            "network",
            "socket",
            "urlopen",
            "ssl",
        ).any { text.contains(it) }
    }

    private fun hasNetwork(): Boolean {
        return try {
            val manager = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            val network = manager.activeNetwork ?: return false
            val caps = manager.getNetworkCapabilities(network) ?: return false
            caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
        } catch (t: Throwable) {
            // مش قادرين نتأكد: بنكمّل ونخلي المحرك يقول.
            true
        }
    }

    /// نوع الشبكة الحالي للواجهة: "wifi" / "mobile" / "none".
    ///
    /// إعدادات التنزيل محتاجة تعرف إذا إحنا على بيانات هاتف قبل ما تبدأ
    /// صف، عشان تمسكه «في انتظار Wi-Fi» بدل ما تفشّله.
    private fun networkType(result: MethodChannel.Result) {
        val value = try {
            val manager = context.getSystemService(
                android.content.Context.CONNECTIVITY_SERVICE,
            ) as? android.net.ConnectivityManager
            val network = manager?.activeNetwork
            if (network == null) {
                "none"
            } else {
                val caps = manager.getNetworkCapabilities(network)
                when {
                    caps == null -> "none"
                    caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
                    caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_CELLULAR) -> "mobile"
                    caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_ETHERNET) -> "wifi"
                    else -> "other"
                }
            }
        } catch (_: Throwable) {
            "none"
        }
        result.success(value)
    }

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
        // زي cancel: destroyProcessById بتشغّل أوامر شل وبتستنى عليها،
        // فبتتنفّذ على ثريد تاني والرد بيرجع على طول.
        result.success(null)
        cancelPool.execute {
            try {
                YoutubeDL.getInstance().destroyProcessById(jobId)
            } catch (error: Throwable) {
                stoppedJobs.remove(jobId)
            }
        }
    }

    private fun cancel(jobId: String?, result: MethodChannel.Result) {
        if (jobId.isNullOrBlank()) {
            result.error("BAD_JOB", "رقم العملية فاضي.", null)
            return
        }
        stoppedJobs[jobId] = "cancelled"
        lastStage = "cancel requested"
        // الرد بيرجع على طول، وقتل العملية بيتعمل على ثريد تاني.
        //
        // السبب: المكتبة جوّه destroyProcessById بتشغّل أوامر شل
        // (destroyChildProcesses: pstree | grep | xargs kill) وبتستنى عليها
        // بـwaitFor. النداء ده كان جاي من الثريد الرئيسي، والانتظار على
        // الثريد الرئيسي بيجمّد الشاشة أو بيعمل ANR — ونفس الوقت أي استثناء
        // بيطلع منه بيقفل التطبيق كله.
        result.success(null)
        killJob(jobId)
    }

    /// قتل العملية برّه الثريد الرئيسي، مع إعادة قصيرة لو العملية لسه
    /// ماتسجّلتش. أول نجاح بيوقف المحاولات، ومابيتكتبش فوقه فشل بعديه.
    private fun killJob(jobId: String) {
        cancelPool.execute {
            var cancelled = false
            for (attempt in 0 until 5) {
                try {
                    if (YoutubeDL.getInstance().destroyProcessById(jobId)) {
                        cancelled = true
                        break
                    }
                } catch (error: Throwable) {
                    lastErrorText = "cancel failed: " + (error.message ?: "")
                }
                try {
                    Thread.sleep(400L * (attempt + 1))
                } catch (interrupted: InterruptedException) {
                    Thread.currentThread().interrupt()
                    break
                }
            }
            if (!cancelled) lastErrorText = "cancel: the engine had no live process for " + jobId
        }
    }

    /// إلغاء من زرار الإشعار: نفس مسار الإلغاء من التطبيق، عشان العنصر
    /// يتعلّم «ملغي» مش «فشل»، والخدمة الأمامية تقفل صح.
    private fun cancelFromNotification(jobId: String) {
        stoppedJobs[jobId] = "cancelled"
        lastStage = "cancel requested (notification)"
        // نفس مسار الإلغاء من التطبيق بالظبط، بنفس إعادة المحاولة.
        killJob(jobId)
    }

    private fun emit(payload: Map<String, Any?>) {
        mainHandler.post {
            try {
                events?.success(payload)
            } catch (t: Throwable) {
                // القناة اتقفلت (التطبيق اتقفل أو الواجهة اتشالت): مفيش حد
                // بيسمع، وده مش سبب يوقّع التطبيق.
            }
        }
    }
}
