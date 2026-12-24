import Foundation
import PackagePlugin

/// Ajoute `Plugin/Android/Overrides` au module de l'app, à chaque compilation pour Android.
///
/// Une bibliothèque ordinaire ne suffirait pas : `UserDefaults` y serait ambigu avec celui de Foundation. Dans le module de l'app, il passe devant.
@main
struct AddOverrides: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        guard let salangane = context.package.dependencies.first(where: { $0.package.displayName == "Salangane" })?.package.directoryURL else { throw Failure(description: "Ce paquet ne dépend pas de Salangane") }
        let files = try FileManager.default.contentsOfDirectory(at: salangane.appending(path: "Plugin/Android/Overrides"), includingPropertiesForKeys: nil)
        return files.filter { $0.pathExtension == "swift" }.map { file in
            let copy = context.pluginWorkDirectoryURL.appending(path: file.lastPathComponent)
            return .buildCommand(displayName: "Overrides : \(file.lastPathComponent)", executable: URL(filePath: "/bin/cp"), arguments: [file.path, copy.path], inputFiles: [file], outputFiles: [copy])
        }
    }
}

struct Failure: Error, CustomStringConvertible { let description: String }
