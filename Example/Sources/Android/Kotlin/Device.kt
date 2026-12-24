package io.github.frankois944.salangane.example

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.Build

/** Ordinary Kotlin that knows nothing about Swift: `swift-java` turns it into a Swift class of the same name. */
class Device(private val context: Context) {
    val system: String get() = "Android ${Build.VERSION.RELEASE}"
    val model: String get() = "${Build.MANUFACTURER} ${Build.MODEL}"
    
    /** From 0 to 100, right away and then on every change. */
    fun watchBattery(onChange: (Int) -> Unit) {
        println("sfdsfsdfsdf")
        context.registerReceiver(object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) = onChange(intent.getIntExtra(BatteryManager.EXTRA_LEVEL, 0) * 100 / intent.getIntExtra(BatteryManager.EXTRA_SCALE, 100))
        }, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
    }
}
