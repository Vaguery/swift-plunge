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
//  - **`m a b .vecIntSelect`** chooses element by element between two
//    collections: a[i] where m is true, b[i] elsewhere. The vector form of
//    `.execIf`, and it reads the same way: the one written first is the one
//    taken on true.
//  - **`m v x .vecIntSetWhere`** puts one value, x, wherever m is true.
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


    // MARK: - Choosing between two collections
    //
    // `m a b .vecIntSelect`. `b` is the top collection and `a` the first one
    // below it of the same length, as the `Each` family pairs; `m` is the first
    // vector of bools of that length, as `KeepWhere` finds its mask. Both
    // collections are taken and the mask is left. Every element chosen is the
    // element that went in, from whichever collection it came.

    /// The requirements and the record every `Select` shares. `build` makes the
    /// result from `a`, `b`, the mask and the history to give it.
    static func selecting(
        _ label: PushInstruction, on stack: PushStack,
        _ build: @escaping @Sendable (any Item, any Item, [Bool], [any Item], ProvenanceRecording) -> (any Item)?
    ) -> Behavior {
        // `claimed[0]` is `b`, the collection already taken from the top of its stack.
        let fitsTop: @Sendable (any Item, [any Item]) -> Bool = { candidate, claimed in
            Behavior.sameLength(candidate, claimed[0])
        }
        return Behavior(label, requires: [.takes(stack), .takesFirst(stack, matching: fitsTop),
                                          .readsFirst(.vecBool, matching: fitsTop)],
                        tags: [], behaviorClass: .operation,
                        body: .values { args, recording in
                            guard let mask = args[2].exactly(VecBoolItem.self)?.value else { return [] }
                            let call = recording(Behavior.reading(
                                [.vecBool: 1], producing: stack,
                                from: [args[2], args[1], args[0], InstructionItem(label)]))
                            guard let chosen = build(args[1], args[0], mask, call, recording) else { return [] }
                            return [Router(stack, chosen)]
                        }, produces: .results([stack]))
        .described("Chooses element by element between two: `m a b .\(label)` gives a[i] where m is true and b[i] "
                   + "elsewhere, where b is the top \(stack.noun), a the first one below it of the same length, "
                   + "and m the first vector of bools"
                   + (stack == .vecBool ? " below them" : "")
                   + " of that length (a miss if either is absent); takes a and b and leaves m.")
    }

    static func selectVector<V: VectorItem>(_ label: PushInstruction, _ type: V.Type) -> Behavior {
        selecting(label, on: V.pushStack) { first, second, mask, call, recording in
            guard let a = first.exactly(V.self), let b = second.exactly(V.self) else { return nil }
            let built = Built(mask.indices.map { mask[$0] ? a.value[$0] : b.value[$0] },
                              members: Interpreter.chosen(mask, a.origins(0), b.origins(1)))
            return V(built.value, call: call, members: recording.pieces(built))
        }
    }

    /// The origin of each element chosen: `whenTrue`'s where the mask is true.
    static func chosen(_ mask: [Bool], _ whenTrue: [Origin], _ otherwise: [Origin]) -> [Origin] {
        mask.indices.map { mask[$0] ? whenTrue[$0] : otherwise[$0] }
    }

    static let vecBoolSelect_Behavior = selectVector(.vecBoolSelect, VecBoolItem.self)
    static let vecIntSelect_Behavior = selectVector(.vecIntSelect, VecIntItem.self)
    static let vecDoubleSelect_Behavior = selectVector(.vecDoubleSelect, VecDoubleItem.self)
    static let vecStringSelect_Behavior = selectVector(.vecStringSelect, VecStringItem.self)
    static let stringSelect_Behavior =
        selecting(.stringSelect, on: .string) { first, second, mask, call, recording in
            guard let a = first.exactly(StringItem.self), let b = second.exactly(StringItem.self) else { return nil }
            let (left, right) = (Array(a.value), Array(b.value))
            let built = Built(String(mask.indices.map { mask[$0] ? left[$0] : right[$0] }),
                              members: Interpreter.chosen(mask, a.origins(0), b.origins(1)))
            return StringItem(built.value, call: call, members: recording.pieces(built))
        }


    // MARK: - One value wherever the mask is true
    //
    // `m v x .vecIntSetWhere`. `v` is the top collection, `x` the top value of
    // its element type, and `m` the first vector of bools of `v`'s length. The
    // collection and the value are taken and the mask is left. An element set is
    // the value that went in; the others are the elements that were there.

    static func settingWhere(
        _ label: PushInstruction, on stack: PushStack, with scalar: PushStack,
        _ build: @escaping @Sendable (any Item, any Item, [Bool], [any Item], ProvenanceRecording) -> (any Item)?
    ) -> Behavior {
        let fitsCollection: @Sendable (any Item, [any Item]) -> Bool = { mask, claimed in
            Behavior.sameLength(mask, claimed[0])
        }
        return Behavior(label, requires: [.takes(stack), .takes(scalar),
                                          .readsFirst(.vecBool, matching: fitsCollection)],
                        tags: [], behaviorClass: .operation,
                        body: .values { args, recording in
                            guard let mask = args[2].exactly(VecBoolItem.self)?.value else { return [] }
                            let call = recording(Behavior.reading(
                                [.vecBool: 1], producing: stack,
                                from: [args[2], args[0], args[1], InstructionItem(label)]))
                            guard let set = build(args[0], args[1], mask, call, recording) else { return [] }
                            return [Router(stack, set)]
                        }, produces: .results([stack]))
        .described("Puts one \(scalar.noun) wherever a mask is true: `m v x .\(label)`, where v is the top "
                   + "\(stack.noun), x the top \(scalar.noun), and m the first vector of bools"
                   + (stack == .vecBool ? " below v" : "")
                   + " with as many elements as v (a miss if there is none); takes v and x and leaves m.")
    }

    static func setWhereVector<V: VectorItem>(_ label: PushInstruction, _ type: V.Type) -> Behavior {
        settingWhere(label, on: V.pushStack, with: V.Scalar.pushStack) { collection, value, mask, call, recording in
            guard let v = collection.exactly(V.self), let x = value.exactly(V.Scalar.self) else { return nil }
            let built = Built(mask.indices.map { mask[$0] ? x.value : v.value[$0] },
                              members: Interpreter.chosen(mask, Array(repeating: Origin.item(x), count: mask.count),
                                                          v.origins(0)))
            return V(built.value, call: call, members: recording.pieces(built))
        }
    }

    static let vecBoolSetWhere_Behavior = setWhereVector(.vecBoolSetWhere, VecBoolItem.self)
    static let vecIntSetWhere_Behavior = setWhereVector(.vecIntSetWhere, VecIntItem.self)
    static let vecDoubleSetWhere_Behavior = setWhereVector(.vecDoubleSetWhere, VecDoubleItem.self)
    static let vecStringSetWhere_Behavior = setWhereVector(.vecStringSetWhere, VecStringItem.self)
    static let stringSetWhere_Behavior =
        settingWhere(.stringSetWhere, on: .string, with: .char) { collection, value, mask, call, recording in
            guard let s = collection.exactly(StringItem.self), let c = value.exactly(CharItem.self) else { return nil }
            let chars = Array(s.value)
            let built = Built(String(mask.indices.map { mask[$0] ? c.value : chars[$0] }),
                              members: Interpreter.chosen(mask, Array(repeating: Origin.item(c), count: mask.count),
                                                          s.origins(0)))
            return StringItem(built.value, call: call, members: recording.pieces(built))
        }


    // MARK: - The family

    static let maskBehaviors: [PushInstruction: Behavior] = [
        .vecBoolSelect: vecBoolSelect_Behavior, .vecIntSelect: vecIntSelect_Behavior,
        .vecDoubleSelect: vecDoubleSelect_Behavior, .vecStringSelect: vecStringSelect_Behavior,
        .stringSelect: stringSelect_Behavior,
        .vecBoolSetWhere: vecBoolSetWhere_Behavior, .vecIntSetWhere: vecIntSetWhere_Behavior,
        .vecDoubleSetWhere: vecDoubleSetWhere_Behavior, .vecStringSetWhere: vecStringSetWhere_Behavior,
        .stringSetWhere: stringSetWhere_Behavior,
        .vecBoolIndicesOfTrue: vecBoolIndicesOfTrue_Behavior,
        .vecBoolKeepWhere: vecBoolKeepWhere_Behavior,
        .vecIntKeepWhere: vecIntKeepWhere_Behavior,
        .vecDoubleKeepWhere: vecDoubleKeepWhere_Behavior,
        .vecStringKeepWhere: vecStringKeepWhere_Behavior,
        .stringKeepWhere: stringKeepWhere_Behavior
    ]
}
