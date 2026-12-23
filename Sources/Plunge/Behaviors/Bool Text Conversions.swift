//
//  Bool Text Conversions.swift
//  Plunge
//
//  Bools read from text and written as chars (2026-12-23): the three scalar
//  conversions the language lacked, and the form of each over a collection.
//
//      "true" .boolFromString                    →  true
//      true .charFromBool                        →  '1'
//      [true, false, true] .stringFromVecBool    →  "101"
//      "101" .vecBoolFromString                  →  [true, false, true]
//      ["true", "false"] .vecBoolFromVecString   →  [true, false]
//
//  **As text, a bool is `true` or `false`**, the two strings `.stringFromBool`
//  writes. **As a char it is `'1'` or `'0'`** (the maintainer's ruling), so a
//  vector of bools is a string of bits, the same string `.vecIntFromVecBool`
//  and then `.stringFromVecIntDigits` give.
//
//  **Reading is strict**, as `.intFromString` and `.doubleFromString` are (the
//  maintainer's ruling): the whole string must be one of the two, in lower
//  case, with nothing around it, and any other string or char is refused as a
//  conversion. So each reader is the exact inverse of its writer. Nothing here
//  looks inside a string for a bool, and no other spelling (`yes`, `T`, `True`)
//  is read.
//
//  `.boolFromInt` is a different convention and is left as it was: 0 is false
//  and any other int is true. The numbers have no writer to be the inverse of.
//
//  The forms over a collection share one function each with their scalar, as
//  every lifted conversion does, and refuse where it would, naming the index.
//

nonisolated extension ScalarConversion {

    /// A string read as a bool: exactly `true` or `false`.
    static func bool(parsing text: String, for label: PushInstruction) throws(Refusal) -> Bool {
        switch text {
        case "true": return true
        case "false": return false
        default: throw Refusal("Not true or false in .\(label): \"\(text)\"", kind: .conversion)
        }
    }

    /// A char read as a bool: exactly `'1'` or `'0'`.
    static func bool(reading char: Character, for label: PushInstruction) throws(Refusal) -> Bool {
        switch char {
        case "1": return true
        case "0": return false
        default: throw Refusal("Not '1' or '0' in .\(label): '\(char)'", kind: .conversion)
        }
    }

    /// A bool as a char: `'1'` for true, `'0'` for false.
    static func char(of bool: Bool) -> Character { bool ? "1" : "0" }
}


nonisolated extension Interpreter {

    static let boolFromString_Behavior =
        Behavior.operation(.boolFromString, takes: StringItem.self, gives: BoolItem.self) { s throws(Refusal) in
            try ScalarConversion.bool(parsing: s, for: .boolFromString)
        }
        .described("Reads a string as a bool: `true` or `false`, as `.stringFromBool` writes them; refuses any "
                   + "other string.")

    static let boolFromChar_Behavior =
        Behavior.operation(.boolFromChar, takes: CharItem.self, gives: BoolItem.self) { c throws(Refusal) in
            try ScalarConversion.bool(reading: c, for: .boolFromChar)
        }
        .described("Reads a char as a bool: '1' is true and '0' is false; refuses any other char.")

    static let charFromBool_Behavior =
        Behavior.operation(.charFromBool, takes: BoolItem.self, gives: CharItem.self) { x in
            ScalarConversion.char(of: x)
        }
        .described("Converts a bool to a char: '1' for true, '0' for false.")

    static let vecBoolFromVecString_Behavior =
        Behavior.operation(.vecBoolFromVecString, takes: VecStringItem.self,
                           gives: VecBoolItem.self) { x throws(Refusal) in
            try ScalarConversion.each(x) { text throws(Refusal) in
                try ScalarConversion.bool(parsing: text, for: .vecBoolFromVecString)
            }
        }
        .described("Reads every string as a bool, `true` or `false`; refuses any other string, naming the index.")

    static let vecBoolFromString_Behavior =
        Behavior.operation(.vecBoolFromString, takes: StringItem.self,
                           gives: VecBoolItem.self) { s throws(Refusal) in
            try ScalarConversion.each(s) { char throws(Refusal) in
                try ScalarConversion.bool(reading: char, for: .vecBoolFromString)
            }
        }
        .described("Reads every char of a string as a bool, '1' true and '0' false: \"101\" gives "
                   + "[true, false, true]; refuses any other char, naming the index.")

    static let stringFromVecBool_Behavior =
        Behavior.operation(.stringFromVecBool, takes: VecBoolItem.self, gives: StringItem.self) { x in
            String(x.map(ScalarConversion.char(of:)))
        }
        .described("Converts every bool to a char, '1' for true and '0' for false, giving a string: "
                   + "[true, false, true] gives \"101\".")

    static let boolTextBehaviors: [PushInstruction: Behavior] = [
        .boolFromString: boolFromString_Behavior,
        .boolFromChar: boolFromChar_Behavior,
        .charFromBool: charFromBool_Behavior,
        .vecBoolFromVecString: vecBoolFromVecString_Behavior,
        .vecBoolFromString: vecBoolFromString_Behavior,
        .stringFromVecBool: stringFromVecBool_Behavior
    ]
}
