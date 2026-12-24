import WatchKit

extension CurrentPlatform {
    var system: String { "\(WKInterfaceDevice.current().systemName) \(WKInterfaceDevice.current().systemVersion)" }
    var model: String { WKInterfaceDevice.current().model }
}
