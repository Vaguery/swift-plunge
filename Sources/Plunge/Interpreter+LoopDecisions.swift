//
//  Interpreter+LoopDecisions.swift
//  Plunge
//
//  An iterator's passes in the decision log (2026-12-24, #71).
//
//  A loop held as an iterator makes as many passes as its source has elements,
//  or as its bounds say. That number is data: two cases whose vectors differ in
//  length run the same loop a different number of times, and until now parted
//  with no decision to show for it. Measured on random programs, an iterator's
//  passes were the first difference in a third of the runs that part.
//
//  **When a loop starts.** `.iteratorPlay` fires once for every pass, and the
//  later firings are queued by the loop itself, so the instruction is not the
//  start. A loop starts when a play fires on an iterator that has taken no
//  passes yet. One started by an instruction that already logged its own count
//  (a counted loop, `DupTimes`, `DupItems`) is not logged again.
//
//  **What is logged**: a count (`Decision.Naming.count`), with the passes the
//  loop will make and the item that set that number.
//
//  - A counting iterator (`.iteratorFromIntRange`): its end, and its start as
//    `rangeStart`, as `.codeDoRange` logs its two bounds.
//  - A repeating or an unfolding iterator with an end: that end.
//  - An iterator that walks a collection: an int for the collection's length.
//    No such int is on any stack, so one is made for the log, by running the
//    length instruction (`.vecIntLength`, `.stringLength`, `.codeLengthRoot`,
//    `.codeLength`) on the collection in a scratch interpreter. Its history is
//    then exactly what a program would have recorded for that length, and its
//    crux gives the right count on any case. Laps multiply it.
//  - Where no instruction gives the count (the words of a string, the pairs of
//    a vector), the count is an observed stand-in: marked, and true of this run
//    only.
//
//  An unfolding iterator with no end has no count, and is not logged.
//
//  **The count is the count at the start.** A body may re-aim or restart its
//  own iterator, or take it away; the log says what the loop was set to do when
//  it began, as it does for a counted loop.
//
//  **Forcing.** `forcedChoices` forces a loop that has an end to that many
//  passes, by moving the end, which keeps its history. A loop that walks a
//  collection has no end to move, and a forced count there changes nothing: the
//  decision is logged as made, not as forced.
//
//  **A delayed play** (`.iteratorPlayDelayed`) takes an int first: how deep in
//  `.exec` the loop queues its next pass, or, when negative, that this pass is
//  the last. That int is logged as a pick by position, before the count.
//
//  The collectors (`.vecFromIterator`, `.codeFromIterator`) are not logged.
//  They run a whole iterator inside one step and give one item, whose crux is
//  the loop itself, so they part no two runs and hide no choice.
//

nonisolated extension IteratorItem {

    /// How many passes a play would make from the cursor, or nil when the loop
    /// has no end of its own (an unfolding iterator with none set).
    var plannedPasses: Int? {
        guard !isSpent else { return 0 }
        switch kind {
        case .counting:
            guard let start = currentValue(), let end = (destination as? IntItem)?.value else { return 0 }
            guard start != end else { return 1 }
            let (distance, tooFar) = end.subtractingReportingOverflow(start)
            guard !tooFar else { return .max }
            // One pass for each stride that fits before the end, the last
            // possibly short: 0 toward 10 by 3 emits 0, 3, 6 and 9.
            let (strides, remainder) = distance.magnitude.quotientAndRemainder(dividingBy: max(1, stride.magnitude))
            return Int(clamping: strides + (remainder == 0 ? 0 : 1))
        case .repeating:
            return max(0, ((destination as? IntItem)?.value ?? 0) - value)
        case .unfolding:
            guard let destination else { return nil }
            return max(0, ((destination as? IntItem)?.value ?? 0) - value)
        case .elements, .letters, .words, .points, .pairs, .morphing, .mapping, .reducing:
            return max(0, (totalEmissions ?? 0) - value)
        }
    }

    /// The instruction whose answer, for this iterator's source, is the number
    /// of emissions in one lap; nil when the language has none.
    var lengthInstruction: PushInstruction? {
        switch kind {
        case .letters: return .stringLength
        case .points: return .codeLength
        case .elements, .mapping, .reducing:
            switch PushStack.defaultStack(for: origin) {
            case .string: return .stringLength
            case .vecBool: return .vecBoolLength
            case .vecInt: return .vecIntLength
            case .vecDouble: return .vecDoubleLength
            case .vecString: return .vecStringLength
            case .code: return .codeLengthRoot
            default: return nil
            }
        case .counting, .repeating, .unfolding, .words, .pairs, .morphing: return nil
        }
    }

    /// This iterator with its end moved so that it makes `passes` passes from
    /// its start, the end keeping its history; nil when it has no end to move.
    func making(passes: Int) -> IteratorItem? {
        guard let end = destination as? IntItem else { return nil }
        let wanted: Int
        switch kind {
        case .counting:
            guard let start = (origin as? IntItem)?.value, stride != 0 else { return nil }
            // A range makes at least one pass.
            let (span, tooFar) = max(1, passes).multipliedReportingOverflow(by: stride)
            let (moved, overflow) = start.addingReportingOverflow(span)
            wanted = tooFar || overflow ? (stride < 0 ? .min : .max) : moved
        case .repeating, .unfolding:
            wanted = passes
        default:
            return nil
        }
        var replaced = IntItem(wanted)
        replaced.call = end.call
        var changed = self
        changed.destination = replaced
        return changed
    }
}


nonisolated extension Interpreter {

    /// The int that set how many passes `iterator` makes, when it walks a
    /// collection: the collection's length (times its laps), as an item whose
    /// history says so. Without provenance recording it is a plain int.
    private func lengthItem(of iterator: IteratorItem, passes: Int, by action: PushInstruction) -> IntItem {
        guard config.recordsProvenance else { return IntItem(passes) }
        if let instruction = iterator.lengthInstruction,
           let derived = measured(iterator.origin, with: instruction, times: iterator.laps), derived.value == passes {
            return derived
        }
        return IntItem(passes).observed(by: action, recording)
    }

    /// The int `instruction` gives for `item` (times `laps`), with the history a
    /// program would have recorded by asking: run in a scratch interpreter, on
    /// the item as it is, history and all. For a number the decision log needs
    /// and no stack holds, such as a collection's length.
    func measured(_ item: any Item, with instruction: PushInstruction, times laps: Int = 1) -> IntItem? {
        var program: [any Item] = [item, InstructionItem(instruction)]
        if laps != 1 { program += [IntItem(laps), InstructionItem(.intMultiply)] }
        let scratch = Interpreter()
        scratch.config = Self.defaultSettings
        scratch.config.recordsProvenance = true
        scratch.behaviors = behaviors
        scratch.load(program: program)
        scratch.run()
        return scratch.stacks[.int]?.first?.exactly(IntItem.self)
    }

    /// Logs the int a delayed play takes: how deep in `.exec` the loop queues its
    /// next pass, so that other pending work runs in between, or, when it is
    /// negative, that the loop ends after this pass. A pick by position: its
    /// options are −1 (end the loop) and each depth from 0 down the rest of the
    /// program, of which the first `probedDepths` are listed. A choice named in
    /// `config.forcedChoices` replaces the int, which keeps its history.
    private func logBurial() {
        guard stacks.item(at: 0, on: .iterator)?.exactly(IteratorItem.self) != nil,
              let burial = stacks.item(at: 0, on: .int)?.exactly(IntItem.self) else { return }
        // The instruction is already off `.exec`: what is there is the rest of
        // the program, and the next pass can go under any number of its items.
        let deepest = min(stacks[.exec]?.count ?? 0, Self.probedDepths - 1)
        let options = [-1] + Array(0...deepest)
        var chosen = options.lastIndex { $0 <= burial.value } ?? 0
        var forced = false
        if let option = config.forcedChoices?[decisionsMade], options.indices.contains(option), option != chosen {
            var replaced = IntItem(options[option])
            replaced.call = burial.call
            stacks[.int]![0] = replaced
            chosen = option
            forced = true
        }
        log(Decision(step: counter, instruction: .iteratorPlayDelayed, selector: burial, options: options,
                     chosen: chosen, forced: forced))
        decisionsMade += 1
    }

    /// Runs a play (`Decision.iteratorPlays`) and, when it starts a loop, logs
    /// the passes the loop will make as a count. See the top of this file.
    func logPasses(_ action: PushInstruction, _ behavior: Behavior) {
        if action == .iteratorPlayDelayed { logBurial() }
        guard let iterator = stacks.item(at: 0, on: .iterator)?.exactly(IteratorItem.self), iterator.value == 0,
              loopLoggedAtStep != counter - 1, let passes = iterator.plannedPasses else {
            behavior.act(on: self)
            return
        }
        // A delayed play reads a burial depth first, which is logged as a choice
        // of its own (`logBurial`). Without one it starves; a negative one ends
        // the loop after this pass, so there is no count to log beside it.
        if action == .iteratorPlayDelayed {
            guard let burial = stacks.item(at: 0, on: .int)?.exactly(IntItem.self), burial.value >= 0 else {
                behavior.act(on: self)
                return
            }
        }
        let deciding: IntItem
        var start: IntItem?
        switch iterator.kind {
        case .counting, .repeating, .unfolding:
            guard let end = iterator.destination as? IntItem else {
                behavior.act(on: self)
                return
            }
            deciding = end
            if case .counting = iterator.kind { start = iterator.origin as? IntItem }
        default:
            deciding = lengthItem(of: iterator, passes: passes, by: action)
        }
        var made = passes
        var forced = false
        if let wanted = config.forcedChoices?[decisionsMade], wanted >= 0, wanted != made,
           let replaced = iterator.making(passes: wanted), let forcedPasses = replaced.plannedPasses,
           forcedPasses != made {
            stacks[.iterator]![0] = replaced
            made = forcedPasses
            forced = true
        }
        log(Decision(step: counter, instruction: action, count: deciding, passes: made, rangeStart: start,
                     forced: forced))
        decisionsMade += 1
        behavior.act(on: self)
    }
}
