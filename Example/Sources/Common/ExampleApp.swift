import SwiftUI

@main
struct ExampleApp: App {
    var body: some Scene {
        WindowGroup {
            // Asked for by the tests, which take its picture.
            if let screen = UserDefaults.standard.string(forKey: "gallery") { Gallery(name: screen) } else { Home() }
        }
    }
}
