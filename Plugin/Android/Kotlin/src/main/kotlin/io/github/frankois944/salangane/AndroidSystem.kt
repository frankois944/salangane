package io.github.frankois944.salangane

import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.view.WindowManager
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

internal const val TAG = "SwiftUI"

/** What Swift asks of Android. Always on the main thread; the names are known to `Bridge.swift`. */
@Suppress("unused")
internal class AndroidSystem(private val activity: SwiftUIPage, private val screen: Screen) {
    private val mainThread = Handler(Looper.getMainLooper())

    // The screens

    fun measure(text: String, runs: IntArray, width: Float, lines: Int, alignment: Int) = screen.texts.measure(text, runs, width, lines, alignment)
    fun forget(id: Int) = screen.texts.forget(id)
    fun nameFont(id: Int, name: String) = screen.texts.nameFont(id, name)
    fun findImage(name: String, isDark: Boolean) = screen.images.find(name, isDark)
    fun requestFrame() = screen.requestFrame()
    fun edit(text: String, prompt: String, x: Float, y: Float, width: Float, height: Float, size: Float, color: Int, promptColor: Int) = screen.edit(text, prompt, x, y, width, height, size, color, promptColor)
    fun stopEditing() = screen.stopEditing()
    /** 0: the theme of the device, 1: light, 2: dark. */
    fun forceTheme(theme: Int) = activity.forceTheme(theme)
    fun keepAwake(isOn: Boolean) {
        if (isOn) activity.window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) else activity.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    // The views of Android in the page

    fun measureView(id: Int, width: Float, height: Float) = screen.views.measure(id, width, height)
    fun placeViews(places: IntArray) = screen.views.place(places)
    fun removeView(id: Int) = HostedViews.remove(id)
    fun giveFinger(view: Int, finger: Int) = screen.views.give(view, finger)
    fun takeFingers(view: Int) = screen.views.take(view)

    // Other apps

    fun open(address: String) {
        // On iPad, this address opens the app's settings.
        val intent = if (address.startsWith("app-settings")) Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", activity.packageName, null))
        else Intent(Intent.ACTION_VIEW, Uri.parse(address))
        runCatching { activity.startActivity(intent) }.onFailure { Log.w(TAG, "Nothing can open $address", it) }
    }

    fun share(paths: String) {
        // Copies, in the only folder other apps are allowed to read.
        val folder = File(activity.cacheDir, "swiftui-share").apply { deleteRecursively(); mkdirs() }
        val files = ArrayList(paths.split("\n").map { path ->
            FileProvider.getUriForFile(activity, "${activity.packageName}.swiftui.files", File(path).let { it.copyTo(File(folder, it.name), overwrite = true) })
        })
        val types = paths.split("\n").map { MimeTypeMap.getSingleton().getMimeTypeFromExtension(File(it).extension.lowercase()) ?: "application/octet-stream" }.distinct()
        val intent = Intent(if (files.size == 1) Intent.ACTION_SEND else Intent.ACTION_SEND_MULTIPLE).apply {
            type = types.singleOrNull() ?: "*/*"
            if (files.size == 1) putExtra(Intent.EXTRA_STREAM, files[0]) else putParcelableArrayListExtra(Intent.EXTRA_STREAM, files)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        activity.startActivity(Intent.createChooser(intent, null))
    }

    // Internet. The app must request the INTERNET permission itself; without it, Swift gets "no network".

    fun fetch(id: Long, address: String, seconds: Double) {
        network.execute {
            var status = 0
            var body: ByteArray? = null
            try {
                val connection = URL(address).openConnection() as HttpURLConnection
                connection.connectTimeout = (seconds * 1_000).toInt()
                connection.readTimeout = connection.connectTimeout
                connection.useCaches = false
                try {
                    status = connection.responseCode
                    body = (if (status < 400) connection.inputStream else connection.errorStream)?.use { it.readBytes() }
                } finally { connection.disconnect() }
            } catch (e: IOException) { Log.w(TAG, "Internet does not answer", e); status = 0 }
            catch (e: SecurityException) { Log.w(TAG, "Internet is not allowed", e); status = 0 }
            mainThread.post { Bridge.answer(id, status, body) }
        }
    }

    // Shared between pages: a request under way must always get its answer, or Swift would wait for it forever.
    private companion object { val network = Executors.newFixedThreadPool(2) }
}
