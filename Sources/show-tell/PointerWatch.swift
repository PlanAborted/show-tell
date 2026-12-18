import AppKit
import ShowTellCore

/// Reads where the pointer is on the recorded screen and which app's window lies under it. The
/// window list needs no grant of its own: a window's title comes with the Screen Recording grant.
/// The text under the pointer is not read: many apps show no web text to Accessibility.
enum PointerWatch {
    /// The pointer now, or nil when it is off `screen`.
    static func sample(atMs: Int, on screen: NSScreen) -> PointerSample? {
        let location = NSEvent.mouseLocation
        guard NSMouseInRect(location, screen.frame, false) else { return nil }
        let point = CGPoint(x: location.x - screen.frame.minX, y: screen.frame.maxY - location.y)
        let under = window(at: location)
        return PointerSample(atMs: atMs, point: point, app: under?.app, window: under?.title)
    }

    /// The frontmost app window under a point in AppKit's coordinates (origin at the bottom left
    /// of the main display), leaving out show-tell's own pill and the menu bar, Dock and overlays
    /// (a layer other than 0).
    private static func window(at location: NSPoint) -> (app: String, title: String?)? {
        // The window list counts from the top left of the main display, AppKit from its bottom left.
        let mainHeight = NSScreen.screens[0].frame.height
        let point = CGPoint(x: location.x, y: mainHeight - location.y)
        let own = ProcessInfo.processInfo.processIdentifier
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []
        for info in windows {
            guard info[kCGWindowLayer] as? Int == 0, info[kCGWindowOwnerPID] as? pid_t != own,
                  let bounds = info[kCGWindowBounds].flatMap({ CGRect(dictionaryRepresentation: $0 as! CFDictionary) }),
                  bounds.contains(point), let app = info[kCGWindowOwnerName] as? String else { continue }
            let title = (info[kCGWindowName] as? String).flatMap { $0.isEmpty ? nil : $0 }
            return (app, title)
        }
        return nil
    }
}
