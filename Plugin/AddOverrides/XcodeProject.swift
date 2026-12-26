import Foundation

/// The Xcode project next to `Package.swift`, which decides for the resources. The same rules as in `XcodeProject.kt`, which copies them: to change together.
struct XcodeProject {
    private let excluded: [String], included: [String]

    /// Without a project, everything is taken.
    init(nextTo package: URL) {
        let files = (try? FileManager.default.contentsOfDirectory(at: package, includingPropertiesForKeys: nil)) ?? []
        let projects = files.filter { $0.pathExtension == "xcodeproj" }.map { $0.appending(path: "project.xcproj") }.sorted { $0.path < $1.path }
        // Xcode writes a comma after the last element too: only JSON 5 accepts it.
        let content = projects.lazy.compactMap { try? Data(contentsOf: $0) }.first.flatMap { try? JSONSerialization.jsonObject(with: $0, options: .json5Allowed) } as? [String: Any] ?? [:]
        let target = (content["targets"] as? [[String: Any]])?.first { ($0["build-tool-arguments"] as? String)?.split(separator: " ").contains("android") == true }
        // The target that starts `android` comes first, then the project it inherits from.
        let levels = [target, content].compactMap { $0 }.map { $0["build-settings"] as? [String: Any] ?? [:] }
        func value(_ key: String, _ level: Int, _ depth: Int = 0) -> String {
            guard let found = levels.indices.dropFirst(level).first(where: { levels[$0][key] != nil }) else { return "" }
            let written = (levels[found][key] as? [String])?.joined(separator: " ") ?? "\(levels[found][key]!)"
            return depth > 20 ? written : written.replacing(/\$[({](\w+)[)}]/) { $0.1 == "inherited" ? value(key, found + 1, depth + 1) : value(String($0.1), 0, depth + 1) }
        }
        // A name with a space is written between quotes.
        func names(_ key: String) -> [String] { value(key, 0).matches(of: /"([^"]+)"|(\S+)/).map { String($0.1 ?? $0.2 ?? "") } }
        (excluded, included) = (names("EXCLUDED_SOURCE_FILE_NAMES"), names("INCLUDED_SOURCE_FILE_NAMES"))
    }

    func takes(_ file: URL) -> Bool { included.contains { fits(file, $0) } || !excluded.contains { fits(file, $0) } }

    /// "a.png" is a name, in any folder, and "*/Common/a.png" the end of a path. A star does not cross folders.
    private func fits(_ file: URL, _ pattern: String) -> Bool {
        let wanted = pattern.split(separator: "/"), parts = file.standardizedFileURL.path.split(separator: "/").suffix(wanted.count)
        return parts.count == wanted.count && zip(parts, wanted).allSatisfy { fnmatch(String($1), String($0), 0) == 0 }
    }
}
