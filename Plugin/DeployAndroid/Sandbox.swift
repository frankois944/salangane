import Foundation

/// SwiftPM runs the commands of a package in a sandbox, where Gradle, `adb` and Xcode fail with obscure errors. Every command of Salangane checks this first.
enum Sandbox {
    /// Tries to write where Gradle does. Not in the package: `--allow-writing-to-package-directory` opens it, and the rest stays closed.
    static func check(_ command: String, _ arguments: [String], folder: URL = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Caches")) throws {
        let trial = folder.appending(path: ".salangane-\(UUID().uuidString)")
        guard FileManager.default.createFile(atPath: trial.path, contents: nil) else {
            // Ready to be copied, with what was asked for.
            let words = [command] + arguments.map { $0.wholeMatch(of: /[A-Za-z0-9_.,:=\/@%+-]+/) != nil ? $0 : "'" + $0.replacing("'", with: "'\\''") + "'" }
            throw Failure("\(command) does not work inside SwiftPM's sandbox. Run it this way:\n\n    swift package --disable-sandbox \(words.joined(separator: " "))\n")
        }
        try FileManager.default.removeItem(at: trial)
    }

    /// `dependencies`: the names of the packages this one depends on. The easy mistake is to start from Salangane's own folder.
    static func checkApp(_ command: String, _ dependencies: [String]) throws {
        guard dependencies.contains("Salangane") else { throw Failure("This package does not depend on Salangane. Go to the folder of an app that does, next to its Package.swift, and run \(command) there.") }
    }
}
