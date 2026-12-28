import AndroidSDK
import Foundation
import JavaUtil
import KotlinImporter
import SalanganeKotlin

/// The Swift side of Kotlin: what `importKotlin` wrote, and the callbacks.
enum Checks {
    private static func check(_ name: String, _ isRight: Bool) { report("check \(isRight ? "passed" : "FAILED") \(name)") }
    /// Says when nobody retains it any more.
    private final class Witness: @unchecked Sendable { let log: Log; init(_ log: Log) { self.log = log }; deinit { log.add("gone") } }
    private final class Log: @unchecked Sendable { private let lock = NSLock(); private var kept: [String] = []; func add(_ word: String) { lock.withLock { kept.append(word) } }; var words: [String] { lock.withLock { kept } } }

    static func run() async {
        Overridden.check { check($0, $1) }
        let shapes = Shapes(3)
        check("values of every type", shapes.numbers(1, 2, 1.5, 2.5, true) == "1 2 1.5 2.5 true")
        check("two constructors", Shapes("four").current() == 4)
        shapes.setName("🐦 é")
        check("property", shapes.getName() == "🐦 é" && !shapes.isEmpty())
        check("optional", shapes.maybe("é") == "É" && shapes.maybe("") == "")
        check("same name, other type", shapes.same(1 as Int32) == "int 1" && shapes.same("a") == "text a")
        check("bytes", shapes.reversed([1, 2, -3]) == [-3, 2, 1])
        check("list", shapes.words().map { list in (0..<list.size()).map { list.get($0)?.toString() ?? "" } } == ["a", "é", "🐦"])
        check("object", shapes.next()?.next()?.current() == 5)
        check("static function", (try? JavaClass<Single>().answer()) == 42)
        do { _ = try shapes.fail(); check("error", false) } catch { check("error", "\(error)".contains("no way")) }

        android()
        subjects()
        abstractClasses(shapes)

        let log = Log()
        let listener: Shapes.Listener = callback { name, values in
            log.add("\(name) \(values.count)")
            switch name {
            case "accepts": return JavaBoolean(values[0]?.toString() == "a" && values[1]?.as(JavaInteger.self)?.intValue() == 3)
            case "title": return JavaString("title")
            default: return nil
            }
        }
        check("interface answered by Swift", shapes.ask(listener) == "true false title" && log.words == ["changed 0", "accepts 2", "accepts 2", "title 0"])
        let silent: Shapes.Listener = callback { (_: [JavaObject?]) in }
        // Java refuses "nothing" where it expects a boolean.
        check("no answer", shapes.ask(silent) == "false false null")
        check("what every object has", shapes.identity(silent))
        forgotten(shapes, log)
        for _ in 0..<20 where !log.words.contains("gone") { shapes.collect() }
        check("a forgotten callback is released", log.words.contains("gone"))

        check("suspend, right away", (try? await awaitResult { shapes.now("a", $0 as Continuation<JavaObject>?) })?.toString() == "now a")
        check("suspend, later", (try? await awaitResult { shapes.later("a", $0 as Continuation<JavaObject>?) })?.toString() == "later a")
        do { _ = try await awaitResult { try shapes.broken($0 as Continuation<JavaObject>?) }; check("suspend, error", false) } catch { check("suspend, error", "\(error)".contains("broken")) }
        // The call itself can fail, before Kotlin has a chance to answer.
        do { _ = try await awaitResult { (_: Continuation<JavaObject>) in _ = try shapes.fail(); return nil }; check("suspend, error at once", false) } catch { check("suspend, error at once", "\(error)".contains("no way")) }
    }
    /// Android itself, called without any Kotlin.
    private static func android() {
        check("Android, static function", (try? JavaClass<BluetoothAdapter>().checkBluetoothAddress("00:43:A8:23:10:F0")) == true)
        check("Android, nested class", ((try? JavaClass<Build.VERSION>().SDK_INT) ?? 0) >= 24)
        let context = try? JavaClass<Salangane>().getContext()
        check("Android, service", context?.getSystemService("bluetooth")?.as(BluetoothManager.self) != nil)
        let log = Log()
        let answer: Handler.Callback = callback { name, values in
            log.add("\(name) \(values.first??.as(Message.self) != nil)")
            return JavaBoolean(true)
        }
        // Android itself calls the interface, right away.
        Handler(try? JavaClass<Looper>().getMainLooper(), answer).dispatchMessage(try? JavaClass<Message>().obtain())
        check("Android, interface answered by Swift", log.words == ["handleMessage true"])
        let id = "0000180f-0000-1000-8000-00805f9b34fb"
        check("a class of Java", (try? JavaClass<JavaUUID>().fromString(id))?.toString() == id)
    }
    /// What `.bluetooth`, `.wifi`, `.audio` and `.video` bring, without any permission: the functions an app starts with.
    private static func subjects() {
        let context = try? JavaClass<Salangane>().getContext()
        let id = try? JavaClass<ParcelUuid>().fromString("0000180f-0000-1000-8000-00805f9b34fb")
        check("Bluetooth, a filter", ScanFilter.Builder().setServiceUuid(id)?.build()?.getServiceUuid()?.equals(id) == true)
        let scan: ScanCallback = callback { (_: [JavaObject?]) in }
        check("Bluetooth, the answer to a scan", scan.as(JavaObject.self) != nil)

        check("Wi-Fi, service", context?.getSystemService("wifi")?.as(WifiManager.self) != nil)
        check("Wi-Fi, level", (try? JavaClass<WifiManager>().calculateSignalLevel(-100, 5)) == 0)
        check("Wi-Fi, connection", context?.getSystemService("connectivity")?.as(ConnectivityManager.self) != nil)
        // Not abstract, but there to be replaced. Registering it would need a permission this app does not have.
        let log = Log()
        let network: ConnectivityManager.NetworkCallback = callback { name, _ in
            log.add(name)
            return nil
        }
        network.onLost(nil)
        check("Wi-Fi, the answer of the network", log.words == ["onLost"])

        let sound = context?.getSystemService("audio")?.as(AudioManager.self)
        check("audio, volume", (sound?.getStreamMaxVolume(3) ?? 0) > 0)
        // 44100 per second, one channel, 16 bits.
        check("audio, size of what is played", ((try? JavaClass<AudioTrack>().getMinBufferSize(44100, 4, 2)) ?? 0) > 0)

        let format = try? JavaClass<MediaFormat>().createVideoFormat("video/avc", 320, 240)
        check("video, format", format?.getInteger("width") == 320)
        check("video, decoder", MediaCodecList(0).findDecoderForFormat(format).isEmpty == false)
        let player = MediaPlayer()
        check("video, player", !player.isPlaying())
        player.release()
    }
    /// Android's abstract classes: Swift answers through the subclass the build wrote.
    private static func abstractClasses(_ shapes: Shapes) {
        let log = Log()
        let gatt: BluetoothGattCallback = callback { name, values in
            log.add("\(name) \(values.count) \(values.last??.as(JavaInteger.self)?.intValue() ?? -1)")
            return nil
        }
        gatt.onServicesDiscovered(nil, 5)
        gatt.onMtuChanged(nil, 23, 0)
        check("abstract class, no answer expected", log.words == ["onServicesDiscovered 2 5", "onMtuChanged 3 0"])

        let drawable: Drawable = callback { name, _ in name == "getIntrinsicWidth" ? JavaInteger(42) : nil }
        // Android's own function, which asks for the width.
        check("abstract class, answered by Swift", drawable.getMinimumWidth() == 42)
        check("abstract class, Android's own answer", drawable.getIntrinsicHeight() == -1)
        check("abstract class, no answer at all", drawable.getOpacity() == 0)
        // A number of each size, when neither Swift nor Android has an answer.
        let cursor: AbstractCursor = callback { name, _ in name == "getDouble" ? JavaDouble(1.5) : nil }
        check("abstract class, numbers", cursor.getLong(0) == 0 && cursor.getFloat(0) == 0 && cursor.getDouble(0) == 1.5)
        check("abstract class, what every object has", drawable.equals(drawable) && !drawable.equals(gatt))

        // Java's own, with a constructor only its children see, and a function that comes from an interface.
        let runs = Log()
        let task: TimerTask = callback { name, _ in
            runs.add(name)
            return nil
        }
        task.run()
        check("abstract class of Java", !task.cancel() && runs.words == ["run", "cancel"])

        do {
            _ = try JavaClass<SwiftCallback>().forInterface("android.os.Handler", 0)
            check("a class that is not abstract", false)
        } catch { check("a class that is not abstract", "\(error)".contains("Swift cannot answer for android.os.Handler")) }

        forgottenClass(log)
        for _ in 0..<20 where !log.words.contains("gone") { shapes.collect() }
        check("a forgotten subclass is released", log.words.contains("gone"))
    }
    private static func forgottenClass(_ log: Log) {
        let witness = Witness(log)
        let gatt: BluetoothGattCallback = callback { (_: [JavaObject?]) in _ = witness }
        gatt.onServicesDiscovered(nil, 0)
    }
    /// In a function of its own: Swift lets go of the object on the way out.
    private static func forgotten(_ shapes: Shapes, _ log: Log) {
        let witness = Witness(log)
        let listener: Shapes.Listener = callback { (_: [JavaObject?]) in _ = witness }
        _ = shapes.ask(listener)
    }
}
