import Android
import Foundation

public struct Logger: Sendable {
    let subsystem: String, category: String
    public init(subsystem: String, category: String) { (self.subsystem, self.category) = (subsystem, category) }
    private func write(_ level: android_LogPriority, _ text: String) { _ = __android_log_write(Int32(level.rawValue), subsystem, "\(category) : \(text)") }
    public func error(_ text: String) { write(ANDROID_LOG_ERROR, text) }
    public func warning(_ text: String) { write(ANDROID_LOG_WARN, text) }
    public func info(_ text: String) { write(ANDROID_LOG_INFO, text) }
    public func debug(_ text: String) { write(ANDROID_LOG_DEBUG, text) }
}
