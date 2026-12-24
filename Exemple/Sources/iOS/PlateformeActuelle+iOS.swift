import UIKit

extension PlateformeActuelle {
    var systeme: String { "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)" }
    var modele: String { UIDevice.current.model }

    func suivreBatterie(_ quand: @escaping @MainActor (Int) -> Void) {
        UIDevice.current.isBatteryMonitoringEnabled = true
        @MainActor func dire() {
            // Le simulateur ne la connaît pas, et répond -1.
            let charge = UIDevice.current.batteryLevel
            if charge >= 0 { quand(Int((charge * 100).rounded())) }
        }
        dire()
        NotificationCenter.default.addObserver(forName: UIDevice.batteryLevelDidChangeNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { dire() } }
    }
}
