//
//  Lifted Arithmetic Tests.swift
//  PlungeTests
//
//  The instructions of one int or one double, on every element of a vector
//  (`Lifted Arithmetic.swift`). That each gives what its scalar gives for every
//  element is held in `Instruction Lift Tests`; the two absolute values are
//  also run in `Elementwise Behavior Tests`.
//

@testable import Plunge
import Testing

@Suite
struct LiftedArithmeticTests {

    static func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(program: program)
        inty.run(stepLimit: 1_000)
        return inty
    }

    static func ints(_ program: [any Item]) -> [Int]? {
        (run(program).stacks[.vecInt]!.first as? VecIntItem)?.value
    }

    static func doubles(_ program: [any Item]) -> [Double]? {
        (run(program).stacks[.vecDouble]!.first as? VecDoubleItem)?.value
    }

    @Test func `the sign and the negation of every int`() {
        #expect(Self.ints([VecIntItem([-3, 0, 4]), instruction(.vecIntNegate)]) == [3, 0, -4])
        #expect(Self.ints([VecIntItem([-3, 0, 4]), instruction(.vecIntSign)]) == [-1, 0, 1])
        // The sign of the most negative int is −1: nothing here can refuse.
        #expect(Self.ints([VecIntItem([.min, .max]), instruction(.vecIntSign)]) == [-1, 1])
    }

    @Test func `the sign and the negation of every double`() {
        #expect(Self.doubles([VecDoubleItem([-1.5, 0.0, 2.0]), instruction(.vecDoubleNegate)]) == [1.5, 0.0, -2.0])
        #expect(Self.doubles([VecDoubleItem([-1.5, 0.0, 2.0]), instruction(.vecDoubleSign)]) == [-1.0, 0.0, 1.0])
    }

    @Test func `the three roundings of every double`() {
        let v = VecDoubleItem([-2.5, -0.25, 1.25, 2.5])
        #expect(Self.doubles([v, instruction(.vecDoubleFloor)]) == [-3.0, -1.0, 1.0, 2.0])
        #expect(Self.doubles([v, instruction(.vecDoubleCeil)]) == [-2.0, 0.0, 2.0, 3.0])
        // Halves go away from zero.
        #expect(Self.doubles([v, instruction(.vecDoubleRound)]) == [-3.0, 0.0, 1.0, 3.0])
    }

    @Test func `the root, the exponential and the logarithm of every double`() {
        #expect(Self.doubles([VecDoubleItem([0.0, 2.25, 9.0]), instruction(.vecDoubleSqrt)]) == [0.0, 1.5, 3.0])
        #expect(Self.doubles([VecDoubleItem([0.0]), instruction(.vecDoubleExp)]) == [1.0])
        #expect(Self.doubles([VecDoubleItem([1.0]), instruction(.vecDoubleLog)]) == [0.0])
    }

    @Test func `an empty vector gives an empty vector`() {
        #expect(Self.doubles([VecDoubleItem([]), instruction(.vecDoubleLog)]) == [])
        #expect(Self.ints([VecIntItem([]), instruction(.vecIntNegate)]) == [])
    }

    /// One element the scalar refuses, at index 1 of three.
    struct Refused: Sendable, CustomTestStringConvertible {
        let lift: InstructionLift
        let whole: any Item
        var testDescription: String { ".\(lift.lifted)" }
    }

    static let refused: [Refused] = [
        (PushInstruction.vecIntAbs, VecIntItem([1, .min, 2]) as any Item),
        (.vecIntNegate, VecIntItem([1, .min, 2])),
        (.vecDoubleSqrt, VecDoubleItem([1.0, -1.0, 4.0])),
        (.vecDoubleLog, VecDoubleItem([1.0, 0.0, 4.0])),
        (.vecDoubleExp, VecDoubleItem([1.0, 1_000.0, 4.0]))
    ].compactMap { lifted, whole in
        Interpreter.liftByLifted[lifted].map { Refused(lift: $0, whole: whole) }
    }

    @Test(arguments: refused)
    func `an element the scalar refuses refuses the whole, the same way, naming its index`(_ refused: Refused) throws {
        let stack = try #require(PushStack.defaultStack(for: refused.whole))
        let lifted = Self.run([refused.whole, instruction(refused.lift.lifted)])
        // The vector is taken, as the scalar takes the value it refuses.
        #expect(lifted.stacks[stack]!.isEmpty)
        let error = try #require(lifted.stacks[.error]!.first as? ErrorItem)
        #expect(error.value.contains("at index 1"))
        let element = Interpreter.elements(of: refused.whole, .off).items[1]
        let alone = Self.run([element, instruction(refused.lift.scalar)])
        #expect(error.kind == (alone.stacks[.error]!.first as? ErrorItem)?.kind)
    }

    @Test func `the cases that refuse are all in the table`() {
        #expect(Self.refused.count == 5)
    }

    /// What the file's header says: each is a map with its function chosen. The
    /// scalar, with nothing to work on, leaves itself on `.function`, and the
    /// map applies it to every element.
    @Test(arguments: InstructionLiftTests.arithmeticOfOne)
    func `a lifted instruction gives what a map of its scalar gives`(lift: InstructionLift) throws {
        let whole = InstructionLiftTests.sample(for: lift.lifted)
        let stack = try #require(PushStack.defaultStack(for: whole))
        let map: PushInstruction = stack == .vecInt ? .vecIntMap : .vecDoubleMap
        let lifted = try #require(Self.run([whole, instruction(lift.lifted)]).stacks[stack]!.first)
        let mapped = try #require(Self.run([instruction(lift.scalar), whole, instruction(map)]).stacks[stack]!.first)
        #expect(mapped.isEqual(to: lifted), "\(mapped.pretty()) mapped, \(lifted.pretty()) lifted")
    }

    @Test(arguments: InstructionLiftTests.arithmeticOfOne)
    func `what a lifted instruction gives replays from its crux`(lift: InstructionLift) throws {
        let whole = InstructionLiftTests.sample(for: lift.lifted)
        let stack = try #require(PushStack.defaultStack(for: whole))
        #expect(SequenceBehaviorTests.replays(Self.run([whole, instruction(lift.lifted)]), stack))
    }
}
