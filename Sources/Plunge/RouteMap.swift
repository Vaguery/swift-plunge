//
//  RouteMap.swift
//  Plunge
//
//  The one-step routes between stacks, read off the instructions' signatures.
//

/// **How a value gets from one stack to another**: for every pair of stacks, the
/// instructions that take an item from the first and put a value on the second.
///
/// The map is read off the instructions' declarations (``InstructionSignature``),
/// never off their names, and is built once for the language. It answers two
/// kinds of question. Which instructions connect two types, and how surely: see
/// ``routes(from:to:)``. And how well the language as a whole is connected: which
/// pairs of types have no direct route (``gaps``), and how many steps the
/// shortest one takes (``distance(from:to:)``).
///
/// ```swift
/// let map = Runner().routeMap
/// map.directRoutes(from: .int, to: .code)      // [.intQuote, …]
/// map.distance(from: .vecBool, to: .string)    // 2: no instruction goes there directly
/// ```
///
/// **A route is a step, not a guarantee.** An instruction counts as a route from
/// a stack when it takes or reads an item there, whatever else it needs, so a
/// route says a value *can* go that way in one instruction, not that the other
/// arguments will be found. An instruction that only rearranges a stack, or only
/// measures it without taking an item, is not a route. Neither is a control
/// instruction, whose results are whatever the program it runs makes.
public nonisolated struct RouteMap: Sendable {

    /// One instruction as a step from one stack to another.
    public struct Route: Hashable, Sendable {
        /// The instruction that makes the step.
        public let instruction: PushInstruction
        /// The stack it takes or reads an item from.
        public let from: PushStack
        /// The stack it puts a value on.
        public let to: PushStack
        /// Whether every run that succeeds puts a value on ``to``. False when only
        /// some of the instruction's alternatives do, or when it may give none.
        public let isCertain: Bool
        /// Whether it also takes a function from `.function`, which then decides
        /// what it gives: a map, a filter, a fold. False for a route that starts
        /// on `.function` itself.
        public let usesFunction: Bool

        /// Whether the instruction alone settles where the value goes: a route
        /// that is certain and takes no function.
        public var isDirect: Bool { isCertain && !usesFunction }
    }

    /// An ordered pair of stacks.
    public struct Pair: Hashable, Sendable {
        /// The stack a value starts on.
        public let from: PushStack
        /// The stack it is wanted on.
        public let to: PushStack

        /// Creates a pair.
        public init(from: PushStack, to: PushStack) {
            self.from = from
            self.to = to
        }
    }

    /// The stacks the map connects, in the language's order: every stack that
    /// holds one type of item and that a program can read. The channels
    /// (`.error` and `.print`) and `.exec` are left out.
    public let stacks: [PushStack]

    private let table: [Pair: [Route]]

    /// The map of a language given as its instructions' signatures.
    init(signatures: [PushInstruction: InstructionSignature]) {
        let stacks = PushStack.allCases.filter { !$0.isChannel && !$0.isHeterogeneous }
        let known = Set(stacks)
        var table: [Pair: [Route]] = [:]
        for (instruction, signature) in signatures {
            let sources = Set(signature.consumes.keys).union(signature.reads.keys).union(signature.variadic)
            let takesFunction = sources.contains(.function)
            for to in signature.produces.valueStacks where known.contains(to) {
                let certain = signature.produces.alwaysGives(to)
                for from in sources where known.contains(from) {
                    table[Pair(from: from, to: to), default: []].append(
                        Route(instruction: instruction, from: from, to: to, isCertain: certain,
                              usesFunction: takesFunction && from != .function))
                }
            }
        }
        self.stacks = stacks
        // Sorted by name, so that no list's order depends on a dictionary's.
        self.table = table.mapValues { $0.sorted { $0.instruction.rawValue < $1.instruction.rawValue } }
    }

    /// Every instruction that takes or reads an item from `from` and can put a
    /// value on `to`, sorted by name. The two may be the same stack.
    public func routes(from: PushStack, to: PushStack) -> [Route] {
        table[Pair(from: from, to: to)] ?? []
    }

    /// The instructions that are a direct route from `from` to `to`
    /// (``Route/isDirect``), sorted by name.
    public func directRoutes(from: PushStack, to: PushStack) -> [PushInstruction] {
        routes(from: from, to: to).filter(\.isDirect).map(\.instruction)
    }

    /// The pairs of different stacks with no direct route between them, in the
    /// order of ``stacks``: the places where a value needs two instructions or
    /// more, or a function, to get across.
    public var gaps: [Pair] {
        stacks.flatMap { from in
            stacks.filter { $0 != from && directRoutes(from: from, to: $0).isEmpty }.map { Pair(from: from, to: $0) }
        }
    }

    /// The fewest direct routes that lead from `from` to `to`: 0 when they are
    /// the same stack, 1 when an instruction goes there directly, nil when no
    /// chain of direct routes arrives.
    public func distance(from: PushStack, to: PushStack) -> Int? {
        guard from != to else { return 0 }
        var seen: Set<PushStack> = [from]
        var frontier = [from]
        var steps = 0
        while !frontier.isEmpty {
            steps += 1
            var next: [PushStack] = []
            for stack in frontier {
                for other in stacks where !seen.contains(other) && !directRoutes(from: stack, to: other).isEmpty {
                    if other == to { return steps }
                    seen.insert(other)
                    next.append(other)
                }
            }
            frontier = next
        }
        return nil
    }

    /// How many different chains of direct routes lead from `from` to `to` in
    /// `steps` instructions or fewer, each chain a sequence of instructions in
    /// which every one takes from the stack the one before it gave to. A chain
    /// may pass through a stack more than once. The count stops at `Int.max`.
    ///
    /// It counts ways to cross, not ways that will work: each instruction's other
    /// arguments still have to be found.
    public func routeCount(from: PushStack, to: PushStack, within steps: Int) -> Int {
        guard steps > 0 else { return 0 }
        // arriving[s]: the chains of the present length that end on s.
        var arriving: [PushStack: Int] = [from: 1]
        var total = 0
        for _ in 0..<steps {
            var next: [PushStack: Int] = [:]
            for (stack, chains) in arriving {
                for other in stacks {
                    let ways = directRoutes(from: stack, to: other).count
                    guard ways > 0 else { continue }
                    next[other] = Self.saturatingSum(next[other] ?? 0, Self.saturatingProduct(chains, ways))
                }
            }
            total = Self.saturatingSum(total, next[to] ?? 0)
            arriving = next
        }
        return total
    }

    private static func saturatingSum(_ a: Int, _ b: Int) -> Int {
        let (sum, overflowed) = a.addingReportingOverflow(b)
        return overflowed ? .max : sum
    }

    private static func saturatingProduct(_ a: Int, _ b: Int) -> Int {
        let (product, overflowed) = a.multipliedReportingOverflow(by: b)
        return overflowed ? .max : product
    }
}


nonisolated extension Produces {

    /// Whether every run that succeeds puts a value on `stack`: a fixed result,
    /// a delivery or a deferred push there, or a stack that every alternative
    /// lists. False for `several`, which may give none.
    func alwaysGives(_ stack: PushStack) -> Bool {
        switch self {
        case .results(let stacks):        stacks.contains(stack)
        case .alternatives(let options):  options.allSatisfy { $0.contains(stack) }
        case .deferred(let other):        other == stack
        case .delivery(let other):        other == stack
        case .several, .positions, .continuation, .input, .constant, .printed: false
        }
    }
}


nonisolated extension Interpreter {

    /// The language's route map. Built once from the signatures, so it cannot
    /// fall out of step with the definitions.
    static let routeMap = RouteMap(signatures: signatures)
}
