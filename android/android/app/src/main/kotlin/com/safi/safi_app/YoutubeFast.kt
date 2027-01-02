package com.safi.safi_app

import android.os.SystemClock
import java.io.File
import java.io.RandomAccessFile
import java.net.HttpURLConnection
import java.net.URL
import java.util.Collections
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong
import java.util.concurrent.atomic.AtomicReference

/// المسار السريع ليوتيوب: تنزيل الميديا نفسها بـHTTP مباشر من روابط
/// googlevideo، بدل ما كل بايت يعدّي على المحرك (بايثون + yt-dlp).
///
/// ليه ده أسرع فعلًا: المحرك بيكتب كل بايت على القرص من عملية بايثون،
/// وبعدها بيعيد فتح الملفات ويدمجها. هنا الاتصال جوّه التطبيق: مقاطع
/// Range متوازية، الفيديو والصوت في نفس الوقت، والناتج بيتدمج نسخًا.
///
/// المسار ده مابيخمّنش: لو الرابط مش mp4، أو السيرفر ماردّش بالحجم، أو
/// رجّع 403، بيرمي [Fallback] والمحرك هو اللي يكمّل — من غير ما المستخدم
/// يشوف أي حاجة.
internal class YoutubeFast(
    private val userAgent: String,
    private val speedLimitBytesPerSecond: Long,
    private val isStopped: () -> Boolean,
    private val onProgress:
        (percent: Double, speed: Double, etaSeconds: Int, downloaded: Long, total: Long) -> Unit,
    private val onNote: (String) -> Unit,
) {
    /// المسار ده مش مناسب/مش مسموح: السبب بيتكتب في التقرير والمحرك يكمّل.
    class Fallback(val reason: String) : Exception(reason)

    /// المستخدم وقف/ألغى: مفيش fallback، العمليه تخلص هنا.
    class Cancelled : Exception("cancelled")

    private class Part(val label: String, val url: String, val file: File) {
        val done = AtomicLong(0)
        @Volatile var total = 0L

        /// المقاطع اللي خلصت من محاولة قبل كده: بتنزّل مرة واحدة بس.
        @Volatile var ledger: ChunkLedger? = null
    }

    private val chunkPool = Executors.newFixedThreadPool(CHUNK_THREADS)
    private val live = Collections.synchronizedList(ArrayList<HttpURLConnection>())
    private val fatal = AtomicReference<Throwable?>(null)
    private val parts = ArrayList<Part>()
    private val startedAt = SystemClock.elapsedRealtime()
    private var lastDone = 0L

    /// اتبلّغ عن أول بايت؟ التقرير بيتبعت مرة واحدة بس عند أول قراءة.
    @Volatile
    private var firstChunkEmitted = false
    private var lastAt = SystemClock.elapsedRealtime()
    private var lastSpeed = 0.0

    /// بينزّل [videoUrl] على [videoFile]، والصوت كمان لو اتبعت.
    /// بيرجّع عدد البايتات اللي نزلت. أي مشكلة بترمي [Fallback].
    fun download(videoUrl: String, videoFile: File, audioUrl: String?, audioFile: File?): Long {
        parts.add(Part("video", videoUrl, videoFile))
        if (!audioUrl.isNullOrBlank() && audioFile != null) {
            parts.add(Part("audio", audioUrl, audioFile))
        }
        val latch = CountDownLatch(parts.size)
        try {
            for (part in parts) part.total = probeTotal(part)
            // الاستكمال: الملف اللي فضل من محاولة قبل كده بيتفتح بدفتره،
            // والمقاطع اللي خلصت مش هتتنزّل تاني. من غير ده كل إعادة
            // محاولة كانت بتبدأ من صفر (تقرير الجهاز: ٨٥٪ رجعت ٠).
            for (part in parts) {
                val ledger = ChunkLedger.forFile(part.file, CHUNK_BYTES, part.total)
                part.ledger = ledger
                val already = ledger.doneBytes()
                if (already > 0L) {
                    part.done.set(already)
                    onNote(
                        part.label + ": resuming with " + already + "/" + part.total +
                            " bytes from the last attempt",
                    )
                }
            }
            for (part in parts) {
                val thread = Thread {
                    try {
                        runPart(part)
                    } catch (t: Throwable) {
                        fatal.compareAndSet(null, t)
                    } finally {
                        latch.countDown()
                    }
                }
                thread.isDaemon = true
                thread.start()
            }
            while (latch.count > 0) {
                if (isStopped()) {
                    fatal.compareAndSet(null, Cancelled())
                    abortAll()
                    throw Cancelled()
                }
                // فشل في مقطع واحد (403 مثلًا) معناه إن المحرك هو اللي
                // هيكمّل: بنقطع باقي المقاطع على طول. قبل كده كنا بنستنى
                // كل الثريدات تخلّص — يعني التنزيل يكمل دقايق بعد ما
                // عرفنا إنه فاشل — وده اللي كان بيخلي التحويل للمحرك بطيء.
                val failure = fatal.get()
                if (failure != null) {
                    abortAll()
                    throw failure
                }
                emitProgress()
                latch.await(250, java.util.concurrent.TimeUnit.MILLISECONDS)
            }
            emitProgress()
            val failure = fatal.get()
            if (failure != null) throw failure
            // ملف أقصر من الحجم المعلن = تنزيل ناقص. مابننشرش ملف ناقص.
            for (part in parts) {
                if (part.file.length() < part.total) throw Fallback("short_" + part.label)
            }
            // خلص فعلًا: الدفتر ماله لزمة.
            for (part in parts) part.ledger?.clear()
            return doneBytes()
        } finally {
            abortAll()
            chunkPool.shutdownNow()
        }
    }

    private fun runPart(part: Part) {
        if (part.total <= 0L) throw Fallback("no_length")
        val count = ((part.total + CHUNK_BYTES - 1) / CHUNK_BYTES).toInt().coerceAtLeast(1)
        val ledger = part.ledger
        if (count == 1) {
            if (ledger?.isDone(0) == true) return
            fetch(part, 0L, part.total - 1, 0)
            return
        }
        val pending = (0 until count).filter { ledger?.isDone(it) != true }
        if (pending.isEmpty()) return
        val latch = CountDownLatch(pending.size)
        for (index in pending) {
            val start = index.toLong() * CHUNK_BYTES
            val end = minOf(part.total - 1, start + CHUNK_BYTES - 1)
            chunkPool.execute {
                try {
                    fetch(part, start, end, index)
                } catch (t: Throwable) {
                    fatal.compareAndSet(null, t)
                } finally {
                    latch.countDown()
                }
            }
        }
        latch.await()
    }

    /// مقطع واحد، بمحاولات محدودة. 403/410 مش بتتعاد (الرابط نفسه مرفوض)،
    /// وأي عطل شبكة بيتعاد مرتين قبل ما نسيب المحرك يجرب.
    private fun fetch(part: Part, start: Long, end: Long, index: Int) {
        var attempt = 0
        while (true) {
            try {
                stream(part, start, end)
                // المقطع اتكتب كامل: الدفتر بيتسجّل على طول، فلو التطبيق
                // اتقتل بعدها مش هنعيد تنزيله.
                part.ledger?.markDone(index)
                return
            } catch (fallback: Fallback) {
                throw fallback
            } catch (cancelled: Cancelled) {
                throw cancelled
            } catch (t: Throwable) {
                val known = fatal.get()
                if (known is Fallback) throw known
                if (known is Cancelled) throw known
                attempt++
                onNote(part.label + " @" + start + " try " + attempt + ": " + t.javaClass.simpleName)
                if (attempt >= CHUNK_TRIES) throw Fallback("chunk_" + part.label)
                try {
                    Thread.sleep(300L * attempt)
                } catch (_: InterruptedException) {
                    throw Cancelled()
                }
            }
        }
    }

    private fun stream(part: Part, start: Long, end: Long) {
        val want = end - start + 1
        val connection = open(part.url, "bytes=" + start + "-" + end)
        live.add(connection)
        try {
            val code = connection.responseCode
            if (code == 403 || code == 410) throw Fallback("http_" + code)
            // ٤١٦: المقطع المطلوب بره حدود الملف. إعادة المحاولة بنفس
            // الطلب بتفشل تاني، فبنروح للمحرك بدل ما نلف في حلقة.
            if (code == 416) throw Fallback("range_416")
            if (code == 200 && start > 0L) throw Fallback("no_range")
            if (code != 200 && code != 206) throw Fallback("http_" + code)
            // ٢٠٦ من غير Content-Range مطابق معناه إن السيرفر بيرد بحاجة
            // تانية غير اللي طلبناه. الكتابة في المكان الغلط بتخرّب الملف
            // كله بصمت، فبنرفض بدل ما نكتب.
            if (code == 206 &&
                !HttpRange.startsAt(connection.getHeaderField("Content-Range"), start)
            ) {
                throw Fallback("bad_range")
            }
            // رد مضغوط معناه إن البايتات اللي بتتكتب مش هي الميديا: الهيدر
            // بيعوز فك ضغط قبل الكتابة، وملف .mp4 مضغوط بيفضل تالف. بنرفض
            // بدل ما نكتب بايتات مضغوطة في الملف.
            val encoding = (connection.contentEncoding ?: "").lowercase()
            if (encoding.contains("gzip") || encoding.contains("br") ||
                encoding.contains("deflate")
            ) {
                throw Fallback("encoded_" + encoding)
            }
            val offset = if (code == 200) 0L else start
            RandomAccessFile(part.file, "rw").use { file ->
                file.seek(offset)
                connection.inputStream.use { input ->
                    val buffer = ByteArray(BUFFER_BYTES)
                    var got = 0L
                    while (got < want) {
                        if (isStopped()) throw Cancelled()
                        if (fatal.get() != null) throw Cancelled()
                        val room = (want - got).coerceAtMost(buffer.size.toLong()).toInt()
                        val read = input.read(buffer, 0, room)
                        if (read <= 0) break
                        file.write(buffer, 0, read)
                        got += read
                        part.done.addAndGet(read.toLong())
                        // أول بايت حقيقي: بنبلّغ على طول بدل ما نستنى دورة
                        // الـ٢٥٠ مللي. الشريط بيتحول لنسبة في نفس اللحظة
                        // اللي التنزيل بدأ فيها فعلًا.
                        if (!firstChunkEmitted) {
                            firstChunkEmitted = true
                            emitProgress()
                        }
                        pace()
                    }
                    if (got < want) throw IllegalStateException("short " + got + "/" + want)
                }
            }
        } finally {
            live.remove(connection)
            try {
                connection.disconnect()
            } catch (_: Throwable) {
            }
        }
    }

    /// الحجم الحقيقي للمسار: طلب بايت واحد بيرجّع Content-Range بالحجم الكلي.
    private fun probeTotal(part: Part): Long {
        val connection = open(part.url, "bytes=0-0")
        try {
            val code = connection.responseCode
            if (code == 403 || code == 410) throw Fallback("http_" + code)
            if (code != 206) throw Fallback("no_range")
            val type = connection.contentType ?: ""
            if (type.isNotEmpty() &&
                !type.startsWith("video/") &&
                !type.startsWith("audio/") &&
                !type.startsWith("application/octet-stream")
            ) {
                throw Fallback("not_media")
            }
            val total = HttpRange.totalOf(connection.getHeaderField("Content-Range")) ?: 0L
            if (total <= 0L) throw Fallback("no_length")
            return total
        } finally {
            try {
                connection.disconnect()
            } catch (_: Throwable) {
            }
        }
    }

    /// نفس الهيدرات اللي بتنجح مع googlevideo: UA من العميل اللي جاب الرابط،
    /// وReferer/Origin بتاع يوتيوب. الـRange هو اللي بيخلي التحميل مقاطع.
    private fun open(url: String, range: String): HttpURLConnection {
        val connection = URL(url).openConnection() as HttpURLConnection
        connection.connectTimeout = 15_000
        // قراءة ساكتة ١٠ ثواني = الاتصال ميت. ده نفس رقم DOWNLOAD_STALL في
        // الواجهة، فالسطرين بيقولوا نفس الحقيقة.
        connection.readTimeout = READ_STALL_MS
        connection.instanceFollowRedirects = true
        connection.requestMethod = "GET"
        connection.useCaches = false
        connection.setRequestProperty("Range", range)
        if (userAgent.isNotBlank()) connection.setRequestProperty("User-Agent", userAgent)
        connection.setRequestProperty("Accept", "*/*")
        // ضغط الرد بيكسر الملف: بنطلب بايتات زي ما هي، والحراسة فوق بترفض
        // أي رد مضغوط رغم الطلب ده.
        connection.setRequestProperty("Accept-Encoding", "identity")
        connection.setRequestProperty("Accept-Language", "en-US,en;q=0.9")
        connection.setRequestProperty("Referer", "https://www.youtube.com/")
        connection.setRequestProperty("Origin", "https://www.youtube.com")
        return connection
    }

    private fun emitProgress() {
        val total = totalBytes()
        if (total <= 0L) return
        val done = doneBytes()
        val now = SystemClock.elapsedRealtime()
        val delta = (now - lastAt).coerceAtLeast(1L)
        if (done > lastDone) {
            val instant = (done - lastDone) * 1000.0 / delta.toDouble()
            lastSpeed = if (lastSpeed <= 0.0) instant else lastSpeed * 0.6 + instant * 0.4
            lastDone = done
            lastAt = now
        }
        val percent = (done.toDouble() / total.toDouble() * 99.0).coerceIn(0.0, 99.0)
        val eta = if (lastSpeed > 1.0) {
            ((total - done) / lastSpeed).toInt().coerceIn(0, 24 * 3600)
        } else {
            -1
        }
        onProgress(percent, lastSpeed, eta, done, total)
    }

    /// سقف السرعة (لو المستخدم ظابطه): كل الخيوط بتقف عند نفس الساعة،
    /// فالمجموع هو السقف مش كل مقطع لوحده.
    private fun pace() {
        val limit = speedLimitBytesPerSecond
        if (limit <= 0L) return
        val allowed = doneBytes() * 1000L / limit
        val elapsed = SystemClock.elapsedRealtime() - startedAt
        val ahead = allowed - elapsed
        if (ahead in 6..2000) {
            try {
                Thread.sleep(ahead)
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
            }
        }
    }

    private fun doneBytes(): Long {
        var sum = 0L
        for (part in parts) sum += part.done.get()
        return sum
    }

    private fun totalBytes(): Long {
        var sum = 0L
        for (part in parts) sum += part.total
        return sum
    }

    private fun abortAll() {
        synchronized(live) {
            for (connection in live) {
                try {
                    connection.disconnect()
                } catch (_: Throwable) {
                }
            }
            live.clear()
        }
    }

    private companion object {
        const val CHUNK_BYTES = 4L * 1024 * 1024
        const val CHUNK_THREADS = 4
        const val CHUNK_TRIES = 3
        const val BUFFER_BYTES = 64 * 1024
        const val READ_STALL_MS = 10_000
    }
}
