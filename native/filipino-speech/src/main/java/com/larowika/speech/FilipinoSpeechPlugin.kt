package com.larowika.speech

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognitionSupport
import android.speech.RecognitionSupportCallback
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot
import java.util.Locale

/** One short, explicitly requested recording. No audio files, persistence, or transcript logging. */
class FilipinoSpeechPlugin(godot: Godot) : GodotPlugin(godot) {
    private val main = Handler(Looper.getMainLooper())
    private var recognizer: SpeechRecognizer? = null
    private var current = -1
    private var permissionPending = false
    private var permissionRequestId = -1
    private var listening = false
    private var timeout: Runnable? = null

    override fun getPluginName() = "FilipinoSpeech"
    override fun getPluginSignals() = setOf(
        SignalInfo("speech_state", Int::class.javaObjectType, String::class.java),
        SignalInfo("speech_result", Int::class.javaObjectType, String::class.java),
        SignalInfo("speech_error", Int::class.javaObjectType, String::class.java)
    )

    @UsedByGodot
    fun isAvailable(): Boolean = SpeechRecognizer.isRecognitionAvailable(context)

    @UsedByGodot
    fun start(requestId: Int) {
        main.post {
            release()
            current = requestId
            // A cancelled Android permission dialog may still deliver its old callback.
            if (permissionRequestId >= 0) {
                fail(requestId, "busy")
                return@post
            }
            timeout = Runnable { fail(requestId, "timeout") }.also { main.postDelayed(it, 30_000) }
            val host = activity
            if (host == null || !isAvailable()) {
                fail(requestId, "unavailable")
            } else if (host.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                permissionPending = true
                permissionRequestId = requestId
                state(requestId, "permission")
                host.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), PERMISSION_REQUEST)
            } else {
                prepare(requestId)
            }
        }
    }

    @UsedByGodot
    fun stop(requestId: Int) {
        main.post {
            if (current == requestId && listening) {
                listening = false
                state(requestId, "processing")
                try { recognizer?.stopListening() } catch (_: RuntimeException) { fail(requestId, "recognizer") }
            }
        }
    }

    @UsedByGodot
    fun cancel(requestId: Int) {
        main.post { if (current == requestId) release() }
    }

    override fun onMainRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (requestCode != PERMISSION_REQUEST) return
        main.post {
            val awaiting = permissionRequestId
            permissionRequestId = -1
            if (!permissionPending || current < 0 || current != awaiting) return@post
            permissionPending = false
            if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
                prepare(current)
            } else {
                fail(current, "permission")
            }
        }
    }

    private fun prepare(id: Int) {
        if (current != id) return
        state(id, "preparing")
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, "fil-PH")
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, false)
        }
        try {
            val googleApp = android.content.ComponentName("com.google.android.as", "com.google.android.apps.miphone.aiai.app.AiAiSpeechRecognitionService")
            val engine = if (context.packageManager.getServiceInfo(googleApp, 0).enabled)
                SpeechRecognizer.createSpeechRecognizer(context, googleApp)
            else SpeechRecognizer.createSpeechRecognizer(context)
            recognizer = engine
            engine.setRecognitionListener(listener(id))
            if (Build.VERSION.SDK_INT >= 33) {
                engine.checkRecognitionSupport(intent, { task -> main.post(task) }, object : RecognitionSupportCallback {
                    override fun onSupportResult(support: RecognitionSupport) {
                        if (current != id) return
                        val languages = support.installedOnDeviceLanguages + support.onlineLanguages +
                            support.supportedOnDeviceLanguages + support.pendingOnDeviceLanguages
                        val normalized = languages.map { Locale.forLanguageTag(it.replace('_', '-')) }
                        val locale = listOf("fil-PH", "fil", "tl-PH", "tl").firstNotNullOfOrNull { tag ->
                            normalized.firstOrNull { it.toLanguageTag().equals(tag, ignoreCase = true) }
                        } ?: normalized.firstOrNull { it.language in setOf("fil", "tl") }
                        // Provider capability lists can omit languages accepted at runtime.
                        // Google providers may expose the requested Filipino pack under a different
                        // locale. Use an advertised Filipino/Tagalog locale, otherwise try fil-PH.
                        if (locale != null) intent.putExtra(RecognizerIntent.EXTRA_LANGUAGE, locale.toLanguageTag())
                        begin(id, intent)
                    }
                    override fun onError(error: Int) {
                        if (current != id) return
                        if (error == SpeechRecognizer.ERROR_CANNOT_CHECK_SUPPORT) begin(id, intent)
                        else fail(id, "support_check:$error")
                    }
                })
            } else {
                // Older services validate the explicitly requested language at recognition time.
                begin(id, intent)
            }
        } catch (_: SecurityException) {
            fail(id, "permission")
        } catch (_: RuntimeException) {
            fail(id, "recognizer")
        }
    }

    private fun begin(id: Int, intent: Intent) {
        if (current != id) return
        try {
            recognizer?.startListening(intent)
        } catch (_: SecurityException) {
            fail(id, "permission")
        } catch (_: RuntimeException) {
            fail(id, "recognizer")
        }
    }

    private fun listener(id: Int) = object : RecognitionListener {
        override fun onReadyForSpeech(params: Bundle?) {
            if (current != id) return
            listening = true
            state(id, "listening")
        }
        override fun onEndOfSpeech() {
            if (current != id) return
            listening = false
            state(id, "processing")
        }
        override fun onResults(results: Bundle?) {
            if (current != id) return
            val transcript = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.take(4096).orEmpty()
            if (transcript.isBlank()) fail(id, "silence")
            else {
                release()
                emitSignal("speech_result", id, transcript)
            }
        }
        override fun onError(error: Int) { fail(id, "${errorCode(error)}:$error") }
        override fun onBeginningOfSpeech() {}
        override fun onRmsChanged(rmsdB: Float) {}
        override fun onBufferReceived(buffer: ByteArray?) {}
        override fun onPartialResults(partialResults: Bundle?) {}
        override fun onEvent(eventType: Int, params: Bundle?) {}
    }

    private fun state(id: Int, value: String) {
        if (current == id) emitSignal("speech_state", id, value)
    }

    private fun fail(id: Int, code: String) {
        if (current != id) return
        release()
        emitSignal("speech_error", id, code)
    }

    private fun release() {
        // Invalidate first: cancel/destroy may themselves cause callbacks.
        current = -1
        listening = false
        permissionPending = false
        timeout?.let { main.removeCallbacks(it) }
        timeout = null
        val engine = recognizer
        recognizer = null
        try { engine?.cancel() } catch (_: RuntimeException) { }
        try { engine?.destroy() } catch (_: RuntimeException) { }
    }

    // Android may pause the Godot activity while its recognition service acquires the
    // microphone. Keep the explicitly requested session alive; cancel on stop/destroy.
    // Android can stop the host Activity while switching focus to system recognition.\n    // Explicit cancellation, the request timeout, and Activity destruction still release it.
    override fun onMainDestroy() { release() }

    private fun errorCode(error: Int): String = when (error) {
        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "permission"
        SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED -> "unsupported_language"
        SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE -> "language_unavailable"
        SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_NETWORK_TIMEOUT, SpeechRecognizer.ERROR_SERVER,
        SpeechRecognizer.ERROR_SERVER_DISCONNECTED -> "network"
        SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "silence"
        SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> "busy"
        SpeechRecognizer.ERROR_CLIENT -> "recognizer"
        SpeechRecognizer.ERROR_AUDIO -> "audio"
        SpeechRecognizer.ERROR_TOO_MANY_REQUESTS -> "busy"
        else -> "recognizer"
    }

    companion object { private const val PERMISSION_REQUEST = 5701 }
}
