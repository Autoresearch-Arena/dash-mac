// Author: Claude Fable 5.2 Low
// Date: 23-December-2026
// PURPOSE: Quick checks that the Georgian letter table respells English in Georgian letters, takes the letter
//          groups before the single letters, and leaves digits, punctuation and line breaks alone.
//          The English here is lower case on purpose: Georgian has no capitals, and what the shared reader does
//          with an English capital is its own business, checked (if at all) beside the reader.
// SRP/DRY check: Pass - only the Georgian table is checked here; the reader's own checks are ScriptTests.swift.
import Foundation
import Testing
@testable import SwanCore

/// Byte for byte, because Swift treats differently composed text as equal.
private func sameGeorgian(_ one: String, _ other: String) -> Bool { one.utf8.elementsEqual(other.utf8) }

@Test func georgianLettersBySound() {
    let georgian = LetterTables.georgian
    #expect(sameGeorgian(georgian.respell("hello world"), "ჰელლო ვორლდ"))
    // One Georgian letter for each group: kh, ch, gh, dz, ts, zh, sh.
    #expect(sameGeorgian(georgian.respell("khachapuri, ghvino, dzveli, tsa, zhurnali, shen"),
                         "ხაჩაპური, ღვინო, ძველი, ცა, ჟურნალი, შენ"))
    // Digits, punctuation, a line break and letters already Georgian pass through untouched.
    #expect(sameGeorgian(georgian.respell("the quick 5 foxes.\nok? 42! ქართული"), "თე კვიკ 5 ფოქსეს.\nოკ? 42! ქართული"))
    #expect(LetterTables.georgian.respell("Hello").utf8.elementsEqual(LetterTables.georgian.respell("hello").utf8))
}
