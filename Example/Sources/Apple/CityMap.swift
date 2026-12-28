import SwiftUI
#if os(iOS)
import MapLibre

/// MapLibre on the iPhone and the iPad, with the same map as on Android: OpenStreetMap, given by OpenFreeMap, without a key. `Sources/Android` has another version, with the same name and the same `init`.
struct CityMap: UIViewRepresentable {
    let city: City
    final class Coordinator { var shown: City? }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> MLNMapView { MLNMapView(frame: .zero, styleURL: URL(string: "https://tiles.openfreemap.org/styles/liberty")) }
    func updateUIView(_ view: MLNMapView, context: Context) {
        guard city != context.coordinator.shown else { return }
        view.setCenter(CLLocationCoordinate2D(latitude: city.latitude, longitude: city.longitude), zoomLevel: 11, animated: context.coordinator.shown != nil)
        context.coordinator.shown = city
    }
}
#else
import MapKit

/// MapLibre is only made for the iPhone and the iPad: Apple's own map everywhere else.
struct CityMap: View {
    let city: City
    private var region: MKCoordinateRegion {
        MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: city.latitude, longitude: city.longitude), span: MKCoordinateSpan(latitudeDelta: 0.2, longitudeDelta: 0.2))
    }
    var body: some View {
        // Another city, another map.
        if #available(macOS 14, tvOS 17, watchOS 10, *) { Map(initialPosition: .region(region)).id(city) } else { Map(coordinateRegion: .constant(region)).id(city) }
    }
}
#endif
