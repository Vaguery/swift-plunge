//
//  Decision.swift
//  Plunge
//
//  A conditional's choice, as the decision log records it (2026-11-17, #57).
//  Selections by a computed stack depth, binding key or code point added
//  2026-11-19; by a computed input or constant slot, 2026-12-23 (#141).
//

import OrderedCollections

/// One choice a program made during a run, at one step: a **conditional**
/// (`.codeIf`, `.codeWhen` or `.codeDoIf`, or one pass's test of `.codeWhile` or
/// `.codeDoWhile`) choosing code by a Boolean, or a
/// **selection** (``Decision/selections``) choosing by an int: an item by a
/// computed stack depth (`.intYank`, `.codeShove` and every other stack
/// instruction that takes a depth or a count), a binding by a computed key
/// (`.bindingDeref` and kin), a collection found by its length (`.vecIntAdd`'s
/// partner, a mask), or a point of a code block by a computed index
/// (`.codeDoNth` and kin), or an input or a constant by a computed slot
/// (`.inputNth`, `.constantNth`), reached with its arguments; or a counted loop's
/// **count** (``Naming/count``), with the number of passes it made; an iterator's
/// passes and the copies of `DupTimes` are counts too.
///
/// A crux follows data, not control: a conditional records nothing in any
/// item's history, so the Boolean that chose a branch is in no result's crux,
/// and a result made by one branch looks the same as one made with no branch
/// at all. A selection is the same: moving an item records nothing (provenance
/// law 1), so the depth that picked it is in no crux either. The decision log
/// keeps what the crux leaves out: the deciding item, with its history (the
/// condition), and what each way would do. The same conditional reached on
/// different cases gives the same blocks, the conditions, and which way each
/// case went.
///
/// The blocks are held as the items they were, not copied (code blocks share
/// their storage), and keep their own histories: a block built during the run
/// records how.
public nonisolated struct Decision: Sendable, Equatable, Codable {
    /// The step the choice was made at (the run's step counter).
    public let step: Int
    /// The instruction that chose: a conditional, or a selection.
    public let instruction: PushInstruction
    /// The item that decided, history and all: a conditional's Boolean, or a
    /// selection's depth or count.
    public let condition: AnyItem
    /// A conditional's code block run when the condition is true; `nil` for a
    /// selection.
    public let whenTrue: AnyItem?
    /// A conditional's code block run when it is false: `.codeIf`'s else block,
    /// and `.codeDoWhile`'s body, which runs once more before the loop ends.
    /// `nil` for `.codeWhen` (discarded), `.codeDoIf` (left on `.code`) and
    /// `.codeWhile` (its body returned to `.code`), which run nothing when false,
    /// and for a selection.
    public let whenFalse: AnyItem?
    /// A selection's options, the values of its deciding int that name them.
    /// By ``Naming/position`` (a depth or index): for each different thing it
    /// could do, the lowest position that does it, lowest first; positions are
    /// clamped, so one below the first option takes the first, and one past the
    /// last takes the last. For a slot read (``slotReads``) the options are the
    /// slots that hold a value, lowest first, and a slot between two of them that
    /// holds none takes neither: it refuses, and no decision is logged. By
    /// ``Naming/key``: each key bound on `.binding` within reach, once, from the
    /// top down. `nil` for a conditional.
    public let options: [Int]?
    /// How ``options`` are named; `nil` for a conditional.
    public let naming: Naming?
    /// The option a selection took, as an index into ``options``; for a key
    /// lookup whose key was unbound (it refused), `options.count`. `nil` for a
    /// conditional.
    public internal(set) var chosen: Int?
    /// For a counted loop over a range (`.codeDoRange`), the int it started from,
    /// with its history (``condition`` is its end); `nil` otherwise. Either
    /// bound may be the one the data sets.
    public let rangeStart: AnyItem?

    /// How a selection's deciding int names its options.
    public enum Naming: String, Sendable, Codable {
        /// A depth or index, clamped into range: each option covers the positions
        /// from its own up to the next option's.
        case position
        /// A key: an option is taken by its own key only.
        case key
        /// A counted loop's count (`Decision.countedLoops`), or the count of a
        /// copy made n times (`Decision.countedCopies`): the deciding int is the
        /// count, or a range's end, ``chosen`` the number of passes it made, and
        /// ``options`` empty.
        case count
    }

    /// Whether the run took it otherwise than its condition said: a conditional
    /// flipped (`InterpreterSettings/flippedDecisions`), or a selection forced to
    /// another option (`InterpreterSettings/forcedChoices`). A counterfactual
    /// decision.
    public internal(set) var flipped = false

    /// Which way a conditional went: the condition's value, or its negation
    /// when flipped. False for a selection.
    public var tookTrue: Bool { ((condition.item as? BoolItem)?.value ?? false) != flipped }

    /// Whether it is a selection rather than a conditional.
    public var isSelection: Bool { options != nil }

    /// Which way it went, as a number: a selection's ``chosen`` option, or 1 for
    /// a conditional that took its true branch and 0 for one that didn't.
    public var outcome: Int { chosen ?? (tookTrue ? 1 : 0) }

    /// A conditional's choice.
    public init(step: Int, instruction: PushInstruction, condition: any Item, whenTrue: any Item,
                whenFalse: (any Item)?, flipped: Bool = false) {
        self.flipped = flipped
        self.step = step
        self.instruction = instruction
        self.condition = AnyItem(condition)
        self.whenTrue = AnyItem(whenTrue)
        self.whenFalse = whenFalse.map(AnyItem.init)
        self.options = nil
        self.naming = nil
        self.chosen = nil
        self.rangeStart = nil
    }

    /// A selection's choice: `options` named by `naming`, and `chosen` the one
    /// taken.
    public init(step: Int, instruction: PushInstruction, selector: any Item, options: [Int], chosen: Int,
                naming: Naming = .position, forced: Bool = false) {
        self.flipped = forced
        self.step = step
        self.instruction = instruction
        self.condition = AnyItem(selector)
        self.whenTrue = nil
        self.whenFalse = nil
        self.options = options
        self.naming = naming
        self.chosen = chosen
        self.rangeStart = nil
    }

    /// A counted loop's count: `count` the deciding int (a range's end, for
    /// `.codeDoRange`, which started from `rangeStart`), and `passes` how many
    /// it made.
    public init(step: Int, instruction: PushInstruction, count: any Item, passes: Int,
                rangeStart: (any Item)? = nil, forced: Bool = false) {
        self.flipped = forced
        self.step = step
        self.instruction = instruction
        self.condition = AnyItem(count)
        self.whenTrue = nil
        self.whenFalse = nil
        self.options = []
        self.naming = .count
        self.chosen = passes
        self.rangeStart = rangeStart.map(AnyItem.init)
    }

    private enum CodingKeys: String, CodingKey {
        case step, instruction, condition, whenTrue, whenFalse, options, naming, chosen, flipped, rangeStart
    }

    /// Decodes a decision; one saved before `flipped` existed was not flipped,
    /// and one saved before selections were logged is a conditional.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        step = try container.decode(Int.self, forKey: .step)
        instruction = try container.decode(PushInstruction.self, forKey: .instruction)
        condition = try container.decode(AnyItem.self, forKey: .condition)
        whenTrue = try container.decodeIfPresent(AnyItem.self, forKey: .whenTrue)
        whenFalse = try container.decodeIfPresent(AnyItem.self, forKey: .whenFalse)
        options = try container.decodeIfPresent([Int].self, forKey: .options)
        naming = try container.decodeIfPresent(Naming.self, forKey: .naming) ?? (options == nil ? nil : .position)
        chosen = try container.decodeIfPresent(Int.self, forKey: .chosen)
        flipped = try container.decodeIfPresent(Bool.self, forKey: .flipped) ?? false
        rangeStart = try container.decodeIfPresent(AnyItem.self, forKey: .rangeStart)
    }
}

nonisolated extension Decision {
    /// The conditionals the log watches. A program none of whose instructions is
    /// one of these never logs a conditional's decision.
    ///
    /// The two loops that run while a Boolean holds are here too (2026-12-23):
    /// each firing of `.codeWhile` or `.codeDoWhile` takes one Boolean and decides
    /// whether another pass follows, so each is logged as one decision, and a
    /// loop of n passes logs n + 1 of them. `.functionWhile` runs as
    /// `.codeWhile`. There is no single item that sets how many passes such a
    /// loop makes, so it cannot be logged as a count, as a counted loop is.
    public static let conditionals: Set<PushInstruction> = [.codeIf, .codeWhen, .codeDoIf, .codeWhile,
                                                            .codeDoWhile]

    /// The selections the log watches: every stack instruction that takes a
    /// depth or a count from `.int` and moves, copies or removes items by it
    /// (`.intYank`, `.codeShove`, `.vecIntDeleteAtDepth`, `.boolPopItems`, …); the
    /// binding lookups by key; the code-point runs by index; and the reads of an
    /// input or a constant by slot. One is logged only when it could have done
    /// more than one thing.
    public static let selections: Set<PushInstruction> = depthSelections.union(keyLookups).union(codePoints)
        .union(slotReads).union(countedLoops).union(iteratorPlays).union(sizeSearches)

    /// The instructions that find one of their arguments by its size: a second
    /// collection as long as the first, a mask or a vector of counts as long as
    /// the collection (2026-12-24). Each such search is logged as a lookup by key
    /// (``Naming/key``), the key being the length that was looked for. Read off
    /// the instructions' declarations: every one with a search on a stack other
    /// than `.function`, since a search there is for a function's shape, which
    /// earlier events settle.
    public static let sizeSearches: Set<PushInstruction> = Set(Interpreter.language.compactMap { entry in
        let searches = entry.value.requirements.contains { requirement in
            switch requirement {
            case .takesFirst(let stack, _), .readsFirst(let stack, _): stack != .function
            default: false
            }
        }
        return searches ? entry.key : nil
    })

    /// The plays of an iterator, each logged as a count (``Naming/count``) when
    /// it starts a loop: the passes the loop will make, and the item that set
    /// them (2026-12-24). A play that continues a loop logs nothing.
    public static let iteratorPlays: Set<PushInstruction> = [.iteratorPlay, .iteratorPlayDelayed]

    /// The counted loops, whose count is logged as a decision named
    /// ``Naming/count``: `.codeDoCount`, `.codeDoTimes` and `.codeDoRange` (and the
    /// function forms, which run as these).
    public static let countedLoops: Set<PushInstruction> = [.codeDoCount, .codeDoTimes, .codeDoRange]

    /// The copies made a counted number of times, `DupTimes` for every stack,
    /// each logged as a count (``Naming/count``) as a counted loop's is, since its
    /// int says how many passes of copying to make and is not clamped to the
    /// stack (2026-12-24). They are among the stack instructions that pick by a
    /// depth or a count.
    public static let countedCopies: Set<PushInstruction> = Set(PushStack.allCases.compactMap {
        PushInstruction(rawValue: "\($0.rawValue)DupTimes")
    }).intersection(depthSelections)

    /// The stack instructions that pick by a depth or count they take.
    static let depthSelections: Set<PushInstruction> = Set(Interpreter.language.compactMap { entry in
        guard case .structural = entry.value.body, case .takes(let stack)? = entry.value.requirements.first,
              stack == .int else { return nil }
        return entry.key
    })

    /// The binding lookups: each reads its key from `.int` and leaves it.
    public static let keyLookups: Set<PushInstruction> = [.bindingDeref, .bindingDerefFrom, .bindingDerefToCode,
                                                          .bindingDerefToCodeFrom, .bindingDo]

    /// The code-point runs: each reads a code block and an index and leaves them.
    public static let codePoints: Set<PushInstruction> = [.codeDoNth, .codeDoNthRoot, .codeEmitNth,
                                                          .codeEmitNthRoot]

    /// The reads by a computed slot: `.inputNth` and `.constantNth`, each taking
    /// its slot from `.int` and using it up (2026-12-23, #141). The log records
    /// the choice whatever the value's crux says. Since 2026-12-24 the crux keeps
    /// the lookup too, when its int could differ from case to case
    /// (`Interpreter.slotReadHistory`).
    public static let slotReads: Set<PushInstruction> = [.inputNth, .constantNth]

    /// The selections read from the stacks just before they run, rather than
    /// through the structural step: ``keyLookups``, ``codePoints`` and
    /// ``slotReads``.
    static let pendingSelections: Set<PushInstruction> = keyLookups.union(codePoints).union(slotReads)

    /// What the step loop logs about an instruction, when a run keeps a log.
    enum Watch: Sendable {
        /// One of ``conditionals``.
        case conditional
        /// One of ``pendingSelections``.
        case pending
        /// One of ``countedLoops``.
        case count
        /// One of ``iteratorPlays``.
        case passes
        /// One of ``sizeSearches``.
        case searches
    }

    /// Every named instruction's watch, by its ordinal; nil for one that is only
    /// run. An instruction in two of the sets has the first of them in `Watch`'s
    /// order. A table because every step of a logged run asks: asking each set in
    /// turn hashed the instruction up to five times a step (2027-01-01).
    private static let watches: [Watch?] = InstructionName.allCases.map { name in
        let instruction = PushInstruction.named(name)
        return if conditionals.contains(instruction) {
            .conditional
        } else if pendingSelections.contains(instruction) {
            .pending
        } else if countedLoops.contains(instruction) {
            .count
        } else if iteratorPlays.contains(instruction) {
            .passes
        } else if sizeSearches.contains(instruction) {
            .searches
        } else {
            nil
        }
    }

    /// What the step loop logs about `instruction`; nil for one that is only run,
    /// as every input and constant is.
    static func watch(of instruction: PushInstruction) -> Watch? {
        guard case .named(let name) = instruction else { return nil }
        return watches[name.ordinal]
    }

    /// A selection about to be made: its deciding int and where it is on `.int`,
    /// its options and how they are named, and the option it will take.
    typealias PendingSelection = (selector: IntItem, at: Int, options: [Int], naming: Naming, chosen: Int)

    /// A slot read about to choose: the slots of `bound` that hold a value, as
    /// its options, and the one slot `k` (clamped to `0…highest`) will read.
    /// `nil` when fewer than two slots hold a value, or the slot it will read
    /// holds none: it refuses, choosing nothing.
    private static func pendingSlotRead(_ index: IntItem, slots: [Int], highest: Int)
        -> PendingSelection? {
        let options = slots.sorted()
        guard options.count > 1, let chosen = options.firstIndex(of: min(max(index.value, 0), highest)) else {
            return nil
        }
        return (index, 0, options, .position, chosen)
    }

    /// A key lookup, code-point run or slot read about to choose, read from the
    /// stacks (and, for a slot read, the run's `inputs` and `constants`) before
    /// it runs: its deciding int and where it is on `.int`, its options, and the
    /// one it will take; `nil` when it will refuse for want of arguments, or has
    /// only one thing it could do.
    static func pendingSelection(_ instruction: PushInstruction, stacks: StackSet,
                                 inputs: [PushInstruction: any Item] = [:],
                                 constants: [PushInstruction: any Item] = [:])
        -> PendingSelection? {
        if slotReads.contains(instruction) {
            guard let index = stacks.item(at: 0, on: .int)?.exactly(IntItem.self) else { return nil }
            // The same range each instruction clamps its slot into.
            if instruction == .inputNth {
                let slots = inputs.keys.compactMap { $0.isInput ? $0.slot : nil }
                return pendingSlotRead(index, slots: slots, highest: slots.max() ?? 0)
            }
            let slots = constants.keys.compactMap { $0.isConstant ? $0.slot : nil }
            return pendingSlotRead(index, slots: slots,
                                   highest: max(PushInstruction.listedConstantCount - 1, slots.max() ?? 0))
        }
        if keyLookups.contains(instruction) {
            // The `From` forms take a starting depth first; the key is below it.
            let from = instruction == .bindingDerefFrom || instruction == .bindingDerefToCodeFrom
            guard let key = stacks.item(at: from ? 1 : 0, on: .int)?.exactly(IntItem.self) else { return nil }
            let start = from ? max(0, stacks.item(at: 0, on: .int)?.exactly(IntItem.self)?.value ?? 0) : 0
            let pairs = stacks[.binding] ?? []
            let keys = OrderedSet(pairs.dropFirst(start).compactMap { ($0 as? BindingItem)?.key })
            guard !keys.isEmpty else { return nil }
            return (key, from ? 1 : 0, keys.elements, .key, keys.firstIndex(of: key.value) ?? keys.count)
        }
        guard codePoints.contains(instruction), let block = stacks.item(at: 0, on: .code)?.exactly(CodeItem.self),
              let index = stacks.item(at: 0, on: .int)?.exactly(IntItem.self) else { return nil }
        let root = instruction == .codeDoNthRoot || instruction == .codeEmitNthRoot
        let count = root ? block.value.count : block.pointCount
        guard count > 1 else { return nil }
        return (index, 0, Array(0..<count), .position, Position.item(index.value, count: count))
    }

    /// The decision `instruction` is about to make, read from the stacks before
    /// it runs: the top Boolean and the top one or two code blocks; `nil` when
    /// they aren't there (it will refuse, deciding nothing).
    static func pending(_ instruction: PushInstruction, step: Int, stacks: StackSet) -> Decision? {
        guard let condition = stacks.item(at: 0, on: .bool), let top = stacks.item(at: 0, on: .code) else {
            return nil
        }
        // `.codeDoWhile` runs its body once whichever way it goes: a true bool
        // then tests again, and a false one ends the loop there.
        if instruction == .codeDoWhile {
            return Decision(step: step, instruction: instruction, condition: condition, whenTrue: top,
                            whenFalse: top)
        }
        guard instruction == .codeIf else {
            return Decision(step: step, instruction: instruction, condition: condition, whenTrue: top,
                            whenFalse: nil)
        }
        // `( then ) ( else ) .codeIf`: else is on top, then below it.
        guard let below = stacks.item(at: 1, on: .code) else { return nil }
        return Decision(step: step, instruction: instruction, condition: condition, whenTrue: below,
                        whenFalse: top)
    }
}
