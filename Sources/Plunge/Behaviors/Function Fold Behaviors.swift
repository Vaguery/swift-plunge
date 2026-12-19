//
//  Function Fold Behaviors.swift
//  Plunge
//
//  The seeded fold (2026-12-19, #76): a fold that starts from a given value,
//  whose running value may be of another type than the elements. Ruby's
//  `inject(init)`.
//
//  `seed v .vecXFold` gives f(…f(f(seed, v[0]), v[1])…, v[n − 1]), where
//  `.vecXReduce` starts from v[0] and so can only give a value of the elements'
//  type. A fold can count chars into an int, or collect a string's chars into a
//  vector of strings.
//
//  **The function is found, then the seed** (the user's rulings, 2026-12-19):
//  - **The function** is the topmost on `.function` with an output, a hole of
//    its output's type for the running value, and a hole of the elements' type
//    for the element. When the two types are one, it has two such holes and
//    **the first is the running value**, as reduce's is: a function reduce
//    takes, fold takes, and it is then reduce with an explicit start.
//  - **The seed** is taken from the stack of the function's output, as
//    `.functionIterate` finds its start. So there is one instruction for each
//    collection, not one for each pair of types.
//  - Every other hole is read from the run and left, as map's fillers are.
//
//  **An empty collection gives the seed**, where reduce has to refuse. An
//  application that leaves nothing keeps the running value, as reduce does.
//
//  A missing seed is a missing argument (the instruction starves); a
//  `.function` with nothing that fits is a miss (`notFound`), the collection
//  consumed.
//
//  Provenance: the fillers read, deepest first, then `seed v «f» .vecXFold`, then
//  the fillers cleared away, as map's are.
//

nonisolated extension Interpreter {

    /// Whether `function` can fold elements on `element`: an output, a hole of
    /// the output's type for the running value, and a hole of the element's.
    static func fitsFold(_ function: FunctionItem, over element: PushStack) -> Bool {
        guard function.isApplicable, let running = function.output else { return false }
        guard running != element else { return function.holeCount(on: element) >= 2 }
        return function.holeCount(on: running) >= 1 && function.holeCount(on: element) >= 1
    }

    /// The seeded fold of `elements`. The arguments are the collection, the
    /// function and the seed, as `foldBehavior` requires them.
    static func fold(_ instruction: PushInstruction, _ arguments: [any Item], _ elements: [any Item],
                     _ context: ReadContext) -> [Router] {
        let (collection, function, seed) = (arguments[0], asFunction(arguments[1]), arguments[2])
        let element = elementStack[PushStack.defaultStack(for: collection)!]!
        let running = function.output!
        let application: Application
        switch prepare(function, binding: running == element ? [element: 2] : [running: 1, element: 1], context) {
        case .failure(let why): return refusal(instruction, why, context)
        case .success(let ready): application = ready
        }
        // The two holes are filled in hole order. Of one type, the running value's
        // is the first; of two, whichever the function has first.
        let elementFirst = running != element
            && function.holes.first { $0.stack == running || $0.stack == element }?.stack == element
        var accumulator = seed
        for item in elements {
            do throws(ApplicationFailure) {
                accumulator = try call(application, elementFirst ? [item, accumulator] : [accumulator, item],
                                       context) ?? accumulator
            } catch {
                return refusal(instruction, error.refusal, context)
            }
        }
        return [Router(running, stamped(accumulator, context.recording(application.recorded(
            instruction, collections: [seed, collection], producing: running))))]
    }

    /// A seeded fold over `collection`'s stack: takes the collection, the topmost
    /// function that fits (`fitsFold`) through the sieve, and then a seed from
    /// the stack of that function's output.
    static func foldBehavior(_ instruction: PushInstruction, over collection: PushStack,
                             _ elements: @escaping @Sendable (any Item) -> [any Item]) -> Behavior {
        let element = elementStack[collection]!
        let folding: Requirement = .takesFirst(.function) { candidate, _ in
            maybeFunction(candidate).map { fitsFold($0, over: element) } == true
        }
        let seed: [Requirement] = holeSourceStacks.map { stack in
            .takesMany(stack) { maybeFunction($0[1])?.output == stack ? 1 : 0 }
        }
        let noun = collection == .string ? "string's chars" : collection.noun
        return Behavior(instruction, requires: [.takes(collection), folding] + seed, tags: [.fallible],
                        behaviorClass: .operation, body: .applying { a, context in
            fold(instruction, a, elements(a[0]), context)
        }, produces: anyValue, observes: fillerStacks)
        .described("Folds from a seed: `seed v .\(instruction)` takes the topmost function on `.function` that fits "
                   + "(a hole of its own output's type for the running value, the first such, and a \(element) hole "
                   + "for the element) and a seed from its output's stack, and folds it over a \(noun) from the "
                   + "seed, so the result may be of another type than the elements; an empty one gives the seed; "
                   + "refuses when none fits, filler runs short or steps run out.")
    }

    static func vectorFoldBehavior<V: VectorItem>(_ instruction: PushInstruction, over itemType: V.Type) -> Behavior {
        foldBehavior(instruction, over: V.pushStack) { $0.exactly(V.self)!.value.map { V.Scalar($0, call: []) } }
    }

    static let functionFoldBehaviors: [PushInstruction: Behavior] = [
        .vecBoolFold: vectorFoldBehavior(.vecBoolFold, over: VecBoolItem.self),
        .vecIntFold: vectorFoldBehavior(.vecIntFold, over: VecIntItem.self),
        .vecDoubleFold: vectorFoldBehavior(.vecDoubleFold, over: VecDoubleItem.self),
        .vecStringFold: vectorFoldBehavior(.vecStringFold, over: VecStringItem.self),
        .stringFold: foldBehavior(.stringFold, over: .string) {
            $0.exactly(StringItem.self)!.value.map { CharItem($0) }
        }
    ]
}
