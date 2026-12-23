// Author: Claude Fable 5.2 Low
// Date: 23-December-2026
// PURPOSE: Quick checks that a letter table respells English in another script's letters and leaves the rest alone.
// SRP/DRY check: Pass - only the letter tables and the scripts list are checked here.
import Foundation
import Testing
@testable import SwanCore

/// Byte for byte, because Swift treats differently composed accents as equal.
private func same(_ one: String, _ other: String) -> Bool { one.utf8.elementsEqual(other.utf8) }

@Test func russianLettersBySound() {
    let russian = LetterTables.cyrillic
    #expect(same(russian.respell("Hello world"), "Хелло ворлд"))
    #expect(same(russian.respell("Shchi, CHAT, Jazz"), "Щи, ЧАТ, Джазз"))
    #expect(same(russian.respell("thank you"), "танк ёу"))
}

@Test func whatHasNoLetterStays() {
    #expect(same(LetterTables.cyrillic.respell("42!\n\tуже 🙂"), "42!\n\tуже 🙂"))
    #expect(same(LetterTables.cyrillic.respell(""), ""))
}

@Test func scriptsUseTheirTable() throws {
    let cyrillic = try #require(Scripts.script("Cyrl"))
    #expect(cyrillic.respells && same(Scripts.respell("Moscow", in: cyrillic), "Москов"))
}
