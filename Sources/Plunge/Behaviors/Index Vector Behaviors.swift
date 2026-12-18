//
//  Index Vector Behaviors.swift
//  Plunge
//
//  Positions as values: vectors of ints that say where in a collection
//  (2026-12-18).
//
//  A position was a single int: `.vecIntIndexOf` gives the first place a value
//  occurs, `.vecIntNth` takes the element at one place. A vector of positions
//  says several places at once, and is an ordinary `vecInt` that a program can
//  compute with, keep and reuse.
//
//  - **`.vecIntIndices`** gives every position of a collection, `[0, 1, …, n − 1]`.
//  - **`v x .vecIntIndicesOf`** gives every position where x occurs in v. The
//    language had the first (`IndexOf`), the last (`LastIndexOf`) and the count
//    (`OccurrencesOf`); this is all of them, in order.
//
//  Both read and leave their arguments, as the single-position lookups do. Where
//  `IndexOf` refuses a value that is absent, `IndicesOf` gives an empty vector:
//  "nowhere" is a true answer to "where", as 0 is to "how many".
//

nonisolated extension Interpreter {

    static func indicesBehavior<V: VectorItem>(_ label: PushInstruction, _ type: V.Type) -> Behavior {
        Behavior.operation(label, reads: V.self, gives: VecIntItem.self) { v in Array(v.indices) }
        .described("Pushes every position of a \(V.pushStack.noun), 0 up to one less than its length, as a "
                   + "vector of ints, leaving the \(V.pushStack.noun); an empty one gives an empty vector.")
    }

    /// `v x .label`: every position of `x` in `v`, compared as the vector's other
    /// lookups compare (`VectorItem.key`).
    static func indicesOfBehavior<V: VectorItem>(_ label: PushInstruction, _ type: V.Type) -> Behavior {
        Behavior.operation(label, reads: V.self, V.Scalar.self, gives: VecIntItem.self) { v, x in
            let key = V.key(x)
            return v.indices.filter { V.key(v[$0]) == key }
        }
        .described("Finds every x: `v x .\(label)` gives the positions of all its occurrences, in order, as a "
                   + "vector of ints, leaving both; an empty vector when x is absent.")
    }

    static let vecBoolIndices_Behavior = indicesBehavior(.vecBoolIndices, VecBoolItem.self)
    static let vecIntIndices_Behavior = indicesBehavior(.vecIntIndices, VecIntItem.self)
    static let vecDoubleIndices_Behavior = indicesBehavior(.vecDoubleIndices, VecDoubleItem.self)
    static let vecStringIndices_Behavior = indicesBehavior(.vecStringIndices, VecStringItem.self)
    static let stringIndices_Behavior =
        Behavior.operation(.stringIndices, reads: StringItem.self, gives: VecIntItem.self) { s in
            Array(0..<s.count)
        }
        .described("Pushes every position of a string's chars, 0 up to one less than its length, as a vector of "
                   + "ints, leaving the string; an empty one gives an empty vector.")

    static let vecBoolIndicesOf_Behavior = indicesOfBehavior(.vecBoolIndicesOf, VecBoolItem.self)
    static let vecIntIndicesOf_Behavior = indicesOfBehavior(.vecIntIndicesOf, VecIntItem.self)
    static let vecDoubleIndicesOf_Behavior = indicesOfBehavior(.vecDoubleIndicesOf, VecDoubleItem.self)
    static let vecStringIndicesOf_Behavior = indicesOfBehavior(.vecStringIndicesOf, VecStringItem.self)
    static let stringIndicesOf_Behavior =
        Behavior.operation(.stringIndicesOf, reads: StringItem.self, CharItem.self, gives: VecIntItem.self) { s, c in
            s.enumerated().filter { $0.element == c }.map(\.offset)
        }
        .described("Finds every c: `s c .stringIndicesOf` gives the positions of all its occurrences, in order, "
                   + "as a vector of ints, leaving both; an empty vector when c is absent.")


    // MARK: - The family

    static let indexVectorBehaviors: [PushInstruction: Behavior] = [
        .vecBoolIndices: vecBoolIndices_Behavior, .vecIntIndices: vecIntIndices_Behavior,
        .vecDoubleIndices: vecDoubleIndices_Behavior, .vecStringIndices: vecStringIndices_Behavior,
        .stringIndices: stringIndices_Behavior,
        .vecBoolIndicesOf: vecBoolIndicesOf_Behavior, .vecIntIndicesOf: vecIntIndicesOf_Behavior,
        .vecDoubleIndicesOf: vecDoubleIndicesOf_Behavior, .vecStringIndicesOf: vecStringIndicesOf_Behavior,
        .stringIndicesOf: stringIndicesOf_Behavior
    ]
}
