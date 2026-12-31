package com.sesin_parmak_izi.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

/** Started only by the visible app after the user starts protection. */
class ProtectionService : Service() {
    private var stopping = false
    private var wakeLock: PowerManager.WakeLock? = null
    private val app get() = application as ProtectionApp

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            if (!stopping) {
                stopping = true
                CallAudioAccessibilityService.stopCapture()
                app.requestStop()
            }
            return START_NOT_STICKY
        }
        try {
            val notification = buildNotification()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            if (wakeLock == null) {
                val power = getSystemService(POWER_SERVICE) as PowerManager
                wakeLock = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "sesin_parmak_izi:protection")
                    .apply { setReferenceCounted(false); acquire() }
            }
            stopping = false
            active = this
            app.pendingStart?.success(null)
            app.pendingStart = null
        } catch (e: Exception) {
            app.pendingStart?.error("FOREGROUND_FAILED", e.message, null)
            app.pendingStart = null
            stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun buildNotification(message: String = "Mikrofon akışı analiz için kullanılıyor."): Notification {
        val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "Görüşme koruması", NotificationManager.IMPORTANCE_LOW)
            )
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            }, flags
        )
        val stop = PendingIntent.getService(
            this, 1, Intent(this, ProtectionService::class.java).setAction(ACTION_STOP), flags
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle("sesin_parmak_izi koruması açık")
            .setContentText(message)
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .addAction(Notification.Action.Builder(null, "Korumayı durdur", stop).build())
            .build()
    }

    override fun onDestroy() {
        if (active === this) active = null
        CallAudioAccessibilityService.stopCapture()
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }

    companion object {
        @Volatile private var active: ProtectionService? = null
        private const val CHANNEL_ID = "protection_running"
        private const val NOTIFICATION_ID = 4101
        private const val ACTION_STOP = "com.sesin_parmak_izi.app.STOP_PROTECTION"

        fun updateStatus(message: String?) {
            val service = active ?: return
            if (message.isNullOrBlank()) return
            try {
                val manager = service.getSystemService(NOTIFICATION_SERVICE) as NotificationManager
                manager.notify(NOTIFICATION_ID, service.buildNotification(message.take(120)))
            } catch (_: SecurityException) {
                // Notification permission may have been revoked.
            }
        }
    }
}
