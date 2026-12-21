//
//  CruxCompression.swift
//  Plunge
//
//  Created by Bill Tozier on 7/22/26.
//
//  PROTOTYPE — a two-pass crux composition that collapses the linear provenance a
//  loop leaves behind. `crux()` flattens an item's history to a leaf sequence; a
//  counted loop (`.codeDoTimes`) folding one accumulator produces
//  `seed  body body … body` — the body block repeated once per pass, growing O(N).
//  This pass finds that repeated trailing block and rewrites it as
//  `seed  ( body )  N  .codeDoTimes`, which re-runs to the same value in O(body).
//
//  It is the mechanism that let `maxIterations` retire (deleted 2026-11-08): with
//  the actual pass count recorded compactly and reconstructably, a loop can run to
//  `stepLimit` without its crux blowing up or being elided. Scoped to the exact-repeat case
//  (`.codeDoTimes`, no per-pass index); varying-index loops (`.codeDoRange`) and
//  recursion are the deferred harder cases.
//
/// Shortens a crux by folding its repeats into loops.
///
/// A counted loop that builds up one value leaves a crux with the loop's body
/// written out once for each pass. ``compressed(_:)`` rewrites such a run as
/// the body, a count and `.codeDoTimes`, which runs to the same value. The
/// interpreter does this for the histories it records; these functions do it
/// for a crux you already hold. See <doc:Provenance>.
public nonisolated enum CruxCompression {

    /// Collapse the longest repeated trailing code block in a flat crux into a counted
    /// loop. Returns the input unchanged when no worthwhile repeat is found.
    ///
    /// Compose it at the boundary where a crux is rendered or stored — e.g.
    /// `CodeItem(CruxCompression.compressed(item.crux())).pretty()` — so a long
    /// loop reads as `seed ( body ) N .codeDoTimes` instead of `body`×N.
    public static func compressed(_ crux: [any Item]) -> [any Item] {
        let n = crux.count
        guard n >= 4 else { return crux }

        // The fundamental repeat: the period whose repeated trailing region is
        // longest (ties → smallest period, since a shorter body is the true one).
        var best: (period: Int, region: Int)?
        for period in 1...(n / 2) {
            var matched = 0
            var i = n - 1
            while i - period >= 0 && crux[i].isEqual(to: crux[i - period]) {
                matched += 1
                i -= 1
            }
            guard matched >= period else { continue }        // at least two full blocks
            let blocks = matched / period + 1                // + the block the tail matched against
            let region = blocks * period
            guard blocks >= 2, region <= n else { continue }
            if region > (best?.region ?? 0) { best = (period, region) }
        }

        guard let best else { return crux }
        let period = best.period
        let count = best.region / period
        let prefix = Array(crux[0 ..< (n - best.region)])    // the seed, untouched
        let body = Array(crux[(n - period) ..< n])           // one repeat unit
        // A finished loop hands its body back to `.code`; the crux discards it.
        return prefix + [CodeItem(body), IntItem(count), InstructionItem(.codeDoTimes), InstructionItem(.codePop)]
    }
}

// MARK: - Folding a loop's chain at the push boundary

/// **A loop's accumulator is a chain.** `0 ( 1 .intAdd ) 5000 .codeDoTimes`
/// leaves 5000 with a history 5000 levels deep, each level `[previous, 1,
/// .intAdd]`. It is honestly linear, and a history deeper than `maxCallDepth`
/// is elided (releasing it costs a stack frame per level). Folded, it is
/// `0 ( 1 .intAdd ) 5000 .codeDoTimes` again: one level over the seed, ordinary
/// runnable Push that replays the chain pass by pass.
///
/// `Interpreter.push` folds a history that is over budget before it elides one,
/// and keeps the fold if that brings it within budget. A chain that keeps
/// growing folds again, and the new levels join the old fold (`K` passes become
/// `K + M`), so a loop that runs to `stepLimit` keeps its history.
///
/// **A fixed point.** The levels a fold matches are compared by structure, not
/// by identity, and the fold is a function of the history alone; a replay
/// rebuilds the chain level by level, crosses the budget at the same level, and
/// folds it the same way.
nonisolated extension CruxCompression {

    /// `item` with the chain under it folded into a counted loop, or nil if its
    /// history is not a chain of at least `minimumPasses` identical levels.
    ///
    /// A level is a node whose `call` starts with the level below and goes on
    /// with the same elements (by structure) as every other level: the loop's
    /// body. The body runs after the level below, so it is written as its
    /// elements' cruxes, and the chain as `seed ( body ) K .codeDoTimes .codePop`:
    /// a finished loop hands its body back to `.code` (`iteratorFarewell`), and
    /// the crux must leave nothing but its item.
    static func folded(_ item: any Item, minimumPasses: Int = 3) -> (any Item)? {
        guard let holder = item as? any HoldsCall else { return nil }
        let top = item.call
        guard top.count >= 2, !top[0].call.isEmpty else { return nil }
        let sides = Array(top.dropFirst())

        // Walk down while each level has the same sides.
        var passes = 1
        var seed = top[0]
        while seed.call.count == top.count,
              zip(seed.call.dropFirst(), sides).allSatisfy({ sameHistory($0, $1) }) {
            passes += 1
            seed = seed.call[0]
        }

        // Decided before the body's crux is built: that costs the sides' whole
        // histories, and an over-budget push that is no chain would pay it on
        // every push only to be elided.
        let earlier = Fold(seed)
        guard passes >= minimumPasses || earlier != nil else { return nil }
        let body = sides.flatMap { $0.crux() }
        var count = passes
        // A chain that has folded before: its seed is the earlier fold, with
        // the same body. The new passes join it.
        if let earlier, sameLeaves(earlier.body, body) {
            seed = earlier.seed
            count += earlier.count
        } else if passes < minimumPasses {
            return nil
        }
        let call: [any Item] = [seed, CodeItem(body), IntItem(count), InstructionItem(.codeDoTimes),
                                InstructionItem(.codePop)]
        return holder.recalled(call)
    }

    /// The parts of a fold: `seed ( body ) count .codeDoTimes .codePop`.
    struct Fold {
        let seed: any Item
        let body: [any Item]
        let count: Int

        init(seed: any Item, body: [any Item], count: Int) {
            (self.seed, self.body, self.count) = (seed, body, count)
        }

        /// The fold `item`'s `call` is, if it is one.
        init?(_ item: any Item) {
            let call = item.call
            guard call.count == 5,
                  call[3].exactly(InstructionItem.self)?.value == .codeDoTimes,
                  call[4].exactly(InstructionItem.self)?.value == .codePop,
                  let count = call[2].exactly(IntItem.self), call[2].call.isEmpty,
                  let body = call[1].exactly(CodeItem.self), call[1].call.isEmpty
            else { return nil }
            (seed, self.body, self.count) = (call[0], body.value, count.value)
        }
    }

    /// Whether `left` and `right` have the same history, compared by structure:
    /// the same leaves, in the same tree. Identical storage answers at once.
    /// Gives up (answers no) past `budget` comparisons, which keeps a fold's walk
    /// bounded without making its answer depend on anything but the histories.
    static func sameHistory(_ left: any Item, _ right: any Item, budget: Int = 4_096) -> Bool {
        var pending: [(any Item, any Item)] = [(left, right)]
        var spent = 0
        while let (one, other) = pending.popLast() {
            spent += 1
            guard spent <= budget, type(of: one) == type(of: other) else { return false }
            let oneCall = one.call, otherCall = other.call
            guard oneCall.count == otherCall.count else { return false }
            if oneCall.isEmpty {
                // As a program would be written: a read value is only a note.
                guard sameLeaf(one, other) else { return false }
                continue
            }
            if CruxSharing.key(one) == CruxSharing.key(other) { continue }
            // Depth is structural (one more than the deepest argument), so two
            // histories of different depths differ, found without walking them:
            // a loop that feeds its running value back in, as a Collatz step
            // does, compares histories one pass apart at every node, and walking
            // each to the budget was most of rolling one (2026-11-29).
            guard one.callDepth == other.callDepth, one.isEqual(to: other) else { return false }
            pending.append(contentsOf: zip(oneCall, otherCall).map { ($0, $1) })
        }
        return true
    }

    /// Whether two leaves would be written the same in a program: an input or
    /// constant token without the value it read (only a note), anything else as
    /// it prints. A code block is compared item by item, stopping at the first
    /// difference, and two blocks with the same storage (one copied by dup or
    /// yank) answer at once: a program that edits code can build blocks of many
    /// thousands of items, and writing two out to compare them was most of the
    /// cost of rolling such a history (2026-11-29).
    static func sameLeaf(_ one: any Item, _ other: any Item) -> Bool {
        var pending: [(any Item, any Item)] = [(one, other)]
        while let (left, right) = pending.popLast() {
            if let leftBlock = left.exactly(CodeItem.self), let rightBlock = right.exactly(CodeItem.self) {
                let leftItems = leftBlock.value, rightItems = rightBlock.value
                guard leftItems.count == rightItems.count else { return false }
                if sameStorage(leftItems, rightItems) { continue }
                pending.append(contentsOf: zip(leftItems, rightItems).map { ($0, $1) })
                continue
            }
            // The commonest leaves compared without writing them out (as most of
            // rolling a long Collatz history did, 2026-11-29): an instruction is
            // written as its name alone, and an int as its value.
            if let leftToken = left.exactly(InstructionItem.self),
               let rightToken = right.exactly(InstructionItem.self) {
                guard leftToken.value == rightToken.value else { return false }
                continue
            }
            if let leftInt = left.exactly(IntItem.self), let rightInt = right.exactly(IntItem.self) {
                guard leftInt.value == rightInt.value else { return false }
                continue
            }
            guard type(of: left) == type(of: right), left.prettyProgram() == right.prettyProgram() else { return false }
        }
        return true
    }

    /// Whether two arrays share one buffer.
    private static func sameStorage(_ left: [any Item], _ right: [any Item]) -> Bool {
        left.withUnsafeBufferPointer { leftBuffer in
            right.withUnsafeBufferPointer { $0.baseAddress == leftBuffer.baseAddress }
        }
    }

    /// Whether two leaf sequences would run the same.
    static func sameLeaves(_ left: [any Item], _ right: [any Item]) -> Bool {
        left.count == right.count && zip(left, right).allSatisfy { sameLeaf($0, $1) }
    }

    /// Roughly how many steps running `crux` takes: one per item, and a counted
    /// loop's body once per pass. A replay needs a step budget, and a folded or
    /// rolled crux is short but runs long.
    ///
    /// It knows the three counted loops a crux is written with: `.codeDoTimes`,
    /// which folding writes; and `.codeDoCount` and `.codeDoRange`, which rolling
    /// by index writes. Until 2026-12-18 it knew only the first, so a crux rolled
    /// by index was budgeted as if its loop ran once, and a replay of one with
    /// many passes ran out of steps. The decision fuzzer read that as a rolled
    /// crux that replays otherwise.
    ///
    /// **It does not count what a function application charges.** An instruction
    /// that runs a function in a sandbox (a map, a fold, an iteration) is one
    /// item, and charges the run every step its applications take: `.intInc`
    /// mapped over a thousand ints is three items and over two thousand steps.
    /// A budget for a replay should use ``replaySteps(_:perApplication:)``.
    public static func replaySteps(_ crux: [any Item]) -> Int {
        replaySteps(crux, perApplication: 0)
    }

    /// ``replaySteps(_:)`` with `perApplication` more steps for every instruction
    /// that runs a function in a sandbox, in a loop once for each pass.
    ///
    /// What such an instruction charges depends on its function and its
    /// collection, which the crux's length does not show. One bound is known: in
    /// the run that made the value, it charged no more than that run's step
    /// limit. Pass that limit, and the result is a budget enough for a crux that
    /// repeats one application many times, as an abstract crux does when it
    /// writes a shared part out once for each use (2026-12-19; found by the
    /// distilled-crux fuzzer, on a crux of 152 items whose abstract form wrote
    /// one `.stringMinBy` 64 times).
    public static func replaySteps(_ crux: [any Item], perApplication: Int) -> Int {
        var steps = 0
        for index in crux.indices {
            steps = steps.addingReportingOverflow(1).partialValue
            if perApplication > 0, let instruction = crux[index].exactly(InstructionItem.self)?.value,
               runsAFunction(instruction) {
                let (more, overflow) = steps.addingReportingOverflow(perApplication)
                steps = overflow ? .max : more
            }
            guard let loop = countedLoop(at: index, in: crux) else { continue }
            let pass = replaySteps(loop.body.value, perApplication: perApplication)
                .addingReportingOverflow(4)
            let (total, overflow) = pass.partialValue.multipliedReportingOverflow(by: loop.passes)
            let (sum, over) = steps.addingReportingOverflow(total)
            steps = pass.overflow || overflow || over ? .max : sum
        }
        return steps
    }

    /// Whether `instruction` runs a function in a sandbox, charging the run for
    /// the steps it takes there: the bodies that report work done
    /// (`BehaviorBody.applying` and `.controlApplying`).
    static func runsAFunction(_ instruction: PushInstruction) -> Bool {
        switch Interpreter.languageTable[instruction]?.body {
        case .applying, .controlApplying: true
        default: false
        }
    }

    /// The body and the number of passes of the counted loop whose instruction is
    /// at `index`, when its count is written as a literal just before it; nil for
    /// anything else. `.codeDoTimes` and `.codeDoCount` take a count and a body,
    /// from different stacks, so a crux may write the two in either order.
    /// `.codeDoRange` takes its two bounds and then its body, and makes one pass
    /// when the bounds are equal.
    private static func countedLoop(at index: Int, in crux: [any Item]) -> (body: CodeItem, passes: Int)? {
        guard let instruction = crux[index].exactly(InstructionItem.self)?.value, index >= 2 else { return nil }
        switch instruction {
        case .codeDoTimes, .codeDoCount:
            let (first, second) = (crux[index - 2], crux[index - 1])
            if let body = second.exactly(CodeItem.self), let count = first.exactly(IntItem.self) {
                return (body, max(0, count.value))
            }
            if let body = first.exactly(CodeItem.self), let count = second.exactly(IntItem.self) {
                return (body, max(0, count.value))
            }
            return nil
        case .codeDoRange:
            guard index >= 3, let body = crux[index - 1].exactly(CodeItem.self),
                  let end = crux[index - 2].exactly(IntItem.self),
                  let start = crux[index - 3].exactly(IntItem.self) else { return nil }
            let (distance, overflow) = end.value.subtractingReportingOverflow(start.value)
            return (body, overflow ? .max : max(1, Int(clamping: distance.magnitude)))
        default:
            return nil
        }
    }
}
