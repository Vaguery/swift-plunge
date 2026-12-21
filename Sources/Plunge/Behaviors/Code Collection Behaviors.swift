//
//  Code Collection Behaviors.swift
//  Plunge
//
//  A code block's root items as a collection (2026-12-21): doors between
//  `.code` and the vectors, functions, masks and positions.
//
//  A code block was dense inside and thin at its edges. A value that entered
//  one could be edited by index, and came out only by being run or through
//  `.vecFromCode`, which refuses a code block of mixed types. And `Chunks`,
//  `Windows`, `SplitWhere` and `SplitAt` leave their pieces as a code block of
//  vectors, which nothing could take a function to.
//
//  - **`c f .codeMapRoot`** applies a function to the root items it fits and
//    passes the rest through unchanged. `.vecIntSum` over
//    `( [1, 2] [3, 4] [5] )` gives `( 3 7 5 )`, which `.vecFromCode` makes a
//    vector. Over `( 1 "a" 2 )` an increment gives `( 2 "a" 3 )`.
//  - **`.vecIntFromCodeItems`** gives the root items that are ints, in order,
//    as a vector, and skips everything else: a search inside a code block.
//    There is one for each vector, and `.stringFromCodeItems` collects the
//    chars.
//  - **`.codeFromVecInt`** gives a vector's elements as the items of a code
//    block, and `.codeFromString` a string's chars. `.vecIntQuote` is the
//    other thing: the whole vector as one item.
//  - **`c p .codeGatherRoot`** and **`c m .codeKeepWhereRoot`** take the root
//    items at positions, or where a mask is true, as `Gather` and `KeepWhere`
//    do for a vector.
//
//  **Root items only** (the maintainer's ruling, 2026-12-21). A nested code
//  block is one item: it is skipped by `FromCodeItems`, moved whole by a gather,
//  and passed through by a map unless the function's hole is a code block.
//  Reaching every depth is left for later, since a map at every point could
//  grow a tree without bound.
//
//  **`.codeMapRoot` finds its function without looking at the code block**: the
//  topmost on `.function` with a hole and an output. Its first hole takes each
//  root item that rests on that hole's stack; every other hole is read from the
//  run and left, as map's are. An item of another type passes through
//  unchanged (the maintainer's ruling, 2026-12-21), so a code block with no item
//  of that type comes back as it was. An application with no result passes its
//  item through too, as map's does.
//
//  The conversions take what they convert, as `.vecFromCode` does. A gather
//  takes the code block and leaves the positions; a keep takes it and leaves
//  the mask, found by length among the vectors of bools. Positions are clamped,
//  and gathering from an empty code block refuses unless no position is asked
//  for.
//
//  **The rearranging forms a vector has** (2026-12-21), each as its vector
//  twin: `c n .codeRotateRoot` (left by n, any sign, modulo the count),
//  `a b .codeInterleaveRoot` (a[0] b[0] a[1] b[1] …, then the rest of the
//  longer), `c n .codeChunksRoot` and `c n .codeWindowsRoot`. The pieces of a
//  code block are code blocks, so chunks and windows give one code block of
//  them: `( 1 2 3 ) 2 .codeChunksRoot` is `( ( 1 2 ) ( 3 ) )`.
//
//  **Which root items are of one type, as a mask**: `.codeIsIntEach` and its
//  ten siblings read a code block, leave it, and give a vector of bools as long
//  as it has root items. There is one for each kind of value a code block
//  holds as a literal (bool, int, double, char, string, the four vectors, a
//  nested code block) and one for instructions. With `.codeKeepWhereRoot` a
//  mask keeps the items of that type and their order; negated, it removes them.
//
//  Provenance: a result records its arguments and the instruction. An item
//  moved from one code block to another is the item itself, with whatever
//  history it had. An element that leaves a vector for a code block, or a root
//  item that joins a vector, is a plain value there, as a chunk's elements are.
//

nonisolated extension Interpreter {

    // MARK: - A function over the root items

    static let codeMapRoot_Behavior: Behavior = {
        let mapping: Requirement = .takesFirst(.function) { candidate, _ in
            applicable(candidate).map { !$0.holes.isEmpty && $0.output != nil } == true
        }
        return Behavior(.codeMapRoot, requires: [.takes(.code), mapping], tags: [.fallible],
                        behaviorClass: .operation, body: .applying { a, context in
            guard let code = a[0].exactly(CodeItem.self) else { return [] }
            let function = asFunction(a[1])
            let stack = function.holes[0].stack
            let app: Application
            switch prepare(function, binding: [stack: 1], context) {
            case .failure(let why): return refusal(.codeMapRoot, why, context)
            case .success(let ready): app = ready
            }
            var mapped: [any Item] = []
            mapped.reserveCapacity(code.value.count)
            for item in code.value {
                guard PushStack.defaultStack(for: item) == stack else {
                    mapped.append(item)
                    continue
                }
                do throws(ApplicationFailure) {
                    mapped.append(try Interpreter.call(app, [item], context) ?? item)
                } catch {
                    return refusal(.codeMapRoot, error.refusal, context)
                }
            }
            return [Router(.code, CodeItem(mapped, call: context.recording(
                app.recorded(.codeMapRoot, a[0], producing: .code))))]
        }, produces: .results([.code]), observes: fillerStacks)
        .described("Maps a function over a code block's root items: `c f .codeMapRoot` takes the topmost function "
                   + "on `.function` with a hole and an output, puts each root item of its first hole's type in "
                   + "that hole, and gives the code block of the results, every other item passed through "
                   + "unchanged; a nested code block is one item; refuses when no function fits, filler runs "
                   + "short or steps run out.")
    }()

    // MARK: - Between a code block and a vector

    static func fromCodeItemsBehavior<V: VectorItem>(_ label: PushInstruction, _ type: V.Type) -> Behavior {
        Behavior.operation(label, takes: CodeItem.self, gives: V.self) { items in
            items.compactMap { $0.exactly(V.Scalar.self)?.value }
        }
        .described("Collects a code block's root items of one type: gives the \(V.Scalar.pushStack.noun)s among "
                   + "them, in order, as a \(V.pushStack.noun), skipping every other item (a nested code block "
                   + "included); a code block with none gives an empty one.")
    }

    static let stringFromCodeItems_Behavior =
        Behavior.operation(.stringFromCodeItems, takes: CodeItem.self, gives: StringItem.self) { items in
            String(items.compactMap { $0.exactly(CharItem.self)?.value })
        }
        .described("Collects a code block's root items of one type: gives the chars among them, in order, as a "
                   + "string, skipping every other item (a nested code block included); a code block with none "
                   + "gives an empty one.")

    static func codeFromVectorBehavior<V: VectorItem>(_ label: PushInstruction, _ type: V.Type) -> Behavior {
        Behavior.operation(label, takes: V.self, gives: CodeItem.self) { v in
            v.map { V.Scalar($0, call: []) }
        }
        .described("Gives a \(V.pushStack.noun)'s elements as the root items of a code block, in order; an empty "
                   + "one gives an empty code block. (`.\(V.pushStack.rawValue)Quote` wraps the whole "
                   + "\(V.pushStack.noun) as one item.)")
    }

    static let codeFromString_Behavior =
        Behavior.operation(.codeFromString, takes: StringItem.self, gives: CodeItem.self) { s in
            s.map { CharItem($0) }
        }
        .described("Gives a string's chars as the root items of a code block, in order; an empty one gives an "
                   + "empty code block. (`.stringQuote` wraps the whole string as one item.)")

    // MARK: - Positions and masks over the root items

    static let codeGatherRoot_Behavior =
        Behavior(.codeGatherRoot, requires: [.takes(.code), .reads(.vecInt)], tags: [.fallible],
                 behaviorClass: .operation, body: .values { a, recording in
            guard let code = a[0].exactly(CodeItem.self),
                  let positions = a[1].exactly(VecIntItem.self)?.value else { return [] }
            let source: [any Item] = [a[0], a[1], InstructionItem(.codeGatherRoot)]
            let count = code.value.count
            guard count > 0 || positions.isEmpty else {
                return [Behavior.refusal(
                    "Empty code block in .codeGatherRoot", kind: .emptyCollection, source: .codeGatherRoot,
                    call: recording(Behavior.reading([.vecInt: 1], producing: .error, from: source)))]
            }
            let taken = positions.map { code.value[Position.item($0, count: count)] }
            return [Router(.code, CodeItem(taken, call: recording(
                Behavior.reading([.vecInt: 1], producing: .code, from: source))))]
        }, produces: .results([.code]))
        .described("Takes the root items at several positions: `c p .codeGatherRoot` gives the code block of c's "
                   + "root item at each position in p, in p's order, where c is the top code block and p the top "
                   + "vector of ints; each position is clamped into range; takes c and leaves p; refuses an "
                   + "empty code block unless p is empty too.")

    /// A vector of bools with as many elements as the code block claimed first has root items.
    static let fitsRootItems: @Sendable (any Item, [any Item]) -> Bool = { candidate, claimed in
        guard let mask = candidate.exactly(VecBoolItem.self), let code = claimed[0].exactly(CodeItem.self)
        else { return false }
        return mask.value.count == code.value.count
    }

    static let codeKeepWhereRoot_Behavior =
        Behavior(.codeKeepWhereRoot, requires: [.takes(.code), .readsFirst(.vecBool, matching: fitsRootItems)],
                 tags: [], behaviorClass: .operation, body: .values { a, recording in
            guard let code = a[0].exactly(CodeItem.self),
                  let mask = a[1].exactly(VecBoolItem.self)?.value else { return [] }
            let kept = code.value.indices.filter { mask[$0] }.map { code.value[$0] }
            return [Router(.code, CodeItem(kept, call: recording(Behavior.reading(
                [.vecBool: 1], producing: .code, from: [a[0], a[1], InstructionItem(.codeKeepWhereRoot)]))))]
        }, produces: .results([.code]))
        .described("Keeps the root items where a mask is true, in order: `c m .codeKeepWhereRoot`, where c is the "
                   + "top code block and m the first vector of bools, from the top of `.vecBool` down, with as "
                   + "many elements as c has root items (a miss if there is none); takes c and leaves m.")

    // MARK: - Rearranging the root items

    static let codeRotateRoot_Behavior =
        Behavior.operation(.codeRotateRoot, takes: CodeItem.self, IntItem.self, gives: CodeItem.self) { c, n in
            let k = rotation(n, c.count)
            return Array(c[k...] + c[..<k])
        }
        .described("Rotates left: `c n .codeRotateRoot` moves the first n root items to the end (n of any sign, "
                   + "taken modulo their count).")

    static let codeInterleaveRoot_Behavior =
        Behavior.operation(.codeInterleaveRoot, takes: CodeItem.self, CodeItem.self, gives: CodeItem.self) { a, b in
            var items: [any Item] = []
            for index in 0..<max(a.count, b.count) {
                if index < a.count { items.append(a[index]) }
                if index < b.count { items.append(b[index]) }
            }
            return items
        }
        .described("Interleaves root items: `a b .codeInterleaveRoot` gives a[0] b[0] a[1] b[1] …, then the rest "
                   + "of the longer.")

    /// `c n .label`: the pieces of a code block's root items, each a code block.
    static func codePiecesBehavior(_ label: PushInstruction, sliding: Bool) -> Behavior {
        Behavior.operation(label, takes: CodeItem.self, IntItem.self, gives: CodeItem.self) { c, n throws(Refusal) in
            let parts = pieces(c.count, size: n, sliding: sliding)
            try checkSize(parts.reduce(0) { $0 + $1.length }, label)
            return parts.map { CodeItem(Array(c[$0.start ..< $0.start + $0.length])) }
        }
        .described(sliding
                   ? "Every window: `c n .\(label)` gives a code block of the code blocks of n consecutive root "
                     + "items, sliding by one (none when n exceeds their count; n below 1 counts as 1); refuses a "
                     + "result over the size limit."
                   : "Chunks: `c n .\(label)` gives a code block of the code blocks of n consecutive root items, "
                     + "the last possibly shorter (n below 1 counts as 1).")
    }

    // MARK: - Which root items are of one type

    /// A kind of root item with a mask: the name's middle, the stack such an
    /// item rests on, and how the summary names it.
    struct CodeItemKind {
        let name: String
        let stack: PushStack
        let noun: String
    }

    /// One for each literal a code block holds, and for instructions, which rest on `.exec`.
    static let codeItemKinds: [CodeItemKind] = [
        CodeItemKind(name: "Bool", stack: .bool, noun: "a bool"),
        CodeItemKind(name: "Int", stack: .int, noun: "an int"),
        CodeItemKind(name: "Double", stack: .double, noun: "a double"),
        CodeItemKind(name: "Char", stack: .char, noun: "a char"),
        CodeItemKind(name: "String", stack: .string, noun: "a string"),
        CodeItemKind(name: "VecBool", stack: .vecBool, noun: "a vector of bools"),
        CodeItemKind(name: "VecInt", stack: .vecInt, noun: "a vector of ints"),
        CodeItemKind(name: "VecDouble", stack: .vecDouble, noun: "a vector of doubles"),
        CodeItemKind(name: "VecString", stack: .vecString, noun: "a vector of strings"),
        CodeItemKind(name: "Code", stack: .code, noun: "a nested code block"),
        CodeItemKind(name: "Instruction", stack: .exec, noun: "an instruction")
    ]

    static func codeIsEachBehavior(_ label: PushInstruction, _ stack: PushStack, _ noun: String) -> Behavior {
        Behavior.operation(label, reads: CodeItem.self, gives: VecBoolItem.self) { c in
            c.map { stack == .exec ? $0 is InstructionItem : PushStack.defaultStack(for: $0) == stack }
        }
        .described("Pushes whether each root item of a code block is \(noun), as a vector of bools, leaving the "
                   + "code block; an empty one gives an empty vector.")
    }

    // MARK: - The family

    static let codeRootFormBehaviors: [PushInstruction: Behavior] = {
        var family: [PushInstruction: Behavior] = [
            .codeRotateRoot: codeRotateRoot_Behavior,
            .codeInterleaveRoot: codeInterleaveRoot_Behavior,
            .codeChunksRoot: codePiecesBehavior(.codeChunksRoot, sliding: false),
            .codeWindowsRoot: codePiecesBehavior(.codeWindowsRoot, sliding: true)
        ]
        for kind in codeItemKinds {
            let label = PushInstruction(rawValue: "codeIs\(kind.name)Each")!
            family[label] = codeIsEachBehavior(label, kind.stack, kind.noun)
        }
        return family
    }()

    static let codeCollectionBehaviors: [PushInstruction: Behavior] = [
        .codeMapRoot: codeMapRoot_Behavior,
        .vecBoolFromCodeItems: fromCodeItemsBehavior(.vecBoolFromCodeItems, VecBoolItem.self),
        .vecIntFromCodeItems: fromCodeItemsBehavior(.vecIntFromCodeItems, VecIntItem.self),
        .vecDoubleFromCodeItems: fromCodeItemsBehavior(.vecDoubleFromCodeItems, VecDoubleItem.self),
        .vecStringFromCodeItems: fromCodeItemsBehavior(.vecStringFromCodeItems, VecStringItem.self),
        .stringFromCodeItems: stringFromCodeItems_Behavior,
        .codeFromVecBool: codeFromVectorBehavior(.codeFromVecBool, VecBoolItem.self),
        .codeFromVecInt: codeFromVectorBehavior(.codeFromVecInt, VecIntItem.self),
        .codeFromVecDouble: codeFromVectorBehavior(.codeFromVecDouble, VecDoubleItem.self),
        .codeFromVecString: codeFromVectorBehavior(.codeFromVecString, VecStringItem.self),
        .codeFromString: codeFromString_Behavior,
        .codeGatherRoot: codeGatherRoot_Behavior,
        .codeKeepWhereRoot: codeKeepWhereRoot_Behavior
    ]
}
