import Charts
import CoreGraphics
import Foundation
import Testing
@testable import SwiftUI

/// Each view can be written in several ways: with a key, a `LocalizedStringResource`, a plain `String`… They must all show the same thing.
@MainActor @Suite struct VariantTests {
    private let key = LocalizedStringResource("Word")
    private let plain = "Word"

    private func words<V: View>(@ViewBuilder _ view: () -> V) -> [String] { Bench { view() }.texts }

    @Test func texts() {
        #expect(words { VStack { Text("Word"); Text(key); Text(plain); Text(plain.dropLast(1)) } } == ["Word", "Word", "Word", "Wor"])
        #expect(words { Text(1234.5, format: .number) } == ["1,234.5"])
        #expect(words { Text("\(Text(verbatim: "a")) and \(Text(verbatim: "b"))") } == ["a and b"])
    }
    @Test func buttonsAndLabels() {
        let log = Log()
        let bench = Bench { VStack { Button("Word") { log("1") }; Button(key) { log("2") }; Button(plain) { log("3") }; Button("Word", systemImage: "plus") { log("4") }; Button(key, systemImage: "plus") { log("5") } } }
        #expect(bench.texts == Array(repeating: "Word", count: 5))
        for place in bench.drawings.compactMap({ if case .text = $0.kind { $0.bounds } else { nil } }) { bench.tap(place.midX, place.midY) }
        #expect(log.words == ["1", "2", "3", "4", "5"])
        #expect(words { VStack { Label("Word", systemImage: "plus"); Label(key, systemImage: "plus"); Label(plain, systemImage: "plus") } } == ["Word", "Word", "Word"])
    }
    @Test func controls() {
        #expect(words { VStack { Toggle("Word", isOn: .constant(true)); Toggle(key, isOn: .constant(true)) }.toggleStyle(.switch) } == ["Word", "Word"])
        #expect(words { Picker(key, selection: .constant(1)) { Text(verbatim: "One").tag(1) }.pickerStyle(.segmented) } == ["One"])
        // An empty field shows what it expects.
        #expect(words { VStack { TextField("Word", text: .constant("")); TextField(key, text: .constant("")); TextField(plain, text: .constant("")); TextField("", text: .constant(""), prompt: Text(verbatim: "Hint")) } } == ["Word", "Word", "Word", "Hint"])
        let bench = Bench { LabeledContent { Text(verbatim: "value") } label: { Text(verbatim: "name") } }
        #expect(bench.place("name")!.minX == 0 && bench.place("value")!.maxX == 400)
    }
    @Test func sections() {
        #expect(words { List { Section("Word") { Text(verbatim: "1") }; Section(key) { Text(verbatim: "2") }; Section(plain) { Text(verbatim: "3") } } } == ["Word", "1", "Word", "2", "Word", "3"])
        #expect(words { List { Section { Text(verbatim: "1") } header: { Text(verbatim: "top") }; Section { Text(verbatim: "2") } footer: { Text(verbatim: "bottom") } } } == ["top", "1", "2", "bottom"])
        struct Row: Identifiable { let id: Int }
        #expect(words { List([Row(id: 1), Row(id: 2)]) { Text(verbatim: "row \($0.id)") } } == ["row 1", "row 2"])
    }
    @Test func titlesAndLinks() {
        func page<V: View>(@ViewBuilder _ content: () -> V) -> Bench { Bench { NavigationStack { content() } } }
        #expect(page { Color.red.navigationTitle("Word") }.shows("Word"))
        #expect(page { Color.red.navigationTitle(key).navigationBarTitleDisplayMode(.inline).toolbarBackground(.hidden, for: .navigationBar) }.shows("Word"))
        #expect(page { Color.red.navigationTitle(plain).toolbar { Text(verbatim: "tool") } }.shows("tool"))
        for index in 0..<3 {
            let bench = page { VStack { NavigationLink("Word 0", value: 0); NavigationLink(LocalizedStringResource("Word 1"), value: 1); NavigationLink(String("Word 2"), value: 2) }.navigationDestination(for: Int.self) { Text(verbatim: "page \($0)") } }
            bench.tap("Word \(index)")
            #expect(bench.shows("page \(index)"))
        }
    }
    @Test func alerts() {
        func opened<V: View>(@ViewBuilder _ content: (AnyView) -> V) -> [String] { words { content(AnyView(Color.red)) } }
        let yes = Binding.constant(true), data: Int? = 7
        #expect(opened { $0.alert("Word", isPresented: yes) { Button("Yes") {} } } == ["Word", "Yes"])
        #expect(opened { $0.alert(key, isPresented: yes) { Button("Yes") {} } } == ["Word", "Yes"])
        #expect(opened { $0.alert(key, isPresented: yes) { Button("Yes") {} } message: { Text(verbatim: "why") } } == ["Word", "why", "Yes"])
        #expect(opened { $0.alert("Word", isPresented: yes, presenting: data) { Button(String("Yes \($0)")) {} } } == ["Word", "Yes 7"])
        #expect(opened { $0.alert("Word", isPresented: yes, presenting: data) { Button(String("Yes \($0)")) {} } message: { Text(verbatim: "why \($0)") } } == ["Word", "why 7", "Yes 7"])
        #expect(opened { $0.alert(key, isPresented: yes, presenting: data) { Button(String("Yes \($0)")) {} } } == ["Word", "Yes 7"])
        #expect(opened { $0.alert(key, isPresented: yes, presenting: data) { Button(String("Yes \($0)")) {} } message: { Text(verbatim: "why \($0)") } } == ["Word", "why 7", "Yes 7"])
    }

    /// Nothing is read aloud yet, but what an app writes must build and change nothing on the screen.
    @Test func accessibilityChangesNothing() {
        let plain = Bench { Text(verbatim: "Word") }.drawings.map(\.bounds)
        let bench = Bench {
            Text(verbatim: "Word")
                .accessibilityLabel("a").accessibilityLabel(key).accessibilityLabel(self.plain).accessibilityLabel(Text(verbatim: "a"))
                .accessibilityValue("a").accessibilityValue(key).accessibilityValue(self.plain).accessibilityValue(Text(verbatim: "a"))
                .accessibilityHint("a").accessibilityHint(key).accessibilityHint(self.plain).accessibilityHint(Text(verbatim: "a"))
                .accessibilityHidden(true).accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityRemoveTraits([.isHeader])
                .accessibilityRespondsToUserInteraction().accessibilityAction {}.accessibilityAction(named: "a") {}.accessibilityAdjustableAction { _ in }.accessibilitySortPriority(1)
        }
        #expect(bench.drawings.map(\.bounds) == plain)
        AccessibilityNotification.Announcement("a").post()
    }
    /// The same for what Android decides by itself.
    @Test func settingsThatChangeNothing() {
        let bench = Bench {
            ScrollView { TextField("Word", text: .constant("")).submitLabel(.done).autocorrectionDisabled().textInputAutocapitalization(.never).contentTransition(.numericText()) }
                .scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.immediately).scrollIndicators(.never).controlSize(.large).presentationCompactAdaptation(.popover)
        }
        #expect(bench.texts == ["Word"])
    }
}

@MainActor @Suite struct ChartVariantTests {
    private struct Point: Identifiable { let id: Int, value: Double }
    @Test func pointsSymbolsAndCurves() {
        let points = [Point(id: 0, value: 0), Point(id: 1, value: 10), Point(id: 2, value: 5)]
        let bench = Bench {
            Chart {
                ForEach(points) { LineMark(x: .value("x", $0.id), y: .value("y", $0.value)).interpolationMethod(.monotone).lineStyle(StrokeStyle(lineWidth: 5)).foregroundStyle(Color.red) }
                ForEach(points) { PointMark(x: .value("x", $0.id), y: .value("y", $0.value)).symbol { Color.blue.frame(width: 10, height: 10) } }
                PointMark(x: .value("x", 1), y: .value("y", 5.0)).foregroundStyle(Color.green).annotation(position: .bottom, spacing: 2, overflowResolution: .init(x: .fit(to: .chart), y: .automatic)) { Text(verbatim: "note") }
            }
            .chartXScale(domain: 0...2).chartYScale(domain: 0...10)
            .chartXAxis { AxisMarks(values: [0, 1, 2]) { value in if let number = value.as(Int.self), number > 0, value.as(Double.self) != nil { AxisValueLabel { Text(verbatim: "D\(number)") } } } }
            .chartYAxis { AxisMarks(position: .trailing, values: [0, 10]) { _ in AxisGridLine() } }
            .chartXAxisLabel(position: .bottom, alignment: .center) { Text(verbatim: "Days") }
            .frame(width: 366, height: 350)
        }
        #expect(Set(bench.texts) == ["note", "D1", "D2", "Days"])
        #expect(bench.shapes(.blue).count == 3)
        // A monotone curve does not go over its points.
        let curve = bench.drawings.first { if case .stroke(_, let width) = $0.kind { width == 5 } else { false } }!.bounds, marks = bench.shapes(.blue)
        #expect(abs(curve.minY - marks[1].midY) < 0.5 && abs(curve.maxY - marks[0].midY) < 0.5)
    }
}
