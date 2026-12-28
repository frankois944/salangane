import SwiftUI

/// The ways to place views: grids, a view that chooses its version, and a layout written by the app.
struct LayoutDemo: View {
    @State private var isWide = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                part("A grid") {
                    Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 8) {
                        GridRow { Text("Planet").bold(); Text("Moons").bold() }
                        GridRow { Text("Mars"); Text(verbatim: "2") }
                        GridRow { Text("Neptune"); Text(verbatim: "16") }
                    }
                }
                part("As many columns as there is room for") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 8)], spacing: 8) {
                        ForEach(0..<12) { index in
                            RoundedRectangle(cornerRadius: 10).fill(Color(hue: Double(index) / 12, saturation: 0.6, brightness: 0.9)).frame(height: 44)
                        }
                    }
                }
                part("The first version that fits") {
                    VStack(alignment: .leading) {
                        ViewThatFits(in: .horizontal) {
                            Label("There is room for the whole text", systemImage: "checkmark.circle.fill")
                            Image(systemName: "checkmark.circle.fill")
                        }
                        .frame(maxWidth: isWide ? .infinity : 60, alignment: .leading)
                        Button(isWide ? "Less room" : "More room") { withAnimation { isWide.toggle() } }.buttonStyle(.bordered)
                    }
                }
                part("A layout of your own") {
                    Flow {
                        ForEach(["Swift", "SwiftUI", "Kotlin", "Java", "Android", "iOS", "watchOS"], id: \.self) { word in
                            Text(verbatim: word).font(.callout).padding(.horizontal, 12).padding(.vertical, 6).background(.blue.opacity(0.2), in: .capsule)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .pageTitle("Layout")
    }

    private func part(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            content()
        }
    }
}

/// Places its views one after the other, and starts a new line when there is no room left.
private struct Flow: Layout {
    private let spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews.map { $0.sizeThatFits(.unspecified) }, in: proposal.width ?? .infinity).size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let places = arrange(subviews.map { $0.sizeThatFits(.unspecified) }, in: bounds.width).places
        for (view, place) in zip(subviews, places) {
            view.place(at: CGPoint(x: bounds.minX + place.x, y: bounds.minY + place.y), anchor: .topLeading, proposal: .unspecified)
        }
    }
    private func arrange(_ sizes: [CGSize], in width: CGFloat) -> (places: [CGPoint], size: CGSize) {
        var places: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for size in sizes {
            if x > 0, x + size.width > width { (x, y, line) = (0, y + line + spacing, 0) }
            places.append(CGPoint(x: x, y: y))
            widest = max(widest, x + size.width)
            line = max(line, size.height)
            x += size.width + spacing
        }
        return (places, CGSize(width: widest, height: y + line))
    }
}
