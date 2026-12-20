//
//  DivMod Behaviors.swift
//  Plunge
//
//  One division, both of its answers (2026-12-20): `a b .intDivMod` gives the
//  quotient and then the remainder, which ends on top. `.doubleDivMod` is the
//  same for doubles.
//
//  - **Each answer is its own instruction's.** The quotient is what `.intQuot`
//    gives (truncated toward zero) and the remainder what `.intMod` gives (the
//    sign of a), from the same definitions, so a is the quotient times b, plus
//    the remainder. It refuses where either of them refuses, and then gives
//    neither.
//  - **The remainder on top** is what a chain from large units to small wants:
//    `n 25 .intDivMod 10 .intDivMod 5 .intDivMod` leaves the counts of three
//    coins and what is left over. It is also what a carry wants: the remainder
//    is the finished digit, to be moved away, and the quotient under it is the
//    carry, next to the following digit.
//  - **Two results on one stack**, so each records the selecting crux
//    (provenance law 5): the instruction, then the clean-up that leaves that one.
//

nonisolated extension Behavior {

    /// **A quotient and a remainder of two numbers of one type**, both on that
    /// type's stack: the quotient first produced and so deepest, the remainder on
    /// top. `body` receives a and b as written.
    static func dividingWithRemainder<N: ValueItem>(
        _ label: PushInstruction, of type: N.Type,
        _ body: @escaping @Sendable (N.Value, N.Value) throws(Refusal) -> (quotient: N.Value, remainder: N.Value)
    ) -> Behavior {
        typed(label, stacks: [N.pushStack, N.pushStack], reading: false, gives: N.pushStack, count: 2,
              tags: [.fallible]) { args, call, recording throws(Refusal) in
            let a = args[call.positions[0]].exactly(N.self)!.value
            let b = args[call.positions[1]].exactly(N.self)!.value
            let answers = try body(a, b)
            return [answers.quotient, answers.remainder].enumerated().map { produced, value in
                Router(N.pushStack, N(value, call: recording(Behavior.selecting(produced, of: 2, on: N.pushStack,
                                                                                from: call.written))))
            }
        }
    }
}

nonisolated extension Interpreter {

    static let intDivMod_Behavior =
        Behavior.dividingWithRemainder(.intDivMod, of: IntItem.self) { a, b throws(Refusal) in
            (try IntArithmetic.quot(a, b, .intDivMod), try IntArithmetic.mod(a, b, .intDivMod))
        }
        .described(
            "Divides once for both answers: `a b .intDivMod` gives the quotient, truncated toward zero, and then the"
            + " remainder, with the sign of a, on top; refuses when b is 0 or on overflow."
        )

    static let doubleDivMod_Behavior =
        Behavior.dividingWithRemainder(.doubleDivMod, of: DoubleItem.self) { a, b throws(Refusal) in
            (try DoubleArithmetic.quot(a, b, .doubleDivMod), try DoubleArithmetic.mod(a, b, .doubleDivMod))
        }
        .described(
            "Divides once for both answers: `a b .doubleDivMod` gives the whole-number quotient, truncated toward"
            + " zero, and then the remainder, with the sign of a, on top; refuses when b is 0 or on overflow."
        )

    static let divModBehaviors: [PushInstruction: Behavior] = [
        .intDivMod: intDivMod_Behavior,
        .doubleDivMod: doubleDivMod_Behavior
    ]
}
