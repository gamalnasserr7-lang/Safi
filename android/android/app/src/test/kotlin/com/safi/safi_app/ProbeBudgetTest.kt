package com.safi.safi_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ProbeBudgetTest {
    @Test
    fun `first attempt never exceeds the total budget`() {
        assertEquals(ProbeBudget.FIRST_MS, ProbeBudget.firstBudget())
        assertEquals(15_000L, ProbeBudget.firstBudget(totalMs = 15_000L))
    }

    @Test
    fun `fallback is capped by what is left of the total`() {
        assertEquals(ProbeBudget.FALLBACK_MS, ProbeBudget.fallbackBudget(elapsedMs = 5_000L))
        assertEquals(4_000L, ProbeBudget.fallbackBudget(elapsedMs = 24_000L))
        assertEquals(0L, ProbeBudget.fallbackBudget(elapsedMs = 30_000L))
    }

    @Test
    fun `a slow failure still gets a second attempt while budget remains`() {
        // ١٦ ثانية فشل + ١٢ ثانية باقية: المحاولة التانية ليها معنى.
        assertTrue(ProbeBudget.shouldRetry(failed = true, elapsedMs = ProbeBudget.FIRST_MS))
        assertTrue(ProbeBudget.shouldRetry(failed = true, elapsedMs = 3_000L))
        // قرب السقف: مفيش وقت مفيد، مفيش محاولة.
        assertFalse(ProbeBudget.shouldRetry(failed = true, elapsedMs = 25_000L))
    }

    @Test
    fun `success never retries and exhausted budget never retries`() {
        assertFalse(ProbeBudget.shouldRetry(failed = false, elapsedMs = 1_000L))
        assertFalse(ProbeBudget.shouldRetry(failed = true, elapsedMs = 1_000L, totalMs = 1_000L))
    }

    @Test
    fun `total budget fits inside the sheet timer`() {
        assertTrue(ProbeBudget.fitsInSheet())
        assertFalse(ProbeBudget.fitsInSheet(totalMs = 50_000L))
    }
}
