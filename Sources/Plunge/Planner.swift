//
//  Planner.swift
//  Plunge
//
//  Created by Bill Tozier on 7/16/26.
//
//  Deciding whether a Behavior can run, and finding its arguments, without
//  touching anything until every one of them is found.
//

import DequeModule


/// One thing a Behavior must find before it can run.
///
/// Seven kinds today, and they exist because the same shape kept recurring and kept
/// being solved separately — twice by hand and once wrongly. `takes:` alone
/// conflated *what I consume* with *what I need*; `alsoNeeds:` split those apart;
/// and `.vecXConstruct` still could not say "N of these, where N is the length of
/// that one" and had to check by hand. All three are the same question — **resolve
/// a requirement against the interpreter, given what is resolved so far** — so they
/// are now one mechanism.
///
/// The fifth, `.takesFirst`, is the **sieve** this shape was designed to admit:
/// resolving to the first item matching a predicate rather than to a position
/// (2026-11-11, for map, filter and reduce, which take the topmost function that
/// fits; the user expects matrices and other constrained types to need it too).
///
/// The seventh, `.takesFirstChosen`, is the sieve on a stack that an earlier
/// argument names (2026-12-19, for `.functionZip`: a function's holes say which
/// stacks its two collections are on).
nonisolated enum Requirement: Sendable {
    /// Consume one item from the top of `stack` — the topmost not already claimed
    /// by an earlier requirement.
    case takes(PushStack)

    /// `count` further items must be present on `stack`, beyond everything already
    /// claimed — but they are **not** consumed. For a Behavior that reaches in and
    /// reads, reorders or copies without popping. The transformer never sees these
    /// (contrast `.reads`); they are a presence check for side-effect behaviors
    /// that reach into `interpreter.stacks` directly.
    case needs(PushStack, count: Int)

    /// Claim the topmost unclaimed item of `stack`, **give it to the transformer,
    /// but do not remove it.** The non-destructive query's requirement: it reads
    /// the argument's value to report a fact and leaves the argument alive for
    /// reuse. Where `.takes` consumes and `.needs` only checks presence, this does
    /// what both cannot — hand the value over without spending it.
    ///
    /// The *crux* of a query result still reproduces only its fact: it records the
    /// pops that clean up what was read (`Behavior.reading`), because a fragment
    /// that left its argument behind would corrupt a same-stack sibling. Live
    /// keeps the argument; the crux cleans it up.
    case reads(PushStack)

    /// Consume as many items from `stack` as `count` says, where `count` is
    /// computed from the arguments resolved **so far**.
    ///
    /// This is the reason a planner is a planner rather than a tally: the question
    /// "can this run?" cannot be answered before gathering has begun.
    case takesMany(PushStack, count: @Sendable ([any Item]) -> Int)

    /// Consume the topmost unclaimed item of `stack` that `matching` accepts, asked
    /// with the arguments resolved **so far**: a sieve. A stack with nothing
    /// unclaimed is short, as for `.takes` (starvation); a stack whose unclaimed
    /// items all fail is a **miss** (`GatherPlan.miss`), which the Behavior answers
    /// by taking its other arguments and refusing with `notFound`.
    case takesFirst(PushStack, matching: @Sendable (_ candidate: any Item, _ resolved: [any Item]) -> Bool)

    /// The sieve's non-consuming form, as `.reads` is to `.takes`: claim the
    /// topmost unclaimed item of `stack` that `matching` accepts and give it to the
    /// transformer, but **leave it on its stack**. For queries over a pair (an
    /// element-wise comparison reads its same-length partner, 2026-11-12). Short
    /// and miss as for `.takesFirst`; a miss takes nothing it only read.
    case readsFirst(PushStack, matching: @Sendable (_ candidate: any Item, _ resolved: [any Item]) -> Bool)

    /// The sieve on a stack the arguments resolved **so far** choose: consume the
    /// topmost unclaimed item of the stack `choosing` names that `matching`
    /// accepts. Where `.takesMany` lets an argument say *how many*, this lets one
    /// say *where*; with a `matching` that accepts everything it takes the top of
    /// the chosen stack.
    ///
    /// `among` lists every stack `choosing` can name. It is what can be said of
    /// the requirement before a run (a Behavior's signature and tags), where the
    /// chosen stack cannot be known; each is counted as `.takesMany` counts its
    /// stack, from zero up.
    ///
    /// Short and miss are as for `.takesFirst`, on the chosen stack. When
    /// `choosing` gives nil the arguments cannot say where to look: a miss, on
    /// the first of `among` unless a sieve before it missed, whose miss stands.
    /// A sieve that misses leaves a stand-in in its place (an `IntItem(0)`), and
    /// the requirements after it are still asked; `choosing` must give nil for a
    /// stand-in, as a `.takesMany` count gives zero for one.
    case takesFirstChosen(among: [PushStack],
                          choosing: @Sendable (_ resolved: [any Item]) -> PushStack?,
                          matching: @Sendable (_ candidate: any Item, _ resolved: [any Item]) -> Bool)

    /// The stack the requirement draws on; for a chosen one, nil.
    var stack: PushStack? {
        switch self {
        case .takes(let s):          s
        case .needs(let s, _):       s
        case .takesMany(let s, _):   s
        case .reads(let s):          s
        case .takesFirst(let s, _):  s
        case .readsFirst(let s, _):  s
        case .takesFirstChosen:      nil
        }
    }
}


/// Where one claimed item sits, and whether it is being taken or merely required.
nonisolated struct Claim: Sendable {
    let stack: PushStack
    let index: Int
    let consumed: Bool
}


/// One search a plan made (a sieve): where it looked, what it could have taken,
/// what it took, and the arguments already found when it looked. For the
/// decision log, which records a search by an item's size as a choice.
nonisolated struct PlannedSearch {
    let stack: PushStack
    /// The unclaimed items of `stack`, top first.
    let candidates: [any Item]
    /// The topmost candidate that fit; nil for a miss.
    let found: (any Item)?
    let resolved: [any Item]
}


/// The outcome of planning: either every requirement found a home, or one stack
/// could not supply — and it says **which**, which is a question the
/// argument-starvation probe could never answer for itself — or a sieve found
/// items but none that it accepts.
nonisolated enum GatherPlan {
    case ready(arguments: [any Item], claims: [Claim])
    case short(PushStack)
    /// Every other requirement was met, but `stack`'s sieve accepted nothing.
    /// `claims` are the others', for the Behavior to take before it refuses.
    case miss(PushStack, claims: [Claim])
}


/// Resolves a Behavior's requirements against an interpreter's stacks, reading but
/// never writing, and commits only once every requirement has been satisfied.
///
/// **Why it is a type of its own.** A Behavior says *what* it needs; the Planner
/// works out *where* it is. That keeps a Behavior from reaching through an
/// Interpreter into a Deque and indexing it — the Planner is the only thing here
/// that knows stacks are ordered and indexable at all, and everything else asks in
/// terms of requirements.
///
/// **Why it plans before it takes.** Satisfaction cannot honestly be decided by
/// counting stack depths, because a requirement's size can depend on an argument
/// nobody has read yet (`.takesMany`), and one day on a predicate over candidates
/// (a sieve). So resolution has to read the stacks — and if it read *and* removed
/// as it went, a Behavior that turned out to be unsatisfiable would already have
/// eaten its earlier arguments.
///
/// That is not hypothetical: it is exactly how sixty combinators came to pop an
/// index, find an empty stack, and error having consumed it. Planning first is what
/// keeps the all-or-nothing bargain for every Behavior at
/// once, rather than leaving each to keep it by hand and mostly fail.
nonisolated struct Planner {
    private let interpreter: Interpreter

    init(for interpreter: Interpreter) {
        self.interpreter = interpreter
    }

    /// Resolve every requirement, in order, **without touching the interpreter**.
    ///
    /// Order matters, and is the caller's to choose: each requirement claims the
    /// topmost item its predecessors have not, so `[.takes(.int), .takes(.int)]`
    /// claims index 0 then index 1 — the same two items a pair of pops would take.
    ///
    /// `onSearch`, when given, is told of each search as it is made (`PlannedSearch`),
    /// for the decision log. It changes nothing about the plan.
    func plan(_ requirements: [Requirement], onSearch: ((PlannedSearch) -> Void)? = nil) -> GatherPlan {
        var arguments: [any Item] = []
        var claims: [Claim] = []
        /// How many items each stack has had claimed so far. Every requirement kind
        /// but the sieve claims the topmost unclaimed index, so a stack's claims are
        /// the contiguous run 0..<n — and the next free index is simply n. (This used
        /// to re-scan every claim for each candidate index, which made an N-element
        /// `.takesMany` cost O(N³) inside a single step.)
        var claimedCount: [PushStack: Int] = [:]
        /// The indexes a sieve claimed below the contiguous run: the only gaps.
        var sieved: [PushStack: Set<Int>] = [:]
        var missed: PushStack?

        /// The topmost index of `stack` at or below `start` that nothing has claimed.
        func free(_ stack: PushStack, from start: Int) -> Int {
            var index = start
            while sieved[stack]?.contains(index) == true { index += 1 }
            return index
        }

        func claim(_ stack: PushStack, consuming: Bool) -> (any Item)? {
            let index = free(stack, from: claimedCount[stack, default: 0])
            guard let item = item(at: index, on: stack) else { return nil }
            claims.append(Claim(stack: stack, index: index, consumed: consuming))
            claimedCount[stack] = index + 1
            return item
        }

        /// The sieve: the topmost unclaimed item `matching` accepts. Nil, nil when
        /// nothing is unclaimed (short); nil, true when nothing matches (a miss).
        func sieve(_ stack: PushStack, consuming: Bool,
                   _ matching: ([any Item]) -> (any Item) -> Bool) -> (any Item, Bool)? {
            let accepts = matching(arguments)
            var index = free(stack, from: claimedCount[stack, default: 0])
            guard item(at: index, on: stack) != nil else { return nil }
            while let candidate = item(at: index, on: stack) {
                if accepts(candidate) {
                    claims.append(Claim(stack: stack, index: index, consumed: consuming))
                    if index == claimedCount[stack, default: 0] {
                        claimedCount[stack] = index + 1
                    } else {
                        sieved[stack, default: []].insert(index)
                    }
                    return (candidate, true)
                }
                index = free(stack, from: index + 1)
            }
            return (IntItem(0), false)
        }

        /// `count` claims from the top of `stack`, given to the transformer when
        /// `given`; false when the stack runs short.
        func claimMany(_ stack: PushStack, _ count: Int, consuming: Bool, given: Bool) -> Bool {
            for _ in 0..<max(0, count) {
                guard let item = claim(stack, consuming: consuming) else { return false }
                if given { arguments.append(item) }
            }
            return true
        }

        /// One sieved argument from `stack`, a miss noted with a stand-in in its
        /// place; false when nothing there is unclaimed (short).
        func sift(_ stack: PushStack, consuming: Bool,
                  _ matching: @escaping (any Item, [any Item]) -> Bool) -> Bool {
            if let onSearch {
                // Every item the search could have taken: what nothing has claimed.
                var candidates: [any Item] = []
                var index = free(stack, from: claimedCount[stack, default: 0])
                while let candidate = item(at: index, on: stack) {
                    candidates.append(candidate)
                    index = free(stack, from: index + 1)
                }
                let taken = candidates.first { matching($0, arguments) }
                onSearch(PlannedSearch(stack: stack, candidates: candidates, found: taken, resolved: arguments))
            }
            guard let (item, found) = sieve(stack, consuming: consuming, { resolved in { matching($0, resolved) } })
            else { return false }
            // A miss still checks the requirements after it: a missing
            // argument there is starvation, which outranks a miss.
            if !found { missed = missed ?? stack }
            arguments.append(item)
            return true
        }

        for requirement in requirements {
            switch requirement {
            case .takes(let stack):
                guard let item = claim(stack, consuming: true) else { return .short(stack) }
                arguments.append(item)

            case .reads(let stack):
                // Given to the transformer like `.takes`, but claimed
                // non-consuming so `commit` leaves it on the stack.
                guard let item = claim(stack, consuming: false) else { return .short(stack) }
                arguments.append(item)

            case .needs(let stack, let count):
                guard claimMany(stack, count, consuming: false, given: false) else { return .short(stack) }

            case .takesMany(let stack, let count):
                // The count is asked of the arguments already resolved — which is
                // why this cannot happen before planning starts.
                guard claimMany(stack, count(arguments), consuming: true, given: true) else { return .short(stack) }

            case .takesFirst(let stack, let matching):
                guard sift(stack, consuming: true, matching) else { return .short(stack) }

            case .readsFirst(let stack, let matching):
                guard sift(stack, consuming: false, matching) else { return .short(stack) }

            case .takesFirstChosen(let among, let choosing, let matching):
                guard let stack = choosing(arguments) else {
                    // Nothing resolved says where to look: a miss, the earlier
                    // one's if there was one. The stand-in keeps the positions.
                    missed = missed ?? among[0]
                    arguments.append(IntItem(0))
                    continue
                }
                guard sift(stack, consuming: true, matching) else { return .short(stack) }
            }
        }
        if let missed { return .miss(missed, claims: claims) }
        return .ready(arguments: arguments, claims: claims)
    }

    /// Remove everything a finished plan means to take. Call only with the claims
    /// from a `.ready` plan; anything else would take items for a run that is not
    /// going to happen.
    func commit(_ claims: [Claim]) {
        // Descending index, or removing a shallow claim shifts a deeper one out
        // from under itself. Stacks do not interfere, so one sort covers them all.
        for claim in claims.filter(\.consumed).sorted(by: { $0.index > $1.index }) {
            interpreter.take(at: claim.index, from: claim.stack)
        }
    }

    /// The one place that knows a stack is something you can index into.
    private func item(at index: Int, on stack: PushStack) -> (any Item)? {
        interpreter.stacks.item(at: index, on: stack)
    }
}
