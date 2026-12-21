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
//  - **`v m .vecIntKeepWhere`** keeps the elements of v where m is true, in
//    order: a filter with the test already made. There is one for every
//    collection.
//  - **`a b m .vecIntSelect`** chooses element by element between two
//    collections: a[i] where m is true, b[i] elsewhere. The vector form of
//    `.codeIf`, and it reads the same way: the one written first is the one
//    taken on true.
//  - **`v x m .vecIntSetWhere`** puts one value, x, wherever m is true.
//
//  **The collection is written first and the mask last** (the maintainer's
//  ruling, 2026-12-18: "v which"). Whatever says *which* elements comes after
//  the thing it chooses from, as `v i .vecIntNth` already has it, and as
//  `v p .vecIntGather` has it for positions. These were first written mask
//  first (`m v`); the order only shows where the collection is itself a vector
//  of bools, below.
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
//  For `.vecBoolKeepWhere` both are on `.vecBool`, and written `v m` the mask
//  is the one on top. So there `m` is the top vector, read and left, and `v` is
//  the first one below it of the same length, exactly as the `Each` family
//  pairs. `.vecBoolSelect` and `.vecBoolSetWhere` find theirs the same way. A
//  miss there takes nothing, since the only argument resolved was read.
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

    /// Whether a candidate has as many elements as the first argument resolved:
    /// the collection, or on `.vecBool` the mask.
    static let fitsFirstArgument: @Sendable (any Item, [any Item]) -> Bool = { candidate, claimed in
        Behavior.sameLength(candidate, claimed[0])
    }

    /// `v m .label`: the elements of `v` where `m` is true.
    static func keepWhere(_ label: PushInstruction, on stack: PushStack) -> Behavior {
        // On `.vecBool` the mask is the top vector and the collection is found
        // below it; elsewhere the collection is on top and the mask is found.
        let sameStack = stack == .vecBool
        let requirements: [Requirement] = sameStack
            ? [.reads(.vecBool), .takesFirst(.vecBool, matching: fitsFirstArgument)]
            : [.takes(stack), .readsFirst(.vecBool, matching: fitsFirstArgument)]
        return Behavior(label, requires: requirements, tags: [], behaviorClass: .operation,
                        body: .values { a, recording in
                            let (collection, read) = sameStack ? (a[1], a[0]) : (a[0], a[1])
                            // The planner took `read` from `.vecBool`, which holds nothing else.
                            guard let mask = read.exactly(VecBoolItem.self)?.value else { return [] }
                            let kept = mask.indices.filter { mask[$0] }
                            let call = recording(Behavior.reading(
                                [.vecBool: 1], producing: stack, from: [collection, read, InstructionItem(label)]))
                            return [Router(stack, Interpreter.elements(of: collection, recording).rebuild(kept, call))]
                        }, produces: .results([stack]))
        .described("Keeps the elements where a mask is true, in order: `v m .\(label)`, where "
                   + (sameStack
                      ? "m is the top vector of bools and v the first one below it with as many elements"
                      : "v is the top \(stack.noun) and m the first vector of bools, from the top of `.vecBool` "
                        + "down, with as many elements")
                   + " (a miss if there is none); takes v and leaves m.")
    }

    static let vecBoolKeepWhere_Behavior = keepWhere(.vecBoolKeepWhere, on: .vecBool)
    static let vecIntKeepWhere_Behavior = keepWhere(.vecIntKeepWhere, on: .vecInt)
    static let vecDoubleKeepWhere_Behavior = keepWhere(.vecDoubleKeepWhere, on: .vecDouble)
    static let vecStringKeepWhere_Behavior = keepWhere(.vecStringKeepWhere, on: .vecString)
    static let stringKeepWhere_Behavior = keepWhere(.stringKeepWhere, on: .string)


    // MARK: - Choosing between two collections
    //
    // `a b m .vecIntSelect`. `b` is the top collection and `a` the first one
    // below it of the same length, as the `Each` family pairs; `m` is the first
    // vector of bools of that length, as `KeepWhere` finds its mask. On
    // `.vecBool` the mask is the top vector, and `b` and `a` are the first two
    // below it of its length. Both collections are taken and the mask is left.
    // Every element chosen is the element that went in, from whichever
    // collection it came.

    /// The requirements and the record every `Select` shares. `build` makes the
    /// result from `a`, `b`, the mask and the history to give it.
    static func selecting(
        _ label: PushInstruction, on stack: PushStack,
        _ build: @escaping @Sendable (any Item, any Item, [Bool], [any Item], ProvenanceRecording) -> (any Item)?
    ) -> Behavior {
        // Resolved in order: on `.vecBool` the mask, then b, then a; elsewhere b,
        // then a, then the mask.
        let sameStack = stack == .vecBool
        let requirements: [Requirement] = sameStack
            ? [.reads(.vecBool), .takesFirst(.vecBool, matching: fitsFirstArgument),
               .takesFirst(.vecBool, matching: fitsFirstArgument)]
            : [.takes(stack), .takesFirst(stack, matching: fitsFirstArgument),
               .readsFirst(.vecBool, matching: fitsFirstArgument)]
        return Behavior(label, requires: requirements, tags: [], behaviorClass: .operation,
                        body: .values { args, recording in
                            let (a, b, read) = sameStack ? (args[2], args[1], args[0]) : (args[1], args[0], args[2])
                            guard let mask = read.exactly(VecBoolItem.self)?.value else { return [] }
                            let call = recording(Behavior.reading(
                                [.vecBool: 1], producing: stack, from: [a, b, read, InstructionItem(label)]))
                            guard let chosen = build(a, b, mask, call, recording) else { return [] }
                            return [Router(stack, chosen)]
                        }, produces: .results([stack]))
        .described("Chooses element by element between two: `a b m .\(label)` gives a[i] where m is true and b[i] "
                   + "elsewhere, where "
                   + (sameStack
                      ? "m is the top vector of bools, and b and a the first two below it of the same length, b "
                        + "the higher"
                      : "b is the top \(stack.noun), a the first one below it of the same length, and m the first "
                        + "vector of bools of that length")
                   + " (a miss if any is absent); takes a and b and leaves m.")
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
    // `v x m .vecIntSetWhere`. `v` is the top collection, `x` the top value of
    // its element type, and `m` the first vector of bools of `v`'s length. On
    // `.vecBool` the mask is the top vector and `v` the first below it of its
    // length. The collection and the value are taken and the mask is left. An
    // element set is the value that went in; the others are the elements that
    // were there.

    static func settingWhere(
        _ label: PushInstruction, on stack: PushStack, with scalar: PushStack,
        _ build: @escaping @Sendable (any Item, any Item, [Bool], [any Item], ProvenanceRecording) -> (any Item)?
    ) -> Behavior {
        // Resolved in order: on `.vecBool` the mask, the collection, then the
        // value; elsewhere the collection, the value, then the mask.
        let sameStack = stack == .vecBool
        let requirements: [Requirement] = sameStack
            ? [.reads(.vecBool), .takesFirst(.vecBool, matching: fitsFirstArgument), .takes(scalar)]
            : [.takes(stack), .takes(scalar), .readsFirst(.vecBool, matching: fitsFirstArgument)]
        return Behavior(label, requires: requirements, tags: [], behaviorClass: .operation,
                        body: .values { args, recording in
                            let (collection, value, read) = sameStack
                                ? (args[1], args[2], args[0]) : (args[0], args[1], args[2])
                            guard let mask = read.exactly(VecBoolItem.self)?.value else { return [] }
                            let call = recording(Behavior.reading(
                                [.vecBool: 1], producing: stack,
                                from: [collection, value, read, InstructionItem(label)]))
                            guard let set = build(collection, value, mask, call, recording) else { return [] }
                            return [Router(stack, set)]
                        }, produces: .results([stack]))
        .described("Puts one \(scalar.noun) wherever a mask is true: `v x m .\(label)`, where "
                   + (sameStack
                      ? "m is the top vector of bools, v the first one below it with as many elements, and x the "
                        + "top \(scalar.noun)"
                      : "v is the top \(stack.noun), x the top \(scalar.noun), and m the first vector of bools "
                        + "with as many elements as v")
                   + " (a miss if there is none); takes v and x and leaves m.")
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


    // MARK: - Pieces that start where the mask is true
    //
    // `v m .vecIntSplitAt` (2026-12-20) cuts v before every element whose mask
    // is true, and gives the pieces as `Chunks` and `SplitWhere` give them: a
    // vector's as one code block of vectors on `.code`, a string's as a vector
    // of strings. **True marks the start of a piece** (the maintainer's ruling,
    // 2026-12-20). The first element starts a piece whatever its mask says, so
    // no piece is empty, and an empty collection gives no pieces. The mask is
    // found as `KeepWhere` finds its own, and likewise read and left.

    static func splitAt(_ label: PushInstruction, on stack: PushStack) -> Behavior {
        let sameStack = stack == .vecBool
        let requirements: [Requirement] = sameStack
            ? [.reads(.vecBool), .takesFirst(.vecBool, matching: fitsFirstArgument)]
            : [.takes(stack), .readsFirst(.vecBool, matching: fitsFirstArgument)]
        let result: PushStack = stack == .string ? .vecString : .code
        return Behavior(label, requires: requirements, tags: [], behaviorClass: .operation,
                        body: .values { a, recording in
                            let (collection, read) = sameStack ? (a[1], a[0]) : (a[0], a[1])
                            guard let mask = read.exactly(VecBoolItem.self)?.value else { return [] }
                            let items = Interpreter.elements(of: collection, recording).items
                            let cuts = mask.indices.dropFirst().filter { mask[$0] }.map { $0 - 1 }
                            let parts = Interpreter.runs(items.count, cutAfter: cuts)
                                .compactMap { Interpreter.collected(Array(items[$0]), call: []) }
                            let call = recording(Behavior.reading(
                                [.vecBool: 1], producing: result, from: [collection, read, InstructionItem(label)]))
                            if stack == .string {
                                let strings = parts.compactMap { ($0 as? StringItem)?.value }
                                return [Router(.vecString, VecStringItem(strings, call: call))]
                            }
                            return [Router(.code, CodeItem(parts, call: call))]
                        }, produces: .results([result]))
        .described("Splits where a mask is true: `v m .\(label)` cuts v before each element whose mask is true "
                   + "and pushes the pieces as \(stack == .string ? "a vector of strings" : "a code block of vectors")"
                   + ", where "
                   + (sameStack
                      ? "m is the top vector of bools and v the first one below it with as many elements"
                      : "v is the top \(stack.noun) and m the first vector of bools, from the top of `.vecBool` "
                        + "down, with as many elements")
                   + " (a miss if there is none); the first element starts a piece whatever its mask says, and an "
                   + "empty one gives no pieces; takes v and leaves m.")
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
        .stringKeepWhere: stringKeepWhere_Behavior,
        .vecBoolSplitAt: splitAt(.vecBoolSplitAt, on: .vecBool),
        .vecIntSplitAt: splitAt(.vecIntSplitAt, on: .vecInt),
        .vecDoubleSplitAt: splitAt(.vecDoubleSplitAt, on: .vecDouble),
        .vecStringSplitAt: splitAt(.vecStringSplitAt, on: .vecString),
        .stringSplitAt: splitAt(.stringSplitAt, on: .string)
    ]
}
