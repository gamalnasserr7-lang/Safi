package com.safi.safi_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/// قراءة ملف تقدّم ffmpeg: N/A في الأول، out_time_ms ميكروثانية، وقيمة
/// واحدة بس اللي بتتحسب (آخر واحدة).
class TrimProgressTest {
    @Test
    fun `out_time_us is read`() {
        assertEquals(2_500_000L, TrimProgress.parseMicros("out_time_us=2500000"))
    }

    @Test
    fun `out_time_ms is microseconds too`() {
        assertEquals(2_500_000L, TrimProgress.parseMicros("out_time_ms=2500000"))
    }

    @Test
    fun `N A during setup is skipped`() {
        val text = "frame=0\nout_time_us=N/A\nout_time_ms=N/A\nprogress=continue\n"
        assertNull(TrimProgress.parseMicros(text))
    }

    @Test
    fun `the last value in the file wins`() {
        val text = "out_time_us=1000000\nout_time_us=N/A\nout_time_us=4000000\n"
        assertEquals(4_000_000L, TrimProgress.parseMicros(text))
    }

    @Test
    fun `zero and negative values are ignored`() {
        assertNull(TrimProgress.parseMicros("out_time_us=0"))
        assertNull(TrimProgress.parseMicros("out_time_us=-5"))
        assertNull(TrimProgress.parseMicros(""))
    }

    @Test
    fun `percent stops at 99 and needs a positive target`() {
        assertEquals(49.5, TrimProgress.percent(1_000_000L, 2)!!, 0.001)
        assertEquals(99.0, TrimProgress.percent(60_000_000L, 1)!!, 0.001)
        assertNull(TrimProgress.percent(1_000_000L, 0))
        assertNull(TrimProgress.percent(0L, 10))
    }

    @Test
    fun `duration tolerance is seconds and not a share of the length`() {
        assertTrue(TrimProgress.durationLooksRight(62, 60, 3))
        assertFalse(TrimProgress.durationLooksRight(70, 60, 3))
        assertFalse(TrimProgress.durationLooksRight(55, 60, 3))
        assertTrue(TrimProgress.durationLooksRight(1, 2, 3))
        assertFalse(TrimProgress.durationLooksRight(8, 2, 3))
        assertTrue(TrimProgress.durationLooksRight(null, 60, 3))
    }
}
