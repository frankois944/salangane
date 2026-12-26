import SwiftUI
import Testing

/// What a test holds to act on a view, and what the views tell it.
@MainActor final class Remote {
    var log: [String] = []
    var value: Binding<Int>?
    var values: [Int: Binding<Int>] = [:]
    func count(_ word: String) -> Int { log.filter { $0 == word }.count }
}
@Observable @MainActor final class Model { var number = 1; var other = 1; var names = ["a", "b", "c"]; var isOn = false }

private struct Counter: View {
    let remote: Remote
    @State private var value = 10
    var body: some View {
        remote.log.append("counter")
        remote.value = $value
        return Block("counter", CGFloat(value), 20)
    }
}
private struct Row: View {
    let remote: Remote, id: Int
    @State private var value = 10
    var body: some View { remote.values[id] = $value; return Block("row\(id)", CGFloat(value), 20) }
}
private struct Child: View {
    let remote: Remote
    @Binding var number: Int
    var body: some View { remote.value = $number; return Block("child", CGFloat(number), 20) }
}
private struct Parent: View {
    let remote: Remote
    @State private var number = 30
    var body: some View { VStack(spacing: 0) { Block("parent", CGFloat(number), 20); Child(remote: remote, number: $number) } }
}
private struct Reads: View {
    let model: Model, remote: Remote, word: String, path: KeyPath<Model, Int>
    var body: some View { remote.log.append(word); return Block(word, CGFloat(model[keyPath: path]), 20) }
}
private struct SizeKey: EnvironmentKey { static let defaultValue: CGFloat = 5 }
extension EnvironmentValues { fileprivate var side: CGFloat { get { self[SizeKey.self] } set { self[SizeKey.self] = newValue } } }
private struct Side: View {
    let name: String
    @Environment(\.side) private var side
    var body: some View { Block(name, side, 20) }
}
private struct Shared: View {
    @Environment(Model.self) private var model
    var body: some View { Block("shared", CGFloat(model.number), 20) }
}

@MainActor @Suite struct StateTests {
    @Test func stateChangesTheScreen() async {
        let remote = Remote(), stage = Stage { Counter(remote: remote) }
        expect(stage, "counter", 145, 190, 10, 20)
        remote.value?.wrappedValue = 60
        await stage.settle()
        #expect(remote.value?.wrappedValue == 60)
        expect(stage, "counter", 120, 190, 60, 20)
    }
    @Test func sameValueDoesNotRebuild() async {
        let remote = Remote(), stage = Stage { Counter(remote: remote) }
        let before = remote.count("counter")
        remote.value?.wrappedValue = 10
        await stage.settle()
        #expect(remote.count("counter") == before)
    }
    @Test func severalChangesRebuildOnce() async {
        let remote = Remote(), stage = Stage { Counter(remote: remote) }
        let before = remote.count("counter")
        for number in 20..<30 { remote.value?.wrappedValue = number }
        await stage.settle()
        #expect(remote.count("counter") == before + 1)
        #expect(stage["counter"]?.width == 29)
    }
    @Test func bindingWritesToItsOwner() async {
        let remote = Remote(), stage = Stage { Parent(remote: remote) }
        remote.value?.wrappedValue = 80
        await stage.settle()
        #expect(stage["parent"]?.width == 80)
        #expect(stage["child"]?.width == 80)
    }
    @Test func stateSurvivesItsParent() async {
        let remote = Remote(), model = Model()
        let stage = Stage { Observing(model) { model in VStack(spacing: 0) { Block("n", CGFloat(model.number), 20); Counter(remote: remote) } } }
        remote.value?.wrappedValue = 44
        await stage.settle()
        model.number = 70
        await stage.settle()
        #expect(stage["n"]?.width == 70)
        #expect(stage["counter"]?.width == 44)
    }
    @Test func anotherIdentityForgetsTheState() async {
        let remote = Remote(), model = Model()
        let stage = Stage { Observing(model) { Counter(remote: remote).id($0.number) } }
        remote.value?.wrappedValue = 44
        await stage.settle()
        model.number = 2
        await stage.settle()
        #expect(stage["counter"]?.width == 10)
    }
    @Test func aBranchHasItsOwnState() async {
        let remote = Remote(), model = Model()
        let stage = Stage { Observing(model) { model in if model.isOn { Counter(remote: remote) } else { Counter(remote: remote) } } }
        remote.value?.wrappedValue = 44
        await stage.settle()
        model.isOn = true
        await stage.settle()
        #expect(stage["counter"]?.width == 10)
    }
    @Test func onlyWhatReadsTheValueIsRebuilt() async {
        let remote = Remote(), model = Model()
        let stage = Stage { VStack { Reads(model: model, remote: remote, word: "number", path: \.number); Reads(model: model, remote: remote, word: "other", path: \.other) } }
        remote.log = []
        model.number = 50
        await stage.settle()
        #expect(remote.log == ["number"])
        #expect(stage["number"]?.width == 50)
    }
    @Test func objectFromTheEnvironment() async {
        let model = Model(), stage = Stage { VStack { Shared() }.environment(model) }
        model.number = 33
        await stage.settle()
        #expect(stage["shared"]?.width == 33)
    }
    @Test func environmentGoesDownAndTheNearestWins() {
        let stage = Stage { VStack { Side(name: "default"); VStack { Side(name: "outer"); Side(name: "inner").environment(\.side, 40) }.environment(\.side, 20) } }
        #expect(stage["default"]?.width == 5)
        #expect(stage["outer"]?.width == 20)
        #expect(stage["inner"]?.width == 40)
    }
    @Test func environmentChangesLater() async {
        let model = Model(), stage = Stage { Observing(model) { Side(name: "a").environment(\.side, CGFloat($0.number)) } }
        model.number = 25
        await stage.settle()
        #expect(stage["a"]?.width == 25)
    }
    /// The content of these containers is called later than `body`: what it reads must still be followed.
    @Test func valuesReadInsideContainers() async {
        let model = Model()
        let stage = Stage { VStack(spacing: 0) {
            ForEach(0..<1) { _ in Block("each", CGFloat(model.number), 20) }
            GeometryReader { _ in Block("reader", CGFloat(model.number), 20) }
            ScrollViewReader { _ in Block("scroll", CGFloat(model.number), 20) }
        } }
        model.number = 66
        await stage.settle()
        #expect(stage["each"]?.width == 66)
        #expect(stage["reader"]?.width == 66)
        #expect(stage["scroll"]?.width == 66)
    }
    @Test func bindingToAPart() {
        struct Point { var x = 1, y = 2 }
        var point = Point()
        let binding = Binding(get: { point }, set: { point = $0 })
        binding.y.wrappedValue = 9
        #expect(point.x == 1 && point.y == 9)
        #expect(Binding<Int>.constant(4).wrappedValue == 4)
    }
    @Test func bindable() {
        let model = Model(), bindable = Bindable(model)
        bindable.number.wrappedValue = 8
        #expect(model.number == 8)
    }
    @Test func optionalBinding() {
        var value: Int? = 3
        let base = Binding(get: { value }, set: { value = $0 })
        let sure = Binding(base)
        sure?.wrappedValue = 5
        #expect(value == 5)
        value = nil
        #expect(Binding(base) == nil)
    }
}

/// Rebuilds its content when the model changes.
struct Observing<Content: View>: View {
    let model: Model, content: (Model) -> Content
    init(_ model: Model, @ViewBuilder _ content: @escaping (Model) -> Content) { (self.model, self.content) = (model, content) }
    var body: some View { content(model) }
}

@MainActor @Suite struct IdentityTests {
    @Observable @MainActor final class Items { var ids = [1, 2, 3] }
    private struct Rows: View {
        let items: Items, remote: Remote
        var body: some View { VStack(spacing: 0) { ForEach(items.ids, id: \.self) { id in Row(remote: remote, id: id).onAppear { remote.log.append("+\(id)") }.onDisappear { remote.log.append("-\(id)") } } } }
    }
    @Test func aRowThatMovesKeepsItsState() async {
        let items = Items(), remote = Remote(), stage = Stage { Rows(items: items, remote: remote) }
        remote.values[1]?.wrappedValue = 77
        await stage.settle()
        items.ids = [3, 2, 1]
        await stage.settle()
        expect(stage, "row1", 111.5, 210, 77, 20)
        expect(stage, "row3", 145, 170, 10, 20)
        #expect(!remote.log.contains { $0.hasPrefix("-") })
    }
    @Test func addingAndRemoving() async {
        let items = Items(), remote = Remote(), stage = Stage { Rows(items: items, remote: remote) }
        remote.values[3]?.wrappedValue = 77
        await stage.settle()
        remote.log = []
        items.ids = [4, 1, 3]
        await stage.settle()
        #expect(remote.log.sorted() == ["+4", "-2"])
        #expect(stage["row3"]?.width == 77)
        expect(stage, "row4", 145, 170, 10, 20)
        items.ids = []
        await stage.settle()
        #expect(Set(remote.log) == ["+4", "-2", "-4", "-1", "-3"])
    }
}

@MainActor @Suite struct LifecycleTests {
    @Test func appearAndDisappear() async {
        let remote = Remote(), model = Model()
        let stage = Stage { Observing(model) { model in if model.isOn { Block("a", 10, 10).onAppear { remote.log.append("appear") }.onDisappear { remote.log.append("disappear") } } } }
        #expect(remote.log == [])
        model.isOn = true; await stage.settle()
        #expect(remote.log == ["appear"])
        model.number = 5; await stage.settle()
        #expect(remote.log == ["appear"])
        model.isOn = false; await stage.settle()
        #expect(remote.log == ["appear", "disappear"])
        model.isOn = true; await stage.settle()
        #expect(remote.log == ["appear", "disappear", "appear"])
    }
    /// The outermost first, then its content from last to first. Several times: an order that comes from a dictionary changes every time.
    @Test func appearingOrder() {
        for _ in 0..<5 {
            let remote = Remote()
            _ = Stage { VStack { ForEach(0..<6) { index in Block("\(index)", 10, 10).onAppear { remote.log.append("\(index)") } } }.onAppear { remote.log.append("stack") } }
            #expect(remote.log == ["stack", "5", "4", "3", "2", "1", "0"])
        }
    }
    @Test func onChange() async {
        let remote = Remote(), model = Model()
        let stage = Stage { Observing(model) { model in
            Block("a", 10, 10)
                .onChange(of: model.number) { old, new in remote.log.append("\(old)>\(new)") }
                .onChange(of: model.other, initial: true) { remote.log.append("other \(model.other)") }
        } }
        #expect(remote.log == ["other 1"])
        model.number = 4; await stage.settle()
        model.number = 4; await stage.settle()
        model.other = 2; await stage.settle()
        #expect(remote.log == ["other 1", "1>4", "other 2"])
    }
    @Test func changeMadeWhileAppearing() async {
        let model = Model()
        let stage = Stage { Observing(model) { model in Block("a", CGFloat(model.number), 10).onAppear { model.number = 90 } } }
        await stage.settle()
        #expect(stage["a"]?.width == 90)
    }
    @Test func taskStartsAndIsCancelled() async throws {
        let remote = Remote(), model = Model()
        let stage = Stage { Observing(model) { model in if !model.isOn { Block("a", 10, 10).task(id: model.number) {
            remote.log.append("start \(model.number)")
            do { try await Task.sleep(for: .seconds(60)) } catch { remote.log.append("cancelled") }
        } } } }
        func wait(for count: Int) async throws { for _ in 0..<100 where remote.log.count < count { await stage.settle(); try await Task.sleep(for: .milliseconds(10)) } }
        try await wait(for: 1)
        #expect(remote.log == ["start 1"])
        model.number = 2
        try await wait(for: 3)
        #expect(remote.log.sorted() == ["cancelled", "start 1", "start 2"])
        model.isOn = true
        try await wait(for: 4)
        #expect(remote.count("cancelled") == 2)
    }
    @Test func geometryIsReportedWhenItChanges() async {
        let remote = Remote(), model = Model()
        let stage = Stage { Observing(model) { model in
            Color.red.frame(width: CGFloat(model.number), height: 20).onGeometryChange(for: CGFloat.self) { $0.size.width } action: { remote.log.append("\(Int($0))") }
        } }
        model.number = 30; await stage.settle()
        model.other = 30; await stage.settle()
        #expect(remote.log == ["1", "30"])
    }
}

private struct Longest: PreferenceKey {
    static let defaultValue: [Anchor<CGRect>] = []
    static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) { value += nextValue() }
}
@MainActor @Suite struct PreferenceTests {
    @Test func anchorsGoUpInOrder() async {
        let model = Model()
        let stage = Stage { Observing(model) { model in VStack(spacing: 0) {
            ForEach(model.names, id: \.self) { _ in Color.red.frame(width: 50, height: 20).anchorPreference(key: Longest.self, value: .bounds) { [$0] } }
        }
        .overlayPreferenceValue(Longest.self) { anchors in
            GeometryReader { proxy in ForEach(anchors.indices, id: \.self) { index in let place = proxy[anchors[index]]; Block("mark\(index)", place.width, 5).offset(y: place.minY) } }
        } } }
        expect(stage, "mark0", 125, 170, 50, 5)
        expect(stage, "mark2", 125, 210, 50, 5)
        model.names = ["a"]
        await stage.settle()
        expect(stage, "mark0", 125, 190, 50, 5)
    }
}
