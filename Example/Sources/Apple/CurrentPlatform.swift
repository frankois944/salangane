// All of Apple's platforms, told apart with `os(…)`: `canImport(UIKit)` is also true on the watch, which has no `UIDevice`.

import Foundation
#if os(watchOS)
import WatchKit
#elseif !os(macOS)
import UIKit
#endif

struct CurrentPlatform: Platform {
    let notes: any NoteStore = SampleNotes()
    private let speaker = Speaker()
    func play(_ samples: [Int16], rate: Int, onEnd: @escaping @MainActor () -> Void) throws { try speaker.play(samples, rate: rate, onEnd: onEnd) }
    func watchSoundOutputs(_ onChange: @escaping @MainActor ([String]) -> Void) { speaker.watchOutputs(onChange) }
    
    var system: String {
#if os(iOS) || os(tvOS) || os(visionOS)
        "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"
#elseif os(watchOS)
        "\(WKInterfaceDevice.current().systemName) \(WKInterfaceDevice.current().systemVersion)"
#else
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(version.majorVersion).\(version.minorVersion)"
        #endif
    }
    var model: String {
#if os(iOS) || os(tvOS) || os(visionOS)
        UIDevice.current.model
#elseif os(watchOS)
        WKInterfaceDevice.current().model
#else
        "Mac"
#endif
    }
    
    #if os(iOS)
    func watchBattery(_ onChange: @escaping @MainActor (Int) -> Void) {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let report: @MainActor () -> Void = {
            // The simulator does not know it, and answers -1.
            let level = UIDevice.current.batteryLevel
            if level >= 0 { onChange(Int((level * 100).rounded())) }
        }
        report()
        NotificationCenter.default.addObserver(forName: UIDevice.batteryLevelDidChangeNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { report() } }
    }
    #endif
}

extension Platform {
    /// Only `iOS` watches it in this example.
    func watchBattery(_ onChange: @escaping @MainActor (Int) -> Void) {}
}
