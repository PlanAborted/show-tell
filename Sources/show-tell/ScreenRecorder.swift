import ScreenCaptureKit

/// Records one display to a movie with ScreenCaptureKit, leaving out one window (the pill). The
/// pointer and its clicks are drawn into the video. The mic is not captured here: a report says
/// SCStream's own microphone capture can corrupt the file
/// (https://developer.apple.com/forums/thread/805892), so it records on its own track. Its state
/// changes on the main queue only.
final class ScreenRecorder: NSObject, SCRecordingOutputDelegate, @unchecked Sendable {
    /// Frames are stills for a reader and a pointer that moves: 30 per second keeps both smooth.
    private static let framesPerSecond: Int32 = 30

    private let stream: SCStream
    private var started: CheckedContinuation<Void, Error>?
    private var finished: CheckedContinuation<Void, Error>?
    private var ended: Result<Void, Error>?
    /// Called on the main queue when the recording stops on its own, with the reason.
    var onFailure: ((Error) -> Void)?
    private(set) var startedAt = Date()

    private init(stream: SCStream) {
        self.stream = stream
    }

    static func start(screen: NSScreen, excludingWindow windowNumber: Int, to url: URL) async throws -> ScreenRecorder {
        let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as! CGDirectDisplayID
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw ShowError("The display under the pointer is not one ScreenCaptureKit can record.")
        }
        let pill = content.windows.filter { $0.windowID == CGWindowID(windowNumber) }
        let config = SCStreamConfiguration()
        // The display's size in points, not pixels: the frames are 1280 px on the long side, and a
        // Retina recording holds 4 times the pixels on disk for no frame's gain.
        config.width = display.width
        config.height = display.height
        config.minimumFrameInterval = CMTime(value: 1, timescale: framesPerSecond)
        config.showsCursor = true
        config.showMouseClicks = true
        let output = SCRecordingOutputConfiguration()
        output.outputURL = url
        output.outputFileType = .mov
        output.videoCodecType = .h264

        let stream = SCStream(filter: SCContentFilter(display: display, excludingWindows: pill), configuration: config, delegate: nil)
        let recorder = ScreenRecorder(stream: stream)
        try stream.addRecordingOutput(SCRecordingOutput(configuration: output, delegate: recorder))
        try await withCheckedThrowingContinuation { (started: CheckedContinuation<Void, Error>) in
            recorder.started = started
            stream.startCapture { error in
                if let error { recorder.resumeStart(throwing: error) }
            }
        }
        return recorder
    }

    /// Stops the capture and waits until the movie file is closed.
    func stop() async throws {
        try await stream.stopCapture()
        try await withCheckedThrowingContinuation { (finished: CheckedContinuation<Void, Error>) in
            DispatchQueue.main.async {
                if let ended = self.ended { finished.resume(with: ended) } else { self.finished = finished }
            }
        }
    }

    private func resumeStart(throwing error: Error?) {
        DispatchQueue.main.async {
            guard let started = self.started else { return }
            self.started = nil
            if let error { started.resume(throwing: error) } else { started.resume() }
        }
    }

    /// The recording ended: a failure before it started fails the start, one while it records
    /// reaches onFailure, and an end after stop() was called resumes stop().
    private func end(_ result: Result<Void, Error>) {
        DispatchQueue.main.async {
            if let started = self.started {
                self.started = nil
                started.resume(with: result)
                return
            }
            self.ended = result
            if let finished = self.finished {
                self.finished = nil
                finished.resume(with: result)
            } else if case .failure(let error) = result {
                self.onFailure?(error)
            }
        }
    }

    func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) {
        startedAt = Date()
        resumeStart(throwing: nil)
    }

    func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        end(.success(()))
    }

    func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        end(.failure(error))
    }
}

struct ShowError: LocalizedError {
    let errorDescription: String?

    init(_ message: String) {
        errorDescription = message
    }
}
