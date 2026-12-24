import Foundation
import PackagePlugin

/// Adds `Plugin/Android/Overrides` to the app's module, on every build for Android.
///
/// An ordinary library would not do: its `UserDefaults` would be ambiguous with Foundation's. In the app's module, it takes precedence.
@main
struct AddOverrides: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        guard let salangane = context.package.dependencies.first(where: { $0.package.displayName == "Salangane" })?.package.directoryURL else { throw Failure(description: "This package does not depend on Salangane") }
        let files = try FileManager.default.contentsOfDirectory(at: salangane.appending(path: "Plugin/Android/Overrides"), includingPropertiesForKeys: nil)
        return files.filter { $0.pathExtension == "swift" }.map { file in
            let copy = context.pluginWorkDirectoryURL.appending(path: file.lastPathComponent)
            return .buildCommand(displayName: "Overrides: \(file.lastPathComponent)", executable: URL(filePath: "/bin/cp"), arguments: [file.path, copy.path], inputFiles: [file], outputFiles: [copy])
        }
    }
}

struct Failure: Error, CustomStringConvertible { let description: String }
