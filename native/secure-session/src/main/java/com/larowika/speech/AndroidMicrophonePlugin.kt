package com.larowika.speech

import android.annotation.SuppressLint
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.UsedByGodot
import java.nio.ByteBuffer

/** Streams microphone PCM to the game in memory. */
class AndroidMicrophonePlugin(godot: Godot) : GodotPlugin(godot) {
    override fun getPluginName() = "AndroidMicrophone"

    private val buffer = ByteBuffer.allocateDirect(8192)
    private var recorder: AudioRecord? = null

    @UsedByGodot
    @Synchronized
    @SuppressLint("MissingPermission") // The game requests RECORD_AUDIO before recording.
    fun startCapture(): Int {
        stopCapture()
        for (rate in intArrayOf(16000, 48000, 44100)) {
            val channels = AudioFormat.CHANNEL_IN_MONO
            val format = AudioFormat.ENCODING_PCM_16BIT
            val minimum = AudioRecord.getMinBufferSize(rate, channels, format)
            if (minimum <= 0) continue

            val input = try {
                AudioRecord(MediaRecorder.AudioSource.VOICE_RECOGNITION, rate, channels, format,
                    maxOf(minimum, buffer.capacity() * 2))
            } catch (_: RuntimeException) {
                continue
            }
            recorder = input
            try {
                if (input.state == AudioRecord.STATE_INITIALIZED) {
                    input.startRecording()
                    if (input.recordingState == AudioRecord.RECORDSTATE_RECORDING) return input.sampleRate
                }
            } catch (_: RuntimeException) {
                // Try another sample rate after releasing this recorder.
            }
            stopCapture()
        }
        return 0
    }

    @UsedByGodot
    @Synchronized
    fun readCapture(maxFrames: Int): ByteArray {
        val input = recorder ?: return byteArrayOf()
        val bytes = maxFrames.coerceIn(0, buffer.capacity() / 2) * 2
        if (bytes == 0) return byteArrayOf()
        buffer.clear()
        val size = try {
            input.read(buffer, bytes, AudioRecord.READ_NON_BLOCKING)
        } catch (_: RuntimeException) {
            AudioRecord.ERROR
        }
        if (size < 0) stopCapture()
        return if (size > 0) ByteArray(size).also { buffer.get(it) } else byteArrayOf()
    }

    @UsedByGodot
    @Synchronized
    fun stopCapture() {
        val input = recorder ?: return
        recorder = null
        try {
            if (input.recordingState == AudioRecord.RECORDSTATE_RECORDING) input.stop()
        } catch (_: IllegalStateException) {
            // The device may have disconnected before stop.
        } finally {
            input.release()
        }
    }
}
