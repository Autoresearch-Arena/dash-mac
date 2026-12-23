// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: Checks the choosing behind the Mix screen: words are found where they are, the slider only adds, and what was
//          set by hand stays with its word.
// SRP/DRY check: Pass - choosing only. What a look makes of a word is checked with the scripts and the engine.
import Foundation
import Testing
@testable import SwanCore

private let a = Look([ChainStep("a")]), b = Look([ChainStep("b")])
private let message = "Hi Sam 👩‍💻,\r\nyour cafe\u{301} calendar — the one at https://example.com/a?b=c — didn't sync.\n\n"
    + "Mail sam.porter@example.com or {{support_name}} & <b class=\"big\">tell</b> us&nbsp;why. 東京で会いましょう 🎉"

private func mix(_ looks: [Look], _ amount: Double) -> Mix {
    var mix = Mix()
    (mix.looks, mix.amount) = (looks, amount)
    return mix
}

@Test func wordsAndWhatIsBetweenThemGiveTheExactMessage() {
    let whole = message as NSString
    var again = "", done = 0
    for word in Mixer.words(in: message) {
        again += whole.substring(with: NSRange(location: done, length: word.range.location - done)) + word.text
        done = NSMaxRange(word.range)
    }
    #expect((again + whole.substring(from: done)).utf8.elementsEqual(message.utf8))
}

@Test func addressesMarkersAndTagsAreKept() {
    let words = Mixer.words(in: message)
    let free = words.filter { !$0.isKept }.map(\.text)
    #expect(free.starts(with: ["Hi", "Sam", "your", "cafe\u{301}", "calendar", "the", "one", "at", "didn't", "sync", "Mail", "or", "tell", "us", "why"]))
    let looks = Mixer.looks(for: words, byHand: [:], mix: mix([a], 1), shuffle: 0)
    #expect(words.indices.allSatisfy { (looks[$0] == nil) == words[$0].isKept })
}

@Test func raisingTheAmountOnlyAdds() {
    let words = Mixer.words(in: message), free = words.count { !$0.isKept }
    var last: [Int: Look] = [:]
    for step in 0...20 {
        let amount = Double(step) / 20
        let looks = Mixer.looks(for: words, byHand: [:], mix: mix([a, b], amount), shuffle: 3)
        #expect(last.allSatisfy { looks[$0.key] == $0.value })
        #expect(looks.count == (free * step + 19) / 20)
        last = looks
    }
}

/// The numbers are written down here because they must be the same after a restart, which one run cannot show.
@Test func theSameWordsAreAlwaysChosen() {
    let words = Mixer.words(in: "one two three four five six seven eight nine ten")
    func chosen(_ shuffle: Int) -> [Int] { Mixer.looks(for: words, byHand: [:], mix: mix([a], 0.4), shuffle: shuffle).keys.sorted() }
    #expect(chosen(0) == [3, 4, 5, 9])
    #expect(chosen(0) != chosen(1))
}

@Test func wordsSetByHandStayWhileTypingAtTheEnd() {
    let old = Mixer.words(in: "please check the calendar"), new = Mixer.words(in: "please check the calendar again today")
    let byHand = Mixer.carry([1: .plain, 3: b], from: old, to: new)
    #expect(byHand == [1: .plain, 3: b])
    let looks = Mixer.looks(for: new, byHand: byHand, mix: mix([a], 1), shuffle: 0)
    #expect(looks == [0: a, 1: .plain, 2: a, 3: b, 4: a, 5: a])
}

@Test func settingOneWordLeavesTheOthersAlone() {
    let words = Mixer.words(in: message), mix = mix([a, b], 0.4)
    let before = Mixer.looks(for: words, byHand: [:], mix: mix, shuffle: 0)
    for word in words.indices {
        let after = Mixer.looks(for: words, byHand: [word: .plain], mix: mix, shuffle: 0)
        #expect(after.filter { $0.key != word } == before.filter { $0.key != word })
    }
}

@Test func neighboursJoin() {
    let text = "one, two three\nfour {{five}} six"
    let words = Mixer.words(in: text)
    let looks = [0: a, 1: a, 2: b, 3: b, 5: b]
    #expect(Mixer.runs(in: text, words: words, looks: looks, joins: true).map(\.text) == ["one, two", "three", "four", "six"])
    #expect(Mixer.runs(in: text, words: words, looks: looks, joins: false).map(\.text) == ["one", "two", "three", "four", "six"])
    #expect(Mixer.runs(in: text, words: words, looks: [0: .plain, 1: a], joins: true).map(\.words) == [1...1])
}

@Test func whatWasSetByHandMovesWithItsWord() {
    let old = Mixer.words(in: "please chekc the calendar for me")
    func carried(_ text: String) -> [Int: Look] { Mixer.carry([1: a, 3: b], from: old, to: Mixer.words(in: text)) }
    #expect(carried("oh please chekc the calendar for me") == [2: a, 4: b])
    #expect(carried("please check the calendar for me") == [1: a, 3: b])
    #expect(carried("so please check the big calendar for us") == [2: a, 5: b])
    #expect(carried("please the calendar for me") == [2: b])
    #expect(carried("please go and see the calendar for me") == [5: b])
    #expect(carried("") == [:])
}
