import Foundation
import PackagePlugin

/// Adds to the app's module, on every build for Android, `Plugin/Android/Overrides` and the typed names of its catalogs (`Text(.homeTitle)`, `Image(.logo)`).
///
/// An ordinary library would not do: its `UserDefaults` would be ambiguous with Foundation's. In the app's module, it takes precedence.
@main
struct AddOverrides: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        guard let salangane = context.package.dependencies.first(where: { $0.package.displayName == "Salangane" })?.package.directoryURL else { throw Failure(description: "This package does not depend on Salangane") }
        let files = try FileManager.default.contentsOfDirectory(at: salangane.appending(path: "Plugin/Android/Overrides"), includingPropertiesForKeys: nil)
        let overrides: [Command] = files.filter { $0.pathExtension == "swift" }.map { file in
            let copy = context.pluginWorkDirectoryURL.appending(path: file.lastPathComponent)
            // `-f`: in an app that depends on Salangane by its address, these files are read-only, and so is their copy, which could not be written again.
            return .buildCommand(displayName: "Overrides: \(file.lastPathComponent)", executable: URL(filePath: "/bin/cp"), arguments: ["-f", file.path, copy.path], inputFiles: [file], outputFiles: [copy])
        }
        // Xcode's own tools: the names are the same on both sides.
        // Swift from swift.org points `DEVELOPER_DIR` at itself, where they are not.
        func xcode(_ name: String, _ script: String, _ arguments: [String], from inputs: [URL], to file: String) -> Command {
            let output = context.pluginWorkDirectoryURL.appending(path: file)
            return .buildCommand(displayName: name, executable: URL(filePath: "/bin/sh"), arguments: ["-c", "unset DEVELOPER_DIR SDKROOT TOOLCHAINS; " + script, "sh", context.pluginWorkDirectoryURL.path, file] + arguments, inputFiles: inputs, outputFiles: [output])
        }
        let keys = try catalogs("xcstrings", of: target, in: context.package) { $0.contains(where: Self.asksForKeys) }.filter { try String(contentsOf: $0, encoding: .utf8).contains(/"extractionState"\s*:\s*"manual"/) }.map { catalog in
            // For a package, it would look for the texts in `Bundle.module`, but they are in the app.
            xcode("Typed keys: \(catalog.lastPathComponent)", #"/usr/bin/xcrun xcstringstool generate-symbols --language swift --output-directory "$1" "$3" && /usr/bin/sed -i '' 's/^#if SWIFT_PACKAGE$/#if false/' "$1/$2""#, [catalog.path],
                  from: [catalog], to: "GeneratedStringSymbols_\(catalog.deletingPathExtension().lastPathComponent).swift")
        }
        let images = catalogs("xcassets", of: target, in: context.package) { !$0.contains(where: Self.refusesImages) }
        guard !images.isEmpty else { return overrides + keys }
        // Only the names of the images: the rest is for UIKit, AppKit and the colors. The folder is only there because the tool wants one.
        let script = #"cd "$1" && mkdir -p Symbols && file=$2 && shift 2 && /usr/bin/xcrun actool "$@" --compile Symbols --platform iphoneos --minimum-deployment-target 16.0 --bundle-identifier app --generate-swift-asset-symbols Symbols/All.swift > Symbols/log.txt || { cat Symbols/log.txt >&2; exit 1; }; "#
            + #"{ echo 'import SwiftUI'; /usr/bin/sed -n -e 's/bundle: resourceBundle/bundle: .main/' -e '/^\/\/ MARK: - Image Symbols -$/,/^\/\/ MARK: - Color Symbol Extensions -$/p' Symbols/All.swift; } > "$file""#
        return overrides + keys + [xcode("Typed names: \(images.map(\.lastPathComponent).joined(separator: ", "))", script, images.map(\.path), from: images.flatMap(contents), to: "GeneratedImageSymbols.swift")]
    }

    // The Xcode project decides, if there is one: a name must not be on one side only. Xcode writes those of the images unless it is told not to.
    private static func asksForKeys(_ project: String) -> Bool { project.contains(/"STRING_CATALOG_GENERATE_SYMBOLS[^"]*"\s*:\s*"YES"/) }
    private static func refusesImages(_ project: String) -> Bool { project.contains(/"ASSETCATALOG_COMPILER_GENERATE_ASSET_SYMBOLS[^"]*"\s*:\s*"NO"/) }

    /// The catalogs of this kind that reach the device, if the Xcode projects next to `Package.swift` agree. Without any, they always do.
    private func catalogs(_ kind: String, of target: Target, in package: Package, if agrees: ([String]) -> Bool) -> [URL] {
        // Only the app's reach the device, not those of its other modules.
        guard let module = target as? SwiftSourceModuleTarget, package.products.contains(where: { ($0 as? LibraryProduct)?.kind == .dynamic && $0.targets.contains { $0.id == target.id } }) else { return [] }
        let projects = ((try? FileManager.default.contentsOfDirectory(at: package.directoryURL, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "xcodeproj" }.compactMap { try? String(contentsOf: $0.appending(path: "project.xcproj"), encoding: .utf8) }
        guard projects.isEmpty || agrees(projects) else { return [] }
        let root = target.directoryURL.standardizedFileURL.path + "/", project = XcodeProject(nextTo: package.directoryURL)
        func folder(_ file: URL) -> String { String(file.standardizedFileURL.path.dropFirst(root.count).prefix { $0 != "/" }) }
        // The folders that go to Android: `Apple` has files too, but none is built here.
        let built = Set(module.sourceFiles(withSuffix: "swift").map { folder($0.url) })
        return files(in: target.directoryURL).filter { $0.pathExtension == kind && built.contains(folder($0)) && project.takes($0) }.sorted { $0.path < $1.path }
    }
    /// What gives the images their names: the build runs again when one of them changes.
    private func contents(of catalog: URL) -> [URL] { files(in: catalog).filter { $0.lastPathComponent == "Contents.json" }.sorted { $0.path < $1.path } }
    private func files(in folder: URL) -> [URL] { FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [] }
}

struct Failure: Error, CustomStringConvertible { let description: String }
