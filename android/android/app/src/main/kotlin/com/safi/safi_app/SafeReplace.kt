package com.safi.safi_app

import java.io.File

/// تبديل ملف بنسخة جديدة من غير ما نعرّض الأصل للضياع.
///
/// اللي كان قبل كده: `video.delete()` وبعدها `temp.renameTo(video)`. لو المسح
/// نجح والـrename فشل (مساحة، صلاحيات، مقاطعة)، الأصل راح والنسخة الجديدة
/// في مكانها المؤقت — يعني المستخدم يخسر الفيديو اللي استنى ينزّله.
///
/// الخطوات هنا:
/// ١. الأصل بيتنقل لاسم احتياطي (rename جوّه نفس المجلد = عملية واحدة).
/// ٢. النسخة الجديدة بتتنقل لمكان الأصل.
/// ٣. لو (٢) فشل: الاحتياطي بيرجع مكانه، ومفيش حاجة بتتمسح.
/// ٤. لو الملف الجديد مش سليم (مش موجود أو حجمه صفر): الاحتياطي بيرجع.
/// ٥. الاحتياطي بيتمسح بس بعد ما الجديد يتأكد إنه موجود وحجمه أكبر من صفر.
///
/// الدوال بتتاخد كباراميترز عشان الاختبار يقدر يحاكي فشل rename ومساحة ممتلئة
/// من غير ما نلمس ديسك حقيقي.
internal object SafeReplace {
    data class Result(
        val ok: Boolean,
        /// الاحتياطي اللي فضل على الديسك (لو الرجوع نفسه فشل). مش بنمسحه أبدًا.
        val keptBackup: File? = null,
        val note: String = "",
    )

    fun replace(
        original: File,
        replacement: File,
        rename: (File, File) -> Boolean = { from, to -> from.renameTo(to) },
        delete: (File) -> Boolean = { it.delete() },
        size: (File) -> Long = { if (it.exists()) it.length() else -1L },
    ): Result {
        val backup = File(original.parentFile, original.name + ".orig")
        if (backup.exists() && !delete(backup)) {
            return Result(false, null, "backup exists and cannot be removed: " + backup.absolutePath)
        }
        if (!rename(original, backup)) {
            return Result(false, null, "could not move original aside")
        }
        if (!rename(replacement, original)) {
            val restored = rename(backup, original)
            return if (restored) {
                Result(false, null, "replacement rename failed; original restored")
            } else {
                Result(false, backup, "replacement rename failed; original kept at " + backup.absolutePath)
            }
        }
        if (size(original) <= 0L) {
            val broken = File(original.parentFile, original.name + ".broken")
            delete(broken)
            val moved = rename(original, broken)
            val restored = rename(backup, original)
            if (!moved || !restored) {
                return Result(false, backup, "bad output; original kept at " + backup.absolutePath)
            }
            delete(broken)
            return Result(false, null, "bad output; original restored")
        }
        delete(backup)
        return Result(true)
    }
}
