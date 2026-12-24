import Foundation

extension CurrentPlatform {
    var system: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(version.majorVersion).\(version.minorVersion)"
    }
    var model: String { "Mac" }
}
