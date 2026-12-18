# show-tell

Show your screen and talk about it. show-tell records the display under the pointer and the
mic under a small floating pill. When you press Escape, it transcribes what you said on the
device and picks the frames worth a look. It writes them to a folder with a `result.json` that
a script, or an AI assistant, can read.

- **Transcript on the device.** Apple's SpeechAnalyzer gives each word with its start and end
  time. The audio never leaves the Mac.
- **Frames where you point.** Each pointing word ("this", "that", "here", "look", "ça", "là"...)
  gets a frame at the moment your voice said it. When you pointed, paused and moved the pointer
  away before you said it, it also gets a frame where the pointer rested in that pause. Clicks, the first moment and the last moment
  fill the rest, up to 8 frames.
- **A zoom on the pointer.** Each frame comes with a crop around the pointer, at 2x, with the
  pointer ringed in red, and the name of the app and window under it.

## Requirements

- macOS 26 or later (SpeechAnalyzer and SpeechTranscriber).
- Swift 6.2 (Xcode 26 or its command line tools).

## Build

```sh
swift build -c release
swift test
```

The binary is `.build/release/show-tell`.

## Permissions

show-tell asks for no grant of its own. macOS gives it the grants of the app that launches it
(Terminal, iTerm, kitty, or the app that spawns it). In **System Settings > Privacy & Security**,
give that app:

- **Screen Recording**, to record the display and read window titles.
- **Microphone**, to record your voice.

The first show in each language downloads that language's speech model once.

## Run

```sh
show-tell --out <dir> --label <text> [--return-to <bundle id>]
```

| Argument | Meaning |
|---|---|
| `--out <dir>` | The folder for the recording, the frames and `result.json`. show-tell creates it. |
| `--label <text>` | What the pill shows: "Showing *text*". |
| `--return-to <bundle id>` | The app brought to the front when the show stops, such as `com.apple.Safari`. Without it, the app that was in front at the start. |

The mic opens at launch. The pill shows "Starting" until the mic is warm, then "Listening" for
a second, then records. Keys, held for the whole system while it
records:

| Key | Action |
|---|---|
| Escape | Stop and send: transcribe, pick the frames, write `result.json`. |
| Option-Escape, or the pill's x | Cancel: delete the recording and write a cancelled result. |

If another app already holds Escape, the pill says "Click the pill to send", and a click on the
pill sends. The pill turns amber at 4 minutes, and a show sends by itself at 5 minutes. When the
show stops, show-tell brings the `--return-to` app, or the app that was in front at the start,
to the front. It keeps
the mic after Escape until your voice stays quiet for 700 ms (3 s at most), so the last words
come through whole.

### Exit codes

| Code | Status |
|---|---|
| 0 | `sent` |
| 1 | `failed` (the reason is in `error`) |
| 2 | `cancelled` |

## Output

`<dir>` holds `video.mov`, `audio.m4a`, a JPEG per frame (`frame-<n>-<m>m<ss.mmm>s.jpg`, 1280 px
on the long side), its zoom (`...-zoom.jpg`) and `result.json`. show-tell also prints
`result.json` on stdout as one line.

```json
{
  "status": "sent",
  "durationMs": 14200,
  "words": [
    { "startMs": 1040, "endMs": 1380, "text": "Look" },
    { "startMs": 1380, "endMs": 1520, "text": "at" },
    { "startMs": 1520, "endMs": 1900, "text": "this" },
    { "startMs": 1900, "endMs": 2400, "text": "button." }
  ],
  "sentences": [
    { "startMs": 1040, "text": "Look at this button.", "locale": "en-CA" }
  ],
  "frames": [
    { "atMs": 0, "why": "first", "path": "/tmp/show/frame-1-0m00.000s.jpg",
      "crop": "/tmp/show/frame-1-0m00.000s-zoom.jpg",
      "pointer": { "x": 640, "y": 415 }, "app": "Safari", "window": "Settings" },
    { "atMs": 1520, "why": "cue", "word": "this", "path": "/tmp/show/frame-2-0m01.520s.jpg",
      "crop": "/tmp/show/frame-2-0m01.520s-zoom.jpg",
      "pointer": { "x": 902, "y": 288 }, "app": "Safari", "window": "Settings" },
    { "atMs": 14200, "why": "last", "path": "/tmp/show/frame-3-0m14.200s.jpg" }
  ],
  "video": "/tmp/show/video.mov",
  "audio": "/tmp/show/audio.m4a"
}
```

| Field | Meaning |
|---|---|
| `status` | `sent`, `cancelled` or `failed`. A cancelled result holds the status alone, a failed one also `error`. |
| `durationMs` | The video's length. All times are in ms from the video's start. |
| `words` | Each word kept, with its start and end. |
| `sentences` | Each stretch of speech, with the language it was heard in (BCP 47). |
| `frames[].why` | `cue` (a pointing word, named in `word`), `click`, `first` or `last`. |
| `frames[].pointer` | The pointer on the frame, in the frame's pixels from its top left. Absent when the pointer was off the recorded display. |
| `frames[].app`, `window` | The app and window under the pointer. Absent over no app's window. |
| `frames[].crop` | The zoom around the pointer. |

## Make it your own

- **Languages.** A show is heard in English and Canadian French (`en-CA`, `fr-CA`), and each
  stretch keeps the language macOS is surest of. Change the list in
  `Sources/show-tell/Transcriber.swift`.
- **Pointing words.** `FramePicker.cueWords` in `Sources/ShowTellCore/FramePicker.swift`.
- **Frame count, spacing, zoom.** `FramePicker.maxFrames`, `FramePicker.minSpacingMs`,
  `Pointer.cropSize` and `Pointer.cropZoom`.
- **Time limits.** `amberAt` and `longest` in `Sources/show-tell/Show.swift`.

## License

MIT
