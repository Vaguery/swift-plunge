//
//  Function Orbit Behaviors.swift
//  Plunge
//
//  The other two loops over a step function (2026-12-19). With `functionIterate`
//  and `functionIterateUntil` (`Function Stack Behaviors.swift`) they make four:
//
//  |             | the last value     | the whole orbit          |
//  |-------------|--------------------|--------------------------|
//  | **a count** | `functionIterate`  | `functionOrbit`          |
//  | **a test**  | `functionUntil`    | `functionIterateUntil`   |
//
//  - **`functionOrbit`**, written `x n`: the topmost step function applied n
//    times from x, every value kept: x, f(x), …, fⁿ(x), as a vector (a string
//    for chars). **The orbit includes x** (the user's ruling, 2026-12-19), so it
//    has n + 1 values, its first is x, and its last is what `x n
//    .functionIterate` gives. An unfolding iterator's end counts passes instead:
//    one ended at n emits n values.
//  - **`functionUntil`**, written `x p f`: the first of x, f(x), f(f(x)), … that
//    the predicate p holds for, alone: the last value of `functionIterateUntil`'s
//    orbit. With x itself holding, it gives x.
//
//  Each is one instruction: every application runs in a sandbox, its steps
//  charged to the run, and the answer arrives whole. The stepwise form of an
//  orbit is `.iteratorUnfolding`.
//
//  Provenance: as the two beside them. The count's forms record `x n «f»` and
//  the instruction; the test's forms record `x «p» «f»` and the instruction;
//  both add the fillers they read, cleared away as a query's are.
//

nonisolated extension Interpreter {

    static let functionOrbit_Behavior: Behavior = {
        let step: Requirement = .takesFirst(.function) { candidate, _ in isStep(candidate) }
        let seed: [Requirement] = holeSourceStacks.map { stack in
            .takesMany(stack) { maybeFunction($0[0])?.output == stack ? 1 : 0 }
        }
        return Behavior(.functionOrbit, requires: [step, .takes(.int)] + seed, tags: [.fallible],
                        behaviorClass: .operation, body: .applying { a, context in
            let (function, count, start) = (asFunction(a[0]), a[1].exactly(IntItem.self)!.value, a[2])
            return countedOrbit(function, count: count, counted: a[1], from: start, context)
        }, produces: mapResults, observes: fillerStacks)
        .described("The orbit of a set length: `x n .functionOrbit` applies the topmost step function on "
                   + "`.function` (a hole of its own output's type) n times from x and gives every value, x, f(x), "
                   + "…, fⁿ(x), as a vector (a string of chars): n + 1 values, x included; its other holes are "
                   + "read from the run; refuses a negative n, an orbit over the size limit or one that cannot be "
                   + "collected, or when filler runs short or steps run out.")
    }()

    /// `.functionOrbit`'s orbit, or its refusal. What can be refused from the
    /// arguments alone is refused before anything runs.
    static func countedOrbit(_ function: FunctionItem, count: Int, counted: any Item, from start: any Item,
                             _ context: ReadContext) -> [Router] {
        let instruction = PushInstruction.functionOrbit
        let stack = function.output!
        let application: Application
        switch prepare(function, .step, over: stack, context) {
        case .failure(let why): return refusal(instruction, why, context)
        case .success(let ready): application = ready
        }
        guard count >= 0 else {
            return refusal(instruction, Refusal("a negative count, \(count)", kind: .badCount), context)
        }
        guard count < IteratorItem.collectionLimit else {
            let limit = IteratorItem.collectionLimit
            return refusal(instruction, Refusal("an orbit of \(count) steps is over the limit of \(limit) values",
                                                kind: .sizeRefusal), context)
        }
        guard collectableStacks.contains(stack) else {
            return refusal(instruction, Refusal("an orbit of .\(stack) values is not a collection",
                                                kind: .mixedTypes), context)
        }
        var orbit = [start], value = start
        for _ in 0..<count {
            do throws(ApplicationFailure) {
                value = try call(application, [value], context) ?? value
                orbit.append(value)
            } catch {
                return refusal(instruction, error.refusal, context)
            }
        }
        guard let made = collected(orbit, call: []), let resting = PushStack.defaultStack(for: made) else {
            return refusal(instruction, Refusal("an orbit of .\(stack) values is not a collection",
                                                kind: .mixedTypes), context)
        }
        let recorded = context.recording(application.recorded(instruction, collections: [start, counted],
                                                              producing: resting))
        return [Router(resting, collected(orbit, call: recorded)!)]
    }

    static let functionUntil_Behavior: Behavior = {
        let step: Requirement = .takesFirst(.function) { candidate, _ in isStep(candidate) }
        let predicate: Requirement = .takesFirst(.function) { candidate, resolved in
            guard let stack = maybeFunction(resolved[0])?.output,
                  let function = candidate.exactly(FunctionItem.self) else { return false }
            return fits(function, .filter, over: stack)
        }
        let seed: [Requirement] = holeSourceStacks.map { stack in
            .takesMany(stack) { maybeFunction($0[0])?.output == stack ? 1 : 0 }
        }
        return Behavior(.functionUntil, requires: [step, predicate] + seed, tags: [.fallible],
                        behaviorClass: .operation, body: .applying { a, context in
            let stack = asFunction(a[0]).output!
            return iteratedUntil(.functionUntil, a, context) { orbit, record in
                [Router(stack, stamped(orbit[orbit.count - 1], record(stack)))]
            }
        }, produces: anyValue, observes: fillerStacks)
        .described("Steps until a test holds: `x p f .functionUntil`, f the topmost step function on `.function` "
                   + "and p the topmost predicate on its type below it, gives the first of x, f(x), f(f(x)), … "
                   + "that p holds for (x itself, when it does); refuses when the search passes the size limit, "
                   + "or when filler runs short or steps run out.")
    }()
}
