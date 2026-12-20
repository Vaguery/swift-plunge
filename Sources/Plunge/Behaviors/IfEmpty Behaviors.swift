//
//  IfEmpty Behaviors.swift
//  Plunge
//
//  `.xIfEmpty`, for the six collections (2026-12-20): `a b .stringIfEmpty` gives
//  a, unless a is empty, and then b. A default for an answer that came out
//  empty, with no code blocks: `words "none" .stringIfEmpty`.
//
//  **It is a function of two values, and records both**, as `.xChoose` records
//  its three: the result's history is `a b .xIfEmpty`, so its crux carries the
//  fallback too, and gives the right value on a case where a comes out empty.
//  It is `b a e .xChoose` with e the answer of `a .xItemIsEmpty`, in one
//  instruction that cannot be handed the wrong bool.
//
//  **Written `a b`**: the value first and its fallback last. It takes both,
//  where `.xItemIsEmpty` reads and leaves.
//
//  Only an empty *collection* is "nothing" here. A search that misses still
//  refuses, and a scalar has no empty value to stand for one.
//

nonisolated extension Interpreter {

    /// The stacks with an `IfEmpty`: the collections, which are the stacks with
    /// an `ItemIsEmpty`.
    static let ifEmptyStacks: [PushStack] = [.string, .code, .vecBool, .vecInt, .vecDouble, .vecString]

    /// The name of `stack`'s `IfEmpty`.
    static func ifEmptyInstruction(on stack: PushStack) -> PushInstruction {
        PushInstruction(rawValue: "\(stack.rawValue)IfEmpty")!
    }

    /// Whether a collection has no elements, as its `ItemIsEmpty` answers.
    static func hasNoElements(_ item: any Item) -> Bool {
        if let code = item as? CodeItem { return code.value.isEmpty }
        return (item as? any TracingItem)?.elementCount == 0
    }

    /// `a b .xIfEmpty` on `stack`. The fallback is the top one, taken first.
    static func ifEmptyBehavior(on stack: PushStack) -> Behavior {
        let label = ifEmptyInstruction(on: stack)
        return Behavior(label, requires: [.takes(stack), .takes(stack)], tags: [],
                        behaviorClass: .operation, body: .values { a, recording in
            let (fallback, first) = (a[0], a[1])
            let chosen = hasNoElements(first) ? fallback : first
            guard recording.isOn else { return [Router(stack, chosen)] }
            return [Router(stack, stamped(chosen, [first, fallback, InstructionItem(label)]))]
        }, produces: .results([stack]))
        .described("Gives a \(stack.noun) or its fallback: `a b .\(label)` gives a, unless a is empty, and then b, "
                   + "taking both; the result records both.")
    }

    static let ifEmptyBehaviors: [PushInstruction: Behavior] =
        Dictionary(uniqueKeysWithValues: ifEmptyStacks.map { (ifEmptyInstruction(on: $0), ifEmptyBehavior(on: $0)) })
}
