//
//  Lifted Min Max.swift
//  Plunge
//
//  The smaller or the larger, element by element (2026-12-20): `.intMin`,
//  `.intMax`, `.doubleMin` and `.doubleMax` across a vector.
//
//  - **With one scalar:** `v k .vecIntMaxInt` gives the larger of each element
//    and k. `v 0 .vecIntMaxInt` raises every negative element to zero, and a
//    `MinInt` after a `MaxInt` holds every element inside a range.
//  - **With a second vector:** `a b .vecIntMaxPairwise` gives the larger of
//    a[i] and b[i], the pair found by equal length as `.vecIntAdd` finds its
//    own. The name ends in `Pairwise` because the bare name is taken:
//    `.vecIntMax` is the one greatest element of a vector.
//
//  Both take their arguments, as the scalars and the lifted arithmetic do, and
//  neither refuses. A vector of doubles can hold a NaN, which a `.double` never
//  does: it counts as greater than every number, as it does wherever a vector's
//  elements are ordered (`DoubleKey`). Where two elements are equal, the one
//  kept is the one the scalar keeps, which only a zero's sign can show.
//

nonisolated extension Interpreter {

    /// The larger (or the smaller) of `a` and `b`. Of two that are equal, the
    /// larger is `a` and the smaller `b`, as `.doubleMax` and `.doubleMin` have it.
    static func extreme<E>(_ a: E, _ b: E, larger: Bool, by precedes: (E, E) -> Bool) -> E {
        larger ? (precedes(a, b) ? b : a) : (precedes(a, b) ? a : b)
    }

    private static func nanNote(_ stack: PushStack) -> String {
        stack == .double ? "; NaN counts as greater than every number" : ""
    }

    /// `v k .label`: the vector of the larger (smaller) of `v[i]` and `k`.
    static func extremeWithScalar<V: VectorItem>(
        _ label: PushInstruction, _ type: V.Type, larger: Bool,
        by precedes: @escaping @Sendable (V.Element, V.Element) -> Bool
    ) -> Behavior {
        let which = larger ? "larger" : "smaller"
        return Behavior.operation(label, takes: V.self, V.Scalar.self, gives: V.self) { v, k in
            v.map { extreme($0, k, larger: larger, by: precedes) }
        }
        .described("Keeps the \(which) of every element and one \(V.Scalar.pushStack.noun): `v k .\(label)` gives "
                   + "the \(which) of v[i] and k for each element, where v is the top \(V.pushStack.noun) and k "
                   + "the top \(V.Scalar.pushStack.noun)" + nanNote(V.Scalar.pushStack) + ".")
    }

    /// `a b .label`: the vector of the larger (smaller) of `a[i]` and `b[i]`.
    static func extremePairwise<V: VectorItem>(
        _ label: PushInstruction, _ type: V.Type, larger: Bool,
        by precedes: @escaping @Sendable (V.Element, V.Element) -> Bool
    ) -> Behavior {
        let which = larger ? "larger" : "smaller"
        return Behavior.operation(label, takes: V.self, V.self, gives: V.self,
                                  pairedBy: Behavior.sameLength) { a, b in
            zip(a, b).map { extreme($0, $1, larger: larger, by: precedes) }
        }
        .described("Keeps the \(which) element by element: `a b .\(label)` gives the \(which) of a[i] and b[i], "
                   + "where b is the top \(V.pushStack.noun) and a the first one below it of the same length (a "
                   + "miss if there is none)" + nanNote(V.Scalar.pushStack) + ".")
    }

    static let liftedMinMaxBehaviors: [PushInstruction: Behavior] = [
        .vecIntMinInt: extremeWithScalar(.vecIntMinInt, VecIntItem.self, larger: false, by: <),
        .vecIntMaxInt: extremeWithScalar(.vecIntMaxInt, VecIntItem.self, larger: true, by: <),
        .vecDoubleMinDouble: extremeWithScalar(.vecDoubleMinDouble, VecDoubleItem.self, larger: false,
                                               by: doublePrecedes),
        .vecDoubleMaxDouble: extremeWithScalar(.vecDoubleMaxDouble, VecDoubleItem.self, larger: true,
                                               by: doublePrecedes),
        .vecIntMinPairwise: extremePairwise(.vecIntMinPairwise, VecIntItem.self, larger: false, by: <),
        .vecIntMaxPairwise: extremePairwise(.vecIntMaxPairwise, VecIntItem.self, larger: true, by: <),
        .vecDoubleMinPairwise: extremePairwise(.vecDoubleMinPairwise, VecDoubleItem.self, larger: false,
                                               by: doublePrecedes),
        .vecDoubleMaxPairwise: extremePairwise(.vecDoubleMaxPairwise, VecDoubleItem.self, larger: true,
                                               by: doublePrecedes)
    ]
}
