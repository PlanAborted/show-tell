import Foundation

/// One spoken word, on the video's timeline.
public struct Word: Codable, Equatable, Sendable {
    public let startMs: Int
    public let endMs: Int
    public let text: String

    public init(startMs: Int, endMs: Int, text: String) {
        self.startMs = startMs
        self.endMs = endMs
        self.text = text
    }
}

/// Why a frame was picked: the order is the priority when frames other than cues compete.
public enum FrameReason: String, Codable, CaseIterable, Sendable {
    /// A word that points at the screen: every one gets its frame.
    case cue
    case click
    case first
    case last

    fileprivate var rank: Int { Self.allCases.firstIndex(of: self)! }
    fileprivate var isBookend: Bool { self == .first || self == .last }
}

public struct PickedFrame: Equatable, Sendable {
    public let atMs: Int
    public let why: FrameReason
    /// The cue word, as it was said, for a cue's frame.
    public let word: String?

    public init(atMs: Int, why: FrameReason, word: String? = nil) {
        self.atMs = atMs
        self.why = why
        self.word = word
    }
}

/// Picks the moments of a show worth a frame. Each word that points at the screen ("this", "ça")
/// gets a frame at the moment it was said, whatever else happens near it. Clicks, the first and
/// the last moment fill in around them.
public enum FramePicker {
    /// Words that point at the screen, in English and French, each kind in both: this and that,
    /// these and those, here and there, look, see. A cue is a whole word, case and punctuation
    /// aside, or a part of a hyphenated word ("celui-là", "là-bas").
    public static let cueWords: Set<String> = [
        "this", "that", "these", "those", "here", "there", "look", "see",
        "ceci", "cela", "ça", "ca", "ici", "là", "voici", "voilà", "regarde", "regardez", "vois", "voyez",
    ]
    /// A click's frame comes this long after it, once the screen shows what the click did: a
    /// Finder row showed its selection 150 ms after a click and not 50 ms after (our run on
    /// macOS 27.3, 2026-12-17).
    public static let afterClickMs = 300
    /// A click, first or last frame closer than this to a frame kept before it shows the same
    /// screen, so it drops. Clipy joins clicks within 1500 ms into one moment
    /// (https://github.com/clipy-recorder/clipy/blob/main/docs/moments.md).
    public static let minSpacingMs = 1500
    /// A show's frames stop here, but never by dropping a pointing word's: a 1280 x 800 frame
    /// costs about 1,365 tokens (width x height / 750,
    /// https://platform.claude.com/docs/en/build-with-claude/vision). Clicks fill only the room
    /// the cues leave under it, and the first and last frames stay even past it.
    public static let maxFrames = 8

    /// `heard` holds the words each language's transcriber heard, one list per language, so a cue
    /// said in English inside a French stretch keeps its frame. A cue's frame is at the moment its
    /// voice began (`Voice.moment`): the user points, then speaks, and moves on while speaking.
    public static func pick(heard: [[Word]], bursts: [Burst], clicksMs: [Int], durationMs: Int) -> [PickedFrame] {
        let moments = heard.map { words in words.filter(isCue).map { (word: $0, atMs: min(Voice.moment(of: $0, in: bursts), durationMs)) } }
        let cues = once(moments).map { PickedFrame(atMs: $0.atMs, why: .cue, word: $0.word.text) }
        let others = clicksMs.map { PickedFrame(atMs: min($0 + afterClickMs, durationMs), why: .click) }
            + [PickedFrame(atMs: 0, why: .first), PickedFrame(atMs: durationMs, why: .last)]
        return (cues + capped(spaced(others, around: cues), room: maxFrames - cues.count)).sorted { $0.atMs < $1.atMs }
    }

    static func isCue(_ word: Word) -> Bool {
        let bare = word.text.lowercased().trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
        return bare.split(separator: "-").contains { cueWords.contains(String($0)) }
    }

    /// Two languages' cues closer than this are one word heard by both: on one burst of voice
    /// they share its moment, and a word with no burst keeps its end, which the two transcribers
    /// place close. Two cues of one language ended 300 ms apart in a test show
    /// ("and this, and this"), so one language's cues never merge.
    public static let sameWordMs = 250

    /// Every cue of every language, a cue another language already gave dropped. Cues of one
    /// language are all kept.
    static func once(_ cuesByLanguage: [[(word: Word, atMs: Int)]]) -> [(word: Word, atMs: Int)] {
        var kept: [(language: Int, cue: (word: Word, atMs: Int))] = []
        for (language, cues) in cuesByLanguage.enumerated() {
            for cue in cues where kept.allSatisfy({ $0.language == language || abs($0.cue.atMs - cue.atMs) >= sameWordMs }) {
                kept.append((language, cue))
            }
        }
        return kept.map(\.cue).sorted { $0.atMs < $1.atMs }
    }

    /// Clicks first, then the first and last frames: one closer than `minSpacingMs` to a cue or to
    /// a frame kept before it drops.
    static func spaced(_ others: [PickedFrame], around cues: [PickedFrame]) -> [PickedFrame] {
        let byPriority = others.sorted { ($0.why.rank, $0.atMs) < ($1.why.rank, $1.atMs) }
        var kept: [PickedFrame] = []
        for frame in byPriority where (cues + kept).allSatisfy({ abs($0.atMs - frame.atMs) >= minSpacingMs }) {
            kept.append(frame)
        }
        return kept
    }

    /// The first and last frames that survived spacing stay; clicks fill what room is left,
    /// spread over the show.
    static func capped(_ frames: [PickedFrame], room: Int) -> [PickedFrame] {
        let bookends = frames.filter { $0.why.isBookend }
        let clicks = frames.filter { $0.why == .click }.sorted { $0.atMs < $1.atMs }
        return bookends + spread(clicks, room: max(0, room - bookends.count))
    }

    static func spread(_ frames: [PickedFrame], room: Int) -> [PickedFrame] {
        guard frames.count > room else { return frames }
        return (0..<room).map { frames[$0 * frames.count / room] }
    }
}
