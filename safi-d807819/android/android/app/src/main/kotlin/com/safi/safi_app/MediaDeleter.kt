package com.safi.safi_app

import android.content.ContentUris
import android.content.Context
import android.os.Build
import android.provider.MediaStore
import java.io.File

/// حذف حقيقي للملف من الجهاز، مش إزالة من القائمة بس.
///
/// الملفات اللي التطبيق نفسه بيكتبها (عن طريق MediaStoreSaver) مسموح له
/// يمسحها من الميديا ستور عادي. لو الملف مش موجود، أو النظام رفض الحذف،
/// بترجع رسالة واضحة للواجهة تترجم لكلام عربي.
object MediaDeleter {

    const val DELETED = "deleted"
    const val MISSING = "missing"
    const val DENIED = "denied"
    const val FAILED = "failed"

    fun delete(context: Context, path: String): String {
        if (path.isBlank()) return MISSING
        val file = File(path)
        if (!file.exists()) return MISSING

        // الأول الميديا ستور: عشان الملف يختفي من الجاليري/الموسيقى كمان،
        // مش من التخزين بس.
        try {
            val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL)
            } else {
                MediaStore.Files.getContentUri("external")
            }
            val projection = arrayOf(MediaStore.Files.FileColumns._ID)
            val selection = "${MediaStore.Files.FileColumns.DATA}=?"
            context.contentResolver.query(collection, projection, selection, arrayOf(path), null)
                ?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val id = cursor.getLong(0)
                        val itemUri = ContentUris.withAppendedId(collection, id)
                        val rows = context.contentResolver.delete(itemUri, null, null)
                        if (rows > 0 && !file.exists()) return DELETED
                    }
                }
        } catch (_: SecurityException) {
            return DENIED
        } catch (_: Exception) {
            // بنكمّل على مسح الملف نفسه تحت.
        }

        return try {
            if (file.delete()) DELETED else DENIED
        } catch (_: SecurityException) {
            DENIED
        } catch (_: Exception) {
            FAILED
        }
    }
}
