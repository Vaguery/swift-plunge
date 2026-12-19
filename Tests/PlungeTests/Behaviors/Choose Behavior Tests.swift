//
//  Choose Behavior Tests.swift
//  PlungeTests
//
//  `x y b .xChoose`, for every stack but `.exec`: a conditional with no code
//  blocks, whose result records both values and the bool.
//

@testable import Plunge
import Testing

@Suite
struct ChooseBehaviorTests {

    static func run(_ program: [any Item], input: (any Item)? = nil, recording: Bool = true) -> Interpreter {
        let inty = recording ? Interpreter.recordingProvenance() : Interpreter()
        inty.load(inputs: input.map { [.input(0): $0] } ?? [:], constants: [:], program: program)
        inty.run(stepLimit: 10_000)
        return inty
    }

    /// Two different items for each stack with a `Choose`.
    static let samples: [PushStack: [any Item]] = [
        .bool: [BoolItem(true), BoolItem(false)],
        .int: [IntItem(10), IntItem(20)],
        .double: [DoubleItem(1.5), DoubleItem(2.5)],
        .char: [CharItem("a"), CharItem("b")],
        .string: [StringItem("ab"), StringItem("cd")],
        .code: [CodeItem([IntItem(1)]), CodeItem([IntItem(2), instruction(.intInc)])],
        .vecInt: [VecIntItem([1]), VecIntItem([2, 3])],
        .vecBool: [VecBoolItem([true]), VecBoolItem([false, false])],
        .vecDouble: [VecDoubleItem([1.5]), VecDoubleItem([])],
        .vecString: [VecStringItem(["a"]), VecStringItem(["b", "c"])],
        .iterator: [IteratorItem(kind: .counting(stride: 1), origin: IntItem(0), destination: IntItem(3),
                                 body: nil, emits: true),
                    IteratorItem(kind: .counting(stride: 1), origin: IntItem(0), destination: IntItem(5),
                                 body: nil, emits: true)],
        .binding: [BindingItem(key: 1, bound: IntItem(3)), BindingItem(key: 2, bound: IntItem(4))],
        .function: [FunctionItem(bare: instruction(.intAdd)), FunctionItem(bare: instruction(.intInc))]
    ]

    @Test func `every stack but exec has one`() {
        #expect(Interpreter.chooseStacks.count == 13)
        #expect(!Interpreter.chooseStacks.contains(.exec))
        #expect(Set(Self.samples.keys) == Set(Interpreter.chooseStacks))
        #expect(Interpreter.chooseBehaviors.count == 13)
    }

    // MARK: - The choice

    @Test func `true picks the first-written, false the second`() {
        let first = Self.run([IntItem(10), IntItem(20), BoolItem(true), instruction(.intChoose)])
        #expect(stackString(first, .int) == "[ 10 ]")
        #expect(stackString(first, .bool) == "[ ]", "the bool is taken, as execIf takes its own")
        let second = Self.run([IntItem(10), IntItem(20), BoolItem(false), instruction(.intChoose)])
        #expect(stackString(second, .int) == "[ 20 ]", "and both ints")
    }

    @Test func `on bool the top one chooses`() {
        // x = false, y = true, and the top bool decides.
        let first = Self.run([BoolItem(false), BoolItem(true), BoolItem(true), instruction(.boolChoose)])
        #expect(stackString(first, .bool) == "[ false ]")
        let second = Self.run([BoolItem(false), BoolItem(true), BoolItem(false), instruction(.boolChoose)])
        #expect(stackString(second, .bool) == "[ true ]")
    }

    @Test(arguments: Interpreter.chooseStacks, [true, false])
    func `each chooses between two of its own`(_ stack: PushStack, _ test: Bool) throws {
        let pair = try #require(Self.samples[stack])
        let label = Interpreter.chooseInstruction(on: stack)
        let inty = Self.run([pair[0], pair[1], BoolItem(test), InstructionItem(label)])
        let left = inty.stacks[stack]!
        #expect(left.count == 1)
        #expect(left.first?.pretty() == pair[test ? 0 : 1].pretty())
        #expect(inty.stacks[.error]!.isEmpty)
    }

    // MARK: - What it records

    /// The crux carries both values and the bool, and replays to the value.
    @Test(arguments: Interpreter.chooseStacks, [true, false])
    func `the result records all three and replays`(_ stack: PushStack, _ test: Bool) throws {
        let pair = try #require(Self.samples[stack])
        let label = Interpreter.chooseInstruction(on: stack)
        let inty = Self.run([pair[0], pair[1], BoolItem(test), InstructionItem(label)])
        let result = try #require(inty.stacks[stack]!.first)
        let crux = result.crux()
        #expect(crux.contains { $0.exactly(InstructionItem.self)?.value == label }, "\(CodeItem(crux).pretty())")
        let fresh = Self.run(crux)
        #expect(fresh.stacks[stack]!.map { $0.pretty() } == [result.pretty()], "\(CodeItem(crux).pretty())")
        #expect(fresh.stacks[.error]!.isEmpty)
    }

    /// What the conditionals over code cannot do: the crux of a value chosen by
    /// a test that reads an input gives the other value when the input does.
    @Test func `its crux follows the test onto another case`() throws {
        let program: [any Item] = [IntItem(10), IntItem(20)] + instructions(.input(0), .intChoose)
        let inty = Self.run(program, input: BoolItem(true))
        let result = try #require(inty.stacks[.int]!.first)
        #expect(result.pretty() == "10")
        #expect(result.cruxDependence.contains(.input))
        let crux = result.crux()
        #expect(stackString(Self.run(crux, input: BoolItem(true)), .int) == "[ 10 ]")
        #expect(stackString(Self.run(crux, input: BoolItem(false)), .int) == "[ 20 ]")
    }

    /// A function derived from a code block keeps the whole conditional: both
    /// values, and the test on its hole.
    @Test func `a function derived through it keeps both alternatives`() {
        // (bool) -> int: -1 where the bool holds, 1 where it does not.
        let derived: [any Item] = [CodeItem([IntItem(1), IntItem(-1)] + instructions(.boolNot, .intChoose)),
                                   instruction(.codePushAllFunctions)]
        let inty = Self.run(derived + [VecBoolItem([true, false, true]), instruction(.vecBoolMap)])
        #expect(stackString(inty, .vecInt) == "[ [-1, 1, -1] ]", "\(stackString(inty, .function))")
    }

    // MARK: - The edges

    @Test func `short of an argument it waits, taking nothing`() {
        let inty = Self.run([IntItem(10), BoolItem(true), instruction(.intChoose)])
        #expect(stackString(inty, .int) == "[ 10 ]")
        #expect(stackString(inty, .bool) == "[ true ]")
        #expect((inty.stacks[.error]!.first as? ErrorItem)?.kind == .missingArgument)
    }

    @Test func `values do not depend on recording`() {
        let program: [any Item] = [IntItem(10), IntItem(20), BoolItem(false), instruction(.intChoose),
                                   StringItem("a"), StringItem("b"), BoolItem(true), instruction(.stringChoose),
                                   VecIntItem([1]), VecIntItem([2]), BoolItem(false), instruction(.vecIntChoose)]
        let on = Self.run(program)
        let off = Self.run(program, recording: false)
        for stack in PushStack.allCases where stack != .function {
            #expect(stackString(on, stack) == stackString(off, stack), "\(stack)")
        }
    }
}
