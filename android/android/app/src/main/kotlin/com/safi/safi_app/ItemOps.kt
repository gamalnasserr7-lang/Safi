package com.safi.safi_app

/// العمليات اللي بتعدّل نفس الملف: القص، إظهار الترجمة جوّه الفيديو، النقل للخزنة،
/// الاسترجاع، المسح، واستخراج الصوت.
///
/// **سبب وجوده:** الحماية كانت على القص لوحده (`activeTrimInputs`)، فكان
/// ممكن تبدأ عملية تانية على نفس الملف وهو بيتقرأ: نقل للخزنة أثناء إظهار الترجمة،
/// أو مسح أثناء استخراج الصوت. النتيجة ملف نصه موجود ونصه راح. السجل هنا
/// واحد لكل العمليات، ومكانه `object` عشان قناة الحذف في `MainActivity`
/// تشوف نفس السجل.
object ItemOps {
    private val active = java.util.concurrent.ConcurrentHashMap<String, String>()

    /// بيسجّل بداية عملية. بيرجّع اسم العملية اللي شغالة لو الملف مشغول،
    /// أو null لو العملية بدأت.
    ///
    /// المفتاح هو المرجع زي ما هو: نفس الفيديو ممكن يوصل مرة كمسار مطلق
    /// ومرة كـcontent://، والقفل لازم يمسك الاتنين. عشان كده بناخد القفل
    /// على المرجعين مع بعض.
    @Synchronized
    fun begin(path: String, op: String): String? {
        // الفحص والحجز خطوة واحدة. قبل كده كان فحص ثم putIfAbsent في حلقة،
        // فاتنين في نفس اللحظة بيشوفوا null ويرجعوا الاتنين null — والقفل
        // اللي اتعمل عشان يمنع التعارض كان بيسمح بيه.
        val keys = keysFor(path)
        val held = keys.firstNotNullOfOrNull { active[it] }
        if (held != null) return held
        for (key in keys) active[key] = op
        return null
    }

    /// المفتاح الأساسي + المفتاح التاني (URI أو مسار) لو اشتقّيناه.
    private fun keysFor(path: String): List<String> {
        if (path.isBlank()) return listOf(path)
        val alias = ItemKeyAlias.aliasFor(path)
        return if (alias == null || alias == path) listOf(path) else listOf(path, alias)
    }

    @Synchronized
    fun end(path: String, op: String) {
        for (key in keysFor(path)) active.remove(key, op)
    }

    /// العملية الشغالة على الملف ده، أو null.
    fun busyWith(path: String): String? = keysFor(path).firstNotNullOfOrNull { active[it] }

    /// كل العمليات الشغالة دلوقتي: مسار ← اسم العملية.
    fun snapshot(): Map<String, String> = active.toMap()
}

/// بيربط المرجعين بنفس الملف: مسار مطلق ↔ content://.
///
/// القفل والفحوص بتشتغل على المرجع اللي وصل من الواجهة، والواجهة بتبعت
/// الاتنين حسب الحالة: الملف اللي نزل لسه مسار، واللي اتفتح من الجاليري
/// بيوصل content://. من غير الربط ده، قص ماسك المسار ومسح جاي بـURI
/// بيعدّوا الاتنين كأنهم ملفين مختلفين.
object ItemKeyAlias {
    /// الملف اللي بيوصل من الـresolver، وبيتسجّل هنا وقت الفتح.
    private val pathToUri = java.util.concurrent.ConcurrentHashMap<String, String>()
    private val uriToPath = java.util.concurrent.ConcurrentHashMap<String, String>()

    fun remember(path: String?, uri: String?) {
        if (path.isNullOrBlank() || uri.isNullOrBlank()) return
        pathToUri[path] = uri
        uriToPath[uri] = path
    }

    fun aliasFor(reference: String): String? {
        if (reference.startsWith("content://")) return uriToPath[reference]
        return pathToUri[reference]
    }
}
