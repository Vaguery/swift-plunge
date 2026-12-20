//
//  Crux Fuzz Cases.swift
//  PlungeTests
//
//  Writing a failing crux fuzz case to disk, and deciding whether an elided
//  history had to be elided, kept apart from the fuzz itself.
//

import Foundation
import Testing
@testable import Plunge

extension CruxFuzzTests {
    /// A failing case as a replayable request in `$TMPDIR/push-crux-fuzz`.
    static func save(_ caseId: String, _ program: [any Item], _ inputs: [PushInstruction: any Item],
                     _ constants: [PushInstruction: any Item], _ settings: InterpreterSettings) -> URL {
        let dir = FileManager.default.temporaryDirectory.appending(path: "push-crux-fuzz")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let request = EvaluationRequest(
            individuals: [Individual(id: caseId, program: program, constants: constants)],
            trainingCases: [TrainingCase(id: caseId, inputs: inputs)],
            pairings: [Pairing(individual: caseId, trainingCase: caseId)],
            configuration: RunnerConfiguration(settings: settings)
        )
        let url = dir.appending(path: "\(caseId).json")
        try? JSONEncoder().encode(request).write(to: url)
        return url
    }

    /// How many times the history budget the second run of `needlessElisions` gets.
    static let roomyBudget = 200

    /// The elided histories `ran` left that did not have to be elided, described;
    /// empty when every one was forced.
    ///
    /// **An elision is honest when the history really is longer than the budget.**
    /// `Interpreter.push` drops a history only as a last resort: once its crux,
    /// with every shared node written once (`CruxSharing`) and a loop's chain
    /// folded (`CruxCompression.folded`), is still longer than `maxCallWeight`.
    /// A vector collected from a hundred comparisons of vectors collected the
    /// same way has such a history, truthfully. What must never happen is an
    /// elision of a history that would have fit.
    ///
    /// So the program is run again with `roomyBudget` times the weight budget.
    /// Elision changes no value, so the two runs leave the same items, and each
    /// item that carried an elided history the first time is looked at in the
    /// second:
    ///
    ///  - still elided there: it was not the weight budget that dropped it (the
    ///    depth budget did, or a rule failed), which is reported;
    ///  - whole, and no longer than the first run's budget: it would have fit,
    ///    which is reported;
    ///  - whole and longer than the budget: forced, and passed over.
    ///
    /// An item made from an elided one carries its stand-in, and counts with it:
    /// its whole history contains the other's, so it is at least as long.
    static func needlessElisions(
        in ran: Interpreter,
        program: [any Item],
        inputs: [PushInstruction: any Item],
        constants: [PushInstruction: any Item],
        settings: InterpreterSettings
    ) -> [String] {
        func isElided(_ crux: [any Item]) -> Bool {
            crux.contains { $0.exactly(StandInItem.self)?.reason == .elided }
        }
        var wide = settings
        wide.maxCallWeight = settings.maxCallWeight.multipliedReportingOverflow(by: roomyBudget).partialValue
        let roomy = Interpreter.recordingProvenance()
        roomy.config = wide
        roomy.load(inputs: inputs, constants: constants, program: program)
        roomy.run(stepLimit: settings.stepLimit)

        var needless: [String] = []
        for stack in CruxCompleteness.resultStacks {
            let tight = ran.stacks[stack]!, whole = roomy.stacks[stack]!
            guard tight.count == whole.count else {
                needless.append(".\(stack) holds \(tight.count) items, and \(whole.count) under the larger budget")
                continue
            }
            for (item, twin) in zip(tight, whole) where !item.call.isEmpty && isElided(item.crux()) {
                guard item.pretty() == twin.pretty() else {
                    needless.append(".\(stack) \(item.pretty()) is \(twin.pretty()) under the larger budget")
                    continue
                }
                let crux = twin.crux()
                if isElided(crux) {
                    needless.append(".\(stack) \(item.pretty()) is elided under \(roomyBudget) times the budget too")
                } else if crux.count <= settings.maxCallWeight {
                    needless.append(".\(stack) \(item.pretty()) was elided, and its crux is \(crux.count) items")
                }
            }
        }
        return needless
    }

    /// The finding for a case whose run left needless elisions, saved to disk as
    /// a failing case is; nil when every elision was forced.
    static func needlessFinding(
        _ caseId: String,
        _ ran: Interpreter,
        _ program: [any Item],
        _ bound: (inputs: [PushInstruction: any Item], constants: [PushInstruction: any Item]),
        _ settings: InterpreterSettings
    ) -> String? {
        let unforced = needlessElisions(in: ran, program: program, inputs: bound.inputs,
                                        constants: bound.constants, settings: settings)
        guard !unforced.isEmpty else { return nil }
        let url = save(caseId, program, bound.inputs, bound.constants, settings)
        return "\(caseId): \(unforced.count) needless → \(url.path)\n  "
            + unforced.prefix(5).joined(separator: "\n  ")
    }

    /// The fuzz's verdicts on one case's tally.
    func expectComplete(_ tally: CruxCompleteness, findings: [String], needless: [String]) {
        #expect(findings.isEmpty, "\(findings.count) random programs left items whose crux does not reproduce them")
        // No item with no history may come out of a container that has one: it
        // records its address instead (the containment law, `Containment`).
        // Before that law, the contents of bound blocks were 15–17% of
        // value-stack items, and blocks the structural code edits rebuild along
        // their path left a few with no trace at all.
        #expect(tally.count(.boundContents) == 0,
                "contents of bound values taken out bare: \(tally.examples[.boundContents] ?? [])")
        // No history may be elided that would have fit: a shared one is written
        // with each shared node once (`CruxSharing`), a loop's chain is folded
        // (`CruxCompression.folded`). Before them, 0.2% and 1.3% of value-stack
        // items under the loop-heavy and container-heavy mixes carried one, and
        // from then until 2026-12-19 this asserted that none did at all.
        //
        // That was luck of the draw, not a law. A history that is honestly longer
        // than `maxCallWeight` is still elided, as the last resort it is meant to
        // be, and once the language changed and every program was drawn anew, one
        // of the 800 loop-heavy ones built 153 of them: vectors collected from a
        // hundred comparisons of vectors collected the same way, with cruxes of
        // 10,066 to 31,118 items against a budget of 10,000. So each program that
        // leaves an elided history is run again with 200 times the budget
        // (`needlessElisions`), and an elision is a failure unless the whole
        // history, seen there, is longer than the budget it was run under. How
        // many were elided is in the report.
        //
        // Not under the shallow budget, where a history deeper than 50 that is
        // not one loop's chain is still elided (0.3% of items when added).
        // (Whether a shallow group folds at all depends on whether its random
        // programs build a long loop chain: as few as 9 folds in a group, and
        // none in one once the language reached 1,067 instructions, 2026-11-12.
        // The count is in the report; folding under a shallow budget is pinned
        // deterministically by `Loop Folding Tests`.)
        #expect(needless.isEmpty,
                "\(needless.count) random programs left a history elided that would have fit its budget")
        #expect(tally.count(.unmarked) == 0,
                "items with no history that the program never contained: \(tally.examples[.unmarked] ?? [])")
    }

    /// A history that is not one loop's chain: every level differs.
    static let ladder: [any Item] = [IntItem(1)] + (2...12).flatMap { step -> [any Item] in
        [IntItem(step), instruction(step.isMultiple(of: 2) ? .intAdd : .intMultiply)]
    }

    static func climbed(_ settings: InterpreterSettings) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.config = settings
        inty.load(program: ladder)
        inty.run(stepLimit: settings.stepLimit)
        return inty
    }

    @Test func `an elision the weight budget forced is not reported`() throws {
        var settings = InterpreterSettings.recordingProvenance
        settings.maxCallWeight = 9
        let inty = Self.climbed(settings)
        let top = try #require(inty.stacks[.int]!.first)
        #expect(top.crux().contains { $0.exactly(StandInItem.self)?.reason == .elided })
        #expect(Self.needlessElisions(in: inty, program: Self.ladder, inputs: [:], constants: [:],
                                      settings: settings).isEmpty)
    }

    @Test func `an elision the weight budget did not force is reported`() throws {
        // Dropped for its depth, which a larger weight budget does nothing about.
        var settings = InterpreterSettings.recordingProvenance
        settings.maxCallDepth = 4
        let inty = Self.climbed(settings)
        let top = try #require(inty.stacks[.int]!.first)
        #expect(top.crux().contains { $0.exactly(StandInItem.self)?.reason == .elided })
        let needless = Self.needlessElisions(in: inty, program: Self.ladder, inputs: [:], constants: [:],
                                             settings: settings)
        #expect(needless.count == 1)
        #expect(needless.first?.contains("times the budget too") == true)
    }

    @Test func `a run with nothing elided has nothing to report`() {
        let settings = InterpreterSettings.recordingProvenance
        let inty = Self.climbed(settings)
        #expect(Self.needlessElisions(in: inty, program: Self.ladder, inputs: [:], constants: [:],
                                      settings: settings).isEmpty)
    }
}
