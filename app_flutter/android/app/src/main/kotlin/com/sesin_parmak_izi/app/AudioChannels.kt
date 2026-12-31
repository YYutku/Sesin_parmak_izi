package com.sesin_parmak_izi.app

import android.accessibilityservice.AccessibilityServiceInfo
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.provider.Settings
import android.view.accessibility.AccessibilityManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/** Channels belong to the application engine, so they survive activity removal. */
object AudioChannels {
    private const val CHANNEL = "sesin_parmak_izi/call_audio_accessibility"
    private const val AUDIO_EVENTS = "sesin_parmak_izi/call_audio_accessibility/audio"

    fun install(context: Context, engine: FlutterEngine) {
        val app = context.applicationContext
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isEnabled" -> result.success(isEnabled(app))
                    "openSettings" -> {
                        try {
                            app.startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("SETTINGS_FAILED", e.message, null)
                        }
                    }
                    "startAudioCapture" -> {
                        try {
                            if (CallAudioAccessibilityService.startCapture()) result.success(null)
                            else result.error("CALL_AUDIO_UNAVAILABLE", "Mikrofon akışı başlatılamadı.", null)
                        } catch (e: Exception) {
                            result.error("CALL_AUDIO_START_FAILED", e.message, null)
                        }
                    }
                    "stopAudioCapture" -> {
                        CallAudioAccessibilityService.stopCapture()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        EventChannel(engine.dartExecutor.binaryMessenger, AUDIO_EVENTS)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    CallAudioAccessibilityService.attachEventSink(events)
                }
                override fun onCancel(arguments: Any?) {
                    CallAudioAccessibilityService.attachEventSink(null)
                }
            })
    }

    private fun isEnabled(context: Context): Boolean {
        val expected = ComponentName(context, CallAudioAccessibilityService::class.java)
        fun matches(component: ComponentName?): Boolean {
            if (component == null || component.packageName != expected.packageName) return false
            val name = if (component.className.startsWith("."))
                component.packageName + component.className else component.className
            return name == expected.className
        }
        val configured = Settings.Secure.getString(context.contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES).orEmpty()
        if (configured.split(':').any { matches(ComponentName.unflattenFromString(it)) }) return true
        val manager = context.getSystemService(Context.ACCESSIBILITY_SERVICE) as AccessibilityManager
        return manager.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)
            .any { matches(ComponentName(it.resolveInfo.serviceInfo.packageName, it.resolveInfo.serviceInfo.name)) }
    }
}
