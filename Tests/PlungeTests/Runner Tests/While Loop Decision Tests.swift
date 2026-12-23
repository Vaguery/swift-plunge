//
//  While Loop Decision Tests.swift
//  PlungeTests
//
//  A loop that runs while a Boolean holds, in the decision log (2026-12-23,
//  swift-plunge #71): each test of `.codeWhile` or `.codeDoWhile` is one
//  conditional's decision, since no single item sets how many passes it makes.
//

@testable import Plunge
import Testing

@Suite
struct WhileLoopDecisionTests {

    /// Counts the input down to 0: one pass for each unit, tested before each.
    static let test: [any Item] = [IntItem(0), instruction(.intGT), instruction(.intPop)]
    static let body = CodeItem([instruction(.intDec)] + test)
    static let countdown: [any Item] = [instruction(.input(0))] + test + [body, instruction(.codeWhile)]

    static func run(_ program: [any Item], input: Int, flipping: Set<Int>? = nil) -> CaseResult {
        FlippedDecisionTests.run(program, input: input, flipping: flipping, recorders: [
            RecorderSpec("decided", observing: .decisions),
            RecorderSpec("answer", observing: .top(.int), keeping: .finalOnly)])
    }

    static func answer(_ result: CaseResult) -> String? { FlippedDecisionTests.answer(result) }

    @Test(arguments: [0, 1, 3])
    func `a while loop of n passes logs n + 1 tests, the last of them false`(passes: Int) {
        let result = Self.run(Self.countdown, input: passes)
        let log = DecisionLogTests.decisions(result)
        #expect(log.map(\.tookTrue) == [Bool](repeating: true, count: passes) + [false])
        #expect(log.allSatisfy { $0.instruction == .codeWhile && !$0.isSelection })
        #expect(Self.answer(result) == "0")
    }

    @Test func `each test holds its own Boolean's history, and the body it would run`() throws {
        let log = DecisionLogTests.decisions(Self.run(Self.countdown, input: 2))
        let first = try #require(log.first), second = try #require(log.dropFirst().first)
        #expect(CodeItem(first.condition.item.crux()).pretty() == "( «.input0 int: 2» 0 .intGT 2 .intPopItems )")
        #expect(CodeItem(second.condition.item.crux()).pretty()
                == "( «.input0 int: 2» .intDec 0 .intGT 2 .intPopItems )")
        #expect(DecisionLogTests.text(first.whenTrue) == Self.body.pretty())
        // A false test runs nothing: the body goes back to `.code`.
        #expect(first.whenFalse == nil)
    }

    @Test func `flipping a true test ends the loop there`() {
        // Three passes plainly; flipped at the second test, one.
        let flipped = Self.run(Self.countdown, input: 3, flipping: [1])
        let log = DecisionLogTests.decisions(flipped)
        #expect(log.map(\.tookTrue) == [true, false] && log.map(\.flipped) == [false, true])
        #expect(Self.answer(flipped) == "2")
    }

    @Test func `flipping the false test runs one more pass, and tests again`() {
        // One pass plainly, ending at 0. Flipped at the last test, a second pass
        // takes it to -1, whose own test is false.
        let flipped = Self.run(Self.countdown, input: 1, flipping: [1])
        let log = DecisionLogTests.decisions(flipped)
        #expect(log.map(\.tookTrue) == [true, true, false] && log.map(\.flipped) == [false, true, false])
        #expect(Self.answer(flipped) == "-1")
    }

    @Test func `a do-while logs its first test too, and runs its body either way`() throws {
        let program: [any Item] = [instruction(.input(0))] + Self.test + [Self.body, instruction(.codeDoWhile)]
        // From 0 the test is false, and the body still runs once.
        let once = Self.run(program, input: 0)
        let only = try #require(DecisionLogTests.decisions(once).first)
        #expect(DecisionLogTests.decisions(once).count == 1 && only.instruction == .codeDoWhile && !only.tookTrue)
        #expect(DecisionLogTests.text(only.whenFalse) == Self.body.pretty())
        #expect(Self.answer(once) == "-1")
        // From 2 the first test is the do-while's, and the rest are the while's.
        let log = DecisionLogTests.decisions(Self.run(program, input: 2))
        #expect(log.first?.instruction == .codeDoWhile)
        #expect(log.dropFirst().allSatisfy { $0.instruction == .codeWhile })
        #expect(log.last?.tookTrue == false)
    }

    @Test func `a function's body looped while a bool holds is logged as the code loop it runs as`() {
        // A bare `.intInc`, shelved when it starves; then 5, and a true over a false.
        let program: [any Item] = [instruction(.intInc), IntItem(5), BoolItem(false), BoolItem(true),
                                   instruction(.functionWhile)]
        let log = DecisionLogTests.decisions(Self.run(program, input: 0))
        #expect(log.map(\.instruction) == [.codeWhile, .codeWhile] && log.map(\.tookTrue) == [true, false])
    }

    @Test func `a while loop with no bool decides nothing`() {
        let result = Self.run([Self.body, instruction(.codeWhile)], input: 0)
        #expect(DecisionLogTests.decisions(result).isEmpty)
    }
}
