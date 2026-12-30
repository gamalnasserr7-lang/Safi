# قواعد الحفظ لما R8 يتشغّل يوم من الأيام. دلوقتي isMinifyEnabled = false،
# فالسطور دي مش شغّالة فعليًا — موجودة عشان التشغيل مايكسرش حاجة بصمت.
#
# media3/ExoPlayer: المصانع بتتحمّل بالاسم.
-keep class androidx.media3.exoplayer.dash.** { *; }
-keep class androidx.media3.exoplayer.source.** { *; }
-keep class androidx.media3.exoplayer.hls.** { *; }
-keep class androidx.media3.datasource.** { *; }
-keep class androidx.media3.common.** { *; }
-keepclassmembers class * implements androidx.media3.exoplayer.source.MediaSource$Factory { *; }
-keepclassmembers class * implements androidx.media3.datasource.DataSource$Factory { *; }
-dontwarn androidx.media3.**

# yt-dlp / Python: بتنادي كلاساتها بالاسم من JNI.
-keep class com.yausername.** { *; }
-dontwarn com.yausername.**

# الإضافة ومساعدات التخزين: بتنادي من قناة Flutter بالاسم.
-keep class com.safi.safi_app.YtdlpPlugin { *; }
-keep class com.safi.safi_app.MediaStoreSaver { *; }
-keep class com.safi.safi_app.MediaDeleter { *; }
-keep class com.safi.safi_app.PlayTraceNative { *; }
