import Foundation
import OSLog

public struct DiagnosticLogEntry: Identifiable, Equatable {
    public let id = UUID()
    public let timestamp: Date
    public let level: String
    public let category: String
    public let message: String

    public var formattedLine: String {
        let df = ISO8601DateFormatter()
        df.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return "[\(df.string(from: timestamp))] [\(level)] [\(category)] \(message)"
    }
}

@MainActor
public final class DiagnosticLogger: ObservableObject, DiagnosticLoggerProtocol {
    @Published public private(set) var entries: [DiagnosticLogEntry] = []
    public let maxEntries = 500
    private let osLogger = Logger(subsystem: "com.altimaos.infotainment", category: "AltimaOS")

    public init() {}

    public func log(_ level: String, category: String, message: String) {
        let entry = DiagnosticLogEntry(timestamp: Date(), level: level, category: category, message: message)
        entries.append(entry)
        if entries.count > maxEntries {
            entries.removeFirst(entries.count - maxEntries)
        }
        osLogger.info("[\(level, privacy: .public)] [\(category, privacy: .public)] \(message, privacy: .public)")
    }

    public func info(_ category: String, _ message: String) {
        log("INFO", category: category, message: message)
    }

    public func warn(_ category: String, _ message: String) {
        log("WARN", category: category, message: message)
    }

    public func error(_ category: String, _ message: String) {
        log("ERROR", category: category, message: message)
    }

    public func clear() {
        entries.removeAll(keepingCapacity: false)
        info("Logger", "Diagnostic logs cleared by user.")
    }

    public func exportRedactedReport() -> String {
        exportRedactedReport(maskIPv4: true)
    }

    public func exportRedactedReport(maskIPv4: Bool) -> String {
        let raw = entries.map { $0.formattedLine }.joined(separator: "\n")
        return LogRedactor.redact(raw, maskIPv4: maskIPv4)
    }
}
