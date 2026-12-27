import Foundation
import Testing
@testable import Tool

@Suite struct LostNDKTests {
    private let lost = (text: "error: \(LostNDK.message)\n", status: Int32(1)), built = (text: "Build complete!", status: Int32(0))

    /// What comes out when the build answers this, one time after the other, how many times it was started, and the seconds between them.
    private func build(_ answers: [(text: String, status: Int32)]) -> (text: String, status: Int32, count: Int, pauses: [Int]) {
        var count = 0, pauses: [Int] = []
        let result = LostNDK.retry(wait: { pauses.append($0) }) { count += 1; return answers[min(count, answers.count) - 1] }
        return (result.text, result.status, count, pauses)
    }

    @Test func buildsAgain() {
        let first = build([built]), last = build([lost, lost, lost, lost, built])
        #expect(first.status == 0 && first.count == 1 && first.pauses == [])
        #expect(last.status == 0 && last.text == built.text && last.count == 5 && last.pauses == [2, 4, 6, 8])
    }
    @Test func doesNotInsist() {
        let result = build([lost])
        #expect(result.status == 1 && result.text == lost.text && result.count == 5 && result.pauses.count == 4)
    }
    @Test func onlyForThisMessage() {
        let broken = build([("error: cannot find 'a' in scope", 1), built]), said = build([(lost.text, 0), built])
        #expect(broken.status == 1 && broken.count == 1 && broken.pauses == [])
        // It did build: what it says does not matter.
        #expect(said.status == 0 && said.count == 1)
    }
    @Test func sameAsGradle() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../..").standardizedFileURL
        let kotlin = try String(contentsOf: root.appending(path: "Plugin/Android/Gradle/src/main/kotlin/io/github/frankois944/salangane/gradle/SwiftTask.kt"), encoding: .utf8)
        #expect(kotlin.contains("\"\(LostNDK.message)\""))
        #expect(kotlin.contains("repeat(\(LostNDK.tries - 1))"))
        // The time of an ordinary build: only our tests ask for another one.
        let app = try String(contentsOf: root.appending(path: "Plugin/Android/Gradle/src/main/kotlin/io/github/frankois944/salangane/gradle/SalanganeApp.kt"), encoding: .utf8)
        #expect(kotlin.contains("Thread.sleep(retryPause.get() * (attempt + 1))"))
        #expect(app.contains("\"salangane.pause\").map { it.toLong() }.orElse(\(LostNDK.pause)_000L)"))
    }
}
