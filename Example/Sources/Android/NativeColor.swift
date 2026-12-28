import KotlinImporter
import SalanganeKotlin
import SwiftUI

/// A plain view of the app's Kotlin (`ColorView.kt`), for the gallery. `Sources/Apple` has the same with UIKit.
struct NativeColor: AndroidViewRepresentable {
    /// Red, green and blue, as 0xFF8800.
    let rgb: UInt32
    func makeView(context: ViewContext) -> ColorView { ColorView(context.android()) }
    func updateView(_ view: ColorView, context: ViewContext) { view.show(Int32(bitPattern: 0xFF00_0000 | rgb)) }
}
