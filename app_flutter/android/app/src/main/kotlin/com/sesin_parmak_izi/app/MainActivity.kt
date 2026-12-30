package com.sesin_parmak_izi.app

import android.accessibilityservice.AccessibilityServiceInfo
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.provider.Settings
import android.view.accessibility.AccessibilityManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "sesin_parmak_izi/call_audio_accessibility"
        private const val AUDIO_EVENTS = "sesin_parmak_izi/call_audio_accessibility/audio"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isEnabled" -> result.success(isCallAudioAccessibilityEnabled())
                    "openSettings" -> {
                        startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                        result.success(null)
                    }
                    "startAudioCapture" -> {
                        try {
                            if (CallAudioAccessibilityService.startCapture()) {
                                result.success(null)
                            } else {
                                result.error(
                                    "CALL_AUDIO_UNAVAILABLE",
                                    "Erişilebilirlik mikrofon akışı başlatılamadı.",
                                    null,
                                )
                            }
                        } catch (error: Exception) {
                            result.error(
                                "CALL_AUDIO_START_FAILED",
                                error.message ?: "Mikrofon akışı başlatılamadı.",
                                null,
                            )
                        }
                    }
                    "stopAudioCapture" -> {
                        CallAudioAccessibilityService.stopCapture()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, AUDIO_EVENTS)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    CallAudioAccessibilityService.attachEventSink(events)
                }

                override fun onCancel(arguments: Any?) {
                    CallAudioAccessibilityService.attachEventSink(null)
                }
            })
    }

    private fun isCallAudioAccessibilityEnabled(): Boolean {
        val expected = ComponentName(this, CallAudioAccessibilityService::class.java)

        fun matches(component: ComponentName?): Boolean {
            if (component == null || component.packageName != expected.packageName) {
                return false
            }
            val className = component.className.let {
                if (it.startsWith(".")) component.packageName + it else it
            }
            return className == expected.className
        }

        // Some Android skins return relative service class names from the
        // manager list, while Settings.Secure stores the enabled component.
        val configured = Settings.Secure.getString(
            contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
        ).orEmpty()
        if (configured.split(':').any { matches(ComponentName.unflattenFromString(it)) }) {
            return true
        }

        val manager = getSystemService(Context.ACCESSIBILITY_SERVICE) as AccessibilityManager
        return manager.getEnabledAccessibilityServiceList(
            AccessibilityServiceInfo.FEEDBACK_ALL_MASK
        ).any { info ->
            val service = info.resolveInfo.serviceInfo
            matches(ComponentName(service.packageName, service.name))
        }
    }
}
