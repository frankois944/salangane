import Charts
import SwiftUI

/// Swift Charts: a line, its points, and a rule on the chosen day.
struct ChartDemo: View {
    @State private var day = 4.0
    private let temperatures = [12.0, 14, 13, 17, 21, 19, 22]

    var body: some View {
        VStack(spacing: 24) {
            Chart {
                ForEach(Array(temperatures.enumerated()), id: \.offset) { index, value in
                    LineMark(x: .value("Day", index + 1), y: .value("Temperature", value))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(.orange)
                        .lineStyle(StrokeStyle(lineWidth: 3))
                }
                ForEach(Array(temperatures.enumerated()), id: \.offset) { index, value in
                    PointMark(x: .value("Day", index + 1), y: .value("Temperature", value)).foregroundStyle(.orange)
                }
                RuleMark(x: .value("Day", Int(day))).foregroundStyle(.gray)
            }
            .chartYScale(domain: 0...25)
            .chartXScale(domain: 0.5...7.5)
            .chartXAxis { AxisMarks(values: [1, 2, 3, 4, 5, 6, 7]) { value in AxisValueLabel { label(value.as(Int.self)) } } }
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 10, 20]) { value in
                    AxisGridLine().foregroundStyle(.gray.opacity(0.3))
                    AxisValueLabel { label(value.as(Int.self)) }
                }
            }
            .frame(maxWidth: 480, maxHeight: 300)
            Text("Day \(Int(day)): \(Int(temperatures[Int(day) - 1])) °C").font(.headline).monospacedDigit()
            NumberPicker(number: $day, bounds: 1...7).frame(maxWidth: 420)
        }
        .padding()
        .pageTitle("A chart")
    }

    private func label(_ number: Int?) -> some View { Text(verbatim: number.map { "\($0)" } ?? "").font(.caption).foregroundStyle(.secondary) }
}
