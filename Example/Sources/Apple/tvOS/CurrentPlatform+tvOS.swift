import UIKit

extension CurrentPlatform {
    var system: String { "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)" }
    var model: String { UIDevice.current.model }
}
