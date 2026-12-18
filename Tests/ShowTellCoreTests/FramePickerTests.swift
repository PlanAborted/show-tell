import CoreGraphics
import Testing
@testable import ShowTellCore

private func said(_ text: String, endingAt endMs: Int) -> Word {
    Word(startMs: endMs - 200, endMs: endMs, text: text)
}

private func cues(_ frames: [PickedFrame]) -> [PickedFrame] { frames.filter { $0.why == .cue } }

@Test func aShowWithNoCueAndNoClickGetsItsFirstAndLastFrames() {
    let frames = FramePicker.pick(heard: [[said("move", endingAt: 4000)]], bursts: [], pointer: [], clicksMs: [], durationMs: 10000)
    #expect(frames == [PickedFrame(atMs: 0, why: .first), PickedFrame(atMs: 10000, why: .last)])
}

@Test func eachCueWordTakesAFrameWhenItEndsNamingTheWord() {
    let frames = FramePicker.pick(heard: [[said("This,", endingAt: 4000), said("ça.", endingAt: 8000)]], bursts: [], pointer: [], clicksMs: [], durationMs: 20000)
    #expect(cues(frames) == [PickedFrame(atMs: 4000, why: .cue, word: "This,"), PickedFrame(atMs: 8000, why: .cue, word: "ça.")])
}

@Test func cuesSaidFastEachKeepTheirFrame() {
    // A test show: "this, that. And this. And this, and this."
    let words = [said("this,", endingAt: 9321), said("that.", endingAt: 10101), said("this.", endingAt: 12741),
                 said("this,", endingAt: 15321), said("this.", endingAt: 15621)]
    let frames = FramePicker.pick(heard: [words], bursts: [], pointer: [], clicksMs: [], durationMs: 16585)
    #expect(cues(frames).map(\.atMs) == [9321, 10101, 12741, 15321, 15621])
}

@Test func aLongShowKeepsEveryCue() {
    let words = stride(from: 10000, through: 290000, by: 10000).map { said("this", endingAt: $0) }
    let frames = FramePicker.pick(heard: [words], bursts: [], pointer: [], clicksMs: [], durationMs: 300000)
    #expect(cues(frames).count == words.count)
}

@Test func aCueNearTheEndTakesNoFramePastTheVideo() {
    let frames = FramePicker.pick(heard: [[Word(startMs: 9900, endMs: 10200, text: "here")]], bursts: [], pointer: [], clicksMs: [], durationMs: 10000)
    #expect(cues(frames).map(\.atMs) == [10000])
}

@Test func aClickTakesAFrameJustAfterIt() {
    let frames = FramePicker.pick(heard: [[]], bursts: [], pointer: [], clicksMs: [5000], durationMs: 20000)
    #expect(frames.filter { $0.why == .click } == [PickedFrame(atMs: 5300, why: .click)])
}

@Test func clicksAndBookendsCloseToACueOrToEachOtherDrop() {
    let frames = FramePicker.pick(heard: [[said("look", endingAt: 1200)]], bursts: [], pointer: [], clicksMs: [6700, 7700, 13000], durationMs: 14000)
    #expect(frames == [
        PickedFrame(atMs: 1200, why: .cue, word: "look"),
        PickedFrame(atMs: 7000, why: .click),
        PickedFrame(atMs: 13300, why: .click),
    ])
}

@Test func clicksFillOnlyTheRoomTheCuesLeaveSpreadOverTheShow() {
    let words = stride(from: 10000, through: 50000, by: 10000).map { said("here", endingAt: $0) }
    let clicks = Array(stride(from: 100000, through: 190000, by: 10000))
    let frames = FramePicker.pick(heard: [words], bursts: [], pointer: [], clicksMs: clicks, durationMs: 200000)
    #expect(frames.count == FramePicker.maxFrames)
    let kept = frames.filter { $0.why == .click }.map(\.atMs)
    #expect(kept.count == 1)
    #expect(cues(frames).count == words.count)
}

@Test func manyClicksSpreadOverTheShow() {
    let clicks = Array(stride(from: 10000, through: 280000, by: 10000))
    let frames = FramePicker.pick(heard: [[]], bursts: [], pointer: [], clicksMs: clicks, durationMs: 300000)
    let kept = frames.filter { $0.why == .click }.map(\.atMs)
    #expect(frames.count == FramePicker.maxFrames)
    #expect(kept.last! > 200000)
}

@Test func aCueInEitherLanguageKeepsItsFrame() {
    // A test show: French won the stretch and wrote "this" as "10"; English heard "this".
    let french = [Word(startMs: 6253, endMs: 6553, text: "10"), Word(startMs: 8413, endMs: 9613, text: "ça")]
    let english = [Word(startMs: 6200, endMs: 6600, text: "This,")]
    let frames = FramePicker.pick(heard: [french, english], bursts: [], pointer: [], clicksMs: [], durationMs: 15000)
    #expect(cues(frames).map(\.word) == ["This,", "ça"])
}

@Test func aCueBothLanguagesHeardTakesOneFrame() {
    let french = [Word(startMs: 9000, endMs: 9500, text: "là")]
    let english = [Word(startMs: 9100, endMs: 9450, text: "there")]
    let frames = FramePicker.pick(heard: [french, english], bursts: [], pointer: [], clicksMs: [], durationMs: 15000)
    #expect(cues(frames).count == 1)
}

@Test func cuesOfTwoLanguagesThatEndApartAreTwoWords() {
    // A test show: English heard "that," end at 10547; French stretched "ça" over 10007 to 10967.
    let english = [Word(startMs: 10200, endMs: 10547, text: "that,")]
    let french = [Word(startMs: 10007, endMs: 10967, text: "ça")]
    let frames = FramePicker.pick(heard: [french, english], bursts: [], pointer: [], clicksMs: [], durationMs: 15000)
    #expect(cues(frames).map(\.word) == ["that,", "ça"])
}

@Test func cuesOfOneLanguageCloseTogetherAreAllKept() {
    let frames = FramePicker.pick(heard: [[said("this", endingAt: 5000), said("that", endingAt: 5150)]], bursts: [], pointer: [], clicksMs: [], durationMs: 15000)
    #expect(cues(frames).count == 2)
}

@Test func theseThoseAndHyphenatedFrenchPointToo() {
    let words = [said("these", endingAt: 2000), said("celui-là", endingAt: 4000), said("là-bas", endingAt: 6000)]
    let frames = FramePicker.pick(heard: [words], bursts: [], pointer: [], clicksMs: [], durationMs: 10000)
    #expect(frames.filter { $0.why == .cue }.count == 3)
}

@Test func frenchDemonstrativesPointAndCeDoesNot() {
    // A test show: "à ce que ... je dise ces deux boutons, j'ai pas à dire ça et
    // ça, mais que ... tu comprennes ces deux boutons."
    let words = [Word(startMs: 5562, endMs: 5682, text: "ce"), Word(startMs: 7242, endMs: 7782, text: "ces"),
                 Word(startMs: 11082, endMs: 12522, text: "ça"), Word(startMs: 12822, endMs: 13662, text: "ça,"),
                 Word(startMs: 15882, endMs: 16302, text: "ces")]
    let frames = FramePicker.pick(heard: [words], bursts: [], pointer: [], clicksMs: [], durationMs: 18193)
    #expect(cues(frames).map(\.word) == ["ces", "ça", "ça,", "ces"])
}

@Test func cetteAndCetPointButEstCeAndCestDoNot() {
    let words = [said("Est-ce", endingAt: 2000), said("c'est", endingAt: 4000), said("cette", endingAt: 6000), said("cet", endingAt: 8000)]
    let frames = FramePicker.pick(heard: [words], bursts: [], pointer: [], clicksMs: [], durationMs: 10000)
    #expect(cues(frames).map(\.word) == ["cette", "cet"])
}

/// A test show: "c'est deux boutons" while the pointer went between a
/// switch and a bell icon, a silence in which it rested on the bell and then left for a
/// header, then "ici". Words and voice from the show; the pointer read from its video.
private let pointedThenMoved = (
    words: [Word(startMs: 2993, endMs: 3353, text: "c'est"), Word(startMs: 3353, endMs: 3473, text: "deux"),
            Word(startMs: 3473, endMs: 3893, text: "boutons"), Word(startMs: 3893, endMs: 6173, text: "ici"),
            Word(startMs: 7913, endMs: 7973, text: "ou")],
    bursts: [Burst(startMs: 1773, endMs: 3873), Burst(startMs: 5073, endMs: 6173), Burst(startMs: 7833, endMs: 8173)],
    pointer: track([(1400, 270, 98), (2100, 254, 98), (2200, 238, 98), (2700, 254, 98), (2800, 270, 98), (3300, 254, 98),
                    (3400, 238, 98), (3900, 260, 92), (4000, 268, 96), (4100, 271, 97), (4200, 272, 97), (4400, 292, 91),
                    (4500, 364, 53), (4600, 372, 44)], until: 6200)
)

/// A sample every 100 ms, each held at its place until the next one's time.
private func track(_ places: [(atMs: Int, x: CGFloat, y: CGFloat)], until endMs: Int) -> [PointerSample] {
    stride(from: places[0].atMs, through: endMs, by: 100).map { atMs in
        let place = places.last { $0.atMs <= atMs }!
        return PointerSample(atMs: atMs, point: CGPoint(x: place.x, y: place.y))
    }
}

private let bell = 265.0...281.0

@Test func aCueSaidAfterTheMoveAlsoShowsWhereThePointerRestedBeforeIt() {
    let show = pointedThenMoved
    let frames = cues(FramePicker.pick(heard: [show.words], bursts: show.bursts, pointer: show.pointer, clicksMs: [], durationMs: 27118))
    #expect(frames == [PickedFrame(atMs: 4000, why: .cue, word: "ici"), PickedFrame(atMs: 5073, why: .cue, word: "ici")])
    #expect(bell.contains(Pointer.nearest(show.pointer, to: frames[0].atMs)!.point.x))
}

@Test func aCueWhosePointerStayedOnOneTargetInTheSilenceGetsOneFrame() {
    let show = pointedThenMoved
    let still = show.pointer.map { PointerSample(atMs: $0.atMs, point: CGPoint(x: 372, y: 44)) }
    let frames = FramePicker.pick(heard: [show.words], bursts: show.bursts, pointer: still, clicksMs: [], durationMs: 27118)
    #expect(cues(frames).map(\.atMs) == [5073])
}

@Test func aCueVoicedWithNoSilenceBeforeItGetsOneFrame() {
    let show = pointedThenMoved
    let rightAway = [Burst(startMs: 1773, endMs: 6173)]
    let frames = FramePicker.pick(heard: [show.words], bursts: rightAway, pointer: show.pointer, clicksMs: [], durationMs: 27118)
    #expect(cues(frames).map(\.atMs) == [3893])
}

@Test func aPointerThatNeverRestsInTheSilenceIsShownWhereTheSilenceBegan() {
    let show = pointedThenMoved
    let moving = stride(from: 3800, through: 5200, by: 100).map { PointerSample(atMs: $0, point: CGPoint(x: CGFloat($0 - 3800) / 4, y: 98)) }
    let frames = FramePicker.pick(heard: [show.words], bursts: show.bursts, pointer: moving, clicksMs: [], durationMs: 27118)
    #expect(cues(frames).map(\.atMs) == [3900, 5073])
}

@Test func bothLanguagesHearingTheCueGiveItsFrameBeforeTheSilenceOnce() {
    let show = pointedThenMoved
    let frames = FramePicker.pick(heard: [show.words, show.words], bursts: show.bursts, pointer: show.pointer, clicksMs: [], durationMs: 27118)
    #expect(cues(frames).map(\.atMs) == [4000, 5073])
}

@Test func aFrameBeforeTheSilenceDropsWhenAnotherCuesFrameShowsThatMoment() {
    let show = pointedThenMoved
    let words = show.words.map { $0.text == "deux" ? Word(startMs: $0.startMs, endMs: $0.endMs, text: "ça") : $0 }
    let frames = FramePicker.pick(heard: [words], bursts: show.bursts, pointer: show.pointer, clicksMs: [], durationMs: 27118)
    #expect(cues(frames).map(\.atMs) == [3353, 5073])
}

@Test func aCueVoicedAfterAPauseTooShortToBeASilenceGetsOneFrame() {
    let show = pointedThenMoved
    let quickly = [Burst(startMs: 1773, endMs: 3873), Burst(startMs: 3993, endMs: 6173)]
    let moved = track([(3800, 268, 96), (4000, 372, 44)], until: 6200)
    let frames = FramePicker.pick(heard: [show.words], bursts: quickly, pointer: moved, clicksMs: [], durationMs: 27118)
    #expect(cues(frames).map(\.atMs) == [3993])
}

@Test func aPointerOffTheScreenWhenTheCueIsVoicedStillShowsWhereItRested() {
    let show = pointedThenMoved
    let leftTheScreen = show.pointer.filter { $0.atMs <= 4400 }
    let frames = FramePicker.pick(heard: [show.words], bursts: show.bursts, pointer: leftTheScreen, clicksMs: [], durationMs: 27118)
    #expect(cues(frames).map(\.atMs) == [4000, 5073])
}

@Test func aCueNoVoiceWasMeasuredForGetsOneFrame() {
    let show = pointedThenMoved
    let frames = FramePicker.pick(heard: [show.words], bursts: [], pointer: show.pointer, clicksMs: [], durationMs: 27118)
    #expect(cues(frames).map(\.atMs) == [6173])
}
