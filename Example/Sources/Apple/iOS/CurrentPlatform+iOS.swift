import UIKit

extension CurrentPlatform {
    var system: String { "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)" }
    var model: String { UIDevice.current.model }

    func watchBattery(_ onChange: @escaping @MainActor (Int) -> Void) {
        UIDevice.current.isBatteryMonitoringEnabled = true
        @MainActor func report() {
            // The simulator does not know it, and answers -1.
            let level = UIDevice.current.batteryLevel
            if level >= 0 { onChange(Int((level * 100).rounded())) }
        }
        report()
        NotificationCenter.default.addObserver(forName: UIDevice.batteryLevelDidChangeNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { report() } }
    }
}
