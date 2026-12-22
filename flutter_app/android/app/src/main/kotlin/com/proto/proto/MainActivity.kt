package com.proto.proto

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorManager
import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var permissionResult: MethodChannel.Result? = null
    private val requestCode = 7102

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        ActivityShareBridge(this, messenger)
        MethodChannel(messenger, "com.proto.proto/steps").setMethodCallHandler { call, result ->
            when (call.method) {
                "snapshot" -> {
                    ensureRunning()
                    result.success(snapshot())
                }
                "start" -> start(result)
                "stop" -> {
                    StepLedger(this).setEnabled(false)
                    stopService(Intent(this, StepCounterService::class.java))
                    result.success(snapshot())
                }
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, "com.proto.proto/steps/events").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    StepEvents.sink = events
                }
                override fun onCancel(arguments: Any?) { StepEvents.sink = null }
            }
        )
        ensureRunning()
    }

    private fun hasSensor(): Boolean =
        (getSystemService(SENSOR_SERVICE) as SensorManager)
            .getDefaultSensor(Sensor.TYPE_STEP_COUNTER) != null

    private fun hasActivityPermission(): Boolean = Build.VERSION.SDK_INT < 29 ||
        checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) == PackageManager.PERMISSION_GRANTED

    private fun snapshot(): Map<String, Any?> {
        val ledger = StepLedger(this)
        val values = ledger.snapshot().toMutableMap()
        val supported = hasSensor()
        val permitted = hasActivityPermission()
        val availability = when {
            !supported -> "unsupported"
            !permitted -> "denied"
            !ledger.enabled() -> "unavailable"
            values["error"] != null -> "error"
            else -> "ready"
        }
        values["availability"] = availability
        values["supported"] = supported
        values["permitted"] = permitted
        values["message"] = when (availability) {
            "unsupported" -> "This device has no step-counter sensor."
            "denied" -> "Allow Physical activity to count steps on this phone."
            "unavailable" -> "Start device step tracking to count steps offline."
            "error" -> values["error"]
            else -> when {
                !StepCounterService.running -> "Starting offline device step tracking."
                values["lastCount"] == null ->
                    "Waiting for the first step-sensor reading. Earlier steps cannot be reconstructed."
                else -> "Device sensor available. Tracking steps offline."
            }
        }
        return values
    }

    private fun start(result: MethodChannel.Result) {
        if (!hasSensor()) {
            result.success(snapshot())
            return
        }
        if (!hasActivityPermission()) {
            if (permissionResult != null) {
                result.success(snapshot())
                return
            }
            permissionResult = result
            val permissions = if (Build.VERSION.SDK_INT >= 33)
                arrayOf(Manifest.permission.ACTIVITY_RECOGNITION, Manifest.permission.POST_NOTIFICATIONS)
                else arrayOf(Manifest.permission.ACTIVITY_RECOGNITION)
            requestPermissions(permissions, requestCode)
            return
        }
        StepLedger(this).setEnabled(true)
        ensureRunning()
        result.success(snapshot())
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != this.requestCode) return
        val result = permissionResult ?: return
        permissionResult = null
        if (hasActivityPermission()) {
            StepLedger(this).setEnabled(true)
            ensureRunning()
        }
        result.success(snapshot())
    }

    private fun ensureRunning() {
        if (!hasSensor() || !hasActivityPermission() || !StepLedger(this).enabled() ||
            StepCounterService.running) return
        try {
            startForegroundService(Intent(this, StepCounterService::class.java))
        } catch (error: Exception) {
            StepLedger(this).setError("Step tracking could not start. Retry in Activity.")
        }
    }
}
