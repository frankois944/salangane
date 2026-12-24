import Foundation
import PackagePlugin

/// `swift package --disable-sandbox deploy-android` : compile l'app Android, l'installe et l'ouvre.
///
/// Le travail reste fait par Gradle, qui compile aussi le Swift : cette commande évite seulement de le connaître.
@main
struct DeployAndroid: CommandPlugin {
    private static let usage = """
        swift package --disable-sandbox deploy-android [options] [-- options de Gradle]

          --build-only        compile sans installer
          --device <nom>      l'appareil, tel que « adb devices » le nomme ; inutile s'il n'y en a qu'un
        """

    func performCommand(context: PluginContext, arguments: [String]) async throws {
        // Ce qui suit « -- » est pour Gradle, même si une de nos options porte le même nom.
        let own = Array(arguments.prefix { $0 != "--" })
        var options = ArgumentExtractor(own)
        let wantsHelp = options.extractFlag(named: "help") > 0
        let buildOnly = options.extractFlag(named: "build-only") > 0
        let device = options.extractOption(named: "device").last
        if wantsHelp { return print(Self.usage) }
        guard options.remainingArguments.isEmpty else { throw Failure("Option inconnue : \(options.remainingArguments.joined(separator: " "))\n\n\(Self.usage)") }

        let package = context.package.directoryURL
        guard let salangane = context.package.dependencies.first(where: { $0.package.displayName == "Salangane" })?.package.directoryURL else { throw Failure("Ce paquet ne dépend pas de Salangane") }
        try checkSandbox(package)
        try updateManifest(of: package, from: salangane)
        let project = try AndroidProject(package: package, salangane: salangane, description: describe(package, scratch: package)).write()

        // Avant de compiler : inutile d'attendre plusieurs minutes pour apprendre qu'aucun appareil n'est là.
        let adb = buildOnly ? nil : try findADB(package)
        let target = try adb.map { try chooseDevice(device, adb: $0) }

        try run(salangane.appending(path: "Plugin/Android/Gradle/gradlew"), ["-p", project.path, ":app:assembleDebug"] + arguments.dropFirst(own.count + 1))

        // Gradle y écrit le nom de l'app et celui de son fichier.
        let output = project.appending(path: "app/build/outputs/apk/debug")
        let app = try JSONDecoder().decode(Output.self, from: Data(contentsOf: output.appending(path: "output-metadata.json")))
        guard let file = app.elements.first?.outputFile else { throw Failure("Gradle n'a pas fabriqué d'app dans \(output.path)") }
        let apk = output.appending(path: file)
        guard let adb, let target else { return print("App compilée : \(apk.path)") }

        // `-d` : revenir à une version plus ancienne, en changeant de branche par exemple.
        try run(adb, ["-s", target, "install", "-r", "-d", apk.path])
        // `am start` ne trouve pas seul la page de lancement : il en veut une de catégorie DEFAULT, ce qu'elle n'est pas d'habitude.
        let answer = try read(adb, ["-s", target, "shell", "cmd", "package", "resolve-activity", "--brief", "-a", "android.intent.action.MAIN", "-c", "android.intent.category.LAUNCHER", app.applicationId])
        guard let page = answer.split(whereSeparator: \.isNewline).last, page.contains("/") else { throw Failure("\(app.applicationId) est installée, mais n'a pas de page de lancement") }
        // Entre apostrophes : c'est le shell d'Android qui lit ce nom, et un « $ » y serait une variable.
        try run(adb, ["-s", target, "shell", "am", "start", "-n", "'\(page)'"])
        print("\(app.applicationId) est ouverte sur \(target)")
    }

    /// Après un changement de version de Salangane, remet à jour les extensions au bas de `Package.swift`.
    private func updateManifest(of package: URL, from salangane: URL) throws {
        let manifest = package.appending(path: "Package.swift")
        let extensions = try String(contentsOf: salangane.appending(path: "Plugin/DeployAndroid/Template/Extensions.swift"), encoding: .utf8)
        guard let block = try ManifestBlock(updating: String(contentsOf: manifest, encoding: .utf8), with: extensions) else { return }
        // Essayé à côté d'abord : un manifeste qui ne compile plus empêcherait de relancer cette commande.
        let trial = package.appending(path: ".build/migration", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: trial, withIntermediateDirectories: true)
        try block.text.write(to: trial.appending(path: "Package.swift"), atomically: true, encoding: .utf8)
        do { _ = try describe(trial, scratch: package) } catch {
            throw Failure("Les extensions de cette version de Salangane ne vont plus avec Package.swift, qui n'a pas été modifié.\nCorriger la copie déjà à jour, aux lignes que SwiftPM signale, puis la mettre à sa place :\n\n    cp .build/migration/Package.swift Package.swift")
        }
        try block.text.write(to: manifest, atomically: true, encoding: .utf8)
        try FileManager.default.removeItem(at: trial)
        print(block.wasEdited ? "Package.swift : le bloc de Salangane avait été modifié, son contenu est remplacé" : "Package.swift : extensions de Salangane mises à jour")
    }

    /// Le manifeste, tel que SwiftPM le comprend.
    private func describe(_ package: URL, scratch: URL) throws -> String {
        // À part : cette commande tient déjà `.build`.
        try read(URL(filePath: "/usr/bin/env"), ["swift", "package", "--package-path", package.path, "--scratch-path", scratch.appending(path: ".build/manifest").path, "dump-package"])
    }

    private struct Output: Decodable {
        struct Element: Decodable { let outputFile: String }
        let applicationId: String
        let elements: [Element]
    }

    // MARK: - Trouver

    /// Gradle écrit hors du paquet et parle à d'autres programmes : le bac à sable de SwiftPM l'en empêche, avec des erreurs obscures.
    private func checkSandbox(_ package: URL) throws {
        let trial = package.appending(path: ".essai-\(UUID().uuidString)")
        guard FileManager.default.createFile(atPath: trial.path, contents: nil) else {
            throw Failure("Impossible d'écrire dans \(package.path). Gradle ne marche pas dans le bac à sable de SwiftPM :\n\n    swift package --disable-sandbox deploy-android")
        }
        try FileManager.default.removeItem(at: trial)
    }

    /// Le même SDK que Gradle : `local.properties` passe avant l'environnement.
    private func findADB(_ project: URL) throws -> URL {
        let properties = (try? String(contentsOf: project.appending(path: "local.properties"), encoding: .utf8)) ?? ""
        let written = properties.split(whereSeparator: \.isNewline).first { $0.hasPrefix("sdk.dir=") }.map { String($0.dropFirst("sdk.dir=".count)) }
        let environment = ProcessInfo.processInfo.environment
        guard let sdk = written ?? environment["ANDROID_HOME"] ?? environment["ANDROID_SDK_ROOT"] else { throw Failure("SDK Android introuvable : écrire sdk.dir dans \(project.path)/local.properties") }
        let adb = URL(filePath: sdk).appending(path: "platform-tools/adb")
        guard FileManager.default.isExecutableFile(atPath: adb.path) else { throw Failure("Il manque \(adb.path)") }
        return adb
    }

    private func chooseDevice(_ wanted: String?, adb: URL) throws -> String {
        // La première ligne est un titre ; ensuite, « nom <tabulation> état ».
        let devices = try read(adb, ["devices"]).split(whereSeparator: \.isNewline).compactMap { line -> String? in
            let parts = line.split(separator: "\t")
            return parts.count == 2 && parts[1] == "device" ? String(parts[0]) : nil
        }
        let list = devices.map { "  \($0)" }.joined(separator: "\n")
        if let wanted {
            guard devices.contains(wanted) else { throw Failure("\(wanted) n'est pas prêt. Appareils prêts :\n\(list.isEmpty ? "  aucun" : list)") }
            return wanted
        }
        guard let first = devices.first else { throw Failure("Aucun appareil Android prêt : brancher un appareil, ouvrir un émulateur, ou compiler seulement avec --build-only") }
        guard devices.count == 1 else { throw Failure("Plusieurs appareils : en choisir un avec --device\n\(list)") }
        return first
    }

    // MARK: - Lancer

    private func run(_ tool: URL, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = tool
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        // Sans les couleurs ni les liens : ils empêchent Xcode de reconnaître une erreur et d'ouvrir le bon fichier.
        var line = Data()
        func show() {
            let text = String(decoding: line, as: UTF8.self).replacingOccurrences(of: "\u{1B}(\\[[0-9;]*m|\\]8;;[^\u{1B}]*\u{1B}\\\\)", with: "", options: .regularExpression)
            FileHandle.standardOutput.write(Data(text.utf8))
            line.removeAll()
        }
        while case let data = pipe.fileHandleForReading.availableData, !data.isEmpty {
            for byte in data { line.append(byte); if byte == 0x0A { show() } }
        }
        show()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure("\(tool.lastPathComponent) a échoué (code \(process.terminationStatus))") }
    }

    private func read(_ tool: URL, _ arguments: [String]) throws -> String {
        let process = Process(), pipe = Pipe()
        process.executableURL = tool
        process.arguments = arguments
        process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure("\(tool.lastPathComponent) a échoué (code \(process.terminationStatus))") }
        return String(decoding: data, as: UTF8.self)
    }
}

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
