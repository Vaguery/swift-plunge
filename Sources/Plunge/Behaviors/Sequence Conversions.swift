//
//  Sequence Conversions.swift
//  Plunge
//
//  The rest of the collection operations without functions (2026-11-12; the
//  rules are in `Sequence Behaviors.swift`): frequencies, prefix sums,
//  conversions between vector types and digits, ordering vectors of bools,
//  chunks and windows, and the root-level code operations.
//

import OrderedCollections

nonisolated extension Behavior {

    /// **Two results of different kinds from one argument** (`Frequencies`: the
    /// distinct values, then their counts). On two stacks, each records the
    /// instruction and then the pop that clears the other; on one stack, the
    /// selecting crux (provenance law 5), the first produced ending deepest.
    static func dividing<A: ValueItem, R1: ValueItem, R2: ValueItem>(
        _ label: PushInstruction,
        takes: A.Type,
        gives first: R1.Type, _ second: R2.Type,
        tags: Set<InstructionTag> = [],
        _ body: @escaping @Sendable (A.Value) -> (R1.Value, R2.Value)
    ) -> Behavior {
        typed(label, stacks: [A.pushStack], reading: false, gives: R1.pushStack,
              produces: .results([R1.pushStack, R2.pushStack]), tags: tags) { args, call, recording in
            let (a, b) = body(args[0].exactly(A.self)!.value)
            if R1.pushStack == R2.pushStack {
                return [
                    Router(R1.pushStack, R1(a, call: recording(Behavior.selecting(0, of: 2, on: R1.pushStack,
                                                                                  from: call.written)))),
                    Router(R2.pushStack, R2(b, call: recording(Behavior.selecting(1, of: 2, on: R2.pushStack,
                                                                                  from: call.written))))
                ]
            }
            let clearSecond = [InstructionItem(R2.pushStack.popInstruction)]
            let clearFirst = [InstructionItem(R1.pushStack.popInstruction)]
            return [
                Router(R1.pushStack, R1(a, call: recording(call.recorded(producing: R1.pushStack,
                                                                         after: clearSecond)))),
                Router(R2.pushStack, R2(b, call: recording(call.recorded(producing: R2.pushStack,
                                                                         after: clearFirst))))
            ]
        }
    }
}

nonisolated extension Interpreter {

    // MARK: - Frequencies

    /// The distinct elements in order, and how many times each occurs.
    static func tally<E, K: Hashable>(_ values: [E], key: (E) -> K, by precedes: (E, E) -> Bool) -> ([E], [Int]) {
        // Each element's first occurrence and its count, in order of first appearance.
        var tallied: OrderedDictionary<K, (first: E, count: Int)> = [:]
        for value in values { tallied[key(value), default: (value, 0)].count += 1 }
        let found = Array(tallied.values)
        let order = sortedPositions(found.map { $0.first }, by: precedes)
        return (order.map { found[$0].first }, order.map { found[$0].count })
    }

    static func frequenciesBehavior<V: VectorItem>(
        _ label: PushInstruction, _ type: V.Type, by precedes: @escaping @Sendable (V.Element, V.Element) -> Bool
    ) -> Behavior {
        Behavior.dividing(label, takes: V.self, gives: V.self, VecIntItem.self) { x in
            tally(x, key: V.key, by: precedes)
        }
        .described("Counts each distinct element: gives the distinct elements in ascending order, then a vector of "
                   + "ints with how many times each occurs" + (V.pushStack == .vecInt ? ", on top" : "") + ".")
    }

    static let vecBoolFrequencies_Behavior = frequenciesBehavior(.vecBoolFrequencies, VecBoolItem.self,
                                                                 by: boolPrecedes)
    static let vecIntFrequencies_Behavior = frequenciesBehavior(.vecIntFrequencies, VecIntItem.self) { $0 < $1 }
    static let vecDoubleFrequencies_Behavior = frequenciesBehavior(.vecDoubleFrequencies, VecDoubleItem.self,
                                                                   by: doublePrecedes)
    static let vecStringFrequencies_Behavior = frequenciesBehavior(.vecStringFrequencies, VecStringItem.self) {
        $0 < $1
    }

    static let stringFrequencies_Behavior =
        Behavior.dividing(.stringFrequencies, takes: StringItem.self, gives: StringItem.self, VecIntItem.self) { x in
            let (chars, counts) = tally(Array(x), key: { $0 }, by: { $0 < $1 })
            return (String(chars), counts)
        }
        .described("Counts each distinct char: gives the distinct chars in Unicode order as a string, then a vector "
                   + "of ints with how many times each occurs.")

    // MARK: - Prefix sums

    static let vecIntPrefixSums_Behavior =
        Behavior.operation(.vecIntPrefixSums, takes: VecIntItem.self, gives: VecIntItem.self) { x throws(Refusal) in
            var total = 0, sums: [Int] = []
            for value in x {
                total = try IntArithmetic.add(total, value, .vecIntPrefixSums)
                sums.append(total)
            }
            return sums
        }
        .described("Running totals: element i is the sum of elements 0 through i; refuses on overflow.")

    static let vecDoublePrefixSums_Behavior =
        Behavior.operation(.vecDoublePrefixSums, takes: VecDoubleItem.self,
                           gives: VecDoubleItem.self) { x throws(Refusal) in
            var total = 0.0, sums: [Double] = []
            for value in x {
                total = try DoubleArithmetic.add(total, value, .vecDoublePrefixSums)
                sums.append(total)
            }
            return sums
        }
        .described("Running totals: element i is the sum of elements 0 through i; refuses a total that is not "
                   + "finite.")

    // `v .vecIntAdjacentDifferences` (2026-12-20): each element less the one
    // before it, v[i + 1] − v[i], so one shorter than v. The other half of
    // `PrefixSums`: the differences of a vector's running totals are the vector
    // without its first element. `.vecIntZipAdjacent` with `.intSubtract` gives
    // the opposite sign, v[i] − v[i + 1]. Fewer than two elements give none.

    static let vecIntAdjacentDifferences_Behavior =
        Behavior.operation(.vecIntAdjacentDifferences, takes: VecIntItem.self,
                           gives: VecIntItem.self) { x throws(Refusal) in
            var differences: [Int] = []
            for index in x.indices.dropFirst() {
                differences.append(try IntArithmetic.subtract(x[index], x[index - 1], .vecIntAdjacentDifferences))
            }
            return differences
        }
        .described("Differences between neighbors: element i is v[i + 1] − v[i], so the result is one shorter "
                   + "than v; fewer than two elements give an empty vector; refuses on overflow.")

    static let vecDoubleAdjacentDifferences_Behavior =
        Behavior.operation(.vecDoubleAdjacentDifferences, takes: VecDoubleItem.self,
                           gives: VecDoubleItem.self) { x throws(Refusal) in
            var differences: [Double] = []
            for index in x.indices.dropFirst() {
                differences.append(
                    try DoubleArithmetic.subtract(x[index], x[index - 1], .vecDoubleAdjacentDifferences))
            }
            return differences
        }
        .described("Differences between neighbors: element i is v[i + 1] − v[i], so the result is one shorter "
                   + "than v; fewer than two elements give an empty vector; refuses a difference that is not "
                   + "finite.")

    // MARK: - Conversions

    static let vecDoubleFromVecInt_Behavior =
        Behavior.operation(.vecDoubleFromVecInt, takes: VecIntItem.self, gives: VecDoubleItem.self) { x in
            x.map { Double($0) }
        }
        .described("Converts every int to the nearest double.")

    static let vecIntFromVecDouble_Behavior =
        Behavior.operation(.vecIntFromVecDouble, takes: VecDoubleItem.self,
                           gives: VecIntItem.self) { x throws(Refusal) in
            var result: [Int] = []
            for (index, value) in x.enumerated() {
                guard value.isFinite, value >= Double(Int.min), value < Double(Int.max) else {
                    throw Refusal("at index \(index): Overflow in .vecIntFromVecDouble: \(value) → Int",
                                  kind: .overflow)
                }
                result.append(Int(value))
            }
            return result
        }
        .described("Converts every double, truncating toward zero; refuses one that is not finite or out of range, "
                   + "naming the index.")

    static let vecIntFromVecBool_Behavior =
        Behavior.operation(.vecIntFromVecBool, takes: VecBoolItem.self, gives: VecIntItem.self) { x in
            x.map { $0 ? 1 : 0 }
        }
        .described("Converts every bool: true is 1, false is 0.")

    static let vecIntFromInt_Behavior =
        Behavior.operation(.vecIntFromInt, takes: IntItem.self, gives: VecIntItem.self) { n in
            String(n.magnitude).compactMap { $0.wholeNumberValue }
        }
        .described("The decimal digits of an int, most significant first, ignoring its sign: `-305 .vecIntFromInt` "
                   + "gives [3, 0, 5].")

    static let intFromVecInt_Behavior =
        Behavior.operation(.intFromVecInt, takes: VecIntItem.self, gives: IntItem.self) { x throws(Refusal) in
            var total = 0
            for digit in x {
                total = try IntArithmetic.add(IntArithmetic.multiply(total, 10, .intFromVecInt), digit, .intFromVecInt)
            }
            return total
        }
        .described("Reads a vector of ints as decimal digits, most significant first: [3, 0, 5] gives 305 (any "
                   + "int counts as a digit's value); an empty vector gives 0; refuses on overflow.")

    // MARK: - Ordering vectors of bools

    static let vecBoolLT_Behavior =
        Behavior.operation(.vecBoolLT, reads: VecBoolItem.self, VecBoolItem.self, gives: BoolItem.self) { a, b in
            a.lexicographicallyPrecedes(b, by: boolPrecedes)
        }
        .described("Compares lexicographically, false before true, leaving both: `a b .vecBoolLT` gives a < b.")
    static let vecBoolLTE_Behavior =
        Behavior.operation(.vecBoolLTE, reads: VecBoolItem.self, VecBoolItem.self, gives: BoolItem.self) { a, b in
            !b.lexicographicallyPrecedes(a, by: boolPrecedes)
        }
        .described("Compares lexicographically, false before true, leaving both: `a b .vecBoolLTE` gives a ≤ b.")
    static let vecBoolGT_Behavior =
        Behavior.operation(.vecBoolGT, reads: VecBoolItem.self, VecBoolItem.self, gives: BoolItem.self) { a, b in
            b.lexicographicallyPrecedes(a, by: boolPrecedes)
        }
        .described("Compares lexicographically, false before true, leaving both: `a b .vecBoolGT` gives a > b.")
    static let vecBoolGTE_Behavior =
        Behavior.operation(.vecBoolGTE, reads: VecBoolItem.self, VecBoolItem.self, gives: BoolItem.self) { a, b in
            !a.lexicographicallyPrecedes(b, by: boolPrecedes)
        }
        .described("Compares lexicographically, false before true, leaving both: `a b .vecBoolGTE` gives a ≥ b.")
    static let vecBoolMax_Behavior =
        extremeBehavior(.vecBoolMax, making: VecBoolItem.self, greatest: true, by: boolPrecedes)
    static let vecBoolMin_Behavior =
        extremeBehavior(.vecBoolMin, making: VecBoolItem.self, greatest: false, by: boolPrecedes)

    // MARK: - Chunks and windows

    /// The start and length of each piece: consecutive chunks of `size`, or
    /// every window of `size` (sliding by one).
    static func pieces(_ count: Int, size: Int, sliding: Bool) -> [(start: Int, length: Int)] {
        let size = max(1, size)
        if sliding {
            guard count >= size else { return [] }
            return (0...(count - size)).map { ($0, size) }
        }
        return stride(from: 0, to: count, by: size).map { ($0, min(size, count - $0)) }
    }

    /// `v n .label`: the pieces of `v`, as a code block of vectors.
    static func piecesBehavior<V: VectorItem>(_ label: PushInstruction, _ type: V.Type, sliding: Bool) -> Behavior {
        Behavior.operation(label, takes: V.self, IntItem.self, gives: CodeItem.self) { x, n throws(Refusal) in
            let parts = pieces(x.count, size: n, sliding: sliding)
            try checkSize(parts.reduce(0) { $0 + $1.length }, label)
            return parts.map { V(Array(x[$0.start ..< $0.start + $0.length]), call: []) }
        }
        .described(sliding
                   ? "Every window: `v n .\(label)` gives a code block of the vectors of n consecutive elements, " +
                       "sliding by one (none when n exceeds the length; n below 1 counts as 1); refuses a result " +
                       "over the size limit."
                   : "Chunks: `v n .\(label)` gives a code block of the vectors of n consecutive elements, the last " +
                       "possibly shorter (n below 1 counts as 1).")
    }

    static let vecBoolChunks_Behavior = piecesBehavior(.vecBoolChunks, VecBoolItem.self, sliding: false)
    static let vecIntChunks_Behavior = piecesBehavior(.vecIntChunks, VecIntItem.self, sliding: false)
    static let vecDoubleChunks_Behavior = piecesBehavior(.vecDoubleChunks, VecDoubleItem.self, sliding: false)
    static let vecStringChunks_Behavior = piecesBehavior(.vecStringChunks, VecStringItem.self, sliding: false)
    static let vecBoolWindows_Behavior = piecesBehavior(.vecBoolWindows, VecBoolItem.self, sliding: true)
    static let vecIntWindows_Behavior = piecesBehavior(.vecIntWindows, VecIntItem.self, sliding: true)
    static let vecDoubleWindows_Behavior = piecesBehavior(.vecDoubleWindows, VecDoubleItem.self, sliding: true)
    static let vecStringWindows_Behavior = piecesBehavior(.vecStringWindows, VecStringItem.self, sliding: true)

    /// `v .vecXPairs` (2026-12-15): an unplayed iterator over every pair (v[a],
    /// v[b]), a < b, each a two-element vector, (v[0], v[1]) first: Ruby's
    /// `combination(2)`, for patterns over every pair. An iterator rather than
    /// every pair pushed at once (the maintainer, 2026-12-15): the order is fixed
    /// and each pair is worked out from the cursor alone, so a pass delivers one
    /// within the step budget, `.iteratorSetCounter` fast-forwards, and
    /// `.codeFromIterator` collects them, within the size limit. Refuses fewer
    /// than two elements, which leave nothing to emit.
    static func pairsBehavior<V: VectorItem>(_ label: PushInstruction, _ type: V.Type) -> Behavior {
        Behavior(label, requires: [.takes(V.pushStack)], tags: [.fallible], behaviorClass: .operation,
                 body: .values { a, recording in
            var iterator = IteratorItem(kind: .pairs, origin: a[0], body: nil, emits: true)
            iterator.call = recording(iterator.reconstruction())
            return iteratorBuilt(iterator, by: label, recording)
        }, produces: .results([.iterator]))
        .described("Every pair: `v .\(label)` builds an unplayed iterator whose pass i emits the ith pair (v[a], "
                   + "v[b]), a < b, as a two-element vector, (v[0], v[1]) first; refuses fewer than two elements.")
    }

    static let vecBoolPairs_Behavior = pairsBehavior(.vecBoolPairs, VecBoolItem.self)
    static let vecIntPairs_Behavior = pairsBehavior(.vecIntPairs, VecIntItem.self)
    static let vecDoublePairs_Behavior = pairsBehavior(.vecDoublePairs, VecDoubleItem.self)
    static let vecStringPairs_Behavior = pairsBehavior(.vecStringPairs, VecStringItem.self)

    static func stringPiecesBehavior(_ label: PushInstruction, sliding: Bool) -> Behavior {
        Behavior.operation(label, takes: StringItem.self, IntItem.self,
                           gives: VecStringItem.self) { x, n throws(Refusal) in
            let characters = Array(x)
            let parts = pieces(characters.count, size: n, sliding: sliding)
            try checkSize(parts.reduce(0) { $0 + $1.length }, label)
            return parts.map { String(characters[$0.start ..< $0.start + $0.length]) }
        }
        .described(sliding
                   ? "Every window: `s n .\(label)` gives the substrings of n consecutive chars, sliding by one "
                     + "(none when n exceeds the length; n below 1 counts as 1)."
                   : "Chunks: `s n .\(label)` gives the substrings of n consecutive chars, the last possibly "
                     + "shorter (n below 1 counts as 1).")
    }

    static let stringChunks_Behavior = stringPiecesBehavior(.stringChunks, sliding: false)
    static let stringWindows_Behavior = stringPiecesBehavior(.stringWindows, sliding: true)

    // MARK: - Code, at the root

    static let codeReverseRoot_Behavior =
        Behavior.operation(.codeReverseRoot, takes: CodeItem.self, gives: CodeItem.self) { x in Array(x.reversed()) }
        .described("Reverses the order of a code block's root items.")

    static let codeFirstRoot_Behavior =
        Behavior.operation(.codeFirstRoot, takes: CodeItem.self, gives: CodeItem.self) { x throws(Refusal) in
            guard let first = x.first else {
                throw Refusal("Empty block in .codeFirstRoot", kind: .emptyCollection)
            }
            return boxedPointContents(first)
        }
        .described("Takes a code block's first root item as a code block; a leaf comes boxed as `( x )`; refuses an " +
            "empty code block.")

    static let codeLastRoot_Behavior =
        Behavior.operation(.codeLastRoot, takes: CodeItem.self, gives: CodeItem.self) { x throws(Refusal) in
            guard let last = x.last else {
                throw Refusal("Empty block in .codeLastRoot", kind: .emptyCollection)
            }
            return boxedPointContents(last)
        }
        .described("Takes a code block's last root item as a code block; a leaf comes boxed as `( x )`; refuses an " +
            "empty code block.")

    static let codeTakeRoot_Behavior =
        Behavior.operation(.codeTakeRoot, takes: CodeItem.self, IntItem.self, gives: CodeItem.self) { x, n in
            Array(x.prefix(max(0, n)))
        }
        .described("Keeps the front: `( … ) n .codeTakeRoot` gives the first n root items, n clamped to 0 through "
                   + "the length.")

    static let codeDropRoot_Behavior =
        Behavior.operation(.codeDropRoot, takes: CodeItem.self, IntItem.self, gives: CodeItem.self) { x, n in
            Array(x.dropFirst(max(0, n)))
        }
        .described("Drops the front: `( … ) n .codeDropRoot` removes the first n root items, n clamped to 0 "
                   + "through the length.")
}
