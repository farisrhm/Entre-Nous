package fr.jusquanous.jusqua_nous

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.media.*
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer
import java.util.concurrent.Executors

/** Serial bounded-memory H.264/AAC encoding; private images never leave the device. */
class MemoryFilmPlugin(private val activity: Activity, messenger: BinaryMessenger) {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, "jusqua_nous/memory_film")
    private var codec: MediaCodec? = null
    private var muxer: MediaMuxer? = null
    private var track = -1
    private var started = false
    private var output: File? = null
    private var nextFrame = 0
    private val width = 720
    private val height = 1280
    private val fps = 24
    private var pendingSave: Pair<File, MethodChannel.Result>? = null

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method == "save" && Build.VERSION.SDK_INT < 29) {
                if (pendingSave != null) { result.error("busy", "Enregistrement en cours", null); return@setMethodCallHandler }
                val file = File(call.argument<String>("path") ?: "")
                if (!file.isFile) { result.error("file", "Film indisponible", null); return@setMethodCallHandler }
                pendingSave = Pair(file, result)
                try {
                    activity.startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE); type = "video/mp4"; putExtra(Intent.EXTRA_TITLE, "Notre film.mp4")
                    }, 9481)
                } catch (_: Exception) { pendingSave = null; result.error("save", "Enregistrement indisponible", null) }
                return@setMethodCallHandler
            }
            if (call.method == "start") activity.window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            worker.execute {
                try {
                    val answer: Any? = when (call.method) {
                        "start" -> { check(call.argument<Int>("width") == width && call.argument<Int>("height") == height && call.argument<Int>("fps") == fps); start(File(call.argument<String>("path")!!)); null }
                        "frame" -> { frame(call.argument<ByteArray>("rgba")!!, call.argument<Int>("index")!!); null }
                        "finish" -> { finish(call.argument<String>("audio"), call.argument<Int>("frames")!!); null }
                        "cancel" -> { reset(true); null }
                        "save" -> save(File(call.argument<String>("path")!!))
                        else -> { main.post { result.notImplemented() }; return@execute }
                    }
                    main.post {
                        if (call.method == "finish" || call.method == "cancel") activity.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        result.success(answer)
                    }
                } catch (_: Exception) {
                    if (call.method != "save") reset(true)
                    main.post { activity.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON); result.error("film", "La création ou l’enregistrement du film a échoué.", null) }
                }
            }
        }
    }
    fun activityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != 9481) return false
        val pending = pendingSave ?: return true
        pendingSave = null
        if (resultCode != Activity.RESULT_OK || data?.data == null) { pending.second.success(false); return true }
        worker.execute {
            try {
                activity.contentResolver.openOutputStream(data.data!!)?.use { out -> pending.first.inputStream().use { it.copyTo(out) } } ?: error("Destination unavailable")
                main.post { pending.second.success(true) }
            } catch (_: Exception) { main.post { pending.second.error("save", "Enregistrement impossible", null) } }
        }
        return true
    }
    private fun start(file: File) {
        check(codec == null)
        output = file; nextFrame = 0; track = -1; started = false
        val format = MediaFormat.createVideoFormat("video/avc", width, height).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible)
            setInteger(MediaFormat.KEY_COLOR_STANDARD, MediaFormat.COLOR_STANDARD_BT601_NTSC)
            setInteger(MediaFormat.KEY_COLOR_RANGE, MediaFormat.COLOR_RANGE_LIMITED)
            setInteger(MediaFormat.KEY_COLOR_TRANSFER, MediaFormat.COLOR_TRANSFER_SDR_VIDEO)
            setInteger(MediaFormat.KEY_BIT_RATE, 5_000_000); setInteger(MediaFormat.KEY_FRAME_RATE, fps); setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 2)
        }
        codec = MediaCodec.createEncoderByType("video/avc").also { it.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE); it.start() }
        muxer = MediaMuxer(file.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
    }
    private fun frame(rgba: ByteArray, index: Int) {
        check(index == nextFrame && rgba.size == width * height * 4)
        val encoder = codec!!
        val deadline = System.nanoTime() + 10_000_000_000L
        var slot = encoder.dequeueInputBuffer(10_000)
        while (slot < 0) { drain(false); check(System.nanoTime() < deadline); slot = encoder.dequeueInputBuffer(10_000) }
        val image = encoder.getInputImage(slot) ?: error("YUV input unavailable")
        val planes = image.planes
        fun put(plane: Int, x: Int, y: Int, value: Int) {
            val p = planes[plane]
            p.buffer.put(p.buffer.position() + y * p.rowStride + x * p.pixelStride, value.coerceIn(0, 255).toByte())
        }
        for (y in 0 until height) for (x in 0 until width) {
            val i = (y * width + x) * 4
            val r = rgba[i].toInt() and 255; val g = rgba[i + 1].toInt() and 255; val b = rgba[i + 2].toInt() and 255
            put(0, x, y, ((66 * r + 129 * g + 25 * b + 128) shr 8) + 16)
            if (x % 2 == 0 && y % 2 == 0) {
                put(1, x / 2, y / 2, ((-38 * r - 74 * g + 112 * b + 128) shr 8) + 128)
                put(2, x / 2, y / 2, ((112 * r - 94 * g - 18 * b + 128) shr 8) + 128)
            }
        }
        encoder.queueInputBuffer(slot, 0, width * height * 3 / 2, index * 1_000_000L / fps, 0)
        nextFrame++
        drain(false)
    }
    private fun drain(eos: Boolean) {
        val encoder = codec!!; val info = MediaCodec.BufferInfo()
        val deadline = System.nanoTime() + 15_000_000_000L
        while (true) {
            val slot = encoder.dequeueOutputBuffer(info, if (eos) 10_000 else 0)
            if (slot == MediaCodec.INFO_TRY_AGAIN_LATER) { if (!eos) return; check(System.nanoTime() < deadline); continue }
            if (slot == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) { check(!started); track = muxer!!.addTrack(encoder.outputFormat); muxer!!.start(); started = true; continue }
            if (slot >= 0) {
                val buffer = encoder.getOutputBuffer(slot)!!
                if (info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                    check(started); buffer.position(info.offset); buffer.limit(info.offset + info.size); muxer!!.writeSampleData(track, buffer, info)
                }
                val end = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                encoder.releaseOutputBuffer(slot, false)
                if (end) return
            }
        }
    }
    private fun finish(audio: String?, frames: Int) {
        check(frames == nextFrame && frames > 0)
        val encoder = codec!!
        val deadline = System.nanoTime() + 10_000_000_000L
        var slot = encoder.dequeueInputBuffer(10_000)
        while (slot < 0) { drain(false); check(System.nanoTime() < deadline); slot = encoder.dequeueInputBuffer(10_000) }
        encoder.queueInputBuffer(slot, 0, 0, frames * 1_000_000L / fps, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
        drain(true)
        encoder.stop(); encoder.release(); codec = null
        muxer!!.stop(); muxer!!.release(); muxer = null
        val movie = output!!
        if (audio != null) {
            val sound = File(movie.parentFile, "sound.m4a")
            encodeAudio(File(audio), sound)
            val mixed = File(movie.parentFile, "mixed.mp4")
            mux(movie, sound, mixed)
            check(movie.delete()); check(mixed.renameTo(movie)); sound.delete()
        }
        output = null; started = false
    }
    private fun encodeAudio(wav: File, out: File) {
        val encoder = MediaCodec.createEncoderByType("audio/mp4a-latm")
        val mux = MediaMuxer(out.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        var muxStarted = false
        try {
            encoder.configure(MediaFormat.createAudioFormat("audio/mp4a-latm", 22050, 1).apply {
                setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC); setInteger(MediaFormat.KEY_BIT_RATE, 64000); setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 8192)
            }, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            encoder.start()
            var trackId = -1; var inputDone = false; var outputDone = false; var bytes = 0L
            val info = MediaCodec.BufferInfo(); val deadline = System.nanoTime() + 60_000_000_000L
            wav.inputStream().use { stream ->
                check(stream.skip(44) == 44L)
                while (!outputDone) {
                    check(System.nanoTime() < deadline)
                    if (!inputDone) {
                        val slot = encoder.dequeueInputBuffer(10_000)
                        if (slot >= 0) {
                            val buffer = encoder.getInputBuffer(slot)!!; buffer.clear()
                            val chunk = ByteArray(minOf(buffer.remaining(), 8192)); val count = stream.read(chunk)
                            if (count < 0) { encoder.queueInputBuffer(slot, 0, 0, bytes / 2 * 1_000_000 / 22050, MediaCodec.BUFFER_FLAG_END_OF_STREAM); inputDone = true }
                            else { buffer.put(chunk, 0, count); encoder.queueInputBuffer(slot, 0, count, bytes / 2 * 1_000_000 / 22050, 0); bytes += count }
                        }
                    }
                    val slot = encoder.dequeueOutputBuffer(info, 10_000)
                    if (slot == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) { trackId = mux.addTrack(encoder.outputFormat); mux.start(); muxStarted = true }
                    if (slot >= 0) {
                        val buffer = encoder.getOutputBuffer(slot)!!
                        if (info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) { buffer.position(info.offset); buffer.limit(info.offset + info.size); mux.writeSampleData(trackId, buffer, info) }
                        outputDone = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                        encoder.releaseOutputBuffer(slot, false)
                    }
                }
            }
        } finally { runCatching { encoder.stop() }; encoder.release(); if (muxStarted) runCatching { mux.stop() }; mux.release() }
    }
    private fun mux(video: File, audio: File, out: File) {
        val movie = MediaExtractor(); val sound = MediaExtractor(); val mux = MediaMuxer(out.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        var muxStarted = false
        try {
            movie.setDataSource(video.path); sound.setDataSource(audio.path)
            val videoTrack = mux.addTrack(movie.getTrackFormat(0)); val audioTrack = mux.addTrack(sound.getTrackFormat(0)); mux.start(); muxStarted = true
            val buffer = ByteBuffer.allocate(4 * 1024 * 1024); val info = MediaCodec.BufferInfo()
            for ((extractor, target) in listOf(Pair(movie, videoTrack), Pair(sound, audioTrack))) {
                extractor.selectTrack(0)
                while (true) {
                    buffer.clear(); val size = extractor.readSampleData(buffer, 0); if (size < 0) break
                    info.set(0, size, extractor.sampleTime, extractor.sampleFlags)
                    mux.writeSampleData(target, buffer, info); extractor.advance()
                }
            }
        } finally { movie.release(); sound.release(); if (muxStarted) runCatching { mux.stop() }; mux.release() }
    }
    private fun save(file: File): Boolean {
        check(file.isFile && Build.VERSION.SDK_INT >= 29)
        val resolver = activity.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, "Notre film ${System.currentTimeMillis()}.mp4")
            put(MediaStore.Video.Media.MIME_TYPE, "video/mp4"); put(MediaStore.Video.Media.RELATIVE_PATH, "Movies/JusquaNous"); put(MediaStore.Video.Media.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values) ?: error("MediaStore unavailable")
        try {
            resolver.openOutputStream(uri)?.use { out -> file.inputStream().use { it.copyTo(out) } } ?: error("MediaStore unavailable")
            values.clear(); values.put(MediaStore.Video.Media.IS_PENDING, 0); resolver.update(uri, values, null, null)
            return true
        } catch (e: Exception) { resolver.delete(uri, null, null); throw e }
    }
    private fun reset(remove: Boolean) {
        runCatching { codec?.stop() }; runCatching { codec?.release() }; codec = null
        if (started) runCatching { muxer?.stop() }; runCatching { muxer?.release() }; muxer = null; started = false
        if (remove) output?.delete(); output = null
    }
    fun close() { channel.setMethodCallHandler(null); worker.execute { reset(true) }; worker.shutdown() }
}
