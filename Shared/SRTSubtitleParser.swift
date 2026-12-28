import Foundation

public struct SubtitleCue: Identifiable, Equatable {
    public let id: Int
    public let startTime: TimeInterval
    public let endTime: TimeInterval
    public let text: String

    public init(id: Int, startTime: TimeInterval, endTime: TimeInterval, text: String) {
        self.id = id
        self.startTime = startTime
        self.endTime = endTime
        self.text = text
    }
}

public enum SRTSubtitleParser {
    public static func decodeText(from data: Data) -> String {
        var working = data
        // Strip UTF-8 BOM if present
        if working.starts(with: [0xEF, 0xBB, 0xBF]) {
            working = working.dropFirst(3)
        }
        if let utf8 = String(data: working, encoding: .utf8) {
            return utf8
        }
        // Fallback: Windows-1256 (Arabic)
        let win1256 = String.Encoding(
            rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.windowsArabic.rawValue)
            )
        )
        if let arabic = String(data: working, encoding: win1256) {
            return arabic
        }
        return String(decoding: working, as: UTF8.self)
    }

    public static func parse(data: Data) -> [SubtitleCue] {
        parse(string: decodeText(from: data))
    }

    public static func parse(string raw: String) -> [SubtitleCue] {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\n[ \t]+\n", with: "\n\n", options: .regularExpression)
        let blocks = normalized.components(separatedBy: "\n\n")
        var cues: [SubtitleCue] = []
        var nextID = 1

        for block in blocks {
            let lines = block
                .components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            guard !lines.isEmpty else { continue }
            if lines[0].uppercased().hasPrefix("WEBVTT") || lines[0].uppercased().hasPrefix("NOTE") {
                continue
            }

            guard let timeIndex = lines.firstIndex(where: { $0.contains("-->") }) else { continue }
            let timeLine = lines[timeIndex]
            let parts = timeLine.components(separatedBy: "-->")
            guard parts.count == 2,
                  let start = parseTimestamp(parts[0]),
                  let end = parseTimestamp(parts[1]),
                  end >= start else {
                continue
            }
            let textLines = lines[(timeIndex + 1)...]
                .map { stripTags($0) }
                .filter { !$0.isEmpty }
            guard !textLines.isEmpty else { continue }

            cues.append(
                SubtitleCue(
                    id: nextID,
                    startTime: start,
                    endTime: end,
                    text: textLines.joined(separator: "\n")
                )
            )
            nextID += 1
        }
        return cues.sorted { $0.startTime < $1.startTime }
    }

    public static func cue(in cues: [SubtitleCue], at time: TimeInterval, offset: TimeInterval = 0) -> SubtitleCue? {
        guard !cues.isEmpty else { return nil }
        let target = time - offset
        var low = 0
        var high = cues.count - 1
        while low <= high {
            let mid = (low + high) / 2
            let item = cues[mid]
            if target < item.startTime {
                high = mid - 1
            } else if target > item.endTime {
                low = mid + 1
            } else {
                return item
            }
        }
        return nil
    }

    private static func parseTimestamp(_ raw: String) -> TimeInterval? {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: " ")
            .first?
            .replacingOccurrences(of: ",", with: ".") ?? ""
        let segments = cleaned.components(separatedBy: ":")
        if segments.count == 3,
           let h = Double(segments[0]),
           let m = Double(segments[1]),
           let s = Double(segments[2]) {
            return h * 3600 + m * 60 + s
        }
        if segments.count == 2,
           let m = Double(segments[0]),
           let s = Double(segments[1]) {
            return m * 60 + s
        }
        return nil
    }

    private static func stripTags(_ text: String) -> String {
        text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\{\\\\[^}]*\\}", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func encodeSRT(cues: [SubtitleCue]) -> Data {
        var lines: [String] = []
        lines.reserveCapacity(cues.count * 4)
        for (index, cue) in cues.enumerated() {
            lines.append("\(index + 1)")
            lines.append("\(formatSRTTimestamp(cue.startTime)) --> \(formatSRTTimestamp(cue.endTime))")
            lines.append(cue.text)
            lines.append("")
        }
        return Data(lines.joined(separator: "\n").utf8)
    }

    private static func formatSRTTimestamp(_ time: TimeInterval) -> String {
        let clamped = max(0, time)
        let totalMillis = Int((clamped * 1000).rounded())
        let ms = totalMillis % 1000
        let totalSeconds = totalMillis / 1000
        let s = totalSeconds % 60
        let totalMinutes = totalSeconds / 60
        let m = totalMinutes % 60
        let h = totalMinutes / 60
        return String(format: "%02d:%02d:%02d,%03d", h, m, s, ms)
    }
}
