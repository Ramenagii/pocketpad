package com.justinlorenzo.pocketpad

import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import java.util.Locale

/**
 * Wraps Android's built-in SpeechRecognizer to stream live partial & final
 * voice transcriptions to Flutter for typing over Bluetooth HID.
 */
class VoiceDictationManager(
    private val context: Context,
    private val onEvent: (Map<String, Any?>) -> Unit
) {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
    private var recognizer: SpeechRecognizer? = null
    private var isListening = false
    private var continuousMode = false
    private var noiseCancellationEnabled = true
    private var previousAudioMode: Int? = null

    private fun emit(event: Map<String, Any?>) {
        mainHandler.post { onEvent(event) }
    }

    private fun createIntent(): Intent {
        return Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(
                RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                RecognizerIntent.LANGUAGE_MODEL_FREE_FORM
            )
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, Locale.getDefault().toLanguageTag())
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            if (noiseCancellationEnabled) {
                putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 1200L)
                putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 900L)
            }
        }
    }

    private fun applyAudioNoiseSuppression(enable: Boolean) {
        val am = audioManager ?: return
        try {
            if (enable) {
                if (previousAudioMode == null) {
                    previousAudioMode = am.mode
                }
                // MODE_IN_COMMUNICATION engages hardware voice-DSP noise suppression on Android.
                am.mode = AudioManager.MODE_IN_COMMUNICATION
            } else {
                previousAudioMode?.let { am.mode = it }
                previousAudioMode = null
            }
        } catch (_: Exception) {
        }
    }

    private val listener = object : RecognitionListener {
        override fun onReadyForSpeech(params: Bundle?) {
            emit(mapOf("type" to "state", "listening" to true))
        }

        override fun onBeginningOfSpeech() {}

        override fun onRmsChanged(rmsdB: Float) {
            emit(mapOf("type" to "rms", "value" to rmsdB.toDouble()))
        }

        override fun onBufferReceived(buffer: ByteArray?) {}

        override fun onEndOfSpeech() {}

        override fun onError(error: Int) {
            val recoverable = error == SpeechRecognizer.ERROR_NO_MATCH ||
                error == SpeechRecognizer.ERROR_SPEECH_TIMEOUT
            if (continuousMode && isListening && recoverable) {
                mainHandler.postDelayed({ startRecognizerSession() }, 150)
                return
            }
            isListening = false
            emit(mapOf("type" to "state", "listening" to false))
            emit(mapOf("type" to "error", "code" to error))
        }

        override fun onResults(results: Bundle?) {
            val matches = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
            val text = matches?.firstOrNull().orEmpty()
            if (text.isNotEmpty()) {
                emit(mapOf("type" to "final", "text" to text))
            }
            if (continuousMode && isListening) {
                mainHandler.postDelayed({ startRecognizerSession() }, 120)
            } else {
                isListening = false
                emit(mapOf("type" to "state", "listening" to false))
            }
        }

        override fun onPartialResults(partialResults: Bundle?) {
            val matches = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
            val text = matches?.firstOrNull().orEmpty()
            if (text.isNotEmpty()) {
                emit(mapOf("type" to "partial", "text" to text))
            }
        }

        override fun onEvent(eventType: Int, params: Bundle?) {}
    }

    private fun startRecognizerSession() {
        mainHandler.post {
            if (!isListening) return@post
            if (recognizer == null) {
                recognizer = SpeechRecognizer.createSpeechRecognizer(context).apply {
                    setRecognitionListener(listener)
                }
            }
            try {
                recognizer?.startListening(createIntent())
            } catch (e: Exception) {
                isListening = false
                emit(mapOf("type" to "error", "message" to (e.message ?: "SpeechRecognizer failed")))
                emit(mapOf("type" to "state", "listening" to false))
            }
        }
    }

    fun isAvailable(): Boolean = SpeechRecognizer.isRecognitionAvailable(context)

    fun start(continuous: Boolean = true, noiseCancellation: Boolean = true): Boolean {
        if (!isAvailable()) {
            emit(mapOf("type" to "error", "message" to "Speech recognition not available on device"))
            return false
        }
        continuousMode = continuous
        noiseCancellationEnabled = noiseCancellation
        isListening = true
        if (noiseCancellation) {
            applyAudioNoiseSuppression(true)
        }
        startRecognizerSession()
        return true
    }

    fun stop() {
        continuousMode = false
        isListening = false
        applyAudioNoiseSuppression(false)
        mainHandler.post {
            try {
                // Use cancel() instead of stopListening() so Android does not fire
                // a late duplicate onResults() after the user turned dictation off.
                recognizer?.cancel()
            } catch (_: Exception) {
            }
            emit(mapOf("type" to "state", "listening" to false))
        }
    }

    fun destroy() {
        continuousMode = false
        isListening = false
        applyAudioNoiseSuppression(false)
        mainHandler.post {
            try {
                recognizer?.destroy()
            } catch (_: Exception) {
            }
            recognizer = null
        }
    }
}
