import CoreGraphics
import SwiftUI
import Foundation

// Ce que Foundation range ailleurs, ou n'a pas, sur Android. Ce fichier se compile dans l'app elle-même, où `Plugin/AddOverrides` le copie :
// un nom déclaré dans le module de l'app passe avant celui de Foundation, même si l'écran écrit `import Foundation`.

/// `UserDefaults` d'Android plante en écrivant certaines listes.
typealias UserDefaults = SavedDefaults

/// Les fichiers de l'app, sortis de l'APK par Kotlin (`assets/app`).
struct Bundle: Sendable {
    static let main = Bundle()
    func url(forResource name: String, withExtension type: String) -> URL? {
        let url = Folders.resources.appending(path: "\(name).\(type)")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
    func localizedString(forKey key: String, value: String?, table: String?) -> String { String(localized: String.LocalizationValue(key), table: table) }
}

/// Android fait les demandes sur Internet : il connaît les certificats et le réseau de l'appareil.
struct URLRequest: Sendable {
    let url: URL?, timeoutInterval: TimeInterval
    init(url: URL, timeoutInterval: TimeInterval = 60) { (self.url, self.timeoutInterval) = (url, timeoutInterval) }
}
class URLResponse: @unchecked Sendable {}
final class HTTPURLResponse: URLResponse, @unchecked Sendable { let statusCode: Int; init(_ status: Int) { statusCode = status } }
final class URLSessionConfiguration { static var ephemeral: URLSessionConfiguration { .init() }; var httpShouldSetCookies = false; var urlCache: Never? }
struct URLSession: Sendable {
    init(configuration: URLSessionConfiguration) {}
    static let shared = URLSession(configuration: .init())
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let (status, data) = await withCheckedContinuation { continuation in
            Network.fetch(request.url?.absoluteString ?? "", request.timeoutInterval) { continuation.resume(returning: ($0, $1)) }
        }
        try Task.checkCancellation()
        guard status != 0 else { throw URLError(.notConnectedToInternet) }
        return (data, HTTPURLResponse(status))
    }
    func data(from url: URL) async throws -> (Data, URLResponse) { try await data(for: URLRequest(url: url)) }
}

// Foundation écrit dates, nombres et listes dans la langue du système ; sur l'iPad, ils suivent celle de l'app.
extension Date {
    func formatted<F: Foundation.FormatStyle>(_ format: F) -> F.FormatOutput where F.FormatInput == Date { format.locale(Catalog.locale).format(self) }
}
extension BinaryInteger {
    func formatted<F: FormatStyle>(_ format: F) -> F.FormatOutput where F.FormatInput == Self { format.locale(Catalog.locale).format(self) }
}
extension BinaryFloatingPoint {
    func formatted<F: FormatStyle>(_ format: F) -> F.FormatOutput where F.FormatInput == Self { format.locale(Catalog.locale).format(self) }
}
extension Duration {
    func formatted<F: FormatStyle>(_ format: F) -> F.FormatOutput where F.FormatInput == Duration { format.locale(Catalog.locale).format(self) }
}
extension Sequence {
    func formatted<F: FormatStyle>(_ format: F) -> F.FormatOutput where F.FormatInput == Self { format.locale(Catalog.locale).format(self) }
}
