/// How long the mic keeps listening after Escape has stopped the screen: until the voice stops,
/// so the words said up to the press come through whole. Two test shows were still loud over
/// their last 400 to 600 ms when Escape cut the mic.
public enum Tail {
    /// The mic's loudness is read this often while the tail runs.
    public static let tickMs = 100
    /// The voice has stopped once it stays quiet this long: pauses inside speech run
    /// up to about 700 ms (test shows, pauses of 300 ms or more).
    public static let quietMs = 700
    /// Voice is this much louder than the room in a tick (the levels here and in the tests are the
    /// audio file's loudness per 100 ms, read with ffmpeg): a tick averages a word with the pauses
    /// around it, so it sits lower than `Voice.overFloorDb`. A test show's last words, cut
    /// by Escape, sat 13 to 16 dB over its floor.
    public static let overFloorDb = 10.0
    /// The tail ends here whatever the voice does: it bounds the wait before Processing, and the
    /// talk that follows once the show has stopped.
    public static let capMs = 3000

    /// Whether the tail is over, from the mic's loudness in dB at each tick since Escape and the
    /// room's own loudness in the show (`Voice.floor`).
    public static func ended(levelsDb: [Double], floorDb: Double) -> Bool {
        if levelsDb.count * tickMs >= capMs { return true }
        let quietTicks = quietMs / tickMs
        guard levelsDb.count >= quietTicks else { return false }
        return levelsDb.suffix(quietTicks).allSatisfy { $0 < floorDb + overFloorDb }
    }
}
