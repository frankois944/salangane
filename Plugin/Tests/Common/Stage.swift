import SwiftUI
import Testing
#if !os(Android)
import UIKit
#endif

/// Shows a view on a screen of a known size, and says where its named parts are. The only file that differs between the two sides.
@MainActor final class Stage {
    nonisolated static let size = CGSize(width: 300, height: 400)
    private let places = Places()
    #if os(Android)
    let host: Host
    /// In an app, the host is never released, and the nodes count on it.
    private static var hosts: [Host] = []
    private var time = 0.0

    init<V: View>(_ size: CGSize = Stage.size, safeArea: EdgeInsets = EdgeInsets(), @ViewBuilder _ view: () -> V) {
        host = Host(view().environment(places), size: size, safeArea: safeArea, look: SystemLook(isDark: false, reducesMotion: false, textScale: 1)) { _ in }
        Stage.hosts.append(host)
        frames()
    }
    private func frames() { for _ in 0..<4 { time += 1.0 / 60; _ = host.frame(at: time) } }
    /// The theme chosen in the settings of the device.
    func setDevice(_ scheme: ColorScheme) { host.follow(SystemLook(isDark: scheme == .dark, reducesMotion: false, textScale: 1)); frames() }
    /// Lets the screen react to what changed. In a test, Swift's main queue is not on the main thread: an observed change only arrives after a pause.
    func settle() async { for _ in 0..<3 { await Task.yield(); frames() } }
    #else
    private let window: UIWindow

    init<V: View>(_ size: CGSize = Stage.size, safeArea: EdgeInsets = EdgeInsets(), @ViewBuilder _ view: () -> V) {
        window = UIWindow(frame: CGRect(origin: .zero, size: size))
        let page = UIHostingController(rootView: view().environment(places))
        window.rootViewController = page
        // Whatever the simulator is set to.
        window.traitOverrides.userInterfaceStyle = .light
        window.isHidden = false
        // Only the requested safe area: the simulator's own depends on its model.
        let device = window.safeAreaInsets
        page.additionalSafeAreaInsets = UIEdgeInsets(top: safeArea.top - device.top, left: safeArea.leading - device.left, bottom: safeArea.bottom - device.bottom, right: safeArea.trailing - device.right)
        frames()
    }
    func setDevice(_ scheme: ColorScheme) { window.traitOverrides.userInterfaceStyle = scheme == .dark ? .dark : .light; frames() }
    func settle() async { frames() }
    private func frames() {
        for _ in 0..<4 { window.layoutIfNeeded(); RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) }
    }
    #endif

    subscript(_ name: String) -> CGRect? { places.known[name] }
}

@Observable @MainActor final class Places { @ObservationIgnored var known: [String: CGRect] = [:]; nonisolated init() {} }

private struct Named: ViewModifier {
    let name: String
    @Environment(Places.self) private var places
    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { places.known[name] = $0 }
    }
}
extension View { func named(_ name: String) -> some View { modifier(Named(name: name)) } }

/// A plain block, for tests where only the place matters. No text: its size depends on the font of each side.
struct Block: View {
    let name: String, width: CGFloat?, height: CGFloat?
    init(_ name: String, _ width: CGFloat? = nil, _ height: CGFloat? = nil) { (self.name, self.width, self.height) = (name, width, height) }
    var body: some View { Color.red.frame(width: width, height: height).named(name) }
}

/// Checks a place, to half a point: Apple aligns on the pixels of its screen.
@MainActor func expect(_ stage: Stage, _ name: String, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, sourceLocation: SourceLocation = #_sourceLocation) {
    guard let r = stage[name] else { Issue.record("\(name) is not on the screen", sourceLocation: sourceLocation); return }
    let isRight = abs(r.minX - x) < 0.51 && abs(r.minY - y) < 0.51 && abs(r.width - width) < 0.51 && abs(r.height - height) < 0.51
    #expect(isRight, "\(name) is at (\(r.minX), \(r.minY), \(r.width), \(r.height)), not (\(x), \(y), \(width), \(height))", sourceLocation: sourceLocation)
}
