import Foundation

/// Asks a question on the keyboard, when there is one: neither Xcode nor a server has any.
///
/// SwiftPM keeps the input of a command for itself, so this goes straight to the terminal.
struct Terminal {
    /// `folder`: yes, but there.
    enum Answer: Equatable { case yes, no, folder(URL) }
    private let file: Int32

    /// Servers set `CI`: some have a terminal, but nobody in front of it.
    init?(_ path: String = "/dev/tty", environment: [String: String] = ProcessInfo.processInfo.environment) {
        guard (environment["CI"] ?? "").isEmpty else { return nil }
        file = open(path, O_RDWR)
        if file < 0 { return nil }
    }

    func agrees(_ question: String) -> Bool { ask(question, canMove: false) == .yes }

    /// Anything but a clear answer is asked again. Without an answer, it is no.
    func ask(_ question: String, canMove: Bool) -> Answer {
        // SwiftPM starts us in the background, where reading the keyboard is refused: take its place, and give it back.
        let former = tcgetpgrp(file), handler = signal(SIGTTOU, SIG_IGN)
        tcsetpgrp(file, getpgrp())
        defer { tcsetpgrp(file, former); signal(SIGTTOU, handler) }
        while true {
            guard let answer = read("\(question) [\(canMove ? "yes/no/other folder" : "yes/no")] ") else { return .no }
            switch answer.lowercased() {
            case "yes", "y": return .yes
            case "no", "n": return .no
            case "other folder", "other", "folder", "o":
                // Not in the `case`: there, it would only count for the last word.
                guard canMove else { continue }
                guard let path = read("Folder: ") else { return .no }
                if let folder = Self.folder(path) { return .folder(folder) }
                write("Its full path is needed, without \":\"\n")
            // The path itself is clear enough.
            default: if canMove, let folder = Self.folder(answer) { return .folder(folder) }
            }
        }
    }

    /// As typed, or as the Finder writes it when a folder is dropped on the terminal: "/my\ folder ".
    static func folder(_ text: String, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL? {
        var path = text.trimmingCharacters(in: .whitespaces)
        if path.count > 1, let quote = path.first, "'\"".contains(quote), path.last == quote { path = String(path.dropFirst().dropLast()) } else { path = path.replacing(/\\(.)/) { $0.1 } }
        if path == "~" || path.hasPrefix("~/") { path = home.path + path.dropFirst() }
        // `swift.tools` separates its folders with ":".
        return path.hasPrefix("/") && !path.contains(":") ? URL(filePath: path, directoryHint: .isDirectory).standardizedFileURL : nil
    }

    private func write(_ text: String) {
        let bytes = Array(text.utf8)
        _ = Darwin.write(file, bytes, bytes.count)
    }
    private func read(_ question: String) -> String? {
        write(question)
        var bytes = [UInt8](repeating: 0, count: 1024)
        let count = Darwin.read(file, &bytes, bytes.count)
        return count > 0 ? String(decoding: bytes.prefix(count), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) : nil
    }

    func close() { _ = Darwin.close(file) }
}
