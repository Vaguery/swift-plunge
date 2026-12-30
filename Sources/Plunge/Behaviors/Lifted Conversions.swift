//
//  Lifted Conversions.swift
//  Plunge
//
//  Every conversion between two scalar types, applied to each element of a
//  collection (2026-12-18).
//
//  The language converts between its scalars sixteen ways: `.intFromString`,
//  `.stringFromInt`, `.charFromInt` and the rest. Each scalar type has one
//  collection: bools a `vecBool`, ints a `vecInt`, doubles a `vecDouble`, strings a
//  `vecString`, and chars a `string`. So each scalar conversion has a lifted
//  form, from the source's collection to the result's, that converts every
//  element:
//
//      [1, 20, 300] .vecStringFromVecInt    →  ["1", "20", "300"]
//      "Az" .vecIntFromString               →  [65, 122]
//
//  Three existed already (`.vecIntFromVecBool`, `.vecIntFromVecDouble` and
//  `.vecDoubleFromVecInt`, in `Sequence Conversions.swift`). These are the other
//  thirteen. A lifted form converts an element exactly as its scalar does, and
//  refuses where the scalar would, naming the index of the first element it
//  cannot convert. The fallible conversions share one function each with their
//  scalar (`ScalarConversion`), so the two cannot drift apart, and
//  `Lifted Conversion Tests` checks every pair element by element.
//
//  An element that a conversion makes is a new value, so it carries no element
//  provenance, as in the three older forms.
//

/// **The scalar conversions that can refuse**, each written once for the scalar
/// instruction and its lifted form. `label` is the instruction on whose behalf it
/// converts, named in a refusal.
nonisolated enum ScalarConversion {

    /// A string parsed as an integer: the whole string, in decimal, with an
    /// optional sign. Leading zeros are allowed (`007` is 7). No hexadecimal,
    /// octal or binary form is read.
    static func int(parsing text: String, for label: PushInstruction) throws(Refusal) -> Int {
        guard let value = Int(text) else {
            throw Refusal("Not an integer in .\(label): \"\(text)\"", kind: .conversion)
        }
        return value
    }

    /// A string parsed as a finite double.
    ///
    /// The whole string must be the number, as for an int: no spaces, no
    /// separators, nothing after it. What counts as a number is what Swift's
    /// own reader takes: a sign, a decimal point at either end (`.5`, `5.`), an
    /// exponent (`1e3`), and hexadecimal with a lower-case `0x` (`0x1F` is 31,
    /// `0x1p3` is 8). The maintainer ruled that hexadecimal stays (2026-12-23).
    /// Octal and binary forms (`0o17`, `0b101`) are not read, and `017` is 17.
    ///
    /// **The capital prefix `0X` is refused, here and not by Swift's reader**
    /// (ruled 2026-12-30). That reader takes `0X1F` on Linux and not on macOS,
    /// and an instruction's result must not depend on where it runs.
    static func double(parsing text: String, for label: PushInstruction) throws(Refusal) -> Double {
        guard !hasCapitalHexPrefix(text), let value = Double(text) else {
            throw Refusal("Not a number in .\(label): \"\(text)\"", kind: .conversion)
        }
        // "inf", "infinity", "nan" and "1e400" parse to values that are not finite;
        // refusing them here keeps them out of later arithmetic.
        guard !(value.isInfinite || value.isNaN) else {
            throw Refusal("Overflow in .\(label): \"\(text)\"", kind: .overflow)
        }
        return value
    }

    /// Whether `text` begins, after a sign, with the capital hexadecimal prefix `0X`.
    static func hasCapitalHexPrefix(_ text: String) -> Bool {
        var digits = text[...]
        if let first = digits.first, first == "+" || first == "-" { digits = digits.dropFirst() }
        return digits.hasPrefix("0X")
    }

    /// A char's Unicode scalar value. A char made of several scalars has no
    /// single value.
    static func scalarValue(of char: Character, for label: PushInstruction) throws(Refusal) -> UInt32 {
        let scalars = char.unicodeScalars
        guard scalars.count == 1, let scalar = scalars.first else {
            throw Refusal("Several Unicode scalars in .\(label): \(char)", kind: .conversion)
        }
        return scalar.value
    }

    /// The char with a Unicode scalar value.
    static func char(scalar value: Int, for label: PushInstruction) throws(Refusal) -> Character {
        guard let char = Interpreter.character(scalar: value) else {
            throw Refusal("Not a Unicode scalar in .\(label): \(value)", kind: .conversion)
        }
        return char
    }

    /// The char whose Unicode scalar value is a double truncated toward zero.
    static func char(truncating value: Double, for label: PushInstruction) throws(Refusal) -> Character {
        // `Int(_:)` traps on a double that is not finite or is out of range.
        guard value.isFinite, value >= Double(Int.min), value < Double(Int.max) else {
            throw Refusal("Overflow in .\(label): \(value) → Int", kind: .overflow)
        }
        guard let char = Interpreter.character(scalar: Int(value)) else {
            throw Refusal("Not a Unicode scalar in .\(label): \(value)", kind: .conversion)
        }
        return char
    }

    /// `convert` applied to each of `elements`, in order. The first element it
    /// refuses ends the conversion, and the refusal names that element's index.
    static func each<E, R>(
        _ elements: some Sequence<E>, _ convert: (E) throws(Refusal) -> R
    ) throws(Refusal) -> [R] {
        var results: [R] = []
        for (index, element) in elements.enumerated() {
            do {
                results.append(try convert(element))
            } catch {
                throw Refusal("at index \(index): \(error.message)", kind: error.kind)
            }
        }
        return results
    }
}


nonisolated extension Interpreter {

    // MARK: - To a vector of bools

    static let vecBoolFromVecInt_Behavior =
        Behavior.operation(.vecBoolFromVecInt, takes: VecIntItem.self, gives: VecBoolItem.self) { x in
            x.map { $0 != 0 }
        }
        .described("Converts every int: false for 0, true for anything else.")

    static let vecBoolFromVecDouble_Behavior =
        Behavior.operation(.vecBoolFromVecDouble, takes: VecDoubleItem.self, gives: VecBoolItem.self) { x in
            x.map { $0 != 0.0 }
        }
        .described("Converts every double: false for 0.0, true for anything else, NaN included.")


    // MARK: - To a vector of ints

    static let vecIntFromVecString_Behavior =
        Behavior.operation(.vecIntFromVecString, takes: VecStringItem.self,
                           gives: VecIntItem.self) { x throws(Refusal) in
            try ScalarConversion.each(x) { text throws(Refusal) in
                try ScalarConversion.int(parsing: text, for: .vecIntFromVecString)
            }
        }
        .described("Parses every string as an integer; refuses one that is not, naming the index.")

    static let vecIntFromString_Behavior =
        Behavior.operation(.vecIntFromString, takes: StringItem.self, gives: VecIntItem.self) { s throws(Refusal) in
            try ScalarConversion.each(s) { char throws(Refusal) in
                Int(try ScalarConversion.scalarValue(of: char, for: .vecIntFromString))
            }
        }
        .described("Converts every char of a string to its Unicode scalar value; refuses a char made of several "
                   + "scalars, naming the index.")


    // MARK: - To a vector of doubles

    static let vecDoubleFromVecBool_Behavior =
        Behavior.operation(.vecDoubleFromVecBool, takes: VecBoolItem.self, gives: VecDoubleItem.self) { x in
            x.map { $0 ? 1.0 : 0.0 }
        }
        .described("Converts every bool: true is 1.0, false is 0.0.")

    static let vecDoubleFromVecString_Behavior =
        Behavior.operation(.vecDoubleFromVecString, takes: VecStringItem.self,
                           gives: VecDoubleItem.self) { x throws(Refusal) in
            try ScalarConversion.each(x) { text throws(Refusal) in
                try ScalarConversion.double(parsing: text, for: .vecDoubleFromVecString)
            }
        }
        .described("Parses every string as a double; refuses one that is not a number or that reads as infinite "
                   + "or NaN, naming the index.")

    static let vecDoubleFromString_Behavior =
        Behavior.operation(.vecDoubleFromString, takes: StringItem.self,
                           gives: VecDoubleItem.self) { s throws(Refusal) in
            try ScalarConversion.each(s) { char throws(Refusal) in
                Double(try ScalarConversion.scalarValue(of: char, for: .vecDoubleFromString))
            }
        }
        .described("Converts every char of a string to its Unicode scalar value, as a double; refuses a char made "
                   + "of several scalars, naming the index.")


    // MARK: - To a string

    static let stringFromVecInt_Behavior =
        Behavior.operation(.stringFromVecInt, takes: VecIntItem.self, gives: StringItem.self) { x throws(Refusal) in
            String(try ScalarConversion.each(x) { value throws(Refusal) in
                try ScalarConversion.char(scalar: value, for: .stringFromVecInt)
            })
        }
        .described("Converts every int to the char with that Unicode scalar value, giving a string; refuses a "
                   + "negative value, a surrogate, or one past 0x10FFFF, naming the index.")

    static let stringFromVecDouble_Behavior =
        Behavior.operation(.stringFromVecDouble, takes: VecDoubleItem.self,
                           gives: StringItem.self) { x throws(Refusal) in
            String(try ScalarConversion.each(x) { value throws(Refusal) in
                try ScalarConversion.char(truncating: value, for: .stringFromVecDouble)
            })
        }
        .described("Truncates every double toward zero and converts it to the char with that Unicode scalar "
                   + "value, giving a string; refuses a non-finite or invalid value, naming the index.")


    // MARK: - To a vector of strings

    static let vecStringFromVecBool_Behavior =
        Behavior.operation(.vecStringFromVecBool, takes: VecBoolItem.self, gives: VecStringItem.self) { x in
            x.map { "\($0)" }
        }
        .described("Converts every bool to the string `true` or `false`.")

    static let vecStringFromVecInt_Behavior =
        Behavior.operation(.vecStringFromVecInt, takes: VecIntItem.self, gives: VecStringItem.self) { x in
            x.map { "\($0)" }
        }
        .described("Converts every int to its decimal text.")

    static let vecStringFromVecDouble_Behavior =
        Behavior.operation(.vecStringFromVecDouble, takes: VecDoubleItem.self, gives: VecStringItem.self) { x in
            x.map { "\($0)" }
        }
        .described("Converts every double to text, such as `2.5`, `1e-05`, `inf` or `nan`.")

    static let vecStringFromString_Behavior =
        Behavior.operation(.vecStringFromString, takes: StringItem.self, gives: VecStringItem.self) { s in
            s.map { String($0) }
        }
        .described("Converts every char of a string to a one-character string.")


    // MARK: - Digits, and lengths (2026-12-22)
    //
    // `.vecIntFromString` gives a string's char codes, so "305" is [51, 48, 53].
    // These two go between a string of digits and the digits' values: "305" and
    // [3, 0, 5]. A char that is not one of 0 to 9, or an int outside 0 to 9,
    // refuses and names its index, as the other conversions do. Only the ASCII
    // digits count: the conversion has to go both ways.

    static let vecIntFromStringDigits_Behavior =
        Behavior.operation(.vecIntFromStringDigits, takes: StringItem.self,
                           gives: VecIntItem.self) { s throws(Refusal) in
            try ScalarConversion.each(s) { char throws(Refusal) in
                guard char.isASCII, let digit = char.wholeNumberValue else {
                    throw Refusal("'\(char)' is not a digit in .vecIntFromStringDigits", kind: .conversion)
                }
                return digit
            }
        }
        .described("Reads a string of digits as their values: \"305\" gives [3, 0, 5]; refuses a char that is "
                   + "not one of 0 to 9, naming the index.")

    static let stringFromVecIntDigits_Behavior =
        Behavior.operation(.stringFromVecIntDigits, takes: VecIntItem.self,
                           gives: StringItem.self) { v throws(Refusal) in
            String(try ScalarConversion.each(v) { digit throws(Refusal) in
                guard (0...9).contains(digit) else {
                    throw Refusal("\(digit) is not a digit in .stringFromVecIntDigits", kind: .conversion)
                }
                return Character(String(digit))
            })
        }
        .described("Writes a vector of digit values as a string of digits: [3, 0, 5] gives \"305\"; refuses an "
                   + "int outside 0 to 9, naming the index.")

    static let vecStringLengths_Behavior =
        Behavior.operation(.vecStringLengths, reads: VecStringItem.self, gives: VecIntItem.self) { v in
            v.map(\.count)
        }
        .described("Pushes the length of each string, in chars, as a vector of ints, leaving the vector of "
                   + "strings.")


    // MARK: - The family

    static let liftedConversionBehaviors: [PushInstruction: Behavior] = [
        .vecBoolFromVecInt: vecBoolFromVecInt_Behavior,
        .vecBoolFromVecDouble: vecBoolFromVecDouble_Behavior,
        .vecIntFromVecString: vecIntFromVecString_Behavior,
        .vecIntFromString: vecIntFromString_Behavior,
        .vecDoubleFromVecBool: vecDoubleFromVecBool_Behavior,
        .vecDoubleFromVecString: vecDoubleFromVecString_Behavior,
        .vecDoubleFromString: vecDoubleFromString_Behavior,
        .stringFromVecInt: stringFromVecInt_Behavior,
        .stringFromVecDouble: stringFromVecDouble_Behavior,
        .vecStringFromVecBool: vecStringFromVecBool_Behavior,
        .vecStringFromVecInt: vecStringFromVecInt_Behavior,
        .vecStringFromVecDouble: vecStringFromVecDouble_Behavior,
        .vecStringFromString: vecStringFromString_Behavior,
        .vecIntFromStringDigits: vecIntFromStringDigits_Behavior,
        .stringFromVecIntDigits: stringFromVecIntDigits_Behavior,
        .vecStringLengths: vecStringLengths_Behavior
    ]
}
