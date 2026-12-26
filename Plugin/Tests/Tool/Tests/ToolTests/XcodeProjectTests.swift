import Foundation
import Testing
@testable import Tool

/// Which resources the Xcode project gives to Android. `XcodeProject.kt` follows the same rules: the builds check it, with a project like this one.
@Suite struct XcodeProjectTests {
    /// As Xcode writes it, with a comma after each last element.
    private func project(_ settings: String, target: String = "", arguments: String = "swift package --disable-sandbox android --emulator") throws -> (String) -> Bool {
        let folder = FileManager.default.temporaryDirectory.appending(path: "XcodeProjectTests/\(UUID())"), file = folder.appending(path: "App.xcodeproj/project.xcproj")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try """
            {
              "targets": [
                { "name": "App", "build-settings": { "EXCLUDED_SOURCE_FILE_NAMES": "only-for-apple.png", }, },
                { "name": "Android", "build-tool-arguments": "\(arguments)", "build-settings": { \(target) }, },
              ],
              "build-settings": { \(settings) },
            }
            """.write(to: file, atomically: true, encoding: .utf8)
        let project = XcodeProject(nextTo: folder)
        return { project.takes(folder.appending(path: "Sources/Common").appending(path: $0)) }
    }

    @Test func withoutAProject() {
        #expect(XcodeProject(nextTo: URL(filePath: "/nowhere")).takes(URL(filePath: "/nowhere/Sources/Common/a.png")))
    }
    @Test func nothingLeftOut() throws {
        let takes = try project(#""SWIFT_VERSION": "6.0","#)
        #expect(takes("a.png") && takes("only-for-apple.png"))
    }
    @Test func names() throws {
        let takes = try project(#""EXCLUDED_SOURCE_FILE_NAMES": "a.png *.ttc \"my file.txt\" Old*.xcassets data-?.json","#)
        #expect(!takes("a.png") && !takes("Folder/a.png") && !takes("b.ttc") && !takes("my file.txt") && !takes("OldImages.xcassets") && !takes("data-1.json"))
        #expect(takes("b.png") && takes("my") && takes("file.txt") && takes("Images.xcassets") && takes("data-12.json"))
    }
    /// A star stays in its folder: Xcode needs one pattern per level.
    @Test func folders() throws {
        let takes = try project(#""EXCLUDED_SOURCE_FILE_NAMES": [ "*/Common/Secret/*", "Private/b.txt", ],"#)
        #expect(!takes("Secret/a.png") && !takes("Private/b.txt"))
        #expect(takes("Secret/Deep/a.png") && takes("Private/c.txt") && takes("b.txt") && takes("a.png"))
    }
    @Test func variables() throws {
        let takes = try project(#""EXCLUDED_SOURCE_FILE_NAMES": [ "$(MINE)", "${ALSO}", "$(NOTHING)", "$(inherited)", ], "MINE": "a.png b.png", "ALSO": "$(THIRD)", "THIRD": "c.png", "LOOP": "$(LOOP)","#)
        #expect(!takes("a.png") && !takes("b.png") && !takes("c.png") && takes("d.png"))
        // One that names itself does not go on for ever.
        #expect(try project(#""EXCLUDED_SOURCE_FILE_NAMES": "$(LOOP)", "LOOP": "$(LOOP)","#)("a.png"))
    }
    /// What is said of one of Apple's systems says nothing of Android.
    @Test func otherSystems() throws {
        let takes = try project(#""EXCLUDED_SOURCE_FILE_NAMES[sdk=iphoneos*]": "a.png", "EXCLUDED_SOURCE_FILE_NAMES[sdk=macosx*]": [ "b.png", ],"#)
        #expect(takes("a.png") && takes("b.png"))
    }
    @Test func theAndroidTarget() throws {
        let project = #""EXCLUDED_SOURCE_FILE_NAMES": "a.png","#
        let alone = try self.project(project, target: #""EXCLUDED_SOURCE_FILE_NAMES": "b.png""#), both = try self.project(project, target: #""EXCLUDED_SOURCE_FILE_NAMES": [ "$(inherited)", "b.png", ],"#)
        #expect(alone("a.png") && !alone("b.png") && !both("a.png") && !both("b.png"))
        // Without a target that starts `android`, only the project speaks.
        let none = try self.project(project, target: #""EXCLUDED_SOURCE_FILE_NAMES": "b.png""#, arguments: "make")
        #expect(!none("a.png") && none("b.png"))
    }
    @Test func takenBack() throws {
        let takes = try project(#""EXCLUDED_SOURCE_FILE_NAMES": "*.png", "INCLUDED_SOURCE_FILE_NAMES": "logo.png","#)
        #expect(!takes("a.png") && takes("logo.png"))
    }
    /// The first one by its name decides, as in Gradle.
    @Test func severalProjects() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "XcodeProjectTests/\(UUID())")
        defer { try? FileManager.default.removeItem(at: folder) }
        for (name, file) in [("B", "b.png"), ("A", "a.png"), ("C", "c.png")] {
            let project = folder.appending(path: "\(name).xcodeproj/project.xcproj")
            try FileManager.default.createDirectory(at: project.deletingLastPathComponent(), withIntermediateDirectories: true)
            try #"{ "build-settings": { "EXCLUDED_SOURCE_FILE_NAMES": "\#(file)" } }"#.write(to: project, atomically: true, encoding: .utf8)
        }
        let project = XcodeProject(nextTo: folder)
        #expect(!project.takes(folder.appending(path: "a.png")) && project.takes(folder.appending(path: "b.png")) && project.takes(folder.appending(path: "c.png")))
    }
    @Test func aProjectThatCannotBeRead() throws {
        #expect(try project("\"broken")("a.png"))
    }
}
