import Foundation

/// When memory is short, SwiftPM 6.4.4 loses the NDK it was given, and says that there is none. `SwiftTask.kt` explains it, and does the same for the apps: change them together.
enum LostNDK {
    static let message = "No Android NDK is installed at any of the standard locations", tries = 5
    /// Seconds before the second build, twice that before the third one… Memory can stay short for a while, and each build only takes a moment to fail.
    static let pause = 2

    /// Starts the build again, only when it says so.
    static func retry(wait: (Int) -> Void = { Thread.sleep(forTimeInterval: Double($0)) }, _ build: () throws -> (text: String, status: Int32)) rethrows -> (text: String, status: Int32) {
        for attempt in 1..<tries {
            let result = try build()
            if result.status == 0 || !result.text.contains(message) { return result }
            wait(pause * attempt)
        }
        return try build()
    }
}
