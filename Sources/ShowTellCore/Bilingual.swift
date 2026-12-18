import Foundation

/// One stretch of speech as one language's transcriber heard it.
public struct Segment: Equatable, Sendable {
    public let locale: String
    public let text: String
    public let words: [Word]
    /// macOS's confidence in each word, 0 to 1, in the order of `words`.
    public let confidences: [Double]

    public init(locale: String, text: String, words: [Word], confidences: [Double]) {
        self.locale = locale
        self.text = text
        self.words = words
        self.confidences = confidences
    }

    var startMs: Int { words.first!.startMs }
    var endMs: Int { words.last!.endMs }
}

/// A show is transcribed in each language the user speaks, and each stretch of speech keeps the
/// language macOS is surest of: a show can mix French and English.
public enum Bilingual {
    /// Segments whose times overlap are one stretch of speech, heard in several languages: the
    /// language with the higher mean word confidence over the stretch keeps it, the first locale
    /// in name order on a tie.
    public static func pick(_ segments: [Segment]) -> [Segment] {
        let heard = segments.filter { !$0.words.isEmpty }.sorted { $0.startMs < $1.startMs }
        var stretches: [[Segment]] = []
        var stretchEndMs = Int.min
        for segment in heard {
            if segment.startMs < stretchEndMs {
                stretches[stretches.count - 1].append(segment)
                stretchEndMs = max(stretchEndMs, segment.endMs)
            } else {
                stretches.append([segment])
                stretchEndMs = segment.endMs
            }
        }
        return stretches.flatMap(surest)
    }

    static func surest(_ stretch: [Segment]) -> [Segment] {
        let byLocale = Dictionary(grouping: stretch, by: \.locale)
        let locale = byLocale.keys.sorted().max { confidence(byLocale[$0]!) < confidence(byLocale[$1]!) }!
        return byLocale[locale]!
    }

    static func confidence(_ segments: [Segment]) -> Double {
        let all = segments.flatMap(\.confidences)
        return all.reduce(0, +) / Double(all.count)
    }
}
