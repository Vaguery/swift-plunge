//
//  ADF Behaviors.swift
//  Plunge
//
//  Automatically defined functions (Koza's name; ruled 2026-12-15): numbered
//  slots, per run, that hold one item each, empty at every load and separate
//  from `.binding`. Calling a slot runs what it holds, "ready to run":
//
//  - a code block: its contents onto `.exec`;
//  - a function: applied, its fillers taken from the stacks (`.functionApply`),
//    and not also left on `.function`;
//  - a binding: its value run by these same rules, its key pushed onto `.int`,
//    as `.bindingDeref` leaves its key;
//  - an iterator: one pass, as `.iteratorStep` runs one, and the advanced
//    iterator kept in the slot, so a slot holding an iterator is a generator; a
//    spent one empties the slot;
//  - any other value: pushed onto its stack.
//
//  The slot is kept after a call. `.adf0` … `.adf9` call one slot by name, the
//  imperative, a one-token call that duplication and transposition move.
//  `k .codeCall`, `k .codeLoad` and the stores take the slot from `.int`,
//  clamped (`Position`): below 0 it is slot 0, above the last it is the last.
//  The stores take the top item of their own stack, so nothing is wrapped
//  twice: `x k .codeStore`, `.functionStore`, `.bindingStore`, `.iteratorStore`
//  (code, functions, bindings and iterators first; every type will get one).
//  `k .codeLoad` hands a copy of what a slot holds to `.code` as data. Calls
//  may recurse; the step limit bounds them. A function applied in a sandbox
//  sees empty slots.
//
//  Crux work: a call is invisible in a crux, as `.bindingDeref` is; what it ran
//  carries its own records. The slots are not a stack, so no `observes` can
//  name them; a refusal on an empty slot is marked observed.
//

nonisolated extension Interpreter {

    /// The slot an index from `.int` names, clamped.
    static func adfSlot(_ index: Int) -> Int { min(max(index, 0), PushInstruction.listedADFCount - 1) }

    /// The `.adfK` instruction for each slot.
    static let adfInstructions: [PushInstruction] = [.adf0, .adf1, .adf2, .adf3, .adf4, .adf5, .adf6, .adf7,
                                                     .adf8, .adf9]

    /// What running `item` writes, and what its holder should hold after: the
    /// same item (`.unchanged`), an advanced one, or nothing.
    enum Afterward { case unchanged, replaced(any Item), emptied }

    /// The "ready to run" rules, for an item held by a slot (or by a binding a
    /// slot holds). Nil effects mean the item cannot be run, with the error.
    static func readyToRun(_ item: any Item, by name: PushInstruction,
                           _ context: () -> ReadContext,
                           _ recording: ProvenanceRecording) -> (effects: [ControlEffect], after: Afterward) {
        func refused(_ why: String) -> (effects: [ControlEffect], after: Afterward) {
            ([.result(Router(.error, ErrorItem("\(name): \(why)", kind: .undefined, source: name)
                .observed(by: name, recording)))], .unchanged)
        }
        if let block = item.exactly(CodeItem.self) {
            return ([.place(Containment.contents(of: block, recording))], .unchanged)
        }
        if let function = item.exactly(FunctionItem.self) {
            // Applied by `.functionApply`, which takes the topmost function that
            // fits: only one that fits may be put there, or another would be.
            guard applicable(function)?.output != nil else {
                return refused("\(function.pretty()) cannot be applied")
            }
            return ([.place([function, InstructionItem(.functionApply)])], .unchanged)
        }
        if let pair = item.exactly(BindingItem.self) {
            let key = Router(.int, IntItem(pair.key).observed(by: name, recording))
            let inner = readyToRun(pair.bound, by: name, context, recording)
            switch inner.after {
            case .unchanged, .emptied:
                return ([.result(key)] + inner.effects, inner.after)
            case .replaced(let advanced):
                let keyItem = IntItem(pair.key)
                let rebound = BindingItem(key: pair.key, bound: advanced,
                                          call: recording(BindingItem.rebuilt(binding: advanced, to: keyItem) ?? []))
                return ([.result(key)] + inner.effects, .replaced(rebound))
            }
        }
        if let bound = item.exactly(IteratorItem.self) {
            return readyIterator(bound, by: name, context, recording)
        }
        return ([.result(Router(.exec, item))], .unchanged)
    }

    /// One pass of a held iterator, as `.iteratorStep` runs one, and the iterator
    /// to keep: advanced, or none after the last pass.
    static func readyIterator(_ bound: IteratorItem, by name: PushInstruction,
                              _ context: () -> ReadContext,
                              _ recording: ProvenanceRecording) -> (effects: [ControlEffect], after: Afterward) {
        guard !bound.isSpent else { return (iteratorFarewell(bound).map { .result($0) }, .emptied) }
        var iterator = bound
        if iterator.applying != nil {
            guard let live = functionPass(iterator, context()) else {
                let why = "\(name): \(iterator.pretty()) could not apply its function at pass \(iterator.value)"
                return ([.result(Router(.error, ErrorItem(why, kind: .undefined, source: name)
                    .observed(by: name, recording)))], .unchanged)
            }
            iterator = live
        }
        let pass = iteratorPass(iterator, recording: recording)
        guard iterator.hasNextPass else {
            return (iteratorFarewell(iterator, after: pass).map { .result($0) }, .emptied)
        }
        return (pass.map { .result($0) }, .replaced(iterator.stepped(recording: recording)))
    }

    /// Runs slot `slot`: what it holds, ready to run, and the slot written back
    /// if a pass advanced or finished an iterator. An empty slot refuses.
    static func adfCall(_ slot: Int, by name: PushInstruction, _ recording: ProvenanceRecording,
                        _ context: () -> ReadContext) -> [ControlEffect] {
        guard let item = context().adfs[slot] else {
            return [.result(Router(.error, ErrorItem("\(name): adf\(slot) is empty", kind: .notFound, source: name)
                .observed(by: name, recording)))]
        }
        let run = readyToRun(item, by: name, context, recording)
        switch run.after {
        case .unchanged:              return run.effects
        case .replaced(let advanced): return [.storeADF(slot, advanced)] + run.effects
        case .emptied:                return [.storeADF(slot, nil)] + run.effects
        }
    }

    static func adfCall_Behavior(_ slot: Int) -> Behavior {
        let name = adfInstructions[slot]
        return Behavior.control(name, takes: [], tags: [.fallible], applying: { _, recording, context in
            adfCall(slot, by: name, recording, context)
        })
        .described("Runs ADF \(slot), ready to run: a code block's contents, a function applied, a binding's value "
                   + "(its key onto `.int`), one pass of an iterator kept advanced, any other value pushed; refuses "
                   + "when the slot is empty.")
    }

    static let codeCall_Behavior =
        Behavior.control(.codeCall, takes: [.int], tags: [.fallible], applying: { a, recording, context in
            adfCall(adfSlot((a[0] as! IntItem).value), by: .codeCall, recording, context)
        })
        .described("Runs ADF k as `.adfK` does: `k .codeCall`, k clamped to the slots; refuses when it is empty.")

    /// A store: the top item of `stack` into slot k, replacing what it held.
    static func adfStore_Behavior(_ name: PushInstruction, from stack: PushStack) -> Behavior {
        Behavior(name, requires: [.takes(stack), .takes(.int)], tags: [], behaviorClass: .storage,
                 body: .control { a, _ in [.storeADF(adfSlot((a[1] as! IntItem).value), a[0])] },
                 produces: .results([]))
        .described("Stores the top \(stack.noun) in ADF k, replacing what it held: `x k .\(name.rawValue)`, k "
                   + "clamped to the slots.")
    }

    static let codeLoad_Behavior =
        Behavior.contextRead(.codeLoad, takes: [.int], tags: [.fallible], produces: .results([.code])) { a, context in
            let slot = adfSlot((a[0] as! IntItem).value)
            guard let item = context.adfs[slot] else {
                return [Router(.int, a[0]), Router(.error, ErrorItem(
                    "codeLoad: adf\(slot) is empty", kind: .notFound, source: .codeLoad)
                    .observed(by: .codeLoad, context.recording))]
            }
            return [Router(.code, asCode(item, by: .codeLoad, context.recording))]
        }
        .described("Pushes a copy of what ADF k holds onto `.code` as data, a code block as it is and anything else "
                   + "quoted: `k .codeLoad`, k clamped; refuses when the slot is empty, handing k back.")

    static let adfBehaviors: [PushInstruction: Behavior] = {
        var family: [PushInstruction: Behavior] = [
            .codeCall: codeCall_Behavior,
            .codeLoad: codeLoad_Behavior,
            .codeStore: adfStore_Behavior(.codeStore, from: .code),
            .functionStore: adfStore_Behavior(.functionStore, from: .function),
            .bindingStore: adfStore_Behavior(.bindingStore, from: .binding),
            .iteratorStore: adfStore_Behavior(.iteratorStore, from: .iterator)
        ]
        for slot in 0..<PushInstruction.listedADFCount { family[adfInstructions[slot]] = adfCall_Behavior(slot) }
        return family
    }()
}
