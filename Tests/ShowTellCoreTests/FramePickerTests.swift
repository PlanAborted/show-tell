import Testing
@testable import ShowTellCore

private func said(_ text: String, endingAt endMs: Int) -> Word {
    Word(startMs: endMs - 200, endMs: endMs, text: text)
}

private func cues(_ frames: [PickedFrame]) -> [PickedFrame] { frames.filter { $0.why == .cue } }

@Test func aShowWithNoCueAndNoClickGetsItsFirstAndLastFrames() {
    let frames = FramePicker.pick(heard: [[said("move", endingAt: 4000)]], bursts: [], clicksMs: [], durationMs: 10000)
    #expect(frames == [PickedFrame(atMs: 0, why: .first), PickedFrame(atMs: 10000, why: .last)])
}

@Test func eachCueWordTakesAFrameWhenItEndsNamingTheWord() {
    let frames = FramePicker.pick(heard: [[said("This,", endingAt: 4000), said("ça.", endingAt: 8000)]], bursts: [], clicksMs: [], durationMs: 20000)
    #expect(cues(frames) == [PickedFrame(atMs: 4000, why: .cue, word: "This,"), PickedFrame(atMs: 8000, why: .cue, word: "ça.")])
}

@Test func cuesSaidFastEachKeepTheirFrame() {
    // A test show: "this, that. And this. And this, and this."
    let words = [said("this,", endingAt: 9321), said("that.", endingAt: 10101), said("this.", endingAt: 12741),
                 said("this,", endingAt: 15321), said("this.", endingAt: 15621)]
    let frames = FramePicker.pick(heard: [words], bursts: [], clicksMs: [], durationMs: 16585)
    #expect(cues(frames).map(\.atMs) == [9321, 10101, 12741, 15321, 15621])
}

@Test func aLongShowKeepsEveryCue() {
    let words = stride(from: 10000, through: 290000, by: 10000).map { said("this", endingAt: $0) }
    let frames = FramePicker.pick(heard: [words], bursts: [], clicksMs: [], durationMs: 300000)
    #expect(cues(frames).count == words.count)
}

@Test func aCueNearTheEndTakesNoFramePastTheVideo() {
    let frames = FramePicker.pick(heard: [[Word(startMs: 9900, endMs: 10200, text: "here")]], bursts: [], clicksMs: [], durationMs: 10000)
    #expect(cues(frames).map(\.atMs) == [10000])
}

@Test func aClickTakesAFrameJustAfterIt() {
    let frames = FramePicker.pick(heard: [[]], bursts: [], clicksMs: [5000], durationMs: 20000)
    #expect(frames.filter { $0.why == .click } == [PickedFrame(atMs: 5300, why: .click)])
}

@Test func clicksAndBookendsCloseToACueOrToEachOtherDrop() {
    let frames = FramePicker.pick(heard: [[said("look", endingAt: 1200)]], bursts: [], clicksMs: [6700, 7700, 13000], durationMs: 14000)
    #expect(frames == [
        PickedFrame(atMs: 1200, why: .cue, word: "look"),
        PickedFrame(atMs: 7000, why: .click),
        PickedFrame(atMs: 13300, why: .click),
    ])
}

@Test func clicksFillOnlyTheRoomTheCuesLeaveSpreadOverTheShow() {
    let words = stride(from: 10000, through: 50000, by: 10000).map { said("here", endingAt: $0) }
    let clicks = Array(stride(from: 100000, through: 190000, by: 10000))
    let frames = FramePicker.pick(heard: [words], bursts: [], clicksMs: clicks, durationMs: 200000)
    #expect(frames.count == FramePicker.maxFrames)
    let kept = frames.filter { $0.why == .click }.map(\.atMs)
    #expect(kept.count == 1)
    #expect(cues(frames).count == words.count)
}

@Test func manyClicksSpreadOverTheShow() {
    let clicks = Array(stride(from: 10000, through: 280000, by: 10000))
    let frames = FramePicker.pick(heard: [[]], bursts: [], clicksMs: clicks, durationMs: 300000)
    let kept = frames.filter { $0.why == .click }.map(\.atMs)
    #expect(frames.count == FramePicker.maxFrames)
    #expect(kept.last! > 200000)
}

@Test func aCueInEitherLanguageKeepsItsFrame() {
    // A test show: French won the stretch and wrote "this" as "10"; English heard "this".
    let french = [Word(startMs: 6253, endMs: 6553, text: "10"), Word(startMs: 8413, endMs: 9613, text: "ça")]
    let english = [Word(startMs: 6200, endMs: 6600, text: "This,")]
    let frames = FramePicker.pick(heard: [french, english], bursts: [], clicksMs: [], durationMs: 15000)
    #expect(cues(frames).map(\.word) == ["This,", "ça"])
}

@Test func aCueBothLanguagesHeardTakesOneFrame() {
    let french = [Word(startMs: 9000, endMs: 9500, text: "là")]
    let english = [Word(startMs: 9100, endMs: 9450, text: "there")]
    let frames = FramePicker.pick(heard: [french, english], bursts: [], clicksMs: [], durationMs: 15000)
    #expect(cues(frames).count == 1)
}

@Test func cuesOfTwoLanguagesThatEndApartAreTwoWords() {
    // A test show: English heard "that," end at 10547; French stretched "ça" over 10007 to 10967.
    let english = [Word(startMs: 10200, endMs: 10547, text: "that,")]
    let french = [Word(startMs: 10007, endMs: 10967, text: "ça")]
    let frames = FramePicker.pick(heard: [french, english], bursts: [], clicksMs: [], durationMs: 15000)
    #expect(cues(frames).map(\.word) == ["that,", "ça"])
}

@Test func cuesOfOneLanguageCloseTogetherAreAllKept() {
    let frames = FramePicker.pick(heard: [[said("this", endingAt: 5000), said("that", endingAt: 5150)]], bursts: [], clicksMs: [], durationMs: 15000)
    #expect(cues(frames).count == 2)
}

@Test func theseThoseAndHyphenatedFrenchPointToo() {
    let words = [said("these", endingAt: 2000), said("celui-là", endingAt: 4000), said("là-bas", endingAt: 6000)]
    let frames = FramePicker.pick(heard: [words], bursts: [], clicksMs: [], durationMs: 10000)
    #expect(frames.filter { $0.why == .cue }.count == 3)
}
