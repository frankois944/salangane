import Foundation
import Testing
@testable import Tool

/// What Xcode gives to the `Android` target, reduced to what counts here.
private func xcode(_ others: [String: String] = [:]) -> [String: String] {
    ["XCODE_VERSION_ACTUAL": "2730", "CONFIGURATION": "Debug", "MARKETING_VERSION": "2.0", "CURRENT_PROJECT_VERSION": "35", "INFOPLIST_KEY_CFBundleDisplayName": "My app"].merging(others) { $1 }
}
/// What Gradle receives.
private func properties(_ environment: [String: String]) throws -> [String] { try #require(XcodeBuild(environment)).properties() }
private func message(_ body: () throws -> Void) -> String { do { try body(); return "" } catch { return "\(error)" } }

@Suite struct XcodeBuildTests {
    /// Names as common as these can be in anyone's terminal: only Xcode's own count.
    @Test func onlyXcodeIsListenedTo() throws {
        #expect(XcodeBuild(["CONFIGURATION": "Release", "MARKETING_VERSION": "2.0"]) == nil)
        #expect(XcodeBuild(["XCODE_VERSION_ACTUAL": "2730"]) == nil)
        #expect(XcodeBuild(xcode(["CONFIGURATION": ""])) == nil)
        #expect(XcodeBuild([:]) == nil)
        #expect(XcodeBuild(xcode()) != nil)
    }

    @Test func itsValuesGoToGradle() throws {
        #expect(try properties(xcode()) == ["-Psalangane.xcode=true", "-Psalangane.version=2.0", "-Psalangane.build=35", "-Psalangane.name=My app"])
        #expect(try properties(xcode(["PRODUCT_BUNDLE_IDENTIFIER": "com.example.app"])).contains("-Psalangane.id=com.example.app"))
        // What Xcode does not say stays the one of Package.swift. Gradle still learns that Xcode builds: its editor then gets its modules.
        #expect(try properties(["XCODE_VERSION_ACTUAL": "2730", "CONFIGURATION": "Debug", "MARKETING_VERSION": ""]) == ["-Psalangane.xcode=true"])
    }

    @Test func aCleanBuildsNothing() {
        #expect(XcodeBuild(xcode(["ACTION": "clean"]))?.isCleaning == true)
        for action in ["", "build", "install"] { #expect(XcodeBuild(xcode(["ACTION": action]))?.isCleaning == false, "\(action)") }
    }

    /// Apple accepts them, Android does not.
    @Test func whatAndroidRefusesIsSaid() throws {
        for build in ["1.2", "0", "-1", "a", "2100000001", "99999999999999999999"] {
            let said = message { _ = try properties(xcode(["CURRENT_PROJECT_VERSION": build])) }
            #expect(said.contains("CURRENT_PROJECT_VERSION") && said.contains("\"\(build)\""), "\(build)")
        }
        for build in ["1", "2100000000"] { #expect(message { _ = try properties(xcode(["CURRENT_PROJECT_VERSION": build])) } == "", "\(build)") }
        #expect(message { _ = try properties(xcode(["PRODUCT_BUNDLE_IDENTIFIER": "com.example.my-app"])) }.contains("PRODUCT_BUNDLE_IDENTIFIER"))
    }

    @Test func whatIsBuilt() throws {
        func kind(debug: Bool = false, release: Bool = false, buildOnly: Bool = false, _ configuration: String? = nil) throws -> BuildKind {
            try BuildKind(debug: debug, release: release, buildOnly: buildOnly, xcode: configuration.flatMap { XcodeBuild(xcode(["CONFIGURATION": $0])) })
        }
        // From the terminal.
        #expect(try kind() == .normal && kind(debug: true) == .debug && kind(release: true) == .release)
        #expect(try kind(buildOnly: true) == .normal && kind(release: true, buildOnly: true) == .release)
        #expect(message { _ = try kind(debug: true, buildOnly: true) }.contains("--debug needs a device"))
        #expect(message { _ = try kind(debug: true, release: true) }.contains("only one of --debug and --release"))
        // From Xcode, where an app can have configurations of its own.
        for name in ["Debug", "Debug Staging", "Development"] { #expect(try kind(name) == .debug, "\(name)") }
        for name in ["Release", "Staging"] { #expect(try kind(name) == .release, "\(name)") }
        #expect(try kind(buildOnly: true, "Debug") == .normal && kind(buildOnly: true, "Release") == .release)
        // What is asked for in words wins.
        #expect(try kind(debug: true, "Release") == .debug && kind(release: true, "Debug") == .release)
        #expect(BuildKind.normal.variant == "debug" && BuildKind.debug.variant == "debug" && BuildKind.release.variant == "release")
    }

    @Test func whatMisleadsTheBuildGoesAway() throws {
        let developer = "/Applications/Xcode.app/Contents/Developer"
        let cleaned = XcodeBuild.cleaned(xcode([
            "SDKROOT": "\(developer)/SDKs/MacOSX.sdk", "TOOLCHAINS": "a", "DEVELOPER_DIR": developer, "MACOSX_DEPLOYMENT_TARGET": "13.0", "IPHONEOS_DEPLOYMENT_TARGET": "16.0",
            "PATH": "/Applications/Xcode.app/Contents/SharedFrameworks/A:\(developer)/usr/bin:/opt/bin:/usr/bin", "ANDROID_HOME": "/sdk", "JAVA_HOME": "/jdk", "HOME": "/me",
        ]))
        #expect(cleaned == xcode(["PATH": "/opt/bin:/usr/bin", "ANDROID_HOME": "/sdk", "JAVA_HOME": "/jdk", "HOME": "/me"]))
        // In a terminal, they are the choice of the developer.
        let own = ["SDKROOT": "/sdk", "DEVELOPER_DIR": developer, "PATH": "\(developer)/usr/bin:/usr/bin"]
        #expect(XcodeBuild.cleaned(own) == own)
        // Without these two, there is nothing to take out of it.
        #expect(XcodeBuild.cleaned(xcode(["PATH": "/usr/bin"])) == xcode(["PATH": "/usr/bin"]))
        #expect(XcodeBuild.cleaned(xcode(["DEVELOPER_DIR": developer])) == xcode())
    }
}
