import Foundation
@_exported import SwiftJava

// Callbacks from Kotlin to Swift, and `suspend` functions. The same names are in `SwiftCallback.kt`.

/// Carries an imported object from one task to another: Swift does not know by itself that this is allowed.
public struct SendableBox<Object: AnyJavaObject>: @unchecked Sendable {
    public let value: Object
    public init(_ value: Object) { self.value = value }
}

/// A Kotlin or Java interface implemented by a Swift function: a listener, a lambda… Or an abstract class of Android named in `Package.swift` (`ScanCallback`), or one of its `…Callback` (`NetworkCallback`).
///
/// In a class, Android's own function runs first when it expects no answer, and takes over when `action` returns `nil`.
///
/// `action` receives the name of the called function and its values, on the thread Kotlin chose, and returns the expected answer.
/// It is kept as long as Kotlin keeps the object.
public func callback<Interface: AnyJavaObject>(_ action: @escaping @Sendable (_ function: String, _ values: [JavaObject?]) -> JavaObject?) -> Interface {
    let object = try! JavaClass<SwiftCallback>().forInterface(Interface.fullJavaClassName, Actions.add(action))!
    return Interface(javaHolder: object.javaHolder)
}
/// For an interface with a single function, which expects no answer.
public func callback<Interface: AnyJavaObject>(_ action: @escaping @Sendable (_ values: [JavaObject?]) -> Void) -> Interface {
    callback { _, values in action(values); return nil }
}

/// An error coming from a `suspend` function.
public struct KotlinError: Error, CustomStringConvertible {
    public let description: String
    public init(description: String) { self.description = description }
}

/// Waits for a `suspend` function: `try await awaitResult { device.read("name", $0) }`. `$0` is the `Continuation` Kotlin adds at the end.
///
/// Cancelling the Swift task does not stop the Kotlin function.
public func awaitResult<Continuation: AnyJavaObject>(isolation: isolated (any Actor)? = #isolation, _ call: (Continuation) throws -> JavaObject?) async throws -> JavaObject? {
    let box: SendableBox<JavaObject>? = try await withCheckedThrowingContinuation { continuation in
        let bridge = try! JavaClass<SwiftCallback>()
        let id = Actions.add { outcome, values in
            if outcome == "error" { continuation.resume(throwing: KotlinError(description: values.first??.toString() ?? "")) } else { continuation.resume(returning: values.first?.map(SendableBox.init)) }
            return nil
        }
        do {
            let answer = try call(Continuation(javaHolder: bridge.continuation(id)!.javaHolder))
            if bridge.isSuspended(answer) { return }
            // It already had the answer: Kotlin returns it right away, and will not call the continuation.
            Actions.forget(id)
            continuation.resume(returning: answer.map(SendableBox.init))
        } catch {
            Actions.forget(id)
            continuation.resume(throwing: error)
        }
    }
    return box?.value
}

@JavaClass("io.github.frankois944.salangane.SwiftCallback")
open class SwiftCallback: JavaObject {}
extension JavaClass<SwiftCallback> {
    @JavaStaticMethod public func forInterface(_ type: String, _ id: Int64) throws -> JavaObject!
    @JavaStaticMethod public func continuation(_ id: Int64) -> JavaObject!
    @JavaStaticMethod public func isSuspended(_ answer: JavaObject?) -> Bool
}

/// The Swift functions Kotlin can call back. It only knows their number.
private enum Actions {
    typealias Action = @Sendable (String, [JavaObject?]) -> JavaObject?
    private static let lock = NSLock()
    nonisolated(unsafe) private static var actions: [Int64: Action] = [:]
    nonisolated(unsafe) private static var last: Int64 = 0

    static func add(_ action: @escaping Action) -> Int64 { lock.withLock { last += 1; actions[last] = action; return last } }
    static func forget(_ id: Int64) { _ = lock.withLock { actions.removeValue(forKey: id) } }
    static func action(_ id: Int64) -> Action? { lock.withLock { actions[id] } }
}

@_cdecl("Java_io_github_frankois944_salangane_SwiftCallback_call")
public func callFromKotlin(_ env: JNIEnvironment, _: jclass, _ id: jlong, _ function: jstring, _ values: jobjectArray?) -> jobject? {
    guard let action = Actions.action(id) else { return nil }
    let received = values.map { array in
        (0..<env.interface.GetArrayLength(env, array)).map { index in env.interface.GetObjectArrayElement(env, array, index).map { JavaObject(javaThis: $0, environment: env) } }
    } ?? []
    let answer = action(String(fromJNI: function, in: env), received)
    // Swift releases the answer on the way out: Kotlin must hold it first.
    return answer.flatMap { env.interface.NewLocalRef(env, $0.javaThis) }
}
@_cdecl("Java_io_github_frankois944_salangane_SwiftCallback_forget")
public func forgetFromKotlin(_: JNIEnvironment, _: jclass, _ id: jlong) { Actions.forget(id) }
