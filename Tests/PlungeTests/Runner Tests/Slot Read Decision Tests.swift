//
//  Slot Read Decision Tests.swift
//  Plunge
//
//  `.inputNth` and `.constantNth` in the decision log (2026-12-23, #141): an
//  input or a constant read by a computed slot is a selection, its options the
//  slots that hold a value.
//

import Testing
@testable import Plunge

@Suite
struct SlotReadDecisionTests {

    static func answer(_ result: CaseResult) -> String? { SelectionLogTests.answer(result) }

    /// A run of `program` with three more inputs beside the deciding one, and
    /// the constants given.
    static func runSlots(_ program: [any Item], input: Int, constants: [PushInstruction: any Item] = [:],
                         forcing: [Int: Int]? = nil) -> CaseResult {
        var settings = InterpreterSettings()
        settings.recordsProvenance = true
        settings.forcedChoices = forcing
        let inputs: [PushInstruction: any Item] = [.input(0): IntItem(input), .input(1): IntItem(100),
                                                   .input(2): IntItem(200), .input(4): IntItem(400)]
        return evaluateOne(individual: Individual(id: "p", program: program, constants: constants),
                           trainingCase: TrainingCase(id: "c", inputs: inputs),
                           configuration: RunnerConfiguration(settings: settings, recorders: [
                               RecorderSpec("decided", observing: .decisions),
                               RecorderSpec("answer", observing: .top(.int), keeping: .finalOnly)]))
    }

    static let readInput: [any Item] = [instruction(.input(0)), instruction(.inputNth)]

    @Test func `an input read by a computed slot logs the slots that hold a value, and the one it read`() throws {
        let result = Self.runSlots(Self.readInput, input: 2)
        #expect(Self.answer(result) == "200")
        let decision = try #require(DecisionLogTests.decisions(result).first)
        #expect(decision.instruction == .inputNth && decision.isSelection && decision.naming == .position)
        // Slot 3 holds nothing, so it is not an option.
        #expect(decision.options == [0, 1, 2, 4] && decision.chosen == 2)
        // The slot's history is in the log; the value's crux is `.input2` alone.
        #expect(CodeItem(decision.condition.item.crux()).pretty() == "( «.input0 int: 2» )")
    }

    @Test(arguments: [(-7, 0, "-7"), (4, 3, "400"), (99, 3, "400")])
    func `a slot past either end is clamped to the end slot`(input: Int, option: Int, read: String) throws {
        let result = Self.runSlots(Self.readInput, input: input)
        #expect(Self.answer(result) == read)
        #expect(try #require(DecisionLogTests.decisions(result).first).chosen == option)
    }

    @Test func `a slot that holds nothing refuses, and no choice is logged`() {
        let result = Self.runSlots(Self.readInput, input: 3)
        #expect(DecisionLogTests.decisions(result).isEmpty)
        #expect(Self.answer(result) == nil)
    }

    @Test func `a forced slot read reads another slot, and leaves nothing behind`() throws {
        // 7 sits under the slot. Forced to the option at index 1 (slot 1), the
        // read uses its slot up; the 7 below, not a slot at all, is untouched.
        let program: [any Item] = [IntItem(7)] + Self.readInput
        let forced = Self.runSlots(program, input: 2, forcing: [0: 1])
        #expect(Self.answer(forced) == "100")
        let decision = try #require(DecisionLogTests.decisions(forced).first)
        #expect(decision.flipped && decision.chosen == 1)
        #expect(CodeItem(decision.condition.item.crux()).pretty() == "( «.input0 int: 2» )")
        #expect(Self.answer(Self.runSlots(program + instructions(.intPop), input: 2, forcing: [0: 1])) == "7")
        // Forced to slot 1 with a 1 beneath: the 1 is not mistaken for the slot.
        let beneath: [any Item] = [IntItem(1)] + Self.readInput + instructions(.intPop)
        #expect(Self.answer(Self.runSlots(beneath, input: 2, forcing: [0: 1])) == "1")
    }

    @Test func `a constant read by a computed slot logs the slots assigned`() throws {
        let constants: [PushInstruction: any Item] = [.constant(3): IntItem(30), .constant(5): IntItem(50),
                                                      .constant(9): IntItem(90)]
        let program: [any Item] = [instruction(.input(0)), instruction(.constantNth)]
        let result = Self.runSlots(program, input: 5, constants: constants)
        #expect(Self.answer(result) == "50")
        let decision = try #require(DecisionLogTests.decisions(result).first)
        #expect(decision.instruction == .constantNth && decision.naming == .position)
        #expect(decision.options == [3, 5, 9] && decision.chosen == 1)
        #expect(Self.answer(Self.runSlots(program, input: 5, constants: constants, forcing: [0: 2])) == "90")
        // Slot 4 is listed but unassigned: it refuses, with nothing logged.
        #expect(DecisionLogTests.decisions(Self.runSlots(program, input: 4, constants: constants)).isEmpty)
    }

    @Test func `one slot to read is not a choice`() {
        let program: [any Item] = [instruction(.input(0)), instruction(.constantNth)]
        let result = Self.runSlots(program, input: 3, constants: [.constant(3): IntItem(30)])
        #expect(Self.answer(result) == "30")
        #expect(DecisionLogTests.decisions(result).isEmpty)
    }
}
