import Android
import CJNI
import CoreGraphics
import SwiftUI

// The bridge between Kotlin and Swift. Kotlin asks for a frame and passes the fingers on; Swift returns a list of drawings.
// The other way round, Swift only calls `AndroidSystem` (Kotlin) from the main thread.

public typealias Env = UnsafeMutablePointer<JNIEnv?>

extension Env {
    fileprivate var jni: JNINativeInterface { pointee!.pointee }

    /// In UTF-16, like Java: the other way (UTF-8) damages some characters.
    fileprivate func text(_ value: jstring?) -> String {
        guard let value else { return "" }
        let count = Int(jni.GetStringLength!(self, value))
        let units = [UInt16](unsafeUninitializedCapacity: count) { target, size in
            if count > 0 { jni.GetStringRegion!(self, value, 0, jsize(count), target.baseAddress) }
            size = count
        }
        return String(decoding: units, as: UTF16.self)
    }
    fileprivate func string(_ text: String) -> jstring? {
        let units = Array(text.utf16)
        return units.withUnsafeBufferPointer { jni.NewString!(self, $0.baseAddress ?? UnsafePointer(bitPattern: 8)!, jsize($0.count)) }
    }
    fileprivate func ints(_ values: [Int32]) -> jintArray? {
        guard let array = jni.NewIntArray!(self, jsize(values.count)) else { return nil }
        jni.SetIntArrayRegion!(self, array, 0, jsize(values.count), values)
        return array
    }
}

/// What Kotlin can do for Swift: the `AndroidSystem` class.
@MainActor private final class Machine {
    static var shared: Machine!
    private let machine: UnsafeMutablePointer<JavaVM?>, target: jobject
    private var methods: [String: jmethodID] = [:]
    static var host: SwiftUI.Host?

    init(_ env: Env, _ object: jobject) {
        var vm: UnsafeMutablePointer<JavaVM?>?
        _ = env.jni.GetJavaVM!(env, &vm)
        machine = vm!
        target = env.jni.NewGlobalRef!(env, object)!
        let type = env.jni.GetObjectClass!(env, object)!
        for (name, signature) in [("measure", "(Ljava/lang/String;[IFII)[F"), ("forget", "(I)V"), ("open", "(Ljava/lang/String;)V"), ("keepAwake", "(Z)V"),
                                  ("share", "(Ljava/lang/String;)V"), ("edit", "(Ljava/lang/String;Ljava/lang/String;FFFFFII)V"), ("stopEditing", "()V"),
                                  ("requestFrame", "()V"), ("forceTheme", "(I)V"), ("nameFont", "(ILjava/lang/String;)V"), ("findImage", "(Ljava/lang/String;Z)[F"), ("fetch", "(JLjava/lang/String;D)V"),
                                  ("measureView", "(IFF)[F"), ("placeViews", "([I)V"), ("removeView", "(I)V"), ("giveFinger", "(II)Z"), ("takeFingers", "(I)V")] {
            methods[name] = env.jni.GetMethodID!(env, type, name, signature)
        }
        env.jni.DeleteLocalRef!(env, type)
    }
    /// The page changed: Android recreated it, and the old one must not stay in memory.
    func forget() { env.jni.DeleteGlobalRef!(env, target) }
    private var env: Env {
        var env: UnsafeMutableRawPointer?
        _ = machine.pointee!.pointee.GetEnv!(machine, &env, JNI_VERSION_1_6)
        return env!.assumingMemoryBound(to: JNIEnv?.self)
    }
    enum Argument { case text(String), ints([Int32]), int(Int32), long(Int64), float(CGFloat), double(Double), bool(Bool) }
    private func with<T>(_ arguments: [Argument], _ body: (Env, UnsafePointer<jvalue>) -> T) -> T {
        let env = env
        // Everything created here is released on the way out: otherwise, a long drawing would fill Java's table.
        _ = env.jni.PushLocalFrame!(env, 16)
        defer { _ = env.jni.PopLocalFrame!(env, nil) }
        let values = arguments.map { argument -> jvalue in
            switch argument {
            case .text(let text): jvalue(l: env.string(text))
            case .ints(let ints): jvalue(l: env.ints(ints))
            case .int(let int): jvalue(i: int)
            case .long(let long): jvalue(j: long)
            case .float(let float): jvalue(f: Float(float))
            case .double(let double): jvalue(d: double)
            case .bool(let bool): jvalue(z: bool ? 1 : 0)
            }
        } + [jvalue(j: 0)]
        return values.withUnsafeBufferPointer { body(env, $0.baseAddress!) }
    }
    func call(_ name: String, _ arguments: Argument...) { with(arguments) { env, values in env.jni.CallVoidMethodA!(env, target, methods[name]!, values) } }

    func measure(_ runs: [Platform.TextRun], _ width: CGFloat, _ lines: Int, _ alignment: Int) -> Platform.TextMeasure {
        var words: [Int32] = []
        for run in runs { words += [Int32(run.text.utf16.count), Int32(bitPattern: Float(run.size).bitPattern), run.weight, run.style, run.color, Int32(bitPattern: Float(run.leading).bitPattern)] }
        return with([.text(runs.map(\.text).joined()), .ints(words), .float(width.isFinite ? width : -1), .int(Int32(lines)), .int(Int32(alignment))]) { env, values in
            guard let array = env.jni.CallObjectMethodA!(env, target, methods["measure"]!, values) else { return .init(id: 0, width: 0, height: 0, firstBaseline: 0, lastBaseline: 0, isCut: false) }
            return withUnsafeTemporaryAllocation(of: Float.self, capacity: 6) { m in
                env.jni.GetFloatArrayRegion!(env, array, 0, 6, m.baseAddress)
                return .init(id: Int32(m[0]), width: CGFloat(m[1]), height: CGFloat(m[2]), firstBaseline: CGFloat(m[3]), lastBaseline: CGFloat(m[4]), isCut: m[5] != 0)
            }
        }
    }

    func findImage(_ name: String, _ isDark: Bool) -> Platform.ImageMeasure? {
        with([.text(name), .bool(isDark)]) { env, values in
            guard let array = env.jni.CallObjectMethodA!(env, target, methods["findImage"]!, values) else { return nil }
            return withUnsafeTemporaryAllocation(of: Float.self, capacity: 4) { m in
                env.jni.GetFloatArrayRegion!(env, array, 0, 4, m.baseAddress)
                return .init(id: Int32(m[0]), width: CGFloat(m[1]), height: CGFloat(m[2]), isTemplate: m[3] != 0)
            }
        }
    }

    /// A side Swift says nothing about is negative. One without end stays so, in both directions.
    func measureView(_ id: Int32, _ proposal: ProposedViewSize) -> CGSize {
        with([.int(id), .float(proposal.width ?? -1), .float(proposal.height ?? -1)]) { env, values in
            guard let array = env.jni.CallObjectMethodA!(env, target, methods["measureView"]!, values) else { return .zero }
            return withUnsafeTemporaryAllocation(of: Float.self, capacity: 2) { m in
                env.jni.GetFloatArrayRegion!(env, array, 0, 2, m.baseAddress)
                return CGSize(width: CGFloat(m[0]), height: CGFloat(m[1]))
            }
        }
    }
    func placeViews(_ views: [Platform.PlacedView]) {
        call("placeViews", .ints(views.flatMap { view in
            let m = view.matrix
            return [view.id] + [m.a, m.b, m.c, m.d, m.tx, m.ty, view.size.width, view.size.height].map { Int32(bitPattern: Float($0).bitPattern) }
        }))
    }
    func giveFinger(_ view: Int32, _ finger: Int) -> Bool { with([.int(view), .int(Int32(finger))]) { env, values in env.jni.CallBooleanMethodA!(env, target, methods["giveFinger"]!, values) != 0 } }

    func fillPlatform() {
        let platform = Platform.shared
        platform.measureText = measure
        platform.forgetText = { self.call("forget", .int($0)) }
        platform.openURL = { self.call("open", .text($0.absoluteString)) }
        platform.keepAwake = { self.call("keepAwake", .bool($0)) }
        platform.share = { self.call("share", .text($0.map(\.path).joined(separator: "\n"))) }
        platform.editText = { _, text, prompt, frame, size, color, promptColor in
            self.call("edit", .text(text), .text(prompt), .float(frame.minX), .float(frame.minY), .float(frame.width), .float(frame.height), .float(size), .int(color), .int(promptColor))
        }
        platform.stopEditing = { _ in self.call("stopEditing") }
        platform.requestFrame = { self.call("requestFrame") }
        platform.forceTheme = { self.call("forceTheme", .int($0 == .dark ? 2 : $0 == .light ? 1 : 0)) }
        platform.findImage = findImage
        platform.nameFont = { self.call("nameFont", .int($0), .text($1)) }
        platform.measureView = measureView
        platform.placeViews = placeViews
        platform.removeView = { self.call("removeView", .int($0)) }
        platform.giveFinger = giveFinger
        platform.takeFingers = { self.call("takeFingers", .int($0)) }
        Network.fetch = { url, seconds, answer in
            Task { @MainActor in
                Requests.last += 1
                Requests.waiting[Requests.last] = answer
                Machine.shared.call("fetch", .long(Requests.last), .text(url), .double(seconds))
            }
        }
    }
}

@MainActor private enum Requests {
    static var last: Int64 = 0
    static var waiting: [Int64: @Sendable (Int, Data) -> Void] = [:]
}

/// Kotlin only calls these functions from the main thread, which is also Swift's main thread.
private func onMain<T>(_ body: @MainActor () -> T) -> T {
    nonisolated(unsafe) var result: T?
    MainActor.assumeIsolated { result = body() }
    return result!
}
@MainActor private var host: SwiftUI.Host? { Machine.host }

/// `library`: the app's library, which holds its `@main`. `languages`: those of the device, the preferred one first.
@_cdecl("Java_io_github_frankois944_salangane_Bridge_prepare")
public func prepare(_ env: Env, _: jobject, _ system: jobject, _ library: jstring, _ files: jstring, _ cache: jstring, _ resources: jstring, _ languages: jstring) {
    Folders.files = URL(filePath: env.text(files))
    Folders.cache = URL(filePath: env.text(cache))
    Folders.resources = URL(filePath: env.text(resources))
    // Foundation looks there for the temporary folder.
    setenv("TMPDIR", env.text(cache), 1)
    let library = "lib\(env.text(library)).so", languages = env.text(languages).split(separator: ",").map(String.init)
    nonisolated(unsafe) let env = env, system = system
    onMain {
        let old = Machine.shared
        Machine.shared = Machine(env, system)
        Machine.shared.fillPlatform()
        old?.forget()
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: .documentsDirectory, withIntermediateDirectories: true)
        var catalogs: [String: Data] = [:]
        for url in (try? FileManager.default.contentsOfDirectory(at: Folders.resources, includingPropertiesForKeys: nil)) ?? [] where url.pathExtension == "xcstrings" {
            catalogs[url.deletingPathExtension().lastPathComponent] = try? Data(contentsOf: url)
        }
        Catalog.install(catalogs, languages: languages)
        // A recreated page finds the app where it was, in the current language.
        if let host { host.update { $0.locale = Catalog.locale }; host.remakeViews(); host.redraw(); return }
        print_to_log()
        listen_to_main_queue()
        // `@main` generates a `main` function, as on iPad; here, it only says which app it is.
        guard let handle = dlopen(library, RTLD_NOW | RTLD_NOLOAD), let start = dlsym(handle, "main") else { fatalError("\(library) has no app marked @main") }
        _ = unsafeBitCast(start, to: (@convention(c) (Int32, UnsafeMutableRawPointer?) -> Int32).self)(0, nil)
    }
}

/// `textScale`: the text size chosen in the system settings. `isGlass`: the design the page asks for.
@_cdecl("Java_io_github_frankois944_salangane_Bridge_resize")
public func resize(_: Env, _: jobject, _ width: jfloat, _ height: jfloat, _ left: jfloat, _ top: jfloat, _ right: jfloat, _ bottom: jfloat, _ isStill: jboolean, _ isDark: jboolean, _ isGlass: jboolean, _ textScale: jfloat) {
    let size = CGSize(width: CGFloat(width), height: CGFloat(height))
    let safe = EdgeInsets(top: CGFloat(top), leading: CGFloat(left), bottom: CGFloat(bottom), trailing: CGFloat(right))
    onMain {
        let look = SystemLook(isDark: isDark != 0, reducesMotion: isStill != 0, textScale: CGFloat(textScale), hasLiquidGlass: isGlass != 0)
        if let host { host.resize(size, safeArea: safe); host.follow(look) } else {
            guard let root = Launch.root else { fatalError("No app: `App.main()` was not called") }
            Machine.host = SwiftUI.Host(root, size: size, safeArea: safe, look: look) { $0.locale = Catalog.locale }
        }
        Platform.shared.requestFrame()
    }
}

/// The first number says whether another frame will be needed; the drawings follow, only if they changed.
@_cdecl("Java_io_github_frankois944_salangane_Bridge_image")
public func image(_ env: Env, _: jobject, _ time: jdouble) -> jintArray? {
    nonisolated(unsafe) let env = env
    return onMain {
        guard let host else { return nil }
        let (drawing, goesOn) = host.frame(at: time)
        guard let array = env.jni.NewIntArray!(env, jsize(1 + (drawing?.count ?? 0))) else { return nil }
        var first: jint = goesOn ? 1 : 0
        env.jni.SetIntArrayRegion!(env, array, 0, 1, &first)
        if let drawing { env.jni.SetIntArrayRegion!(env, array, 1, jsize(drawing.count), drawing) }
        return array
    }
}

/// `kind`: 0 down, 1 moved, 2 up, 3 taken back by the system.
@_cdecl("Java_io_github_frankois944_salangane_Bridge_finger")
public func finger(_: Env, _: jobject, _ kind: jint, _ id: jint, _ x: jfloat, _ y: jfloat, _ time: jdouble) {
    let point = CGPoint(x: CGFloat(x), y: CGFloat(y))
    onMain {
        guard let touches = host?.fingers else { return }
        switch kind {
        case 0: touches.down(Int(id), point, at: time)
        case 1: touches.move([(id: Int(id), p: point)], at: time)
        case 2: touches.up(Int(id), point, at: time)
        default: touches.cancel()
        }
        Platform.shared.requestFrame()
    }
}

@_cdecl("Java_io_github_frankois944_salangane_Bridge_back")
public func back(_: Env, _: jobject) -> jboolean { onMain { host?.goBack() == true ? 1 : 0 } }
@_cdecl("Java_io_github_frankois944_salangane_Bridge_typed")
public func typed(_ env: Env, _: jobject, _ text: jstring) { let text = env.text(text); onMain { host?.typed(text) } }
@_cdecl("Java_io_github_frankois944_salangane_Bridge_submitted")
public func submitted(_: Env, _: jobject) { onMain { host?.submitted() } }

/// 0: in the background, 1: visible but not in front, 2: in front.
@_cdecl("Java_io_github_frankois944_salangane_Bridge_phase")
public func phase(_: Env, _: jobject, _ phase: jint) {
    onMain {
        host?.update { $0.scenePhase = phase == 2 ? .active : phase == 1 ? .inactive : .background }
        if phase == 0 { host?.catchUp() }
    }
}

@_cdecl("Java_io_github_frankois944_salangane_Bridge_answer")
public func answer(_ env: Env, _: jobject, _ id: jlong, _ status: jint, _ body: jbyteArray?) {
    var data = Data()
    if let body {
        data = Data(count: Int(env.jni.GetArrayLength!(env, body)))
        let count = jsize(data.count)
        data.withUnsafeMutableBytes { env.jni.GetByteArrayRegion!(env, body, 0, count, $0.bindMemory(to: jbyte.self).baseAddress) }
    }
    onMain { Requests.waiting.removeValue(forKey: id)?(Int(status), data) }
}

/// Android closes the page: its views are released while it is still there.
@_cdecl("Java_io_github_frankois944_salangane_Bridge_close")
public func close(_: Env, _: jobject) { onMain { host?.releaseViews() } }
/// An Android view wants another size.
@_cdecl("Java_io_github_frankois944_salangane_Bridge_viewResized")
public func viewResized(_: Env, _: jobject, _ id: jint) { onMain { host?.viewResized(id) } }
/// An Android view asks to keep its fingers, or no longer does.
@_cdecl("Java_io_github_frankois944_salangane_Bridge_keepFingers")
public func keepFingers(_: Env, _: jobject, _ areKept: jboolean) { onMain { host?.fingers.keep(areKept != 0) } }
