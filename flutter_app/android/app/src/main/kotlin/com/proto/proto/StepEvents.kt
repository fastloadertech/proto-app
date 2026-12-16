package com.proto.proto

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/** One in-process Flutter listener; the service never requires Flutter to run. */
internal object StepEvents {
    @Volatile var sink: EventChannel.EventSink? = null

    fun emit() {
        Handler(Looper.getMainLooper()).post { sink?.success(null) }
    }
}
