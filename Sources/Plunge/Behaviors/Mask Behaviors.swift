//
//  Mask Behaviors.swift
//  Plunge
//
//  Instructions that take a vector of bools as a mask over another collection
//  (2026-12-18).
//
//  A mask says, element by element, which elements of a collection are meant.
//  The comparisons make masks (`.vecIntGTInt`, `.stringIsDigitEach`, the `Each`
//  family); these use them.
//
//  - **`.vecBoolIndicesOfTrue`** turns a mask into positions: `[false, true,
//    true]` gives `[1, 2]`.
//  - **`m v .vecIntKeepWhere`** keeps the elements of v where m is true, in
//    order: a filter with the test already made. There is one for every
//    collection.
//
//  **The mask is found, anchored on the collection** (the maintainer's ruling,
//  2026-12-18). The mask is on `.vecBool` and the collection on a stack of its
//  own, so "the first one below" has to say below what. `v` is the top item of
//  the instruction's own stack, and `m` is the first vector of bools, from the
//  top of `.vecBool` down, with as many elements as `v`. A mask of another length
//  is passed over and left. None of that length is a miss (`notFound`), which
//  still takes `v`, as the element-wise arithmetic takes its top vector.
//
//  **The collection is taken and the mask is left** (the maintainer's ruling,
//  2026-12-18). Keeping changes the collection, so it is consumed, as every
//  transform's subject is. The mask is only consulted: it is read and stays on
//  `.vecBool`, so one mask can be laid over several collections in turn, which
//  is what keeps two vectors that run in step in step. This is where "a
//  transform consumes its arguments" stops being a rule about every argument.
//  The function forms draw the line the other way: `.vecIntFilter` takes its
//  function. A function is cheap to come by, since every starved instruction
//  leaves one, and a mask is the saved result of a computation.
//
//  For `.vecBoolKeepWhere` both are on `.vecBool`: `v` is the top vector and `m`
//  the first one below it of the same length, exactly as the `Each` family
//  pairs. That is why the pair is written mask first, `m v`: a crux that pushes
//  them in that order leaves `v` on top, whichever stacks they are on.
//
//  Provenance: keeping is a rearrangement of elements, so each element kept is
//  the element that went in (as a filter's are). The collection is a new value
//  and records its arguments and the instruction, then the clean-up of the mask
//  it read (`Behavior.reading`), so that its crux leaves the result and nothing
//  else.
//

nonisolated extension Interpreter {

    static let vecBoolIndicesOfTrue_Behavior =
        Behavior.operation(.vecBoolIndicesOfTrue, reads: VecBoolItem.self, gives: VecIntItem.self) { m in
            m.indices.filter { m[$0] }
        }
        .described("Pushes the positions of a vector of bools' true elements, in order, as a vector of ints, "
                   + "leaving the vector of bools; none gives an empty vector.")

    /// `m v .label`: the elements of `v` where `m` is true.
    static func keepWhere(_ label: PushInstruction, on stack: PushStack) -> Behavior {
        // `claimed[0]` is `v`, the collection already taken from the top of its stack.
        let fitsCollection: @Sendable (any Item, [any Item]) -> Bool = { mask, claimed in
            Behavior.sameLength(mask, claimed[0])
        }
        return Behavior(label, requires: [.takes(stack), .readsFirst(.vecBool, matching: fitsCollection)],
                        tags: [], behaviorClass: .operation,
                        body: .values { a, recording in
                            // The planner took `a[1]` from `.vecBool`, which holds nothing else.
                            guard let mask = a[1].exactly(VecBoolItem.self)?.value else { return [] }
                            let kept = mask.indices.filter { mask[$0] }
                            let call = recording(Behavior.reading(
                                [.vecBool: 1], producing: stack, from: [a[1], a[0], InstructionItem(label)]))
                            return [Router(stack, Interpreter.elements(of: a[0], recording).rebuild(kept, call))]
                        }, produces: .results([stack]))
        .described("Keeps the elements where a mask is true, in order: `m v .\(label)`, where v is the top "
                   + "\(stack.noun) and m the first vector of bools, from the top of `.vecBool` down"
                   + (stack == .vecBool ? " below v," : ",")
                   + " with as many elements (a miss if there is none); takes v and leaves m.")
    }

    static let vecBoolKeepWhere_Behavior = keepWhere(.vecBoolKeepWhere, on: .vecBool)
    static let vecIntKeepWhere_Behavior = keepWhere(.vecIntKeepWhere, on: .vecInt)
    static let vecDoubleKeepWhere_Behavior = keepWhere(.vecDoubleKeepWhere, on: .vecDouble)
    static let vecStringKeepWhere_Behavior = keepWhere(.vecStringKeepWhere, on: .vecString)
    static let stringKeepWhere_Behavior = keepWhere(.stringKeepWhere, on: .string)


    // MARK: - The family

    static let maskBehaviors: [PushInstruction: Behavior] = [
        .vecBoolIndicesOfTrue: vecBoolIndicesOfTrue_Behavior,
        .vecBoolKeepWhere: vecBoolKeepWhere_Behavior,
        .vecIntKeepWhere: vecIntKeepWhere_Behavior,
        .vecDoubleKeepWhere: vecDoubleKeepWhere_Behavior,
        .vecStringKeepWhere: vecStringKeepWhere_Behavior,
        .stringKeepWhere: stringKeepWhere_Behavior
    ]
}
