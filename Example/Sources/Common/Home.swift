import SwiftUI

/// The screens the list leads to.
enum Destination: Hashable, CaseIterable {
    case drawing, animation, scrolling, sound, firestore
}

struct Home: View {
    @State private var count = 0
    @State private var name = ""
    @State private var showsSheet = false
    @State private var battery: Int?
    @AppStorage("theme") private var theme = Theme.system

    var body: some View {
        NavigationStack {
            List {
                Section("Images and fonts") {
                    Image(.landscape).resizable().scaledToFill().frame(height: 110).clipped()
                    HStack {
                        Image(.swiftlet).renderingMode(.template).foregroundStyle(.orange)
                        Text(verbatim: "Salangane").font(.custom("Dancing Script", size: 30).weight(.bold))
                        Spacer()
                        Image(.sky).resizable().scaledToFit().frame(width: 32)
                    }
                }
                Section("State") {
                    HStack {
                        Text("The button was used \(count) times.")
                        Spacer()
                        Button("Add") { count += 1 }.buttonStyle(.borderedProminent)
                    }
                    TextField("Your name", text: $name)
                    if !name.isEmpty { Text("Hello, \(name)!").foregroundStyle(.secondary) }
                }
                Section("Theme") { ThemePicker(theme: $theme) }
                Section("Screens") {
                    NavigationLink("A drawing", value: Destination.drawing)
                    NavigationLink("An animation", value: Destination.animation)
                    NavigationLink("Scrolling", value: Destination.scrolling)
                    NavigationLink("Sound", value: Destination.sound)
                    NavigationLink("Firestore", value: Destination.firestore)
                    Button("Open a sheet") { showsSheet = true }
                }
                Section("Specific to each platform") {
                    // Not the same view on Apple's side and on Android: see `PlatformBadge.swift` in both folders.
                    PlatformBadge(name: platform.system)
                    HStack { Text("System"); Spacer(); Text(verbatim: platform.system).foregroundStyle(.secondary) }
                    HStack { Text("Model"); Spacer(); Text(verbatim: platform.model).foregroundStyle(.secondary) }
                    if let battery {
                        HStack { Text("Battery"); Spacer(); Text("\(battery) %").foregroundStyle(.secondary) }
                    }
                }
            }
            .pageTitle("Example")
            .navigationDestination(for: Destination.self) { destination in
                switch destination {
                case .drawing: Drawing()
                case .animation: Motion()
                case .scrolling: Scrolling()
                case .sound: SoundDemo()
                case .firestore: FirestoreDemo()
                }
            }
            .onAppear { if battery == nil { platform.watchBattery { battery = $0 } } }
            .sheet(isPresented: $showsSheet) { ExampleSheet(count: $count) }
        }
        .preferredColorScheme(theme.scheme)
    }
}

struct ExampleSheet: View {
    @Binding var count: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "sparkles").font(.system(size: 60)).foregroundStyle(.orange)
            Text("A sheet").font(.title.bold())
            // A typed key: "sheet.hint" in the catalog. A misspelled one does not build.
            Text(.sheetHint)
            Text("The button was used \(count) times.").foregroundStyle(.secondary)
            Button("Reset") { count = 0 }.buttonStyle(.bordered)
            Button("Close") { dismiss() }.buttonStyle(.borderedProminent)
        }
        .padding(32)
    }
}
