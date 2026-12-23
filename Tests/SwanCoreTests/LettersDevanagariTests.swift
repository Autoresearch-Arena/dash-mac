// Author: Claude Fable 5.2 Low
// Date: 23-December-2026
// PURPOSE: Quick checks that the Devanagari letter table respells English by sound (a vowel after a consonant becomes
//          a mark, a lone consonant is silenced) and leaves digits, punctuation and line breaks alone.
// SRP/DRY check: Pass - only the Devanagari table is checked here; the reader's own checks are in ScriptTests.swift.
import Foundation
import Testing
@testable import SwanCore

/// Byte for byte, because Swift treats differently composed marks as equal.
private func sameDevanagari(_ one: String, _ other: String) -> Bool { one.utf8.elementsEqual(other.utf8) }

@Test func devanagariLettersBySound() {
    let hindi = LetterTables.devanagari
    #expect(sameDevanagari(hindi.respell("Hello world"), "हेल्लो वोर्ल्द्"))
    #expect(sameDevanagari(hindi.respell("Namaste, 42!\nshanti"), "नमस्ते, 42!\nशन्ति"))
    #expect(sameDevanagari(hindi.respell("KHAANAA aur chai"), "खाना और् चै"))
    #expect(sameDevanagari(hindi.respell("42!\n\t-"), "42!\n\t-"))
}
