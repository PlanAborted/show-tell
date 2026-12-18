import Testing
@testable import ShowTellCore

/// The tick on which the tail ends, counted from 1, or nil when it runs on past the last level.
private func endTick(_ levelsDb: [Double], floorDb: Double) -> Int? {
    (1...levelsDb.count).first { Tail.ended(levelsDb: Array(levelsDb.prefix($0)), floorDb: floorDb) }
}

/// The room's own sound after the voice stopped, one value per tick.
private func quiet(_ ticks: Int, floorDb: Double) -> [Double] {
    Array(repeating: floorDb, count: ticks)
}

@Test func theTailWaitsWhileTheVoiceStillSounds() {
    // A test show: its last second per 100 ms, the voice still on when Escape cut it.
    let voice: [Double] = [-66, -63, -34, -32, -31, -30, -39, -32, -44, -32]
    #expect(endTick(voice, floorDb: -53) == nil)
}

@Test func theTailEndsOnceTheVoiceStaysQuiet() {
    // A test show: its last second per 100 ms, the voice last loud on the sixth tick.
    let voice: [Double] = [-36, -35, -26, -50, -37, -33, -56, -65, -67, -51]
    #expect(endTick(voice + quiet(10, floorDb: -52), floorDb: -52) == 6 + Tail.quietMs / Tail.tickMs)
}

@Test func aPauseInsideSpeechDoesNotEndTheTail() {
    // A test show: its last second per 100 ms, a 500 ms pause, then the voice again.
    let voice: [Double] = [-41, -48, -65, -66, -64, -53, -40, -41, -39, -38]
    #expect(endTick(voice, floorDb: -54) == nil)
}

@Test func aTickExactlyAtTheMarginIsVoice() {
    let atMargin = quiet(6, floorDb: -60) + [-60 + Tail.overFloorDb]
    #expect(endTick(atMargin, floorDb: -60) == nil)
}

@Test func aShowEndedQuietWaitsOnlyTheQuietSpan() {
    #expect(endTick(quiet(20, floorDb: -68), floorDb: -68) == Tail.quietMs / Tail.tickMs)
}

@Test func aVoiceThatNeverStopsEndsAtTheCap() {
    // A test show: its last second per 100 ms, played over and over.
    let voice: [Double] = [-69, -69, -54, -41, -50, -48, -44, -46, -64, -68]
    let looped = Array(repeating: voice, count: 5).flatMap { $0 }
    #expect(endTick(looped, floorDb: -68) == Tail.capMs / Tail.tickMs)
}

@Test func theFloorIsTheLevelMostOfAShowStaysOver() {
    let levels = [-65.0, -64, -63, -62, -61, -40, -35, -30, -30, -30, -30]
    #expect(Voice.floor(levelsDb: levels) == -63)
}
