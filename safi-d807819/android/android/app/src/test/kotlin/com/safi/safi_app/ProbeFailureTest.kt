package com.safi.safi_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/// كل نوع فشل ليه تصنيفه: الواجهة بتختار الجملة من التصنيف ده، والسجل
/// بيكتب الفئة (شبكة / رفض / توكن / تحليل / محتوى).
class ProbeFailureTest {
    @Test
    fun `bot check is a rejection not a private video`() {
        assertEquals(
            ProbeFailure.REJECTED,
            ProbeFailure.kindOf("ERROR: Sign in to confirm you're not a bot. Use --cookies"),
        )
    }

    @Test
    fun `explicit login required is its own kind`() {
        assertEquals(ProbeFailure.LOGIN_REQUIRED, ProbeFailure.kindOf("LOGIN_REQUIRED: this content"))
        assertEquals(ProbeFailure.LOGIN_REQUIRED, ProbeFailure.kindOf("ERROR: requires authentication"))
        assertEquals(
            ProbeFailure.CATEGORY_REJECTION,
            ProbeFailure.categoryOf(ProbeFailure.LOGIN_REQUIRED),
        )
    }

    @Test
    fun `missing po token is classified as a token problem not a rejection`() {
        assertEquals(
            ProbeFailure.PO_TOKEN,
            ProbeFailure.kindOf("WARNING: [youtube] GVS PO Token missing for video, using fallback"),
        )
        assertEquals(ProbeFailure.PO_TOKEN, ProbeFailure.kindOf("ERROR: po_token required for client web"))
        assertEquals(ProbeFailure.CATEGORY_TOKEN, ProbeFailure.categoryOf(ProbeFailure.PO_TOKEN))
    }

    @Test
    fun `timeouts are their own kind`() {
        assertEquals(ProbeFailure.TIMEOUT, ProbeFailure.kindOf("Read timed out"))
        assertEquals(ProbeFailure.TIMEOUT, ProbeFailure.kindOf("الاستخراج أخد وقت أطول من المسموح"))
        assertEquals(ProbeFailure.CATEGORY_NETWORK, ProbeFailure.categoryOf(ProbeFailure.TIMEOUT))
    }

    @Test
    fun `dns failure is not a dead network and not a timeout`() {
        assertEquals(
            ProbeFailure.DNS,
            ProbeFailure.kindOf("Unable to resolve host \"www.youtube.com\": No address associated"),
        )
        assertEquals(ProbeFailure.DNS, ProbeFailure.kindOf("getaddrinfo failed"))
        assertEquals(ProbeFailure.CATEGORY_NETWORK, ProbeFailure.categoryOf(ProbeFailure.DNS))
    }

    @Test
    fun `http status codes keep their own kinds`() {
        assertEquals(ProbeFailure.HTTP_403, ProbeFailure.kindOf("Unable to download webpage: HTTP Error 403: Forbidden"))
        assertEquals(ProbeFailure.HTTP_429, ProbeFailure.kindOf("HTTP Error 429: Too Many Requests"))
        assertEquals(ProbeFailure.HTTP_5XX, ProbeFailure.kindOf("HTTP Error 503: Service Unavailable"))
        assertEquals(ProbeFailure.HTTP_5XX, ProbeFailure.kindOf("HTTP Error 502: Bad Gateway"))
        assertEquals(ProbeFailure.CATEGORY_REJECTION, ProbeFailure.categoryOf(ProbeFailure.HTTP_403))
        assertEquals(ProbeFailure.CATEGORY_REJECTION, ProbeFailure.categoryOf(ProbeFailure.HTTP_429))
    }

    @Test
    fun `throttling has its own kind`() {
        assertEquals(ProbeFailure.THROTTLED, ProbeFailure.kindOf("ERROR: connection throttled by server"))
        assertEquals(ProbeFailure.CATEGORY_NETWORK, ProbeFailure.categoryOf(ProbeFailure.THROTTLED))
    }

    @Test
    fun `extraction without usable formats is not a timeout`() {
        assertEquals(ProbeFailure.NO_FORMATS, ProbeFailure.kindOf("ERROR: no video formats found!"))
        assertEquals(ProbeFailure.NO_FORMATS, ProbeFailure.kindOf("Unable to extract player response"))
        assertEquals(ProbeFailure.CATEGORY_CONTENT, ProbeFailure.categoryOf(ProbeFailure.NO_FORMATS))
    }

    @Test
    fun `private and unavailable videos stay in their own kind`() {
        assertEquals(ProbeFailure.UNAVAILABLE, ProbeFailure.kindOf("Private video. Sign in if you've been granted access"))
        assertEquals(ProbeFailure.UNAVAILABLE, ProbeFailure.kindOf("This video is not available in your country"))
        assertEquals(ProbeFailure.CATEGORY_CONTENT, ProbeFailure.categoryOf(ProbeFailure.UNAVAILABLE))
    }

    @Test
    fun `parsing failures and unknown errors`() {
        assertEquals(ProbeFailure.PARSE, ProbeFailure.kindOf("json.decoder.JSONDecodeError: Expecting value"))
        assertEquals(ProbeFailure.ENGINE, ProbeFailure.kindOf("something unexpected happened"))
        assertEquals(ProbeFailure.CATEGORY_PARSING, ProbeFailure.categoryOf(ProbeFailure.PARSE))
        assertEquals(ProbeFailure.CATEGORY_ENGINE, ProbeFailure.categoryOf(ProbeFailure.ENGINE))
    }

    @Test
    fun `dead network is its own kind`() {
        assertEquals(ProbeFailure.NO_NETWORK, ProbeFailure.kindOf("Network is unreachable"))
        assertEquals(ProbeFailure.NO_NETWORK, ProbeFailure.kindOf("Connection refused"))
    }

    @Test
    fun `a second attempt only when the failure could be client specific`() {
        // مفيش دليل: الشبكة بس، أو محتوى نفسه مش موجود.
        for (kind in listOf(
            ProbeFailure.NO_NETWORK,
            ProbeFailure.DNS,
            ProbeFailure.HTTP_429,
            ProbeFailure.THROTTLED,
            ProbeFailure.UNAVAILABLE,
        )) {
            assertFalse(kind, ProbeFailure.retryCanHelp(kind))
        }
        // ممكن يكون خاص بالعميل: مهلة، 403، 5xx، جودات ناقصة، تحليل، محرك.
        for (kind in listOf(
            ProbeFailure.TIMEOUT,
            ProbeFailure.HTTP_403,
            ProbeFailure.HTTP_5XX,
            ProbeFailure.NO_FORMATS,
            ProbeFailure.PARSE,
            ProbeFailure.ENGINE,
            ProbeFailure.REJECTED,
            ProbeFailure.LOGIN_REQUIRED,
            ProbeFailure.PO_TOKEN,
            ProbeFailure.JS_CHALLENGE,
            ProbeFailure.UNPLAYABLE_CLIENT,
        )) {
            assertTrue(kind, ProbeFailure.retryCanHelp(kind))
        }
    }

    @Test
    fun `describe puts the kind and the category in one word pair`() {
        assertEquals("dns/network", ProbeFailure.describe(ProbeFailure.DNS))
        assertEquals("po_token/token", ProbeFailure.describe(ProbeFailure.PO_TOKEN))
        assertEquals("http_403/rejection", ProbeFailure.describe(ProbeFailure.HTTP_403))
    }
}
