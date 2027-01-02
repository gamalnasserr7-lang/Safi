package com.safi.safi_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/// العميل اللي المحرك بيتثبّت عليه: ممنوع أي عميل SABR-only، والمحاولة
/// التانية بتحصل مرة واحدة بس.
class YoutubeClientRoutingTest {
    @Test
    fun `ios routes to the fallback chain`() {
        assertEquals(YoutubeClientRouting.fallbackChain, YoutubeClientRouting.pinnedClient("ios"))
        assertEquals(YoutubeClientRouting.fallbackChain, YoutubeClientRouting.pinnedClient("IOS"))
        assertEquals(YoutubeClientRouting.fallbackChain, YoutubeClientRouting.pinnedClient("ios_music"))
    }

    @Test
    fun `no sabr only client can ever be pinned`() {
        for (label in YoutubeClientRouting.sabrOnly) {
            val pinned = YoutubeClientRouting.pinnedClient(label)
            assertNotEquals(label, pinned)
            assertFalse(pinned!!.lowercase().contains("ios"))
        }
        // قايمة فيها العميل المحظور مع عميل سليم: بيتشال منها ويسيب السليم.
        assertEquals("web", YoutubeClientRouting.pinnedClient("ios,web"))
        // قايمة كلها محظورة: بترجع للسلسلة الاحتياطية.
        assertEquals(
            YoutubeClientRouting.fallbackChain,
            YoutubeClientRouting.pinnedClient("ios,ios_music"),
        )
    }

    @Test
    fun `a healthy client is pinned as it is`() {
        assertEquals("web", YoutubeClientRouting.pinnedClient("web"))
        assertEquals("android_vr,tv", YoutubeClientRouting.pinnedClient("android_vr,tv"))
        assertNull(YoutubeClientRouting.pinnedClient(""))
        assertNull(YoutubeClientRouting.pinnedClient("   "))
    }

    @Test
    fun `the fallback chain is not sabr only`() {
        for (client in YoutubeClientRouting.fallbackChain.split(',')) {
            assertFalse(YoutubeClientRouting.sabrOnly.contains(client.trim().lowercase()))
        }
    }

    @Test
    fun `the engine retry happens exactly once`() {
        assertTrue(YoutubeClientRouting.shouldRetryOnce(false, "ios", 1))
        assertFalse(YoutubeClientRouting.shouldRetryOnce(true, "ios", 1))
        // مفيش عميل مثبّت: مفيش إعادة محاولة (مفيش حاجة تتغيّر).
        assertFalse(YoutubeClientRouting.shouldRetryOnce(false, "", 1))
        // المحرك نجح: مفيش إعادة محاولة.
        assertFalse(YoutubeClientRouting.shouldRetryOnce(false, "ios", 0))
    }
}
