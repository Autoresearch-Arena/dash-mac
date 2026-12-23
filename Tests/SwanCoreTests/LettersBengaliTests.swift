// Author: Claude Fable 5.2 Low
// Date: 23-December-2026
// PURPOSE: Quick checks that the Bengali letter table respells English in Bengali letters, joins a consonant to the
//          vowel after it, and leaves digits, punctuation and line breaks alone. Reads LettersBengali.swift only.
// SRP/DRY check: Pass - only the Bengali table is checked here; the reader's own checks are in ScriptTests.swift.
import Foundation
import Testing
@testable import SwanCore

/// Byte for byte, because Swift treats differently composed marks as equal.
private func sameBengali(_ one: String, _ other: String) -> Bool { one.utf8.elementsEqual(other.utf8) }

@Test func bengaliLettersBySound() {
    let bengali = LetterTables.bengali
    // Consonant plus vowel is one marked letter; a consonant with no vowel after it carries the hasanta stroke.
    #expect(sameBengali(bengali.respell("Hello Bengali"), "হেল্লো বেন্গালি"))
    // Groups are read whole, capitals change nothing (Bengali has none), and "book" ends on a bare consonant.
    #expect(sameBengali(bengali.respell("Shanti, CHAI, book"), "শান্তি, চৈ, বূক্"))
    // A vowel with no consonant before it is the full vowel letter; digits, punctuation and the line break stay.
    #expect(sameBengali(bengali.respell("go 2 an idea.\n42!"), "গো 2 আন্ ইদেআ.\n42!"))
}
