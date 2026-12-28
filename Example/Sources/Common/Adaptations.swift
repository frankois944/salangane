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

/// Actions behind a button. The watch has no menu, nor does an older Apple TV: the actions are then shown one below the other.
struct ActionMenu<Actions: View>: View {
    private let title: LocalizedStringKey
    private let actions: Actions

    init(_ title: LocalizedStringKey, @ViewBuilder actions: () -> Actions) { (self.title, self.actions) = (title, actions()) }

    var body: some View {
        #if os(watchOS) || os(tvOS)
        actions
        #else
        Menu { actions } label: { Text(title) }
        #endif
    }
}

extension View {
    /// A window that covers everything. The Mac only has sheets.
    func cover(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> some View) -> some View {
        #if os(macOS)
        sheet(isPresented: isPresented, content: content)
        #else
        fullScreenCover(isPresented: isPresented, content: content)
        #endif
    }
    /// A small window next to a view. The watch and Apple TV show a sheet instead.
    func bubble(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> some View) -> some View {
        #if os(watchOS) || os(tvOS)
        sheet(isPresented: isPresented, content: content)
        #else
        popover(isPresented: isPresented, content: content)
        #endif
    }
}

extension View {
    /// Gives how far the finger went, then says that it left. Apple TV has no finger on the screen.
    func onDragged(_ onMove: @escaping @MainActor (CGSize) -> Void, onEnd: @escaping @MainActor () -> Void) -> some View {
        #if os(tvOS)
        self
        #else
        gesture(DragGesture().onChanged { onMove($0.translation) }.onEnded { _ in onEnd() })
        #endif
    }
    /// Gives the place that was touched, in this view.
    func onTouched(_ action: @escaping @MainActor (CGPoint) -> Void) -> some View {
        #if os(tvOS)
        self
        #else
        gesture(SpatialTapGesture().onEnded { action($0.location) })
        #endif
    }
}
