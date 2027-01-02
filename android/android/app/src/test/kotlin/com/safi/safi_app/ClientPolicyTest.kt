package com.safi.safi_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/// سياسة العملاء: مين المفضّل ومين البديل، ومين نطلبه بعد 403.
class ClientPolicyTest {
    @Test
    fun `android_vr and tv are preferred`() {
        assertFalse(ClientPolicy.isWebSourced("android_vr"))
        assertFalse(ClientPolicy.isWebSourced("tv"))
        assertFalse(ClientPolicy.isWebSourced("android_vr,tv"))
        assertEquals(ClientPolicy.TIER_PREFERRED, ClientPolicy.tierOf("android_vr,tv"))
    }

    @Test
    fun `the whole web family is the fallback tier`() {
        for (set in listOf("web", "web_safari", "web_embedded", "tv,web", "WEB")) {
            assertTrue(set, ClientPolicy.isWebSourced(set))
            assertEquals(set, ClientPolicy.TIER_FALLBACK, ClientPolicy.tierOf(set))
        }
    }

    @Test
    fun `a chain that mixes preferred and web counts as web sourced`() {
        assertEquals(ClientPolicy.TIER_FALLBACK, ClientPolicy.tierOf("android_vr,web"))
    }

    @Test
    fun `unknown or empty client set is not demoted`() {
        assertFalse(ClientPolicy.isWebSourced(""))
        assertEquals(ClientPolicy.TIER_PREFERRED, ClientPolicy.tierOf(""))
    }

    @Test
    fun `the alternative for a web url is the preferred chain and the other way round`() {
        assertEquals("android_vr,tv", ClientPolicy.alternativeFor("web", "android_vr,tv", "web"))
        assertEquals("web", ClientPolicy.alternativeFor("android_vr,tv", "android_vr,tv", "web"))
        assertEquals("web", ClientPolicy.alternativeFor("", "android_vr,tv", "web"))
    }
}
