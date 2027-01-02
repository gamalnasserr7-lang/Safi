package com.safi.safi_app

import android.content.Context
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * آخر انهيار، في ملف نصي بسيط جوّه مجلد التطبيق (filesDir/crash-last.txt).
 *
 * ليه؟ لأن أي انهيار بيقفل التطبيق قبل ما حد يشوف السبب، وأي كلام من غير
 * الـstack بيبقى تخمين. الملف ده بيتفتح من صفحة الأدمن ويتنسخ ويتّبع، أو
 * يتسحب من الجهاز.
 *
 * وكل الدوال هنا مابتريحش أي استثناء أبدًا: بنكتب وخلاص، ولو الكتابة نفسها
 * فشلت مفيش حاجة توقف.
 */
object CrashLog {
    private const val FILE_NAME = "crash-last.txt"
    private const val MAX_CHARS = 60_000

    @Volatile
    private var installed = false

    fun file(context: Context): File = File(context.filesDir, FILE_NAME)

    /**
     * بيسجّل الانهيارات اللي مابتتمسكش: أي استثناء غير ملتقط في أي ثريد في
     * أندرويد بيقفل العملية كلها، والهاندلر ده بيكتب الملف قبل ما العملية تموت.
     * (انهيار نيتيف زي SIGSEGV جوّه بايثون مايجيش هنا — ده بيتشاف في logcat.)
     */
    fun install(context: Context) {
        if (installed) return
        installed = true
        val app = context.applicationContext
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            try {
                record(app, "uncaught/" + (thread?.name ?: "?"), error)
            } catch (t: Throwable) {
                // مفيش حاجة نعملها هنا.
            }
            previous?.uncaughtException(thread, error)
        }
    }

    fun record(context: Context, source: String, error: Throwable) {
        val text = buildString {
            append("time: ")
                .append(SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US).format(Date()))
                .append('\n')
            append("source: ").append(source).append('\n')
            append("thread: ").append(Thread.currentThread().name).append('\n')
            append("type: ").append(error.javaClass.name).append('\n')
            append("message: ").append(error.message ?: "").append('\n')
            append("stack:\n").append(error.stackTraceToString()).append('\n')
        }
        write(context, text)
    }

    @Synchronized
    fun write(context: Context, text: String) {
        try {
            val file = file(context)
            val stamp = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US).format(Date())
            file.appendText("===== " + stamp + " =====\n" + text.takeLast(MAX_CHARS) + "\n")
            // الملف بيكبر مع كل انهيار، ومحتاجينه يفضل صغير عشان يتقرا ويتنسخ.
            if (file.length() > MAX_CHARS.toLong() * 2) {
                val kept = file.readText().takeLast(MAX_CHARS)
                file.writeText(kept)
            }
        } catch (t: Throwable) {
            // مكانش فيه نصيب نكتب.
        }
    }

    @Synchronized
    fun read(context: Context): String = try {
        val file = file(context)
        if (file.exists()) file.readText().takeLast(MAX_CHARS) else ""
    } catch (t: Throwable) {
        ""
    }

    @Synchronized
    fun clear(context: Context) {
        try {
            file(context).delete()
        } catch (t: Throwable) {
            // خلاص.
        }
    }
}
