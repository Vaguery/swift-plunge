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

    static let functionConditionalBehaviors: [PushInstruction: Behavior] = [
        .functionWhen: functionWhen_Behavior,
        .functionWhenElse: functionWhenElse_Behavior
    ]
}
