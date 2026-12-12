import Foundation

extension String {
    /// Normalizes a string for fuzzy search (lowercase, diacritic-insensitive, trimmed).
    var normalizedForSearch: String {
        folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
            .replacingOccurrences(of: "[^a-z0-9/\\s-]", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Cleans noisy OCR text from card titles and numbers.
    var cleanedOCR: String {
        self
            .replacingOccurrences(of: "|", with: "I")
            .replacingOccurrences(of: "—", with: "-")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Computes Levenshtein edit distance between two strings.
    func levenshteinDistance(to other: String) -> Int {
        let a = Array(self.normalizedForSearch)
        let b = Array(other.normalizedForSearch)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }

        var previous = Array(0...b.count)
        var current = Array(repeating: 0, count: b.count + 1)

        for i in 1...a.count {
            current[0] = i
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                current[j] = Swift.min(
                    previous[j] + 1,
                    current[j - 1] + 1,
                    previous[j - 1] + cost
                )
            }
            swap(&previous, &current)
        }
        return previous[b.count]
    }

    /// Similarity score in [0.0, 1.0] where 1.0 is an exact normalized match.
    func similarityScore(to other: String) -> Double {
        let lhs = self.normalizedForSearch
        let rhs = other.normalizedForSearch
        if lhs.isEmpty || rhs.isEmpty { return 0.0 }
        if lhs == rhs { return 1.0 }
        let maxLen = Double(max(lhs.count, rhs.count))
        let distance = Double(lhs.levenshteinDistance(to: rhs))
        return max(0.0, 1.0 - (distance / maxLen))
    }

    /// Escapes a field for French Excel CSV (`;` delimiter).
    var csvEscaped: String {
        let needsQuotes = contains(";") || contains("\"") || contains("\n") || contains("\r")
        if needsQuotes {
            return "\"\(replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        return self
    }
}
