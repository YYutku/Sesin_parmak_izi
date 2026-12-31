package com.sesin_parmak_izi.app

import android.app.Application
import android.content.Intent
import android.os.Build
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/** Keeps the Flutter isolate and its network connection alive while protection runs. */
class ProtectionApp : Application() {
    private var engine: FlutterEngine? = null
    private var protectionChannel: MethodChannel? = null

    @Volatile var pendingStart: MethodChannel.Result? = null

    fun getOrCreateEngine(): FlutterEngine {
        engine?.let { return it }
        val created = FlutterEngine(this)
        engine = created
        AudioChannels.install(this, created)
        protectionChannel = MethodChannel(created.dartExecutor.binaryMessenger, CHANNEL).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "startProtection" -> {
                        if (pendingStart != null) {
                            result.error("START_PENDING", "Koruma başlatılıyor.", null)
                        } else {
                            pendingStart = result
                            try {
                                val intent = Intent(this, ProtectionService::class.java)
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                    startForegroundService(intent)
                                } else {
                                    startService(intent)
                                }
                            } catch (e: Exception) {
                                pendingStart = null
                                result.error("SERVICE_START_FAILED", e.message, null)
                            }
                        }
                    }
                    "finishProtection" -> {
                        stopService(Intent(this, ProtectionService::class.java))
                        result.success(null)
                    }
                    "updateProtection" -> {
                        ProtectionService.updateStatus(call.arguments as? String)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        created.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        return created
    }

    fun requestStop() {
        protectionChannel?.invokeMethod("stopRequested", null)
    }

    companion object {
        const val CHANNEL = "sesin_parmak_izi/protection"
    }
}
