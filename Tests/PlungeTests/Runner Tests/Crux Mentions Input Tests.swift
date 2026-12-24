//
//  Crux Mentions Input Tests.swift
//  PlungeTests
//
//  The worker summarizes input-blindness at evaluation time — walking the final
//  result item's crux for the configured input tokens — so a caller can score it
//  from `CaseResult.cruxMentionsInput` without holding the trace or walking a crux
//  itself. Covers the walk (relocated from the app's own `mentionsInput` test) and
//  the end-to-end reporting through `evaluate`.
//

@testable import Plunge
import Testing

@Suite
struct CruxMentionsInputTests {

    // MARK: - The walk (relocated from PlungeGP's SearchEngine.mentionsInput test)

    @Test func `crux walk finds an input at a leaf, buried in a code block, or nowhere`() {
        let tokens: Set<PushInstruction> = [.input(0), .input(1)]
        // Direct leaf.
        let direct = DoubleItem(3, call: [DoubleItem(1), instruction(.input(0)), instruction(.doubleAdd)])
        #expect(cruxMentions(direct, anyOf: tokens))
        // Buried inside a CodeItem leaf.
        let buried = DoubleItem(3, call: [CodeItem(instructions(.input(1))), instruction(.doubleAdd)])
        #expect(cruxMentions(buried, anyOf: tokens))
        // No inputs anywhere.
        let blind = DoubleItem(3, call: [DoubleItem(1), DoubleItem(2), instruction(.doubleAdd)])
        #expect(!cruxMentions(blind, anyOf: tokens))
    }

    /// A read by a computed slot may read any slot, so it mentions every token
    /// of its kind that is asked about. Until 2026-12-24 it mentioned none, and
    /// the body of a function was not looked into.
    @Test func `a read by a computed slot mentions every input, or every constant`() {
        let inputs: Set<PushInstruction> = [.input(0), .input(1)]
        let constants: Set<PushInstruction> = [.constant(4)]
        // A map whose body looks an input up, over a literal vector: no `.inputK`
        // token anywhere in the crux.
        let mapped = VecStringItem(["a"], call: [VecIntItem([0]), CodeItem(instructions(.inputNth)),
                                                 instruction(.vecIntMapDo)])
        #expect(cruxMentions(mapped, anyOf: inputs))
        #expect(!cruxMentions(mapped, anyOf: constants), "it reads no constant")
        let looked = IntItem(3, call: [IntItem(4), instruction(.constantNth)])
        #expect(cruxMentions(looked, anyOf: constants))
        #expect(!cruxMentions(looked, anyOf: inputs))
        // Inside a function's body.
        let function = FunctionItem(body: instructions(.inputNth), holes: [], output: .int)
        let applied = IntItem(3, call: [function, instruction(.functionApply)])
        #expect(cruxMentions(applied, anyOf: inputs))
    }

    // MARK: - End-to-end reporting through the worker

    private func config(cruxInputTokens: Set<PushInstruction>) -> RunnerConfiguration {
        RunnerConfiguration(
            recorders: [RecorderSpec("result", observing: .top(.int), keeping: .finalOnly)],
            cruxInputTokens: cruxInputTokens
        )
    }

    @Test func `reports true when the result derives from an input`() async {
        let runner = Runner(configuration: config(cruxInputTokens: [.input(0)]))
        // input0 + constant0 → the top item's crux references .input0
        let individual = Individual(
            id: "add", program: instructions(.input(0), .constant(0), .intAdd),
            constants: [.constant(0): IntItem(10)]
        )
        await runner.register(individuals: [individual])
        await runner.register(trainingCases: [TrainingCase(id: "c1", inputs: [.input(0): IntItem(5)])])

        let results = await runner.evaluate(pairings: [Pairing(individual: "add", trainingCase: "c1")])
        #expect(results[0].cruxMentionsInput["result"] == true)
    }

    @Test func `reports false for a constant program that ignores its input`() async {
        let runner = Runner(configuration: config(cruxInputTokens: [.input(0)]))
        let individual = Individual(id: "const", program: instructions(.constant(0)),
                                    constants: [.constant(0): IntItem(42)])
        await runner.register(individuals: [individual])
        await runner.register(trainingCases: [TrainingCase(id: "c1", inputs: [.input(0): IntItem(5)])])

        let results = await runner.evaluate(pairings: [Pairing(individual: "const", trainingCase: "c1")])
        #expect(results[0].cruxMentionsInput["result"] == false)
    }

    @Test func `stays empty — no crux walked — when no tokens are requested`() async {
        let runner = Runner(configuration: config(cruxInputTokens: []))
        let individual = Individual(
            id: "add", program: instructions(.input(0), .constant(0), .intAdd),
            constants: [.constant(0): IntItem(10)]
        )
        await runner.register(individuals: [individual])
        await runner.register(trainingCases: [TrainingCase(id: "c1", inputs: [.input(0): IntItem(5)])])

        let results = await runner.evaluate(pairings: [Pairing(individual: "add", trainingCase: "c1")])
        #expect(results[0].cruxMentionsInput.isEmpty)
    }
}
