import MapLibreAndroid
import SalanganeKotlin
import SwiftUI

/// MapLibre, without any Kotlin, with the free map of OpenStreetMap given by OpenFreeMap: no key, no account. `Sources/Apple` has another version, with the same name and the same `init`.
struct CityMap: AndroidViewRepresentable {
    let city: City
    /// A map moves in every direction: the page must not take its fingers back.
    var interaction: AndroidViewInteraction { .nonCooperative }

    @MainActor final class Coordinator {
        /// Arrives after the view: it is asked for, then given.
        var map: MapLibreMap? { didSet { fly() } }
        var city: City? { didSet { if city != oldValue { fly() } } }
        var isRunning = false
        private var hasStarted = false
        /// The first city at once, the next ones by a flight.
        private func fly() {
            guard let map, let city, let camera = try? JavaClass<CameraUpdateFactory>().newLatLngZoom(LatLng(city.latitude, city.longitude), 11) else { return }
            if hasStarted { map.animateCamera(camera, 1500) } else { map.moveCamera(camera) }
            hasStarted = true
        }
        /// A map asks to be told when the app leaves the screen, and when it comes back.
        func run(_ view: MapView, _ isRunning: Bool) {
            guard isRunning != self.isRunning else { return }
            self.isRunning = isRunning
            if isRunning { view.onStart(); view.onResume() } else { view.onPause(); view.onStop() }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeView(context: ViewContext) -> MapView {
        _ = try? JavaClass<MapLibre>().getInstance(context.android())
        // In a texture rather than on a surface of its own, which could be neither cut nor turned.
        let view = MapView(context.android(), try? JavaClass<MapLibreMapOptions>().createFromAttributes(context.android())?.textureMode(true))
        view.onCreate(nil)
        let coordinator = context.coordinator
        let ready: OnMapReadyCallback = callback { (values: [JavaObject?]) in
            nonisolated(unsafe) let map = values.first??.as(MapLibreMap.self)
            map?.setStyle("https://tiles.openfreemap.org/styles/liberty")
            MainActor.assumeIsolated { coordinator.map = map }
        }
        view.getMapAsync(ready)
        return view
    }
    func updateView(_ view: MapView, context: ViewContext) {
        context.coordinator.run(view, context.environment.scenePhase != .background)
        context.coordinator.city = city
    }
    static func dismantleView(_ view: MapView, coordinator: Coordinator) {
        coordinator.run(view, false)
        view.onDestroy()
    }
}
