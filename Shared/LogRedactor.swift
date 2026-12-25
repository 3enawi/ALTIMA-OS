import Foundation

public enum LogRedactor {
    private static let secretPatterns: [(pattern: String, replacement: String)] = [
        (#"(?i)(Bearer\s+)[A-Za-z0-9._\-]+"#, "$1[REDACTED_TOKEN]"),
        (#"(?i)(password|passwd|pwd|secret|token|apikey|api_key)\s*[:=]\s*[^\s,;\"']+"#, "$1=[REDACTED]"),
        (#"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#, "[REDACTED_EMAIL]"),
        (#"(?i)\b([0-9A-F]{2}:){5}[0-9A-F]{2}\b"#, "[REDACTED_MAC]")
    ]

    private static let ipv4Pattern = #"\b(?:\d{1,3}\.){3}\d{1,3}\b"#

    public static func redact(_ input: String, maskIPv4: Bool = false) -> String {
        var result = input
        for entry in secretPatterns {
            result = result.replacingOccurrences(
                of: entry.pattern,
                with: entry.replacement,
                options: .regularExpression
            )
        }
        if maskIPv4 {
            result = result.replacingOccurrences(
                of: ipv4Pattern,
                with: "[REDACTED_IP]",
                options: .regularExpression
            )
        }
        return result
    }
}
