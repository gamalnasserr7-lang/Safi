package com.safi.safi_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

/// دفتر المقاطع: أساس استكمال المسار السريع. الاختبار على المنطق الصافي
/// (ملفات على القرص، من غير أندرويد ولا شبكة).
class ChunkLedgerTest {
    @get:Rule
    val tmp = TemporaryFolder()

    private fun data(): File = File(tmp.root, "fast.video")

    @Test
    fun `المقاطع المعلّمة بتفضل معلّمة بعد إعادة التحميل`() {
        val first = ChunkLedger.forFile(data(), chunkSize = 100, total = 250)
        first.markDone(0)
        first.markDone(2)

        val second = ChunkLedger.forFile(data(), chunkSize = 100, total = 250)
        assertTrue(second.isDone(0))
        assertFalse(second.isDone(1))
        assertTrue(second.isDone(2))
        // ١٠٠ + ٥٠ (المقطع الأخير أقصر): البايتات دي مش هتتنزّل تاني.
        assertEquals(150L, second.doneBytes())
    }

    @Test
    fun `حجم كلي مختلف بيلغي الدفتر`() {
        ChunkLedger.forFile(data(), chunkSize = 100, total = 250).markDone(0)
        // نفس الاسم بحجم تاني = ملف تاني: ممنوع نبني على أرقامه.
        val other = ChunkLedger.forFile(data(), chunkSize = 100, total = 400)
        assertFalse(other.isDone(0))
        assertEquals(0L, other.doneBytes())
    }

    @Test
    fun `حجم مقطع مختلف بيلغي الدفتر`() {
        ChunkLedger.forFile(data(), chunkSize = 100, total = 250).markDone(1)
        val other = ChunkLedger.forFile(data(), chunkSize = 64, total = 250)
        assertFalse(other.isDone(1))
    }

    @Test
    fun `دفتر بايظ مايكسرش التنزيل`() {
        val sidecar = File(tmp.root, "fast.video.chunks")
        sidecar.writeText("مش دفتر خالص\nxxx\n")
        val ledger = ChunkLedger.forFile(data(), chunkSize = 100, total = 250)
        assertFalse(ledger.isDone(0))
        assertEquals(0L, ledger.doneBytes())
    }

    @Test
    fun `الخلاص بيمسح الدفتر`() {
        val file = data()
        val ledger = ChunkLedger.forFile(file, chunkSize = 100, total = 250)
        ledger.markDone(0)
        val sidecar = File(tmp.root, "fast.video.chunks")
        assertTrue(sidecar.isFile)
        ledger.clear()
        assertFalse(sidecar.isFile)
    }

    @Test
    fun `عدد المقاطع بيتحسب صح`() {
        assertEquals(1, ChunkLedger.forFile(data(), chunkSize = 100, total = 100).chunkCount())
        assertEquals(3, ChunkLedger.forFile(data(), chunkSize = 100, total = 201).chunkCount())
        assertEquals(1, ChunkLedger.forFile(data(), chunkSize = 100, total = 0).chunkCount())
    }
}
