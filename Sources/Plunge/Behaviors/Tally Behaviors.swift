//
//  Tally Behaviors.swift
//  Plunge
//
//  How many of each (2026-12-20).
//
//  - **`v keys .vecIntOccurrencesOfAll`** gives, for each element of keys, how
//    many times it occurs in v, as a vector of ints. It is `.vecIntOccurrencesOf`
//    for several values at once, as `IndexOfAll` is `IndexOf`, so it is in the
//    lift table with them. The answer is as long as the keys, whatever v holds:
//    two tallies over the same keys line up, which a pairwise minimum or a
//    comparison needs. A key that is absent counts 0, so it never refuses.
//    There is one for each collection; on strings it counts letters against an
//    alphabet.
//  - **`v .vecIntTally`** gives how many times each of 0, 1, …, up to the
//    largest element occurs. It is the tally over the keys `0 … max`, with no
//    keys to supply. `[2, 0, 2, 2]` gives `[1, 0, 3]`. Replicating the positions
//    of a tally by the tally gives the vector back, sorted.
//
//  **A negative element is not counted** by a tally (the maintainer's ruling,
//  2026-12-20): the question is "how many of each number from 0 up", and a
//  negative number is not one of those. A vector with nothing from 0 up gives
//  an empty tally.
//
//  `OccurrencesOfAll` reads both and leaves them, as the lookups do. `Tally`
//  takes its vector, as `Frequencies` does, and refuses a largest element that
//  would make the tally longer than the size limit.
//

nonisolated extension Interpreter {

    /// How many times each key occurs.
    static func occurrences<K: Hashable>(_ keys: some Sequence<K>) -> [K: Int] {
        var counts: [K: Int] = [:]
        for key in keys { counts[key, default: 0] += 1 }
        return counts
    }

    static func occurrencesOfAllBehavior<V: VectorItem>(_ label: PushInstruction, _ type: V.Type) -> Behavior {
        Behavior.operation(label, reads: V.self, V.self, gives: VecIntItem.self) { v, keys in
            let counts = occurrences(v.lazy.map(V.key))
            return keys.map { counts[V.key($0), default: 0] }
        }
        .described("Counts several values: `v keys .\(label)` gives, for each element of keys, how many elements of "
                   + "v equal it, as a vector of ints, where keys is the top \(V.pushStack.noun) and v the next one "
                   + "below it; one that is absent counts 0; leaves both.")
    }

    static let vecBoolOccurrencesOfAll_Behavior = occurrencesOfAllBehavior(.vecBoolOccurrencesOfAll, VecBoolItem.self)
    static let vecIntOccurrencesOfAll_Behavior = occurrencesOfAllBehavior(.vecIntOccurrencesOfAll, VecIntItem.self)
    static let vecDoubleOccurrencesOfAll_Behavior =
        occurrencesOfAllBehavior(.vecDoubleOccurrencesOfAll, VecDoubleItem.self)
    static let vecStringOccurrencesOfAll_Behavior =
        occurrencesOfAllBehavior(.vecStringOccurrencesOfAll, VecStringItem.self)
    static let stringOccurrencesOfAll_Behavior =
        Behavior.operation(.stringOccurrencesOfAll, reads: StringItem.self, StringItem.self,
                           gives: VecIntItem.self) { s, keys in
            let counts = occurrences(s)
            return keys.map { counts[$0, default: 0] }
        }
        .described("Counts several chars: `s keys .stringOccurrencesOfAll` gives, for each char of keys, how many "
                   + "times it occurs in s, as a vector of ints, where keys is the top string and s the next one "
                   + "below it; one that is absent counts 0; leaves both.")

    static let vecIntTally_Behavior =
        Behavior.operation(.vecIntTally, takes: VecIntItem.self, gives: VecIntItem.self) { v throws(Refusal) in
            guard let largest = v.max(), largest >= 0 else { return [] }
            try checkSize(largest == Int.max ? Int.max : largest + 1, .vecIntTally)
            var tally = [Int](repeating: 0, count: largest + 1)
            for element in v where element >= 0 { tally[element] += 1 }
            return tally
        }
        .described("Counts each number from 0 up: `v .vecIntTally` gives how many elements of v equal 0, 1, …, up to "
                   + "its largest element, as a vector of ints one longer than that element; a negative element is "
                   + "not counted, and with none from 0 up the tally is empty; refuses a tally over the size limit.")

    static let tallyBehaviors: [PushInstruction: Behavior] = [
        .vecBoolOccurrencesOfAll: vecBoolOccurrencesOfAll_Behavior,
        .vecIntOccurrencesOfAll: vecIntOccurrencesOfAll_Behavior,
        .vecDoubleOccurrencesOfAll: vecDoubleOccurrencesOfAll_Behavior,
        .vecStringOccurrencesOfAll: vecStringOccurrencesOfAll_Behavior,
        .stringOccurrencesOfAll: stringOccurrencesOfAll_Behavior,
        .vecIntTally: vecIntTally_Behavior
    ]
}
