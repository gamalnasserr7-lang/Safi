package com.safi.safi_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/// Content-Range بيتقري بأشكاله الحقيقية، وأي شكل غريب بيرجّع null بدل ما يرمي.
class HttpRangeTest {
    @Test
    fun `the standard form is read`() {
        val spec = HttpRange.parse("bytes 100-199/2000")
        assertEquals(100L, spec?.start)
        assertEquals(199L, spec?.end)
        assertEquals(2000L, spec?.total)
    }

    @Test
    fun `case and whitespace do not matter`() {
        for (header in listOf(
            "Bytes 100-199/2000",
            "  bytes   100 - 199 / 2000  ",
            "BYTES 100-199/2000",
        )) {
            assertTrue(header, HttpRange.startsAt(header, 100L))
            assertEquals(header, 2000L, HttpRange.totalOf(header))
        }
    }

    @Test
    fun `an unknown total is allowed`() {
        val spec = HttpRange.parse("bytes 100-199/*")
        assertEquals(100L, spec?.start)
        assertNull(spec?.total)
    }

    @Test
    fun `the 416 form has no start`() {
        val spec = HttpRange.parse("bytes */2000")
        assertNull(spec?.start)
        assertEquals(2000L, spec?.total)
        assertFalse(HttpRange.startsAt("bytes */2000", 0L))
    }

    @Test
    fun `malformed headers never throw and never match`() {
        for (header in listOf(
            null,
            "",
            "bytes",
            "items 100-199/2000",
            "bytes 100/2000",
            "bytes 200-100/2000",
            "bytes abc-def/2000",
            "bytes 100-199",
        )) {
            assertNull(header, HttpRange.parse(header))
            assertFalse(header, HttpRange.startsAt(header, 100L))
        }
    }

    @Test
    fun `a different start does not match`() {
        assertFalse(HttpRange.startsAt("bytes 0-199/2000", 100L))
        assertTrue(HttpRange.startsAt("bytes 0-199/2000", 0L))
    }
}
