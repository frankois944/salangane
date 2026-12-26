import Foundation
import Testing
@testable import Tool

@Suite struct SonarReportTests {
    private let root = FileManager.default.temporaryDirectory.appending(path: "salangane-sonar-\(UUID().uuidString)", directoryHint: .isDirectory)
    private func put(_ path: String, _ text: String = "") throws -> URL {
        let file = root.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    @Test func swift() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try put("Plugin/Sources/A.swift"), test = try put("Plugin/Tests/T.swift")
        var report = SonarReport(root: root)
        report.add(lcov: "SF:\(file.path)\nFN:1,main\nDA:1,3\nDA:2,0\nDA:3,0\nDA:wrong\nend_of_record\nSF:\(test.path)\nDA:1,1\nSF:/usr/include/stdio.h\nDA:1,1\nSF:\(root.path)/Plugin/Gone.swift\nDA:9,1\n")
        // Only our code, and nothing that is not there.
        #expect(report.files == ["Plugin/Sources/A.swift": [1: true, 2: false, 3: false]])
        // Another program went through line 2, and not through line 1: both count.
        report.add(lcov: "SF:\(file.path)\nDA:1,0\nDA:2,7\n")
        #expect(report.files == ["Plugin/Sources/A.swift": [1: true, 2: true, 3: false]])
    }
    @Test func filesBuiltElsewhere() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try put("Plugin/A.swift")
        _ = try put("Plugin/Android/Overrides/Foundation.swift")
        try FileManager.default.createDirectory(at: root.appending(path: "Plugin/Tests"), withIntermediateDirectories: true)
        let link = root.appending(path: "Plugin/Tests/A.swift")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
        var report = SonarReport(root: root)
        report.add(lcov: "SF:\(link.path)\nDA:1,1\nSF:/cache/SalanganeOverrides/Foundation.swift\nDA:4,1\n", copies: ["/SalanganeOverrides/Foundation.swift": "Plugin/Android/Overrides/Foundation.swift"])
        #expect(report.files == ["Plugin/A.swift": [1: true], "Plugin/Android/Overrides/Foundation.swift": [4: true]])
    }
    @Test func kotlin() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try put("Kotlin/src/io/a/Page.kt")
        let measured = try put("kotlin.xml", """
            <?xml version="1.0" encoding="UTF-8"?><!DOCTYPE report PUBLIC "-//JACOCO//DTD Report 1.1//EN" "report.dtd">
            <report name="app"><package name="io/a"><sourcefile name="Page.kt"><line nr="3" mi="0" ci="2" mb="0" cb="0"/><line nr="4" mi="5" ci="0" mb="0" cb="0"/><counter type="LINE" missed="1" covered="1"/></sourcefile>
            <sourcefile name="Inlined.kt"><line nr="900" mi="0" ci="2" mb="0" cb="0"/></sourcefile></package></report>
            """)
        var report = SonarReport(root: root)
        try report.add(jacoco: measured, sources: "Kotlin/src")
        #expect(report.files == ["Kotlin/src/io/a/Page.kt": [3: true, 4: false]])
    }
    @Test func written() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let b = try put("b.swift"), a = try put("a & \"c\".swift")
        var report = SonarReport(root: root)
        report.add(lcov: "SF:\(b.path)\nDA:10,1\nDA:2,0\nSF:\(a.path)\nDA:1,1\n")
        let document = try XMLDocument(xmlString: report.text)
        #expect(try document.nodes(forXPath: "/coverage[@version='1']/file/@path").map(\.stringValue) == ["a & \"c\".swift", "b.swift"])
        #expect(try document.nodes(forXPath: "//file[2]/lineToCover/@lineNumber").map(\.stringValue) == ["2", "10"])
        #expect(try document.nodes(forXPath: "//file[2]/lineToCover/@covered").map(\.stringValue) == ["false", "true"])
    }
}
