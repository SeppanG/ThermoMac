import Foundation

/// Le novità di una versione, lette da CHANGELOG.md: "## versione" seguito da righe "- novità".
public struct Release: Equatable, Identifiable {
    public let version: String
    public internal(set) var changes: [String]
    public var id: String { version }

    public static func parse(_ markdown: String) -> [Release] {
        var releases: [Release] = []
        for line in markdown.split(whereSeparator: \.isNewline) {
            if line.hasPrefix("## ") {
                releases.append(Release(version: String(line.dropFirst(3)), changes: []))
            } else if line.hasPrefix("- "), !releases.isEmpty {
                releases[releases.count - 1].changes.append(String(line.dropFirst(2)))
            }
        }
        return releases
    }
}
