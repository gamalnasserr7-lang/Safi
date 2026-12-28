package com.safi.safi_app

import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

/// اختبارات تبديل الملف بأمان: الفيديو الأصلي مايضيعش لو التبديل فشل.
///
/// الدالة بتاخد دوال rename/delete/size كباراميترز، فبنحاكي فشل rename
/// ومساحة ممتلئة من غير ما نلمس ديسك حقيقي.
class SafeReplaceTest {
    private fun temp(name: String, bytes: Int): File {
        val dir = Files.createTempDirectory("safe-replace").toFile()
        val file = File(dir, name)
        file.writeBytes(ByteArray(bytes) { 7 })
        return file
    }

    @Test
    fun `success replaces the original and removes the backup`() {
        val original = temp("video.mp4", 10)
        val replacement = temp("video.mux.mp4", 20)

        val result = SafeReplace.replace(original, replacement)

        assertTrue(result.ok)
        assertTrue(original.exists())
        assertEquals(20L, original.length())
        assertFalse(File(original.parentFile, "video.mp4.orig").exists())
    }

    @Test
    fun `failed rename keeps the original untouched`() {
        val original = temp("clip.mp4", 10)
        val replacement = temp("clip.mux.mp4", 20)
        var calls = 0

        val result = SafeReplace.replace(original, replacement, rename = { from, to ->
            calls++
            if (calls == 2) false else from.renameTo(to)
        })

        assertFalse(result.ok)
        assertTrue(original.exists())
        assertEquals(10L, original.length())
        assertFalse(File(original.parentFile, "clip.mp4.orig").exists())
        assertTrue(replacement.exists())
    }

    @Test
    fun `original that cannot be moved aside stays where it is`() {
        val original = temp("locked.mp4", 10)
        val replacement = temp("locked.mux.mp4", 20)

        val result = SafeReplace.replace(original, replacement, rename = { _, _ -> false })

        assertFalse(result.ok)
        assertTrue(original.exists())
        assertEquals(10L, original.length())
    }

    @Test
    fun `zero sized output restores the original`() {
        val original = temp("zero.mp4", 10)
        val replacement = temp("zero.mux.mp4", 0)

        val result = SafeReplace.replace(original, replacement)

        assertFalse(result.ok)
        assertTrue(original.exists())
        assertEquals(10L, original.length())
    }

    @Test
    fun `failed rollback keeps the backup and reports its path`() {
        val original = temp("keep.mp4", 10)
        val replacement = temp("keep.mux.mp4", 20)
        var calls = 0

        val result = SafeReplace.replace(original, replacement, rename = { from, to ->
            calls++
            when (calls) {
                1 -> from.renameTo(to)
                else -> false
            }
        })

        assertFalse(result.ok)
        val backup = result.keptBackup
        assertNotNull(backup)
        assertTrue(backup!!.exists())
        assertTrue(result.note.contains("original kept at"))
    }
}
