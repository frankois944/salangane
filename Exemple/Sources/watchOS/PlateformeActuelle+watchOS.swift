import WatchKit

extension PlateformeActuelle {
    var systeme: String { "\(WKInterfaceDevice.current().systemName) \(WKInterfaceDevice.current().systemVersion)" }
    var modele: String { WKInterfaceDevice.current().model }
}
