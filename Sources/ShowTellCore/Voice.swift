import Foundation

/// A stretch of the mic where the user's voice sounds, between two pauses.
public struct Burst: Equatable, Sendable {
    public let startMs: Int
    public let endMs: Int

    public init(startMs: Int, endMs: Int) {
        self.startMs = startMs
        self.endMs = endMs
    }
}

/// When the user spoke, read from the mic's loudness. The transcriber's word times are not the
/// moments of speech: a word's start stretches back to the end of the word before it, and its
/// end runs up to 560 ms past the voice (a test show, against ffmpeg's
/// silencedetect on the same audio).
public enum Voice {
    /// The loudness is read in windows this long: a syllable spans several.
    public static let windowMs = 20
    /// The room's own sound is the loudness this share of windows stays under: a show is mostly
    /// pauses between words.
    public static let floorShare = 0.2
    /// Voice is this much louder than the room: in a test show the room sat at
    /// -65 dB and the voice at -45 to -27 dB, and 12 dB let a breath through as a burst.
    public static let overFloorDb = 15.0
    /// A pause shorter than this is inside a word ("this" has a stop before its vowel).
    public static let minPauseMs = 150
    /// A sound shorter than this is a click or a breath, not a word.
    public static let minBurstMs = 80

    /// The room's own loudness in a recording, from its loudness in dB: the level `floorShare` of
    /// the values stay under. `levelsDb` holds at least one value.
    public static func floor(levelsDb: [Double]) -> Double {
        let sorted = levelsDb.sorted()
        return sorted[Int(Double(sorted.count - 1) * floorShare)]
    }

    /// The bursts of voice in a recording, from its loudness in dB, one value per `windowMs`.
    public static func bursts(levelsDb: [Double]) -> [Burst] {
        guard !levelsDb.isEmpty else { return [] }
        let floor = floor(levelsDb: levelsDb)
        var bursts: [Burst] = []
        var start: Int?
        var lastLoud = 0
        for (index, level) in levelsDb.enumerated() where level >= floor + overFloorDb {
            let at = index * windowMs
            if let open = start, at - lastLoud <= minPauseMs {
                lastLoud = at + windowMs
                start = open
            } else {
                if let open = start { bursts.append(Burst(startMs: open, endMs: lastLoud)) }
                start = at
                lastLoud = at + windowMs
            }
        }
        if let open = start { bursts.append(Burst(startMs: open, endMs: lastLoud)) }
        return bursts.filter { $0.endMs - $0.startMs >= minBurstMs }
    }

    /// The moment a word was said: where the voice began of the burst that overlaps the word's
    /// time most, the later one on a tie, or the word's own start when it begins inside that
    /// burst: words said in one breath share a burst, and each keeps its own moment. A word no
    /// burst overlaps keeps the transcriber's end.
    public static func moment(of word: Word, in bursts: [Burst]) -> Int {
        burst(of: word, in: bursts).map { max($0.startMs, word.startMs) } ?? word.endMs
    }

    /// The burst of voice that overlaps the word's time most, the later one on a tie, or nil when
    /// none overlaps it.
    public static func burst(of word: Word, in bursts: [Burst]) -> Burst? {
        let overlap = { (burst: Burst) in min(burst.endMs, word.endMs) - max(burst.startMs, word.startMs) }
        return bursts.filter { overlap($0) > 0 }.max { overlap($0) < overlap($1) || (overlap($0) == overlap($1) && $0.startMs < $1.startMs) }
    }
}
