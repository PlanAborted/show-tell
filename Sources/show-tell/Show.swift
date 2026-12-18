import AppKit
import AVFoundation
import ShowTellCore

/// One show, from the pill's count-in to result.json. Its state changes on the main queue only.
final class Show: @unchecked Sendable {
    /// The pill shows "Starting" this long before the first frame, so it is seen before it records.
    private static let countIn: TimeInterval = 1
    /// How often the pill's timer and mic level update.
    private static let tick: TimeInterval = 0.1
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
    /// The app in front when the show started, brought back to the front the moment it stops.
    private let launcher = NSWorkspace.shared.frontmostApplication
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
    private var stopping = false

    private var video: URL { folder.appendingPathComponent("video.mov") }
    private var audio: URL { folder.appendingPathComponent("audio.m4a") }

    init(out folder: URL, label: String) {
        self.folder = folder
        let pointer = NSEvent.mouseLocation
        screen = NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main!
        pill = Pill(label: label, screen: screen, onSend: { [unowned self] in send() }, onCancel: { [unowned self] in cancel() })
    }

    func start() {
        pill.show()
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.countIn) {
            Task { @MainActor in await self.record() }
        }
    }

    @MainActor private func record() async {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            mic = try startMic()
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

    /// Stops the screen first, so the launching app never shows in the last frame, then brings it
    /// to the front before the slow part, so the user waits there.
    @MainActor private func stopRecording() async throws {
        mic?.stop()
        guard let recorder else { throw ShowError("The show stopped before its recording started.") }
        try await recorder.stop()
        bringLauncherBack()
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
        let picks = FramePicker.pick(heard: transcript.heard.map { $0.map(shift) }, bursts: bursts, clicksMs: clicksMs, durationMs: durationMs)
        var result = ShowResult(status: .sent)
        result.durationMs = durationMs
        result.words = words
        result.sentences = transcript.sentences.map { .init(startMs: onVideo($0.startMs), text: $0.text, locale: $0.locale) }
        result.frames = try await FrameWriter.write(picks, from: movie, pointer: pointer, screen: screen.frame.size, to: folder)
        result.video = video.path
        result.audio = audio.path
        return result
    }

    private func bringLauncherBack() {
        guard let launcher, !launcher.isTerminated else {
            return warn("The app in front at the start is gone, so none was brought to the front.")
        }
        if !launcher.activate() { warn("macOS refused to bring \(launcher.localizedName ?? "the app") to the front.") }
    }

    private func fail(_ error: Error) {
        if !stopping { _ = begin() }
        mic?.stop()
        bringLauncherBack()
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
            warn("Cannot write result.json: \(error.localizedDescription)")
            exit(ShowResult.Status.failed.exitCode)
        }
    }

    private func warn(_ message: String) {
        FileHandle.standardError.write(Data("show-tell: \(message)\n".utf8))
    }

    private static func ms(since date: Date) -> Int { Int((Date().timeIntervalSince(date) * 1000).rounded()) }
}
