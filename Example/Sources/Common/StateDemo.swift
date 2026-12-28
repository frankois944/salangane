import SwiftUI

/// One object, shared by two views through the environment: only what reads a value is drawn again.
@available(iOS 17, macOS 14, tvOS 17, watchOS 10, *)
struct StateDemo: View {
    @State private var basket = Basket()
    @State private var seconds = 0
    @State private var changes = 0

    var body: some View {
        List {
            Section("An observed object") { Fruits() }
            Section("Read elsewhere") { Total() }
            Section("Follows the page") {
                HStack { Text("Seconds, counted by a task"); Spacer(); Text(verbatim: "\(seconds)").monospacedDigit().foregroundStyle(.secondary) }
                HStack { Text("Changes of the basket"); Spacer(); Text(verbatim: "\(changes)").foregroundStyle(.secondary) }
            }
        }
        .environment(basket)
        .environment(\.unit, "pcs")
        .onChange(of: basket.total) { changes += 1 }
        // Cancelled when the page goes away.
        .task { while (try? await Task.sleep(for: .seconds(1))) != nil { seconds += 1 } }
        .pageTitle("State")
    }
}

@available(iOS 17, macOS 14, tvOS 17, watchOS 10, *)
@Observable @MainActor final class Basket {
    var apples = 1
    var pears = 0
    var isGift = false
    var total: Int { apples + pears }
}

@available(iOS 17, macOS 14, tvOS 17, watchOS 10, *)
private struct Fruits: View {
    @Environment(Basket.self) private var basket
    var body: some View {
        @Bindable var basket = basket
        StepPicker(number: $basket.apples, bounds: 0...9) { Text("Apples: \(basket.apples)") }
        StepPicker(number: $basket.pears, bounds: 0...9) { Text("Pears: \(basket.pears)") }
        Toggle("It is a gift", isOn: $basket.isGift)
    }
}

@available(iOS 17, macOS 14, tvOS 17, watchOS 10, *)
private struct Total: View {
    @Environment(Basket.self) private var basket
    @Environment(\.unit) private var unit
    var body: some View {
        HStack { Text("Total"); Spacer(); Text(verbatim: "\(basket.total) \(unit)").foregroundStyle(.secondary) }
        if basket.isGift { Label("Wrapped", systemImage: "sparkles") }
    }
}

extension EnvironmentValues {
    /// A value of the app, next to those of the system.
    @Entry var unit = ""
}
