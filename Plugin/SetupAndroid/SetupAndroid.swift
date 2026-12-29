import Foundation
import PackagePlugin

/// `swift package --disable-sandbox setup`: says what this Mac still needs to build the Android app, and installs it if the developer agrees.
@main
struct SetupAndroid: CommandPlugin {
    private static let usage = """
        swift package --disable-sandbox setup [options]

          Run it in the folder of an app that depends on Salangane, next to its Package.swift.

          A Package.swift without Salangane's extensions gets them at its end: `androidSettings` and `.kotlin(…)` can then be written.

          Lists what the Android build needs and what is missing. In a terminal, asks for each of them whether to install it, and where.

          --install            installs all of it without asking, in the usual folders: Swift of swift.org, its Android SDK, the NDK, Java and the Android SDK
          --accept-licenses    with --install, accepts the license of the Android SDK: \(Accepted.license)
        """

    func performCommand(context: PluginContext, arguments: [String]) async throws {
        try Sandbox.check("setup", arguments)
        var options = ArgumentExtractor(arguments)
        let wantsHelp = options.extractFlag(named: "help") > 0, installs = options.extractFlag(named: "install") > 0, accepts = options.extractFlag(named: "accept-licenses") > 0
        if wantsHelp { return print(Self.usage) }
        guard options.remainingArguments.isEmpty else { throw Failure("Unknown option: \(options.remainingArguments.joined(separator: " "))\n\n\(Self.usage)") }
        guard installs || !accepts else { throw Failure("--accept-licenses only goes with --install") }

        try Sandbox.checkApp("setup", context.package.dependencies.map(\.package.displayName))
        guard let salangane = context.package.dependencies.first(where: { $0.package.displayName == "Salangane" })?.package.directoryURL else { return }
        let package = context.package.directoryURL
        _ = try ManifestBlock.update(package: package, salangane: salangane)
        let needs = try Dependencies(salangane: salangane), checkup = Checkup(package: package, needs: needs)
        print(checkup.text)
        var installer = Installer(package: package, checkup: checkup)
        if installs {
            if installer.needsLicense, !accepts { try askLicense() }
        } else {
            // Only for what prevents building, and only if someone can answer.
            guard !checkup.isReady, !checkup.installable.isEmpty, let terminal = Terminal() else { return try finish(checkup) }
            defer { terminal.close() }
            wait()
            installer.choose { terminal.ask("\n\($0)", canMove: $1) }
        }
        if installer.parts.isEmpty { return try finish(checkup) }
        print("\n\(installer.plan)\n")
        try installer.run()
        let result = Checkup(package: package, needs: needs)
        print("\n\(result.text)")
        try finish(result)
    }

    private func finish(_ checkup: Checkup) throws {
        guard checkup.isReady else { throw Failure("This Mac is not ready to build for Android") }
    }

    private func askLicense() throws {
        let question = "The NDK and the Android SDK are under Google's license: \(Accepted.license)"
        guard let terminal = Terminal() else { throw Failure("\(question)\nOnce you have read it, accept it this way:\n\n    swift package --disable-sandbox setup --install --accept-licenses\n") }
        defer { terminal.close() }
        wait()
        guard terminal.agrees("\n\(question)\nDo you accept it?") else { throw Failure("The license was not accepted: nothing was installed") }
    }

    /// What we print goes through SwiftPM, and the question does not: let the list arrive first.
    private func wait() {
        fflush(nil)
        Thread.sleep(forTimeInterval: 0.3)
    }
}

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
