import SwiftUI

/// The theme of the app: the one of the device, or one chosen by the user, kept from one launch to the next.
enum Theme: String, CaseIterable {
    case system, light, dark

    /// `nil` leaves the choice to the device.
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
    var title: LocalizedStringKey {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}

struct ThemePicker: View {
    @Binding var theme: Theme

    var body: some View {
        Picker("Theme", selection: $theme) {
            ForEach(Theme.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .segments()
    }
}
