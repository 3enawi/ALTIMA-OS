import Foundation

public struct ParsedEpisodeInfo: Equatable {
    public let isSeries: Bool
    public let seriesName: String
    public let season: Int?
    public let episode: Int?
    public let displayTitle: String

    public init(isSeries: Bool, seriesName: String, season: Int?, episode: Int?, displayTitle: String) {
        self.isSeries = isSeries
        self.seriesName = seriesName
        self.season = season
        self.episode = episode
        self.displayTitle = displayTitle
    }
}

public enum EpisodeGrouper {
    private static let patterns: [(pattern: String, hasSeason: Bool)] = [
        (#"(?i)^(.*?)[.\s_-]*[Ss](\d{1,2})[Ee](\d{1,3})\b"#, true),
        (#"(?i)^(.*?)[.\s_-]*(\d{1,2})[xX](\d{1,3})\b"#, true),
        (#"(?i)^(.*?)[.\s_-]*(?:ep|episode)[.\s_-]*(\d{1,3})\b"#, false),
        (#"(?i)^(.*?)[.\s_-]*[Ee](\d{1,3})\b"#, false),
        (#"^(.*?)[\s._-]*الحلقة[\s._-]*(\d{1,3})"#, false)
    ]

    public static func parse(filename: String) -> ParsedEpisodeInfo {
        let baseName = (filename as NSString).deletingPathExtension
        let cleaned = cleanSeparators(baseName)

        for entry in patterns {
            guard let regex = try? NSRegularExpression(pattern: entry.pattern, options: []),
                  let match = regex.firstMatch(
                    in: cleaned,
                    options: [],
                    range: NSRange(cleaned.startIndex..<cleaned.endIndex, in: cleaned)
                  ) else {
                continue
            }
            let rawSeries = substring(cleaned, range: match.range(at: 1))
                .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "-._")))
            let series = rawSeries.isEmpty ? "Series" : rawSeries

            if entry.hasSeason, match.numberOfRanges >= 4,
               let s = Int(substring(cleaned, range: match.range(at: 2))),
               let e = Int(substring(cleaned, range: match.range(at: 3))) {
                let code = String(format: "S%02dE%02d", s, e)
                return ParsedEpisodeInfo(
                    isSeries: true,
                    seriesName: series,
                    season: s,
                    episode: e,
                    displayTitle: "\(series) — \(code)"
                )
            } else if !entry.hasSeason, match.numberOfRanges >= 3,
                      let e = Int(substring(cleaned, range: match.range(at: 2))) {
                let code = String(format: "E%02d", e)
                return ParsedEpisodeInfo(
                    isSeries: true,
                    seriesName: series,
                    season: 1,
                    episode: e,
                    displayTitle: "\(series) — \(code)"
                )
            }
        }

        return ParsedEpisodeInfo(
            isSeries: false,
            seriesName: cleaned,
            season: nil,
            episode: nil,
            displayTitle: cleaned
        )
    }

    public static func groupFilenames(_ filenames: [String]) -> (series: [String: [String]], movies: [String]) {
        var seriesMap: [String: [(Int, Int, String)]] = [:]
        var movies: [String] = []

        for file in filenames {
            let info = parse(filename: file)
            if info.isSeries {
                seriesMap[info.seriesName, default: []].append((info.season ?? 1, info.episode ?? 0, file))
            } else {
                movies.append(file)
            }
        }

        var sortedSeries: [String: [String]] = [:]
        for (key, items) in seriesMap {
            sortedSeries[key] = items
                .sorted { lhs, rhs in
                    if lhs.0 != rhs.0 { return lhs.0 < rhs.0 }
                    if lhs.1 != rhs.1 { return lhs.1 < rhs.1 }
                    return lhs.2 < rhs.2
                }
                .map { $0.2 }
        }
        return (sortedSeries, movies.sorted())
    }

    private static func cleanSeparators(_ s: String) -> String {
        s.replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: ".", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func substring(_ source: String, range: NSRange) -> String {
        guard let swiftRange = Range(range, in: source) else { return "" }
        return String(source[swiftRange])
    }
}
