import AndroidSDK
import SalanganeKotlin
import SwiftUI

/// Android's own stars, in the middle of a SwiftUI page. `Sources/Apple` has another version, with the same name and the same `init`.
struct RatingStars: AndroidViewRepresentable {
    @Binding var value: Int

    /// Lives as long as the view, and always holds the last binding.
    @MainActor final class Coordinator {
        var value: Binding<Int>
        init(_ value: Binding<Int>) { self.value = value }
    }
    func makeCoordinator() -> Coordinator { Coordinator($value) }

    func makeView(context: ViewContext) -> RatingBar {
        let bar = RatingBar(context.android())
        bar.setNumStars(5)
        bar.setStepSize(1)
        let coordinator = context.coordinator
        // The bar comes with the call: kept by this function, it would never be released.
        let listener: RatingBar.OnRatingBarChangeListener = callback { values in
            let stars = Int(values.first??.as(RatingBar.self)?.getRating() ?? 0)
            MainActor.assumeIsolated { if coordinator.value.wrappedValue != stars { coordinator.value.wrappedValue = stars } }
        }
        bar.setOnRatingBarChangeListener(listener)
        return bar
    }

    /// Called each time `value` changes, whoever changed it.
    func updateView(_ bar: RatingBar, context: ViewContext) {
        context.coordinator.value = $value
        bar.setRating(Float(value))
    }
}
