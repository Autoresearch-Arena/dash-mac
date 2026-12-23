// Author: Claude Fable 5.2 Low
// Date: 23-December-2026
// PURPOSE: Quick checks that the Greek letter table respells English in Greek letters, handles capitals and
//          letter groups, and leaves digits, punctuation and line breaks alone. Reads LetterTables.greek only.
// SRP/DRY check: Pass - only the Greek table is checked here; the reader's own checks are in ScriptTests.swift.
import Foundation
import Testing
@testable import SwanCore

/// Byte for byte, because Swift treats differently composed accents as equal.
private func sameGreek(_ one: String, _ other: String) -> Bool { one.utf8.elementsEqual(other.utf8) }

@Test func greekLettersBySound() {
    let greek = LetterTables.greek
    // Single letters, with "w" spelled as two Greek letters.
    #expect(sameGreek(greek.respell("Hello world"), "Χελλο ουορλδ"))
    // Groups and capitals: "Th" is one capital, "PS" is one capital, "J" capitalises only its first letter.
    #expect(sameGreek(greek.respell("Theta, PSI, Jazz"), "Θετα, ΨΙ, Τζαζζ"))
    // Digits, punctuation, a line break and a tab pass through unchanged.
    #expect(sameGreek(greek.respell("42!\n\tphoto box."), "42!\n\tφοτο βοξ."))
}
