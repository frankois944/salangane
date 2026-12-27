import Foundation
import Android
/// A setting's value, with its type: `true` and `1` are not confused.
private indirect enum Setting: Codable {
    case bool(Bool), int(Int), double(Double), text(String), data(Data), list([Setting]), table([String: Setting])

    init?(_ value: Any) {
        switch value {
        case let value as Bool: self = .bool(value)
        case let value as Int: self = .int(value)
        case let value as Double: self = .double(value)
        case let value as String: self = .text(value)
        case let value as Data: self = .data(value)
        case let value as [Any]: self = .list(value.compactMap(Setting.init))
        case let value as [String: Any]: self = .table(value.compactMapValues(Setting.init))
        default: return nil
        }
    }
    var value: Any {
        switch self {
        case .bool(let value): value
        case .int(let value): value
        case .double(let value): value
        case .text(let value): value
        case .data(let value): value
        case .list(let items): items.map(\.value)
        case .table(let items): items.mapValues(\.value)
        }
    }
}

/// The saved settings, in place of `UserDefaults`, which crashes on Android when writing some lists.
public final class SavedDefaults: @unchecked Sendable {
    public static let standard = SavedDefaults()
    private let lock = NSLock(), queue = DispatchQueue(label: "settings")
    private var values: [String: Any] = [:], base: [String: Any] = [:], isWaiting = false
    /// The tests give a file of their own; an app only has `standard`.
    private let file: URL?
    private var url: URL { file ?? Folders.files.appending(path: "settings.json") }

    init(file: URL? = nil) {
        self.file = file
        guard let data = try? Data(contentsOf: url), let saved = try? JSONDecoder().decode([String: Setting].self, from: data) else { return }
        values = saved.mapValues(\.value)
    }
    /// Several changes in a row are only written once.
    private func save() {
        guard !isWaiting else { return }
        isWaiting = true
        queue.asyncAfter(deadline: .now() + 0.05) { [self] in
            let values = lock.withLock { isWaiting = false; return self.values.compactMapValues(Setting.init) }
            do { try JSONEncoder().encode(values).write(to: url, options: .atomic) } catch { _ = __android_log_write(6, "SwiftUI", "Settings not saved: \(error)") }
        }
    }
    public func register(defaults: [String: Any]) { lock.withLock { base.merge(defaults) { $1 } } }
    public func set(_ value: Any?, forKey key: String) { lock.withLock { values[key] = value; save() } }
    public func removeObject(forKey key: String) { lock.withLock { values[key] = nil; save() } }
    public func dictionaryRepresentation() -> [String: Any] { lock.withLock { base.merging(values) { $1 } } }
    public func object(forKey key: String) -> Any? { lock.withLock { values[key] ?? base[key] } }
    public func string(forKey key: String) -> String? { object(forKey: key) as? String }
    public func data(forKey key: String) -> Data? { object(forKey: key) as? Data }
    public func stringArray(forKey key: String) -> [String]? { object(forKey: key) as? [String] }
    public func dictionary(forKey key: String) -> [String: Any]? { object(forKey: key) as? [String: Any] }
    public func bool(forKey key: String) -> Bool { let value = object(forKey: key); return value as? Bool ?? ((value as? Int).map { $0 != 0 } ?? false) }
    public func integer(forKey key: String) -> Int { let value = object(forKey: key); return value as? Int ?? (value as? Double).map { Int($0) } ?? 0 }
    public func double(forKey key: String) -> Double { let value = object(forKey: key); return value as? Double ?? (value as? Int).map(Double.init) ?? 0 }
}
