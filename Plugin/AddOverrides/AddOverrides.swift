import Foundation
import PackagePlugin

/// Adds to the app's module, on every build for Android, `Plugin/Android/Overrides` and the typed keys of its catalogs (`Text(.homeTitle)`).
///
/// An ordinary library would not do: its `UserDefaults` would be ambiguous with Foundation's. In the app's module, it takes precedence.
@main
struct AddOverrides: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        guard let salangane = context.package.dependencies.first(where: { $0.package.displayName == "Salangane" })?.package.directoryURL else { throw Failure(description: "This package does not depend on Salangane") }
        let files = try FileManager.default.contentsOfDirectory(at: salangane.appending(path: "Plugin/Android/Overrides"), includingPropertiesForKeys: nil)
        let overrides: [Command] = files.filter { $0.pathExtension == "swift" }.map { file in
            let copy = context.pluginWorkDirectoryURL.appending(path: file.lastPathComponent)
            return .buildCommand(displayName: "Overrides: \(file.lastPathComponent)", executable: URL(filePath: "/bin/cp"), arguments: [file.path, copy.path], inputFiles: [file], outputFiles: [copy])
        }
        return try overrides + catalogs(of: target, in: context.package).map { catalog in
            let name = "GeneratedStringSymbols_\(catalog.deletingPathExtension().lastPathComponent).swift", folder = context.pluginWorkDirectoryURL
            // Xcode's own tool: the names are the same on both sides. For a package, it would look for the texts in `Bundle.module`, but they are in the app.
            // Swift from swift.org points `DEVELOPER_DIR` at itself, where Xcode's tools are not.
            let script = #"unset DEVELOPER_DIR SDKROOT TOOLCHAINS; /usr/bin/xcrun xcstringstool generate-symbols --language swift --output-directory "$2" "$1" && /usr/bin/sed -i '' 's/^#if SWIFT_PACKAGE$/#if false/' "$2/$3""#
            return .buildCommand(displayName: "Typed keys: \(catalog.lastPathComponent)", executable: URL(filePath: "/bin/sh"), arguments: ["-c", script, "sh", catalog.path, folder.path, name], inputFiles: [catalog], outputFiles: [folder.appending(path: name)])
        }
    }

    /// The Xcode project decides, if there is one: a key must not have a name on one side only.
    private func wantsTypedKeys(_ package: Package) -> Bool {
        let files = (try? FileManager.default.contentsOfDirectory(at: package.directoryURL, includingPropertiesForKeys: nil)) ?? []
        let projects = files.filter { $0.pathExtension == "xcodeproj" }.compactMap { try? String(contentsOf: $0.appending(path: "project.xcproj"), encoding: .utf8) }
        return projects.isEmpty || projects.contains { $0.contains(/"STRING_CATALOG_GENERATE_SYMBOLS[^"]*"\s*:\s*"YES"/) }
    }

    /// The catalogs with keys written by hand, the only ones that have a name in the code. The others do not need Xcode.
    private func catalogs(of target: Target, in package: Package) throws -> [URL] {
        // Only the app's reach the device, not those of its other modules.
        guard let module = target as? SwiftSourceModuleTarget, package.products.contains(where: { ($0 as? LibraryProduct)?.kind == .dynamic && $0.targets.contains { $0.id == target.id } }), wantsTypedKeys(package) else { return [] }
        let root = target.directoryURL.standardizedFileURL.path + "/"
        func folder(_ file: URL) -> String { String(file.standardizedFileURL.path.dropFirst(root.count).prefix { $0 != "/" }) }
        // The folders that go to Android: `Apple` has files too, but none is built here.
        let built = Set(module.sourceFiles(withSuffix: "swift").map { folder($0.url) })
        let files = FileManager.default.enumerator(at: target.directoryURL, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        return try files.filter { file in
            guard file.pathExtension == "xcstrings", built.contains(folder(file)) else { return false }
            return try String(contentsOf: file, encoding: .utf8).contains(/"extractionState"\s*:\s*"manual"/)
        }.sorted { $0.path < $1.path }
    }
}

struct Failure: Error, CustomStringConvertible { let description: String }
