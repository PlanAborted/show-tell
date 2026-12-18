import AVFoundation
import ShowTellCore

/// The mic's loudness in dB, one value per `Voice.windowMs`, read from the recorded file.
enum Loudness {
    /// The quietest a window reads: digital silence has no logarithm.
    private static let silenceDb = -120.0

    static func levels(of audio: URL) throws -> [Double] {
        let file = try AVAudioFile(forReading: audio)
        let format = file.processingFormat
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)) else {
            throw ShowError("Cannot read the mic's recording.")
        }
        try file.read(into: buffer)
        guard let samples = buffer.floatChannelData?[0] else { throw ShowError("The mic's recording holds no samples.") }
        let window = Int(format.sampleRate) * Voice.windowMs / 1000
        return stride(from: 0, to: Int(buffer.frameLength) - window, by: window).map { start in
            var power = 0.0
            for index in start..<start + window { power += Double(samples[index] * samples[index]) }
            let mean = power / Double(window)
            return mean > 0 ? max(silenceDb, 10 * log10(mean)) : silenceDb
        }
    }
}
