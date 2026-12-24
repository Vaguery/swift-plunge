//
//  Interpreter+SearchDecisions.swift
//  Plunge
//
//  A search for an item of matching size, in the decision log (2026-12-24).
//
//  An element-by-element instruction takes the top collection and then the
//  first one below it with the same number of elements. A mask, or a vector of
//  counts or keys, is found the same way: the first as long as the collection.
//  The length is data, so which item is found can differ from case to case, and
//  whether one is found at all. Measured on random programs, such a search was
//  the first difference in one run in twelve of those that part.
//
//  **What is logged**: a lookup by key (`Decision.Naming.key`), as a binding
//  looked up by a computed key is.
//
//  - The **key** is the length that was looked for, as an int with a history:
//    the length of the collection the search was matched against, made by
//    running that collection's length instruction in a scratch interpreter, as
//    an iterator's count is (`measured`).
//  - The **options** are the lengths of the items the search could have taken,
//    each once, from the top down.
//  - The one **chosen** is the key's place among them, or `options.count` for a
//    miss, as an unbound key is the option past the last.
//
//  A search is logged whenever it had something to choose from, even when the
//  item on top fit: on another case it might not.
//
//  **It cannot be forced.** Taking a collection of another length would hand
//  the instruction two collections it cannot pair. `forcedChoices` leaves such
//  a decision as it was made.
//
//  A search down `.function` is not logged. What is found there depends on
//  which functions earlier events left, so it follows from them, and the
//  function taken is in the result's crux.
//

nonisolated extension Interpreter {

    /// How many elements an item has, if it is a collection.
    private static func size(of item: any Item) -> Int? {
        if let block = item.exactly(CodeItem.self) { return block.value.count }
        return (item as? any TracingItem)?.elementCount
    }

    /// The instruction that asks an item of this stack for its length.
    private static func lengthInstruction(for stack: PushStack?) -> PushInstruction? {
        switch stack {
        case .string: .stringLength
        case .vecBool: .vecBoolLength
        case .vecInt: .vecIntLength
        case .vecDouble: .vecDoubleLength
        case .vecString: .vecStringLength
        case .code: .codeLengthRoot
        default: nil
        }
    }

    /// The length a search looked for, as the int that says so: the length of
    /// the argument it was matched against, with the history of asking for it;
    /// an observed stand-in when no such argument is found; a plain int when
    /// provenance is not being recorded.
    private func key(_ length: Int, for search: PlannedSearch, by action: PushInstruction) -> IntItem {
        guard config.recordsProvenance else { return IntItem(length) }
        if let anchor = search.resolved.first(where: { Self.size(of: $0) == length }),
           let instruction = Self.lengthInstruction(for: PushStack.defaultStack(for: anchor)),
           let derived = measured(anchor, with: instruction), derived.value == length {
            return derived
        }
        return IntItem(length).observed(by: action, recording)
    }

    /// Runs an instruction that finds an argument by its size
    /// (`Decision.sizeSearches`), logging each such search as a lookup by key.
    /// An instruction that starves made no search, and logs nothing.
    func logSearches(_ action: PushInstruction, _ behavior: Behavior) {
        var searches: [PlannedSearch] = []
        let plan = Planner(for: self).plan(behavior.requirements) { search in
            if search.stack != .function { searches.append(search) }
        }
        if case .short = plan { searches = [] }
        for search in searches {
            let lengths = search.candidates.compactMap(Self.size(of:))
            var options: [Int] = []
            for length in lengths where !options.contains(length) { options.append(length) }
            // The length looked for: the found item's, or for a miss the first
            // argument's, which every search by size is matched against.
            guard !options.isEmpty,
                  let wanted = search.found.flatMap(Self.size(of:))
                    ?? search.resolved.lazy.compactMap(Self.size(of:)).first else { continue }
            log(Decision(step: counter, instruction: action, selector: key(wanted, for: search, by: action),
                         options: options, chosen: options.firstIndex(of: wanted) ?? options.count, naming: .key))
            decisionsMade += 1
        }
        behavior.act(on: self)
    }
}
