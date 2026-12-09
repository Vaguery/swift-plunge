//
//  ArgumentPicks.swift
//  Plunge
//
//  Greedy growth (PlungeGP, 2026-12-09, the maintainer's idea): a mode of
//  running in which an instruction's first argument may come from deeper in
//  its stack, from an item with at least as large a crux as the top's.
//

/// **Greedy picks of arguments**, for a run that grows larger cruxes than its
/// program would (``InterpreterSettings/argumentPicks``).
///
/// At each step whose instruction will run (every argument it needs is
/// present) and whose first requirement takes an item from a stack other than
/// `.exec`, the run picks, with probability ``rate``, an item of that stack
/// whose history is at least as large (``Item/fullSize``) as the top item's,
/// uniformly among them, the top included. A pick below the top is brought up
/// exactly as `depth .xYank` would bring it (or copied, as `depth .xYankDup`,
/// when ``copies``) before the instruction runs, and logged
/// (``SourceTrace/Step/picked``). So a program with `depth .xYank` inserted
/// before each picked position does on that case what the greedy run did.
///
/// Sizes are of histories, so the mode wants provenance recorded; without it
/// every item has size 1 and a pick is uniform over the stack.
public nonisolated struct ArgumentPicks: Sendable, Codable, Equatable {
    /// The chance that an eligible step picks.
    public var rate: Double
    /// The seed of the run's own generator for picks.
    public var seed: UInt64
    /// Whether a pick copies the item (`.xYankDup`) rather than moving it (`.xYank`).
    public var copies: Bool
    /// When given, the only steps (by the interpreter's counter, as
    /// ``SourceTrace`` numbers its steps) at which a pick may be made: for
    /// picks placed by a caller that has traced the plain run first, such as at
    /// steps whose results reach an answer. `nil` lets every eligible step pick.
    public var steps: Set<Int>?

    public init(rate: Double = 1, seed: UInt64 = 0, copies: Bool = false, steps: Set<Int>? = nil) {
        self.rate = rate
        self.seed = seed
        self.copies = copies
        self.steps = steps
    }
}

/// One greedy pick: the step, the instruction it was made for, and the item
/// brought up.
public nonisolated struct ArgumentPick: Sendable, Equatable {
    /// The step (the interpreter's counter when the instruction ran).
    public let step: Int
    public let instruction: PushInstruction
    public let stack: PushStack
    /// How deep the item was, counting the top as 0 (never 0 here: a pick of
    /// the top changes nothing and isn't logged).
    public let depth: Int
    /// Whether it was copied rather than moved.
    public let copied: Bool
    /// The instruction that does the same in a program: `.xYank` or `.xYankDup`.
    public var yank: PushInstruction? {
        PushInstruction(rawValue: "\(stack.rawValue)Yank\(copied ? "Dup" : "")")
    }
}

nonisolated extension Interpreter {
    /// Makes a greedy pick for `action`'s first argument, if
    /// ``InterpreterSettings/argumentPicks`` asks for picks and the step is
    /// eligible (``ArgumentPicks``).
    func pickArgument(for action: PushInstruction, _ behavior: Behavior) {
        guard let picks = config.argumentPicks, picks.rate > 0, picks.steps?.contains(counter) ?? true,
              case .takes(let stack)? = behavior.requirements.first, stack != .exec,
              let items = stacks[stack], items.count > 1, behavior.isSatisfied(by: self) else { return }
        var generator = pickGenerator ?? SeededRNG(seed: picks.seed)
        defer { pickGenerator = generator }
        guard Double.random(in: 0..<1, using: &generator) < picks.rate else { return }
        let sizes = items.map(\.fullSize)
        let candidates = sizes.indices.filter { sizes[$0] >= sizes[0] }
        guard let depth = candidates.randomElement(using: &generator), depth > 0 else { return }
        let pick = ArgumentPick(step: counter, instruction: action, stack: stack, depth: depth, copied: picks.copies)
        guard let yank = pick.yank, let move = behaviors[yank] else { return }
        // The depth and the move are the pick's, not the step's: kept out of the
        // push log, so a trace sees only what the instruction itself pushed.
        let log = pushLog
        pushLog = nil
        push(IntItem(depth), to: .int)
        move.act(on: self)
        pushLog = log
        pickLog.append(pick)
    }
}
