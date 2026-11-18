//
//  FinaleTests.swift
//  PlungeTests
//
//  The finale: leftover functions run as code once `.exec` empties (#68).
//

import Testing
@testable import Plunge

@Suite("Finale")
struct FinaleTests {

    private func interpreter(_ finale: Finale?, stepLimit: Int = 1_000,
                             stacks: [PushStack: [any Item]], program: [any Item] = []) -> Interpreter {
        let interpreter = Interpreter()
        interpreter.config.finale = finale
        interpreter.config.stepLimit = stepLimit
        interpreter.load(stacks: stacks, program: program)
        interpreter.run()
        return interpreter
    }

    private func ints(_ interpreter: Interpreter) -> [Int] {
        (interpreter.stacks[.int] ?? []).compactMap { ($0 as? IntItem)?.value }
    }

    @Test("Off by default: leftover functions stay where they are")
    func off() {
        let run = interpreter(nil, stacks: [.int: [IntItem(3), IntItem(4)],
                                            .function: [FunctionItem(bare: InstructionItem(.intAdd))]])
        #expect(ints(run) == [3, 4])
        #expect(run.stacks[.function]?.count == 1)
        #expect(run.finaleReport == nil)
    }

    @Test("Each function runs as code, top first, until .function is empty")
    func runsEach() {
        // .intAdd on top runs first (3 + 4), then .intMultiply (7 × 5).
        let run = interpreter(.functionsAsCode, stacks: [
            .int: [IntItem(3), IntItem(4), IntItem(5)],
            .function: [FunctionItem(bare: InstructionItem(.intAdd)),
                        FunctionItem(bare: InstructionItem(.intMultiply))]])
        #expect(ints(run) == [35])
        #expect(run.stacks[.function]?.isEmpty ?? false)
        #expect(run.finaleReport?.functionsRun == 2)
        #expect(run.finaleReport?.stop == .noFunctions)
    }

    @Test("It stops at the first function whose holes the stacks can't fill")
    func missingArgument() {
        // After 3 + 4 there is one int left, too few for .intMultiply's two holes.
        let run = interpreter(.functionsAsCode, stacks: [
            .int: [IntItem(3), IntItem(4)],
            .function: [FunctionItem(bare: InstructionItem(.intAdd)), FunctionItem(bare: InstructionItem(.intMultiply)),
                        FunctionItem(bare: InstructionItem(.intSubtract))]])
        #expect(ints(run) == [7])
        #expect(run.stacks[.function]?.count == 2)
        #expect(run.finaleReport?.functionsRun == 1)
        #expect(run.finaleReport?.stop == .missingArgument)
        #expect(run.finaleReport?.shortOn == [.int])
        #expect(run.finaleReport?.firstUnfilled != nil)
    }

    @Test("Skipping: a function the stacks can't fill is popped, and the next one runs")
    func skipping() {
        // .intMultiply can't be filled; .stringConcat (two strings) can, and runs.
        let run = interpreter(.skippingUnfilled, stacks: [
            .string: [StringItem("a"), StringItem("b")],
            .function: [FunctionItem(bare: InstructionItem(.intMultiply)),
                        FunctionItem(bare: InstructionItem(.stringConcat))]])
        #expect(run.finaleReport?.skipped == 1)
        #expect(run.finaleReport?.functionsRun == 1)
        #expect(run.finaleReport?.stop == .noFunctions)
        #expect(run.stacks[.string]?.count == 1)
    }

    @Test("Finale steps count against the step limit")
    func stepLimit() {
        let run = interpreter(.functionsAsCode, stepLimit: 3, stacks: [
            .int: [IntItem(3), IntItem(4)], .function: [FunctionItem(bare: InstructionItem(.intAdd))]])
        #expect(run.counter == 3)
        #expect(run.finaleReport?.stop == .stepLimit)
    }

    @Test("A run the step limit cut short has no finale")
    func cutShort() {
        let run = interpreter(.functionsAsCode, stepLimit: 1, stacks: [
            .int: [IntItem(3), IntItem(4)], .function: [FunctionItem(bare: InstructionItem(.intAdd))]],
            program: [IntItem(1), IntItem(2)])
        #expect(run.finaleReport == nil)
        #expect(run.stacks[.function]?.count == 1)
    }

    @Test("The Runner reports the finale, and the result's crux includes it")
    func runner() async {
        var settings = InterpreterSettings()
        settings.finale = .functionsAsCode
        settings.recordsProvenance = true
        // `.intAdd` starved becomes a bare function; then 3 and 4 remain for it.
        let program: [any Item] = [InstructionItem(.intAdd), IntItem(3), IntItem(4)]
        let results = await evaluate(request: EvaluationRequest(
            individuals: [Individual(id: "p", program: program)],
            trainingCases: [TrainingCase(id: "c")],
            pairings: [Pairing(individual: "p", trainingCase: "c")],
            configuration: RunnerConfiguration(settings: settings,
                                               recorders: [RecorderSpec("int", observing: .top(.int))])))
        let result = results.first
        let item: (any Item)? = {
            if case let .items(readings) = result?.traces["int"], let last = readings.last { return last?.item }
            return nil
        }()
        #expect(result?.finale?.functionsRun == 1)
        #expect(item?.value as? Int == 7)
    }
}
