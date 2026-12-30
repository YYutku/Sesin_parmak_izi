package com.sesin_parmak_izi.app

import android.accessibilityservice.AccessibilityService
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Handler
import android.os.Looper
import android.view.accessibility.AccessibilityEvent
import io.flutter.plugin.common.EventChannel
import java.util.concurrent.atomic.AtomicBoolean

/**
 * User-enabled accessibility service used only to let Android share microphone
 * input with sesin_parmak_izi while a phone call owns the audio input.
 * It does not inspect or retain window content or accessibility events.
 */
class CallAudioAccessibilityService : AccessibilityService() {
    companion object {
        private const val SAMPLE_RATE = 16_000

        @Volatile
        private var activeService: CallAudioAccessibilityService? = null

        @Volatile
        private var pendingSink: EventChannel.EventSink? = null

        fun attachEventSink(sink: EventChannel.EventSink?) {
            pendingSink = sink
            activeService?.eventSink = sink
        }

        fun startCapture(): Boolean = activeService?.startMicrophoneCapture() ?: false

        fun stopCapture() {
            activeService?.stopMicrophoneCapture()
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val capturing = AtomicBoolean(false)
    @Volatile private var eventSink: EventChannel.EventSink? = null
    private var audioRecord: AudioRecord? = null
    private var captureThread: Thread? = null

    override fun onServiceConnected() {
        super.onServiceConnected()
        activeService = this
        eventSink = pendingSink
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) = Unit

    override fun onInterrupt() = Unit

    override fun onDestroy() {
        stopMicrophoneCapture()
        if (activeService === this) activeService = null
        super.onDestroy()
    }

    private fun startMicrophoneCapture(): Boolean {
        if (capturing.get()) return true

        val minBuffer = AudioRecord.getMinBufferSize(
            SAMPLE_RATE,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
        )
        if (minBuffer <= 0) return false

        val recorder = AudioRecord(
            MediaRecorder.AudioSource.VOICE_RECOGNITION,
            SAMPLE_RATE,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
            maxOf(minBuffer, SAMPLE_RATE / 5),
        )
        if (recorder.state != AudioRecord.STATE_INITIALIZED) {
            recorder.release()
            return false
        }

        try {
            recorder.startRecording()
        } catch (error: Exception) {
            recorder.release()
            throw error
        }
        if (recorder.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
            recorder.release()
            return false
        }

        audioRecord = recorder
        capturing.set(true)
        captureThread = Thread({
            val buffer = ByteArray(3_200)
            while (capturing.get()) {
                val count = try {
                    recorder.read(buffer, 0, buffer.size)
                } catch (_: Exception) {
                    break
                }
                if (count > 0) {
                    val pcm = buffer.copyOf(count)
                    mainHandler.post {
                        if (capturing.get()) eventSink?.success(pcm)
                    }
                }
            }
        }, "sesin_parmak_izi-call-audio").apply {
            isDaemon = true
            start()
        }
        return true
    }

    private fun stopMicrophoneCapture() {
        if (!capturing.getAndSet(false)) return
        val recorder = audioRecord
        audioRecord = null
        try {
            recorder?.stop()
        } catch (_: Exception) {
        }
        try {
            captureThread?.join(500)
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        }
        captureThread = null
        recorder?.release()
    }
}
