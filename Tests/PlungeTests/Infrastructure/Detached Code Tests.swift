//
//  Detached Code Tests.swift
//  PlungeTests
//
//  Code with its constants written in (2026-12-25). A slot's token means
//  something only beside the constants it was written for; code moved into
//  another program carried its tokens with it, and the ones inside a function's
//  body were not rewritten by anything.
//

import Foundation
@testable import Plunge
import Testing

@Suite
struct DetachedCodeTests {

    /// `«fn (int) -> int: $0 .constant1 .intAdd»`: adds constant 1 to its argument.
    static let adder = FunctionItem(body: instructions(.constant(1), .intAdd),
                                    holes: [.init(stack: .int, positions: [0])], output: .int)

    /// The top of `stack` after running `program`.
    static func top(_ program: [any Item], constants: [PushInstruction: any Item],
                    on stack: PushStack = .int) -> (any Item)? {
        let inty = Interpreter.recordingProvenance()
        inty.load(inputs: [.input(0): IntItem(4)], constants: constants, program: program)
        inty.run(stepLimit: 1_000)
        return inty.stacks[stack]?.first
    }

    static func text(_ program: [any Item]) -> String { CodeItem(program).pretty() }

    @Test func `a slot's token is written as the value the slot holds`() {
        let detached = DetachedCode(instructions(.input(0), .constant(0), .intAdd),
                                    constants: [.constant(0): IntItem(10)])
        #expect(Self.text(detached.program) == "( .input0 10 .intAdd )")
        #expect(detached.isWhole)
        #expect((Self.top(detached.program, constants: [:]) as? IntItem)?.value == 14, "it needs no constants now")
    }

    @Test func `the value written has no history`() {
        var seven = IntItem(7)
        seven.call = instructions(.constant(3), .constant(4), .intAdd)
        let detached = DetachedCode(instructions(.constant(0)), constants: [.constant(0): seven])
        #expect(detached.program.first?.call.isEmpty == true)
    }

    @Test func `a token in a code block is written too`() {
        let program: [any Item] = [CodeItem(instructions(.constant(0)) + [CodeItem(instructions(.constant(1)))])]
        let detached = DetachedCode(program, constants: [.constant(0): IntItem(1), .constant(1): StringItem("two")])
        #expect(Self.text(detached.program) == "( ( 1 ( \"two\" ) ) )")
    }

    @Test func `a token in a function's body is written, and the function does what it did`() {
        let constants: [PushInstruction: any Item] = [.constant(0): Self.adder, .constant(1): IntItem(45)]
        let program: [any Item] = [instruction(.constant(0)), VecIntItem([1, 2]), instruction(.vecIntMap)]
        let before = Self.top(program, constants: constants, on: .vecInt) as? VecIntItem
        #expect(before?.value == [46, 47])

        let detached = DetachedCode(program, constants: constants)
        #expect(detached.isWhole)
        let function = detached.program.first?.exactly(FunctionItem.self)
        #expect(function?.pretty() == "«fn (int) -> int: $0 45 .intAdd»")
        #expect(function?.holes == Self.adder.holes, "a hole is a position, and nothing moved")
        // Beside other constants, where slot 1 holds something else, it still adds 45.
        let elsewhere = Self.top(detached.program, constants: [.constant(1): IntItem(-1)], on: .vecInt) as? VecIntItem
        #expect(elsewhere?.value == [46, 47])
        // The function as it was reads whatever slot 1 holds where it is put.
        let carried: [any Item] = [Self.adder, VecIntItem([1, 2]), instruction(.vecIntMap)]
        let wrong = Self.top(carried, constants: [.constant(1): IntItem(-1)], on: .vecInt) as? VecIntItem
        #expect(wrong?.value == [0, 1])
    }

    @Test func `a function written into the code is detached where it stands`() {
        let detached = DetachedCode([Self.adder], constants: [.constant(1): IntItem(45)])
        #expect(detached.program.first?.pretty() == "«fn (int) -> int: $0 45 .intAdd»")
    }

    @Test func `a detached function weighs what its new body weighs`() {
        let vector = VecIntItem([1, 2, 3, 4, 5])
        let holder = FunctionItem(body: instructions(.constant(1), .vecIntAddInt),
                                  holes: [.init(stack: .int, positions: [1])], output: .vecInt)
        let detached = DetachedCode([holder], constants: [.constant(1): vector])
        let function = detached.program.first?.exactly(FunctionItem.self)
        #expect(function?.weight == holder.weight - instruction(.constant(1)).weight + vector.weight)
    }

    @Test func `a slot nothing binds takes the value its token read when it was recorded`() {
        // A function derived in an earlier program, whose body's token still shows what it read.
        let body: [any Item] = [InstructionItem(.constant(203), read: IntItem(45)), instruction(.intAdd)]
        let function = FunctionItem(body: body, holes: [.init(stack: .int, positions: [0])], output: .int)
        #expect(function.pretty() == "«fn (int) -> int: $0 «.constant203 int: 45» .intAdd»")
        let detached = DetachedCode([function], constants: [:])
        #expect(detached.program.first?.pretty() == "«fn (int) -> int: $0 45 .intAdd»")
        #expect(detached.isWhole)
    }

    @Test func `the constants it stands beside come before what a token once read`() {
        let token = InstructionItem(.constant(0), read: IntItem(45))
        let detached = DetachedCode([token], constants: [.constant(0): IntItem(46)])
        #expect(Self.text(detached.program) == "( 46 )", "what the code does here, not what it did once")
    }

    @Test func `a slot with no value anywhere is left, and listed once`() {
        let detached = DetachedCode(instructions(.constant(7), .constant(7), .intAdd), constants: [:])
        #expect(Self.text(detached.program) == "( .constant7 .constant7 .intAdd )")
        #expect(detached.unbound == [.constant(7)])
        #expect(!detached.isWhole)
    }

    @Test func `a slot that binds a code block keeps its token`() {
        let detached = DetachedCode(instructions(.constant(0)),
                                    constants: [.constant(0): CodeItem(instructions(.intAdd))])
        #expect(Self.text(detached.program) == "( .constant0 )")
        #expect(detached.codeValued == 1)
        #expect(!detached.isWhole)
    }

    @Test func `a lookup by a computed slot is counted and left`() {
        let detached = DetachedCode(instructions(.input(0), .constantNth), constants: [.constant(0): IntItem(1)])
        #expect(Self.text(detached.program) == "( .input0 .constantNth )")
        #expect(detached.computedLookups == 1)
        #expect(!detached.isWhole)
    }

    @Test func `a function a slot holds is detached as it is written in`() {
        let constants: [PushInstruction: any Item] = [.constant(0): Self.adder, .constant(1): IntItem(45)]
        let detached = DetachedCode(instructions(.constant(0)), constants: constants)
        #expect(detached.program.first?.pretty() == "«fn (int) -> int: $0 45 .intAdd»")
        #expect(detached.isWhole)
    }

    @Test func `a function that names its own slot is written in once, and the name left`() {
        let selfNaming = FunctionItem(body: instructions(.constant(0), .functionCompose),
                                      holes: [.init(stack: .function, positions: [0])], output: .function)
        let detached = DetachedCode(instructions(.constant(0)), constants: [.constant(0): selfNaming])
        let function = detached.program.first?.exactly(FunctionItem.self)
        #expect(function?.value.first?.exactly(InstructionItem.self)?.value == .constant(0))
        #expect(detached.unbound == [.constant(0)])
    }

    @Test func `an input's token is left alone`() {
        let token = InstructionItem(.input(0), read: IntItem(4))
        let detached = DetachedCode([token, instruction(.intDup)], constants: [.constant(0): IntItem(1)])
        #expect(detached.program.first?.exactly(InstructionItem.self)?.value == .input(0))
        #expect(detached.isWhole)
    }

    @Test func `stand-ins are left as they are unless plain marks are asked for`() {
        let reading = StandInItem(standingInFor: IntItem(84), source: .errorStackDepth, reason: .observed)
        let inFunction = FunctionItem(body: [reading, instruction(.intAdd)],
                                      holes: [.init(stack: .int, positions: [0])], output: .int)
        let program: [any Item] = [reading, inFunction]
        let kept = DetachedCode(program, constants: [:])
        #expect(Self.text(kept.program)
                == "( «observed .errorStackDepth: 84» «fn (int) -> int: $0 «observed .errorStackDepth: 84» .intAdd» )")
        let plain = DetachedCode(program, constants: [:], plainMarks: true)
        #expect(Self.text(plain.program) == "( 84 «fn (int) -> int: $0 84 .intAdd» )")
    }

    @Test func `a slot that binds a stand-in gives the value it stands for, as a read of it does`() {
        let reading = StandInItem(standingInFor: IntItem(84), source: .errorStackDepth, reason: .observed)
        let detached = DetachedCode(instructions(.constant(0)), constants: [.constant(0): reading])
        #expect(Self.text(detached.program) == "( 84 )")
    }
}
