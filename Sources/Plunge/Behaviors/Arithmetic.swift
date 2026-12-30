//
//  Arithmetic.swift
//  Plunge
//
//  The arithmetic of ints and doubles, once: the scalar instructions
//  (`intAdd`, `doubleDivide`, …) and their element-wise vector siblings
//  (`vecIntAdd`, `vecDoubleDivide`, …) call the same functions, so the two can
//  never disagree about a result or a refusal. `label` names the instruction in
//  a refusal's message.
//

import Foundation
import RealModule

nonisolated enum IntArithmetic {
    /// The absolute value, as `.intAbs` gives it: the most negative int, whose
    /// absolute value overflows, is refused.
    static func magnitude(_ x: Int, _ label: PushInstruction) throws(Refusal) -> Int {
        guard x != .min else { throw Refusal("Overflow in .\(label): \(x)", kind: .overflow) }
        return abs(x)
    }

    /// The negation, as `.intNegate` gives it: the most negative int, whose
    /// negation overflows, is refused.
    static func negated(_ x: Int, _ label: PushInstruction) throws(Refusal) -> Int {
        guard x != .min else { throw Refusal("Overflow in .\(label): \(x)", kind: .overflow) }
        return -x
    }

    static func add(_ y: Int, _ x: Int, _ label: PushInstruction) throws(Refusal) -> Int {
        let (result, overflowed) = y.addingReportingOverflow(x)
        guard !overflowed else { throw Refusal("Overflow in .\(label): \(y) + \(x)", kind: .overflow) }
        return result
    }

    static func subtract(_ y: Int, _ x: Int, _ label: PushInstruction) throws(Refusal) -> Int {
        let (result, overflowed) = y.subtractingReportingOverflow(x)
        guard !overflowed else { throw Refusal("Overflow in .\(label): \(y) - \(x)", kind: .overflow) }
        return result
    }

    static func multiply(_ y: Int, _ x: Int, _ label: PushInstruction) throws(Refusal) -> Int {
        let (result, overflowed) = y.multipliedReportingOverflow(by: x)
        guard !overflowed else { throw Refusal("Overflow in .\(label): \(y) * \(x)", kind: .overflow) }
        return result
    }

    /// The zero divisor is checked first: dividing by zero also reports overflow.
    static func quot(_ y: Int, _ x: Int, _ label: PushInstruction) throws(Refusal) -> Int {
        guard x != 0 else { throw Refusal("Divide by zero .\(label): \(y) / \(x)", kind: .divideByZero) }
        let (result, overflowed) = y.dividedReportingOverflow(by: x)
        guard !overflowed else { throw Refusal("Overflow in .\(label): \(y) / \(x)", kind: .overflow) }
        return result
    }

    static func mod(_ y: Int, _ x: Int, _ label: PushInstruction) throws(Refusal) -> Int {
        guard x != 0 else { throw Refusal("Divide by zero .\(label): \(y) % \(x)", kind: .divideByZero) }
        let (result, overflowed) = y.remainderReportingOverflow(dividingBy: x)
        guard !overflowed else { throw Refusal("Overflow in .\(label): \(y) % \(x)", kind: .overflow) }
        return result
    }

    /// Floored division (2026-12-22): the quotient rounded toward negative
    /// infinity, and the remainder that goes with it, which is zero or has the
    /// sign of the divisor. Worked out from the truncating pair, so it refuses
    /// exactly where they do: a zero divisor, and the most negative int by −1.
    static func floored(_ y: Int, _ x: Int, _ label: PushInstruction) throws(Refusal)
    -> (quotient: Int, remainder: Int) {
        let quotient = try quot(y, x, label)
        let remainder = try mod(y, x, label)
        // The truncating remainder has the dividend's sign. Where that is not the
        // divisor's, step the quotient down one and the remainder up by a divisor.
        guard remainder != 0, (remainder < 0) != (x < 0) else { return (quotient, remainder) }
        return (quotient - 1, remainder + x)
    }
}

/// An infinite or NaN result is refused as overflow; a zero divisor, as for ints,
/// as a division by zero.
nonisolated enum DoubleArithmetic {
    // The numbers the language names, each the nearest double to its number:
    // what `.doublePi`, `.doubleE` and `.doublePhi` push.

    /// π: 3.141592653589793.
    static let pi = Double.pi
    /// e, the base of the natural logarithm: 2.718281828459045.
    static let e = 2.718281828459045
    /// φ, the golden ratio, half of 1 + √5: 1.618033988749895. The root is
    /// rounded once and the sum and the halving are exact, so this is the
    /// nearest double to φ.
    static let phi = (1.0 + 5.0.squareRoot()) / 2.0

    /// The absolute value, as `.doubleAbs` gives it: a non-finite input is refused.
    static func magnitude(_ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        try Interpreter.finite(abs(x), label, "\(x)")
    }

    // The rest of the instructions of one double, each as its scalar gives it.
    // A result that is not finite is refused, so a non-finite input is too.

    static func negated(_ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        try Interpreter.finite(-x, label, "\(x)")
    }

    /// −1.0, 0.0 or 1.0; a NaN has no sign and is refused.
    static func sign(_ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        guard !x.isNaN else { throw Refusal("No sign in .\(label): \(x)", kind: .undefined) }
        return x > 0 ? 1 : (x < 0 ? -1 : 0)
    }

    static func squareRoot(_ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        guard x >= 0 else { throw Refusal("No real root in .\(label): \(x)", kind: .undefined) }
        return try Interpreter.finite(x.squareRoot(), label, "\(x)")
    }

    static func exponential(_ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        try Interpreter.finite(Double.exp(x), label, "\(x)")
    }

    /// The natural logarithm; refused for zero and below.
    static func logarithm(_ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        guard x > 0 else { throw Refusal("No logarithm in .\(label): \(x)", kind: .undefined) }
        return try Interpreter.finite(Double.log(x), label, "\(x)")
    }

    static func floor(_ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        try Interpreter.finite(x.rounded(.down), label, "\(x)")
    }

    static func ceiling(_ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        try Interpreter.finite(x.rounded(.up), label, "\(x)")
    }

    /// To the nearest whole number, halves away from zero (2.5 → 3, −2.5 → −3).
    static func rounded(_ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        try Interpreter.finite(x.rounded(.toNearestOrAwayFromZero), label, "\(x)")
    }

    static func finite(_ result: Double, _ label: PushInstruction, _ text: @autoclosure () -> String)
        throws(Refusal) -> Double {
        guard !(result.isInfinite || result.isNaN) else {
            throw Refusal("Overflow in .\(label): \(text())", kind: .overflow)
        }
        return result
    }

    static func add(_ y: Double, _ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        try finite(y + x, label, "\(y) + \(x)")
    }

    static func subtract(_ y: Double, _ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        try finite(y - x, label, "\(y) - \(x)")
    }

    static func multiply(_ y: Double, _ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        try finite(y * x, label, "\(y) * \(x)")
    }

    static func divide(_ y: Double, _ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        guard x != 0 else { throw Refusal("Divide by zero .\(label): \(y) / \(x)", kind: .divideByZero) }
        return try finite(y / x, label, "\(y) / \(x)")
    }

    /// The whole-number quotient: `y` less its remainder, divided by `x`.
    static func quot(_ y: Double, _ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        guard x != 0 else { throw Refusal("Divide by zero .\(label): \(y) // \(x)", kind: .divideByZero) }
        return try finite((y - y.truncatingRemainder(dividingBy: x)) / x, label, "\(y) // \(x)")
    }

    static func mod(_ y: Double, _ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        guard x != 0 else { throw Refusal("Divide by zero .\(label): \(y) % \(x)", kind: .divideByZero) }
        return try finite(y.truncatingRemainder(dividingBy: x), label, "\(y) % \(x)")
    }

    // The inverse trigonometric and the hyperbolic functions, from RealModule
    // (swift-numerics), as the exponential and the logarithm above are and the
    // sine, cosine and tangent in `Double Behaviors.swift`. RealModule hands a
    // double to the platform's math library, so a result can differ in the last
    // place between two platforms (the maintainer's ruling of 2026-12-30: rely
    // on the library, and compare such results approximately). A non-finite
    // input is refused, as every instruction of one double refuses it (`finite`).

    /// The arcsine, from −π/2 to π/2: refused outside −1…1, where no angle has that sine.
    static func arcsine(_ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        guard x >= -1 && x <= 1 else { throw Refusal("No angle has the sine \(x) in .\(label)", kind: .undefined) }
        return Double.asin(x)
    }

    /// The arccosine, from 0 to π: refused outside −1…1, where no angle has that cosine.
    static func arccosine(_ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        guard x >= -1 && x <= 1 else { throw Refusal("No angle has the cosine \(x) in .\(label)", kind: .undefined) }
        return Double.acos(x)
    }

    /// The arctangent, between −π/2 and π/2.
    static func arctangent(_ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        Double.atan(try finite(x, label, "\(x)"))
    }

    /// The angle of the point (x, y), from −π to π, as `y x .doubleAtan2` gives
    /// it. The point (0, 0) has no direction and is refused.
    static func angle(_ y: Double, _ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        let (y, x) = (try finite(y, label, "\(y), \(x)"), try finite(x, label, "\(y), \(x)"))
        guard x != 0 || y != 0 else { throw Refusal("No angle to the point (0, 0) in .\(label)", kind: .undefined) }
        return Double.atan2(y: y, x: x)
    }

    /// The hyperbolic sine; past about ±710.47 it is not finite, and is refused.
    static func hyperbolicSine(_ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        try finite(Double.sinh(x), label, "\(x)")
    }

    /// The hyperbolic cosine; past about ±710.47 it is not finite, and is refused.
    static func hyperbolicCosine(_ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        try finite(Double.cosh(x), label, "\(x)")
    }

    /// The hyperbolic tangent, between −1 and 1.
    static func hyperbolicTangent(_ x: Double, _ label: PushInstruction) throws(Refusal) -> Double {
        Double.tanh(try finite(x, label, "\(x)"))
    }
}
