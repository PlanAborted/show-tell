import CoreGraphics

/// Where the pointer was at one moment of a show, on the recorded screen in points with the
/// origin at its top left, and the app and window under it.
public struct PointerSample: Equatable, Sendable {
    public let atMs: Int
    public let point: CGPoint
    public let app: String?
    public let window: String?

    public init(atMs: Int, point: CGPoint, app: String? = nil, window: String? = nil) {
        self.atMs = atMs
        self.point = point
        self.app = app
        self.window = window
    }
}

/// The pointer's place on a frame, and the zoomed crop around it a reader looks at first.
public enum Pointer {
    /// A crop's size on the screen, in points: about a sidebar's width and a pane's height, so the
    /// row under the pointer reads with its neighbours as context.
    public static let cropSize = CGSize(width: 480, height: 300)
    /// A crop is drawn at this many pixels a point: small text reads at twice its size.
    public static let cropZoom: CGFloat = 2

    /// A sample further than this from a frame's moment tells nothing of it: show-tell samples every 100 ms while the
    /// pointer is on the recorded screen, so a wider gap means the pointer was off it then.
    public static let maxGapMs = 250

    /// The sample taken closest to `atMs`, or nil when none lies within `maxGapMs` of it.
    public static func nearest(_ samples: [PointerSample], to atMs: Int) -> PointerSample? {
        samples.filter { abs($0.atMs - atMs) <= maxGapMs }.min { abs($0.atMs - atMs) < abs($1.atMs - atMs) }
    }

    /// A screen point moved onto an image of the whole screen drawn at `imageSize`.
    public static func onImage(_ point: CGPoint, screen: CGSize, image: CGSize) -> CGPoint {
        CGPoint(x: point.x * image.width / screen.width, y: point.y * image.height / screen.height)
    }

    /// The `size` rectangle centred on `point`, moved inside `bounds` where it would cross an
    /// edge, and cut to `bounds` when it is larger.
    public static func crop(around point: CGPoint, size: CGSize, within bounds: CGSize) -> CGRect {
        let width = min(size.width, bounds.width)
        let height = min(size.height, bounds.height)
        let x = min(max(0, point.x - width / 2), bounds.width - width)
        let y = min(max(0, point.y - height / 2), bounds.height - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
