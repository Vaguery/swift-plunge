//
//  IfEmpty Behavior Tests.swift
//  PlungeTests
//
//  `a b .xIfEmpty`, for the six collections: a, unless a is empty, and then b.
//  The result records both.
//

@testable import Plunge
import Testing

@Suite
struct IfEmptyBehaviorTests {

    static func run(_ program: [any Item], input: (any Item)? = nil, recording: Bool = true) -> Interpreter {
        let inty = recording ? Interpreter.recordingProvenance() : Interpreter()
        inty.load(inputs: input.map { [.input(0): $0] } ?? [:], constants: [:], program: program)
        inty.run(stepLimit: 10_000)
        return inty
    }

    /// One with elements, an empty one, and a fallback.
    struct Sample: Sendable {
        let full: any Item
        let empty: any Item
        let fallback: any Item
    }

    /// A sample for each stack with an `IfEmpty`.
    static let samples: [PushStack: Sample] = [
        .string: Sample(full: StringItem("ab"), empty: StringItem(""), fallback: StringItem("none")),
        .code: Sample(full: CodeItem([IntItem(1)]), empty: CodeItem([]),
                      fallback: CodeItem([IntItem(2), instruction(.intInc)])),
        .vecBool: Sample(full: VecBoolItem([true]), empty: VecBoolItem([]), fallback: VecBoolItem([false, false])),
        .vecInt: Sample(full: VecIntItem([1]), empty: VecIntItem([]), fallback: VecIntItem([2, 3])),
        .vecDouble: Sample(full: VecDoubleItem([1.5]), empty: VecDoubleItem([]), fallback: VecDoubleItem([0.0])),
        .vecString: Sample(full: VecStringItem(["a"]), empty: VecStringItem([]),
                           fallback: VecStringItem(["b", "c"]))
    ]

    @Test func `the six collections have one, and they are the stacks with an ItemIsEmpty`() {
        #expect(Interpreter.ifEmptyBehaviors.count == 6)
        #expect(Set(Self.samples.keys) == Set(Interpreter.ifEmptyStacks))
        let withEmptinessTest = PushStack.allCases.filter {
            PushInstruction(rawValue: "\($0.rawValue)ItemIsEmpty").map { Interpreter.language[$0] != nil } ?? false
        }
        #expect(Set(withEmptinessTest) == Set(Interpreter.ifEmptyStacks))
    }

    // MARK: - The choice

    @Test func `a string with chars is kept, and an empty one gives the fallback`() {
        let kept = Self.run([StringItem("ab"), StringItem("none"), instruction(.stringIfEmpty)])
        #expect(stackString(kept, .string) == "[ \"ab\" ]", "both are taken")
        let fellBack = Self.run([StringItem(""), StringItem("none"), instruction(.stringIfEmpty)])
        #expect(stackString(fellBack, .string) == "[ \"none\" ]")
    }

    @Test(arguments: Interpreter.ifEmptyStacks, [true, false])
    func `each gives its first-written, unless that is empty`(_ stack: PushStack, _ isEmpty: Bool) throws {
        let sample = try #require(Self.samples[stack])
        let first = isEmpty ? sample.empty : sample.full
        let inty = Self.run([first, sample.fallback, InstructionItem(Interpreter.ifEmptyInstruction(on: stack))])
        let left = inty.stacks[stack]!
        #expect(left.count == 1)
        #expect(left.first?.pretty() == (isEmpty ? sample.fallback : first).pretty())
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test(arguments: Interpreter.ifEmptyStacks)
    func `an empty fallback is given as it is`(_ stack: PushStack) throws {
        let sample = try #require(Self.samples[stack])
        let inty = Self.run([sample.empty, sample.empty, InstructionItem(Interpreter.ifEmptyInstruction(on: stack))])
        #expect(inty.stacks[stack]!.map { $0.pretty() } == [sample.empty.pretty()])
    }

    /// The same answer as `b a e .xChoose`, with e what `a .xItemIsEmpty` gives.
    /// `ItemIsEmpty` reads a and leaves it, so a is written once.
    @Test(arguments: Interpreter.ifEmptyStacks, [true, false])
    func `it is a Choose by the emptiness test`(_ stack: PushStack, _ isEmpty: Bool) throws {
        let sample = try #require(Self.samples[stack])
        let first = isEmpty ? sample.empty : sample.full
        let direct = Self.run([first, sample.fallback, InstructionItem(Interpreter.ifEmptyInstruction(on: stack))])
        let emptiness = try #require(PushInstruction(rawValue: "\(stack.rawValue)ItemIsEmpty"))
        let byChoice = Self.run([sample.fallback, first, InstructionItem(emptiness),
                                 InstructionItem(Interpreter.chooseInstruction(on: stack))])
        #expect(direct.stacks[stack]!.map { $0.pretty() } == byChoice.stacks[stack]!.map { $0.pretty() })
    }

    // MARK: - What it records

    @Test func `the result records both, in written order`() {
        let inty = Self.run([VecIntItem([]), VecIntItem([2, 3]), instruction(.vecIntIfEmpty)])
        #expect(callString(topItem(inty, .vecInt)) == "( «vecInt []» [2, 3] .vecIntIfEmpty )")
    }

    @Test(arguments: Interpreter.ifEmptyStacks, [true, false])
    func `the result's crux holds the instruction and replays`(_ stack: PushStack, _ isEmpty: Bool) throws {
        let sample = try #require(Self.samples[stack])
        let label = Interpreter.ifEmptyInstruction(on: stack)
        let inty = Self.run([isEmpty ? sample.empty : sample.full, sample.fallback, InstructionItem(label)])
        let result = try #require(inty.stacks[stack]!.first)
        let crux = result.crux()
        #expect(crux.contains { $0.exactly(InstructionItem.self)?.value == label }, "\(CodeItem(crux).pretty())")
        let fresh = Self.run(crux)
        #expect(fresh.stacks[stack]!.map { $0.pretty() } == [result.pretty()], "\(CodeItem(crux).pretty())")
        #expect(fresh.stacks[.error]!.isEmpty)
    }

    /// The crux of a value that was kept still carries the fallback, so on a
    /// case where the input comes out empty it gives the fallback.
    @Test func `its crux follows the emptiness onto another case`() throws {
        let program: [any Item] = instructions(.input(0)) + [StringItem("none"), instruction(.stringIfEmpty)]
        let inty = Self.run(program, input: StringItem("ab"))
        let result = try #require(inty.stacks[.string]!.first)
        #expect(result.pretty() == "\"ab\"")
        let crux = result.crux()
        #expect(stackString(Self.run(crux, input: StringItem("ab")), .string) == "[ \"ab\" ]")
        #expect(stackString(Self.run(crux, input: StringItem("")), .string) == "[ \"none\" ]")
    }

    // MARK: - In use

    /// Fizz Buzz with no code blocks. Each word is repeated once or not at all,
    /// by whether the input is a multiple; the number is the fallback for
    /// neither. `.intIsMultipleOf` leaves its ints, which nothing later reads.
    @Test(arguments: [(3, "Fizz"), (10, "Buzz"), (30, "FizzBuzz"), (7, "7")])
    func `fizz buzz as two repeats, a concat and a fallback`(_ number: Int, _ word: String) {
        let part: (String, Int) -> [any Item] = { text, divisor in
            [StringItem(text), instruction(.input(0)), IntItem(divisor)]
                + instructions(.intIsMultipleOf, .intFromBool, .stringRepeat)
        }
        let program = part("Fizz", 3) + part("Buzz", 5)
            + instructions(.stringConcat, .input(0), .stringFromInt, .stringIfEmpty)
        let inty = Self.run(program, input: IntItem(number))
        #expect(stackString(inty, .string) == "[ \"\(word)\" ]")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    // MARK: - The edges

    @Test func `short of an argument it waits, taking nothing`() {
        let inty = Self.run([StringItem(""), instruction(.stringIfEmpty)])
        #expect(stackString(inty, .string) == "[ \"\" ]")
        #expect((inty.stacks[.error]!.first as? ErrorItem)?.kind == .missingArgument)
    }

    @Test func `values do not depend on recording`() {
        let program: [any Item] = [StringItem(""), StringItem("b"), instruction(.stringIfEmpty),
                                   VecIntItem([1]), VecIntItem([2]), instruction(.vecIntIfEmpty),
                                   CodeItem([]), CodeItem([IntItem(1)]), instruction(.codeIfEmpty)]
        let on = Self.run(program)
        let off = Self.run(program, recording: false)
        for stack in PushStack.allCases where stack != .function {
            #expect(stackString(on, stack) == stackString(off, stack), "\(stack)")
        }
    }
}
