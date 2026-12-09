//
//  ArgumentPicksTests.swift
//  PlungeTests
//
//  Greedy picks of arguments (PlungeGP, 2026-12-09): the run mode, and the
//  program that does the same with `.xYank` inserted.
//

import Testing
@testable import Plunge

@Suite("Greedy picks of arguments")
struct ArgumentPicksTests {
    private func trace(_ program: [any Item], picks: ArgumentPicks? = nil) -> SourceTrace {
        var settings = InterpreterSettings()
        settings.argumentPicks = picks
        return SourceTrace(individual: Individual(id: "p", program: program),
                           trainingCase: TrainingCase(id: "c", inputs: [:]),
                           configuration: RunnerConfiguration(settings: settings))
    }

    /// `program` with `depth .xYank` (or `.xYankDup`) inserted before each picked
    /// position, as greedy growth writes a pick into a genome.
    private func written(_ program: [any Item], _ result: SourceTrace) -> [any Item] {
        let picks = Dictionary(result.steps.compactMap { step in
            step.picked.flatMap { pick in step.position.map { ($0, pick) } }
        }) { first, _ in first }
        return program.enumerated().flatMap { position, item -> [any Item] in
            guard let pick = picks[position], let yank = pick.yank else { return [item] }
            return [IntItem(pick.depth), instruction(yank), item]
        }
    }

    private func tops(_ result: SourceTrace) -> [String] {
        result.tops.map { "\($0.stack): \($0.item.value)" }
    }

    // 1 2 + 10 4 - 3 * -: at each subtraction and the multiplication, larger cruxes wait below the top.
    private let program: [any Item] = [IntItem(1), IntItem(2), instruction(.intAdd), IntItem(10), IntItem(4),
                                       instruction(.intSubtract), IntItem(3), instruction(.intMultiply),
                                       instruction(.intSubtract)]

    @Test("A pick brings up a crux at least the top's size, and the program written from the log does the same")
    func writtenProgramReproduces() {
        var picked = 0
        for seed in UInt64(0)..<40 {
            for copies in [false, true] {
                let greedy = trace(program, picks: ArgumentPicks(rate: 1, seed: seed, copies: copies))
                picked += greedy.steps.filter { $0.picked != nil }.count
                for step in greedy.steps {
                    guard let pick = step.picked else { continue }
                    #expect(pick.depth > 0 && pick.stack == .int && pick.copied == copies)
                }
                let rewritten = trace(written(program, greedy))
                #expect(rewritten.steps.allSatisfy { $0.picked == nil })
                #expect(tops(rewritten) == tops(greedy), "seed \(seed), copies \(copies)")
            }
        }
        #expect(picked > 0, "some step picked below the top")
        // The plain run differs from some greedy run.
        let plain = tops(trace(program))
        #expect((UInt64(0)..<40).contains { tops(trace(program, picks: ArgumentPicks(rate: 1, seed: $0))) != plain })
    }

    @Test("No pick is made without enough arguments, at rate 0, or for a smaller crux")
    func noPick() {
        // .intAdd with one int refuses; a pick there would change nothing that runs.
        let short = trace([IntItem(5), instruction(.intAdd)], picks: ArgumentPicks(rate: 1, seed: 1))
        #expect(short.steps.allSatisfy { $0.picked == nil })
        #expect(trace(program, picks: ArgumentPicks(rate: 0, seed: 1)).steps.allSatisfy { $0.picked == nil })
        // At the subtraction the top (1 2 +, size 3) is larger than the item below it (7, size 1): nothing to
        // pick there, whatever the seed. (At the addition all three are size 1, so a pick may happen there.)
        for seed in UInt64(0)..<20 {
            let larger = trace([IntItem(7), IntItem(1), IntItem(2), instruction(.intAdd), instruction(.intSubtract)],
                               picks: ArgumentPicks(rate: 1, seed: seed))
            #expect(larger.steps.filter { $0.position == 4 }.allSatisfy { $0.picked == nil }, "seed \(seed)")
        }
    }
}

extension ArgumentPicksTests {
    @Test("Picks limited to given steps are made there only, numbered as the trace numbers its steps")
    func givenSteps() {
        // Step 5 is the first subtraction, step 7 the multiplication, step 8 the last subtraction.
        var picked = 0
        for seed in UInt64(0)..<20 {
            let result = trace(program, picks: ArgumentPicks(rate: 1, seed: seed, steps: [7]))
            for (index, step) in result.steps.enumerated() {
                guard let pick = step.picked else { continue }
                picked += 1
                #expect(index == 7 && pick.step == 7 && pick.instruction == .intMultiply)
            }
        }
        // At the multiplication the top (3) is smaller than both items below it, so most seeds pick.
        #expect(picked > 0)
        #expect(trace(program, picks: ArgumentPicks(rate: 1, seed: 1, steps: [])).steps.allSatisfy { $0.picked == nil })
    }
}
