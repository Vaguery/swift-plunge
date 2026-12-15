//
//  IndexedInputs Tests.swift
//  PlungeTests
//
//  `k .inputNth` and `k .constantNth` (2026-12-15): an input or a constant by an
//  index from `.int`, clamped and never wrapped, as every index in the language
//  is (`Position`). The value is exactly what `.inputK` or `.constantK` gives,
//  its crux the same token.
//

@testable import Plunge
import Testing

@Suite
struct IndexedInputsTests {

    let inputs: [PushInstruction: any Item] = [.input(0): IntItem(5), .input(1): StringItem("b"),
                                                .input(2): IntItem(9)]
    let constants: [PushInstruction: any Item] = [.constant(0): DoubleItem(0.5), .constant(3): IntItem(33)]

    func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(inputs: inputs, constants: constants, program: program)
        inty.run()
        return inty
    }

    func errors(_ inty: Interpreter) -> [String] { inty.stacks[.error]!.compactMap { ($0 as? ErrorItem)?.value } }

    @Test func `an input by its index`() {
        let inty = run([IntItem(1), InstructionItem(.inputNth)])
        #expect(stackString(inty, .string) == "[ \"b\" ]")
        #expect(inty.stacks[.int]!.isEmpty, "the index was taken")
    }

    @Test func `an index outside the inputs is clamped to the first or the last`() {
        #expect(stackString(run([IntItem(42), InstructionItem(.inputNth)]), .int) == "[ 9 ]")
        #expect(stackString(run([IntItem(-3), InstructionItem(.inputNth)]), .int) == "[ 5 ]")
    }

    @Test func `its crux is the input's own token`() throws {
        let inty = run([IntItem(2), IntItem(5), InstructionItem(.intMultiply), InstructionItem(.inputNth)])
        let value = try #require(inty.stacks[.int]!.first)
        let direct = try #require(run([InstructionItem(.input(2))]).stacks[.int]!.first)
        #expect(CodeItem(value.crux()).pretty() == CodeItem(direct.crux()).pretty())
        #expect(value.crux().count == 1, "one token, the index gone")
    }

    @Test func `no inputs bound is refused, handing the index back`() {
        let inty = Interpreter.recordingProvenance()
        inty.load(program: [IntItem(1), InstructionItem(.inputNth)])
        inty.run()
        #expect(stackString(inty, .int) == "[ 1 ]")
        #expect(errors(inty).contains { $0.contains("binds no inputs") })
    }

    @Test func `a constant by its index, an unassigned slot refused as constantK refuses`() {
        #expect(stackString(run([IntItem(3), InstructionItem(.constantNth)]), .int) == "[ 33 ]")
        #expect(stackString(run([IntItem(-1), InstructionItem(.constantNth)]), .double) == "[ 0.5 ]")
        let unassigned = run([IntItem(2), InstructionItem(.constantNth)])
        #expect(errors(unassigned).contains { $0.contains("No constant assigned for constant2") })
        let beyond = run([IntItem(500), InstructionItem(.constantNth)])
        #expect(errors(beyond).contains { $0.contains("constant79") }, "clamped to the last listed slot")
    }

    @Test func `a constant's crux is its own token`() throws {
        let value = try #require(run([IntItem(3), InstructionItem(.constantNth)]).stacks[.int]!.first)
        let direct = try #require(run([InstructionItem(.constant(3))]).stacks[.int]!.first)
        #expect(CodeItem(value.crux()).pretty() == CodeItem(direct.crux()).pretty())
    }
}
