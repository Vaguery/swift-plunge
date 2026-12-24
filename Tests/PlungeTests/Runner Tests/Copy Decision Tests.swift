//
//  Copy Decision Tests.swift
//  PlungeTests
//
//  `DupItems` and `DupTimes` in the decision log (2026-12-24). Each takes an
//  int and copies by it, and each was among the logged picks by depth or count
//  in name only: a step that starts a loop, as theirs does, was not logged.
//  Found by the parting probe, where they parted runs with no decision to show.
//

@testable import Plunge
import Testing

@Suite
struct CopyDecisionTests {

    static func run(_ program: [any Item], input: Int, forcing: [Int: Int]? = nil) -> CaseResult {
        SelectionLogTests.run(program, input: input, forcing: forcing)
    }

    /// The whole `.int` stack at the end, top first.
    static func ints(_ program: [any Item], input: Int, forcing: [Int: Int]? = nil) -> [Int] {
        var settings = InterpreterSettings()
        settings.forcedChoices = forcing
        let inty = Interpreter()
        inty.config = settings
        inty.load(inputs: [.input(0): IntItem(input)], program: program)
        inty.run()
        return inty.stacks[.int]!.compactMap { ($0 as? IntItem)?.value }
    }

    // MARK: - The top n items, copied

    /// `10 20 30`, then the top x of them copied.
    static let items: [any Item] = [IntItem(10), IntItem(20), IntItem(30), instruction(.input(0)),
                                    instruction(.intDupItems)]

    @Test func `copying the top n items logs n, the counts it could have been, and the one it took`() throws {
        let result = Self.run(Self.items, input: 2)
        let decision = try #require(DecisionLogTests.decisions(result).first)
        #expect(decision.instruction == .intDupItems && decision.naming == .position)
        #expect(decision.options == [0, 1, 2, 3] && decision.chosen == 2)
        #expect(CodeItem(decision.condition.item.crux()).pretty() == "( «.input0 int: 2» )")
        #expect(Self.ints(Self.items, input: 2) == [30, 20, 30, 20, 10])
    }

    @Test(arguments: [(-4, 0), (0, 0), (3, 3), (99, 3)])
    func `a count past either end is clamped, as the instruction clamps it`(input: Int, option: Int) throws {
        #expect(try #require(DecisionLogTests.decisions(Self.run(Self.items, input: input)).first).chosen == option)
    }

    @Test func `a forced choice copies another number of items`() throws {
        #expect(Self.ints(Self.items, input: 2, forcing: [0: 1]) == [30, 30, 20, 10])
        #expect(Self.ints(Self.items, input: 2, forcing: [0: 0]) == [30, 20, 10])
        let decision = try #require(DecisionLogTests.decisions(Self.run(Self.items, input: 2, forcing: [0: 3])).first)
        #expect(decision.flipped && decision.chosen == 3)
        // The int keeps its history.
        #expect(CodeItem(decision.condition.item.crux()).pretty() == "( «.input0 int: 2» )")
    }

    @Test func `with nothing to copy there is one thing it could do, and no choice`() {
        let result = Self.run([instruction(.input(0)), instruction(.stringDupItems)], input: 2)
        #expect(DecisionLogTests.decisions(result).isEmpty)
    }

    // MARK: - One item, copied n times

    /// `7`, then x more copies of it.
    static let times: [any Item] = [IntItem(7), instruction(.input(0)), instruction(.intDupTimes)]

    @Test func `copying an item n times logs n as a count, with the passes it made`() throws {
        let decision = try #require(DecisionLogTests.decisions(Self.run(Self.times, input: 3)).first)
        #expect(decision.instruction == .intDupTimes && decision.naming == .count)
        #expect(decision.chosen == 3 && decision.options == [])
        #expect(CodeItem(decision.condition.item.crux()).pretty() == "( «.input0 int: 3» )")
        #expect(Self.ints(Self.times, input: 3) == [7, 7, 7, 7])
    }

    @Test func `a count of zero or less makes no passes`() throws {
        let decision = try #require(DecisionLogTests.decisions(Self.run(Self.times, input: -5)).first)
        #expect(decision.chosen == 0)
        #expect(Self.ints(Self.times, input: -5) == [7])
    }

    @Test func `a forced count makes that many copies`() throws {
        #expect(Self.ints(Self.times, input: 3, forcing: [0: 1]) == [7, 7])
        #expect(Self.ints(Self.times, input: 3, forcing: [0: 0]) == [7])
        let decision = try #require(DecisionLogTests.decisions(Self.run(Self.times, input: 3, forcing: [0: 5])).first)
        #expect(decision.flipped && decision.chosen == 5)
    }

    @Test func `there is one of each for every stack that has the family`() {
        #expect(Decision.countedCopies.isSuperset(of: [.intDupTimes, .stringDupTimes, .codeDupTimes]))
        #expect(Decision.countedCopies.isSubset(of: Decision.selections))
        #expect(Decision.selections.contains(.vecIntDupItems))
    }
}
