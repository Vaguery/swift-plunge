//
//  IteratorReducing Tests.swift
//  PlungeTests
//
//  An iterator that folds a self-contained function over a source (2026-12-15).
//
//  `v .iteratorReducing` emits the running fold v[0], f(v[0], v[1]), …, which
//  are `.vecXScan`'s elements one pass at a time; its last value is what
//  `.vecXReduce` gives. With laps the fold carries on into the next lap. These
//  tests pin the values, the laps, the refusals, and that every value's crux
//  replays, in the first lap and after it.
//

@testable import Plunge
import Testing
import DequeModule

@Suite
struct IteratorReducingTests {

    /// Bare `.intAdd`: two int holes, an int out.
    let adding: [any Item] = [InstructionItem(.intAdd)]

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

    @Test func `play gives the running sums`() {
        let inty = run(adding + [VecIntItem([1, 2, 3, 4]), InstructionItem(.iteratorReducing),
                                 InstructionItem(.iteratorPlay)])
        #expect(ints(inty) == [10, 6, 3, 1], "1, 3, 6, 10, the last on top")
        #expect(inty.stacks[.iterator]!.isEmpty)
        #expect(errors(inty).isEmpty)
    }

    @Test func `collected, it is the scan, and its last value the reduce`() {
        let inty = run(adding + [VecIntItem([5, 1, 2]), InstructionItem(.iteratorReducing),
                                 InstructionItem(.vecFromIterator),
                                 InstructionItem(.intAdd), VecIntItem([5, 1, 2]), InstructionItem(.vecIntScan),
                                 InstructionItem(.intAdd), VecIntItem([5, 1, 2]), InstructionItem(.vecIntReduce)])
        #expect(stackString(inty, .vecInt) == "[ [5, 6, 8] [5, 6, 8] ]")
        #expect(ints(inty) == [8])
    }

    @Test func `the fold carries on across laps`() {
        let inty = run(adding + [VecIntItem([1, 2]), InstructionItem(.iteratorReducing),
                                 IntItem(3), InstructionItem(.iteratorSetLaps), InstructionItem(.vecFromIterator)])
        #expect(stackString(inty, .vecInt) == "[ [1, 3, 4, 6, 7, 9] ]")
    }

    @Test func `with one lap, as built, it does not lap`() throws {
        let inty = run(adding + [VecIntItem([1, 2]), InstructionItem(.iteratorReducing),
                                 InstructionItem(.iteratorPeekLaps)])
        #expect(ints(inty) == [1])
    }

    @Test func `a vector of strings folds, and a one-hole function is not a fold`() {
        let inty = run([InstructionItem(.stringConcat), VecStringItem(["a", "b", "c"]),
                        InstructionItem(.iteratorReducing), InstructionItem(.vecFromIterator)])
        #expect(stackString(inty, .vecString).contains("abc"), "\(stackString(inty, .vecString))")
        for item in inty.stacks[.vecString]! {
            #expect(run(item.crux()).stacks[.vecString]!.first?.isEqual(to: item) == true)
        }

        let one = run([InstructionItem(.charPop), StringItem("ab"), InstructionItem(.iteratorReducing)])
        #expect(one.stacks[.iterator]!.isEmpty)
        #expect(errors(one).contains { $0.contains("iteratorReducing") })
    }

    @Test func `a function that leaves nothing keeps the running value`() {
        // `$0 $1 .intQuot` refuses division by zero, leaving nothing: 8, 8/2 = 4,
        // then 4/0 keeps 4, then 4/4 = 1.
        let inty = run([InstructionItem(.intQuot), VecIntItem([8, 2, 0, 4]), InstructionItem(.iteratorReducing),
                        InstructionItem(.iteratorPlay)])
        #expect(ints(inty) == [1, 4, 4, 8])
        for item in inty.stacks[.int]! {
            #expect(run(item.crux()).stacks[.int]!.first?.isEqual(to: item) == true, "and each replays")
        }
    }

    @Test func `skipping a pass still counts it`() {
        let step = InstructionItem(.iteratorStep)
        let inty = run(adding + [VecIntItem([1, 2, 3]), InstructionItem(.iteratorReducing),
                                 step, InstructionItem(.iteratorPopState), step])
        #expect(ints(inty) == [6, 1], "pass 1 (3) was skipped; pass 2 is 6")
    }

    // MARK: - refusals

    @Test func `a function with holes of two types builds nothing`() {
        let inty = run([InstructionItem(.vecIntNth), VecIntItem([1, 2]), InstructionItem(.iteratorReducing)])
        #expect(inty.stacks[.iterator]!.isEmpty)
        #expect(errors(inty).contains { $0.contains("iteratorReducing") })
    }

    @Test func `an empty source is refused`() {
        let inty = run(adding + [VecIntItem([]), InstructionItem(.iteratorReducing)])
        #expect(inty.stacks[.iterator]!.isEmpty)
        #expect(errors(inty).contains { $0.contains("nothing to emit") })
    }

    @Test func `a source the function cannot take ends the loop`() {
        let inty = run(adding + [VecIntItem([1, 2]), InstructionItem(.iteratorReducing),
                                 CodeItem([VecDoubleItem([1.5])]), InstructionItem(.iteratorSetStart)])
        #expect(inty.stacks[.iterator]!.isEmpty)
    }

    // MARK: - provenance

    @Test func `each value's crux replays to it, in the first lap and after`() {
        let inty = run(adding + [VecIntItem([3, 4]), InstructionItem(.iteratorReducing),
                                 IntItem(2), InstructionItem(.iteratorSetLaps), InstructionItem(.iteratorPlay)])
        #expect(ints(inty) == [14, 10, 7, 3], "3, 7, 10, 14")
        for item in inty.stacks[.int]! {
            let replay = run(item.crux())
            #expect(replay.stacks[.int]!.first?.isEqual(to: item) == true, "\(CodeItem(item.crux()).pretty())")
        }
    }

    @Test func `the record is the source cut and reduced`() throws {
        let step = InstructionItem(.iteratorStep)
        let inty = run(adding + [VecIntItem([3, 4]), InstructionItem(.iteratorReducing),
                                 IntItem(2), InstructionItem(.iteratorSetLaps), step, step, step])
        let late = try #require(inty.stacks[.int]!.first)
        let text = CodeItem(late.crux()).pretty()
        #expect(text.contains(".vecIntRepeat") && text.contains(".vecIntTake") && text.contains(".vecIntReduce"),
                "\(text)")
    }

    @Test func `the iterator's crux rebuilds it, and it carries on`() throws {
        let step = InstructionItem(.iteratorStep)
        let inty = run(adding + [VecIntItem([1, 2]), InstructionItem(.iteratorReducing),
                                 IntItem(2), InstructionItem(.iteratorSetLaps), step, step])
        let live = try #require(inty.stacks[.iterator]!.first as? IteratorItem)
        let rebuilt = try #require(run(live.crux()).stacks[.iterator]!.first as? IteratorItem)
        #expect(rebuilt.isEqual(to: live))
        #expect(ints(run(live.crux() + [step])) == [4], "pass 2: 1 + 2 + 1, worked out from the start")
        #expect(CodeItem(rebuilt.crux()).pretty() == CodeItem(live.crux()).pretty(), "and is a fixed point")
    }
}
