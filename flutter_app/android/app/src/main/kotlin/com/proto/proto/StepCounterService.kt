package com.proto.proto

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.IBinder
import android.util.Log

/** Keeps the low-power step counter activated while the user enables tracking. */
class StepCounterService : Service(), SensorEventListener {
    private lateinit var sensors: SensorManager
    private lateinit var ledger: StepLedger
    private var registered = false

    companion object {
        const val ACTION_STOP = "com.proto.proto.STOP_STEPS"
        private const val CHANNEL = "proto_steps"
        private const val NOTIFICATION_ID = 7102
        @Volatile var running = false
            private set
    }

    override fun onCreate() {
        super.onCreate()
        sensors = getSystemService(SENSOR_SERVICE) as SensorManager
        ledger = StepLedger(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            ledger.setEnabled(false)
            stopSelf()
            return START_NOT_STICKY
        }
        if (!ledger.enabled()) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (Build.VERSION.SDK_INT >= 29 &&
            checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) != PackageManager.PERMISSION_GRANTED) {
            ledger.setError("Physical activity permission is required for device steps.")
            stopSelf()
            return START_NOT_STICKY
        }
        val sensor = sensors.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)
        if (sensor == null) {
            ledger.setError("This device has no step-counter sensor.")
            stopSelf()
            return START_NOT_STICKY
        }
        try {
            val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(NotificationChannel(
                CHANNEL, "Proto step tracking", NotificationManager.IMPORTANCE_LOW))
            val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val stop = PendingIntent.getService(this, 1, Intent(this, StepCounterService::class.java)
                .setAction(ACTION_STOP), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val notification = Notification.Builder(this, CHANNEL)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle("Proto step tracking")
                .setContentText("Counting steps on this device")
                .setContentIntent(open)
                .setOngoing(true)
                .addAction(0, "Stop", stop)
                .build()
            if (Build.VERSION.SDK_INT >= 34) {
                startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_HEALTH)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            if (!registered) registered = sensors.registerListener(this, sensor, SensorManager.SENSOR_DELAY_NORMAL)
            if (!registered) {
                ledger.setError("The device step sensor could not start.")
                stopSelf()
                return START_NOT_STICKY
            }
            ledger.setError(null)
            running = true
            StepEvents.emit()
            return START_STICKY
        } catch (error: Exception) {
            Log.e("ProtoSteps", "Step service could not start", error)
            ledger.setError("Step tracking could not start. Open Proto and retry.")
            stopSelf()
            return START_NOT_STICKY
        }
    }

    override fun onSensorChanged(event: SensorEvent) {
        if (event.sensor.type != Sensor.TYPE_STEP_COUNTER || event.values.isEmpty()) return
        if (ledger.record(event.values[0], event.timestamp)) StepEvents.emit()
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit

    override fun onDestroy() {
        if (registered) sensors.unregisterListener(this)
        registered = false
        running = false
        StepEvents.emit()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
