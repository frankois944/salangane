import SwiftUI

/// The screens the list leads to.
enum Destination: Hashable, CaseIterable {
    case controls, layout, drawing, chart, animation, gestures, scrolling, windows, state
    case nativeView, map, sound, firestore

    /// Drawn by SwiftUI alone, then what each platform does in its own way.
    static let screens = allCases.filter { !services.contains($0) }, services = [Destination.nativeView, .map, .sound, .firestore]

    var title: LocalizedStringKey {
        switch self {
        case .controls: "Controls"
        case .layout: "Layout"
        case .drawing: "A drawing"
        case .chart: "A chart"
        case .animation: "An animation"
        case .gestures: "Gestures"
        case .scrolling: "Scrolling"
        case .windows: "Windows"
        case .state: "State"
        case .nativeView: "Views of the system"
        case .map: "A map"
        case .sound: "Sound"
        case .firestore: "Firestore"
        }
    }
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
                    ForEach(Destination.screens, id: \.self) { NavigationLink($0.title, value: $0) }
                    Button("Open a sheet") { showsSheet = true }
                }
                Section("Specific to each platform") {
                    ForEach(Destination.services, id: \.self) { NavigationLink($0.title, value: $0) }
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
                case .controls: ControlsDemo()
                case .layout: LayoutDemo()
                case .drawing: Drawing()
                case .chart: ChartDemo()
                case .animation: Motion()
                case .gestures: GestureDemo()
                case .scrolling: Scrolling()
                case .windows: WindowsDemo()
                case .state: if #available(iOS 17, macOS 14, tvOS 17, watchOS 10, *) { StateDemo() } else { Text("This screen needs a newer system") }
                case .nativeView: NativeViewDemo()
                case .map: MapDemo()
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
