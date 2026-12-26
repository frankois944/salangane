import Foundation

/// Asks a question on the keyboard, when there is one: neither Xcode nor a server has any.
///
/// SwiftPM keeps the input of a command for itself, so this goes straight to the terminal.
struct Terminal {
    private let file: Int32

    /// Servers set `CI`: some have a terminal, but nobody in front of it.
    init?(_ path: String = "/dev/tty", environment: [String: String] = ProcessInfo.processInfo.environment) {
        guard (environment["CI"] ?? "").isEmpty else { return nil }
        file = open(path, O_RDWR)
        if file < 0 { return nil }
    }

    /// Anything but a clear answer is asked again. Without an answer, it is no.
    func agrees(_ question: String) -> Bool {
        // SwiftPM starts us in the background, where reading the keyboard is refused: take its place, and give it back.
        let former = tcgetpgrp(file), handler = signal(SIGTTOU, SIG_IGN)
        tcsetpgrp(file, getpgrp())
        defer { tcsetpgrp(file, former); signal(SIGTTOU, handler) }
        while true {
            let text = Array("\(question) [yes/no] ".utf8)
            write(file, text, text.count)
            var bytes = [UInt8](repeating: 0, count: 256)
            let count = read(file, &bytes, bytes.count)
            guard count > 0 else { return false }
            switch String(decoding: bytes.prefix(count), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "yes", "y": return true
            case "no", "n": return false
            default: continue
            }
        }
    }

    func close() { _ = Darwin.close(file) }
}
