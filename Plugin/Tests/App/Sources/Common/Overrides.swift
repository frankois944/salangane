// Only Foundation, as in the code of an app: what replaces it on Android must win by itself.
import Foundation

enum Overridden {
    static func check(_ check: (String, Bool) -> Void) {
        UserDefaults.standard.set([["a": 1], ["b": 2]], forKey: "rows")
        check("UserDefaults", (UserDefaults.standard.object(forKey: "rows") as? [Any])?.count == 2)
        let url = Bundle.main.url(forResource: "data", withExtension: "txt")
        check("Bundle finds a file of the app", url.flatMap { try? String(contentsOf: $0, encoding: .utf8) } == "été 🐦\n")
        check("Bundle without the file", Bundle.main.url(forResource: "nothing", withExtension: "txt") == nil)
        check("NSLocalizedString", NSLocalizedString("page.title", comment: "") == "Title" && NSLocalizedString("page.title", bundle: .main, comment: "") == "Title")
        check("NSLocalizedString without translation", NSLocalizedString("nothing", value: "default", comment: "") == "default" && NSLocalizedString("nothing", comment: "") == "nothing")
        check("typed keys", String(localized: .pageTitle) == "Title")
        check("plural", String(localized: "\(1) apples") == "1 apple" && String(localized: "\(1200) apples") == "1,200 apples")
        check("dates and numbers", 1234.5.formatted(.number) == "1,234.5" && 1234.formatted(.number) == "1,234" && ["a", "b"].formatted(.list(type: .and)) == "a and b")
        check("date", Date(timeIntervalSince1970: 0).formatted(Date.FormatStyle(timeZone: .gmt).year().month(.wide)) == "January 1970")
        check("duration", Duration.seconds(3725).formatted(.time(pattern: .hourMinuteSecond)) == "1:02:05")
        check("folders", FileManager.default.fileExists(atPath: URL.documentsDirectory.path) && FileManager.default.fileExists(atPath: URL.applicationSupportDirectory.path) && URL.cachesDirectory.path.contains("cache"))
        let temporary = FileManager.default.temporaryDirectory.appending(path: "trial")
        check("temporary folder", (try? "a".write(to: temporary, atomically: true, encoding: .utf8)) != nil)
    }
    static func fetch(_ address: String) async -> String {
        do {
            let (data, answer) = try await URLSession.shared.data(for: URLRequest(url: URL(string: address)!, timeoutInterval: 0.5))
            return "\((answer as? HTTPURLResponse)?.statusCode ?? 0) \(data.map(String.init).joined(separator: ","))"
        } catch let error as URLError { return error.code == .notConnectedToInternet ? "offline" : "\(error)" } catch { return "\(error)" }
    }
}
