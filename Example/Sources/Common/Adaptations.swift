import SwiftUI

// What SwiftUI does not have everywhere, even on Apple's platforms. Screens use these names, and the `#if`s stay here.

extension View {
    /// A small title in the bar. Mac and Apple TV only have one kind of title.
    func pageTitle(_ title: LocalizedStringKey) -> some View {
        #if os(macOS) || os(tvOS)
        navigationTitle(title)
        #else
        navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// A number to choose: a slider, or two buttons on Apple TV, which has no slider.
struct NumberPicker: View {
    @Binding var number: Double
    let bounds: ClosedRange<Double>

    var body: some View {
        #if os(tvOS)
        HStack(spacing: 40) {
            Button { number = max(number - 1, bounds.lowerBound) } label: { Image(systemName: "minus") }
            Button { number = min(number + 1, bounds.upperBound) } label: { Image(systemName: "plus") }
        }
        #else
        Slider(value: $number, in: bounds, step: 1)
        #endif
    }
}

extension View {
    /// A row of choices side by side. The watch only has a wheel.
    func segments() -> some View {
        #if os(watchOS)
        self
        #else
        pickerStyle(.segmented)
        #endif
    }
}

extension View {
    /// A smaller or a larger button, where buttons have several sizes.
    func small() -> some View {
        #if os(tvOS)
        self
        #else
        controlSize(.small)
        #endif
    }
    func large() -> some View {
        #if os(tvOS)
        self
        #else
        controlSize(.large)
        #endif
    }
}

/// A number to change one by one. Apple TV has no `Stepper`.
struct StepPicker<Title: View>: View {
    @Binding var number: Int
    let bounds: ClosedRange<Int>
    @ViewBuilder let title: Title

    var body: some View {
        #if os(tvOS)
        title
        #else
        Stepper(value: $number, in: bounds) { title }
        #endif
    }
}
