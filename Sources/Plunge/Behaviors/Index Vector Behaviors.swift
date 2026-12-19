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
//  - **`v p .vecIntGather`** takes the elements of v at the positions in p, in
//    p's order: `[10, 20, 30] [2, 0, 0]` gives `[30, 10, 10]`. A position may
//    repeat or be left out, so the result is as long as p, not as v. It is
//    `Nth` at every position at once, and what makes a vector of positions
//    worth having: one of them can reorder several collections the same way.
//
//  **Gathering takes the collection and leaves the positions** (the
//  maintainer's rulings, 2026-12-18). The collection is changed, so it is
//  consumed; the positions are consulted and stay on `.vecInt` to be used
//  again, as a mask is left by `KeepWhere`. Written `v p`, "v which": the
//  collection first and what chooses from it last. Nothing is matched by
//  length, so nothing is searched for: v is the top of its stack and p the top
//  of `.vecInt`. For `.vecIntGather` both are vectors of ints, and p is the top
//  one and v the next below it.
//
//  Each position is clamped into the collection, as every index is
//  (`Position.item`). An empty collection has no positions, so gathering from
//  one refuses (`emptyCollection`) unless p is empty too, which asks for
//  nothing and gets an empty collection.
//
//  Provenance: gathering rearranges, so each element is the element that went
//  in, as a filter's and a sort's are.
//
//  - **`.vecIntGrade`** gives the positions that would sort a collection:
//    `[30, 10, 20]` grades to `[1, 2, 0]`, since element 1 comes first, then 2,
//    then 0. Gathering a collection at its own grade sorts it; gathering
//    another collection at that grade puts it in the first one's order, which
//    is how one vector is sorted by another.
//  - **`.vecIntRank`** gives each element's place in the sorted order:
//    `[30, 10, 20]` ranks as `[2, 0, 1]`. It is the grade turned inside out:
//    the grade says which element goes to each place, the rank which place
//    each element goes to.
//
//  **Grading and ranking take the collection** (the maintainer's ruling,
//  2026-12-18): they turn it into something else, as `Sort` does, and a
//  program that wants both dups it first. They order as the sorts order
//  (false before true, NaN last, strings in Unicode order) and are stable, so
//  equal elements keep their order: `[5, 5, 3]` grades to `[2, 0, 1]` and
//  ranks as `[1, 2, 0]`. No two elements share a rank.
//
//  - **`t p .vecIntIndexOfAll`** looks up several values at once: for each
//    element of p, the position of its first occurrence in the table t. It is
//    `IndexOf` for every probe, and the join in vector form: the positions it
//    gives can gather from a second table that runs in step with t.
//  - **`t p .vecIntContainsEach`** gives, for each element of p, whether t
//    holds it: a mask over p.
//
//  **A probe that is absent refuses the whole lookup** (the maintainer's
//  ruling, 2026-12-18), naming its index, as `IndexOf` refuses one absent
//  value: no number stands in for "not found". `ContainsEach` is how a program
//  avoids that. It is a mask over the probes, so `KeepWhere` can drop the
//  absent ones before they are looked up. Both read and leave their arguments,
//  as `IndexOf` and `Contains` do. They are written table first and probes
//  last, and nothing is matched by length: p is the top collection and t the
//  next one below it.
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


    // MARK: - Grading and ranking

    /// The place each element goes to in stable order by `precedes`: the grade
    /// (`sortedPositions`) inverted.
    static func ranks<E>(_ values: [E], by precedes: (E, E) -> Bool) -> [Int] {
        var result = Array(repeating: 0, count: values.count)
        for (place, position) in sortedPositions(values, by: precedes).enumerated() { result[position] = place }
        return result
    }

    static func gradeBehavior<V: VectorItem>(
        _ label: PushInstruction, _ type: V.Type, by precedes: @escaping @Sendable (V.Element, V.Element) -> Bool
    ) -> Behavior {
        Behavior.operation(label, takes: V.self, gives: VecIntItem.self) { v in sortedPositions(v, by: precedes) }
        .described("Pushes the positions that would sort a \(V.pushStack.noun) ascending, stably, as a vector of "
                   + "ints, consuming it: the position of the least element first.")
    }

    static func rankBehavior<V: VectorItem>(
        _ label: PushInstruction, _ type: V.Type, by precedes: @escaping @Sendable (V.Element, V.Element) -> Bool
    ) -> Behavior {
        Behavior.operation(label, takes: V.self, gives: VecIntItem.self) { v in ranks(v, by: precedes) }
        .described("Pushes each element's place in the sorted order of a \(V.pushStack.noun), as a vector of "
                   + "ints, consuming it: 0 for the least; equal elements rank in the order they stand.")
    }

    static let vecBoolGrade_Behavior = gradeBehavior(.vecBoolGrade, VecBoolItem.self, by: boolPrecedes)
    static let vecIntGrade_Behavior = gradeBehavior(.vecIntGrade, VecIntItem.self) { $0 < $1 }
    static let vecDoubleGrade_Behavior = gradeBehavior(.vecDoubleGrade, VecDoubleItem.self, by: doublePrecedes)
    static let vecStringGrade_Behavior = gradeBehavior(.vecStringGrade, VecStringItem.self) { $0 < $1 }
    static let stringGrade_Behavior =
        Behavior.operation(.stringGrade, takes: StringItem.self, gives: VecIntItem.self) { s in
            sortedPositions(Array(s)) { $0 < $1 }
        }
        .described("Pushes the positions that would sort a string's chars in Unicode order, stably, as a vector "
                   + "of ints, consuming it: the position of the least char first.")

    static let vecBoolRank_Behavior = rankBehavior(.vecBoolRank, VecBoolItem.self, by: boolPrecedes)
    static let vecIntRank_Behavior = rankBehavior(.vecIntRank, VecIntItem.self) { $0 < $1 }
    static let vecDoubleRank_Behavior = rankBehavior(.vecDoubleRank, VecDoubleItem.self, by: doublePrecedes)
    static let vecStringRank_Behavior = rankBehavior(.vecStringRank, VecStringItem.self) { $0 < $1 }
    static let stringRank_Behavior =
        Behavior.operation(.stringRank, takes: StringItem.self, gives: VecIntItem.self) { s in
            ranks(Array(s)) { $0 < $1 }
        }
        .described("Pushes each char's place in the sorted order of a string, as a vector of ints, consuming it: "
                   + "0 for the least; equal chars rank in the order they stand.")

    // MARK: - Looking up several at once

    /// Where `find` puts each of `probes`. The first probe it cannot place
    /// refuses the whole, naming that probe's index.
    static func lookingUp<E>(
        _ probes: some Sequence<E>, _ find: (E) -> Int?, in label: PushInstruction
    ) throws(Refusal) -> [Int] {
        var positions: [Int] = []
        for (index, probe) in probes.enumerated() {
            guard let found = find(probe) else {
                throw Refusal("at index \(index): Not found in .\(label)", kind: .notFound)
            }
            positions.append(found)
        }
        return positions
    }

    /// The first position of each distinct key, so that a lookup of many probes
    /// reads the table once. Comparing every probe with every element took 32 ms
    /// for two vectors of 1,000 ints, where sorting one takes a quarter of a
    /// millisecond (a debug build, 2026-12-18).
    static func firstPositions<K: Hashable>(_ keys: some Sequence<K>) -> [K: Int] {
        var first: [K: Int] = [:]
        for (index, key) in keys.enumerated() where first[key] == nil { first[key] = index }
        return first
    }

    static func indexOfAllBehavior<V: VectorItem>(_ label: PushInstruction, _ type: V.Type) -> Behavior {
        Behavior.operation(label, reads: V.self, V.self, gives: VecIntItem.self) { t, p throws(Refusal) in
            let first = firstPositions(t.lazy.map(V.key))
            return try lookingUp(p, { probe in first[V.key(probe)] }, in: label)
        }
        .described("Looks up several values: `t p .\(label)` gives, for each element of p, the index of its first "
                   + "occurrence in t, as a vector of ints, where p is the top \(V.pushStack.noun) and t the next "
                   + "one below it; leaves both; refuses when an element of p is absent from t, naming its index.")
    }

    static func containsEachBehavior<V: VectorItem>(_ label: PushInstruction, _ type: V.Type) -> Behavior {
        Behavior.operation(label, reads: V.self, V.self, gives: VecBoolItem.self) { t, p in
            let held = Set(t.lazy.map(V.key))
            return p.map { held.contains(V.key($0)) }
        }
        .described("Pushes whether each element of p occurs in t: `t p .\(label)`, where p is the top "
                   + "\(V.pushStack.noun) and t the next one below it; leaves both.")
    }

    static let vecBoolIndexOfAll_Behavior = indexOfAllBehavior(.vecBoolIndexOfAll, VecBoolItem.self)
    static let vecIntIndexOfAll_Behavior = indexOfAllBehavior(.vecIntIndexOfAll, VecIntItem.self)
    static let vecDoubleIndexOfAll_Behavior = indexOfAllBehavior(.vecDoubleIndexOfAll, VecDoubleItem.self)
    static let vecStringIndexOfAll_Behavior = indexOfAllBehavior(.vecStringIndexOfAll, VecStringItem.self)
    static let stringIndexOfAll_Behavior =
        Behavior.operation(.stringIndexOfAll, reads: StringItem.self, StringItem.self,
                           gives: VecIntItem.self) { t, p throws(Refusal) in
            let first = firstPositions(t)
            return try lookingUp(p, { first[$0] }, in: .stringIndexOfAll)
        }
        .described("Looks up several chars: `t p .stringIndexOfAll` gives, for each char of p, the index of its "
                   + "first occurrence in t, as a vector of ints, where p is the top string and t the next one "
                   + "below it; leaves both; refuses when a char of p is absent from t, naming its index.")

    static let vecBoolContainsEach_Behavior = containsEachBehavior(.vecBoolContainsEach, VecBoolItem.self)
    static let vecIntContainsEach_Behavior = containsEachBehavior(.vecIntContainsEach, VecIntItem.self)
    static let vecDoubleContainsEach_Behavior = containsEachBehavior(.vecDoubleContainsEach, VecDoubleItem.self)
    static let vecStringContainsEach_Behavior = containsEachBehavior(.vecStringContainsEach, VecStringItem.self)
    static let stringContainsEach_Behavior =
        Behavior.operation(.stringContainsEach, reads: StringItem.self, StringItem.self,
                           gives: VecBoolItem.self) { t, p in
            let held = Set(t)
            return p.map { held.contains($0) }
        }
        .described("Pushes whether each char of p occurs in t: `t p .stringContainsEach`, where p is the top "
                   + "string and t the next one below it; leaves both.")

    // MARK: - The family

    // MARK: - Gathering

    /// `v p .label`: the elements of `v` at the positions in `p`.
    static func gather(_ label: PushInstruction, on stack: PushStack) -> Behavior {
        // On `.vecInt` the positions are the top vector and the collection the
        // next; elsewhere each is the top of its own stack.
        let sameStack = stack == .vecInt
        let requirements: [Requirement] = sameStack
            ? [.reads(.vecInt), .takes(.vecInt)] : [.takes(stack), .reads(.vecInt)]
        return Behavior(label, requires: requirements, tags: [.fallible], behaviorClass: .operation,
                        body: .values { a, recording in
                            let (collection, read) = sameStack ? (a[1], a[0]) : (a[0], a[1])
                            guard let positions = read.exactly(VecIntItem.self)?.value else { return [] }
                            let source: [any Item] = [collection, read, InstructionItem(label)]
                            let elements = Interpreter.elements(of: collection, recording)
                            let count = elements.items.count
                            guard count > 0 || positions.isEmpty else {
                                return [Behavior.refusal(
                                    "Empty \(stack.noun) in .\(label)", kind: .emptyCollection, source: label,
                                    call: recording(Behavior.reading([.vecInt: 1], producing: .error, from: source)))]
                            }
                            let call = recording(Behavior.reading([.vecInt: 1], producing: stack, from: source))
                            let taken = positions.map { Position.item($0, count: count) }
                            return [Router(stack, elements.rebuild(taken, call))]
                        }, produces: .results([stack]))
        .described("Takes the elements at several positions: `v p .\(label)` gives v's element at each position in "
                   + "p, in p's order, where "
                   + (sameStack
                      ? "p is the top vector of ints and v the next one below it"
                      : "v is the top \(stack.noun) and p the top vector of ints")
                   + "; each position is clamped into range; takes v and leaves p; refuses an empty "
                   + "\(stack.noun) unless p is empty too.")
    }

    static let vecBoolGather_Behavior = gather(.vecBoolGather, on: .vecBool)
    static let vecIntGather_Behavior = gather(.vecIntGather, on: .vecInt)
    static let vecDoubleGather_Behavior = gather(.vecDoubleGather, on: .vecDouble)
    static let vecStringGather_Behavior = gather(.vecStringGather, on: .vecString)
    static let stringGather_Behavior = gather(.stringGather, on: .string)

    static let indexVectorBehaviors: [PushInstruction: Behavior] = [
        .vecBoolGather: vecBoolGather_Behavior, .vecIntGather: vecIntGather_Behavior,
        .vecDoubleGather: vecDoubleGather_Behavior, .vecStringGather: vecStringGather_Behavior,
        .stringGather: stringGather_Behavior,
        .vecBoolGrade: vecBoolGrade_Behavior, .vecIntGrade: vecIntGrade_Behavior,
        .vecDoubleGrade: vecDoubleGrade_Behavior, .vecStringGrade: vecStringGrade_Behavior,
        .stringGrade: stringGrade_Behavior,
        .vecBoolRank: vecBoolRank_Behavior, .vecIntRank: vecIntRank_Behavior,
        .vecDoubleRank: vecDoubleRank_Behavior, .vecStringRank: vecStringRank_Behavior,
        .stringRank: stringRank_Behavior,
        .vecBoolIndexOfAll: vecBoolIndexOfAll_Behavior, .vecIntIndexOfAll: vecIntIndexOfAll_Behavior,
        .vecDoubleIndexOfAll: vecDoubleIndexOfAll_Behavior, .vecStringIndexOfAll: vecStringIndexOfAll_Behavior,
        .stringIndexOfAll: stringIndexOfAll_Behavior,
        .vecBoolContainsEach: vecBoolContainsEach_Behavior, .vecIntContainsEach: vecIntContainsEach_Behavior,
        .vecDoubleContainsEach: vecDoubleContainsEach_Behavior,
        .vecStringContainsEach: vecStringContainsEach_Behavior,
        .stringContainsEach: stringContainsEach_Behavior,
        .vecBoolIndices: vecBoolIndices_Behavior, .vecIntIndices: vecIntIndices_Behavior,
        .vecDoubleIndices: vecDoubleIndices_Behavior, .vecStringIndices: vecStringIndices_Behavior,
        .stringIndices: stringIndices_Behavior,
        .vecBoolIndicesOf: vecBoolIndicesOf_Behavior, .vecIntIndicesOf: vecIntIndicesOf_Behavior,
        .vecDoubleIndicesOf: vecDoubleIndicesOf_Behavior, .vecStringIndicesOf: vecStringIndicesOf_Behavior,
        .stringIndicesOf: stringIndicesOf_Behavior
    ]
}
