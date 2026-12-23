//
//  Lifted Predicates.swift
//  Plunge
//
//  The tests of one char, applied to every char of a string (2026-12-18).
//
//  `.charIsDigit`, `.charIsLetter`, `.charIsWhitespace`, `.charIsUpper` and
//  `.charIsLower` each ask one question of one char. Each has a lifted form that
//  asks it of every char of a string and gives the answers as a vector of bools,
//  one a char:
//
//      "a1 b22" .stringIsDigitEach    →  [false, true, false, false, true, true]
//
//  That vector is a mask: which chars belong to the class. A lifted form reads
//  and leaves its string, as its scalar leaves its char, and asks the question
//  exactly as its scalar does: the two share one function (`CharClass`), and
//  `Lifted Predicate Tests` checks every pair char by char.
//
//  Their names end in `Each`, as the comparisons that give a vector of bools do:
//  a bare `.stringIsDigit` would read as a test of the whole string.
//

import Foundation

/// **The classes a char can be tested for**, each written once for the scalar
/// instruction and its lifted form.
nonisolated enum CharClass {
    /// Stands for a whole number, in any script.
    static let isDigit: @Sendable (Character) -> Bool = { $0.isWholeNumber }
    /// A letter, in any script.
    static let isLetter: @Sendable (Character) -> Bool = { $0.isLetter }
    /// Whitespace: a space, a tab, a newline and the like.
    static let isWhitespace: @Sendable (Character) -> Bool = { $0.isWhitespace }
    /// Uppercase. A char with no case is not.
    static let isUpper: @Sendable (Character) -> Bool = { $0.isUppercase }
    /// Lowercase. A char with no case is not.
    static let isLower: @Sendable (Character) -> Bool = { $0.isLowercase }
    /// One of a, e, i, o and u, in either case, with or without accents: é, ï
    /// and Å are vowels (the maintainer's ruling, 2026-12-23).
    ///
    /// Swift and Unicode have no "vowel" property to ask. Unicode does say what
    /// an accented letter is made of: its canonical decomposition is the plain
    /// letter followed by its marks, so the first scalar of that is the letter
    /// under the accents. A letter that is not a plain letter with marks is not
    /// counted, whatever it sounds like: ø, æ, œ and the dotless ı have no
    /// decomposition, and y, Greek α and Cyrillic а are other letters.
    static let isVowel: @Sendable (Character) -> Bool = { char in
        guard let base = String(char).decomposedStringWithCanonicalMapping.unicodeScalars.first else {
            return false
        }
        return "aeiouAEIOU".unicodeScalars.contains(base)
    }
}


nonisolated extension Interpreter {

    /// `s .label`: the vector of whether each char of `s` belongs to a class,
    /// the string read and left.
    static func charClassMask(
        _ label: PushInstruction, _ asks: String, _ belongs: @escaping @Sendable (Character) -> Bool
    ) -> Behavior {
        Behavior.operation(label, reads: StringItem.self, gives: VecBoolItem.self) { s in s.map(belongs) }
        .described("Pushes whether each char of a string \(asks), as a vector of bools, leaving the string.")
    }

    static let stringIsVowelEach_Behavior =
        charClassMask(.stringIsVowelEach, "is one of a, e, i, o and u, in either case, with or without accents",
                      CharClass.isVowel)

    static let stringIsDigitEach_Behavior =
        charClassMask(.stringIsDigitEach, "stands for a whole number, in any script", CharClass.isDigit)
    static let stringIsLetterEach_Behavior =
        charClassMask(.stringIsLetterEach, "is a letter, in any script", CharClass.isLetter)
    static let stringIsWhitespaceEach_Behavior =
        charClassMask(.stringIsWhitespaceEach, "is whitespace (space, tab, newline and the like)",
                      CharClass.isWhitespace)
    static let stringIsUpperEach_Behavior =
        charClassMask(.stringIsUpperEach, "is uppercase (a char with no case is not)", CharClass.isUpper)
    static let stringIsLowerEach_Behavior =
        charClassMask(.stringIsLowerEach, "is lowercase (a char with no case is not)", CharClass.isLower)


    // MARK: - The family

    static let liftedPredicateBehaviors: [PushInstruction: Behavior] = [
        .stringIsDigitEach: stringIsDigitEach_Behavior,
        .stringIsVowelEach: stringIsVowelEach_Behavior,
        .stringIsLetterEach: stringIsLetterEach_Behavior,
        .stringIsWhitespaceEach: stringIsWhitespaceEach_Behavior,
        .stringIsUpperEach: stringIsUpperEach_Behavior,
        .stringIsLowerEach: stringIsLowerEach_Behavior
    ]
}
