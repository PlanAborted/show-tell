import AppKit
import AVFoundation
import ShowTellCore

/// One show, from the pill's count-in to result.json. Its state changes on the main queue only.
final class Show: @unchecked Sendable {
    /// The pill says "Listening" this long before the first frame, so it is seen before the screen records.
    private static let countIn: TimeInterval = 1
    /// The mic's first 100 ms come in about 25 dB under the voice, which cost a test show its first
    /// syllable: the pill says "Starting" until the mic has recorded this long.
    private static let micWarmUp: TimeInterval = 0.2
    /// How often the mic's recorded time is read while it warms up.
    private static let warmUpPoll: Duration = .milliseconds(10)
    /// How often the pill's timer and mic level update: the tail's rate, so the show's levels and
    /// the tail's read one floor.
    private static let tick = TimeInterval(Tail.tickMs) / 1000
    /// The pill turns amber here and sends by itself at `longest`: a longer show costs more frames
    /// than it gives.
    private static let amberAt: TimeInterval = 240
    private static let longest: TimeInterval = 300
    /// A mic whose loudest moment in the first `silenceWindow` stays under `silentDb` hears
    /// nothing: the pill says so.
    private static let silenceWindow: TimeInterval = 5
    private static let silentDb: Float = -50
    /// The level bar spans from this to 0 dBFS.
    private static let quietestDb: Float = -60

    private let folder: URL
    private let screen: NSScreen
    private var pill: Pill!
    private var recorder: ScreenRecorder?
    private var mic: AVAudioRecorder?
    private var micStartedAt = Date()
    private var hotKeys: HotKeys?
    private var clickMonitor: Any?
    private var ticker: Timer?
    private var clicksMs: [Int] = []
    private var pointer: [PointerSample] = []
    private var loudestDb = -Float.infinity
    /// The mic's loudness at each tick while the show records: the room's own sound is read from it.
    private var levelsDb: [Double] = []
    private var stopping = false
    /// The bundle id of the app brought back to the front the moment the show stops, or nil for
    /// `launcher`.
    private let returnTo: String?
    /// The app in front when the show started.
    private let launcher = NSWorkspace.shared.frontmostApplication

    private var video: URL { folder.appendingPathComponent("video.mov") }
    private var audio: URL { folder.appendingPathComponent("audio.m4a") }

    init(out folder: URL, label: String, returnTo: String?) {
        self.folder = folder
        self.returnTo = returnTo
        let pointer = NSEvent.mouseLocation
        screen = NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main!
        pill = Pill(label: label, screen: screen, onSend: { [unowned self] in send() }, onCancel: { [unowned self] in cancel() })
    }

    /// Opens the mic at the press, before the pill shows, so the words said as it appears are kept.
    func start() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            mic = try startMic()
        } catch {
            return fail(error)
        }
        pill.show()
        Task { @MainActor in
            do {
                try await warmUp()
                try await Task.sleep(for: .seconds(Self.countIn))
            } catch {
                return fail(error)
            }
            await record()
        }
    }

    /// Waits until the mic's audio is warm, then has the pill ask for speech.
    @MainActor private func warmUp() async throws {
        guard let mic else { throw ShowError("The show has no mic.") }
        while mic.currentTime < Self.micWarmUp { try await Task.sleep(for: Self.warmUpPoll) }
        pill.model.phase = .listening
        pill.fit()
        log("The mic is warm: the pill says Listening.")
    }

    @MainActor private func record() async {
        do {
            let recorder = try await ScreenRecorder.start(screen: screen, excludingWindow: pill.windowNumber, to: video)
            recorder.onFailure = { [unowned self] error in fail(error) }
            self.recorder = recorder
        } catch {
            return fail(error)
        }
        let hotKeys = HotKeys(onSend: { [unowned self] in send() }, onCancel: { [unowned self] in cancel() })
        self.hotKeys = hotKeys
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [unowned self] _ in
            guard let recorder, let sample = PointerWatch.sample(atMs: Self.ms(since: recorder.startedAt), on: screen) else { return }
            clicksMs.append(sample.atMs)
            pointer.append(sample)
        }
        ticker = Timer.scheduledTimer(withTimeInterval: Self.tick, repeats: true) { [unowned self] _ in update() }
        pill.model.clickToSend = !hotKeys.holdsEscape
        pill.model.phase = .recording
        pill.fit()
    }

    private func startMic() throws -> AVAudioRecorder {
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1]
        let mic = try AVAudioRecorder(url: audio, settings: settings)
        mic.isMeteringEnabled = true
        guard mic.record() else { throw ShowError("The mic did not start recording.") }
        micStartedAt = Date()
        return mic
    }

    private func update() {
        guard let recorder, let mic else { return }
        let elapsed = Date().timeIntervalSince(recorder.startedAt)
        PointerWatch.sample(atMs: Self.ms(since: recorder.startedAt), on: screen).map { pointer.append($0) }
        mic.updateMeters()
        let db = mic.averagePower(forChannel: 0)
        loudestDb = max(loudestDb, db)
        levelsDb.append(Double(db))
        pill.model.elapsed = elapsed
        pill.model.level = Double(max(0, (db - Self.quietestDb) / -Self.quietestDb))
        pill.model.amber = elapsed >= Self.amberAt
        let noSound = elapsed >= Self.silenceWindow && loudestDb < Self.silentDb
        if noSound != pill.model.noSound {
            pill.model.noSound = noSound
            pill.fit()
        }
        if elapsed >= Self.longest { send() }
    }

    private func send() {
        guard begin() else { return }
        Task { @MainActor in
            do {
                try await stopRecording()
                try await hearTail()
                end(with: try await result())
            } catch {
                fail(error)
            }
        }
    }

    private func cancel() {
        guard begin() else { return }
        Task { @MainActor in
            do {
                mic?.stop()
                try await stopRecording()
                try FileManager.default.removeItem(at: video)
                try FileManager.default.removeItem(at: audio)
                end(with: ShowResult(status: .cancelled))
            } catch {
                fail(error)
            }
        }
    }

    /// Ends the inputs once: a second Escape, or the time limit during processing, does nothing.
    private func begin() -> Bool {
        guard !stopping else { return false }
        stopping = true
        // The last frame is at the recording's end, after the ticker stops: this sample keeps it in Pointer.maxGapMs.
        if let recorder { PointerWatch.sample(atMs: Self.ms(since: recorder.startedAt), on: screen).map { pointer.append($0) } }
        hotKeys?.release()
        clickMonitor.map(NSEvent.removeMonitor)
        ticker?.invalidate()
        pill.model.phase = .processing
        pill.fit()
        return true
    }

    /// Stops the screen first, so the app brought back never shows in the last frame, then brings
    /// it to the front before the slow part, so the user waits there.
    @MainActor private func stopRecording() async throws {
        guard let recorder else { throw ShowError("The show stopped before its recording started.") }
        try await recorder.stop()
        bringBack()
    }

    /// Keeps the mic after Escape until the voice stops (`Tail`), so the words said up to the
    /// press come through whole.
    @MainActor private func hearTail() async throws {
        guard let mic else { throw ShowError("The show stopped before its mic started.") }
        var tail: [Double] = []
        repeat {
            try await Task.sleep(for: .milliseconds(Tail.tickMs))
            mic.updateMeters()
            tail.append(Double(mic.averagePower(forChannel: 0)))
        } while !Tail.ended(levelsDb: tail, floorDb: Voice.floor(levelsDb: levelsDb + tail))
        mic.stop()
    }

    @MainActor private func result() async throws -> ShowResult {
        guard let recorder else { throw ShowError("The show has no recording.") }
        let movie = AVURLAsset(url: video)
        let durationMs = Int(try await movie.load(.duration).seconds * 1000)
        let transcript = try await Transcriber.transcribe(audio)
        // The mic starts before the screen: its times move onto the video's.
        let micLeadMs = Int((recorder.startedAt.timeIntervalSince(micStartedAt) * 1000).rounded())
        let onVideo = { (ms: Int) in max(0, ms - micLeadMs) }
        let shift = { (word: Word) in Word(startMs: onVideo(word.startMs), endMs: onVideo(word.endMs), text: word.text) }
        let words = transcript.words.map(shift)
        let bursts = Voice.bursts(levelsDb: try Loudness.levels(of: audio)).map { Burst(startMs: onVideo($0.startMs), endMs: onVideo($0.endMs)) }
        let picks = FramePicker.pick(heard: transcript.heard.map { $0.map(shift) }, bursts: bursts, pointer: pointer, clicksMs: clicksMs, durationMs: durationMs)
        var result = ShowResult(status: .sent)
        result.durationMs = durationMs
        result.words = words
        result.sentences = transcript.sentences.map { .init(startMs: onVideo($0.startMs), text: $0.text, locale: $0.locale) }
        result.frames = try await FrameWriter.write(picks, from: movie, pointer: pointer, screen: screen.frame.size, to: folder)
        result.video = video.path
        result.audio = audio.path
        return result
    }

    private func bringBack() {
        let app = returnTo.map { NSRunningApplication.runningApplications(withBundleIdentifier: $0).first } ?? launcher
        guard let app, !app.isTerminated else {
            return log("\(returnTo ?? "The app in front at the start") is not running, so none was brought to the front.")
        }
        if !app.activate() { log("macOS refused to bring \(app.localizedName ?? "the app") to the front.") }
    }

    private func fail(_ error: Error) {
        if !stopping { _ = begin() }
        mic?.stop()
        bringBack()
        end(with: ShowResult(status: .failed, error: error.localizedDescription))
    }

    /// Writes result.json whole, prints it as one line, and exits with its status.
    private func end(with result: ShowResult) -> Never {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        do {
            let json = try encoder.encode(result)
            try json.write(to: folder.appendingPathComponent("result.json"), options: .atomic)
            print(String(decoding: json, as: UTF8.self))
            exit(result.status.exitCode)
        } catch {
            log("Cannot write result.json: \(error.localizedDescription)")
            exit(ShowResult.Status.failed.exitCode)
        }
    }

    private func log(_ message: String) {
        FileHandle.standardError.write(Data("show-tell: \(message)\n".utf8))
    }

    private static func ms(since date: Date) -> Int { Int((Date().timeIntervalSince(date) * 1000).rounded()) }
}
