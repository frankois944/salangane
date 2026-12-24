import Android
import CJNI
import CoreGraphics
import SwiftUI

// Le passage entre Kotlin et Swift. Kotlin demande une image et passe les doigts ; Swift lui rend une liste de dessins.
// Dans l'autre sens, Swift n'appelle `Systeme` (Kotlin) que depuis le fil de l'écran.

public typealias Env = UnsafeMutablePointer<JNIEnv?>

extension Env {
    fileprivate var jni: JNINativeInterface { pointee!.pointee }

    /// En UTF-16, comme Java : l'autre chemin (UTF-8) abîme certains caractères.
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

/// Ce que Kotlin sait faire pour Swift : la classe `Systeme`.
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
        for (name, signature) in [("mesurer", "(Ljava/lang/String;[IFII)[F"), ("oublier", "(I)V"), ("ouvrir", "(Ljava/lang/String;)V"), ("veiller", "(Z)V"),
                                  ("partager", "(Ljava/lang/String;)V"), ("editer", "(Ljava/lang/String;Ljava/lang/String;FFFFFI)V"), ("finirSaisie", "()V"),
                                  ("demanderImage", "()V"), ("nommerPolice", "(ILjava/lang/String;)V"), ("chercher", "(JLjava/lang/String;D)V")] {
            methods[name] = env.jni.GetMethodID!(env, type, name, signature)
        }
        env.jni.DeleteLocalRef!(env, type)
    }
    /// La page a changé : Android l'a refaite, et l'ancienne ne doit pas rester en mémoire.
    func forget() { env.jni.DeleteGlobalRef!(env, target) }
    private var env: Env {
        var env: UnsafeMutableRawPointer?
        _ = machine.pointee!.pointee.GetEnv!(machine, &env, JNI_VERSION_1_6)
        return env!.assumingMemoryBound(to: JNIEnv?.self)
    }
    enum Argument { case text(String), ints([Int32]), int(Int32), long(Int64), float(CGFloat), double(Double), bool(Bool) }
    private func with<T>(_ arguments: [Argument], _ body: (Env, UnsafePointer<jvalue>) -> T) -> T {
        let env = env
        // Tout ce qui est créé ici s'efface à la sortie : sans cela, un long dessin remplirait la table de Java.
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
        for run in runs { words += [Int32(run.text.utf16.count), Int32(bitPattern: Float(run.size).bitPattern), run.weight, run.style, run.color] }
        return with([.text(runs.map(\.text).joined()), .ints(words), .float(width.isFinite ? width : -1), .int(Int32(lines)), .int(Int32(alignment))]) { env, values in
            guard let array = env.jni.CallObjectMethodA!(env, target, methods["mesurer"]!, values) else { return .init(id: 0, width: 0, height: 0, firstBaseline: 0, lastBaseline: 0, isCut: false) }
            return withUnsafeTemporaryAllocation(of: Float.self, capacity: 6) { m in
                env.jni.GetFloatArrayRegion!(env, array, 0, 6, m.baseAddress)
                return .init(id: Int32(m[0]), width: CGFloat(m[1]), height: CGFloat(m[2]), firstBaseline: CGFloat(m[3]), lastBaseline: CGFloat(m[4]), isCut: m[5] != 0)
            }
        }
    }

    func fillPlatform() {
        let platform = Platform.shared
        platform.measureText = measure
        platform.forgetText = { self.call("oublier", .int($0)) }
        platform.openURL = { self.call("ouvrir", .text($0.absoluteString)) }
        platform.keepAwake = { self.call("veiller", .bool($0)) }
        platform.share = { self.call("partager", .text($0.map(\.path).joined(separator: "\n"))) }
        platform.editText = { _, text, prompt, frame, size, color, _ in
            self.call("editer", .text(text), .text(prompt), .float(frame.minX), .float(frame.minY), .float(frame.width), .float(frame.height), .float(size), .int(color))
        }
        platform.stopEditing = { _ in self.call("finirSaisie") }
        platform.requestFrame = { self.call("demanderImage") }
        platform.nameFont = { self.call("nommerPolice", .int($0), .text($1)) }
        Network.fetch = { url, seconds, answer in
            Task { @MainActor in
                Requests.last += 1
                Requests.waiting[Requests.last] = answer
                Machine.shared.call("chercher", .long(Requests.last), .text(url), .double(seconds))
            }
        }
    }
}

@MainActor private enum Requests {
    static var last: Int64 = 0
    static var waiting: [Int64: @Sendable (Int, Data) -> Void] = [:]
}

/// Kotlin n'appelle ces fonctions que depuis le fil de l'écran, qui est aussi le fil principal de Swift.
private func onMain<T>(_ body: @MainActor () -> T) -> T {
    nonisolated(unsafe) var result: T?
    MainActor.assumeIsolated { result = body() }
    return result!
}
@MainActor private var host: SwiftUI.Host? { Machine.host }

/// `library` : la bibliothèque de l'app, où se trouve son `@main`. `languages` : celles de l'appareil, la préférée d'abord.
@_cdecl("Java_io_github_frankois944_salangane_Pont_preparer")
public func prepare(_ env: Env, _: jobject, _ system: jobject, _ library: jstring, _ files: jstring, _ cache: jstring, _ resources: jstring, _ languages: jstring) {
    Folders.files = URL(filePath: env.text(files))
    Folders.cache = URL(filePath: env.text(cache))
    Folders.resources = URL(filePath: env.text(resources))
    // Foundation cherche là le dossier des fichiers de passage.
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
        // Une page refaite retrouve l'app là où elle en était, dans la langue du moment.
        if let host { host.update { $0.locale = Catalog.locale }; host.redraw(); return }
        ecouter_file_principale()
        // `@main` fabrique une fonction `main`, comme sur l'iPad ; ici, elle ne fait que dire quelle est l'app.
        guard let handle = dlopen(library, RTLD_NOW | RTLD_NOLOAD), let start = dlsym(handle, "main") else { fatalError("\(library) n'a pas d'app marquée @main") }
        _ = unsafeBitCast(start, to: (@convention(c) (Int32, UnsafeMutableRawPointer?) -> Int32).self)(0, nil)
    }
}

/// `textScale` : la taille de texte choisie dans les réglages du système.
@_cdecl("Java_io_github_frankois944_salangane_Pont_taille")
public func resize(_: Env, _: jobject, _ width: jfloat, _ height: jfloat, _ left: jfloat, _ top: jfloat, _ right: jfloat, _ bottom: jfloat, _ isStill: jboolean, _ isDark: jboolean, _ textScale: jfloat) {
    let size = CGSize(width: CGFloat(width), height: CGFloat(height))
    let safe = EdgeInsets(top: CGFloat(top), leading: CGFloat(left), bottom: CGFloat(bottom), trailing: CGFloat(right))
    onMain {
        let look = SystemLook(isDark: isDark != 0, reducesMotion: isStill != 0, textScale: CGFloat(textScale))
        if let host { host.resize(size, safeArea: safe); host.follow(look) } else {
            guard let root = Launch.root else { fatalError("Aucune app : `App.main()` n'a pas été appelé") }
            Machine.host = SwiftUI.Host(root, size: size, safeArea: safe, look: look) { $0.locale = Catalog.locale }
        }
        Platform.shared.requestFrame()
    }
}

/// Le premier nombre dit s'il faudra une autre image ; les dessins suivent, seulement s'ils ont changé.
@_cdecl("Java_io_github_frankois944_salangane_Pont_image")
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

/// `kind` : 0 posé, 1 déplacé, 2 levé, 3 repris par le système.
@_cdecl("Java_io_github_frankois944_salangane_Pont_doigt")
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

@_cdecl("Java_io_github_frankois944_salangane_Pont_retour")
public func back(_: Env, _: jobject) -> jboolean { onMain { host?.goBack() == true ? 1 : 0 } }
@_cdecl("Java_io_github_frankois944_salangane_Pont_saisi")
public func typed(_ env: Env, _: jobject, _ text: jstring) { let text = env.text(text); onMain { host?.typed(text) } }
@_cdecl("Java_io_github_frankois944_salangane_Pont_valide")
public func submitted(_: Env, _: jobject) { onMain { host?.submitted() } }
@_cdecl("Java_io_github_frankois944_salangane_Pont_saisieFinie")
public func stoppedTyping(_: Env, _: jobject) { onMain { host?.stoppedTyping() } }

/// 0 : en arrière-plan, 1 : visible mais pas devant, 2 : devant.
@_cdecl("Java_io_github_frankois944_salangane_Pont_etat")
public func phase(_: Env, _: jobject, _ phase: jint) {
    onMain {
        host?.update { $0.scenePhase = phase == 2 ? .active : phase == 1 ? .inactive : .background }
        if phase == 0 { host?.catchUp() }
    }
}

@_cdecl("Java_io_github_frankois944_salangane_Pont_reponse")
public func answer(_ env: Env, _: jobject, _ id: jlong, _ status: jint, _ body: jbyteArray?) {
    var data = Data()
    if let body {
        data = Data(count: Int(env.jni.GetArrayLength!(env, body)))
        let count = jsize(data.count)
        data.withUnsafeMutableBytes { env.jni.GetByteArrayRegion!(env, body, 0, count, $0.bindMemory(to: jbyte.self).baseAddress) }
    }
    onMain { Requests.waiting.removeValue(forKey: id)?(Int(status), data) }
}
