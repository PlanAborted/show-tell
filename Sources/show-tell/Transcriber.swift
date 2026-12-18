import AVFoundation
import ShowTellCore
import Speech

/// The words of a recording, on the laptop, each with its start and end. The recording is heard
/// in each language the user speaks, in one pass, and each stretch of speech keeps the language
/// macOS is surest of (ShowTellCore.Bilingual).
enum Transcriber {
    /// The languages a show is heard in, as BCP 47 codes: set them to the ones you speak.
    private static let spoken = ["en-CA", "fr-CA"]

    struct Transcript {
        let words: [Word]
        /// Every word each language heard, one list per language: the frame picker finds cues in all of them.
        let heard: [[Word]]
        let sentences: [ShowResult.Sentence]
    }

    static func transcribe(_ audio: URL) async throws -> Transcript {
        var transcribers: [(transcriber: SpeechTranscriber, locale: String)] = []
        for id in spoken {
            guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: id)) else {
                throw ShowError("macOS cannot transcribe \(id) on this laptop.")
            }
            let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [],
                                                attributeOptions: [.audioTimeRange, .transcriptionConfidence])
            transcribers.append((transcriber, locale.identifier(.bcp47)))
        }
        // A language's model downloads once, on the first show that needs it.
        if let install = try await AssetInventory.assetInstallationRequest(supporting: transcribers.map(\.transcriber)) {
            try await install.downloadAndInstall()
        }
        let analyzer = SpeechAnalyzer(modules: transcribers.map(\.transcriber))
        let heard = transcribers.map { one in Task { try await segments(from: one.transcriber, in: one.locale) } }
        if let last = try await analyzer.analyzeSequence(from: AVAudioFile(forReading: audio)) {
            try await analyzer.finalizeAndFinish(through: last)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        var byLanguage: [[Segment]] = []
        for task in heard { byLanguage.append(try await task.value) }
        let all = byLanguage.flatMap { $0 }
        let kept = Bilingual.pick(all)
        return Transcript(words: kept.flatMap(\.words), heard: byLanguage.map { $0.flatMap(\.words) },
                          sentences: kept.map { .init(startMs: $0.words[0].startMs, text: $0.text, locale: $0.locale) })
    }

    private static func segments(from transcriber: SpeechTranscriber, in locale: String) async throws -> [Segment] {
        var segments: [Segment] = []
        for try await result in transcriber.results {
            var words: [Word] = []
            var confidences: [Double] = []
            for run in result.text.runs {
                let text = String(result.text[run.range].characters).trimmingCharacters(in: .whitespaces)
                guard let range = run.audioTimeRange, text.rangeOfCharacter(from: .alphanumerics) != nil else { continue }
                words.append(Word(startMs: ms(range.start), endMs: ms(range.end), text: text))
                // A word macOS gives no confidence for counts as unsure.
                confidences.append(run.transcriptionConfidence ?? 0)
            }
            let text = String(result.text.characters).trimmingCharacters(in: .whitespaces)
            segments.append(Segment(locale: locale, text: text, words: words, confidences: confidences))
        }
        return segments
    }

    private static func ms(_ time: CMTime) -> Int { Int((time.seconds * 1000).rounded()) }
}
