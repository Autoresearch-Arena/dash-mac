// Author: Claude Fable 5.2 Low
// Date: 23-December-2026
// PURPOSE: English written with Vietnamese marks, as a kind of leet speak: every vowel gets a stacked mark and d gets
//          its bar, so the text still reads as English at a glance. Not Vietnamese spelling, and not meant to be.
// SRP/DRY check: Pass - the reader and the list of tables are LetterTables.swift.
import Foundation

extension LetterTables {
    /// Vietnamese marks only exist for vowels and d, so the other consonants stay as they are. Doubled vowels get
    /// a different pair of marks, for variety.
    public static let vietnamese = LetterTable(id: "Viet", [
        "a": "ầ", "e": "ệ", "i": "ỉ", "o": "ợ", "u": "ữ", "y": "ỹ", "d": "đ",
        "aa": "ắẫ", "ee": "ếể", "oo": "ốỡ", "ou": "ỗử", "ea": "ẹẩ", "ai": "ặĩ", "io": "ịờ",
    ])
}
