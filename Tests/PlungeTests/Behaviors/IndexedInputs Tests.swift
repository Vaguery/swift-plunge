//
//  IndexedInputs Tests.swift
//  PlungeTests
//
//  `k .inputNth` and `k .constantNth` (2026-12-15): an input or a constant by an
//  index from `.int`, clamped and never wrapped, as every index in the language
//  is (`Position`). The value is exactly what `.inputK` or `.constantK` gives.
//
//  Its crux (2026-12-24): the slot's own token when the index is the same on
//  every case, and the lookup itself, `k .inputNth`, when the index reads an
//  input or the run's state. Until then it was always the slot's token.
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

    /// Unchanged by the ruling of 2026-12-24: this index is made from literals,
    /// so it names the same slot on every case.
    @Test func `with an index from literals, its crux is the input's own token`() throws {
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

    @Test func `with a literal index, a constant's crux is its own token`() throws {
        let value = try #require(run([IntItem(3), InstructionItem(.constantNth)]).stacks[.int]!.first)
        let direct = try #require(run([InstructionItem(.constant(3))]).stacks[.int]!.first)
        #expect(CodeItem(value.crux()).pretty() == CodeItem(direct.crux()).pretty())
    }

    // MARK: - An index that reads an input: the lookup stays in the crux

    /// The program `x - 4`, then the input that names. With input 0 = 5 it reads
    /// input 1.
    static let byInput: [any Item] = [InstructionItem(.input(0)), IntItem(4), InstructionItem(.intSubtract),
                                      InstructionItem(.inputNth)]

    @Test func `with an index that reads an input, its crux is the lookup`() throws {
        let value = try #require(run(Self.byInput).stacks[.string]!.first)
        #expect(value.pretty() == "\"b\"")
        #expect(CodeItem(value.crux()).pretty() == "( «.input0 int: 5» 4 .intSubtract «.inputNth str: \"b\"» )")
        #expect(value.cruxDependence == [.input], "an input read, not a read of the run's state")
    }

    /// What the change is for. Before it the crux was `( .input1 )`, which on a
    /// case where input 0 is 6 gives "b" again; the program gives 9.
    @Test func `that crux is right on a case where the index names another slot`() throws {
        let crux = try #require(run(Self.byInput).stacks[.string]!.first).crux()
        var other = inputs
        other[.input(0)] = IntItem(6)
        func top(_ program: [any Item]) -> String? {
            let inty = Interpreter.recordingProvenance()
            inty.load(inputs: other, constants: constants, program: program)
            inty.run()
            return inty.stacks[.int]!.first?.pretty()
        }
        #expect(top(Self.byInput) == "9")
        #expect(top(crux) == top(Self.byInput))
    }

    @Test func `an index that reads the run's state keeps the lookup too`() throws {
        let inty = run([StringItem("x"), InstructionItem(.stringStackDepth), InstructionItem(.inputNth)])
        let value = try #require(inty.stacks[.string]!.first)
        #expect(value.pretty() == "\"b\"")
        #expect(CodeItem(value.crux()).pretty() == "( «observed .stringStackDepth: 1» «.inputNth str: \"b\"» )")
    }

    @Test func `a constant read by an index that reads an input keeps the lookup`() throws {
        // Input 2 is 9; 9 - 6 names constant 3.
        let program: [any Item] = [InstructionItem(.input(2)), IntItem(6), InstructionItem(.intSubtract),
                                   InstructionItem(.constantNth)]
        let value = try #require(run(program).stacks[.int]!.first)
        #expect(CodeItem(value.crux()).pretty() == "( «.input2 int: 9» 6 .intSubtract «.constantNth int: 33» )")
        #expect(value.cruxDependence == [.input, .constant])
    }

    @Test func `a refused read by an index that reads an input keeps the lookup in the error's crux`() throws {
        // Input 0 is 5; 5 - 3 names constant 2, which is unassigned.
        let inty = run([InstructionItem(.input(0)), IntItem(3), InstructionItem(.intSubtract),
                        InstructionItem(.constantNth)])
        let error = try #require(inty.stacks[.error]!.first)
        #expect(CodeItem(error.crux()).pretty() == "( «.input0 int: 5» 3 .intSubtract .constantNth )")
    }

    /// The four tokens the maintainer's example turns on: the input the second
    /// pick names.
    @Test func `the input a vector's element names`() throws {
        let picks: [PushInstruction: any Item] = [.input(0): StringItem("ant"), .input(1): StringItem("bee"),
                                                  .input(2): StringItem("cat"), .input(8): VecIntItem([0, 2, 1])]
        let inty = Interpreter.recordingProvenance()
        inty.load(inputs: picks, program: [InstructionItem(.input(8)), IntItem(1), InstructionItem(.vecIntNth),
                                           InstructionItem(.inputNth)])
        inty.run()
        let value = try #require(inty.stacks[.string]!.first)
        #expect(CodeItem(value.crux()).pretty()
                == "( «.input8 vecInt: [0, 2, 1]» 1 .vecIntNth «.inputNth str: \"cat\"» )")
    }

    /// A loop over the picks. Its crux is still one case's passes written out,
    /// with that case's count, so it is wrong for picks of another length. But
    /// each pass now reads the picks and looks its input up, so the crux is right
    /// for any other picks of the same length. Before 2026-12-24 it named the
    /// four inputs this case happened to pick.
    @Test func `a loop of lookups has a crux that is right for other picks of the same length`() throws {
        var pile: [PushInstruction: any Item] = [:]
        for (slot, word) in ["ant", "bee", "cat", "dog", "eel", "fox", "gnu", "hen"].enumerated() {
            pile[.input(slot)] = StringItem(word)
        }
        let program: [any Item] = [CodeItem([InstructionItem(.inputNth)]), InstructionItem(.input(8)),
                                   InstructionItem(.vecIntIterate), InstructionItem(.vecStringReadStack)]
        func answer(_ items: [any Item], picks: [Int]) -> (any Item)? {
            var inputs = pile
            inputs[.input(8)] = VecIntItem(picks)
            let inty = Interpreter.recordingProvenance()
            inty.load(inputs: inputs, program: items)
            inty.run(stepLimit: 3_000)
            return inty.stacks[.vecString]!.first
        }
        let made = try #require(answer(program, picks: [5, 2, 5, 0]))
        #expect(made.pretty() == "[\"fox\", \"cat\", \"fox\", \"ant\"]")
        let crux = made.crux()
        #expect(crux.count { $0.exactly(InstructionItem.self)?.value == .inputNth } == 4)
        #expect(answer(crux, picks: [1, 7, 3, 3])?.pretty() == "[\"bee\", \"hen\", \"dog\", \"dog\"]")
        #expect(answer(crux, picks: [1, 7])?.pretty() != answer(program, picks: [1, 7])?.pretty(),
                "still wrong for another length: the count is this case's")
    }
}
