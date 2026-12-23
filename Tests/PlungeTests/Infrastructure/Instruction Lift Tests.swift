//
//  Instruction Lift Tests.swift
//  PlungeTests
//
//  The table of scalar instructions and their lifted forms (`InstructionLift`):
//  that every entry names real instructions, goes between the right stacks, and
//  gives for each element what its scalar gives.
//

@testable import Plunge
import Testing

extension InstructionLift: CustomTestStringConvertible {
    public var testDescription: String { ".\(lifted) (\(kind.rawValue))" }
}

@Suite
struct InstructionLiftTests {

    static func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(program: program)
        inty.run(stepLimit: 1_000)
        return inty
    }

    /// The stacks an instruction takes or reads from, each with how many items.
    static func arguments(of instruction: PushInstruction) throws -> [PushStack: Int] {
        let signature = try #require(Interpreter.signatures[instruction])
        return signature.consumes.merging(signature.reads, uniquingKeysWith: +)
    }

    /// The one stack an instruction gives its result to.
    static func output(of instruction: PushInstruction) throws -> PushStack {
        let stacks = try #require(Interpreter.signatures[instruction]).produces.valueStacks
        return try #require(stacks.count == 1 ? stacks.first : nil)
    }


    // MARK: - The table

    @Test func `every entry names instructions the language has`() {
        for lift in Interpreter.lifts {
            #expect(Interpreter.language[lift.scalar] != nil, ".\(lift.scalar)")
            #expect(Interpreter.language[lift.lifted] != nil, ".\(lift.lifted)")
        }
    }

    @Test func `a lifted instruction has one scalar`() {
        #expect(Set(Interpreter.lifts.map(\.lifted)).count == Interpreter.lifts.count)
    }

    @Test func `the lifts of each kind, counted`() {
        let counts = Dictionary(grouping: Interpreter.lifts, by: \.kind).mapValues(\.count)
        // 2026-12-18: the 16 conversions, 5 char tests, boolNot and the 12
        // instructions of one int or one double; 25 with one scalar; 26 pairwise (vecBoolEqEach has
        // no twin with one bool); 15 over a second collection: IndexOfAll,
        // ContainsEach and Gather, for each of the five collections.
        // 2026-12-20: the smaller and the larger, for ints and doubles: 4 more
        // with one scalar and 4 more pairwise. OccurrencesOfAll, for each of the
        // five collections: 20 over a second collection.
        // 2026-12-23: at least and at most against one value, for ints, doubles,
        // strings and a string's chars: 8 more with one scalar.
        // And the same two relations between matching elements: 8 more pairwise.
        // And `.charIsVowel` as `.stringIsVowelEach`: 1 more of one argument.
        // The three conversions between bools and text: 3 more of one argument.
        #expect(counts == [.each: 38, .withScalar: 37, .pairwise: 38, .withCollection: 20])
    }

    /// `each` lifts are run against their scalars in the suites of the families
    /// they belong to. This holds the table to those suites' lists.
    @Test func `every lift over single elements is one a family's suite runs`() {
        let tested = Set(LiftedConversionTests.lifts.map(\.lifted)).union(LiftedPredicateTests.lifts.map(\.lifted))
        let listed = Set(Interpreter.lifts.filter { $0.kind == .each }.map(\.lifted))
        #expect(listed == tested.union([.vecBoolNot]).union(Self.arithmeticOfOne.map(\.lifted)))
    }

    /// The lifts of one argument that stay within a type, run here against
    /// their scalars: the instructions of one int or one double.
    static let arithmeticOfOne = Interpreter.lifts.filter {
        $0.kind == .each && Interpreter.liftedArithmeticBehaviors[$0.lifted] != nil
    }

    /// A vector none of whose elements the lift refuses: negative, zero and
    /// positive where it can be, with a half for the roundings.
    static func sample(for lifted: PushInstruction) -> any Item {
        switch lifted {
        case .vecDoubleSqrt: VecDoubleItem([0.0, 2.25, 9.0])
        case .vecDoubleLog: VecDoubleItem([0.5, 1.0, 2.5])
        case .vecIntAbs, .vecIntNegate, .vecIntSign: VecIntItem([-5, 0, 9])
        default: VecDoubleItem([-2.5, 0.0, 2.5, 1.25])
        }
    }

    @Test(arguments: arithmeticOfOne)
    func `a lift of one argument gives what its scalar gives for every element`(lift: InstructionLift) throws {
        let collection = try Self.output(of: lift.lifted)
        let whole = Self.sample(for: lift.lifted)
        let lifted = try #require(Self.run([whole, instruction(lift.lifted)]).stacks[collection]!.first)
        let results = Interpreter.elements(of: lifted, .off).items
        let elements = Interpreter.elements(of: whole, .off).items
        try #require(results.count == elements.count)
        let scalarStack = try Self.output(of: lift.scalar)
        for index in elements.indices {
            let alone = try #require(Self.run([elements[index], instruction(lift.scalar)]).stacks[scalarStack]!.first)
            #expect(alone.isEqual(to: results[index]),
                    "element \(index): \(alone.pretty()) alone, \(results[index].pretty()) lifted")
        }
    }

    @Test(arguments: Interpreter.lifts)
    func `a lifted instruction goes between the collections of its scalar's stacks`(lift: InstructionLift) throws {
        let scalar = try Self.arguments(of: lift.scalar)
        let lifted = try Self.arguments(of: lift.lifted)
        let scalarOutput = try Self.output(of: lift.scalar)
        #expect(try Self.output(of: lift.lifted) == Interpreter.collectionOfScalar[scalarOutput])
        if lift.kind == .withCollection {
            // One collection, held fixed, and one scalar, which becomes a collection of its own.
            let (fixed, varying) = try Self.fixedAndVarying(of: lift.scalar)
            #expect(scalar == [fixed: 1, varying: 1])
            let probes = try #require(Interpreter.collectionOfScalar[varying])
            #expect(lifted == [fixed: 1].merging([probes: 1], uniquingKeysWith: +))
            return
        }
        let source = try #require(scalar.count == 1 ? scalar.keys.first : nil)
        let collection = try #require(Interpreter.collectionOfScalar[source])
        switch lift.kind {
        case .each:
            #expect(scalar == [source: 1])
            #expect(lifted == [collection: 1])
        case .withScalar:
            #expect(scalar == [source: 2])
            #expect(lifted == [collection: 1, source: 1])
        case .pairwise:
            #expect(scalar == [source: 2])
            #expect(lifted == [collection: 2])
        case .withCollection:
            break
        }
    }

    /// The collection an instruction of one collection and one scalar holds
    /// fixed, and the stack of the scalar it varies. A string is both a
    /// collection (of chars) and a scalar (of a vector of strings), so the pair
    /// is the one way round that makes sense: `.vecStringIndexOf` has the vector
    /// fixed and the string varying.
    static func fixedAndVarying(of instruction: PushInstruction) throws -> (fixed: PushStack, varying: PushStack) {
        let stacks = try Array(arguments(of: instruction).keys)
        let collections = Set(Interpreter.collectionOfScalar.values)
        let ways = [(stacks.first, stacks.last), (stacks.last, stacks.first)].compactMap { fixed, varying in
            if let fixed, let varying, fixed != varying, collections.contains(fixed),
               Interpreter.collectionOfScalar[varying] != nil { return (fixed: fixed, varying: varying) }
            return nil
        }
        try #require(stacks.count == 2 && ways.count == 1, ".\(instruction) is not one collection and one scalar")
        return ways[0]
    }


    // MARK: - The law, by running both

    /// Two collections of one length and one scalar.
    struct Sample: Sendable {
        let a: any Item
        let b: any Item
        let k: any Item
    }

    /// A sample for each collection a lifted instruction of two arguments can
    /// take. No zero, so nothing refuses.
    static let samples: [PushStack: Sample] = [
        .vecInt: Sample(a: VecIntItem([5, -2, 9]), b: VecIntItem([3, -2, 4]), k: IntItem(3)),
        .vecDouble: Sample(a: VecDoubleItem([0.5, 2.5, -1.0]), b: VecDoubleItem([2.0, 0.5, -1.0]),
                           k: DoubleItem(2.0)),
        .vecBool: Sample(a: VecBoolItem([true, false, true]), b: VecBoolItem([true, true, false]),
                         k: BoolItem(true)),
        .vecString: Sample(a: VecStringItem(["ant", "bee", "cat"]), b: VecStringItem(["bee", "bee", "ape"]),
                           k: StringItem("bee")),
        .string: Sample(a: StringItem("adz"), b: StringItem("mdm"), k: CharItem("m"))
    ]

    @Test(arguments: Interpreter.lifts.filter { $0.kind == .withScalar || $0.kind == .pairwise })
    func `a lift of two arguments gives what its scalar gives for every element`(lift: InstructionLift) throws {
        let source = try #require(Self.arguments(of: lift.scalar).keys.first)
        let collection = try #require(Interpreter.collectionOfScalar[source])
        let sample = try #require(Self.samples[collection])
        let second = lift.kind == .pairwise ? sample.b : sample.k
        let liftedStack = try Self.output(of: lift.lifted)
        let whole = try #require(Self.run([sample.a, second, instruction(lift.lifted)]).stacks[liftedStack]!.first)
        let results = Interpreter.elements(of: whole, .off).items
        let firsts = Interpreter.elements(of: sample.a, .off).items
        let seconds = lift.kind == .pairwise
            ? Interpreter.elements(of: sample.b, .off).items
            : Array(repeating: sample.k, count: firsts.count)
        try #require(results.count == firsts.count)
        let scalarStack = try Self.output(of: lift.scalar)
        for index in firsts.indices {
            let alone = try #require(Self.run([firsts[index], seconds[index], instruction(lift.scalar)])
                .stacks[scalarStack]!.first)
            #expect(alone.isEqual(to: results[index]),
                    "element \(index): \(alone.pretty()) alone, \(results[index].pretty()) lifted")
        }
    }

    /// A lift over a second collection, run against its scalar for every
    /// element of that collection. The probes are the fixed collection's own
    /// elements where a miss would refuse (`IndexOf`), and another collection's
    /// where it would not (`Contains`); positions for a `Gather`. On `.vecInt`
    /// a lookup and a `Gather` have one shape, so both get the vector's own
    /// elements, which as positions are out of range and are clamped alike.
    @Test(arguments: Interpreter.lifts.filter { $0.kind == .withCollection })
    func `a lift over a second collection gives what its scalar gives for every element`(
        lift: InstructionLift
    ) throws {
        let (fixed, varying) = try Self.fixedAndVarying(of: lift.scalar)
        let sample = try #require(Self.samples[fixed])
        let scalarOutput = try Self.output(of: lift.scalar)
        let probes: any Item
        if Interpreter.collectionOfScalar[varying] != fixed {
            probes = VecIntItem([2, 0, 1, 0])
        } else {
            probes = scalarOutput == .bool ? sample.b : sample.a
        }
        let liftedStack = try Self.output(of: lift.lifted)
        let whole = try #require(Self.run([sample.a, probes, instruction(lift.lifted)]).stacks[liftedStack]!.first)
        let results = Interpreter.elements(of: whole, .off).items
        let each = Interpreter.elements(of: probes, .off).items
        try #require(results.count == each.count)
        for index in each.indices {
            let alone = try #require(Self.run([sample.a, each[index], instruction(lift.scalar)])
                .stacks[scalarOutput]!.first)
            #expect(alone.isEqual(to: results[index]),
                    "element \(index): \(alone.pretty()) alone, \(results[index].pretty()) lifted")
        }
    }

    @Test func `negating every bool gives what negating each gives`() {
        let whole = Self.run([VecBoolItem([true, false]), instruction(.vecBoolNot)]).stacks[.vecBool]!.first
        #expect((whole as? VecBoolItem)?.value == [false, true])
    }


    // MARK: - Asking

    @Test func `the lifts of a scalar come in the table's order`() {
        let runner = Runner()
        #expect(runner.lifts(of: .intAdd).map(\.lifted) == [.vecIntAddInt, .vecIntAdd])
        #expect(runner.lifts(of: .stringFromInt).map(\.kind) == [.each])
        #expect(runner.lifts(of: .intDup).isEmpty)
        #expect(runner.lifts(of: .vecIntIndexOf).map(\.lifted) == [.vecIntIndexOfAll])
        #expect(runner.lift(giving: .stringGather)?.scalar == .stringPeekNth)
        #expect(runner.lift(giving: .vecStringContainsEach)?.kind == .withCollection)
    }

    @Test func `a lifted instruction names its scalar`() {
        let runner = Runner()
        #expect(runner.lift(giving: .vecStringFromVecInt)?.scalar == .stringFromInt)
        #expect(runner.lift(giving: .stringEqChar)?.kind == .withScalar)
        #expect(runner.lift(giving: .intAdd) == nil)
        #expect(runner.lifts.count == Interpreter.lifts.count)
    }
}
