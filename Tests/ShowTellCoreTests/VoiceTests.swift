import Testing
@testable import ShowTellCore

/// Loudness in 20 ms windows: the room at -65 dB, and voice at -35 dB over each span given in ms.
private func levels(durationMs: Int, voice: [(Int, Int)]) -> [Double] {
    (0..<durationMs / Voice.windowMs).map { index in
        let at = index * Voice.windowMs
        return voice.contains { at >= $0.0 && at < $0.1 } ? -35 : -65
    }
}

@Test func voiceBetweenPausesIsABurst() {
    let bursts = Voice.bursts(levelsDb: levels(durationMs: 5000, voice: [(1000, 1400), (3000, 3300)]))
    #expect(bursts == [Burst(startMs: 1000, endMs: 1400), Burst(startMs: 3000, endMs: 3300)])
}

@Test func aShortStopInsideAWordKeepsOneBurstAndABreathIsNone() {
    let bursts = Voice.bursts(levelsDb: levels(durationMs: 5000, voice: [(1000, 1200), (1300, 1500), (3000, 3040)]))
    #expect(bursts == [Burst(startMs: 1000, endMs: 1500)])
}

@Test func aWordIsSaidWhenTheVoiceOfItsLastBurstBegins() {
    // Test 4 of a test show: the transcriber gave "that" 7800 to 10560; the voice ran 9620 to 9980.
    let bursts = [Burst(startMs: 7380, endMs: 7980), Burst(startMs: 9620, endMs: 9980), Burst(startMs: 11780, endMs: 12180)]
    #expect(Voice.moment(of: Word(startMs: 7800, endMs: 10560, text: "that,"), in: bursts) == 9620)
    #expect(Voice.moment(of: Word(startMs: 20000, endMs: 20300, text: "this"), in: bursts) == 20300)
}

@Test func aCueTakesItsFrameWhenItsVoiceBegins() {
    let frames = FramePicker.pick(heard: [[Word(startMs: 7800, endMs: 10560, text: "that,")]],
                                  bursts: [Burst(startMs: 9620, endMs: 9980)], pointer: [], clicksMs: [], durationMs: 17000)
    #expect(frames.filter { $0.why == .cue } == [PickedFrame(atMs: 9620, why: .cue, word: "that,")])
}

@Test func oneWordBothLanguagesHeardOnOneBurstIsOneCue() {
    let bursts = [Burst(startMs: 9620, endMs: 9980)]
    let english = [Word(startMs: 7800, endMs: 10560, text: "that,")]
    let french = [Word(startMs: 8040, endMs: 10140, text: "ça")]
    let frames = FramePicker.pick(heard: [english, french], bursts: bursts, pointer: [], clicksMs: [], durationMs: 17000)
    #expect(frames.filter { $0.why == .cue }.map(\.word) == ["that,"])
}

@Test func aWordWhoseVoiceRunsPastItsEndTakesTheBurstItOverlapsMost() {
    // Test 5 of a test show: "this" 11760 to 12840 against voice 12340 to 13220, and "that" 12840 to 14460.
    let bursts = [Burst(startMs: 12340, endMs: 13220), Burst(startMs: 13800, endMs: 14220)]
    #expect(Voice.moment(of: Word(startMs: 11760, endMs: 12840, text: "this,"), in: bursts) == 12340)
    #expect(Voice.moment(of: Word(startMs: 12840, endMs: 14460, text: "that,"), in: bursts) == 13800)
}

@Test func pointingWordsSaidInOneBreathEachKeepTheirMoment() {
    // "move this here" in one burst of voice: each pointing word keeps its own start inside it.
    let burst = [Burst(startMs: 5000, endMs: 6400)]
    let heard = [[Word(startMs: 5000, endMs: 5300, text: "move"), Word(startMs: 5300, endMs: 5700, text: "this"), Word(startMs: 5900, endMs: 6300, text: "here")]]
    let frames = FramePicker.pick(heard: heard, bursts: burst, pointer: [], clicksMs: [], durationMs: 10000)
    #expect(frames.filter { $0.why == .cue }.map(\.atMs) == [5300, 5900])
}
