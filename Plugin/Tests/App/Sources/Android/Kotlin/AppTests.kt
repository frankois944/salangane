package io.github.frankois944.salangane.tests

import android.app.Activity
import android.app.Instrumentation
import android.app.LocaleManager
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.LocaleList
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import android.system.Os
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsetsController
import android.view.WindowManager
import android.widget.EditText
import io.github.frankois944.salangane.SwiftUIPage
import java.io.File
import java.net.InetAddress
import java.net.ServerSocket
import kotlin.concurrent.thread
import kotlin.math.abs

/**
 * The tests of the page, started by `am instrument` in the app itself. Android gives everything they need: `Instrumentation` opens pages, sends fingers and keys.
 *
 * What Swift sees comes back through `Reports`; what Kotlin draws is read in a picture.
 */
class AppTests : Instrumentation() {
    private lateinit var page: Activity
    private var coverage = false
    private val density get() = targetContext.resources.displayMetrics.density

    override fun onCreate(arguments: Bundle?) {
        super.onCreate(arguments)
        coverage = arguments?.getString("coverage") == "true"
        // Read when the Swift library opens; the tests choose the real file at the end.
        Os.setenv("LLVM_PROFILE_FILE", File(targetContext.cacheDir, "unused.profraw").path, true)
        start()
    }

    override fun onStart() {
        super.onStart()
        val only: List<Pair<String, () -> Unit>> = listOf(
            "launch" to ::launch, "what the app declares" to ::declared, "size and phase" to ::sizeAndPhase, "button" to ::button, "two fingers" to ::twoFingers, "drag" to ::drag, "taken back by the system" to ::cancelled,
            "scrolling" to ::scrolling, "typing" to ::typing, "drawings" to ::drawings, "blur of the bars" to ::blur, "empty page" to ::emptyPage, "texts" to ::texts, "lines of texts" to ::lines, "images" to ::images, "views of Android" to ::views, "fingers on the views of Android" to ::viewFingers, "changing views of Android" to ::changingViews, "gestures on a view of Android" to ::viewGestures, "views of Android in a page that turns" to ::viewRotation, "views of Android in a page of another size" to ::viewResizing, "views of Android in another density" to ::viewDensity, "views of Android in the background" to ::viewBackground, "views of Android in a closed page" to ::viewClosed, "fonts of the app" to ::fonts, "back" to ::back, "links" to ::links, "sharing" to ::sharing,
            "screen kept on" to ::keptOn, "internet" to ::internet, "print" to ::printed, "Swift and Kotlin" to ::checks, "dark theme" to ::darkTheme, "forced theme" to ::forcedTheme, "design before Liquid Glass" to ::oldDesign, "rotation" to ::rotation,
            "back with nothing to close" to ::backToHome, "fonts before Android 9" to ::oldFonts, "background" to ::background, "recreated page" to ::recreated, "another language" to ::language)
        var failed = 0
        for ((name, test) in only) {
            val problem = try { test(); null } catch (e: Throwable) { e.message?.lineSequence()?.first() ?: e.toString() }
            if (problem != null) failed++
            sendStatus(0, Bundle().apply { putString("salangane", if (problem == null) "passed $name" else "FAILED $name: $problem") })
        }
        if (coverage) saveCoverage()
        finish(if (failed == 0) Activity.RESULT_OK else 1, Bundle().apply { putString("salangane", "end ${only.size - failed} passed, $failed failed") })
    }

    /** Swift writes its own; Kotlin's is asked of JaCoCo, which is only there when the app is built for it. */
    private fun saveCoverage() {
        val folder = targetContext.filesDir
        order("coverage ${File(folder, "swift.profraw").path}")
        val agent = Class.forName("org.jacoco.agent.rt.RT").getMethod("getAgent").invoke(null)!!
        File(folder, "kotlin.exec").writeBytes(Class.forName("org.jacoco.agent.rt.IAgent").getMethod("getExecutionData", Boolean::class.java).invoke(agent, false) as ByteArray)
    }

    // What the tests are made of

    private fun check(isRight: Boolean, message: () -> String = { "wrong" }) { if (!isRight) throw AssertionError(message()) }
    /** Waits for Swift to say it, and returns the whole sentence. */
    private fun wait(start: String, seconds: Double = 5.0): String {
        val end = SystemClock.uptimeMillis() + (seconds * 1000).toLong()
        while (SystemClock.uptimeMillis() < end) { Received.all().firstOrNull { it == start || it.startsWith("$start ") }?.let { return it }; Thread.sleep(10) }
        throw AssertionError("\"$start\" never came, but ${Received.all().takeLast(12)}")
    }
    private fun until(what: String, seconds: Double = 5.0, isTrue: () -> Boolean) {
        val end = SystemClock.uptimeMillis() + (seconds * 1000).toLong()
        while (!isTrue()) { if (SystemClock.uptimeMillis() > end) throw AssertionError("$what did not happen"); Thread.sleep(20) }
    }
    private fun order(text: String) { runOnMainSync { Received.listener!!(text) }; wait("done $text"); settle() }
    /** The next frames are drawn. */
    private fun settle() { waitForIdleSync(); Thread.sleep(120); waitForIdleSync() }
    private fun shell(command: String) = ParcelFileDescriptor.AutoCloseInputStream(uiAutomation.executeShellCommand(command)).use { it.readBytes().decodeToString() }

    /** From points to pixels of the window. */
    private fun touch(kind: Int, vararg points: Pair<Float, Float>, start: Long, index: Int = 0) {
        val properties = Array(points.size) { MotionEvent.PointerProperties().apply { id = it; toolType = MotionEvent.TOOL_TYPE_FINGER } }
        val places = Array(points.size) { MotionEvent.PointerCoords().apply { x = points[it].first * density; y = points[it].second * density; pressure = 1f; size = 1f } }
        val event = MotionEvent.obtain(start, SystemClock.uptimeMillis(), kind or (index shl MotionEvent.ACTION_POINTER_INDEX_SHIFT), points.size, properties, places, 0, 0, 1f, 1f, 0, 0, android.view.InputDevice.SOURCE_TOUCHSCREEN, 0)
        sendPointerSync(event)
        event.recycle()
    }
    private fun tap(x: Float, y: Float) { val now = SystemClock.uptimeMillis(); touch(MotionEvent.ACTION_DOWN, x to y, start = now); touch(MotionEvent.ACTION_UP, x to y, start = now); settle() }
    private fun swipe(from: Pair<Float, Float>, to: Pair<Float, Float>) {
        val now = SystemClock.uptimeMillis()
        touch(MotionEvent.ACTION_DOWN, from, start = now)
        for (step in 1..10) { Thread.sleep(8); touch(MotionEvent.ACTION_MOVE, from.first + (to.first - from.first) * step / 10 to from.second + (to.second - from.second) * step / 10, start = now) }
        touch(MotionEvent.ACTION_UP, to, start = now)
        settle()
    }

    private val screen get() = (page.findViewById<ViewGroup>(android.R.id.content)).getChildAt(0) as ViewGroup
    /** The page as Kotlin draws it, on a white background. */
    private fun picture(): Bitmap {
        val picture = Bitmap.createBitmap(screen.width, screen.height, Bitmap.Config.ARGB_8888)
        runOnMainSync { Canvas(picture).also { it.drawColor(Color.MAGENTA); screen.draw(it) } }
        return picture
    }
    private fun Bitmap.at(x: Float, y: Float) = getPixel((x * this@AppTests.density).toInt(), (y * this@AppTests.density).toInt())
    private fun looksLike(a: Int, b: Int, gap: Int = 12) = abs(Color.red(a) - Color.red(b)) <= gap && abs(Color.green(a) - Color.green(b)) <= gap && abs(Color.blue(a) - Color.blue(b)) <= gap
    private fun name(color: Int) = "#%06X".format(color and 0xFFFFFF)
    private fun expect(picture: Bitmap, x: Float, y: Float, color: Int, what: String) = picture.at(x, y).let { check(looksLike(it, color)) { "$what is ${name(it)}, not ${name(color)}" } }
    private val red = 0xFFFF383C.toInt()
    private val green = 0xFF34C759.toInt()
    private val blue = 0xFF0088FF.toInt()

    // The tests, in the order of a visit

    private fun open() = startActivitySync(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER).setClassName(targetContext, "io.github.frankois944.salangane.tests.MainActivity").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    private fun launch() {
        page = open()
        wait("ready")
        wait("phase active")
        settle()
    }

    private fun declared() {
        val manager = targetContext.packageManager
        val info = manager.getPackageInfo(targetContext.packageName, PackageManager.GET_PERMISSIONS or PackageManager.GET_PROVIDERS)
        val app = info.applicationInfo!!
        check(manager.getApplicationLabel(app) == "App's \"tests\" & <more>") { "name: ${manager.getApplicationLabel(app)}" }
        check(info.versionName == "1.2 beta" && @Suppress("DEPRECATION") info.versionCode == 34) { "version: ${info.versionName}" }
        check(info.requestedPermissions.orEmpty().contains("android.permission.INTERNET")) { "permissions: ${info.requestedPermissions?.toList()}" }
        check(app.minSdkVersion == 24 && app.targetSdkVersion == 37) { "SDK ${app.minSdkVersion}, ${app.targetSdkVersion}" }
        check(info.providers.orEmpty().any { it.authority == "${targetContext.packageName}.swiftui.files" && !it.exported }) { "no provider for shared files" }
        val activity = manager.getActivityInfo(page.componentName, 0)
        for (change in listOf(ActivityInfo.CONFIG_ORIENTATION, ActivityInfo.CONFIG_SCREEN_SIZE, ActivityInfo.CONFIG_FONT_SCALE, ActivityInfo.CONFIG_UI_MODE)) check(activity.configChanges and change != 0) { "the page would be recreated: $change" }
        // The Swift code itself does not leave with the app, nor its Kotlin.
        val files = targetContext.assets.list("app").orEmpty().toSet()
        check(files == setOf("Localizable.xcstrings", "data.txt", "SalanganeTest-Regular.ttf", "SalanganeTest-Bold.ttf", "SalanganeTest-Italic.ttf", "DancingScript.ttf")) { "files: $files" }
    }

    private fun sizeAndPhase() {
        val size = wait("size").split(" ")
        check(abs(size[1].toInt() - screen.width / density) <= 1 && abs(size[2].toInt() - screen.height / density) <= 1) { "$size, for ${screen.width}x${screen.height} at $density" }
        check(page.window.decorView.height == screen.height) { "the page is not under the system bars" }
    }

    private fun button() {
        expect(picture(), 70f, 125f, red, "the button")
        tap(70f, 125f)
        wait("tap 1")
        expect(picture(), 70f, 125f, green, "the button after a tap")
        // Next to it.
        tap(150f, 125f)
        check(Received.all().none { it == "tap 2" }) { "a tap next to the button counts" }
    }

    private fun twoFingers() {
        Received.clear()
        val now = SystemClock.uptimeMillis()
        val a = 70f to 125f
        val b = 250f to 125f
        touch(MotionEvent.ACTION_DOWN, a, start = now)
        touch(MotionEvent.ACTION_POINTER_DOWN, a, b, start = now, index = 1)
        touch(MotionEvent.ACTION_POINTER_UP, a, b, start = now, index = 1)
        wait("other")
        check(Received.all().none { it.startsWith("tap") }) { "the first finger is still down" }
        touch(MotionEvent.ACTION_UP, a, start = now)
        wait("tap 2")
    }

    private fun drag() { Received.clear(); swipe(50f to 500f, 170f to 480f); check(wait("drag") == "drag 120 -20") { wait("drag") } }

    private fun cancelled() {
        Received.clear()
        val now = SystemClock.uptimeMillis()
        touch(MotionEvent.ACTION_DOWN, 70f to 125f, start = now)
        touch(MotionEvent.ACTION_CANCEL, 70f to 125f, start = now)
        settle()
        check(Received.all().none { it.startsWith("tap") }) { "a cancelled finger counts" }
    }

    private fun scrolling() {
        Received.clear()
        tap(100f, 250f)
        wait("row 0")
        repeat(4) { swipe(100f to 400f, 100f to 240f) }
        Thread.sleep(1200)
        Received.clear()
        tap(100f, 420f)
        wait("row 9")
        // Nothing sticks out.
        expect(picture(), 100f, 222f, Color.WHITE, "above the list")
        expect(picture(), 100f, 440f, Color.WHITE, "below the list")
    }

    private fun field() = (0 until screen.childCount).map { screen.getChildAt(it) }.filterIsInstance<EditText>().firstOrNull()
    private fun typing() {
        Received.clear()
        check(field() == null) { "a field without focus" }
        tap(100f, 190f)
        until("the field") { field() != null }
        val field = field()!!
        check(field.text.toString() == "old" && field.hint == "Name" && field.isFocused) { "field: ${field.text}, ${field.hint}, ${field.isFocused}" }
        check(abs(field.left / density - 20) <= 1 && abs(field.width / density - 300) <= 1) { "field at ${field.left / density}, ${field.width / density} wide" }
        runOnMainSync { field.append("é🐦") }
        wait("name oldé🐦")
        settle()
        check(field.text.toString() == "oldé🐦" && field.selectionStart == field.text.length) { "Swift wrote over what is typed" }
        runOnMainSync { field.onEditorAction(android.view.inputmethod.EditorInfo.IME_ACTION_DONE) }
        wait("submit oldé🐦")
        until("the end of the field") { field() == null }
        // The back button closes the field first, and stays in the app.
        tap(100f, 190f)
        until("the field") { field() != null }
        runOnMainSync { page.onBackPressed() }
        until("the end of the field") { field() == null }
        check(!page.isFinishing) { "the app is closed" }
    }

    private fun drawings() {
        order("page drawings")
        val picture = picture()
        // To look at it when a color is wrong: `adb shell run-as <app> cat files/drawings.png`.
        File(targetContext.filesDir, "drawings.png").outputStream().use { picture.compress(Bitmap.CompressFormat.PNG, 100, it) }
        val white = Color.WHITE
        val black = Color.BLACK
        val r = Color.RED
        val g = Color.GREEN
        val b = Color.BLUE
        // The cell, the place in it, the color.
        fun cell(index: Int, x: Int, y: Int, color: Int, what: String) = expect(picture, 10f + index % 6 * 50 + x, 100f + index / 6 * 50 + y, color, what)
        cell(0, 1, 1, r, "a rectangle"); cell(0, 39, 39, r, "a rectangle"); cell(0, 43, 20, white, "outside a rectangle")
        cell(1, 20, 20, g, "a circle"); cell(1, 3, 3, white, "the corner of a circle"); cell(1, 38, 20, g, "the edge of a circle")
        cell(2, 20, 2, b, "a rounded rectangle"); cell(2, 2, 2, white, "its corner")
        cell(3, 10, 10, r, "a triangle"); cell(3, 35, 35, white, "outside a triangle")
        cell(4, 20, 20, 0xFF800080.toInt(), "the middle of a gradient"); check(Color.red(picture.at(212f, 120f)) > 230 && Color.blue(picture.at(248f, 120f)) > 230) { "ends of a gradient" }
        cell(5, 20, 20, g, "the middle of a radial gradient"); cell(5, 1, 1, r, "its edge")
        cell(6, 5, 20, b, "a stroke"); cell(6, 20, 20, white, "inside a stroke")
        cell(7, 5, 20, r, "a dash"); cell(7, 15, 20, white, "between two dashes"); cell(7, 25, 20, r, "the next dash"); cell(7, 5, 5, white, "above a dash")
        cell(8, 5, 5, r, "a ring"); cell(8, 20, 20, white, "the hole of a ring")
        cell(9, 20, 20, 0xFF808080.toInt(), "half black")
        cell(10, 20, 20, g, "yellow multiplied by cyan")
        cell(11, 20, 20, r, "a clipped rectangle"); cell(11, 2, 2, white, "what is clipped")
        cell(12, 30, 20, r, "what is left of a cut"); cell(12, 10, 20, white, "what is cut")
        cell(13, 2, 2, r, "a union"); cell(13, 38, 20, r, "a union, second part"); cell(13, 38, 2, white, "outside a union")
        cell(14, 30, 20, r, "a difference"); cell(14, 10, 20, white, "what is removed")
        val soft = Color.red(picture.at(180f + 0f, 220f)); check(soft in 70..190) { "the edge of a blur is $soft" }
        cell(16, 10, 30, r, "a turned square"); cell(16, 30, 30, white, "where it was")
        cell(17, 20, 20, r, "a curve"); cell(17, 3, 35, white, "outside a curve")
        val ink = (0 until 40).count { Color.red(picture.at(10f + it, 270f)) < 100 }; check(ink in 4..36) { "a text of $ink dark pixels" }
        cell(18, 20, 4, white, "above a text")
        cell(19, 20, 20, 0xFF808080.toInt(), "a layer at half opacity")
        cell(20, 20, 20, g, "a gradient of one color")
        cell(21, 20, 20, white, "inside a dashed circle"); check((0 until 40).any { looksLike(picture.at(160f + it, 251f), r, 60) }) { "no dash on the circle" }
        // The shapes under the canvas.
        fun shape(index: Int, x: Int, color: Int, what: String) = expect(picture, 10f + index * 50 + x, 440f, color, what)
        val middle = Color.red(picture.at(30f, 440f)); check(middle in 92..106) { "the middle of black and white is $middle" }
        shape(1, 10, r, "before the start of a circle"); shape(1, 39, black, "the end of a circle")
        shape(2, 20, black, "inside a circle without width"); shape(2, 36, r, "outside a circle without width")
        if (Build.VERSION.SDK_INT >= 29) shape(3, 20, g, "green multiplied by nothing, on red")
    }

    /** The numbers are those of an iPhone, on the same page. Without the graphics card, or before Android 12, only the veil of the bar is there. */
    private fun blur() {
        // As it is on the screen, clock included: between the clock and the camera, nothing else is drawn. The page is there once its black part is, below what is blurred.
        fun shown(name: String): Bitmap {
            var picture: Bitmap? = null
            until("the page $name") { picture = uiAutomation.takeScreenshot().copy(Bitmap.Config.ARGB_8888, false); Color.red(picture!!.at(90f, 300f)) == 0 }
            // To look at it when a color is wrong, as for the drawings.
            File(targetContext.filesDir, "$name.png").outputStream().use { picture!!.compress(Bitmap.CompressFormat.PNG, 100, it) }
            return picture!!
        }
        fun gray(picture: Bitmap, x: Float, y: Float, wanted: Int, what: String, gap: Int = 10) = Color.red(picture.at(x, y)).let { check(abs(it - wanted) <= gap) { "$what is $it, not $wanted" } }
        order("page bar"); settle()
        val bar = shown("bar")
        gray(bar, 90f, 45f, 136, "black behind the bar"); gray(bar, 300f, 45f, 255, "white behind the bar")
        gray(bar, 130f, 45f, 162, "20 points before the line"); gray(bar, 145f, 45f, 180, "5 points before the line"); gray(bar, 155f, 45f, 228, "5 points after the line"); gray(bar, 170f, 45f, 246, "20 points after the line")
        gray(bar, 145f, 60f, 0, "under the bar"); gray(bar, 155f, 60f, 255, "under the bar")
        val plain = picture()
        gray(plain, 145f, 45f, 136, "black behind the veil"); gray(plain, 155f, 45f, 255, "white behind the veil"); gray(plain, 145f, 60f, 0, "under the veil")
        // The page before must not be taken for the next one.
        order("page empty"); until("the empty page") { Color.red(uiAutomation.takeScreenshot().copy(Bitmap.Config.ARGB_8888, false).at(90f, 300f)) == 255 }
        // The veil has the color of the page, and makes the others stronger: read on an iPhone.
        order("page veil"); expect(picture(), 60f, 45f, 0xFFF6B839.toInt(), "a color behind the veil of a yellow page")
        order("page dark veil"); expect(picture(), 60f, 45f, 0xFF5C4343.toInt(), "a color behind the veil of a dark page")
        order("page clock"); settle()
        val clock = shown("clock")
        val top = page.window.decorView.rootWindowInsets.getInsets(android.view.WindowInsets.Type.systemBars() or android.view.WindowInsets.Type.displayCutout()).top / density
        gray(clock, 130f, top * 0.1f, 51, "at the top of the clock"); gray(clock, 170f, top * 0.1f, 221, "at the top of the clock, after the line")
        gray(clock, 130f, top * 0.65f, 23, "in the middle of the clock"); gray(clock, 145f, top * 0.99f, 0, "at the bottom of the clock", 4); gray(clock, 155f, top * 0.99f, 255, "at the bottom of the clock", 4)
        gray(picture(), 145f, top * 0.1f, 0, "without the graphics card")
        order("page controls"); settle()
    }

    private fun views() {
        Received.clear()
        order("page views")
        val yellow = Color.YELLOW
        fun look(picture: Bitmap, where: String) {
            expect(picture, 30f, 110f, Color.BLUE, "a view $where"); expect(picture, 50f, 110f, yellow, "what is over a view $where"); expect(picture, 22f, 82f, Color.WHITE, "the cut corner of a view $where")
            expect(picture, 130f, 110f, 0xFF808080.toInt(), "a view at half opacity $where")
            // 40 by 20 around (220, 110), turned, then twice as large.
            expect(picture, 220f, 75f, Color.GREEN, "a turned view $where"); expect(picture, 185f, 110f, Color.WHITE, "beside a turned view $where")
            expect(picture, 100f, 300f, Color.BLUE, "a row $where"); expect(picture, 100f, 400f, Color.RED, "the next row $where"); expect(picture, 100f, 445f, Color.WHITE, "under the rows $where")
        }
        look(picture(), "in a picture")
        // With the graphics card, whose way is another one.
        fun shown() = uiAutomation.takeScreenshot().copy(Bitmap.Config.ARGB_8888, false)
        until("the page") { looksLike(shown().at(30f, 110f), Color.BLUE) }
        look(shown(), "on the screen")
        // It changes its size, and what follows it moves.
        val plain = picture()
        expect(plain, 40f, 170f, Color.RED, "a view with its own size"); expect(plain, 70f, 170f, Color.GREEN, "what follows it")
        tap(70f, 170f)
        until("the larger view") { looksLike(picture().at(70f, 170f), Color.RED) }
        expect(picture(), 110f, 190f, Color.GREEN, "what follows the larger view")
        expect(plain, 25f, 520f, Color.BLACK, "a view that takes the room left"); expect(plain, 275f, 520f, Color.BLACK, "the end of that view"); expect(plain, 285f, 520f, Color.RED, "what follows it in the row")
        val short = wait("label").split(" ")
        check(short[1].toFloat() > 10 && short[2].toFloat() > 10) { "a text of Android: $short" }
        order("stone"); check("is not an Android view" in wait("stone")) { wait("stone") }
        // A sheet goes over them.
        order("sheet"); wait("sheet opened"); Thread.sleep(700)
        expect(picture(), 100f, 400f, blue, "a sheet over the views"); check(looksLike(shown().at(100f, 400f), blue)) { "a sheet over the views, on the screen: ${name(shown().at(100f, 400f))}" }
        runOnMainSync { page.onBackPressed() }
        wait("sheet closed"); settle()
        // A page made again by Android: its own views, not those of the old one.
        val count = Card.count
        Received.clear()
        replaced { runOnMainSync { page.recreate() } }
        check(Received.all().count { it.startsWith("released") } == count && Card.count == count) { "${Card.count} views, not $count: ${Received.all()}" }
        look(picture(), "of the new page")
        expect(picture(), 70f, 170f, Color.RED, "the state of the new page")
    }

    private fun viewFingers() {
        order("page empty"); order("page views")
        Received.clear()
        tap(30f, 110f)
        wait("card taps 1")
        check(wait("card under down") == "card under down 10 30 of 1" && wait("card under up") == "card under up 10 30 of 1") { "${Received.all()}" }
        // The text of Android took more room.
        until("the longer text") { Received.all().any { it.startsWith("label") } }
        tap(30f, 110f); wait("card taps 2")
        // In the coordinates of a view that is turned and twice as large.
        tap(220f, 80f)
        check(wait("card large down") == "card large down 5 10 of 1") { wait("card large down") }
        tap(40f, 480f); check(Received.all().none { "disabled" in it }) { "a disabled view hears the fingers" }
        // Two fingers on two views, then on the same one.
        val now = SystemClock.uptimeMillis()
        val a = 30f to 110f
        val b = 130f to 110f
        val c = 140f to 120f
        touch(MotionEvent.ACTION_DOWN, a, start = now)
        touch(MotionEvent.ACTION_POINTER_DOWN, a, b, start = now, index = 1)
        touch(MotionEvent.ACTION_POINTER_DOWN, a, b, c, start = now, index = 2)
        touch(MotionEvent.ACTION_POINTER_UP, a, b, c, start = now, index = 1)
        check(wait("card faded down") == "card faded down 30 30 of 1" && wait("card faded second down") == "card faded second down 40 40 of 2" && wait("card faded second up") == "card faded second up 30 30 of 2") { "${Received.all()}" }
        touch(MotionEvent.ACTION_CANCEL, a, b, c, start = now)
        wait("card under cancel"); wait("card faded cancel")
        // A row that keeps its fingers, then one that gives them to the page.
        Received.clear()
        swipe(100f to 420f, 100f to 350f)
        wait("card row1 up"); expect(picture(), 100f, 300f, Color.BLUE, "a page that must not scroll")
        swipe(100f to 320f, 100f to 270f)
        wait("card row0 cancel"); check(Received.all().none { it.startsWith("card row0 up") }) { "the page scrolls, and the row hears the finger" }
        until("the scrolled page") { looksLike(picture().at(100f, 330f), Color.RED) }
        order("page controls")
        check(Card.count == 0) { "${Card.count} views left" }
    }

    private fun changingViews() {
        order("page changing")
        fun look(vararg colors: Int) = colors.forEachIndexed { row, color -> expect(picture(), 50f, 100f + 40 * row, color, "row $row") }
        fun change(what: String, count: Int) { order(what); settle(); until("$count views after $what") { Card.count == count } }
        until("the page") { Card.count == 4 }
        look(Color.BLUE, Color.RED, Color.GREEN, Color.BLACK)
        // They move: none is made again, none is released.
        Received.clear()
        change("rows cab", 4)
        look(Color.GREEN, Color.BLUE, Color.RED, Color.BLACK)
        check(Received.all().none { it.startsWith("released") }) { "a moved view was released: ${Received.all()}" }
        // Under a finger, the last value, in the new place.
        tap(50f, 140f); wait("row a of cab")
        // The view goes away with a finger on it.
        val now = SystemClock.uptimeMillis()
        touch(MotionEvent.ACTION_DOWN, 50f to 140f, start = now)
        Received.clear()
        change("rows cb", 3)
        touch(MotionEvent.ACTION_UP, 50f to 140f, start = now); settle()
        check("card a cancel" in Received.all() && Received.all().none { it.startsWith("card a up") }) { "${Received.all()}" }
        check("released a" in Received.all()) { "${Received.all()}" }
        look(Color.GREEN, Color.RED, Color.BLACK)
        change("rows cba", 4)
        look(Color.GREEN, Color.RED, Color.BLUE, Color.BLACK)
        change("other on", 3)
        check("released first" in Received.all()) { "${Received.all()}" }
        change("other off", 4)
        look(Color.GREEN, Color.RED, Color.BLUE, Color.BLACK)
        order("rows abc"); order("page controls")
        until("no view left") { Card.count == 0 }
    }

    // The page `living`: a card as wide as the page, 100 points high, then a strip of 80 points that scrolls across.

    /** What `test` does leaves the same views in place: none is made, released, or taken out of its page. */
    private fun sameViews(test: () -> Unit) {
        order("page empty"); Received.clear(); order("page living"); wait("strip size")
        val (made, released, strip) = Triple(Strip.made, Strip.released, Strip.current)
        Received.clear()
        try {
            test()
            check(Strip.made == made && Strip.released == released && Strip.current === strip) { "${Strip.made - made} made, ${Strip.released - released} released" }
            check(Received.all().none { it == "strip detached" || it == "strip attached" }) { "the view left its page: ${Received.all()}" }
        } finally { order("page controls") }
        check(Strip.released == released + 1 && Card.count == 0) { "${Strip.released - released} released, ${Card.count} cards left" }
    }
    /** The views fill the width of the page, are drawn there, and are touched there. */
    private fun fillsThePage(whole: String) {
        val density = page.resources.displayMetrics.density
        val (w, h) = screen.width to (80 * density).toInt()
        val strip = Strip.current!!
        until("the strip as wide as the page $whole", 3.0) { abs(strip.width - w) <= 1 && abs(strip.height - h) <= 1 }
        settle()
        val picture = picture()
        fun at(x: Int, y: Float, color: Int, what: String) = picture.getPixel(x, (y * density).toInt()).let { check(looksLike(it, color)) { "$what $whole is ${name(it)}, not ${name(color)}" } }
        at(5, 50f, Color.GREEN, "the left of the card"); at(w - 5, 50f, Color.GREEN, "the right of the card"); at(w - 5, 98f, Color.GREEN, "the bottom of the card")
        at(5, 102f, Color.BLUE, "the strip"); at(5, 178f, Color.BLUE, "the bottom of the strip"); at(5, 182f, Color.WHITE, "what follows")
        val place = IntArray(2).also { strip.getLocationOnScreen(it) }
        val origin = IntArray(2).also { screen.getLocationOnScreen(it) }
        check(place[0] == origin[0] && abs(place[1] - origin[1] - (100 * density).toInt()) <= 1) { "Android believes the strip is at ${place.toList()} $whole" }
        // In pixels of the page: `tap` counts with the density of the device.
        Received.clear()
        tap((w - 10 * density) / this.density, 50 * density / this.density)
        check(wait("card wide down").split(" ")[3].toInt().let { abs(it - (w / density - 10)) <= 1 }) { "touched $whole: ${wait("card wide down")}" }
    }

    private fun stops(strip: Strip) = until("the end of its movement") { val at = strip.scrollX; Thread.sleep(150); strip.scrollX == at }

    private fun viewGestures() = sameViews {
        val strip = Strip.current!!
        // Across: the strip, not the page.
        swipe(300f to 140f, 200f to 140f)
        until("the strip that scrolls") { strip.scrollX > 60 * density }
        expect(picture(), 100f, 50f, Color.GREEN, "a page that must not scroll")
        check("strip up" in Received.all() && "strip cancel" !in Received.all()) { "${Received.all()}" }
        // Thrown, it goes on alone once the finger has left, and its drawing follows.
        val now = SystemClock.uptimeMillis()
        touch(MotionEvent.ACTION_DOWN, 350f to 140f, start = now)
        for (step in 1..6) { Thread.sleep(8); touch(MotionEvent.ACTION_MOVE, 350f - 45 * step to 140f, start = now) }
        touch(MotionEvent.ACTION_UP, 80f to 140f, start = now)
        val left = strip.scrollX
        until("the strip that goes on alone") { strip.scrollX > left + 100 * density }
        stops(strip)
        fun shown() = uiAutomation.takeScreenshot().copy(Bitmap.Config.ARGB_8888, false).at(100f, 140f)
        check(strip.scrollX > 300 * density) { "scrolled by ${strip.scrollX / density}" }
        until("the drawing of the strip on the screen") { looksLike(shown(), Color.RED) }
        // Down: the page, and the strip is told.
        Received.clear()
        val before = strip.scrollX
        swipe(200f to 140f, 200f to 80f)
        wait("strip cancel")
        check("strip up" !in Received.all() && strip.scrollX == before) { "the strip hears a finger the page took: ${Received.all()}" }
        until("the page that scrolls") { !looksLike(picture().at(100f, 95f), Color.GREEN) }
        // It is where Android believes it is: a finger put on its new place reaches it.
        Received.clear()
        until("the end of the page's movement") { val y = IntArray(2).also { strip.getLocationOnScreen(it) }[1]; Thread.sleep(150); IntArray(2).also { strip.getLocationOnScreen(it) }[1] == y }
        val y = IntArray(2).also { strip.getLocationOnScreen(it) }[1] / density
        if (y > -60) { tap(200f, y + 70); wait("strip up") }
    }

    private fun viewRotation() = sameViews {
        fillsThePage("upright")
        val strip = Strip.current!!
        runOnMainSync { strip.scrollTo((100 * density).toInt(), 0) }
        val old = page
        fun turn(orientation: Int, isWide: Boolean) {
            Received.clear()
            runOnMainSync { page.requestedOrientation = orientation }
            until("the turned page") { (screen.width > screen.height) == isWide }
            wait("size"); Thread.sleep(800); settle()
        }
        try {
            turn(ActivityInfo.SCREEN_ORIENTATION_LANDSCAPE, true)
            fillsThePage("on its side")
            check(!old.isDestroyed && strip.scrollX == (100 * density).toInt()) { "the strip lost its place: ${strip.scrollX}" }
            swipe(500f to 140f, 400f to 140f)
            until("the strip that scrolls on its side") { strip.scrollX > 160 * density }
            stops(strip)
            runOnMainSync { strip.scrollTo((100 * density).toInt(), 0) }
        } finally { turn(ActivityInfo.SCREEN_ORIENTATION_PORTRAIT, false) }
        fillsThePage("upright again")
    }

    /** As when the app shares the screen with another one. */
    private fun viewResizing() = sameViews {
        val whole = screen.layoutParams
        fun give(w: Int, h: Int) { runOnMainSync { screen.layoutParams = android.widget.FrameLayout.LayoutParams(w, h) }; settle() }
        val (w, h) = screen.width to screen.height
        try {
            for ((width, height) in listOf(w / 2 to h, w to h / 2, w / 3 to h / 3)) { give(width, height); until("the page of $width by $height") { screen.width == width && screen.height == height }; fillsThePage("of $width by $height") }
            // The size changes under a finger: the view keeps it.
            Received.clear()
            val now = SystemClock.uptimeMillis()
            touch(MotionEvent.ACTION_DOWN, 50f to 140f, start = now)
            wait("strip down")
            give(w / 2, h)
            touch(MotionEvent.ACTION_UP, 50f to 140f, start = now)
            wait("strip up")
        } finally { runOnMainSync { screen.layoutParams = whole }; settle() }
        fillsThePage("of the first size")
    }

    /** Display size, in the settings: the page keeps its pixels, not its points. */
    private fun viewDensity() = sameViews {
        val before = shell("wm density").lines().firstOrNull { "Override" in it }?.substringAfter(": ")?.trim()
        val old = page
        try {
            shell("wm density 320")
            until("the other density") { page.resources.displayMetrics.densityDpi == 320 }
            Thread.sleep(500); settle()
            check(!old.isDestroyed) { "the page was made again" }
            fillsThePage("at 320 dots")
        } finally {
            shell(if (before == null) "wm density reset" else "wm density $before")
            until("the first density") { page.resources.displayMetrics.densityDpi != 320 }
            Thread.sleep(500); settle()
        }
        fillsThePage("at the first density")
    }

    private fun viewBackground() = sameViews {
        runOnMainSync { page.moveTaskToBack(true) }
        wait("strip phase background"); wait("strip hidden")
        returnToPage()
        wait("strip phase active"); wait("strip visible")
        fillsThePage("after the background")
    }

    /** Closed or made again, by Android or by the user: the views are released while their page is still there, then made in the next one. */
    private fun viewClosed() {
        order("page living"); wait("strip attached")
        val (made, released) = Strip.made to Strip.released
        Received.clear()
        // A finger is still on the view.
        val now = SystemClock.uptimeMillis()
        touch(MotionEvent.ACTION_DOWN, 100f to 140f, start = now)
        wait("strip down")
        replaced { runOnMainSync { page.recreate() } }
        val heard = Received.all().filter { it.startsWith("strip") && "size" !in it && "visible" !in it && "hidden" !in it }
        check(heard.indexOf("strip cancel") in 0 until heard.indexOfFirst { it.startsWith("strip released") }) { "$heard" }
        check(heard.count { it == "strip detached" } == 1 && heard.count { it == "strip attached" } == 1) { "$heard" }
        check(heard.indexOfFirst { it.startsWith("strip released") } < heard.indexOf("strip attached")) { "released after the new page: $heard" }
        check(Strip.made == made + 1 && Strip.released == released + 1) { "${Strip.made - made} made, ${Strip.released - released} released" }
        fillsThePage("of the new page")
        // Closed for good, with the app still there: nothing is left, and the next page has its own.
        val old = page
        Received.clear()
        runOnMainSync { page.finish() }
        until("the end of the page") { old.isDestroyed }
        check(Strip.made == Strip.released && Card.count == 0) { "${Strip.made - Strip.released} strips and ${Card.count} cards in a closed page" }
        page = open()
        wait("phase active"); until("the new page on screen") { screen.width > 0 }
        Thread.sleep(500); settle()
        check(Strip.made == Strip.released + 1) { "${Strip.made - Strip.released} strips in the new page" }
        fillsThePage("opened again")
        order("page controls")
        check(Strip.made == Strip.released && Card.count == 0) { "a strip is left" }
    }

    private fun emptyPage() {
        order("page empty")
        expect(picture(), 30f, 120f, Color.WHITE, "a page with nothing")
        order("page controls")
        expect(picture(), 250f, 125f, 0xFFFF8D28.toInt(), "the page that came back")
    }

    private fun texts() {
        Received.clear()
        order("page texts")
        fun size(name: String) = wait("text $name").split(" ").let { it[2].toFloat() to it[3].toFloat() }
        val small = size("small")
        val large = size("large")
        check(abs(large.first / small.first - 2) < 0.1 && abs(large.second / small.second - 2) < 0.25) { "$small and $large" }
        check(size("bold").first > large.first) { "bold: ${size("bold")}" }
        check(abs(size("ones").first - size("eights").first) < 0.1) { "digits: ${size("ones")}, ${size("eights")}" }
        check(size("serif").first != large.first) { "serif: ${size("serif")}" }
        check(abs(size("missing").first - large.first) < 0.1) { "a missing font: ${size("missing")}" }
        check(size("lines").second > large.second * 2.5 && size("lines").first <= 100.5) { "lines: ${size("lines")}" }
        check(abs(size("cut").second - large.second) < 1 && size("cut").first <= 100.5) { "cut: ${size("cut")}" }
        check(abs(size("centered").first - size("trailing").first) <= 2 && size("centered").second == size("trailing").second) { "aligned: ${size("centered")}, ${size("trailing")}" }
        check(size("emoji").first > 40) { "emoji: ${size("emoji")}" }
        order("page controls")
    }

    private fun images() {
        Received.clear()
        order("page images")
        for ((name, size) in listOf("flag" to "40.0 20.0", "night" to "30.0 30.0", "mark" to "20.0 20.0", "Shapes/dot" to "10.0 10.0", "ring" to "16.0 16.0", "tablet" to "12.0 12.0", "vector" to "30.0 20.0", "My Big-Photo 2" to "48.0 32.0", "page" to "0.0 0.0", "camera" to "0.0 0.0", "turned" to "0.0 0.0", "wide" to "40.0 20.0", "no such image" to "0.0 0.0"))
            check(wait("image $name:") == "image $name: $size") { "${wait("image $name:")}, not $size" }
        val picture = picture()
        val red = Color.RED; val green = Color.GREEN; val blue = Color.BLUE; val orange = 0xFFFF8000.toInt(); val white = Color.WHITE
        // The left half, then the right one. This device takes the file of the "3x" screens.
        val cells = listOf(blue to Color.YELLOW, orange to orange, 0xFF8000FF.toInt().let { it to it }, red to white, 0xFF8C53A2.toInt() to white, green to green, blue to blue, red to red, red to blue, white to white, blue to green, white to white, red to red, Color.BLACK to white, 0xFFFFC080.toInt().let { it to it }, white to white, green to green, 0xFFDB5E1F.toInt() to 0xFF1B67D3.toInt())
        for ((index, halves) in cells.withIndex()) {
            val x = 10f + index % 6 * 50; val y = 100f + index / 6 * 50
            expect(picture, x + 8, y + 20, halves.first, "the left of image $index")
            expect(picture, x + 32, y + 20, halves.second, "the right of image $index")
        }
        // The edge of a slope is gray in every column of dots. In a drawing made larger and then reduced, most of them are only black and white.
        for ((x, y, size) in listOf(Triple(10f, 260f, 20), Triple(60f, 260f, 150), Triple(10f, 300f, 20))) {
            val dot = 1 / targetContext.resources.displayMetrics.density; val dots = (size / dot).toInt()
            val gray = (1 until dots - 1).count { column -> (0 until dots).any { Color.red(picture.at(x + (column + 0.5f) * dot, y + (it + 0.5f) * dot)) in 20..235 } }
            check(gray > dots * 0.8) { "a slope of $size points: $gray smooth columns out of $dots" }
        }
        // A gradient goes over the whole image.
        check(Color.red(picture.at(218f, 104f)) > 200 && Color.blue(picture.at(218f, 136f)) > 200) { "${name(picture.at(218f, 104f))} and ${name(picture.at(218f, 136f))}" }
        order("page controls")
    }

    /** To the third of a point, as Apple places them: `LineSamples` says where, and Apple's side checks it. */
    private fun lines() {
        Received.clear()
        order("page lines")
        wait("line 30:")
        val samples = Received.all().filter { it.startsWith("line ") }
        val wrong = samples.filter { sample -> sample.substringAfter(": ").split(" to ").map { side -> side.split(" ").map { it.toFloat() } }.let { (found, wanted) -> abs(found[0] - wanted[0]) > 0.35 || (1..3).any { abs(found[it] - wanted[it]) > 0.01 } } }
        check(wrong.isEmpty()) { wrong.joinToString("; ") }
        // "one two" is 67.7 wide, above "three four", 83 wide.
        val picture = picture()
        for ((y, start) in listOf(100f to 20f, 200f to 27.7f, 300f to 35.3f)) {
            val ink = (0 until 200).map { 10f + it * 0.5f }.filter { x -> (4 until 24).any { Color.red(picture.at(x, y + it)) < 128 } }
            check(abs(ink.first() - start) < 2 && abs(ink.last() - start - 67.7f) < 2) { "a line from ${ink.first()} to ${ink.last()}, not from $start" }
        }
        order("page controls")
    }

    /** As wide as Apple writes them: `FontSamples` says how much, and Apple's side checks it. */
    private fun fonts() {
        Received.clear()
        order("page fonts")
        wait("font 20:")
        val samples = Received.all().filter { it.startsWith("font ") }
        check(samples.size > 20) { "$samples" }
        val wrong = samples.filter { sample -> sample.split(" ").let { abs(it[2].toFloat() - it[3].toFloat()) > 1 } }
        check(wrong.isEmpty()) { "$wrong" }
        // A file that only starts like a font leaves the others alone.
        val folder = File(targetContext.cacheDir, "fonts").apply { deleteRecursively(); mkdirs() }
        val whole = File(targetContext.filesDir, "swiftui-resources/SalanganeTest-Bold.ttf")
        File(folder, "a.ttf").writeBytes(whole.readBytes().copyOf(200))
        whole.copyTo(File(folder, "b.ttf"))
        val kind = Class.forName("io.github.frankois944.salangane.Fonts")
        val few = kind.getDeclaredConstructor(File::class.java).apply { isAccessible = true }.newInstance(folder)
        val find = kind.getDeclaredMethod("find", String::class.java).apply { isAccessible = true }
        check(find.invoke(few, "Salangane Test") != null && find.invoke(few, "a") == null)
        order("page controls")
    }

    private fun back() {
        order("sheet")
        wait("sheet opened")
        Thread.sleep(600)
        check(looksLike(picture().at(100f, 600f), blue)) { "the sheet is ${name(picture().at(100f, 600f))}" }
        sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        wait("sheet closed")
        check(!page.isFinishing) { "the app is closed too" }
    }

    /** What the page asks Android to open, without opening it. */
    private fun asked(filter: IntentFilter, body: () -> Unit): Intent {
        var seen: Intent? = null
        val monitor = object : ActivityMonitor() { override fun onStartActivity(intent: Intent): ActivityResult { seen = intent; return ActivityResult(Activity.RESULT_OK, null) } }
        addMonitor(monitor)
        try { body(); until("a request to Android") { seen != null } } finally { removeMonitor(monitor) }
        return seen!!
    }
    private fun links() {
        val link = asked(IntentFilter()) { order("open https://example.com/a?b=c") }
        check(link.action == Intent.ACTION_VIEW && link.data == Uri.parse("https://example.com/a?b=c")) { "$link" }
        val settings = asked(IntentFilter()) { order("open app-settings:") }
        check(settings.action == android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS && settings.data?.schemeSpecificPart == targetContext.packageName) { "$settings" }
        // Nobody opens this one: the app must go on.
        order("open nothing-knows-this:a")
        check(!page.isFinishing)
    }
    @Suppress("DEPRECATION") private fun sharing() {
        val one = asked(IntentFilter()) { order("share a.txt") }.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)!!
        check(one.action == Intent.ACTION_SEND && one.type == "text/plain") { "$one" }
        val file = one.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)!!
        check(targetContext.contentResolver.openInputStream(file)!!.use { it.readBytes().decodeToString() } == "content") { "$file" }
        val two = asked(IntentFilter()) { order("share a.txt b.png") }.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)!!
        check(two.action == Intent.ACTION_SEND_MULTIPLE && two.type == "*/*" && two.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)?.size == 2) { "$two" }
    }
    private fun keptOn() {
        fun isOn() = page.window.attributes.flags and WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON != 0
        order("awake on"); check(isOn()) { "not kept on" }
        order("awake off"); check(!isOn()) { "still kept on" }
    }

    private fun internet() {
        val server = ServerSocket(0, 5, InetAddress.getByName("127.0.0.1"))
        thread(isDaemon = true) {
            while (!server.isClosed) runCatching { server.accept() }.onSuccess { socket -> thread(isDaemon = true) { socket.use {
                val path = it.getInputStream().bufferedReader().readLine().split(" ")[1]
                val body = when (path) { "/ok" -> byteArrayOf(0, -1, 65); "/missing" -> byteArrayOf(1); else -> { Thread.sleep(3000); byteArrayOf() } }
                it.getOutputStream().apply { write("HTTP/1.1 ${if (path == "/missing") "404 Not Found" else "200 OK"}\r\nContent-Length: ${body.size}\r\nConnection: close\r\n\r\n".toByteArray()); write(body); flush() }
            } } }
        }
        fun fetch(address: String): String { Received.clear(); order("fetch $address"); return wait("fetched").removePrefix("fetched ") }
        val address = "http://127.0.0.1:${server.localPort}"
        try {
            check(fetch("$address/ok") == "200 0,255,65") { wait("fetched") }
            check(fetch("$address/missing") == "404 1") { wait("fetched") }
            check(fetch("$address/slow") == "offline") { wait("fetched") }
        } finally { server.close() }
        check(fetch("$address/ok") == "offline") { "closed: ${wait("fetched")}" }
    }

    private fun printed() { order("print"); until("the text in Android's log") { "printed by Swift" in shell("logcat -d -s Swift") } }

    private fun checks() {
        Received.clear()
        order("checks")
        wait("checked", 20.0)
        val all = Received.all().filter { it.startsWith("check ") }
        val wrong = all.filter { "FAILED" in it }
        check(wrong.isEmpty() && all.size > 25) { "${all.size} checks, ${wrong.map { it.removePrefix("check FAILED ") }}" }
    }

    private fun darkTheme() {
        val before = shell("cmd uimode night").substringAfter(": ").trim()
        try {
            shell("cmd uimode night no"); settle()
            Received.clear()
            shell("cmd uimode night yes")
            check(wait("scheme") == "scheme dark") { wait("scheme") }
            Received.clear()
            shell("cmd uimode night no")
            check(wait("scheme") == "scheme light") { wait("scheme") }
        } finally { shell("cmd uimode night $before") }
        settle()
    }

    /** Dark icons on a light page, light icons on a dark one. */
    private fun barsAreDark() = page.window.insetsController!!.systemBarsAppearance.let { it and WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS == 0 && it and WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS == 0 }
    private fun forcedTheme() {
        val before = shell("cmd uimode night").substringAfter(": ").trim()
        fun device(night: String) { shell("cmd uimode night $night"); settle(); Thread.sleep(300) }
        fun force(theme: String, answer: String?) { Received.clear(); order("theme $theme"); if (answer != null) check(wait("scheme") == "scheme $answer") { wait("scheme") } }
        try {
            device("no")
            check(!barsAreDark()) { "dark bars on a light page" }
            order("page images")
            expect(picture(), 30f, 360f, 0xFFFF8000.toInt(), "the image of a light page")
            force("dark", "dark")
            until("dark bars") { barsAreDark() }
            // An image too, although the device is light.
            expect(picture(), 30f, 360f, 0xFF8000FF.toInt(), "the image of a page forced to dark")
            // The field: its prompt must be seen on the page, whatever the device.
            order("page controls"); tap(100f, 190f)
            until("the field") { field() != null }
            val field = field()!!
            // The gray Apple gives to a prompt on a dark page.
            check(field.currentHintTextColor == 0x4CEBEBF5) { "the prompt is ${Integer.toHexString(field.currentHintTextColor)}" }
            runOnMainSync { page.onBackPressed() }; settle()
            // The device changes: the app does not.
            Received.clear()
            device("yes"); device("no")
            check(Received.all().none { it.startsWith("scheme") } && barsAreDark()) { "the device wins: ${Received.all()}" }
            // A page made again by Android gets it back.
            replaced { runOnMainSync { page.recreate() } }
            until("dark bars on the new page") { barsAreDark() }
            device("yes")
            force("light", "light")
            until("light bars") { !barsAreDark() }
            force("device", "dark")
            until("the bars of the device") { barsAreDark() }
        } finally { order("theme device"); device(before) }
    }

    private fun rotation() {
        val same = page
        Received.clear()
        runOnMainSync { page.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_LANDSCAPE }
        try {
            val size = wait("size").split(" ")
            check(size[1].toInt() > size[2].toInt()) { "$size" }
            check(!same.isDestroyed) { "the page was recreated" }
        } finally {
            Received.clear()
            runOnMainSync { page.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT }
            wait("size"); Thread.sleep(800); settle()
        }
    }

    private fun returnToPage() {
        Received.clear()
        targetContext.startActivity(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER).setClassName(targetContext, page.componentName.className).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        wait("phase active")
        settle()
    }

    /** Android decides: the page closes or goes behind the others. Either way, the Swift app must still be there when the user comes back. */
    private fun backToHome() {
        val old = page
        Received.clear()
        runOnMainSync { page.onBackPressed() }
        wait("phase background")
        if (!old.isFinishing) return returnToPage()
        until("the end of the page") { old.isDestroyed }
        Received.clear()
        page = open()
        wait("phase active")
        until("the new page on screen") { screen.width > 0 }
        Thread.sleep(500); settle()
        check(Received.all().none { it == "ready" }) { "the Swift app started again" }
    }

    /** This device never asks for them: called by their name, only to see that each weight gives another drawing. */
    private fun oldFonts() {
        val kind = Class.forName("io.github.frankois944.salangane.Texts")
        val old = kind.getDeclaredMethod("legacy", Boolean::class.java, Int::class.java, Boolean::class.java).apply { isAccessible = true }
        val files = Class.forName("io.github.frankois944.salangane.Fonts")
        val texts = kind.getDeclaredConstructor(files).apply { isAccessible = true }.newInstance(files.getDeclaredConstructor(File::class.java).apply { isAccessible = true }.newInstance(targetContext.cacheDir))
        fun font(weight: Int, serif: Boolean = false, italic: Boolean = false) = old.invoke(texts, serif, weight, italic) as Typeface
        fun width(font: Typeface) = Paint().apply { typeface = font; textSize = 200f }.measureText("Hamburg")
        val widths = listOf(100, 300, 400, 500, 700, 900).map { width(font(it)) }
        check(widths.toSet().size >= 5 && widths.first() < widths.last()) { "widths by weight: $widths" }
        check(width(font(400, serif = true)) != widths[2]) { "serif" }
        check(font(700, serif = true, italic = true).let { it.isBold && it.isItalic } && font(400, italic = true).let { !it.isBold && it.isItalic }) { "italic" }
    }

    private fun background() {
        Received.clear()
        runOnMainSync { page.moveTaskToBack(true) }
        wait("phase background")
        returnToPage()
    }

    /** Another page of the app asks for the design of iOS 18: the same Swift app, already open, takes its colors. */
    private fun oldDesign() {
        // The second button, which is orange.
        fun shows(color: Int, what: String) = picture().at(250f, 125f).let { check(looksLike(it, color, 2)) { "$what is ${name(it)}, not ${name(color)}" } }
        order("page controls"); order("theme light")
        shows(0xFFFF8D28.toInt(), "the orange of Liquid Glass")
        val main = page
        try {
            page = startActivitySync(Intent().setClassName(targetContext, OldPage::class.java.name).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            until("the page of the old design") { screen.width > 0 }
            settle()
            shows(0xFFFF9500.toInt(), "the orange of iOS 18")
            order("theme dark")
            shows(0xFFFF9F0A.toInt(), "the dark orange of iOS 18")
        } finally {
            order("theme light")
            runOnMainSync { page.finish() }
            page = main
            settle()
            replaced { runOnMainSync { page.recreate() } }
        }
        shows(0xFFFF8D28.toInt(), "the orange of the first page")
        order("theme device")
    }

    /** What Android does when it lacks memory: a new page, the same Swift app. */
    private fun replaced(cause: () -> Unit) {
        val old = page
        val monitor = addMonitor(page.componentName.className, null, false)
        cause()
        page = waitForMonitorWithTimeout(monitor, 8000) ?: throw AssertionError("no new page")
        removeMonitor(monitor)
        until("the end of the old page") { old.isDestroyed }
        until("the new page on screen") { screen.width > 0 }
        Thread.sleep(500); settle()
    }
    private fun recreated() {
        order("page controls")
        Received.clear()
        tap(70f, 125f)
        val count = wait("tap").removePrefix("tap ").toInt()
        val color = picture().at(70f, 125f)
        replaced { runOnMainSync { page.recreate() } }
        check(Received.all().none { it == "ready" }) { "the Swift app started again" }
        expect(picture(), 70f, 125f, color, "the button of the new page")
        // The texts too are still known, by their numbers.
        tap(70f, 125f)
        wait("tap ${count + 1}")
        order("page texts")
        check((20 until 80).any { Color.red(picture().at(it.toFloat(), 90f)) < 150 }) { "no text on the new page" }
        order("page images")
        replaced { runOnMainSync { page.recreate() } }
        expect(picture(), 118f, 120f, 0xFF8000FF.toInt(), "an image of the new page")
        order("page controls")
    }

    private fun language() {
        if (Build.VERSION.SDK_INT < 33) return
        val manager = targetContext.getSystemService(LocaleManager::class.java)
        order("language"); check(wait("language") == "language Hello, Ana! 1 apple") { wait("language") }
        try {
            replaced { runOnMainSync { manager.applicationLocales = LocaleList.forLanguageTags("fr") } }
            Received.clear()
            order("language")
            check(wait("language") == "language Bonjour, Ana ! 1 pomme") { wait("language") }
        } finally { replaced { runOnMainSync { manager.applicationLocales = LocaleList.getEmptyLocaleList() } } }
    }
}

/** The same app, in the design from before Liquid Glass. */
class OldPage : SwiftUIPage("TestApp") { override val liquidGlass get() = false }
