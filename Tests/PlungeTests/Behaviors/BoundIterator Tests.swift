//
//  BoundIterator Tests.swift
//  PlungeTests
//
//  Iterators may be bound (2026-12-15), and `k .bindingRun` runs a binding,
//  taking its key. The rule for a bound loop's state splits the query from the
//  action: `.bindingDeref` pushes a copy at the stored cursor and leaves the
//  binding as it was; `.bindingRun` runs one pass and binds the advanced
//  iterator again, so a bound iterator is a generator. These tests pin both,
//  the binders, the last pass, and that every value's and pair's crux replays.
//

@testable import Plunge
import Testing
import DequeModule

@Suite
struct BoundIteratorTests {

    /// Doubling from 1, unfolding with no end, bound to key 50.
    let generator: [any Item] = [InstructionItem(.intMultiply), IntItem(2), InstructionItem(.functionFill),
                                 IntItem(1), InstructionItem(.iteratorUnfolding),
                                 IntItem(50), InstructionItem(.iteratorRefAs)]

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

    func pair(_ inty: Interpreter, _ key: Int) -> BindingItem? {
        inty.stacks[.binding]!.lazy.compactMap { $0 as? BindingItem }.first { $0.key == key }
    }

    let runs: [any Item] = [IntItem(50), InstructionItem(.bindingRun)]

    /// A walk over v, unplayed: `v ( ) 0 0 true .iteratorFromVecInt`.
    func walk(_ values: [Int]) -> [any Item] {
        [VecIntItem(values), CodeItem([]), IntItem(0), IntItem(0), BoolItem(true),
         InstructionItem(.iteratorFromVecInt)]
    }

    // MARK: - the generator

    @Test func `each run yields the next value`() throws {
        let inty = run(generator + runs + runs + runs)
        #expect(ints(inty) == [4, 2, 1], "1, 2, 4, and each run took its key")
        let bound = try #require(pair(inty, 50)?.bound as? IteratorItem)
        #expect(bound.value == 3, "the binding holds the iterator three passes on")
        #expect(inty.stacks[.iterator]!.isEmpty, "nothing was left on .iterator")
        #expect(errors(inty).isEmpty)
    }

    @Test func `deref copies the loop at its cursor and leaves the binding`() throws {
        let inty = run(generator + runs + runs + [IntItem(50), InstructionItem(.bindingDeref)])
        let copy = try #require(inty.stacks[.iterator]!.first as? IteratorItem)
        #expect(copy.value == 2)
        #expect((pair(inty, 50)?.bound as? IteratorItem)?.value == 2, "unchanged")
        #expect(ints(inty) == [50, 2, 1], "the query left its key")
    }

    @Test func `the last pass pops the binding`() {
        let walk: [any Item] = walk([7, 8]) + [IntItem(60), InstructionItem(.iteratorRefAs)]
        let once = [IntItem(60), InstructionItem(.bindingRun)] as [any Item]
        let inty = run(walk + once + once)
        #expect(ints(inty) == [8, 7])
        #expect(pair(inty, 60) == nil, "the loop is over, and so is its binding")
        let again = run(walk + once + once + once)
        #expect(errors(again).contains { $0.contains("unbound") }, "a third run finds nothing")
        #expect(ints(again).first == 60, "and hands its key back")
    }

    @Test func `a value that is not an iterator runs as deref runs it, and the key is taken`() {
        let inty = run([CodeItem([IntItem(3), IntItem(4), InstructionItem(.intAdd)]), IntItem(70),
                        InstructionItem(.codeRefAs), IntItem(70), InstructionItem(.bindingRun)])
        #expect(ints(inty) == [7])
        #expect(pair(inty, 70) != nil, "the binding stays")
    }

    // MARK: - binders

    @Test func `iteratorRef binds a copy and leaves the loop`() {
        let inty = run(walk([1, 2]) + [InstructionItem(.iteratorRef)])
        #expect(inty.stacks[.iterator]!.count == 1)
        #expect(inty.stacks[.binding]!.contains { ($0 as? BindingItem)?.bound is IteratorItem })
    }

    @Test func `iteratorWith binds the loop for the length of a body`() {
        let inty = run(walk([5, 6]) + [CodeItem([InstructionItem(.bindingRun)]), InstructionItem(.iteratorWith)])
        #expect(ints(inty) == [5], "the body ran one pass of the bound copy, taking the key")
        #expect(inty.stacks[.iterator]!.count == 1, "the loop itself stays where it was")
    }

    @Test func `bindingFromCode takes an iterator now, and still refuses a pair`() {
        let loop = IteratorItem(kind: .counting(stride: 1), origin: IntItem(0), destination: IntItem(3),
                                body: nil, emits: true)
        let inty = run([CodeItem([IntItem(80), loop]), InstructionItem(.bindingFromCode)])
        #expect(pair(inty, 80)?.bound is IteratorItem)
        let nested = run([CodeItem([IntItem(81), BindingItem(key: 1, bound: IntItem(2))]),
                          InstructionItem(.bindingFromCode)])
        #expect(pair(nested, 81) == nil)
    }

    // MARK: - provenance

    @Test func `each yielded value's crux replays to it`() {
        let inty = run(generator + runs + runs + runs + runs)
        for item in inty.stacks[.int]! {
            let replay = run(item.crux())
            #expect(replay.stacks[.int]!.first?.isEqual(to: item) == true, "\(CodeItem(item.crux()).pretty())")
        }
    }

    @Test func `the advanced pair's crux rebuilds it, and it carries on`() throws {
        let inty = run(generator + runs + runs)
        let live = try #require(pair(inty, 50))
        let rebuilt = try #require(pair(run(live.crux()), 50))
        #expect(rebuilt.isEqual(to: live), "\(CodeItem(live.crux()).pretty())")
        #expect(ints(run(live.crux() + runs)).first == 4, "pass 2 of doubling from 1")
    }
}
