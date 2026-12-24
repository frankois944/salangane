import UIKit

extension PlateformeActuelle {
    var systeme: String { "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)" }
    var modele: String { UIDevice.current.model }
}
