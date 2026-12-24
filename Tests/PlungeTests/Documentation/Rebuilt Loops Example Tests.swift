//
//  Rebuilt Loops Example Tests.swift
//  PlungeTests
//
//  The code in the DocC article *Forms of a Crux*, "Loops over data, rebuilt",
//  compiled and run through the public API. Keep the article and this file
//  identical.
//

import Plunge
import Testing

@Suite
struct RebuiltLoopsExampleTests {

    @Test func `crux forms: a loop over data, rebuilt`() async throws {
        // Inputs 0 to 7 are strings, input 8 the picks.
        let words = ["ant", "bee", "cat", "dog", "eel", "fox", "gnu", "hen"]
        let cases = [[5, 2, 5, 0], [1, 7], [3, 3, 3]].enumerated().map { index, picks in
            var inputs: [PushInstruction: any Item] = [.input(8): VecIntItem(picks)]
            for (slot, word) in words.enumerated() { inputs[.input(slot)] = StringItem(word) }
            return TrainingCase(id: "case \(index)", inputs: inputs)
        }
        let picking = Individual(id: "picking", program: [
            CodeItem([InstructionItem(.inputNth)]), InstructionItem(.input(8)), InstructionItem(.vecIntIterate),
            InstructionItem(.vecStringReadStack)
        ])

        var settings = InterpreterSettings()
        settings.recordsProvenance = true
        let runner = Runner(configuration: RunnerConfiguration(settings: settings, recorders: [
            RecorderSpec("answer", observing: .top(.vecString), keeping: .finalOnly),
            RecorderSpec("decided", observing: .decisions)
        ]))
        await runner.register(individuals: [picking])
        await runner.register(trainingCases: cases)
        let results = await runner.evaluate(pairings: cases.map {
            Pairing(individual: picking.id, trainingCase: $0.id)
        })

        var answers: [any Item] = []
        for result in results {
            guard case .items(let readings)? = result.traces["answer"], let top = readings.last ?? nil else { continue }
            answers.append(top.item)
        }
        try #require(answers.count == cases.count)
        guard case .decisions(let decisions)? = results[0].traces["decided"] else {
            Issue.record("no decision log")
            return
        }

        let checks: [CruxAnswer] = zip(cases, answers).map { given, answer in
            (given: (inputs: given.inputs, constants: [:]), answer: answer)
        }
        let rebuilt = try #require(answers[0].rebuildingLoops(counts: decisions, checking: checks))

        // Not in the article: the check that keeps it honest.
        #expect(rebuilt.isRebuilt && rebuilt.loops.count == 1)
        #expect(rebuilt.program.contains { ($0 as? InstructionItem)?.value == .codeDoCount })
        #expect(rebuilt.program.contains { ($0 as? InstructionItem)?.value == .vecIntLength })
    }
}
