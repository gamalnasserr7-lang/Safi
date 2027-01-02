package com.safi.safi_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/// قراءة سطر تقدّم المحرك، وحدود الشريط لما يكون فيه مسارين.
///
/// الأرقام من مخرجات yt-dlp الحقيقية: «of 45.67MiB»، «of ~ 45.67MiB»
/// (total_bytes_estimate)، «at 1.23MiB/s»، «ETA 00:12».
class EngineProgressTest {
    private val mb = 1024.0 * 1024.0

    private fun sample(fraction: Double, totalBytes: Long) = EngineProgress.Sample(
        fraction = fraction,
        totalBytes = totalBytes,
        doneBytes = (totalBytes * fraction).toLong(),
        speed = 0.0,
        etaSeconds = -1,
    )

    @Test
    fun `parses a normal download line`() {
        val parsed = EngineProgress.parse(
            "[download]  12.3% of  45.67MiB at  1.23MiB/s ETA 00:12",
            0f,
        )
        requireNotNull(parsed)
        assertEquals(0.123, parsed.fraction, 0.0005)
        assertEquals((45.67 * mb).toLong(), parsed.totalBytes)
        assertEquals(1.23 * mb, parsed.speed, 1.0)
        assertEquals(12, parsed.etaSeconds)
    }

    @Test
    fun `parses an estimated total`() {
        val parsed = EngineProgress.parse(
            "[download]   0.5% of ~  12.00MiB at 512.00KiB/s ETA 00:23",
            0f,
        )
        requireNotNull(parsed)
        assertEquals((12.0 * mb).toLong(), parsed.totalBytes)
        assertEquals(512.0 * 1024, parsed.speed, 1.0)
        assertEquals(23, parsed.etaSeconds)
    }

    @Test
    fun `falls back to the callback fraction when the line has no percent`() {
        val parsed = EngineProgress.parse("[youtube] extracting", 0.25f)
        requireNotNull(parsed)
        assertEquals(0.25, parsed.fraction, 0.0001)
        assertEquals(0L, parsed.totalBytes)
    }

    @Test
    fun `no numbers at all means no sample`() {
        assertNull(EngineProgress.parse("[youtube] extracting", 0f))
    }

    @Test
    fun `single stream climbs to 99`() {
        val track = EngineProgressTrack(expectedStreams = 1)
        var last = -1.0
        for (step in 0..10) {
            val percent = track.update(sample(step / 10.0, (45.0 * mb).toLong()))
            assertTrue("percent went down at $step", percent >= last)
            last = percent
        }
        assertEquals(99.0, last, 0.01)
    }

    @Test
    fun `merged with unknown audio size never hits 99 after the video`() {
        val track = EngineProgressTrack(expectedStreams = 2)
        var last = -1.0
        // الفيديو 90 ميجا وخلص، والصوت (5 ميجا) لسه مابلّغش عن حجمه.
        for (step in 0..10) {
            val percent = track.update(sample(step / 10.0, (90.0 * mb).toLong()))
            assertTrue("video went down at $step", percent >= last)
            last = percent
        }
        assertTrue("video finished at $last, must stay below 99", last < 99.0)
        assertTrue("video should reach its band ceiling", last >= 84.9)
        // الصوت بدأ من صفر بحجمه: النسبة بتكمّل من ٨٥ لحد ٩٩ من غير نزول.
        for (step in 0..10) {
            val percent = track.update(sample(step / 10.0, (5.0 * mb).toLong()))
            assertTrue("audio went down at $step", percent >= last)
            last = percent
        }
        assertEquals(99.0, last, 0.01)
    }

    @Test
    fun `merged with both sizes known stays monotonic`() {
        val track = EngineProgressTrack(expectedStreams = 2)
        var last = -1.0
        for (step in 0..10) {
            val percent = track.update(sample(step / 10.0, (90.0 * mb).toLong()))
            assertTrue(percent >= last)
            last = percent
        }
        for (step in 0..10) {
            val percent = track.update(sample(step / 10.0, (5.0 * mb).toLong()))
            assertTrue(percent >= last)
            last = percent
        }
        assertEquals(99.0, last, 0.01)
    }

    @Test
    fun `unknown total still moves the bar inside its band`() {
        val track = EngineProgressTrack(expectedStreams = 1)
        var last = -1.0
        for (step in 0..10) {
            val percent = track.update(sample(step / 10.0, 0L))
            assertTrue(percent >= last)
            last = percent
        }
        assertEquals(99.0, last, 0.01)
    }
}
