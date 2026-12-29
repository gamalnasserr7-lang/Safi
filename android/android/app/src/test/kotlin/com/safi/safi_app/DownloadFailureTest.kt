package com.safi.safi_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/// فشل التنزيل بيتصنّف: رفض توكن مختلف عن شبكة مختلفة عن دمج.
class DownloadFailureTest {
    @Test
    fun `media fetch refused after extraction is its own kind`() {
        assertTrue(DownloadFailure.isTokenBlocked("ERROR: unable to download video data: HTTP Error 403: Forbidden"))
        assertEquals(
            DownloadFailure.TOKEN_BLOCKED,
            DownloadFailure.classify("ERROR: unable to download video data: HTTP Error 403: Forbidden"),
        )
        assertEquals(
            DownloadFailure.TOKEN_BLOCKED,
            DownloadFailure.classify("WARNING: GVS PO Token missing for video"),
        )
    }

    @Test
    fun `network and merge failures are not token failures`() {
        assertFalse(DownloadFailure.isTokenBlocked("Got error: [Errno 32] Broken pipe"))
        assertEquals(DownloadFailure.NETWORK, DownloadFailure.classify("Got error: [Errno 32] Broken pipe"))
        assertEquals(DownloadFailure.MERGE, DownloadFailure.classify("ffmpeg exited with code 1"))
    }

    @Test
    fun `unavailable content keeps its own kind`() {
        assertEquals(DownloadFailure.UNAVAILABLE, DownloadFailure.classify("ERROR: Private video"))
    }

    @Test
    fun `describe names the kind first`() {
        assertTrue(DownloadFailure.describe("HTTP Error 403: Forbidden").startsWith("DOWNLOAD_TOKEN_BLOCKED :: "))
    }
}
