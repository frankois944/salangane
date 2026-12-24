import SwiftUI

struct PlateformeActuelle: Plateforme {
    var systeme: String {
        #if os(macOS)
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(version.majorVersion).\(version.minorVersion)"
        #elseif os(watchOS)
        return "\(WKInterfaceDevice.current().systemName) \(WKInterfaceDevice.current().systemVersion)"
        #else
        return "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"
        #endif
    }
}

extension PlateformeActuelle {
    var modele: String {
        #if os(macOS)
        return "Mac"
        #elseif os(watchOS)
        return WKInterfaceDevice.current().model
        #else
        return UIDevice.current.model
        #endif
    }

    func suivreBatterie(_ quand: @escaping @MainActor (Int) -> Void) {
        #if os(iOS)
        UIDevice.current.isBatteryMonitoringEnabled = true
        @MainActor func dire() {
            // Le simulateur ne la connaît pas, et répond -1.
            let charge = UIDevice.current.batteryLevel
            if charge >= 0 { quand(Int((charge * 100).rounded())) }
        }
        dire()
        NotificationCenter.default.addObserver(forName: UIDevice.batteryLevelDidChangeNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { dire() } }
        #endif
    }
}
