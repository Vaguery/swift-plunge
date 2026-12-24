//
//  Refusal Recorder Tests.swift
//  PlungeTests
//
//  `.refusals` (2026-12-24): every error a run recorded that was not
//  starvation, with its step. Kept apart from the decision log, since a refusal
//  has no other way to go.
//

import Foundation
@testable import Plunge
import Testing

@Suite
struct RefusalRecorderTests {

    static func run(_ program: [any Item], input: Int = 0, settings: InterpreterSettings? = nil,
                    recorders: [RecorderSpec] = [RecorderSpec("refused", observing: .refusals),
                                                 RecorderSpec("decided", observing: .decisions)]) -> CaseResult {
        var settings = settings ?? InterpreterSettings()
        settings.recordsProvenance = true
        return evaluateOne(individual: Individual(id: "p", program: program, constants: [:]),
                           trainingCase: TrainingCase(id: "c", inputs: [.input(0): IntItem(input)]),
                           configuration: RunnerConfiguration(settings: settings, recorders: recorders))
    }

    static func refusals(_ result: CaseResult) -> [RecordedRefusal] {
        guard case .refusals(let log)? = result.traces["refused"] else { return [] }
        return log
    }

    /// `10 / x`, then one more.
    static let divide: [any Item] = [IntItem(10), instruction(.input(0)), instruction(.intQuot), IntItem(1),
                                     instruction(.intAdd)]

    @Test func `a refusal is recorded with its step, its kind and the instruction that refused`() throws {
        let refusal = try #require(Self.refusals(Self.run(Self.divide, input: 0)).first)
        #expect(refusal.kind == .divideByZero && refusal.instruction == .intQuot)
        // Step 3: the 10, the input's token, its value, then the division.
        #expect(refusal.step == 3)
    }

    @Test func `the error keeps its history: its crux reproduces the refusal from the input`() throws {
        let refusal = try #require(Self.refusals(Self.run(Self.divide, input: 0)).first)
        #expect(CodeItem(refusal.error.item.crux()).pretty() == "( 10 «.input0 int: 0» .intQuot )")
    }

    @Test func `a run that refuses nothing records nothing`() {
        #expect(Self.refusals(Self.run(Self.divide, input: 5)).isEmpty)
    }

    /// The `.intAdd` after the refused division is short an int. That is
    /// starvation, which follows from the refusal and is not one.
    @Test func `starvation is left out`() {
        let log = Self.refusals(Self.run(Self.divide, input: 0))
        #expect(log.map(\.kind) == [.divideByZero])
        #expect(Self.refusals(Self.run([instruction(.intAdd), instruction(.stringLength)])).isEmpty)
    }

    @Test func `a lookup that found nothing, and a conversion with no answer, are refusals`() {
        let program: [any Item] = [StringItem("jam"), CharItem("z"), instruction(.stringIndexOf),
                                   StringItem("abc"), instruction(.intFromString)]
        #expect(Self.refusals(Self.run(program)).map(\.kind) == [.notFound, .conversion])
    }

    @Test func `an error the interpreter raised on its own account has no instruction`() throws {
        var settings = InterpreterSettings()
        settings.maxStringLength = 4
        let refusal = try #require(Self.refusals(Self.run([StringItem("toolong")], settings: settings)).first)
        #expect(refusal.kind == .sizeRefusal && refusal.instruction == nil)
    }

    /// The reason for a recorder of its own: flips and forcing name decisions by
    /// their place, and a refusal must not take one.
    @Test func `the decision log and its places are the same with or without it`() {
        let program: [any Item] = Self.divide + DecisionLogTests.sizing
        let with = DecisionLogTests.decisions(Self.run(program, input: 0))
        let without = DecisionLogTests.decisions(Self.run(program, input: 0, recorders: [
            RecorderSpec("decided", observing: .decisions)]))
        #expect(with == without && with.count == 1)
        #expect(Self.refusals(Self.run(program, input: 0)).count == 1)
    }

    @Test func `without the recorder no log is kept`() {
        let result = Self.run(Self.divide, input: 0, recorders: [RecorderSpec("decided", observing: .decisions)])
        #expect(result.traces["refused"] == nil)
    }

    @Test func `the log stops at the limit on logged decisions`() {
        var settings = InterpreterSettings()
        settings.maxLoggedDecisions = 3
        let many = [any Item](repeating: CodeItem([IntItem(1), IntItem(0), instruction(.intQuot)]), count: 1)
            + [IntItem(10), instruction(.codeDoTimes)]
        #expect(Self.refusals(Self.run(many, settings: settings)).count == 3)
    }

    @Test func `a trace of refusals survives encoding, values only`() throws {
        let trace = RecordedTrace.refusals(Self.refusals(Self.run(Self.divide, input: 0)))
        let decoded = try JSONDecoder().decode(RecordedTrace.self, from: JSONEncoder().encode(trace))
        guard case .refusals(let log) = decoded else {
            Issue.record("not a refusals trace")
            return
        }
        #expect(log.map(\.step) == [3] && log.map(\.kind) == [.divideByZero])
    }
}
