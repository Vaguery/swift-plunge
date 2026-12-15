//
//  IteratorUnfolding Tests.swift
//  PlungeTests
//
//  An iterator that unfolds a self-contained step function (2026-12-15).
//
//  `x .iteratorUnfolding` emits x, f(x), f(f(x)), …: the continuation form of a
//  recursive application, as a counting iterator is of a loop. The function has
//  one hole, of its own output's type, so nothing it needs comes from the run,
//  and each pass applies it once, in the run's sandbox. These tests pin the
//  values, the ends, the refusals, and that every value's crux replays.
//

@testable import Plunge
import Testing
import DequeModule

@Suite
struct IteratorUnfoldingTests {

    /// `.intMultiply` starved on an empty `.int` leaves a bare two-hole function;
    /// `2 .functionFill` fills one hole, leaving doubling: one int hole, int out.
    let doubling: [any Item] = [InstructionItem(.intMultiply), IntItem(2), InstructionItem(.functionFill)]

    func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.stacks[.exec] = Deque(program)
        inty.run()
        return inty
    }

    func ints(_ inty: Interpreter) -> [Int] {
        inty.stacks[.int]!.compactMap { ($0 as? IntItem)?.value }
    }

    /// The errors, but the one that makes the step function: starving its
    /// instruction is how the function is built.
    func errors(_ inty: Interpreter) -> [String] {
        inty.stacks[.error]!.compactMap { ($0 as? ErrorItem)?.value }.filter { !$0.contains("missing args") }
    }

    // MARK: - values

    @Test func `stepping doubles from the seed`() {
        let step = InstructionItem(.iteratorStep)
        let inty = run(doubling + [IntItem(1), InstructionItem(.iteratorUnfolding), step, step, step, step])
        #expect(ints(inty) == [8, 4, 2, 1], "1, 2, 4, 8, the latest on top")
        #expect(inty.stacks[.iterator]!.count == 1, "with no end, the iterator stays to be stepped again")
    }

    @Test func `an end is a count of passes, and play runs to it`() {
        let inty = run(doubling + [IntItem(3), InstructionItem(.iteratorUnfolding),
                                   CodeItem([IntItem(5)]), InstructionItem(.iteratorSetEnd),
                                   InstructionItem(.iteratorPlay)])
        #expect(ints(inty) == [48, 24, 12, 6, 3])
        #expect(inty.stacks[.iterator]!.isEmpty, "and then the loop is over")
        #expect(errors(inty).isEmpty)
    }

    @Test func `a bounded unfolding collects into a vector`() {
        let inty = run(doubling + [IntItem(1), InstructionItem(.iteratorUnfolding),
                                   CodeItem([IntItem(5)]), InstructionItem(.iteratorSetEnd),
                                   InstructionItem(.vecFromIterator)])
        #expect(stackString(inty, .vecInt) == "[ [1, 2, 4, 8, 16] ]")
    }

    @Test func `an endless unfolding is refused by the collectors, not computed`() {
        let inty = run(doubling + [IntItem(1), InstructionItem(.iteratorUnfolding),
                                   InstructionItem(.vecFromIterator)])
        #expect(inty.stacks[.vecInt]!.isEmpty)
        #expect(inty.stacks[.iterator]!.count == 1, "handed back untouched")
        #expect(errors(inty).count == 1 && errors(inty)[0].contains("vecFromIterator"))
    }

    @Test func `skipping a pass still counts it`() {
        let inty = run(doubling + [IntItem(1), InstructionItem(.iteratorUnfolding),
                                   InstructionItem(.iteratorStep), InstructionItem(.iteratorPopState),
                                   InstructionItem(.iteratorStep)])
        #expect(ints(inty) == [4, 1], "pass 1 (2) was skipped; pass 2 is 4")
    }

    @Test func `the getters give the seed and the function`() throws {
        let inty = run(doubling + [IntItem(7), InstructionItem(.iteratorUnfolding),
                                   InstructionItem(.iteratorPeekStart), InstructionItem(.iteratorPeekFunction)])
        #expect(ints(inty) == [7])
        let iterator = try #require(inty.stacks[.iterator]!.first as? IteratorItem)
        let peeked = try #require(inty.stacks[.function]!.first as? FunctionItem)
        #expect(iterator.step.map { peeked.isEqual(to: $0) } == true)
    }

    // MARK: - the self-contained rule

    /// A function with a hole the value cannot fill (bare `.intAdd` has two) is
    /// not a step this iterator can use: the constructor starves, as any
    /// instruction does that finds nothing fitting.
    @Test func `a function with two holes builds nothing`() {
        let inty = run([InstructionItem(.intAdd), IntItem(1), InstructionItem(.iteratorUnfolding)])
        #expect(inty.stacks[.iterator]!.isEmpty)
        #expect(errors(inty).contains { $0.contains("iteratorUnfolding") })
    }

    /// The sandbox keeps its business to itself: a step whose body leaves its
    /// output stack empty keeps the value, as `.functionIterate` does, and
    /// nothing it starved on comes back to this run's `.function`.
    @Test func `a function that leaves nothing keeps the value`() {
        let inty = run([InstructionItem(.intPop), IntItem(4), InstructionItem(.iteratorUnfolding),
                        InstructionItem(.iteratorStep), InstructionItem(.iteratorStep)])
        #expect(ints(inty) == [4, 4])
        #expect(inty.stacks[.function]!.isEmpty, "the function is held by the iterator, and nothing leaked")
    }

    // MARK: - a step that refuses

    /// Inside the sandbox a refusal leaves nothing on the output stack, and a
    /// pass that leaves nothing keeps the value: the rule `.functionIterate`
    /// follows, so the record `seed n «f» .functionIterate` replays exactly. So a
    /// step that refuses does not end the loop; the value stands still. (The loop
    /// ends only when the steps run out, or the sandboxes nest too deep.)
    @Test func `a step that refuses keeps the value, as functionIterate does`() throws {
        let multiplying: [any Item] = [InstructionItem(.doubleMultiply), DoubleItem(1e200),
                                       InstructionItem(.functionFill)]
        let step = InstructionItem(.iteratorStep)
        let inty = run(multiplying + [DoubleItem(1e200), InstructionItem(.iteratorUnfolding), step, step, step])
        #expect(stackString(inty, .double) == "[ 1e+200 1e+200 1e+200 ]", "1e400 is not finite; the value stays")
        #expect(inty.stacks[.iterator]!.count == 1)
        for item in inty.stacks[.double]! {
            #expect(run(item.crux()).stacks[.double]!.first?.isEqual(to: item) == true, "and each replays")
        }
    }

    /// Found by the distilled crux fuzz (2026-12-15): `( «vecBool []» )
    /// .iteratorSetStart` gave a double unfolding a seed its function cannot
    /// take, and the crux could not rebuild it. A start the kind cannot use
    /// leaves nothing to emit, as in every kind, so the iterator goes.
    @Test func `a seed the function cannot take ends the loop`() {
        let inty = run(doubling + [IntItem(1), InstructionItem(.iteratorUnfolding),
                                   CodeItem([BoolItem(true)]), InstructionItem(.iteratorSetStart)])
        #expect(inty.stacks[.iterator]!.isEmpty)
    }

    // MARK: - provenance

    /// Every value records `seed n «f» .functionIterate`, so its crux replays to
    /// the same value however many passes ran.
    @Test func `each value's crux replays to it`() throws {
        let step = InstructionItem(.iteratorStep)
        let inty = run(doubling + [IntItem(3), InstructionItem(.iteratorUnfolding), step, step, step, step])
        for item in inty.stacks[.int]! {
            let replay = run(item.crux())
            #expect(replay.stacks[.int]!.first?.isEqual(to: item) == true, "\(CodeItem(item.crux()).pretty())")
        }
    }

    /// The iterator rebuilds itself by state, without its cache, and the rebuilt
    /// one carries on from where the live one was.
    @Test func `the iterator's crux rebuilds it, and it carries on`() throws {
        let step = InstructionItem(.iteratorStep)
        let inty = run(doubling + [IntItem(1), InstructionItem(.iteratorUnfolding), step, step, step])
        let live = try #require(inty.stacks[.iterator]!.first as? IteratorItem)

        let rebuilt = run(live.crux())
        let again = try #require(rebuilt.stacks[.iterator]!.first as? IteratorItem)
        #expect(again.isEqual(to: live), "equal by state; the cache is not part of it")

        let next = run(live.crux() + [step])
        #expect(ints(next).first == 8, "pass 3 of doubling from 1, worked out from the seed")
        #expect(CodeItem(again.crux()).pretty() == CodeItem(live.crux()).pretty(), "and is a fixed point")
    }

    @Test func `quoting parks it, and it comes back with its function`() throws {
        let inty = run(doubling + [IntItem(1), InstructionItem(.iteratorUnfolding), InstructionItem(.iteratorStep),
                                   InstructionItem(.iteratorQuote), InstructionItem(.codeDo),
                                   InstructionItem(.iteratorStep)])
        #expect(ints(inty) == [2, 1])
    }
}
