//
//  IteratorMapping Tests.swift
//  PlungeTests
//
//  An iterator that maps a self-contained function over a source (2026-12-15).
//
//  `v .iteratorMapping` emits f(v[0]), f(v[1]), …: a walk whose passes apply a
//  function of one element, in the run's sandbox. It cycles with laps as any
//  walk does, and a function that leaves nothing keeps the element, as map
//  does. These tests pin the values, the types, the cycling, the refusals, and
//  that every value's crux replays.
//

@testable import Plunge
import Testing
import DequeModule

@Suite
struct IteratorMappingTests {

    /// Doubling, one int hole and an int out (`.intMultiply` starved, one hole filled).
    let doubling: [any Item] = [InstructionItem(.intMultiply), IntItem(2), InstructionItem(.functionFill)]

    func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.stacks[.exec] = Deque(program)
        inty.run()
        return inty
    }

    func ints(_ inty: Interpreter) -> [Int] { inty.stacks[.int]!.compactMap { ($0 as? IntItem)?.value } }

    /// The errors, but those that make the functions: starving an instruction is
    /// how each is built.
    func errors(_ inty: Interpreter) -> [String] {
        inty.stacks[.error]!.compactMap { ($0 as? ErrorItem)?.value }.filter { !$0.contains("missing args") }
    }

    @Test func `play maps the function over every element`() {
        let inty = run(doubling + [VecIntItem([1, 2, 3]), InstructionItem(.iteratorMapping),
                                   InstructionItem(.iteratorPlay)])
        #expect(ints(inty) == [6, 4, 2], "f(1), f(2), f(3), the last on top")
        #expect(inty.stacks[.iterator]!.isEmpty)
        #expect(errors(inty).isEmpty)
    }

    /// The output need not be the elements' type: `$0 2 .intGT` gives a bool.
    /// (Changed 2026-12-19 with `.functionFill`, which now fills the last hole:
    /// the function was `2 $0 .intGT`, and the answers the other way round.)
    @Test func `the function may change the type`() {
        let inty = run([InstructionItem(.intGT), IntItem(2), InstructionItem(.functionFill),
                        VecIntItem([1, 3]), InstructionItem(.iteratorMapping), InstructionItem(.iteratorPlay)])
        #expect(stackString(inty, .bool) == "[ true false ]", "1 > 2, then 3 > 2, the last on top")
    }

    @Test func `it cycles with laps, and collects`() {
        let inty = run(doubling + [VecIntItem([1, 2]), InstructionItem(.iteratorMapping),
                                   IntItem(2), InstructionItem(.iteratorSetLaps), InstructionItem(.vecFromIterator)])
        #expect(stackString(inty, .vecInt) == "[ [2, 4, 2, 4] ]")
    }

    @Test func `a string's chars can be mapped`() {
        let inty = run([InstructionItem(.charIsDigit), StringItem("a1"), InstructionItem(.iteratorMapping),
                        InstructionItem(.vecFromIterator)])
        #expect(stackString(inty, .vecBool) == "[ [false, true] ]")
    }

    @Test func `a function that leaves nothing keeps the element`() {
        let inty = run([InstructionItem(.intPop), VecIntItem([5, 6]), InstructionItem(.iteratorMapping),
                        InstructionItem(.iteratorPlay)])
        #expect(ints(inty) == [6, 5])
        #expect(inty.stacks[.function]!.isEmpty, "nothing the sandbox did came back")
    }

    @Test func `stepping one pass at a time gives the same values`() {
        let step = InstructionItem(.iteratorStep)
        let inty = run(doubling + [VecIntItem([4, 5]), InstructionItem(.iteratorMapping), step, step])
        #expect(ints(inty) == [10, 8])
        #expect(inty.stacks[.iterator]!.isEmpty, "the last pass ends the walk")
    }

    // MARK: - refusals

    @Test func `a function with two holes builds nothing`() {
        let inty = run([InstructionItem(.intAdd), VecIntItem([1, 2]), InstructionItem(.iteratorMapping)])
        #expect(inty.stacks[.iterator]!.isEmpty)
        // It starves, as any instruction does that finds nothing fitting, and the
        // function stays for something else.
        #expect(errors(inty).contains { $0.contains("iteratorMapping") })
        #expect(inty.stacks[.function]!.count == 1)
    }

    @Test func `an empty source is refused`() {
        let inty = run(doubling + [VecIntItem([]), InstructionItem(.iteratorMapping)])
        #expect(inty.stacks[.iterator]!.isEmpty)
        #expect(errors(inty).contains { $0.contains("nothing to emit") })
    }

    @Test func `codeFromIterator says to collect it with vecFromIterator`() {
        let inty = run(doubling + [VecIntItem([1]), InstructionItem(.iteratorMapping),
                                   InstructionItem(.codeFromIterator)])
        #expect(errors(inty).contains { $0.contains("vecFromIterator") })
        #expect(inty.stacks[.iterator]!.count == 1, "handed back untouched")
    }

    @Test func `a source the function cannot take ends the loop`() {
        let inty = run(doubling + [VecIntItem([1, 2]), InstructionItem(.iteratorMapping),
                                   CodeItem([StringItem("ab")]), InstructionItem(.iteratorSetStart)])
        #expect(inty.stacks[.iterator]!.isEmpty)
    }

    // MARK: - provenance

    @Test func `each value's crux replays to it`() {
        let inty = run(doubling + [VecIntItem([7, 8, 9]), InstructionItem(.iteratorMapping),
                                   InstructionItem(.iteratorPlay)])
        for item in inty.stacks[.int]! {
            let replay = run(item.crux())
            #expect(replay.stacks[.int]!.first?.isEqual(to: item) == true, "\(CodeItem(item.crux()).pretty())")
        }
    }

    @Test func `a kept element's crux replays too`() {
        let inty = run([InstructionItem(.intPop), VecIntItem([5]), InstructionItem(.iteratorMapping),
                        InstructionItem(.iteratorStep)])
        let item = inty.stacks[.int]!.first!
        #expect(run(item.crux()).stacks[.int]!.first?.isEqual(to: item) == true)
    }

    @Test func `the iterator's crux rebuilds it, laps and all, and it carries on`() throws {
        let step = InstructionItem(.iteratorStep)
        let inty = run(doubling + [VecIntItem([1, 2]), InstructionItem(.iteratorMapping),
                                   IntItem(2), InstructionItem(.iteratorSetLaps), step, step, step])
        let live = try #require(inty.stacks[.iterator]!.first as? IteratorItem)
        let rebuilt = try #require(run(live.crux()).stacks[.iterator]!.first as? IteratorItem)
        #expect(rebuilt.isEqual(to: live))
        #expect(ints(run(live.crux() + [step])) == [4], "pass 3 of the second lap: f(2)")
        #expect(CodeItem(rebuilt.crux()).pretty() == CodeItem(live.crux()).pretty(), "and is a fixed point")
    }
}
