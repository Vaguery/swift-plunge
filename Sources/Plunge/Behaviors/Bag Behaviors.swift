//
//  Bag Behaviors.swift
//  Plunge
//
//  The set operations, counting repeats (2026-12-20): a collection read as a
//  bag, where how many times an element occurs matters and where it sits does
//  not.
//
//  `Intersect` and `Difference` ask only whether an element of a occurs in b at
//  all, so one "l" in b accounts for every "l" in a. These pair them off one
//  for one: each occurrence in b accounts for one occurrence in a.
//
//  - **`a b .stringDifferenceBag`** gives a without one occurrence of an
//    element for each time it occurs in b: `"hello" "lo"` gives "hel", where
//    `.stringDifference` gives "he".
//  - **`a b .stringIntersectBag`** keeps an element of a once for each time it
//    occurs in b: `"hello" "lo"` gives "lo", where `.stringIntersect` gives
//    "llo".
//  - **`a b .stringIsSubsetBag`** tells whether no element occurs more often in
//    a than in b: whether b has letters enough to spell a.
//
//  **The first occurrences are the ones paired off** (the maintainer's ruling,
//  2026-12-20), and what is left keeps a's order. So the two results split a
//  between them: every element of a is in exactly one, and the intersection is
//  what the difference removed. `IsSubsetBag` holds exactly when the difference
//  is empty.
//
//  There is one of each for the stacks with the set operations: the four
//  vectors, strings, and code blocks, whose root items are compared by value.
//  The two that give a collection take both arguments, and each element kept
//  keeps its origin; the test reads both and leaves them. All as the set
//  operations do.
//

nonisolated extension Interpreter {

    /// The stacks with the bag operations: those with `Difference` and `Intersect`.
    static let bagStacks: [PushStack] = [.vecBool, .vecInt, .vecDouble, .vecString, .string, .code]

    /// For each element of `a` in order, whether an occurrence in `b` is left
    /// to pair it with. Each occurrence in `b` pairs once.
    static func pairedOff<K: Hashable>(_ a: some Sequence<K>, with b: some Sequence<K>) -> [Bool] {
        var left = occurrences(b)
        return a.map { key in
            guard let count = left[key], count > 0 else { return false }
            left[key] = count - 1
            return true
        }
    }

    /// The same for code, whose items are compared by value and cannot be hashed.
    static func pairedOff(_ a: [any Item], with b: [any Item]) -> [Bool] {
        var used = [Bool](repeating: false, count: b.count)
        return a.map { item in
            guard let match = b.indices.first(where: { !used[$0] && b[$0].isEqual(to: item) }) else { return false }
            used[match] = true
            return true
        }
    }

    private static func summary(_ label: PushInstruction, keeping: Bool, _ elements: String, _ note: String) -> String {
        keeping
            ? "Keeps one for one: `a b .\(label)` keeps \(elements) of a once for each time it occurs in b\(note), "
              + "the first occurrences kept, in a's order."
            : "Removes one for one: `a b .\(label)` gives a without one occurrence of \(elements) for each time it "
              + "occurs in b\(note), the first occurrences removed and the rest in a's order."
    }

    /// `a b .label`: the elements of `a` that are (`keeping`) or are not paired
    /// off with an occurrence in `b`.
    static func bagFilterBehavior<V: VectorItem>(
        _ label: PushInstruction, making itemType: V.Type, keeping: Bool
    ) -> Behavior {
        Behavior.assembling(label, takes: V.self, V.self, gives: V.self) { x, y in
            let paired = pairedOff(x.value.map(V.key), with: y.value.map(V.key))
            let kept = x.value.indices.filter { paired[$0] == keeping }
            let origins = x.origins(0)
            return Built(kept.map { x.value[$0] }, members: kept.map { origins[$0] })
        }
        .described(summary(label, keeping: keeping, "an element", ""))
    }

    static func stringBagFilterBehavior(_ label: PushInstruction, keeping: Bool) -> Behavior {
        Behavior.assembling(label, takes: StringItem.self, StringItem.self, gives: StringItem.self) { x, y in
            let characters = Array(x.value)
            let paired = pairedOff(characters, with: y.value)
            let kept = characters.indices.filter { paired[$0] == keeping }
            let origins = x.origins(0)
            return Built(String(kept.map { characters[$0] }), members: kept.map { origins[$0] })
        }
        .described(summary(label, keeping: keeping, "a char", ""))
    }

    static func codeBagFilterBehavior(_ label: PushInstruction, keeping: Bool) -> Behavior {
        Behavior.composing(label, takes: CodeItem.self, CodeItem.self, gives: CodeItem.self) { x, y in
            let paired = pairedOff(x.value, with: y.value)
            return x.value.indices.filter { paired[$0] == keeping }.map { x.value[$0] }
        }
        .described(summary(label, keeping: keeping, "an item of code block", ", compared by value"))
    }

    private static let subsetSummary = "occurs more often in a than in b: `a b ."

    static func isSubsetBagBehavior<V: VectorItem>(_ label: PushInstruction, making itemType: V.Type) -> Behavior {
        Behavior.operation(label, reads: V.self, V.self, gives: BoolItem.self) { x, y in
            pairedOff(x.map(V.key), with: y.map(V.key)).allSatisfy { $0 }
        }
        .described("Tells whether no element \(subsetSummary)\(label)`, leaving both.")
    }

    static let stringIsSubsetBag_Behavior =
        Behavior.operation(.stringIsSubsetBag, reads: StringItem.self, StringItem.self, gives: BoolItem.self) { x, y in
            pairedOff(x, with: y).allSatisfy { $0 }
        }
        .described("Tells whether no char \(subsetSummary)stringIsSubsetBag`, leaving both.")

    static let codeIsSubsetBag_Behavior =
        Behavior.operation(.codeIsSubsetBag, reads: CodeItem.self, CodeItem.self, gives: BoolItem.self) { x, y in
            pairedOff(x, with: y).allSatisfy { $0 }
        }
        .described("Tells whether no item of code block a, compared by value, \(subsetSummary)codeIsSubsetBag`, "
                   + "leaving both.")

    static let bagBehaviors: [PushInstruction: Behavior] = [
        .vecBoolDifferenceBag: bagFilterBehavior(.vecBoolDifferenceBag, making: VecBoolItem.self, keeping: false),
        .vecIntDifferenceBag: bagFilterBehavior(.vecIntDifferenceBag, making: VecIntItem.self, keeping: false),
        .vecDoubleDifferenceBag: bagFilterBehavior(.vecDoubleDifferenceBag, making: VecDoubleItem.self, keeping: false),
        .vecStringDifferenceBag: bagFilterBehavior(.vecStringDifferenceBag, making: VecStringItem.self, keeping: false),
        .stringDifferenceBag: stringBagFilterBehavior(.stringDifferenceBag, keeping: false),
        .codeDifferenceBag: codeBagFilterBehavior(.codeDifferenceBag, keeping: false),
        .vecBoolIntersectBag: bagFilterBehavior(.vecBoolIntersectBag, making: VecBoolItem.self, keeping: true),
        .vecIntIntersectBag: bagFilterBehavior(.vecIntIntersectBag, making: VecIntItem.self, keeping: true),
        .vecDoubleIntersectBag: bagFilterBehavior(.vecDoubleIntersectBag, making: VecDoubleItem.self, keeping: true),
        .vecStringIntersectBag: bagFilterBehavior(.vecStringIntersectBag, making: VecStringItem.self, keeping: true),
        .stringIntersectBag: stringBagFilterBehavior(.stringIntersectBag, keeping: true),
        .codeIntersectBag: codeBagFilterBehavior(.codeIntersectBag, keeping: true),
        .vecBoolIsSubsetBag: isSubsetBagBehavior(.vecBoolIsSubsetBag, making: VecBoolItem.self),
        .vecIntIsSubsetBag: isSubsetBagBehavior(.vecIntIsSubsetBag, making: VecIntItem.self),
        .vecDoubleIsSubsetBag: isSubsetBagBehavior(.vecDoubleIsSubsetBag, making: VecDoubleItem.self),
        .vecStringIsSubsetBag: isSubsetBagBehavior(.vecStringIsSubsetBag, making: VecStringItem.self),
        .stringIsSubsetBag: stringIsSubsetBag_Behavior,
        .codeIsSubsetBag: codeIsSubsetBag_Behavior
    ]
}
