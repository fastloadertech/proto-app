package com.proto.proto

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log

class StepBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
        if (!StepLedger(context).enabled()) return
        if (Build.VERSION.SDK_INT >= 29 &&
            context.checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) != PackageManager.PERMISSION_GRANTED) return
        try {
            context.startForegroundService(Intent(context, StepCounterService::class.java))
        } catch (error: Exception) {
            Log.w("ProtoSteps", "Boot restart deferred until Proto opens", error)
            StepLedger(context).setError("Reopen Proto to resume step tracking after restart.")
        }
    }
}
