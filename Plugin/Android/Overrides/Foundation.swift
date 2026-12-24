#if os(Android)
import CoreGraphics
import Foundation
// `LocalizedStringResource` and `String(localized:)`, for all the files of the module: they only have to import Foundation, as on Apple's side.
@_exported import SalanganeTexts

// What Foundation keeps elsewhere, or lacks, on Android. This file is compiled inside the app itself, and inside its modules that ask for it, where `Plugin/AddOverrides` copies it:
// a name declared in the app's module wins over Foundation's, even if the screen writes `import Foundation`.

/// Android's `UserDefaults` crashes when writing some lists.
typealias UserDefaults = SavedDefaults

/// The app's files, and its translated texts.
typealias Bundle = AppBundle

/// Foundation's looks for `.strings` files, which Android does not have: this one reads the catalog.
/// The same signature, to the letter: otherwise it would not hide Foundation's, and `bundle: .main` would be ambiguous.
func NSLocalizedString(_ key: String, tableName: String? = nil, bundle: Foundation.Bundle = Foundation.Bundle.main, value: String = "", comment: String) -> String { Bundle.main.localizedString(forKey: key, value: value, table: tableName) }
/// When the code writes `Bundle.main` in full, which is ours.
@_disfavoredOverload func NSLocalizedString(_ key: String, tableName: String? = nil, bundle: Bundle, value: String = "", comment: String) -> String { bundle.localizedString(forKey: key, value: value, table: tableName) }

/// Android makes the Internet requests: it knows the certificates and the network of the device.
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

// Foundation writes dates, numbers and lists in the system's language; on iPad, they follow the app's.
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
#endif
