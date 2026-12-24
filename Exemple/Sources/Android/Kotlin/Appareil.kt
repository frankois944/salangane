package io.github.frankois944.salangane.exemple

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.Build

/** Du Kotlin ordinaire, sans rien savoir de Swift : `swift-java` en fait une classe Swift du même nom. */
class Appareil(private val contexte: Context) {
    val modele: String get() = "${Build.MANUFACTURER} ${Build.MODEL}"
    /** De 0 à 100, tout de suite puis à chaque changement. */
    fun suivreBatterie(quand: (Int) -> Unit) {
        println("TOTO")
        contexte.registerReceiver(object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) = quand(intent.getIntExtra(BatteryManager.EXTRA_LEVEL, 0) * 100 / intent.getIntExtra(BatteryManager.EXTRA_SCALE, 100))
        }, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
    }
}
