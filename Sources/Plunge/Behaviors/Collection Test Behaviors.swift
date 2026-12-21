//
//  Collection Test Behaviors.swift
//  Plunge
//
//  Three tests of a whole collection (2026-12-20), for the four vectors and
//  strings.
//
//  - **`.vecIntAllEqual`**: every element equals the first.
//  - **`.vecIntIsDistinct`**: no value occurs twice, so `Distinct` would remove
//    nothing.
//  - **`.vecIntIsSorted`**: no element is less than the one before it, so
//    `Sort` would change nothing. Equal neighbors pass (the maintainer's
//    ruling, 2026-12-20); strictly ascending is `IsSorted` and `IsDistinct`
//    together.
//
//  Each reads its collection and leaves it, as `Sum`, `Max` and every other
//  fact about a collection does. **An empty collection and one of a single
//  element pass all three**: there is no pair of elements to fail on.
//
//  Elements compare as the rest of the language compares them
//  (`VectorItem.key`, and the sorts' orders): every NaN is the same NaN and
//  comes after every number, +0 and −0 are equal, false comes before true,
//  strings and chars are in Unicode order.
//

nonisolated extension Interpreter {

    /// Whether every element is the first one.
    static func allEqual<K: Equatable>(_ keys: some Collection<K>) -> Bool {
        guard let first = keys.first else { return true }
        return keys.dropFirst().allSatisfy { $0 == first }
    }

    /// Whether no value occurs twice.
    static func isDistinct<K: Hashable>(_ keys: some Collection<K>) -> Bool {
        var seen = Set<K>()
        return keys.allSatisfy { seen.insert($0).inserted }
    }

    /// Whether no element comes before the one in front of it.
    static func isSorted<E>(_ values: [E], by precedes: (E, E) -> Bool) -> Bool {
        values.indices.dropFirst().allSatisfy { !precedes(values[$0], values[$0 - 1]) }
    }

    static func allEqualBehavior<V: VectorItem>(_ label: PushInstruction, _ type: V.Type) -> Behavior {
        Behavior.operation(label, reads: V.self, gives: BoolItem.self) { v in allEqual(v.map(V.key)) }
        .described("Tells whether every element of a \(V.pushStack.noun) equals the first, leaving the "
                   + "\(V.pushStack.noun); true for an empty one and for one element.")
    }

    static func isDistinctBehavior<V: VectorItem>(_ label: PushInstruction, _ type: V.Type) -> Behavior {
        Behavior.operation(label, reads: V.self, gives: BoolItem.self) { v in isDistinct(v.map(V.key)) }
        .described("Tells whether no value occurs twice in a \(V.pushStack.noun), leaving the "
                   + "\(V.pushStack.noun); true for an empty one and for one element.")
    }

    static func isSortedBehavior<V: VectorItem>(
        _ label: PushInstruction, _ type: V.Type, order: String = "",
        by precedes: @escaping @Sendable (V.Element, V.Element) -> Bool
    ) -> Behavior {
        Behavior.operation(label, reads: V.self, gives: BoolItem.self) { v in isSorted(v, by: precedes) }
        .described("Tells whether a \(V.pushStack.noun) is in ascending order\(order), equal neighbors allowed, "
                   + "leaving the \(V.pushStack.noun); true for an empty one and for one element.")
    }

    static let stringAllEqual_Behavior =
        Behavior.operation(.stringAllEqual, reads: StringItem.self, gives: BoolItem.self) { s in allEqual(s) }
        .described("Tells whether every char of a string equals the first, leaving the string; true for an empty "
                   + "one and for one char.")

    static let stringIsDistinct_Behavior =
        Behavior.operation(.stringIsDistinct, reads: StringItem.self, gives: BoolItem.self) { s in isDistinct(s) }
        .described("Tells whether no char occurs twice in a string, leaving the string; true for an empty one and "
                   + "for one char.")

    static let stringIsSorted_Behavior =
        Behavior.operation(.stringIsSorted, reads: StringItem.self, gives: BoolItem.self) { s in
            isSorted(Array(s)) { $0 < $1 }
        }
        .described("Tells whether a string's chars are in ascending Unicode order, equal neighbors allowed, "
                   + "leaving the string; true for an empty one and for one char.")

    static let collectionTestBehaviors: [PushInstruction: Behavior] = [
        .vecBoolAllEqual: allEqualBehavior(.vecBoolAllEqual, VecBoolItem.self),
        .vecIntAllEqual: allEqualBehavior(.vecIntAllEqual, VecIntItem.self),
        .vecDoubleAllEqual: allEqualBehavior(.vecDoubleAllEqual, VecDoubleItem.self),
        .vecStringAllEqual: allEqualBehavior(.vecStringAllEqual, VecStringItem.self),
        .stringAllEqual: stringAllEqual_Behavior,
        .vecBoolIsDistinct: isDistinctBehavior(.vecBoolIsDistinct, VecBoolItem.self),
        .vecIntIsDistinct: isDistinctBehavior(.vecIntIsDistinct, VecIntItem.self),
        .vecDoubleIsDistinct: isDistinctBehavior(.vecDoubleIsDistinct, VecDoubleItem.self),
        .vecStringIsDistinct: isDistinctBehavior(.vecStringIsDistinct, VecStringItem.self),
        .stringIsDistinct: stringIsDistinct_Behavior,
        .vecBoolIsSorted: isSortedBehavior(.vecBoolIsSorted, VecBoolItem.self, order: " (false before true)",
                                           by: boolPrecedes),
        .vecIntIsSorted: isSortedBehavior(.vecIntIsSorted, VecIntItem.self) { $0 < $1 },
        .vecDoubleIsSorted: isSortedBehavior(.vecDoubleIsSorted, VecDoubleItem.self,
                                             order: " (NaN after every number)", by: doublePrecedes),
        .vecStringIsSorted: isSortedBehavior(.vecStringIsSorted, VecStringItem.self, order: " (Unicode order)") {
            $0 < $1
        },
        .stringIsSorted: stringIsSorted_Behavior
    ]
}
