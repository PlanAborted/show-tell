import Foundation

/// What a run hands back, written to `<out>/result.json` and printed as one line. A sent show
/// fills every field but `error`; a cancelled one holds the status alone; a failed one, the error.
public struct ShowResult: Codable, Sendable {
    public enum Status: String, Codable, Sendable {
        case sent, cancelled, failed

        /// The process's exit code for the status.
        public var exitCode: Int32 {
            switch self {
            case .sent: 0
            case .failed: 1
            case .cancelled: 2
            }
        }
    }

    /// A stretch of speech, in the language it was heard in (a BCP 47 code).
    public struct Sentence: Codable, Equatable, Sendable {
        public let startMs: Int
        public let text: String
        public let locale: String

        public init(startMs: Int, text: String, locale: String) {
            self.startMs = startMs
            self.text = text
            self.locale = locale
        }
    }

    /// A place on a frame, in the frame's pixels from its top left.
    public struct Point: Codable, Equatable, Sendable {
        public let x: Int
        public let y: Int

        public init(x: Int, y: Int) {
            self.x = x
            self.y = y
        }
    }

    public struct Frame: Codable, Equatable, Sendable {
        public let atMs: Int
        public let path: String
        public let why: FrameReason
        /// The cue word, for a cue's frame.
        public let word: String?
        /// The pointer on the frame, and the app and window under it: absent when the pointer was
        /// off the recorded screen, and app and window absent over no app's window.
        public let pointer: Point?
        public let app: String?
        public let window: String?
        /// The screen around the pointer, zoomed (`Pointer.cropZoom`), the pointer ringed in red.
        public let crop: String?

        public init(atMs: Int, path: String, why: FrameReason, word: String?,
                    pointer: Point? = nil, app: String? = nil, window: String? = nil, crop: String? = nil) {
            self.atMs = atMs
            self.path = path
            self.why = why
            self.word = word
            self.pointer = pointer
            self.app = app
            self.window = window
            self.crop = crop
        }
    }

    public var status: Status
    public var durationMs: Int?
    public var words: [Word]?
    public var sentences: [Sentence]?
    public var frames: [Frame]?
    public var video: String?
    public var audio: String?
    public var error: String?

    public init(status: Status, error: String? = nil) {
        self.status = status
        self.error = error
    }
}
