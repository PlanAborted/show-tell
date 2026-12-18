// show-tell --out <dir> --label <text> [--return-to <bundle id>]
//
// Shows a pill over every window and records the display under the pointer, without the pill,
// and the mic, which opens at launch before the pill shows. Escape stops the screen, brings to
// the front the app named by --return-to, or else the one in front when it started, keeps the mic until the voice stops
// (ShowTellCore.Tail), then writes the timed transcript and up to a frame at each pointing word
// (two when the pointer moved in the silence before it), and clicks up to 8 frames in all.
// Option-Escape or the pill's x cancels and brings that app back too.
//
// It writes <dir>/result.json (ShowTellCore.ShowResult) and prints it as one line, then exits
// 0 when sent, 2 when cancelled, 1 when it failed. It records with the Screen Recording and
// Microphone grants of the app that launches it (a terminal, say): it asks for none of its own.
import AppKit
import ShowTellCore

private let usage = "Usage: show-tell --out <dir> --label <text> [--return-to <bundle id>]"

private func value(of flag: String) -> String? {
    let args = CommandLine.arguments
    guard let at = args.firstIndex(of: flag), at + 1 < args.count else { return nil }
    return args[at + 1]
}

guard let out = value(of: "--out"), let label = value(of: "--label") else {
    FileHandle.standardError.write(Data((usage + "\n").utf8))
    exit(ShowResult.Status.failed.exitCode)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let show = Show(out: URL(fileURLWithPath: out, isDirectory: true), label: label, returnTo: value(of: "--return-to"))
show.start()
app.run()
