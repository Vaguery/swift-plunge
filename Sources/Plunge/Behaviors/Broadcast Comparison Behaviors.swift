//
//  Broadcast Comparison Behaviors.swift
//  Plunge
//
//  Every element of a collection compared with one value, giving a vector of
//  bools. Moved out of `Elementwise Behaviors.swift` on 2026-12-23, when "at
//  least" and "at most" joined the first three relations.
//

nonisolated extension Interpreter {

    // MARK: - Broadcast comparisons
    //
    // Every element compared with one scalar (2026-12-18): the comparisons the
    // broadcast twins left out, so that a vector of bools can be made against one
    // value and not only against another vector. They read and leave both
    // arguments, as the `Each` comparisons do, and compare as those do
    // (`VectorItem.key`). A string is compared with a char, in Unicode order.
    //
    // At first only the three relations `Each` has, since `.vecBoolNot` gives the
    // other three. "At least" and "at most" were added on 2026-12-23: running the
    // planning note's sketches, Spin Words wanted "five or more" and had to write
    // `4 .vecIntGTInt`. Each is one token for two, under "redundancy is fine".

    /// `v k .label`: the vector of whether `v[i]` stands in `relation` to `k`,
    /// both read and left.
    static func broadcastComparison<V: VectorItem>(
        _ label: PushInstruction, _ type: V.Type, _ relation: (words: String, formula: String),
        _ holds: @escaping @Sendable (V.Key, V.Key) -> Bool
    ) -> Behavior {
        Behavior.operation(label, reads: V.self, V.Scalar.self, gives: VecBoolItem.self) { v, k in
            let key = V.key(k)
            return v.map { holds(V.key($0), key) }
        }
        .described("Pushes whether each element is \(relation.words) one \(V.Scalar.pushStack.noun): `v k .\(label)` "
                   + "gives \(relation.formula) for each element, where v is the top \(V.pushStack.noun) and k the "
                   + "top \(V.Scalar.pushStack.noun); leaves both.")
    }

    /// `s c .label`: the vector of whether each char of `s` stands in `relation`
    /// to `c`, both read and left.
    static func charComparison(
        _ label: PushInstruction, _ relation: (words: String, formula: String),
        _ holds: @escaping @Sendable (Character, Character) -> Bool
    ) -> Behavior {
        Behavior.operation(label, reads: StringItem.self, CharItem.self, gives: VecBoolItem.self) { s, c in
            s.map { holds($0, c) }
        }
        .described("Pushes whether each char of a string is \(relation.words) one char: `s c .\(label)` gives "
                   + "\(relation.formula) for each char, in Unicode order; leaves both.")
    }

    static let equalTo = (words: "equal to", formula: "v[i] = k")
    static let lessThan = (words: "less than", formula: "v[i] < k")
    static let greaterThan = (words: "greater than", formula: "v[i] > k")
    static let atMost = (words: "less than or equal to", formula: "v[i] ≤ k")
    static let atLeast = (words: "greater than or equal to", formula: "v[i] ≥ k")

    static let vecIntEqInt_Behavior = broadcastComparison(.vecIntEqInt, VecIntItem.self, equalTo) { $0 == $1 }
    static let vecIntLTInt_Behavior = broadcastComparison(.vecIntLTInt, VecIntItem.self, lessThan) { $0 < $1 }
    static let vecIntGTInt_Behavior = broadcastComparison(.vecIntGTInt, VecIntItem.self, greaterThan) { $0 > $1 }
    static let vecDoubleEqDouble_Behavior =
        broadcastComparison(.vecDoubleEqDouble, VecDoubleItem.self, equalTo) { $0 == $1 }
    static let vecDoubleLTDouble_Behavior =
        broadcastComparison(.vecDoubleLTDouble, VecDoubleItem.self, lessThan) { $0 < $1 }
    static let vecDoubleGTDouble_Behavior =
        broadcastComparison(.vecDoubleGTDouble, VecDoubleItem.self, greaterThan) { $0 > $1 }
    static let vecStringEqString_Behavior =
        broadcastComparison(.vecStringEqString, VecStringItem.self, equalTo) { $0 == $1 }
    static let vecStringLTString_Behavior =
        broadcastComparison(.vecStringLTString, VecStringItem.self, lessThan) { $0 < $1 }
    static let vecStringGTString_Behavior =
        broadcastComparison(.vecStringGTString, VecStringItem.self, greaterThan) { $0 > $1 }
    static let stringEqChar_Behavior = charComparison(.stringEqChar, equalTo) { $0 == $1 }
    static let stringLTChar_Behavior = charComparison(.stringLTChar, lessThan) { $0 < $1 }
    static let stringGTChar_Behavior = charComparison(.stringGTChar, greaterThan) { $0 > $1 }

    static let vecIntLTEInt_Behavior = broadcastComparison(.vecIntLTEInt, VecIntItem.self, atMost) { $0 <= $1 }
    static let vecIntGTEInt_Behavior = broadcastComparison(.vecIntGTEInt, VecIntItem.self, atLeast) { $0 >= $1 }
    static let vecDoubleLTEDouble_Behavior =
        broadcastComparison(.vecDoubleLTEDouble, VecDoubleItem.self, atMost) { $0 <= $1 }
    static let vecDoubleGTEDouble_Behavior =
        broadcastComparison(.vecDoubleGTEDouble, VecDoubleItem.self, atLeast) { $0 >= $1 }
    static let vecStringLTEString_Behavior =
        broadcastComparison(.vecStringLTEString, VecStringItem.self, atMost) { $0 <= $1 }
    static let vecStringGTEString_Behavior =
        broadcastComparison(.vecStringGTEString, VecStringItem.self, atLeast) { $0 >= $1 }
    static let stringLTEChar_Behavior = charComparison(.stringLTEChar, atMost) { $0 <= $1 }
    static let stringGTEChar_Behavior = charComparison(.stringGTEChar, atLeast) { $0 >= $1 }

    // MARK: - The family

    static let broadcastComparisonBehaviors: [PushInstruction: Behavior] = [
        .vecIntEqInt: vecIntEqInt_Behavior, .vecIntLTInt: vecIntLTInt_Behavior, .vecIntGTInt: vecIntGTInt_Behavior,
        .vecDoubleEqDouble: vecDoubleEqDouble_Behavior, .vecDoubleLTDouble: vecDoubleLTDouble_Behavior,
        .vecDoubleGTDouble: vecDoubleGTDouble_Behavior,
        .vecStringEqString: vecStringEqString_Behavior, .vecStringLTString: vecStringLTString_Behavior,
        .vecStringGTString: vecStringGTString_Behavior,
        .stringEqChar: stringEqChar_Behavior, .stringLTChar: stringLTChar_Behavior,
        .stringGTChar: stringGTChar_Behavior,
        .vecIntLTEInt: vecIntLTEInt_Behavior, .vecIntGTEInt: vecIntGTEInt_Behavior,
        .vecDoubleLTEDouble: vecDoubleLTEDouble_Behavior, .vecDoubleGTEDouble: vecDoubleGTEDouble_Behavior,
        .vecStringLTEString: vecStringLTEString_Behavior, .vecStringGTEString: vecStringGTEString_Behavior,
        .stringLTEChar: stringLTEChar_Behavior, .stringGTEChar: stringGTEChar_Behavior
    ]
}
