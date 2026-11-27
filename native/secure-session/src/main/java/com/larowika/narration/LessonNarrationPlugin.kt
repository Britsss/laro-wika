package com.larowika.narration

import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot

/** Speaks lesson text using the default engine's installed, embedded Filipino voices. */
class LessonNarrationPlugin(godot: Godot) : GodotPlugin(godot) {
    private val main = Handler(Looper.getMainLooper())
    private val lock = Any()
    private var engine: TextToSpeech? = null
    private var initialized = false
    private var requestId = 0
    private var pendingText = ""

    override fun getPluginName() = "LessonNarration"

    override fun getPluginSignals() = setOf(SignalInfo("playback_event", Int::class.javaObjectType, String::class.java))

    @UsedByGodot
    fun speak(id: Int, text: String) {
        synchronized(lock) {
            requestId = id
            pendingText = text
        }
        main.post {
            synchronized(lock) {
                if (id == requestId && pendingText.isNotEmpty()) {
                    when {
                        initialized -> speakPending()
                        engine == null -> initialize()
                    }
                }
            }
        }
    }

    @UsedByGodot
    fun stop() {
        synchronized(lock) {
            requestId = 0
            pendingText = ""
            engine?.stop()
        }
    }

    override fun onMainDestroy() {
        synchronized(lock) {
            requestId = 0
            pendingText = ""
            releaseEngine()
        }
    }

    private fun initialize() {
        engine = TextToSpeech(context) { status ->
            main.post {
                synchronized(lock) {
                    val current = engine ?: return@synchronized
                    if (status == TextToSpeech.SUCCESS &&
                        current.setOnUtteranceProgressListener(progress) == TextToSpeech.SUCCESS
                    ) {
                        initialized = true
                        if (requestId != 0) speakPending()
                    } else {
                        val id = requestId
                        releaseEngine()
                        dispatch(id, "unavailable")
                    }
                }
            }
        }
    }

    private fun speakPending() {
        val current = engine ?: return
        val id = requestId
        val text = pendingText
        pendingText = ""
        val voice = current.voices.orEmpty()
            .filter { it.locale.language in setOf("fil", "tl", "tgl") &&
                !it.isNetworkConnectionRequired &&
                TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in it.features.orEmpty() }
            .sortedWith(compareByDescending<android.speech.tts.Voice> { it.locale.toLanguageTag().equals("fil-PH", true) }
                .thenByDescending { it.quality }.thenBy { it.name })
            .firstOrNull()
        when {
            voice == null -> {
                releaseEngine()
                dispatch(id, "unavailable")
            }
            current.setVoice(voice) != TextToSpeech.SUCCESS || current.voice != voice ->
                dispatch(id, "unavailable")
            text.length > TextToSpeech.getMaxSpeechInputLength() ||
                current.speak(text, TextToSpeech.QUEUE_FLUSH, null, id.toString()) != TextToSpeech.SUCCESS ->
                dispatch(id, "failed")
        }
    }

    private fun releaseEngine() {
        engine?.shutdown()
        engine = null
        initialized = false
    }

    private val progress = object : UtteranceProgressListener() {
        override fun onStart(id: String) = postEvent(id, "started")
        override fun onDone(id: String) = postEvent(id, "finished")
        override fun onStop(id: String, interrupted: Boolean) = postEvent(id, "failed")
        @Deprecated("Required for engines using the original callback")
        override fun onError(id: String) = postEvent(id, "failed")
        override fun onError(id: String, code: Int) =
            postEvent(id, if (code == TextToSpeech.ERROR_NOT_INSTALLED_YET) "unavailable" else "failed")

        private fun postEvent(id: String, event: String) {
            val value = id.toIntOrNull() ?: return
            main.post {
                synchronized(lock) { dispatch(value, event) }
            }
        }
    }

    private fun dispatch(id: Int, event: String) {
        if (id == 0 || id != requestId) return
        if (event != "started") {
            requestId = 0
            pendingText = ""
        }
        emitSignal("playback_event", id, event)
    }
}
