//
//  Interpreter+Decisions.swift
//  Plunge
//
//  The decision log's hooks into a run: conditionals, selections and counted
//  loops, logged and, for counterfactual runs, flipped or forced (#57; moved
//  out of Interpreter.swift 2026-11-20).
//

nonisolated extension Interpreter {
    /// Runs a conditional and logs its choice, if it took its arguments: the
    /// Boolean consumed is the sign it decided rather than refused.
    ///
    /// A decision named in `config.flippedDecisions` is taken the other way: the
    /// deciding Boolean is replaced, history and all, by its negation before the
    /// conditional runs.
    func logDecision(_ action: PushInstruction, _ behavior: Behavior) {
        var pending = Decision.pending(action, step: counter, stacks: stacks)
        let bools = stacks[.bool]?.count ?? 0
        let flips = pending != nil && config.flippedDecisions?.contains(decisionsMade) == true
        if flips, let top = stacks.item(at: 0, on: .bool) as? BoolItem {
            var negated = BoolItem(!top.value)
            negated.call = top.call
            stacks[.bool]![0] = negated
        }
        behavior.act(on: self)
        guard (stacks[.bool]?.count ?? 0) == bools - 1, pending != nil else { return }
        decisionsMade += 1
        pending?.flipped = flips
        if let pending { log(pending) }
    }

    /// Runs a key lookup, code-point run or slot read and logs its choice, when it
    /// has more than one thing it could do. A choice named in
    /// `config.forcedChoices` is forced: the deciding int is replaced (history
    /// kept) by the forced option's for the instruction alone. A lookup or a
    /// code-point run reads its int and leaves it, so the plain one is put back
    /// after, and nothing else in the run sees the change; a slot read uses its
    /// int up, so there is nothing to put back.
    func logSelection(_ action: PushInstruction, _ behavior: Behavior) {
        guard let pending = Decision.pendingSelection(action, stacks: stacks, inputs: inputs,
                                                      constants: constants) else {
            behavior.act(on: self)
            return
        }
        var chosen = pending.chosen
        var forced: IntItem?
        if let option = config.forcedChoices?[decisionsMade], pending.options.indices.contains(option),
           option != chosen {
            var replaced = IntItem(pending.options[option])
            replaced.call = pending.selector.call
            stacks[.int]![pending.at] = replaced
            chosen = option
            forced = replaced
        }
        behavior.act(on: self)
        // A lookup leaves its key, so the plain one goes back. A slot read uses
        // its slot up: nothing is left to put back, and the int now at that
        // depth is some other item.
        if let forced, !Decision.slotReads.contains(action),
           let left = stacks.item(at: pending.at, on: .int)?.exactly(IntItem.self), left.value == forced.value {
            stacks[.int]![pending.at] = pending.selector
        }
        log(Decision(step: counter, instruction: action, selector: pending.selector,
                                     options: pending.options, chosen: chosen, naming: pending.naming,
                                     forced: forced != nil))
        decisionsMade += 1
    }

    /// Runs a counted loop (`Decision.countedLoops`) and logs its count as a
    /// decision, when it has its arguments: the deciding int (the count, or a
    /// range's end) with its history, and the number of passes it will make. A
    /// count named in `config.forcedChoices` is forced to that many passes: the
    /// deciding int, which the loop consumes, is replaced by one that makes them,
    /// keeping its history.
    func logCount(_ action: PushInstruction, _ behavior: Behavior) {
        let range = action == .codeDoRange
        guard let end = stacks.item(at: 0, on: .int)?.exactly(IntItem.self),
              stacks.item(at: 0, on: .code)?.exactly(CodeItem.self) != nil else {
            behavior.act(on: self)
            return
        }
        let origin = range ? stacks.item(at: 1, on: .int)?.exactly(IntItem.self) : nil
        let start = origin?.value
        if range && start == nil {
            behavior.act(on: self)
            return
        }
        // Ends too far apart for their difference to fit (Int.max to a negative
        // start, say) make as many passes as can be counted, as the loop itself
        // reads them (`IteratorItem.hasNextPass`); neither traps.
        func passes(_ value: Int) -> Int {
            guard let start else { return max(0, value) }
            guard value != start else { return 1 }
            let (difference, overflow) = value.subtractingReportingOverflow(start)
            return overflow ? .max : Int(clamping: difference.magnitude)
        }
        var made = passes(end.value)
        var forced = false
        if let wanted = config.forcedChoices?[decisionsMade], wanted >= 0, wanted != made {
            var value = wanted
            if let start {
                // A range makes at least one pass; it keeps its direction.
                let direction = end.value < start ? -1 : 1
                let (moved, overflow) = start.addingReportingOverflow(direction * max(1, wanted))
                value = overflow ? (direction < 0 ? .min : .max) : moved
            }
            var replaced = IntItem(value)
            replaced.call = end.call
            stacks[.int]![0] = replaced
            made = passes(value)
            forced = true
        }
        log(Decision(step: counter, instruction: action, count: end, passes: made,
                                     rangeStart: origin, forced: forced))
        decisionsMade += 1
        let iterators = stacks[.iterator]?.count ?? 0
        behavior.act(on: self)
        // The loop it started plays on the next step; its count is logged here.
        if (stacks[.iterator]?.count ?? 0) == iterators + 1 { loopLoggedAtStep = counter }
    }

    /// Adds `decision` to the log, unless the log already holds
    /// `config.maxLoggedDecisions`: a logged decision keeps its deciding item,
    /// history and all, so a long loop's log is held to that many. Decisions past
    /// the limit still count as places (`decisionsMade`), so flips and forcing
    /// by place are unchanged.
    func log(_ decision: Decision) {
        guard let count = decisionLog?.count, count < config.maxLoggedDecisions else { return }
        decisionLog?.append(decision)
    }

    /// How many depths from the top a selection's options are probed at, every
    /// one; deeper, only the depth taken and the stack's bottom are.
    static let probedDepths = 64

    /// What a structural step would do, in a form two probes can be compared by.
    /// A step that moves, copies or removes items says so exactly
    /// (`PositionEffect`). One that starts a loop (`DupItems`, which copies the
    /// top n items a pass at a time) is told apart by the depth that was asked,
    /// since a loop over n items and one over n + 1 are different loops; and one
    /// that does nothing is its own kind. Until 2026-12-24 a step that was not a
    /// `PositionEffect` was not logged at all, so `DupItems` and `DupTimes` chose
    /// by an int with no decision to show for it.
    private enum StepKey: Equatable {
        case positions(PositionEffect)
        case loop(over: Int)
        case unchanged

        init(_ step: StructuralStep, at depth: Int) {
            switch step {
            case .positions(let effect): self = .positions(effect)
            case .loop: self = .loop(over: depth)
            case .unchanged: self = .unchanged
            }
        }
    }

    /// A copy made n times (`DupTimes`), logged as a count, since that is what
    /// its int is: the copies are made one a pass by a repeating loop, and n is
    /// not clamped to the stack as a depth is. The deciding int with its
    /// history, and the passes it will make. A count named in
    /// `config.forcedChoices` is forced to that many, the int keeping its history.
    private func copies(_ name: PushInstruction, _ arguments: [any Item], counting count: IntItem,
                        _ view: StackView, _ step: ([any Item], StackView) -> StructuralStep) -> StructuralStep {
        var probe = arguments
        var made = max(0, count.value)
        var forced = false
        if let wanted = config.forcedChoices?[decisionsMade], wanted >= 0, wanted != made {
            var replaced = IntItem(wanted)
            replaced.call = count.call
            probe[0] = replaced
            made = wanted
            forced = true
        }
        log(Decision(step: counter, instruction: name, count: count, passes: made, forced: forced))
        decisionsMade += 1
        return step(probe, view)
    }

    /// Whether structural steps should go through ``select(_:_:_:_:)``.
    var watchesSelections: Bool { decisionLog != nil || config.forcedChoices != nil }

    /// Runs `behavior`, the one `action` names, and logs what `watch` says to.
    func actLogging(_ watch: Decision.Watch, _ action: PushInstruction, _ behavior: Behavior) {
        switch watch {
        case .conditional: logDecision(action, behavior)
        case .pending: logSelection(action, behavior)
        case .count: logCount(action, behavior)
        case .passes: logPasses(action, behavior)
        case .searches: logSearches(action, behavior)
        }
    }

    /// A selection's step: `step` run on `arguments` and `view`, with the choice
    /// logged when the depth (`arguments[0]`) could have done more than one thing,
    /// and forced to another option when `config.forcedChoices` names this place.
    ///
    /// The options are found by asking the step what each depth from 0 to the
    /// stack's count would do: depths are clamped into the stack, so no other
    /// depth does anything new. Neighboring depths that do the same thing are
    /// one option. Past ``probedDepths`` only the depth taken and the bottom are
    /// asked, so a deep stack's options are not all listed, but the one taken is.
    func select(_ name: PushInstruction, _ arguments: [any Item], _ view: StackView,
                _ step: ([any Item], StackView) -> StructuralStep) -> StructuralStep {
        guard Decision.depthSelections.contains(name), let depth = arguments.first?.exactly(IntItem.self) else {
            return step(arguments, view)
        }
        // A step that starts a loop (`DupItems`, `DupTimes`) has had its int
        // logged here, or had nothing to choose; either way the play that follows
        // is not the start of a loop to log.
        func noted(_ result: StructuralStep) -> StructuralStep {
            if case .loop = result { loopLoggedAtStep = counter }
            return result
        }
        if Decision.countedCopies.contains(name) {
            return noted(copies(name, arguments, counting: depth, view, step))
        }
        var options: [Int] = []
        var effects: [StepKey] = []
        var probe = arguments
        // Every depth near the top; past `probedDepths`, only the depth taken
        // and the bottom. Each probe's effect lists the positions it moves, so
        // probing every depth of a deep stack cost the square of its size.
        var depths = Array(0...min(view.count, Self.probedDepths - 1))
        for far in [min(max(depth.value, 0), view.count), view.count] where far > depths.last ?? 0 {
            depths.append(far)
        }
        for value in depths {
            probe[0] = IntItem(value)
            let effect = StepKey(step(probe, view), at: value)
            if effects.last != effect {
                options.append(value)
                effects.append(effect)
            }
        }
        guard options.count > 1 else { return noted(step(arguments, view)) }
        var taken = options.lastIndex { $0 <= depth.value } ?? 0
        var forced = false
        if let option = config.forcedChoices?[decisionsMade], effects.indices.contains(option), option != taken {
            var replaced = IntItem(options[option])
            replaced.call = depth.call
            probe[0] = replaced
            taken = option
            forced = true
        } else {
            probe = arguments
        }
        log(Decision(step: counter, instruction: name, selector: depth, options: options,
                                     chosen: taken, forced: forced))
        decisionsMade += 1
        return noted(step(probe, view))
    }
}
