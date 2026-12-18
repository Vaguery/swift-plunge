//
//  Lifted Arithmetic.swift
//  Plunge
//
//  A scalar instruction of one argument applied to every element of a vector
//  (2026-12-18).
//
//  Asked for by the search's rewriting of evolved code, which looks for a loop
//  over a vector that one instruction could replace. `.vecIntAbs` is `.intAbs`
//  on every element, and `.vecDoubleAbs` is `.doubleAbs`.
//
//  The vector is taken, as the scalar takes its argument. An element the scalar
//  would refuse refuses the whole, naming its index, so the two agree on what
//  they refuse as well as on what they give: both call one definition
//  (`IntArithmetic.magnitude`, `DoubleArithmetic.magnitude`).
//

nonisolated extension Interpreter {

    /// `v .label`: the vector of `op(v[i])`.
    static func elementwiseUnary<V: VectorItem>(
        _ label: PushInstruction, _ type: V.Type, _ verb: String, refuses: String,
        _ op: @escaping @Sendable (V.Element, PushInstruction) throws(Refusal) -> V.Element
    ) -> Behavior {
        Behavior.operation(label, takes: V.self, gives: V.self) { v throws(Refusal) in
            try ScalarConversion.each(v) { element throws(Refusal) in try op(element, label) }
        }
        .described("\(verb) of every element of a \(V.pushStack.noun); refuses \(refuses), naming the index.")
    }

    static let vecIntAbs_Behavior =
        elementwiseUnary(.vecIntAbs, VecIntItem.self, "Takes the absolute value",
                         refuses: "when one is the most negative int, whose absolute value overflows",
                         IntArithmetic.magnitude)
    static let vecDoubleAbs_Behavior =
        elementwiseUnary(.vecDoubleAbs, VecDoubleItem.self, "Takes the absolute value",
                         refuses: "a non-finite element", DoubleArithmetic.magnitude)

    static let liftedArithmeticBehaviors: [PushInstruction: Behavior] = [
        .vecIntAbs: vecIntAbs_Behavior, .vecDoubleAbs: vecDoubleAbs_Behavior
    ]
}
