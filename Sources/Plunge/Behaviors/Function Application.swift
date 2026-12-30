//
//  Function Application.swift
//  Plunge
//
//  How map, filter and reduce find a function on `.function` and fill its
//  holes (`Function Behaviors.swift` has the rules).
//

nonisolated extension Interpreter {

    // MARK: - Finding and filling a function

    /// What a function is asked to do with a collection's elements, which decides
    /// what fits (`fits`) and how many holes the elements fill (`bound`).
    enum Family {
        /// Each element to a value a collection holds.
        case map
        /// Each element to a bool (filter, and the predicate searches and cuts).
        case filter
        /// The running value and the next element to a new running value
        /// (reduce, and scan, which keeps every running value).
        case reduce
        /// An element from each of two collections to a value a collection holds.
        case zip
        /// Each element to a value to order or compare elements by.
        case key
        /// Two elements to a bool: a test of an element and the next one (2026-12-20).
        case relation
        /// A value to the next value of its own type (iterate).
        case step

        /// How many holes of the element's type the elements fill.
        var bound: Int {
            switch self {
            case .reduce, .zip, .relation: 2
            case .map, .filter, .key, .step: 1
            }
        }
    }

    /// The stacks a map's result can be collected from.
    static let collectableStacks: Set<PushStack> = [.bool, .int, .double, .string, .char]

    /// Whether `function` can do `family`'s job over elements on `element`.
    static func fits(_ function: FunctionItem, _ family: Family, over element: PushStack) -> Bool {
        guard function.isApplicable, let output = function.output, function.holeCount(on: element) >= family.bound
        else { return false }
        switch family {
        case .map, .zip, .key: return collectableStacks.contains(output)
        case .filter, .relation: return output == .bool
        case .reduce, .step: return output == element
        }
    }

    /// The sieve for the topmost function on `.function` that does `family`'s job
    /// over elements on `element`.
    static func fitting(_ family: Family, over element: PushStack) -> Requirement {
        .takesFirst(.function) { candidate, _ in
            candidate.exactly(FunctionItem.self).map { fits($0, family, over: element) } == true
        }
    }

    /// A function taken for an application, with every hole's filler but the
    /// elements'.
    struct Application {
        let function: FunctionItem
        /// Each hole's filler from the run, in hole order, or nil for an element's.
        let fixed: [(any Item)?]
        /// The fillers read from the run, deepest first: the order that replays them.
        let read: [any Item]
        /// How many fillers were read from each stack, sorted by stack.
        let counts: [(key: PushStack, value: Int)]

        /// The `call` of a result on `stack`: the fillers, the collection, the
        /// function and the instruction, then the fillers cleared away, as a
        /// query's are (`Behavior.reading`): they were read and left.
        func recorded(_ instruction: PushInstruction, _ collection: any Item,
                      producing stack: PushStack) -> [any Item] {
            recorded(instruction, collections: [collection], producing: stack)
        }

        /// As `recorded(_:_:producing:)`, for any number of collections in written
        /// order; `alsoRead` counts the ones the instruction read and left (a
        /// query's collection), which the crux clears away with the fillers.
        func recorded(_ instruction: PushInstruction, collections: [any Item], alsoRead: [PushStack] = [],
                      producing stack: PushStack) -> [any Item] {
            var merged: [PushStack: Int] = [:]
            for (key, value) in counts { merged[key, default: 0] += value }
            for key in alsoRead { merged[key, default: 0] += 1 }
            let sorted = merged.sorted { $0.key.rawValue < $1.key.rawValue }.map { (key: $0.key, value: $0.value) }
            return Behavior.reading(sorted: sorted, producing: stack,
                                    from: read + collections + [function, InstructionItem(instruction)])
        }

        /// The function filled, `bound` in the elements' holes.
        func program(_ bound: [any Item]) -> [any Item] {
            var next = bound.makeIterator()
            return function.filled(with: fixed.map { $0 ?? next.next()! })
        }
    }

    /// A filler read from the run, where it was read from.
    struct Filler {
        let depth: Int
        let order: Int
        let item: any Item
    }

    /// The fillers for `function`'s holes but the elements': the other holes on a
    /// stack take its top items in the run in **written order**, the deepest in
    /// the first of them, as `.functionApply` takes its fillers (2026-12-19;
    /// before, the first took the top and the next the one below). They are read
    /// and left. A refusal (`notFound`) when a stack runs short. The function
    /// itself was found by the sieve (`Requirement.takesFirst`).
    ///
    /// **An argument is never a filler** (2026-12-30, #155). The stack is read
    /// beside the instruction's own arguments (`ReadContext.itemsBesideArguments`),
    /// so a query that reads its collection and leaves it fills a hole of the
    /// collection's type from below the collection, and a program that wants the
    /// collection there duplicates it first.
    static func prepare(_ function: FunctionItem, _ family: Family, over element: PushStack,
                        _ context: ReadContext) -> Result<Application, Refusal> {
        prepare(function, binding: [element: family.bound], context)
    }

    /// The general form: `binding` says how many holes on each stack the caller
    /// fills itself, the first ones in hole order (a seeded fold fills one of its
    /// running value's type and one of the element's, which may be two stacks).
    static func prepare(_ function: FunctionItem, binding: [PushStack: Int],
                        _ context: ReadContext) -> Result<Application, Refusal> {
        // Which holes are the caller's, and how many the run fills on each stack.
        var bound = binding
        var wanted: [PushStack: Int] = [:]
        let callers: [Bool] = function.holes.map { hole in
            if let left = bound[hole.stack], left > 0 {
                bound[hole.stack] = left - 1
                return true
            }
            wanted[hole.stack, default: 0] += 1
            return false
        }
        var taken: [PushStack: Int] = [:]
        var fixed: [(any Item)?] = []
        var read: [Filler] = []
        for (hole, isCallers) in zip(function.holes, callers) {
            guard !isCallers else {
                fixed.append(nil)
                continue
            }
            let supply = context.itemsBesideArguments(of: hole.stack)
            guard let count = wanted[hole.stack], count <= supply.count else {
                return .failure(Refusal("nothing on .\(hole.stack) to fill \(function.pretty())", kind: .notFound))
            }
            // Of `count` holes on this stack, the first takes the deepest of the top `count`.
            let depth = count - 1 - taken[hole.stack, default: 0]
            taken[hole.stack, default: 0] += 1
            fixed.append(supply[depth])
            read.append(Filler(depth: depth, order: read.count, item: supply[depth]))
        }
        let ordered = read.sorted { ($0.depth, $0.order) > ($1.depth, $1.order) }.map(\.item)
        let counts = wanted.sorted { $0.key.rawValue < $1.key.rawValue }.map { (key: $0.key, value: $0.value) }
        return .success(Application(function: function, fixed: fixed, read: ordered, counts: counts))
    }

    /// `application` run once with `bound` in the elements' holes, its steps
    /// charged: the top of its output stack, or nil if there is none.
    static func call(_ application: Application, _ bound: [any Item],
                     _ context: ReadContext) throws(ApplicationFailure) -> (any Item)? {
        let budget = context.remainingSteps
        guard context.maySandbox else { throw .tooDeep }
        guard budget > 0 else { throw .outOfSteps }
        let sub = Interpreter()
        sub.sandboxDepth = context.sandboxDepth + 1
        sub.behaviors = context.behaviors
        // The language's default limits, not this run's, as for `run`.
        sub.config = Interpreter.defaultSettings
        sub.config.recordsProvenance = false
        sub.config.stepLimit = budget
        sub.load(inputs: context.inputs, constants: context.constants, program: application.program(bound))
        sub.run()
        context.charge(sub.counter)
        guard sub.stacks[.exec]!.isEmpty else { throw .outOfSteps }
        return application.function.output.flatMap { sub.stacks[$0]?.first }
    }

    /// A refusal from `prepare`, as the instruction's error.
    static func refusal(_ instruction: PushInstruction, _ refusal: Refusal, _ context: ReadContext) -> [Router] {
        [Router(.error, ErrorItem("\(instruction): \(refusal.message)", kind: refusal.kind, source: instruction)
            .observed(by: instruction, context.recording))]
    }
}
