import SwiftUI
import Testing

@Suite struct PathTests {
    private func isNear(_ a: CGRect, _ b: CGRect, _ gap: CGFloat = 0.2) -> Bool { abs(a.minX - b.minX) < gap && abs(a.minY - b.minY) < gap && abs(a.maxX - b.maxX) < gap && abs(a.maxY - b.maxY) < gap }
    private func isNear(_ a: CGPoint?, _ x: CGFloat, _ y: CGFloat, _ gap: CGFloat = 0.2) -> Bool { a.map { abs($0.x - x) < gap && abs($0.y - y) < gap } ?? false }

    @Test func bounds() {
        #expect(Path(CGRect(x: 1, y: 2, width: 30, height: 40)).boundingRect == CGRect(x: 1, y: 2, width: 30, height: 40))
        #expect(isNear(Path(ellipseIn: CGRect(x: 0, y: 0, width: 80, height: 40)).boundingRect, CGRect(x: 0, y: 0, width: 80, height: 40)))
        #expect(Path().isEmpty && Path().boundingRect.isNull)
        // Around the curve itself, not its control point.
        #expect(isNear(Path { $0.move(to: .zero); $0.addQuadCurve(to: CGPoint(x: 100, y: 0), control: CGPoint(x: 50, y: 100)) }.boundingRect, CGRect(x: 0, y: 0, width: 100, height: 50)))
    }
    @Test func contains() {
        let circle = Path(ellipseIn: CGRect(x: 0, y: 0, width: 100, height: 100))
        #expect(circle.contains(CGPoint(x: 50, y: 50)) && !circle.contains(CGPoint(x: 5, y: 5)))
        let round = Path(roundedRect: CGRect(x: 0, y: 0, width: 100, height: 100), cornerRadius: 30)
        #expect(round.contains(CGPoint(x: 50, y: 2)) && !round.contains(CGPoint(x: 2, y: 2)))
        // Not closed: treated as if it were.
        let corner = Path { $0.addLines([.zero, CGPoint(x: 100, y: 0), CGPoint(x: 0, y: 100)]) }
        #expect(corner.contains(CGPoint(x: 20, y: 20)) && !corner.contains(CGPoint(x: 80, y: 80)))
    }
    @Test func overlappingOutlines() {
        let path = Path { $0.addRect(CGRect(x: 0, y: 0, width: 100, height: 100)); $0.addRect(CGRect(x: 25, y: 25, width: 50, height: 50)) }
        #expect(path.contains(CGPoint(x: 50, y: 50)))
        #expect(!path.contains(CGPoint(x: 50, y: 50), eoFill: true))
        #expect(path.contains(CGPoint(x: 10, y: 10), eoFill: true))
    }
    @Test func arcs() {
        let quarter = Path { $0.addArc(center: .zero, radius: 10, startAngle: .zero, endAngle: .degrees(90), clockwise: false) }
        #expect(isNear(quarter.boundingRect, CGRect(x: 0, y: 0, width: 10, height: 10)))
        #expect(isNear(quarter.currentPoint, 0, 10))
        let rest = Path { $0.addArc(center: .zero, radius: 10, startAngle: .zero, endAngle: .degrees(90), clockwise: true) }
        #expect(isNear(rest.boundingRect, CGRect(x: -10, y: -10, width: 20, height: 20)))
        let joined = Path { $0.move(to: CGPoint(x: -50, y: 0)); $0.addArc(center: .zero, radius: 10, startAngle: .zero, endAngle: .degrees(90), clockwise: false) }
        #expect(isNear(joined.boundingRect, CGRect(x: -50, y: 0, width: 60, height: 10)))
    }
    @Test func transforms() {
        let path = Path(CGRect(x: 0, y: 0, width: 10, height: 20))
        #expect(isNear(path.applying(CGAffineTransform(rotationAngle: .pi / 2)).boundingRect, CGRect(x: -20, y: 0, width: 20, height: 10)))
        #expect(path.offsetBy(dx: 5, dy: 6).boundingRect == CGRect(x: 5, y: 6, width: 10, height: 20))
        // The last one written applies first.
        #expect(isNear(CGPoint(x: 1, y: 1).applying(CGAffineTransform(translationX: 10, y: 0).scaledBy(x: 2, y: 2)), 12, 2))
        #expect(isNear(CGPoint(x: 1, y: 1).applying(CGAffineTransform(translationX: 10, y: 0).concatenating(CGAffineTransform(scaleX: 2, y: 2))), 22, 2))
        let turn = CGAffineTransform(rotationAngle: 0.4).translatedBy(x: 3, y: 4).scaledBy(x: 2, y: 5)
        #expect(isNear(CGPoint(x: 7, y: 8).applying(turn).applying(turn.inverted()), 7, 8))
    }
    @Test func trimming() {
        let line = Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: 100, y: 0)); $0.addLine(to: CGPoint(x: 100, y: 100)) }
        #expect(isNear(line.trimmedPath(from: 0.25, to: 0.75).boundingRect, CGRect(x: 50, y: 0, width: 50, height: 50)))
        #expect(isNear(line.trimmedPath(from: 0, to: 0.5).currentPoint, 100, 0))
        #expect(line.trimmedPath(from: 0.5, to: 0.5).boundingRect.width < 0.01 || line.trimmedPath(from: 0.5, to: 0.5).isEmpty)
        #expect(isNear(Path(ellipseIn: CGRect(x: 0, y: 0, width: 100, height: 100)).trimmedPath(from: 0, to: 0.25).boundingRect, CGRect(x: 50, y: 50, width: 50, height: 50), 0.5))
    }
    @Test func combining() {
        let a = Path(CGRect(x: 0, y: 0, width: 60, height: 60)), b = Path(CGRect(x: 40, y: 0, width: 60, height: 60))
        let both = a.union(b), less = a.subtracting(b)
        #expect(isNear(both.boundingRect, CGRect(x: 0, y: 0, width: 100, height: 60)))
        for x in [20.0, 50, 80] { #expect(both.contains(CGPoint(x: x, y: 30))) }
        #expect(less.contains(CGPoint(x: 20, y: 30)) && !less.contains(CGPoint(x: 50, y: 30)))
    }
    @Test func shapes() {
        let r = CGRect(x: 0, y: 0, width: 100, height: 40)
        #expect(isNear(Circle().path(in: r).boundingRect, CGRect(x: 30, y: 0, width: 40, height: 40)))
        #expect(isNear(Capsule().path(in: r).boundingRect, r))
        #expect(!Capsule().path(in: r).contains(CGPoint(x: 2, y: 2)))
        #expect(isNear(Rectangle().inset(by: 5).path(in: r).boundingRect, r.insetBy(dx: 5, dy: 5)))
        #expect(isNear(Rectangle().rotation(.degrees(90)).path(in: r).boundingRect, CGRect(x: 30, y: -30, width: 40, height: 100)))
        #expect(isNear(Rectangle().trim(from: 0, to: 0.5).path(in: r).boundingRect, r))
        let corners = UnevenRoundedRectangle(topLeadingRadius: 15, bottomTrailingRadius: 15).path(in: r)
        #expect(!corners.contains(CGPoint(x: 1, y: 1)) && corners.contains(CGPoint(x: 99, y: 1)) && !corners.contains(CGPoint(x: 99, y: 39)))
    }
    @Test func angles() {
        #expect(abs(Angle(degrees: 180).radians - .pi) < 1e-9)
        #expect(abs((Angle.degrees(30) + .degrees(60)).degrees - 90) < 1e-9)
        #expect(Angle.degrees(10) < .degrees(20))
    }
}
