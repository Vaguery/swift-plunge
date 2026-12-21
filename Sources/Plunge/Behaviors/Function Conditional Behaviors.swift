//
//  Function Conditional Behaviors.swift
//  Plunge
//
//  Functions that choose (2026-12-19): `.functionWhen` and `.functionWhenElse`
//  make one function from a predicate and one or two others.
//
//  - **`p f g .functionWhenElse`** gives a function of x that is f(x) where p(x)
//    holds and g(x) where it does not.
//  - **`p f .functionWhen`** gives f(x) where p(x) holds and x itself where it
//    does not: `.functionWhenElse` with the identity for g. So f gives a value
//    of the type it takes.
//
//  **Written `p f g`, and found from the top down**, as `.functionIterateUntil`
//  finds its step and then its predicate: g is the topmost function of one
//  argument with an output, f the next with g's argument and output, p the next
//  predicate on that argument. When all three are of one type (bool to bool),
//  that order is all that tells them apart.
//
//  **Each takes one argument**: one hole. A function with more is given the
//  others first, with `.functionFill`.
//
//  **Only the chosen one runs** (the user's ruling: "a proposal that works is a
//  suitable beginning"). The function made holds the three as items, and its
//  body is an ordinary small program:
//
//      x «f» «g» x «p» .functionApply .functionChoose .functionApply
//
//  It applies p to one copy of x, picks f or g by the bool with `.functionChoose`
//  (true picks the first-written), and applies the one picked to the other copy.
//  Applied, that body runs in a sandbox, and each `.functionApply` in one sandbox
//  deeper. A sandbox gives back one value or nothing and keeps its errors, so:
//  - where the function not chosen would refuse, nothing is lost: it never ran;
//  - where the chosen one refuses, there is no result, exactly as when that
//    function is applied alone (a map passes the element through);
//  - where the predicate gives no bool, nothing chooses, and there is no result.
//
//  Provenance: `p f g .functionWhenElse`, in written order, which re-runs to the
//  same function.
//
//  **Predicates from predicates** (2026-12-21): `.functionNot`,
//  `.functionBoth` and `.functionEither`.
//
//  - **`p .functionNot`** gives the function that is not p: p's own program
//    with `.boolNot` after it, so it has p's holes, however many. A test of two
//    values is negated as readily as a test of one: `.charEq` negated is "these
//    two chars differ".
//  - **`p q .functionBoth`** gives a function of x that is p(x) and q(x), and
//    **`p q .functionEither`** one that is p(x) or q(x). Each of the two takes
//    one argument, as a branch does.
//
//  **`Both` and `Either` ask p first and q only where they must**, as `&&` and
//  `||` do in most languages. They are `.functionWhenElse` with a constant for
//  one branch: `Both` is "q where p holds, and false elsewhere", and `Either` is
//  "true where p holds, and q elsewhere". So only what is needed runs, and what
//  a refusal does is already settled above: where p gives no bool there is no
//  result, and where q is asked and gives none there is no result. Written
//  `p q`, q is the topmost predicate of one argument and p the next one on that
//  argument's type.
//
//  A predicate that leaves no bool gives a `Not` that leaves none either.
//

nonisolated extension Interpreter {

    /// `item` as a function of one argument with an output: what a branch is.
    static func oneArgument(_ item: any Item) -> FunctionItem? {
        guard let function = applicable(item), function.holes.count == 1, function.output != nil else { return nil }
        return function
    }

    /// Whether two functions of one argument take the same type and give the same type.
    static func sameShape(_ one: FunctionItem, _ other: FunctionItem) -> Bool {
        one.holes[0].stack == other.holes[0].stack && one.output == other.output
    }

    /// The sieve for a predicate on the argument of the branch already found
    /// (`resolved[0]`): one hole of that type, and a bool.
    static let predicateOnBranch: Requirement = .takesFirst(.function) { candidate, resolved in
        guard let branch = oneArgument(resolved[0]), let found = oneArgument(candidate) else { return false }
        return found.holes[0].stack == branch.holes[0].stack && found.output == .bool
    }

    /// The function of one x that is `yes`(x) where `test`(x) holds and `no`(x)
    /// where it does not: of `no`'s argument, landing where `no`'s value does.
    static func choosing(_ test: FunctionItem, _ yes: FunctionItem, _ no: FunctionItem,
                         call: [any Item]) -> FunctionItem {
        let body: [any Item] = [yes, no, test] + [PushInstruction.functionApply, .functionChoose, .functionApply]
            .map { InstructionItem($0) }
        // x before «yes», for the branch picked; and before «test».
        return FunctionItem(body: body, holes: [FunctionItem.Hole(stack: no.holes[0].stack, positions: [0, 2])],
                            output: no.output!, call: call)
    }

    static let functionWhenElse_Behavior: Behavior = {
        let otherwise: Requirement = .takesFirst(.function) { candidate, _ in oneArgument(candidate) != nil }
        let then: Requirement = .takesFirst(.function) { candidate, resolved in
            guard let no = oneArgument(resolved[0]), let yes = oneArgument(candidate) else { return false }
            return sameShape(yes, no)
        }
        return Behavior(.functionWhenElse, requires: [otherwise, then, predicateOnBranch], tags: [.fallible],
                        behaviorClass: .operation, body: .values { a, recording in
            let (no, yes, test) = (asFunction(a[0]), asFunction(a[1]), asFunction(a[2]))
            let made = choosing(test, yes, no, call: recording([test, yes, no, InstructionItem(.functionWhenElse)]))
            return [Router(.function, made)]
        }, produces: .results([.function]))
        .described("Makes a function that chooses: `p f g .functionWhenElse`, g the topmost function of one "
                   + "argument on `.function`, f the next with the same argument and output, and p the next "
                   + "predicate on that argument, gives the function that is f(x) where p(x) holds and g(x) where "
                   + "it does not; only the one chosen runs; a miss when one of the three is not found.")
    }()

    static let functionWhen_Behavior: Behavior = {
        // A function from a type to itself: where the test fails, x passes through.
        let then: Requirement = .takesFirst(.function) { candidate, _ in
            oneArgument(candidate).map { $0.holes[0].stack == $0.output } == true
        }
        return Behavior(.functionWhen, requires: [then, predicateOnBranch], tags: [.fallible],
                        behaviorClass: .operation, body: .values { a, recording in
            let (yes, test) = (asFunction(a[0]), asFunction(a[1]))
            let stack = yes.holes[0].stack
            let identity = FunctionItem(body: [], holes: [FunctionItem.Hole(stack: stack, positions: [0])],
                                        output: stack)
            let made = choosing(test, yes, identity, call: recording([test, yes, InstructionItem(.functionWhen)]))
            return [Router(.function, made)]
        }, produces: .results([.function]))
        .described("Makes a function that applies another only where a test holds: `p f .functionWhen`, f the "
                   + "topmost function on `.function` from a type to itself and p the next predicate on that "
                   + "type, gives the function that is f(x) where p(x) holds and x where it does not; f runs only "
                   + "where p holds; a miss when either is not found.")
    }()

    // MARK: - Predicates from predicates

    static let functionNot_Behavior: Behavior = {
        let predicate: Requirement = .takesFirst(.function) { candidate, _ in
            applicable(candidate)?.output == .bool
        }
        return Behavior(.functionNot, requires: [predicate], tags: [.fallible], behaviorClass: .operation,
                        body: .values { a, recording in
            let test = asFunction(a[0])
            let not = FunctionItem(bare: InstructionItem(.boolNot))
            guard let made = not.composed(after: test, call: recording([test, InstructionItem(.functionNot)]))
            else { return [] }
            return [Router(.function, made)]
        }, produces: .results([.function]))
        .described("Negates a test: `p .functionNot`, p the topmost function on `.function` that gives a bool, "
                   + "gives the function that is not p, of the same arguments; a miss when there is none.")
    }()

    /// A function of one x on `stack` that gives `answer` whatever x is.
    static func constantTest(_ answer: Bool, on stack: PushStack) -> FunctionItem {
        FunctionItem(body: [BoolItem(answer)], holes: [FunctionItem.Hole(stack: stack, positions: [0])],
                     output: .bool)
    }

    /// `p q .label`: q the topmost predicate of one argument, p the next on that
    /// argument's type. `joined` builds the function from p, q and its `call`.
    static func joiningTests(
        _ label: PushInstruction, summary: String,
        _ joined: @escaping @Sendable (FunctionItem, FunctionItem, [any Item]) -> FunctionItem
    ) -> Behavior {
        let second: Requirement = .takesFirst(.function) { candidate, _ in
            oneArgument(candidate)?.output == .bool
        }
        return Behavior(label, requires: [second, predicateOnBranch], tags: [.fallible],
                        behaviorClass: .operation, body: .values { a, recording in
            let (q, p) = (asFunction(a[0]), asFunction(a[1]))
            return [Router(.function, joined(p, q, recording([p, q, InstructionItem(label)])))]
        }, produces: .results([.function]))
        .described(summary)
    }

    static let functionBoth_Behavior = joiningTests(
        .functionBoth,
        summary: "Joins two tests with and: `p q .functionBoth`, q the topmost predicate of one argument on "
        + "`.function` and p the next predicate on that argument's type, gives the function that is p(x) and "
        + "q(x); q runs only where p holds; a miss when either is not found."
    ) { p, q, call in
        choosing(p, q, constantTest(false, on: q.holes[0].stack), call: call)
    }

    static let functionEither_Behavior = joiningTests(
        .functionEither,
        summary: "Joins two tests with or: `p q .functionEither`, q the topmost predicate of one argument on "
        + "`.function` and p the next predicate on that argument's type, gives the function that is p(x) or "
        + "q(x); q runs only where p does not hold; a miss when either is not found."
    ) { p, q, call in
        choosing(p, constantTest(true, on: q.holes[0].stack), q, call: call)
    }

    static let functionConditionalBehaviors: [PushInstruction: Behavior] = [
        .functionWhen: functionWhen_Behavior,
        .functionWhenElse: functionWhenElse_Behavior,
        .functionNot: functionNot_Behavior,
        .functionBoth: functionBoth_Behavior,
        .functionEither: functionEither_Behavior
    ]
}
