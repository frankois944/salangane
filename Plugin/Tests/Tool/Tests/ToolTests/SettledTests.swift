import Foundation
import Testing
@testable import Tool

/// A screen photographed by a clock moved by hand: each look takes `seconds`, then the last one is seen again and again.
private func watch(_ looks: [Look<Int>], seconds: Double = 1, patience: Double = 60) -> (result: Result<Int, any Error>, taken: Int) {
    var time = Date(timeIntervalSince1970: 0), taken = 0
    let result = Result {
        try settled(within: patience, pause: { time += 0.5 }, now: { time }) {
            time += seconds
            taken += 1
            return looks[min(taken, looks.count) - 1]
        }
    }
    return (result, taken)
}
private func said(_ result: Result<Int, any Error>) -> String { if case .failure(let error) = result { "\(error)" } else { "" } }

@Suite struct SettledTests {
    @Test func twoLooksInARowThatAreTheSame() {
        let seen = watch([.picture(1), .picture(2), .picture(2)])
        #expect((try? seen.result.get()) == 2 && seen.taken == 3)
    }
    /// What comes between two pictures does not count: the app is still opening.
    @Test func whatIsNotReadyIsPassedOver() {
        let seen = watch([.noPlaces, .blank, .picture(1), .blank, .picture(1)])
        #expect((try? seen.result.get()) == 1 && seen.taken == 5)
    }
    /// A slow simulator: far more than twenty looks, or looks that each take longer than the whole time.
    @Test func aSlowPhoneIsWaitedFor() {
        let many = watch(Array(repeating: .noPlaces, count: 50) + [.picture(3)], patience: 300)
        #expect((try? many.result.get()) == 3 && many.taken == 52)
        let slow = watch([.picture(4)], seconds: 500)
        #expect((try? slow.result.get()) == 4 && slow.taken == 2)
    }
    @Test func whatWasMissingIsSaid() {
        for (looks, answer) in [([Look<Int>.noPlaces], "never wrote its places"), ([.blank], "stayed blank"), ([.noPlaces, .blank], "stayed blank")] {
            #expect(said(watch(looks).result).contains(answer), "\(answer)")
        }
        let moving = watch((0..<100).map { .picture($0) })
        #expect(said(moving.result).contains("never stopped moving") && said(moving.result).contains("60 seconds") && moving.taken == 40, "\(said(moving.result)) \(moving.taken)")
    }
    /// Even when one look takes all the time: two are needed to know that nothing moves.
    @Test func atLeastThreeLooks() {
        #expect(watch([.noPlaces], seconds: 500).taken == 3)
    }
}
