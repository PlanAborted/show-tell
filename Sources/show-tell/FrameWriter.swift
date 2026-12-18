import AVFoundation
import ImageIO
import ShowTellCore
import UniformTypeIdentifiers

/// Writes the picked moments of a video as JPEG frames, named by their time, each with a zoomed
/// crop around the pointer.
enum FrameWriter {
    /// A frame's long side: a reader of the frame reads a full screen's text at this size, and
    /// it bounds a frame's cost (FramePicker.maxFrames).
    private static let longSide: CGFloat = 1280
    private static let jpegQuality = 0.8
    /// The ring drawn on the pointer in a crop, in the crop's pixels.
    private static let ringRadius: CGFloat = 22
    private static let ringWidth: CGFloat = 4
    private static let ringColor = CGColor(srgbRed: 1, green: 0.1, blue: 0.1, alpha: 0.9)

    /// `samples` hold the pointer on a screen of `screen` points, the size the video records at.
    static func write(_ picks: [PickedFrame], from video: AVURLAsset, pointer samples: [PointerSample], screen: CGSize,
                      to folder: URL) async throws -> [ShowResult.Frame] {
        let generator = still(of: video)
        generator.maximumSize = CGSize(width: longSide, height: longSide)
        let whole = still(of: video)
        var frames: [ShowResult.Frame] = []
        for (index, pick) in picks.enumerated() {
            let at = CMTime(value: CMTimeValue(pick.atMs), timescale: 1000)
            let (image, _) = try await generator.image(at: at)
            // Named by its place in the show, then its moment: two frames never share a name.
            let seconds = pick.atMs / 1000
            let name = "frame-\(index + 1)-\(seconds / 60)m\(String(format: "%02d.%03d", seconds % 60, pick.atMs % 1000))s"
            let url = folder.appendingPathComponent("\(name).jpg")
            try writeJpeg(image, to: url)
            guard let sample = Pointer.nearest(samples, to: pick.atMs) else {
                frames.append(.init(atMs: pick.atMs, path: url.path, why: pick.why, word: pick.word))
                continue
            }
            let onFrame = Pointer.onImage(sample.point, screen: screen, image: CGSize(width: image.width, height: image.height))
            let cropUrl = folder.appendingPathComponent("\(name)-zoom.jpg")
            try writeJpeg(try crop(try await whole.image(at: at).image, around: sample.point, screen: screen), to: cropUrl)
            frames.append(.init(atMs: pick.atMs, path: url.path, why: pick.why, word: pick.word,
                                pointer: .init(x: Int(onFrame.x.rounded()), y: Int(onFrame.y.rounded())),
                                app: sample.app, window: sample.window, crop: cropUrl.path))
        }
        return frames
    }

    private static func still(of video: AVURLAsset) -> AVAssetImageGenerator {
        let generator = AVAssetImageGenerator(asset: video)
        generator.appliesPreferredTrackTransform = true
        // The frame shown at the moment itself: any tolerance lets the reader return the nearest
        // keyframe instead, a second or more before (a test show's frame showed the word before the
        // one under the pointer).
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        return generator
    }

    /// The part of a whole-screen image around the pointer, drawn `Pointer.cropZoom` times larger,
    /// with a red ring on the pointer.
    private static func crop(_ image: CGImage, around point: CGPoint, screen: CGSize) throws -> CGImage {
        let size = CGSize(width: image.width, height: image.height)
        let scale = size.width / screen.width
        let onImage = Pointer.onImage(point, screen: screen, image: size)
        let rect = Pointer.crop(around: onImage, size: CGSize(width: Pointer.cropSize.width * scale, height: Pointer.cropSize.height * scale),
                                within: size).integral
        guard let part = image.cropping(to: rect) else { throw ShowError("Cannot crop the frame around the pointer.") }
        let zoom = Pointer.cropZoom / scale
        let out = CGSize(width: rect.width * zoom, height: rect.height * zoom)
        guard let context = CGContext(data: nil, width: Int(out.width), height: Int(out.height), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
            throw ShowError("Cannot draw the crop around the pointer.")
        }
        context.interpolationQuality = .high
        context.draw(part, in: CGRect(origin: .zero, size: out))
        // The context counts from its bottom left, the image from its top left.
        let ring = CGPoint(x: (onImage.x - rect.minX) * zoom, y: out.height - (onImage.y - rect.minY) * zoom)
        context.setStrokeColor(ringColor)
        context.setLineWidth(ringWidth)
        context.strokeEllipse(in: CGRect(x: ring.x - ringRadius, y: ring.y - ringRadius, width: ringRadius * 2, height: ringRadius * 2))
        guard let drawn = context.makeImage() else { throw ShowError("Cannot draw the crop around the pointer.") }
        return drawn
    }

    private static func writeJpeg(_ image: CGImage, to url: URL) throws {
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw ShowError("Cannot write \(url.path).")
        }
        CGImageDestinationAddImage(file, image, [kCGImageDestinationLossyCompressionQuality: jpegQuality] as CFDictionary)
        guard CGImageDestinationFinalize(file) else { throw ShowError("Cannot write \(url.path).") }
    }
}
