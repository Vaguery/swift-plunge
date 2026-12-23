//
//  Code Body Behaviors.swift
//  Plunge
//
//  A code block as the body of a map or a filter (2026-12-23), with no iterator
//  in between.
//
//  A function was the only direct argument a collection's map took. A code
//  block could do the same work only by way of an iterator:
//  `( body ) 0 0 true .iteratorFromVecInt .vecFromIterator`, six tokens, and
//  the form the engine's own lift template writes.
//
//  - **`v ( body ) .vecIntMapDo`** runs the body once for each element and
//    gives the collection of what it made. `( .intDup .intMultiply )` squares.
//  - **`v ( body ) .vecIntFilterDo`** keeps the elements for which the body
//    made `true`.
//
//  - **`v ( body ) .vecIntMapDoVerbose`** keeps everything the body left: one
//    code block for each element, all inside one code block on `.code`.
//
//  There is one of each for the four vectors and for strings.
//
//  **What a body "makes" is the last thing it pushed** (the maintainer's
//  ruling, 2026-12-23, "for now"). The element is pushed onto its stack in a
//  sandbox, the body runs there, and the item on top of the stack pushed to
//  last is the result. Everything else the body left is discarded. This is the
//  rule `.vecFromIterator` already had for an iterator's body, so `MapDo` is
//  that six-token program and nothing else, and a test holds the two equal.
//
//  The ruling came with a caution worth keeping here: the rule throws work
//  away, and a long body is unlikely to end on the right push by chance. It
//  stands until a body can return more than one value (a tuple, or a vector
//  for each stack it pushed to; see the planning notes on multi-output
//  functions).
//
//  What follows from it:
//
//  - A body that pushes nothing leaves the element as its result, so a map
//    passes that element through, as `.vecIntMap` does when its function gives
//    nothing.
//  - A map's results must be of one collectable type, or it refuses
//    (`mixedTypes`). Chars collect into a string.
//  - A filter keeps an element when the last push is the bool `true`. Anything
//    else drops it: `false`, a value that is not a bool, or (but for a vector
//    of bools) a body that pushed nothing.
//  - An empty collection maps and filters to itself; the body is not run.
//
//  Both take the collection and the code block. Steps the bodies take are
//  charged to the run, and running out refuses.
//
//  Provenance: the result records its collection, the body and the
//  instruction. A filter's elements keep their origins, as `KeepWhere`'s do.
//

nonisolated extension Interpreter {

    /// The collections with a `MapDo` and a `FilterDo`.
    static let bodyCollections: [PushStack] = [.vecBool, .vecInt, .vecDouble, .vecString, .string]

    /// `v ( body ) .label`: the collection of each element's last push.
    static func mapDo(_ label: PushInstruction, on stack: PushStack) -> Behavior {
        Behavior.applying(
            label, takes: [stack, .code], tags: [.fallible],
            produces: .alternatives(bodyCollections.map { [$0] }),
            body: { a, context in
                guard let body = a[1].exactly(CodeItem.self) else { return [] }
                let elements = Interpreter.elements(of: a[0], context.recording)
                guard !elements.items.isEmpty else { return [Router(stack, a[0])] }
                var results: [any Item] = []
                results.reserveCapacity(elements.items.count)
                for item in elements.items {
                    do throws(ApplicationFailure) {
                        results.append(try Interpreter.apply(body, after: item, in: context) ?? item)
                    } catch {
                        return refusal(label, error.refusal, context)
                    }
                }
                let call = context.recording([a[0], a[1], InstructionItem(label)])
                guard let made = collected(results, call: call), let resting = PushStack.defaultStack(for: made)
                else {
                    return refusal(label, Refusal("the body's results are not all one collectable type",
                                                  kind: .mixedTypes), context)
                }
                return [Router(resting, made)]
            })
        .described("Maps a code block over a \(stack.noun): `v ( body ) .\(label)` pushes each element in a sandbox, "
                   + "runs the body there, and gives the collection of the last thing each run pushed (chars as "
                   + "a string); a body that pushes nothing passes its element through; takes both; an empty "
                   + "\(stack.noun) comes back as it is; refuses when the results are not all one type a "
                   + "collection holds, or steps run out.")
    }

    /// `v ( body ) .label`: the elements whose body's last push is `true`.
    static func filterDo(_ label: PushInstruction, on stack: PushStack) -> Behavior {
        Behavior.applying(
            label, takes: [stack, .code], tags: [.fallible], produces: .results([stack]),
            body: { a, context in
                guard let body = a[1].exactly(CodeItem.self) else { return [] }
                let elements = Interpreter.elements(of: a[0], context.recording)
                var kept: [Int] = []
                for (index, item) in elements.items.enumerated() {
                    do throws(ApplicationFailure) {
                        let made = try Interpreter.apply(body, after: item, in: context) ?? item
                        if made.exactly(BoolItem.self)?.value == true { kept.append(index) }
                    } catch {
                        return refusal(label, error.refusal, context)
                    }
                }
                let call = context.recording([a[0], a[1], InstructionItem(label)])
                return [Router(stack, elements.rebuild(kept, call))]
            })
        .described("Filters a \(stack.noun) by a code block: `v ( body ) .\(label)` pushes each element in a "
                   + "sandbox, runs the body there, and keeps the elements for which the last thing pushed is "
                   + "`true`, in order; takes both; refuses when steps run out.")
    }

    /// The stack-fed form, kept whole: `element` and then `body` run in a
    /// sandbox, and everything left on its stacks comes back. Each stack's items
    /// are listed bottom to top, the stacks in the language's fixed order, so the
    /// list, run as a program, puts every stack back as the body left it. The
    /// channels (`.error`, `.print`) are left out, as errors raised in a sandbox
    /// stay there.
    static func everything(leftBy body: CodeItem, after element: any Item,
                           in context: ReadContext) throws(ApplicationFailure) -> [any Item] {
        let sub = try sandbox([element] + body.value, binding: [:], in: context)
        return PushStack.allCases.filter { !$0.isChannel && $0 != .exec }.flatMap { stack in
            (sub.stacks[stack] ?? []).reversed()
        }
    }

    /// `v ( body ) .label`: a code block for each element, holding everything
    /// the body left.
    ///
    /// The alternative to `MapDo`'s last-push rule (the maintainer's ruling,
    /// 2026-12-23): nothing a body made is thrown away. Each element's block
    /// lists what its sandbox held at the end, each stack bottom to top and the
    /// stacks in the language's fixed order, so the block run as a program puts
    /// those stacks back. An element the body never took is still there, and is
    /// in its block. A body that leaves nothing gives `( )`, so there is always
    /// one block for each element, in the collection's order.
    ///
    /// The size is counted as the blocks are gathered, as the code maps count
    /// theirs, and the result refuses at the first block that takes it over a
    /// limit, without running the body on the elements still to come.
    static func mapDoVerbose(_ label: PushInstruction, on stack: PushStack) -> Behavior {
        Behavior.applying(
            label, takes: [stack, .code], tags: [.fallible], produces: .results([.code]),
            body: { a, context in
                guard let body = a[1].exactly(CodeItem.self) else { return [] }
                var blocks: [any Item] = []
                var points = 1, weight = 1
                for item in Interpreter.elements(of: a[0], context.recording).items {
                    let block: CodeItem
                    do throws(ApplicationFailure) {
                        block = CodeItem(try Interpreter.everything(leftBy: body, after: item, in: context))
                    } catch {
                        return refusal(label, error.refusal, context)
                    }
                    points = points.addingReportingOverflow(block.pointCount).partialValue
                    weight = weight.addingReportingOverflow(block.weight).partialValue
                    guard points >= 0, points <= context.maxCodePoints, weight >= 0,
                          weight <= context.maxItemWeight else {
                        return refusal(label, Refusal("the code block of results would pass a size limit",
                                                      kind: .sizeRefusal), context)
                    }
                    blocks.append(block)
                }
                let call = context.recording([a[0], a[1], InstructionItem(label)])
                return [Router(.code, CodeItem(blocks, call: call))]
            })
        .described("Runs a code block on each element of a \(stack.noun) and keeps everything: "
                   + "`v ( body ) .\(label)` pushes each element in a sandbox, runs the body there, and gives one "
                   + "code block for each element, holding all that was left on the sandbox's stacks (each stack "
                   + "bottom to top), all inside one code block; a body that leaves nothing gives `( )`; takes "
                   + "both; an empty \(stack.noun) gives `( )`; refuses when steps run out or the result passes "
                   + "a size limit.")
    }

    // MARK: - The family

    static let codeBodyBehaviors: [PushInstruction: Behavior] = {
        var family: [PushInstruction: Behavior] = [:]
        for stack in bodyCollections {
            let map = PushInstruction(rawValue: "\(stack.rawValue)MapDo")!
            family[map] = mapDo(map, on: stack)
            let filter = PushInstruction(rawValue: "\(stack.rawValue)FilterDo")!
            family[filter] = filterDo(filter, on: stack)
            let verbose = PushInstruction(rawValue: "\(stack.rawValue)MapDoVerbose")!
            family[verbose] = mapDoVerbose(verbose, on: stack)
        }
        return family
    }()
}
