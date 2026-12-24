import Foundation

extension PlateformeActuelle {
    var systeme: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(version.majorVersion).\(version.minorVersion)"
    }
    var modele: String { "Mac" }
}
