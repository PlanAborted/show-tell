import Testing
@testable import ShowTellCore

/// A segment of `count` words from `startMs`, 300 ms each, all at one confidence.
private func heard(_ locale: String, _ text: String, from startMs: Int, words count: Int, confidence: Double) -> Segment {
    let words = (0..<count).map { Word(startMs: startMs + $0 * 300, endMs: startMs + ($0 + 1) * 300, text: "w\($0)") }
    return Segment(locale: locale, text: text, words: words, confidences: Array(repeating: confidence, count: count))
}

@Test func speechInFrenchKeepsTheFrenchTranscript() {
    let english = heard("en-CA", "Test on, do", from: 6900, words: 6, confidence: 0.39)
    let french = heard("fr-CA", "Test 1,2", from: 6960, words: 4, confidence: 0.71)
    #expect(Bilingual.pick([english, french]) == [french])
}

@Test func aShowThatMixesLanguagesKeepsEachStretchInItsOwn() {
    let firstEnglish = heard("en-CA", "Look at this", from: 1000, words: 3, confidence: 0.9)
    let firstFrench = heard("fr-CA", "Lou cat is", from: 1100, words: 2, confidence: 0.5)
    let thenEnglish = heard("en-CA", "Move on", from: 5000, words: 3, confidence: 0.4)
    let thenFrench = heard("fr-CA", "Bouge ça", from: 5100, words: 2, confidence: 0.8)
    #expect(Bilingual.pick([firstEnglish, thenEnglish, firstFrench, thenFrench]) == [firstEnglish, thenFrench])
}

@Test func segmentsThatOverlapAreOneStretch() {
    let english = [heard("en-CA", "a", from: 1000, words: 3, confidence: 0.6), heard("en-CA", "b", from: 2100, words: 3, confidence: 0.6)]
    let french = heard("fr-CA", "c", from: 1500, words: 3, confidence: 0.7)
    #expect(Bilingual.pick(english + [french]) == [french])
}

@Test func aStretchOnlyOneLanguageHeardKeepsIt() {
    let english = heard("en-CA", "Then move that button", from: 5100, words: 4, confidence: 0.3)
    let french = heard("fr-CA", "Test", from: 1800, words: 2, confidence: 0.9)
    #expect(Bilingual.pick([english, french]) == [french, english])
}
