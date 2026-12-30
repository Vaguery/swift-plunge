//
//  Double Behaviors.swift
//  Plunge
//
//  Created by Bill Tozier on 6/2/26.
//

import DequeModule
import Foundation
import RealModule

nonisolated extension Interpreter {

    // Typed operations: arguments in written order, so `y x .doubleSubtract`
    // is `{ y, x in y - x }`. A thrown `Refusal` becomes an error; an infinite or
    // NaN result is refused as overflow.

    static let doubleAdd_Behavior =
        Behavior.operation(.doubleAdd, takes: DoubleItem.self, DoubleItem.self, gives: DoubleItem.self) { y, x throws(Refusal) in
            try DoubleArithmetic.add(y, x, .doubleAdd)
        }
        .described("Adds two doubles; refuses a result that is not finite.")

    /// Whole-number quotient: `y` less its remainder, divided by `x`.
    static let doubleQuot_Behavior =
        Behavior.operation(.doubleQuot, takes: DoubleItem.self, DoubleItem.self, gives: DoubleItem.self) { y, x throws(Refusal) in
            try DoubleArithmetic.quot(y, x, .doubleQuot)
        }
        .described(
            "Divides, truncating toward zero: `a b .doubleQuot` gives a ÷ b as a whole number;"
            + " refuses when b is 0 or on overflow."
        )

    static let doubleDivide_Behavior =
        Behavior.operation(.doubleDivide, takes: DoubleItem.self, DoubleItem.self, gives: DoubleItem.self) { y, x throws(Refusal) in
            try DoubleArithmetic.divide(y, x, .doubleDivide)
        }
        .described("Divides: `a b .doubleDivide` gives a ÷ b; refuses when b is 0 or the result is not finite.")

    static let doubleMod_Behavior =
        Behavior.operation(.doubleMod, takes: DoubleItem.self, DoubleItem.self, gives: DoubleItem.self) { y, x throws(Refusal) in
            try DoubleArithmetic.mod(y, x, .doubleMod)
        }
        .described("Takes the remainder: `a b .doubleMod` gives a mod b, with the sign of a; refuses when b is 0.")

    static let doubleMin_Behavior =
        Behavior.operation(.doubleMin, takes: DoubleItem.self, DoubleItem.self, gives: DoubleItem.self) { y, x in min(x, y) }
        .described("Keeps the smaller of two doubles.")

    static let doubleMax_Behavior =
        Behavior.operation(.doubleMax, takes: DoubleItem.self, DoubleItem.self, gives: DoubleItem.self) { y, x in max(x, y) }
        .described("Keeps the larger of two doubles.")

    // The non-destructive siblings: read both, leave them, push the
    // larger (smaller).
    static let doublePeekMax_Behavior =
        Behavior.operation(.doublePeekMax, reads: DoubleItem.self, DoubleItem.self, gives: DoubleItem.self) { y, x in max(x, y) }
        .described("Pushes the larger of the top two doubles, leaving both.")

    static let doublePeekMin_Behavior =
        Behavior.operation(.doublePeekMin, reads: DoubleItem.self, DoubleItem.self, gives: DoubleItem.self) { y, x in min(x, y) }
        .described("Pushes the smaller of the top two doubles, leaving both.")

    static let doubleSubtract_Behavior =
        Behavior.operation(.doubleSubtract, takes: DoubleItem.self, DoubleItem.self, gives: DoubleItem.self) { y, x throws(Refusal) in
            try DoubleArithmetic.subtract(y, x, .doubleSubtract)
        }
        .described("Subtracts: `a b .doubleSubtract` gives a − b; refuses a result that is not finite.")

    static let doubleMultiply_Behavior =
        Behavior.operation(.doubleMultiply, takes: DoubleItem.self, DoubleItem.self, gives: DoubleItem.self) { y, x throws(Refusal) in
            try DoubleArithmetic.multiply(y, x, .doubleMultiply)
        }
        .described("Multiplies two doubles; refuses a result that is not finite.")

    static let doubleFromInt_Behavior =
        Behavior.operation(.doubleFromInt, takes: IntItem.self, gives: DoubleItem.self) { x in Double(x) }
        .described("Converts an int to the nearest double.")

    // Comparisons are non-destructive queries: both operands survive, and the
    // result's crux clears them away (`Behavior.reading`).
    //
    // IEEE semantics: every comparison with a NaN operand is false. (`>=` and `<=`
    // used to compare `DoubleItem`s, whose `Comparable` defaults made them `!(y < x)`
    // and `!(x < y)`, so a NaN made both true. Fixed 2026-11-08.)
    static let doubleGT_Behavior =
        Behavior.operation(.doubleGT, reads: DoubleItem.self, DoubleItem.self, gives: BoolItem.self) { y, x in y > x }
        .described("Compares, leaving both doubles: `a b .doubleGT` gives a > b.")

    static let doubleGTE_Behavior =
        Behavior.operation(.doubleGTE, reads: DoubleItem.self, DoubleItem.self, gives: BoolItem.self) { y, x in y >= x }
        .described("Compares, leaving both doubles: `a b .doubleGTE` gives a ≥ b.")

    static let doubleLTE_Behavior =
        Behavior.operation(.doubleLTE, reads: DoubleItem.self, DoubleItem.self, gives: BoolItem.self) { y, x in y <= x }
        .described("Compares, leaving both doubles: `a b .doubleLTE` gives a ≤ b.")

    static let doubleLT_Behavior =
        Behavior.operation(.doubleLT, reads: DoubleItem.self, DoubleItem.self, gives: BoolItem.self) { y, x in y < x }
        .described("Compares, leaving both doubles: `a b .doubleLT` gives a < b.")

    // Tests of one double (2026-12-20). Each gives what a comparison with 0.0
    // gives: negative zero is zero, and a NaN is none of the three.
    static let doubleIsZero_Behavior =
        Behavior.operation(.doubleIsZero, reads: DoubleItem.self, gives: BoolItem.self) { x in x == 0 }
        .described("Tests whether the double is 0, leaving the double.")

    static let doubleIsNegative_Behavior =
        Behavior.operation(.doubleIsNegative, reads: DoubleItem.self, gives: BoolItem.self) { x in x < 0 }
        .described("Tests whether the double is less than 0, leaving the double.")

    static let doubleIsPositive_Behavior =
        Behavior.operation(.doubleIsPositive, reads: DoubleItem.self, gives: BoolItem.self) { x in x > 0 }
        .described("Tests whether the double is greater than 0, leaving the double.")

    static let doubleCos_Behavior =
        Behavior.operation(.doubleCos, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            let result = Double.cos(x)
            guard !(result.isInfinite || result.isNaN) else {
                throw Refusal("Overflow in .doubleCos: cos(\(x))", kind: .overflow)
            }
            return result
        }
        .described("Takes the cosine of an angle in radians; refuses a non-finite input.")

    static let doubleSin_Behavior =
        Behavior.operation(.doubleSin, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            let result = Double.sin(x)
            guard !(result.isInfinite || result.isNaN) else {
                throw Refusal("Overflow in .doubleSin: sin(\(x))", kind: .overflow)
            }
            return result
        }
        .described("Takes the sine of an angle in radians; refuses a non-finite input.")

    static let doubleTan_Behavior =
        Behavior.operation(.doubleTan, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            let result = Double.tan(x)
            guard !(result.isInfinite || result.isNaN) else {
                throw Refusal("Overflow in .doubleTan: tan(\(x))", kind: .overflow)
            }
            return result
        }
        .described("Takes the tangent of an angle in radians; refuses a non-finite input.")

    static let doubleInc_Behavior =
        Behavior.operation(.doubleInc, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            let result = x + 1.0
            guard !(result.isInfinite || result.isNaN) else {
                throw Refusal("Overflow in .doubleInc: \(x) + 1.0", kind: .overflow)
            }
            return result
        }
        .described("Adds 1.0; refuses a non-finite input.")

    static let doubleDec_Behavior =
        Behavior.operation(.doubleDec, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            let result = x - 1.0
            guard !(result.isInfinite || result.isNaN) else {
                throw Refusal("Overflow in .doubleDec: \(x) - 1.0", kind: .overflow)
            }
            return result
        }
        .described("Subtracts 1.0; refuses a non-finite input.")

    static let doubleFromBool_Behavior =
        Behavior.operation(.doubleFromBool, takes: BoolItem.self, gives: DoubleItem.self) { x in x ? 1.0 : 0.0 }
        .described("Converts a bool: 1.0 for true, 0.0 for false.")

    /// The character's ASCII code; any non-ASCII character is 0.
    /// The character's Unicode scalar value, as `.intFromChar` gives it and the
    /// inverse of `.charFromDouble`. (Until 2026-11-09 this gave the ASCII code,
    /// and 0.0 for anything else.) A character made of several scalars has no
    /// single value, so it is refused.
    static let doubleFromChar_Behavior =
        Behavior.operation(.doubleFromChar, takes: CharItem.self, gives: DoubleItem.self) { c throws(Refusal) in
            Double(try ScalarConversion.scalarValue(of: c, for: .doubleFromChar))
        }
        .described("Converts a char to its Unicode scalar value; refuses a char made of several scalars.")

    /// The string read as a number; an error if it is not one, or if it reads as
    /// a non-finite value.
    static let doubleFromString_Behavior =
        Behavior.operation(.doubleFromString, takes: StringItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            try ScalarConversion.double(parsing: x, for: .doubleFromString)
        }
        .described("Parses a string as a double, a hexadecimal one such as `0x1F` included, its prefix in lower "
                   + "case; refuses one that is not a number or that reads as infinite or NaN.")

    // MARK: - Sign, magnitude, power, roots, logarithms and rounding
    //
    // Anything that would come out NaN or infinite is refused. Written order is
    // reading order: `b e .doublePow` is b to the e.

    /// `value`, unless it is NaN or infinite, which is refused as `.doubleAdd`
    /// refuses an overflow.
    static func finite(_ value: Double, _ instruction: PushInstruction, _ arguments: String) throws(Refusal) -> Double {
        guard value.isFinite else {
            throw Refusal("No finite result in .\(instruction): \(arguments)", kind: .undefined)
        }
        return value
    }

    static let doubleAbs_Behavior =
        Behavior.operation(.doubleAbs, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            try DoubleArithmetic.magnitude(x, .doubleAbs)
        }
        .described("Takes the absolute value; refuses a non-finite input.")

    static let doubleNegate_Behavior =
        Behavior.operation(.doubleNegate, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            try DoubleArithmetic.negated(x, .doubleNegate)
        }
        .described("Negates; refuses a non-finite input.")

    /// −1.0, 0.0 or 1.0; a NaN has no sign and is refused.
    static let doubleSign_Behavior =
        Behavior.operation(.doubleSign, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            try DoubleArithmetic.sign(x, .doubleSign)
        }
        .described("Gives the sign of a double: −1.0, 0.0 or 1.0; refuses NaN.")

    /// `b e .doublePow` is b to the e. A negative base with a fractional
    /// exponent, or an overflow, is refused.
    static let doublePow_Behavior =
        Behavior.operation(.doublePow, takes: DoubleItem.self, DoubleItem.self,
                           gives: DoubleItem.self) { base, exponent throws(Refusal) in
            try finite(Foundation.pow(base, exponent), .doublePow, "\(base) ^ \(exponent)")
        }
        .described(
            "Raises to a power: `b e .doublePow` gives b to the e;"
            + " refuses a non-finite result (as for b < 0, e fractional)."
        )

    static let doubleSqrt_Behavior =
        Behavior.operation(.doubleSqrt, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            try DoubleArithmetic.squareRoot(x, .doubleSqrt)
        }
        .described("Takes the square root; refuses a negative or non-finite input.")

    static let doubleExp_Behavior =
        Behavior.operation(.doubleExp, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            try DoubleArithmetic.exponential(x, .doubleExp)
        }
        .described("Raises e to the given power; refuses a result that is not finite.")

    /// The natural logarithm; refused for zero and below.
    static let doubleLog_Behavior =
        Behavior.operation(.doubleLog, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            try DoubleArithmetic.logarithm(x, .doubleLog)
        }
        .described("Takes the natural logarithm; refuses zero, negatives and non-finite inputs.")

    static let doubleFloor_Behavior =
        Behavior.operation(.doubleFloor, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            try DoubleArithmetic.floor(x, .doubleFloor)
        }
        .described("Rounds down to a whole number; refuses a non-finite input.")

    static let doubleCeil_Behavior =
        Behavior.operation(.doubleCeil, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            try DoubleArithmetic.ceiling(x, .doubleCeil)
        }
        .described("Rounds up to a whole number; refuses a non-finite input.")

    /// To the nearest whole number, halves away from zero (2.5 → 3, −2.5 → −3).
    static let doubleRound_Behavior =
        Behavior.operation(.doubleRound, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            try DoubleArithmetic.rounded(x, .doubleRound)
        }
        .described(
            "Rounds to the nearest whole number, halves away from zero (2.5 gives 3); refuses a non-finite input."
        )


    // Numbers the language names. Each takes nothing, so it never starves, and
    // pushes the same double in every run. They are instructions, not constants:
    // the value is the language's and no individual binds another to it.

    static let doublePi_Behavior =
        Behavior.fixedValue(.doublePi, gives: DoubleItem.self, DoubleArithmetic.pi)
        .described("Pushes π, the ratio of a circle's circumference to its diameter: 3.141592653589793.")

    static let doubleE_Behavior =
        Behavior.fixedValue(.doubleE, gives: DoubleItem.self, DoubleArithmetic.e)
        .described("Pushes e, the base of the natural logarithm: 2.718281828459045.")

    static let doublePhi_Behavior =
        Behavior.fixedValue(.doublePhi, gives: DoubleItem.self, DoubleArithmetic.phi)
        .described("Pushes φ, the golden ratio, half of 1 + √5: 1.618033988749895.")

    static let doubleBehaviors: [PushInstruction: Behavior] =

        [
            .doubleAdd: doubleAdd_Behavior,
            .doubleCos: doubleCos_Behavior,
            .doubleDec: doubleDec_Behavior,
            .doubleDivide: doubleDivide_Behavior,
            .doubleFromBool: doubleFromBool_Behavior,
            .doubleFromChar: doubleFromChar_Behavior,
            .doubleFromInt: doubleFromInt_Behavior,
            .doubleFromString: doubleFromString_Behavior,
            .doubleInc: doubleInc_Behavior,
            .doubleMax: doubleMax_Behavior,
            .doubleMin: doubleMin_Behavior,
            .doublePeekMax: doublePeekMax_Behavior,
            .doublePeekMin: doublePeekMin_Behavior,
            .doubleMod: doubleMod_Behavior,
            .doubleMultiply: doubleMultiply_Behavior,
            .doubleQuot: doubleQuot_Behavior,
            .doubleSin: doubleSin_Behavior,
            .doubleSubtract: doubleSubtract_Behavior,
            .doubleTan: doubleTan_Behavior,
            .doubleAbs: doubleAbs_Behavior,
            .doubleNegate: doubleNegate_Behavior,
            .doubleSign: doubleSign_Behavior,
            .doubleIsZero: doubleIsZero_Behavior,
            .doubleIsNegative: doubleIsNegative_Behavior,
            .doubleIsPositive: doubleIsPositive_Behavior,
            .doublePow: doublePow_Behavior,
            .doubleSqrt: doubleSqrt_Behavior,
            .doubleExp: doubleExp_Behavior,
            .doubleLog: doubleLog_Behavior,
            .doubleFloor: doubleFloor_Behavior,
            .doubleCeil: doubleCeil_Behavior,
            .doubleRound: doubleRound_Behavior,
            .doublePi: doublePi_Behavior,
            .doubleE: doubleE_Behavior,
            .doublePhi: doublePhi_Behavior
        ]

}
