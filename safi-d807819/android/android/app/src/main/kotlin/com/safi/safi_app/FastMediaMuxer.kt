package com.safi.safi_app

import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import java.io.File
import java.nio.ByteBuffer

/// دمج الصورة مع الصوت في ملف mp4 من غير إعادة ترميز، بمكوّنات أندرويد نفسها.
///
/// ليه مش ffmpeg: المكتبة بتفك أرشيف على أندرويد ١٠+ مافيهوش ملف ffmpeg
/// تنفيذي خالص (usr/bin فاضي)، والملف الوحيد الموجود libffmpeg.so في مجلد
/// مكتبات التطبيق، ومش بيتشغّل كعملية عادية على كل الأجهزة.
///
/// MediaMuxer بياخد تراك الصورة وتراك الصوت من الملفين زي ما هما وينسخهم في
/// حاوية واحدة. مفيش فك ولا ترميز، فالوقت ثواني مش دقايق، والجودة زي ما هي.
object FastMediaMuxer {

    /// بيرجّع true لو الملف اتعمل وبقى فيه بيانات.
    ///
    /// [isStopped] بيتسأل بين كل عيّنة، عشان الإلغاء يوقف النسخ فورًا.
    /// [onError] بياخد سبب أي فشل، عشان يبان في التقرير بدل ما يتبلع في صمت.
    fun muxMp4(
        video: File,
        audio: File,
        out: File,
        isStopped: () -> Boolean = { false },
        onError: (String) -> Unit = {},
    ): Boolean {
        if (!video.isFile || video.length() <= 0L) {
            onError("video missing or empty")
            return false
        }
        if (!audio.isFile || audio.length() <= 0L) {
            onError("audio missing or empty")
            return false
        }
        if (out.exists()) out.delete()
        val videoExtractor = MediaExtractor()
        val audioExtractor = MediaExtractor()
        var muxer: MediaMuxer? = null
        var started = false
        var succeeded = false
        try {
            videoExtractor.setDataSource(video.absolutePath)
            audioExtractor.setDataSource(audio.absolutePath)
            val videoTrack = firstTrack(videoExtractor, "video/")
            val audioTrack = firstTrack(audioExtractor, "audio/")
            if (videoTrack < 0 || audioTrack < 0) {
                onError("no track: video=" + videoTrack + " audio=" + audioTrack)
                return false
            }
            val videoFormat = videoExtractor.getTrackFormat(videoTrack)
            val audioFormat = audioExtractor.getTrackFormat(audioTrack)
            muxer = MediaMuxer(out.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            val outVideo = muxer.addTrack(videoFormat)
            val outAudio = muxer.addTrack(audioFormat)
            // الفيديوهات الرأسية (Shorts) بتشيل الدوران في التراك نفسه، ومن غير
            // نقله للحاوية الملف بيطلع مايل.
            if (videoFormat.containsKey(MediaFormat.KEY_ROTATION)) {
                try {
                    muxer.setOrientationHint(videoFormat.getInteger(MediaFormat.KEY_ROTATION))
                } catch (t: Throwable) {
                    // مش أساسي.
                }
            }
            muxer.start()
            started = true
            val completed = interleave(
                videoExtractor, videoTrack, outVideo,
                audioExtractor, audioTrack, outAudio,
                muxer, isStopped,
            )
            if (!completed) {
                onError("stopped")
                return false
            }
            muxer.stop()
            started = false
            muxer.release()
            muxer = null
            succeeded = out.isFile && out.length() > 0L
            if (!succeeded) onError("empty output")
            return succeeded
        } catch (t: Throwable) {
            onError(t.javaClass.simpleName + ": " + (t.message ?: ""))
            return false
        } finally {
            if (started) {
                try {
                    muxer?.stop()
                } catch (t: Throwable) {
                    // لو وقف من غير بيانات بيرمي، وده مش مشكلة.
                }
            }
            try {
                muxer?.release()
            } catch (t: Throwable) {
                // خلاص.
            }
            try {
                videoExtractor.release()
            } catch (t: Throwable) {
                // خلاص.
            }
            try {
                audioExtractor.release()
            } catch (t: Throwable) {
                // خلاص.
            }
            // ملف ناقص بيفضل ياكل مساحة لو مااتمسحش، حتى لو فيه بيانات.
            if (!succeeded) {
                try {
                    out.delete()
                } catch (t: Throwable) {
                    // خلاص.
                }
            }
        }
    }

    private fun firstTrack(extractor: MediaExtractor, prefix: String): Int {
        for (index in 0 until extractor.trackCount) {
            val mime = try {
                extractor.getTrackFormat(index).getString(MediaFormat.KEY_MIME)
            } catch (t: Throwable) {
                null
            }
            if (mime != null && mime.startsWith(prefix)) return index
        }
        return -1
    }

    /// نسخ التراكين بالتناوب حسب التوقيت. نسخ الفيديو كله وبعده الصوت كله
    /// بيخلي MPEG4Writer يلف الملف في الآخر، وده اللي بيخلي الدمج بطيء على
    /// الملفات الكبيرة.
    private fun interleave(
        videoExtractor: MediaExtractor,
        videoTrack: Int,
        outVideo: Int,
        audioExtractor: MediaExtractor,
        audioTrack: Int,
        outAudio: Int,
        muxer: MediaMuxer,
        isStopped: () -> Boolean,
    ): Boolean {
        videoExtractor.selectTrack(videoTrack)
        audioExtractor.selectTrack(audioTrack)
        val videoBuffer = allocate(videoExtractor.getTrackFormat(videoTrack))
        val audioBuffer = allocate(audioExtractor.getTrackFormat(audioTrack))
        val videoInfo = MediaCodec.BufferInfo()
        val audioInfo = MediaCodec.BufferInfo()
        var hasVideo = readSample(videoExtractor, videoBuffer, videoInfo)
        var hasAudio = readSample(audioExtractor, audioBuffer, audioInfo)
        // MediaMuxer بيرمي استثناء لو طابع زمني رجع لورا. الملفات اللي
        // يوتيوب بيرجّعها أحيانًا فيها تواريخ مش متزايدة (خصوصًا أول حزمة
        // في الصوت)، فالكتابة كانت بتفشل والملف كله يضيع. بنتجاهل الحزمة
        // اللي وقتها مش أكبر من آخر وقت مكتوب على نفس التراك.
        var lastVideoUs = -1L
        var lastAudioUs = -1L
        try {
            while (hasVideo || hasAudio) {
                if (isStopped()) return false
                val takeVideo = hasVideo &&
                    (!hasAudio || videoInfo.presentationTimeUs <= audioInfo.presentationTimeUs)
                if (takeVideo) {
                    if (videoInfo.presentationTimeUs > lastVideoUs) {
                        muxer.writeSampleData(outVideo, videoBuffer, videoInfo)
                        lastVideoUs = videoInfo.presentationTimeUs
                    }
                    hasVideo = videoExtractor.advance() &&
                        readSample(videoExtractor, videoBuffer, videoInfo)
                } else {
                    if (audioInfo.presentationTimeUs > lastAudioUs) {
                        muxer.writeSampleData(outAudio, audioBuffer, audioInfo)
                        lastAudioUs = audioInfo.presentationTimeUs
                    }
                    hasAudio = audioExtractor.advance() &&
                        readSample(audioExtractor, audioBuffer, audioInfo)
                }
            }
            return true
        } finally {
            try {
                videoExtractor.unselectTrack(videoTrack)
            } catch (t: Throwable) {
                // خلاص.
            }
            try {
                audioExtractor.unselectTrack(audioTrack)
            } catch (t: Throwable) {
                // خلاص.
            }
        }
    }

    private fun allocate(format: MediaFormat): ByteBuffer {
        val declared = if (format.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
            format.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE)
        } else {
            0
        }
        return ByteBuffer.allocateDirect(declared.coerceIn(2 * 1024 * 1024, 8 * 1024 * 1024))
    }

    private fun readSample(
        extractor: MediaExtractor,
        buffer: ByteBuffer,
        info: MediaCodec.BufferInfo,
    ): Boolean {
        buffer.clear()
        val read = extractor.readSampleData(buffer, 0)
        if (read < 0) return false
        val time = extractor.sampleTime
        if (time < 0L) return false
        info.offset = 0
        info.size = read
        info.presentationTimeUs = time
        info.flags = if (extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC != 0) {
            MediaCodec.BUFFER_FLAG_KEY_FRAME
        } else {
            0
        }
        return true
    }
}
