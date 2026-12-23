// Author: Claude Fable 5.2 Low
// Date: 23-December-2026
// PURPOSE: One quick check that English picks up Vietnamese marks and everything else is left alone.
// SRP/DRY check: Pass - only the Vietnamese table is checked here.
import Testing
@testable import SwanCore

@Test func vietnameseMarksOnEnglish() {
    #expect(LetterTables.vietnamese.respell("Hello World, dad 42!").utf8.elementsEqual("Hệllợ Wợrlđ, đầđ 42!".utf8))
    #expect(LetterTables.vietnamese.respell("EAT").utf8.elementsEqual("ẸẨT".utf8))
}
