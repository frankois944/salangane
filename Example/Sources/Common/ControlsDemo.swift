import SwiftUI

/// The controls, each with a value that the others can read.
struct ControlsDemo: View {
    @State private var isOn = true
    @State private var number = 5.0
    @State private var steps = 2
    @State private var size = Size.medium
    @State private var name = ""
    @State private var sent = ""
    @State private var last = "—"
    @FocusState private var isTyping: Bool

    var body: some View {
        List {
            Section("Buttons") {
                HStack(spacing: 12) {
                    Button("Bordered") { last = "Bordered" }.buttonStyle(.bordered)
                    Button("Prominent") { last = "Prominent" }.buttonStyle(.borderedProminent)
                }
                Button("A style of your own") { last = "A style of your own" }.buttonStyle(Pill())
                Button("Delete", role: .destructive) { last = "Delete" }
                HStack { Text("Last one used"); Spacer(); Text(verbatim: last).foregroundStyle(.secondary) }
            }
            Section("Values") {
                Toggle("Sound", isOn: $isOn)
                NumberPicker(number: $number, bounds: 0...10).disabled(!isOn)
                StepPicker(number: $steps, bounds: 0...5) { Text("Steps: \(steps)") }
            }
            Section("Choices") {
                Picker("Size", selection: $size) { ForEach(Size.allCases, id: \.self) { Text($0.title).tag($0) } }
                Picker("Size", selection: $size) { ForEach(Size.allCases, id: \.self) { Text($0.title).tag($0) } }.segments()
                ActionMenu("More") {
                    Button("Smallest") { size = .small }
                    Button("Largest") { size = .large }
                }
            }
            Section("Typing") {
                TextField("Your name", text: $name).focused($isTyping).onSubmit { sent = name }
                Button(isTyping ? "Stop typing" : "Type") { isTyping.toggle() }
                if !sent.isEmpty { Text("Hello, \(sent)!").foregroundStyle(.secondary) }
            }
            Section("Waiting") {
                HStack(spacing: 12) { ProgressView(); Text("Loading") }
            }
        }
        .pageTitle("Controls")
    }

    private enum Size: CaseIterable {
        case small, medium, large
        var title: LocalizedStringKey {
            switch self {
            case .small: "Small"
            case .medium: "Medium"
            case .large: "Large"
            }
        }
    }
}

/// The same drawing on every platform, unlike the styles of the system.
private struct Pill: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(LinearGradient(colors: [.orange, .pink], startPoint: .leading, endPoint: .trailing), in: .capsule)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.snappy, value: configuration.isPressed)
    }
}
