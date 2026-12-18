//
//  Lifted Arithmetic.swift
//  Plunge
//
//  A scalar instruction of one argument applied to every element of a vector
//  (2026-12-18).
//
//  Asked for by the search's rewriting of evolved code, which looks for a loop
//  over a vector that one instruction could replace. `.vecIntAbs` is `.intAbs`
//  on every element, and `.vecDoubleCeil` is `.doubleCeil`. Every instruction
//  of one int or one double that gives another has one: the absolute value,
//  the negation and the sign for both, and for doubles the square root, the
//  exponential, the logarithm and the three roundings.
//
//  The vector is taken, as the scalar takes its argument. An element the scalar
//  would refuse refuses the whole, naming its index, so the two agree on what
//  they refuse as well as on what they give: both call one definition
//  (`IntArithmetic`, `DoubleArithmetic`).
//
//  **Each is a map with its function already chosen.** `.doubleCeil` with
//  nothing to work on leaves itself on `.function`, and `.vecDoubleMap` applies
//  it to every element, which is the same vector. The named form is one
//  instruction where that is two that must meet, and it does not depend on what
//  else is on `.function`. The lift table (`InstructionLift`) records the
//  equivalence, so a search can rewrite either into the other.
//

nonisolated extension Interpreter {

    /// `v .label`: the vector of `op(v[i])`. `what` says what is done to every
    /// element, and `refuses` when, if ever.
    static func elementwiseUnary<V: VectorItem>(
        _ label: PushInstruction, _ type: V.Type, _ what: String, refuses: String,
        _ op: @escaping @Sendable (V.Element, PushInstruction) throws(Refusal) -> V.Element
    ) -> Behavior {
        Behavior.operation(label, takes: V.self, gives: V.self) { v throws(Refusal) in
            try ScalarConversion.each(v) { element throws(Refusal) in try op(element, label) }
        }
        .described("\(what) of a \(V.pushStack.noun); refuses \(refuses), naming the index.")
    }

    // MARK: - Ints

    static let vecIntAbs_Behavior =
        elementwiseUnary(.vecIntAbs, VecIntItem.self, "Takes the absolute value of every element",
                         refuses: "when one is the most negative int, whose absolute value overflows",
                         IntArithmetic.magnitude)
    static let vecIntNegate_Behavior =
        elementwiseUnary(.vecIntNegate, VecIntItem.self, "Negates every element",
                         refuses: "when one is the most negative int, whose negation overflows",
                         IntArithmetic.negated)
    /// The sign of an int is never refused, so this one cannot refuse either.
    static let vecIntSign_Behavior =
        Behavior.operation(.vecIntSign, takes: VecIntItem.self, gives: VecIntItem.self) { v in v.map { $0.signum() } }
        .described("Gives the sign of every element of a vector of ints: −1, 0 or 1.")

    // MARK: - Doubles

    private static let nonFinite = "a non-finite element"

    static let vecDoubleAbs_Behavior =
        elementwiseUnary(.vecDoubleAbs, VecDoubleItem.self, "Takes the absolute value of every element",
                         refuses: nonFinite, DoubleArithmetic.magnitude)
    static let vecDoubleNegate_Behavior =
        elementwiseUnary(.vecDoubleNegate, VecDoubleItem.self, "Negates every element",
                         refuses: nonFinite, DoubleArithmetic.negated)
    static let vecDoubleSign_Behavior =
        elementwiseUnary(.vecDoubleSign, VecDoubleItem.self, "Gives the sign (−1.0, 0.0 or 1.0) of every element",
                         refuses: "a NaN element", DoubleArithmetic.sign)
    static let vecDoubleSqrt_Behavior =
        elementwiseUnary(.vecDoubleSqrt, VecDoubleItem.self, "Takes the square root of every element",
                         refuses: "a negative or non-finite element", DoubleArithmetic.squareRoot)
    static let vecDoubleExp_Behavior =
        elementwiseUnary(.vecDoubleExp, VecDoubleItem.self, "Raises e to the power of every element",
                         refuses: "a result that is not finite", DoubleArithmetic.exponential)
    static let vecDoubleLog_Behavior =
        elementwiseUnary(.vecDoubleLog, VecDoubleItem.self, "Takes the natural logarithm of every element",
                         refuses: "an element that is zero, negative or non-finite", DoubleArithmetic.logarithm)
    static let vecDoubleFloor_Behavior =
        elementwiseUnary(.vecDoubleFloor, VecDoubleItem.self, "Rounds down every element",
                         refuses: nonFinite, DoubleArithmetic.floor)
    static let vecDoubleCeil_Behavior =
        elementwiseUnary(.vecDoubleCeil, VecDoubleItem.self, "Rounds up every element",
                         refuses: nonFinite, DoubleArithmetic.ceiling)
    static let vecDoubleRound_Behavior =
        elementwiseUnary(.vecDoubleRound, VecDoubleItem.self,
                         "Rounds to the nearest whole number, halves away from zero, every element",
                         refuses: nonFinite, DoubleArithmetic.rounded)

    static let liftedArithmeticBehaviors: [PushInstruction: Behavior] = [
        .vecIntAbs: vecIntAbs_Behavior, .vecIntNegate: vecIntNegate_Behavior, .vecIntSign: vecIntSign_Behavior,
        .vecDoubleAbs: vecDoubleAbs_Behavior, .vecDoubleNegate: vecDoubleNegate_Behavior,
        .vecDoubleSign: vecDoubleSign_Behavior, .vecDoubleSqrt: vecDoubleSqrt_Behavior,
        .vecDoubleExp: vecDoubleExp_Behavior, .vecDoubleLog: vecDoubleLog_Behavior,
        .vecDoubleFloor: vecDoubleFloor_Behavior, .vecDoubleCeil: vecDoubleCeil_Behavior,
        .vecDoubleRound: vecDoubleRound_Behavior
    ]
}
