//
//  Fixed Values.swift
//  Plunge
//
//  Operations that take nothing and push one fixed value: the numbers the
//  language names (`.doublePi`, `.doubleE`, `.doublePhi`).
//
//      Behavior.fixedValue(.doublePi, gives: DoubleItem.self, DoubleArithmetic.pi)
//
//  Such an instruction is not a constant: a constant's value belongs to an
//  individual (`.constant(3)`), and this one belongs to the language.
//

nonisolated extension Behavior {

    /// An instruction that **takes nothing and pushes one fixed value**. It has
    /// no requirement, so it never starves. Its result's history is the
    /// instruction alone, so its crux is one token long and replays to the same
    /// value.
    static func fixedValue<R: ValueItem>(
        _ label: PushInstruction,
        gives: R.Type,
        _ value: R.Value
    ) -> Behavior where R.Value: Sendable {
        typed(label, stacks: [], reading: false, gives: R.pushStack, tags: []) { _, call, recording in
            [Router(R.pushStack, R(value, call: recording(call.recorded(producing: R.pushStack))))]
        }
    }
}
