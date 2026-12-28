import SwiftUI

/// A plain view of UIKit, for the gallery. `Sources/Android` has the same with a view of Android. Where there is no UIKit, a color of SwiftUI.
#if os(iOS) || os(tvOS) || os(visionOS)
struct NativeColor: UIViewRepresentable {
    /// Red, green and blue, as 0xFF8800.
    let rgb: UInt32
    func makeUIView(context: Context) -> UIView { UIView() }
    func updateUIView(_ view: UIView, context: Context) {
        func part(_ shift: UInt32) -> CGFloat { CGFloat(rgb >> shift & 0xFF) / 255 }
        view.backgroundColor = UIColor(red: part(16), green: part(8), blue: part(0), alpha: 1)
    }
}
#else
struct NativeColor: View {
    let rgb: UInt32
    var body: some View {
        func part(_ shift: UInt32) -> Double { Double(rgb >> shift & 0xFF) / 255 }
        return Color(red: part(16), green: part(8), blue: part(0))
    }
}
#endif
