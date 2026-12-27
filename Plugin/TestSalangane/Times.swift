import Foundation

/// How long each program took: where to look when the tests become slow.
enum Times {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var lines: [(began: Date, seconds: Double, text: String)] = []

    static func add(_ began: Date, _ tool: URL, _ arguments: [String]) {
        let line = (began, Date.now.timeIntervalSince(began), ([tool.lastPathComponent] + arguments).joined(separator: " "))
        lock.withLock { lines.append(line) }
    }

    /// In the order they started: when, how long, what.
    static func write(to file: URL, since start: Date) throws {
        let text = lock.withLock { lines }.sorted { $0.began < $1.began }.map { String(format: "%7.1f %7.1f  ", $0.began.timeIntervalSince(start), $0.seconds) + $0.text.replacing("\n", with: " ") }
        try (["  start seconds"] + text).joined(separator: "\n").appending("\n").write(to: file, atomically: true, encoding: .utf8)
    }
}
