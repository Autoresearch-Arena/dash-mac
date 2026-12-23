// Author: Claude Fable 5.2 Low
// Date: 23-December-2026
// PURPOSE: Quick checks that the Mongolian letter table respells English by sound in traditional Mongolian letters,
//          treats capitals like small letters (the script has none) and leaves digits, punctuation and line breaks
//          alone. Reads LetterTables.mongolian from LettersMongolian.swift.
// SRP/DRY check: Pass - only the Mongolian table is checked here; the reader's own rules are checked in ScriptTests.
import Foundation
import Testing
@testable import SwanCore

/// Byte for byte, because Swift treats differently composed text as equal.
private func sameMongolian(_ one: String, _ other: String) -> Bool { one.utf8.elementsEqual(other.utf8) }

@Test func mongolianLettersBySound() {
    let mongolian = LetterTables.mongolian
    #expect(sameMongolian(mongolian.respell("Hello world"), "ᠾᠡᠯᠯᠣ ᠸᠣᠷᠯᠳ"))
    // Groups win over single letters ("sh", "ng", "kh", "ch"), and capitals change nothing.
    #expect(sameMongolian(mongolian.respell("Shanghai khan, CHAT"), "ᠱᠠᠩᠾᠠᠢ ᠬᠠᠨ, ᠴᠠᠲ"))
    // Digits, punctuation, a tab and a line break pass through untouched.
    #expect(sameMongolian(mongolian.respell("42!\n\tbox?"), "42!\n\tᠪᠣᠺᠰ?"))
}
