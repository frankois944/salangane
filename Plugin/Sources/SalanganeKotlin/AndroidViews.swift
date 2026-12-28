import SwiftJava
import SwiftUI

// A view of Android, or of the app's Kotlin, in the middle of a SwiftUI page. The same names are in `HostedViews.kt`.

#if os(Android)
/// Shows a view of Android, written as a `UIViewRepresentable` is for UIKit:
///
///     struct Stars: AndroidViewRepresentable {
///         let count: Int
///         func makeView(context: ViewContext) -> RatingBar { RatingBar(context.android()) }
///         func updateView(_ view: RatingBar, context: ViewContext) { view.setRating(Float(count)) }
///     }
///
/// `dismantleView`, `makeCoordinator`, `sizeThatFits` and `interaction` can be left out.
@MainActor @preconcurrency public protocol AndroidViewRepresentable: SystemViewRepresentable where AndroidViewType: AnyJavaObject {}

extension AndroidViewRepresentable {
    public static func _add(_ view: AndroidViewType) -> Int32 { try! JavaClass<AndroidViews>().add(JavaObject(javaHolder: view.javaHolder)) }
}

extension SystemViewContext {
    /// Android's `Context`, which every view asks for: the page, with its theme. The type is the one of the function that receives it, `Context` as `importKotlin` wrote it.
    public func android<AndroidContext: AnyJavaObject>() -> AndroidContext { AndroidContext(javaHolder: try! JavaClass<AndroidViews>().context().javaHolder) }
}

@JavaClass("io.github.frankois944.salangane.AndroidViews")
open class AndroidViews: JavaObject {}
extension JavaClass<AndroidViews> {
    @JavaStaticMethod public func context() throws -> JavaObject!
    @JavaStaticMethod public func add(_ view: JavaObject?) throws -> Int32
}
#else
// For the editor of Xcode only, where SwiftUI is Apple's: the same declarations as in `SystemViews.swift`, which nothing runs.

public enum AndroidViewInteraction: Sendable { case cooperative, nonCooperative }
@MainActor @preconcurrency public struct SystemViewContext<Representable: AndroidViewRepresentable> {
    public let coordinator: Representable.Coordinator, environment: EnvironmentValues
    public func android<AndroidContext: AnyJavaObject>() -> AndroidContext { fatalError() }
}
@MainActor @preconcurrency public protocol AndroidViewRepresentable: View where Body == Never {
    associatedtype AndroidViewType: AnyJavaObject
    associatedtype Coordinator = Void
    typealias ViewContext = SystemViewContext<Self>
    func makeView(context: ViewContext) -> AndroidViewType
    func updateView(_ view: AndroidViewType, context: ViewContext)
    static func dismantleView(_ view: AndroidViewType, coordinator: Coordinator)
    func makeCoordinator() -> Coordinator
    func sizeThatFits(_ proposal: ProposedViewSize, view: AndroidViewType, context: ViewContext) -> CGSize?
    var interaction: AndroidViewInteraction { get }
}
extension AndroidViewRepresentable where Coordinator == Void { public func makeCoordinator() {} }
extension AndroidViewRepresentable {
    public var body: Never { fatalError() }
    public static func dismantleView(_ view: AndroidViewType, coordinator: Coordinator) {}
    public func sizeThatFits(_ proposal: ProposedViewSize, view: AndroidViewType, context: ViewContext) -> CGSize? { nil }
    public var interaction: AndroidViewInteraction { .cooperative }
}
#endif
