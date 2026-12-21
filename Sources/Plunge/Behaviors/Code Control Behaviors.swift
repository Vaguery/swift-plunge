//
//  Code Control Behaviors.swift
//  Plunge
//
//  Created by Bill Tozier on 6/2/26.
//
//  The ten instructions that branch, loop and combine code blocks: `.codeIf`,
//  `.codeWhen`, `.codeWhile`, `.codeDoWhile`, `.codeDoTimes`, `.codeDoCount`,
//  `.codeDoRange`, `.codeY`, `.codeK` and `.codeS`. Each takes its code blocks
//  from `.code` and writes to `.exec` only what runs next, so each is named for
//  `.code`, as STYLE asks. They were `.execIf`, `.execWhen` and so on through
//  version 0.9.0, from the Push names (`exec_if`, `exec_do*times`), which date
//  from when their bodies were taken off `.exec`; renamed 2026-12-21. The
//  comments below that quote Klapaucius keep its own names.
//

import DequeModule

nonisolated extension Interpreter {

    // based on https://github.com/Vaguery/klapaucius/blob/17b55eb76feaa520a85d4df93597cccffe6bdba4/src/push/type/module/exec.clj#L335-L343
    //  "`:exec-do*while` pops the top of the `:exec` stack. It builds and pushes a continuation to the `:exec` stack which is `'([item] :exec-while [item])` (_Note_ the instruction is `:exec-while` in the continuation form)."
    static let codeDoWhile_Behavior =
        Behavior.control(
            .codeDoWhile,
            takes: [.bool, .code],
            tags: [.reEntrant],
            // Provenance: every result here is combinatory. The body copies are
            // duplications of the block (law 1b — containment leaves no mark),
            // and the `.codeWhile` and `.codeDo` tokens are freshly minted
            // (law 4). Nothing is derived, so nothing records a `call`.
            fxn: { a, _ in
                let (x, body) = (a[0] as! BoolItem, a[1])


                // Always runs the body at least once — `.exec` top→bottom is
                // body, .codeDo. On a false bool that is the only pass, and the
                // body goes under it, to land on `.code` once it has run, as every
                // finished loop returns its body (since 2026-11-09;
                // until then it was discarded).
                var results = [
                    Router(.exec, InstructionItem(.codeDo)),
                    Router(.exec, body)
                ]
                if !x.value { results.insert(Router(.exec, body), at: 0) }

                if x.value {
                    // …then re-supplies the body to `.code` and hands off to
                    // `.codeWhile`, which consults the next BOOL.

                    results.insert(
                        Router(
                            .exec,
                            InstructionItem(
                                .codeWhile)
                        ),
                        at: 0
                    )
                    results.insert(Router(.exec, body), at: 1)
                }
                return results
            }
        )
        .described(
            "Runs the body once and then, only if the bool it took beforehand was true, loops as `.codeWhile` does, "
            + "testing a new bool after each pass; when it stops, the body returns to `.code`.")

    // based on https://github.com/Vaguery/klapaucius/blob/17b55eb76feaa520a85d4df93597cccffe6bdba4/src/push/type/module/exec.clj#L13-L32
    //

    static let codeDoCount_Behavior =
        Behavior.control(
            .codeDoCount,
            takes: [.int, .code],
            tags: [.looping],
            // Counts from 0 up to `x`, leaving each index on `.int` for the body.
            //
            // It used to rewrite itself into an `.codeDoRange` continuation and let
            // that do the counting; now it simply builds the iterator that does,
            // and the delegation is gone. The bounds go *into* the iterator rather
            // than back onto `.int`.
            //
            // Provenance: the iterator records how to rebuild itself (see
            // `IteratorItem.reconstruction`); the `.iteratorPlay` token is freshly
            // minted (law 4). `origin` is the literal 0 whatever the arguments
            // were, so it is its own crux and records nothing.
            fxn: { a, recording in
                let (x, body) = (a[0] as! IntItem, a[1] as! CodeItem)

                guard x.value >= 1 else {
                    // No passes, so no indices: it declines exactly as
                    // `.codeDoTimes` does, the two differing only in the index each
                    // pass leaves. The body goes back to `.code`; the count is a
                    // claim of zero passes, consumed like `DupTimes`'s.
                    // (It used to send the count back through `.exec`, a leftover
                    // of the continuation form.)
                    return [Router(.code, body)]
                }

                // The count starts at a 0 this instruction supplies itself: a
                // minted constant, marked so a crux says where it came from.
                let origin = IntItem(0).minted(by: .codeDoCount, recording)

                return iteratorLoop(
                    kind: .counting(stride: 1),
                    origin: origin,
                    destination: x,
                    body: body,
                    emits: true, recording: recording
                )
            }
        )
        .described(
            "Counts: `n ( body ) .codeDoCount` pushes 0 to n − 1 in turn, running the body after each; the body "
            + "then returns to `.code`, at once if n < 1.")

    //        // based on https://github.com/Vaguery/klapaucius/blob/17b55eb76feaa520a85d4df93597cccffe6bdba4/src/push/type/module/exec.clj#L183-L203
    static let codeDoTimes_Behavior =
        Behavior.control(
            .codeDoTimes,
            takes: [.int, .code],
            tags: [.looping],
            // "Do the body, `x` times" — the index is the loop's business and is
            // never shown to the body, which is the whole of the difference from
            // `.codeDoCount`. That distinction is now one flag on the iterator
            // rather than a separate recursion.
            //
            // Provenance: the iterator records how to rebuild itself; the
            // `.iteratorPlay` token is freshly minted (law 4). The counter that
            // used to need `IteratorItem.steppedCall` to fold is gone — the
            // iterator holds the count, and never emits it.
            fxn: { a, recording in
                let (x, body) = (a[0] as! IntItem, a[1] as! CodeItem)


                guard x.value >= 1 else {
                    // No iteration: the body is returned to where it came from,
                    // which is now `.code`. It stays data rather than running,
                    // which is the whole point of the CodeItem change.
                    return [Router(.code, body)]
                }

                let origin = IntItem(0).minted(by: .codeDoTimes, recording)

                // Identical to `.codeDoCount`'s iterator but for `emits`, which is
                // the whole of the difference between the two instructions. `x` is
                // the destination, not `x - 1`: the range stops one short of its
                // destination (see `hasNextPass`), so counting 0 toward `x` is
                // exactly `x` passes.
                return iteratorLoop(
                    kind: .counting(stride: 1),
                    origin: origin,
                    destination: x,
                    body: body,
                    emits: false, recording: recording
                )
            }
        )
        .described(
            "Repeats: `n ( body ) .codeDoTimes` runs the body n times, pushing no index; the body then returns to "
            + "`.code`, at once if n < 1.")

    //        // using my own code as an example from: https://github.com/Vaguery/klapaucius/blob/17b55eb76feaa520a85d4df93597cccffe6bdba4/src/push/type/module/exec.clj#L83-L112
    static let codeDoRange_Behavior =
        Behavior.control(
            .codeDoRange,
            takes: [.int, .int, .code],
            tags: [.looping],
            // Steps an index from `y` toward `x`, leaving it on `.int` each pass.
            //
            // This is where `.call` used to blow up: the next counter recorded
            // `[y, x, .codeDoRange]` where `y` was the PREVIOUS counter, so the
            // chain deepened once per pass — and `y x .codeDoRange` does not
            // produce `y+1` in any case. The counter now names its origin and its
            // offset directly (`IteratorItem.projection`), which is O(1) without
            // needing anything folded.
            //
            // It also used to rebuild its own recursion as Push source every pass,
            // re-pushing both bounds and a fresh `.codeDoRange` token. The bounds
            // now go into the iterator and stay there; the counting is Swift's job.
            //
            // Provenance: the body copy is combinatory (laws 1 and 1b) and the
            // `.iteratorPlay` token is freshly minted (law 4). The iterator records
            // how to rebuild itself by state.
            fxn: { a, recording in
                let (x, y, body) = (a[0] as! IntItem, a[1] as! IntItem, a[2] as! CodeItem)

                // The stride is the direction to travel, and equal bounds are a
                // single pass either way.
                let direction = y.value <= x.value ? 1 : -1

                // **Exclusive of the destination**, like every other counted loop
                // (`codeDoCount`, `codeDoTimes`, `iteratorFromIntRange`):
                // `4 7 .codeDoRange` emits 4, 5, 6, and equal bounds make one pass.
                // (Inclusive, as in Push3, from 2026-11-07 to 2026-11-09, when the
                // language's ranges were made to agree.)
                let destination = x

                return iteratorLoop(
                    kind: .counting(stride: direction),
                    origin: y,
                    destination: destination,
                    body: body,
                    emits: true, recording: recording
                )
            }
        )
        .described(
            "Counts: `a b ( body ) .codeDoRange` pushes a, then each int by ±1 up to but not including b (one "
            + "pass when a = b), running the body after each; the body then returns to `.code`.")

    /// Build an iterator and hand it to `.iteratorPlay` — the shape every looping
    /// instruction in the language now reduces to, whether it counts a range or
    /// walks a collection.
    ///
    /// `.exec` top→bottom ends up `.iteratorPlay`, so the iterator is resting on
    /// `.iterator` by the time it fires. The loop's whole state travels inside it;
    /// none of the counting or walking is expressed in Push any more.
    ///
    /// `destination` is nil for a walker, whose end is its origin's own length.
    /// `originSource` names the instruction when `origin` is a code block it made
    /// itself and not one of its arguments (`IteratorItem.originSource`).
    /// Burial is 0 and deliberately not a parameter: these are all tight loops,
    /// and never gathering a burial is exactly how they avoid paying for one.
    static func iteratorLoop(
        kind: IteratorKind,
        origin: any Item,
        destination: (any Item)? = nil,
        body: CodeItem?,
        emits: Bool,
        originSource: PushInstruction? = nil,
        recording: ProvenanceRecording
    ) -> [Router] {
        var iterator = IteratorItem(
            kind: kind,
            origin: origin,
            destination: destination,
            body: body,
            emits: emits)
        iterator.originSource = originSource
        iterator.call = recording(iterator.reconstruction())

        return [
            Router(.exec, InstructionItem(.iteratorPlay)),
            Router(.iterator, iterator)
        ]
    }

    static let codeIf_Behavior =
        Behavior.control(
            .codeIf,
            takes: [.bool, .code, .code],
            // Provenance: selecting one of two blocks and discarding the other
            // changes no value, so this is a pure combinator (law 1) and records
            // nothing. The branch not taken simply never contributes to
            // anything's crux.
            //
            // The chosen block RUNS — `.exec` top→bottom is chosen, .codeDo.
            // Selecting a block *without* running it is what the `.code`
            // combinators are for.
            fxn: { a, _ in
                // Argument order reverses when a code argument moves from `.exec`
                // to `.code`: `.exec` was read forward from the program, but
                // `.code` is a stack, so the LAST-written block is on top and
                // arrives as a[1]. The rest of the language reads postfix
                // arguments first-written-first (`2 3 .intSubtract` is 2-3, with
                // the 2 at a[1]), so `( then ) ( else ) .codeIf` keeps that:
                // a[2] is `then`.
                let (x, elseBlock, thenBlock) = (a[0] as! BoolItem, a[1], a[2])
                let result = x.value ? thenBlock : elseBlock
                return [
                    Router(.exec, InstructionItem(.codeDo)),
                    Router(.exec, result)
                ]
            }
        )
        .described(
            "Branches: `( then ) ( else ) .codeIf` runs then when the bool is true and else otherwise, discarding " +
            "the other code block.")

    static let codeK_Behavior =
        Behavior.control(
            .codeK,
            takes: [.code, .code],
            // The K combinator: keep the first, discard the second. Law 1 — no
            // value changes. The kept block runs, as it did when it was handed
            // back to `.exec`, which is why this is control: it writes the
            // continuation.
            fxn: { a, _ in
                // `K x y = x` keeps the first-written block, which off `.code`
                // arrives as a[1] — see the note on `codeIf` about the order
                // reversing with the move from `.exec`.
                let x = a[1]
                return [
                    Router(.exec, InstructionItem(.codeDo)),
                    Router(.exec, x)
                ]
            }
        )
        .described("Keeps the first code block: `( a ) ( b ) .codeK` runs a and discards b.")

    static let codeY_Behavior =
        Behavior.control(
            .codeY,
            takes: [.code],
            tags: [.reEntrant, .risky],
            // Law 1 throughout: the block is duplicated and the `.codeY` and
            // `.codeDo` tokens are freshly minted.
            //
            // `.exec` top→bottom: x, .codeDo, x, .codeY — run the body, then
            // re-supply it to `.code` and recur. Routers are prepended one at a
            // time, so their order is the reverse of the resulting stack.
            fxn: { a, _ in
                let x = a[0]
                return [
                    Router(.exec, InstructionItem(.codeY)),
                    Router(.exec, x),
                    Router(.exec, InstructionItem(.codeDo)),
                    Router(.exec, x)
                ]
            }
        )
        .described(
            "Recurs: `( a ) .codeY` runs a, then puts a back on `.code` and runs `.codeY` again, looping until the "
            + "steps run out or the body intervenes.")

    static let codeS_Behavior =
        Behavior.control(
            .codeS,
            takes: [.code, .code, .code],
            // The S combinator: `S x y z` → `x z (y z)`. Pure rearrangement, so
            // law 1 — nothing is recorded.
            //
            // Each of the four runs needs its own `.codeDo`, since `.exec`
            // top→bottom is x, z, y, z and every one of them is a block. The
            // `(y z)` grouping flattens harmlessly: `.exec` is flat, so `x z (y z)`
            // and `x z y z` execute identically.
            fxn: { a, _ in
                // Written `x y z .codeS`, so off `.code` the top is z — see the
                // note on `codeIf` about the order reversing with the move from
                // `.exec`.
                let (x, y, z) = (a[2], a[1], a[0])


                return [
                    Router(.exec, InstructionItem(.codeDo)),
                    Router(.exec, z),
                    Router(.exec, InstructionItem(.codeDo)),
                    Router(.exec, y),
                    Router(.exec, InstructionItem(.codeDo)),
                    Router(.exec, z),
                    Router(.exec, InstructionItem(.codeDo)),
                    Router(.exec, x)
                ]
            }
        )
        .described("Applies the S combinator: `( a ) ( b ) ( c ) .codeS` runs a, c, b, then c again.")

    static let codeWhen_Behavior =
        Behavior.control(
            .codeWhen,
            takes: [.bool, .code],
            // Law 1: the block passes through untouched when the guard holds,
            // and runs. When it does not hold, it is discarded.
            fxn: { a, _ in
                var (x, body) = (a[0] as! BoolItem, a[1])
                var results = [Router]()

                if x.value {
                    results = [
                        Router(.exec, InstructionItem(.codeDo)),
                        Router(.exec, body)
                    ]
                }
                return results
            }
        )
        .described("Runs the code block when the bool is true and discards it otherwise: `.codeIf` with an empty " +
            "else. `.codeDoIf` leaves it on `.code` instead.")

    static let codeWhile_Behavior =
        Behavior.control(
            .codeWhile,
            takes: [.bool, .code],
            tags: [.reEntrant],
            // Provenance: as `codeDoWhile` — body copies (laws 1 and 1b) and
            // freshly minted continuation tokens (law 4). Nothing is derived.
            //
            // On a true guard, `.exec` top→bottom is body, .codeDo, body,
            // .codeWhile: run the body, re-supply it to `.code`, and re-test the
            // next BOOL. A false guard ends the loop and returns the body to
            // `.code`, as every finished loop does (since 2026-11-09;
            // until then it was discarded).
            fxn: { a, _ in
                let (x, body) = (a[0] as! BoolItem, a[1])

                var results = [Router(.code, body)]

                if x.value {


                    results = [
                        Router(
                            .exec,
                            InstructionItem(
                                .codeWhile)
                        ),
                        Router(.exec, body),
                        Router(.exec, InstructionItem(.codeDo)),
                        Router(.exec, body)
                    ]
                }
                return results
            }
        )
        .described(
            "Loops: runs the body while the top bool is true, taking a new bool before each pass; a false bool ends "
            + "the loop and returns the body to `.code`.")

    static let codeControlBehaviors: [PushInstruction: Behavior] =
    [
        .codeDoCount: codeDoCount_Behavior,
        .codeDoRange: codeDoRange_Behavior,
        .codeDoTimes: codeDoTimes_Behavior,
        .codeDoWhile: codeDoWhile_Behavior,
        .codeIf: codeIf_Behavior,
        .codeK: codeK_Behavior,
        .codeS: codeS_Behavior,
        .codeWhen: codeWhen_Behavior,
        .codeWhile: codeWhile_Behavior,
        .codeY: codeY_Behavior
    ]
}
