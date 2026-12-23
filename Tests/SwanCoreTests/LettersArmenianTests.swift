// Author: Claude Fable 5.2 Low
// Date: 23-December-2026
// PURPOSE: Quick checks that the Armenian letter table respells English in Armenian letters, keeps capitals, and
//          leaves digits, punctuation and line breaks alone. Expected strings were worked out by hand from the table.
// SRP/DRY check: Pass - only the Armenian table is checked here; the reader's own checks are in ScriptTests.swift.
import Foundation
import Testing
@testable import SwanCore

/// Byte for byte, because Swift treats differently composed letters as equal.
private func sameArmenian(_ one: String, _ other: String) -> Bool { one.utf8.elementsEqual(other.utf8) }

@Test func armenianLettersBySound() {
    let armenian = LetterTables.armenian
    #expect(sameArmenian(armenian.respell("Hello world"), "Հելլո վորլդ"))
    // "Sh" gives one capital, "CH" in a word of capitals gives a capital, "Zh" then "u" gives a capital and "ու".
    #expect(sameArmenian(armenian.respell("Shat, CHESS, Zhu"), "Շատ, ՉԵՍՍ, Ժու"))
    // A capital "U" becomes "Ու", not "ՈՒ"; digits, punctuation and the line break pass through unchanged.
    #expect(sameArmenian(armenian.respell("Utah 42!\nthe tsar"), "Ուտահ 42!\nթե ծար"))
}
