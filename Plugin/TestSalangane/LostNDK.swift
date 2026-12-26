/// When memory is short, SwiftPM 6.4.4 loses the NDK it was given, and says that there is none. `SwiftTask.kt` explains it, and does the same for the apps: change them together.
enum LostNDK {
    static let message = "No Android NDK is installed at any of the standard locations", tries = 5

    /// Starts the build again, only when it says so.
    static func retry(_ build: () throws -> (text: String, status: Int32)) rethrows -> (text: String, status: Int32) {
        for _ in 1..<tries {
            let result = try build()
            if result.status == 0 || !result.text.contains(message) { return result }
        }
        return try build()
    }
}
