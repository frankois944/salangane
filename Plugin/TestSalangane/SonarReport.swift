import Foundation

/// The lines the tests went through, in the only format Sonar reads for every language, whatever measured them.
struct SonarReport {
    private let root: String
    /// By path from the root of the repository, then by line. A line counts as soon as one of the programs went through it.
    private(set) var files: [String: [Int: Bool]] = [:]

    init(root: URL) { self.root = root.resolvingSymlinksInPath().path }

    /// What `llvm-cov export -format=lcov` writes. `copies`: the end of the path of a file built elsewhere, and where it comes from.
    mutating func add(lcov text: String, copies: [String: String] = [:]) {
        var path: String?
        for line in text.split(whereSeparator: \.isNewline) {
            if line.hasPrefix("SF:") {
                let file = String(line.dropFirst(3))
                path = local(copies.first { file.hasSuffix($0.key) }.map { "\(root)/\($0.value)" } ?? file)
            } else if line.hasPrefix("DA:"), let path {
                let numbers = line.dropFirst(3).split(separator: ",").map { Int($0) }
                if numbers.count >= 2, let number = numbers[0], let count = numbers[1] { add(path, number, count > 0) }
            }
        }
    }
    /// What JaCoCo writes: it only knows the package and the name of a file, not the folder they are in.
    mutating func add(jacoco file: URL, sources: String) throws {
        // Without its first lines, which point to a description of the format that is not there.
        let document = try XMLDocument(contentsOf: file, options: [.nodeLoadExternalEntitiesNever])
        for case let source as XMLElement in try document.nodes(forXPath: "//package/sourcefile") {
            guard let package = (source.parent as? XMLElement)?.attribute(forName: "name")?.stringValue, let name = source.attribute(forName: "name")?.stringValue, let path = local("\(root)/\(sources)/\(package)/\(name)") else { continue }
            for line in source.elements(forName: "line") {
                guard let number = line.attribute(forName: "nr")?.stringValue.flatMap(Int.init), let covered = line.attribute(forName: "ci")?.stringValue.flatMap(Int.init) else { continue }
                add(path, number, covered > 0)
            }
        }
    }
    private mutating func add(_ path: String, _ line: Int, _ isCovered: Bool) { files[path, default: [:]][line] = files[path]?[line] == true || isCovered }

    /// Nothing from outside the repository, nor from the tests, nor what a compiler added: Sonar refuses the whole report for one unknown file.
    private func local(_ file: String) -> String? {
        // The tests on the Mac reach some files through a link.
        let path = URL(filePath: file).resolvingSymlinksInPath().path
        guard path.hasPrefix(root + "/"), FileManager.default.fileExists(atPath: path) else { return nil }
        let name = String(path.dropFirst(root.count + 1))
        return name.hasPrefix("Plugin/Tests/") ? nil : name
    }

    var text: String {
        let coverage = XMLElement(name: "coverage"), document = XMLDocument(rootElement: coverage)
        (document.version, document.characterEncoding) = ("1.0", "UTF-8")
        coverage.setAttributesWith(["version": "1"])
        for (path, lines) in files.sorted(by: { $0.key < $1.key }) {
            let file = XMLElement(name: "file")
            file.setAttributesWith(["path": path])
            for (number, isCovered) in lines.sorted(by: { $0.key < $1.key }) {
                let line = XMLElement(name: "lineToCover")
                line.addAttribute(XMLNode.attribute(withName: "lineNumber", stringValue: "\(number)") as! XMLNode)
                line.addAttribute(XMLNode.attribute(withName: "covered", stringValue: "\(isCovered)") as! XMLNode)
                file.addChild(line)
            }
            coverage.addChild(file)
        }
        return document.xmlString(options: .nodePrettyPrint) + "\n"
    }
}
