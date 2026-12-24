//
//  Iterator Pass Decision Tests.swift
//  PlungeTests
//
//  An iterator's passes in the decision log (2026-12-24, #71): a play that
//  starts a loop logs the passes it will make, with the item that set them.
//

@testable import Plunge
import Testing

@Suite
struct IteratorPassDecisionTests {

    static func run(_ program: [any Item], input: any Item, forcing: [Int: Int]? = nil,
                    provenance: Bool = true) -> CaseResult {
        var settings = InterpreterSettings()
        settings.recordsProvenance = provenance
        settings.forcedChoices = forcing
        return evaluateOne(individual: Individual(id: "p", program: program, constants: [:]),
                           trainingCase: TrainingCase(id: "c", inputs: [.input(0): input]),
                           configuration: RunnerConfiguration(settings: settings, recorders: [
                               RecorderSpec("decided", observing: .decisions),
                               RecorderSpec("answer", observing: .top(.int), keeping: .finalOnly)]))
    }

    static func decisions(_ program: [any Item], input: any Item) -> [Decision] {
        DecisionLogTests.decisions(run(program, input: input))
    }

    static func crux(_ decision: Decision) -> String { CodeItem(decision.condition.item.crux()).pretty() }

    static let x = instruction(.input(0))
    static let increment = CodeItem([instruction(.intInc)])

    // MARK: - A walk over a collection

    /// Build an iterator over the input vector, and play it.
    static let walk: [any Item] = [x, increment, instruction(.iteratorOverVecInt), instruction(.iteratorPlay)]

    @Test func `a loop over a vector logs one count: its passes, and the vector's length as what set them`() throws {
        let log = Self.decisions(Self.walk, input: VecIntItem([4, 5, 6]))
        #expect(log.count == 1, "the plays that continue the loop log nothing")
        let decision = try #require(log.first)
        #expect(decision.instruction == .iteratorPlay && decision.naming == .count && decision.chosen == 3)
        #expect(!decision.flipped && decision.rangeStart == nil)
        #expect((decision.condition.item as? IntItem)?.value == 3)
        // The length of the input, as a program would have asked it: the read, the
        // question, and the clearing away of what the question left.
        #expect(Self.crux(decision) == "( «.input0 vecInt: [4, 5, 6]» .vecIntLength 1 .vecIntPopItems )")
    }

    /// What the derived int is for: its crux is a program for the count.
    @Test func `the count's crux gives another case's count on that case`() throws {
        let decision = try #require(Self.decisions(Self.walk, input: VecIntItem([4, 5, 6])).first)
        let replay = Self.run(decision.condition.item.crux(), input: VecIntItem([1, 2, 3, 4, 5]))
        #expect(SelectionLogTests.answer(replay) == "5")
    }

    @Test func `the instruction that builds and plays a loop in one is logged at its first pass`() throws {
        let program: [any Item] = [Self.increment, Self.x, instruction(.vecIntIterate)]
        let log = Self.decisions(program, input: VecIntItem([4, 5]))
        #expect(log.map(\.chosen) == [2] && log.first?.instruction == .iteratorPlay)
    }

    @Test func `a string's chars, and a code block's root items, are counted by their own lengths`() throws {
        let chars: [any Item] = [Self.x, CodeItem([]), instruction(.iteratorOverString), instruction(.iteratorPlay)]
        let string = try #require(Self.decisions(chars, input: StringItem("abcd")).first)
        #expect(string.chosen == 4)
        #expect(Self.crux(string) == "( «.input0 str: \"abcd\"» .stringLength 1 .stringPopItems )")
        let items: [any Item] = [Self.x, CodeItem([]), instruction(.iteratorOverCodeRoot), instruction(.iteratorPlay)]
        let code = try #require(Self.decisions(items, input: CodeItem([IntItem(1), CodeItem([IntItem(2)])])).first)
        #expect(code.chosen == 2)
        #expect(Self.crux(code) == "( «.input0 code: ( 1 ( 2 ) )» .codeLengthRoot 1 .codePopItems )")
    }

    /// No instruction gives the number of words in a string, so the count is a
    /// marked reading of this run.
    @Test func `where no instruction gives the count, it is an observed stand-in`() throws {
        let program: [any Item] = [Self.x, CodeItem([]), IntItem(0), IntItem(0), BoolItem(true),
                                   instruction(.iteratorFromStringWords), instruction(.iteratorPlay)]
        let decision = try #require(Self.decisions(program, input: StringItem("one two three")).first)
        #expect(decision.chosen == 3)
        #expect(Self.crux(decision) == "( «observed .iteratorPlay: 3» )")
    }

    @Test func `without provenance recording the count is a plain int`() throws {
        let result = Self.run(Self.walk, input: VecIntItem([4, 5, 6]), provenance: false)
        let decision = try #require(DecisionLogTests.decisions(result).first)
        #expect(decision.chosen == 3 && decision.condition.item.call.isEmpty)
    }

    // MARK: - Loops that log their own count are not logged twice

    @Test(arguments: [PushInstruction.codeDoTimes, .codeDoCount])
    func `a counted loop logs once, at its own instruction`(loop: PushInstruction) {
        let log = Self.decisions([Self.x, Self.increment, instruction(loop)], input: IntItem(3))
        #expect(log.map(\.instruction) == [loop])
    }

    @Test func `the copies made by DupTimes and DupItems log once each`() {
        let times = Self.decisions([IntItem(7), Self.x, instruction(.intDupTimes)], input: IntItem(3))
        #expect(times.map(\.instruction) == [.intDupTimes])
        let items = Self.decisions([IntItem(7), IntItem(8), Self.x, instruction(.intDupItems)], input: IntItem(2))
        #expect(items.map(\.instruction) == [.intDupItems])
    }

    // MARK: - A counting iterator, and forcing

    /// `0 x 1 ( .intInc ) 0 0 false .iteratorFromIntRange .iteratorPlay`, on a 100.
    static let counting: [any Item] = [IntItem(100), IntItem(0), x, IntItem(1), increment, IntItem(0), IntItem(0),
                                       BoolItem(false), instruction(.iteratorFromIntRange), instruction(.iteratorPlay)]

    @Test func `a counting iterator logs its end and its start, as a range does`() throws {
        let result = Self.run(Self.counting, input: IntItem(4))
        let decision = try #require(DecisionLogTests.decisions(result).first)
        #expect(decision.chosen == 4 && Self.crux(decision) == "( «.input0 int: 4» )")
        #expect((decision.rangeStart?.item as? IntItem)?.value == 0)
        #expect(SelectionLogTests.answer(result) == "104")
    }

    @Test(arguments: [(0, 10, 3, 4), (7, 4, -1, 3), (5, 5, 1, 1), (0, 9, 3, 3)])
    func `the passes of a counting iterator follow its stride`(start: Int, end: Int, stride: Int, passes: Int) throws {
        let program: [any Item] = [IntItem(start), Self.x, IntItem(stride), CodeItem([]), IntItem(0), IntItem(0),
                                   BoolItem(true), instruction(.iteratorFromIntRange), instruction(.iteratorPlay)]
        let result = Self.run(program, input: IntItem(end))
        #expect(try #require(DecisionLogTests.decisions(result).first).chosen == passes)
        // The loop emitted that many ints.
        guard case .items(let readings)? = result.traces["answer"] else { return }
        #expect(readings.count == 1)
    }

    @Test func `a forced count moves a counting iterator's end, which keeps its history`() throws {
        let forced = Self.run(Self.counting, input: IntItem(4), forcing: [0: 2])
        #expect(SelectionLogTests.answer(forced) == "102")
        let decision = try #require(DecisionLogTests.decisions(forced).first)
        #expect(decision.flipped && decision.chosen == 2 && Self.crux(decision) == "( «.input0 int: 4» )")
    }

    @Test func `a walk has no end to move, so a forced count changes nothing and is not marked`() throws {
        let forced = Self.run(Self.walk, input: VecIntItem([4, 5, 6]), forcing: [0: 1])
        let decision = try #require(DecisionLogTests.decisions(forced).first)
        #expect(!decision.flipped && decision.chosen == 3)
    }

    // MARK: - A delayed play

    /// A loop over `[4, 5, 6]` that queues each next pass x deep in the program,
    /// with `100 200` still to run after it.
    static let delayed: [any Item] = [VecIntItem([4, 5, 6]), CodeItem([]), instruction(.iteratorOverVecInt), x,
                                      instruction(.iteratorPlayDelayed), IntItem(100), IntItem(200)]

    @Test func `a delayed play logs its depth as a pick, and then the loop's count`() throws {
        let log = Self.decisions(Self.delayed, input: IntItem(1))
        #expect(log.map(\.instruction) == [.iteratorPlayDelayed, .iteratorPlayDelayed])
        let burial = try #require(log.first), count = try #require(log.last)
        // Two items of the program are left below it: the options are to end the
        // loop, or to queue the next pass at depth 0, 1 or 2.
        #expect(burial.naming == .position && burial.options == [-1, 0, 1, 2] && burial.chosen == 2)
        #expect(Self.crux(burial) == "( «.input0 int: 1» )")
        #expect(count.naming == .count && count.chosen == 3)
    }

    @Test func `a negative depth ends the loop after one pass, and logs no count`() throws {
        let result = Self.run(Self.delayed, input: IntItem(-5))
        let log = DecisionLogTests.decisions(result)
        #expect(log.count == 1 && log.first?.chosen == 0)
    }

    @Test func `a forced depth queues the loop elsewhere`() throws {
        // Plainly, at depth 0, the loop runs to its end before the 100 and the 200.
        #expect(SelectionLogTests.answer(Self.run(Self.delayed, input: IntItem(0))) == "200")
        // Forced to end after one pass, only the 4 is emitted.
        let ended = Self.run(Self.delayed + [instruction(.intStackDepth)], input: IntItem(0), forcing: [0: 0])
        #expect(SelectionLogTests.answer(ended) == "3", "the 4, the 100 and the 200")
        #expect(try #require(DecisionLogTests.decisions(ended).first).flipped)
    }

    // MARK: - Where a loop does not start

    @Test func `an iterator stepped by hand and then played is not logged`() {
        let program: [any Item] = [Self.x, Self.increment, instruction(.iteratorOverVecInt),
                                   instruction(.iteratorStep), instruction(.iteratorPlay)]
        #expect(Self.decisions(program, input: VecIntItem([4, 5, 6])).isEmpty)
    }

    @Test func `a loop inside a loop is logged each time it starts`() {
        let inner = CodeItem([Self.x, Self.increment, instruction(.iteratorOverVecInt), instruction(.iteratorPlay)])
        let log = Self.decisions([IntItem(2), inner, instruction(.codeDoTimes)], input: VecIntItem([4, 5, 6]))
        #expect(log.map(\.instruction) == [.codeDoTimes, .iteratorPlay, .iteratorPlay])
        #expect(log.dropFirst().allSatisfy { $0.chosen == 3 })
    }

    @Test func `the plays are among the selections`() {
        #expect(Decision.selections.isSuperset(of: Decision.iteratorPlays))
        #expect(Decision.iteratorPlays == [.iteratorPlay, .iteratorPlayDelayed])
    }
}
