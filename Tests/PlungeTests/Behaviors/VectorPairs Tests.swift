//
//  VectorPairs Tests.swift
//  PlungeTests
//
//  `v .vecXPairs` (2026-12-15): an unplayed iterator over every pair (v[a], v[b]),
//  a < b, each a two-element vector, (v[0], v[1]) first. Ruby's
//  `combination(2)`. An iterator rather than every pair pushed at once (the
//  maintainer): the order is fixed and each pair is worked out from the cursor
//  alone, so a pass delivers one within the step budget and the setters
//  fast-forward. These tests pin the order, the ways of using it, the refusal,
//  and that every pair's crux makes that pair alone.
//

@testable import Plunge
import Testing
import DequeModule

@Suite
struct VectorPairsTests {

    func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.stacks[.exec] = Deque(program)
        inty.run()
        return inty
    }

    func errors(_ inty: Interpreter) -> [String] { inty.stacks[.error]!.compactMap { ($0 as? ErrorItem)?.value } }

    let four: [any Item] = [VecIntItem([1, 2, 3, 4]), InstructionItem(.vecIntPairs)]

    @Test func `it builds an unplayed iterator`() throws {
        let inty = run(four)
        let iterator = try #require(inty.stacks[.iterator]!.first as? IteratorItem)
        #expect(iterator.kind == .pairs)
        #expect(iterator.sourceCount == 6)
        #expect(inty.stacks[.vecInt]!.isEmpty)
    }

    @Test func `played, it gives every pair in order`() {
        let inty = run(four + [InstructionItem(.iteratorPlay)])
        #expect(stackString(inty, .vecInt) == "[ [3, 4] [2, 4] [2, 3] [1, 4] [1, 3] [1, 2] ]", "the last on top")
        #expect(inty.stacks[.iterator]!.isEmpty)
    }

    @Test func `collected into a code block, the first first`() {
        let inty = run(four + [InstructionItem(.codeFromIterator)])
        #expect(stackString(inty, .code) == "[ ( [1, 2] [1, 3] [1, 4] [2, 3] [2, 4] [3, 4] ) ]")
    }

    @Test func `the cursor fast-forwards to any pair`() {
        let inty = run(four + [IntItem(4), InstructionItem(.iteratorSetCounter), InstructionItem(.iteratorStep)])
        #expect(stackString(inty, .vecInt) == "[ [2, 4] ]", "pair 4: (1, 3)")
    }

    /// Every pair of every length up to 40, by the cursor alone, against the
    /// nested loops it stands for.
    @Test func `the pair at each cursor is the pair the nested loops give`() {
        for n in 0...40 {
            var index = 0
            for a in 0..<max(0, n - 1) {
                for b in (a + 1)..<n {
                    let (x, y) = IteratorItem.pair(index, of: n)
                    #expect(x == a && y == b, "n \(n), index \(index): (\(x), \(y)) ≠ (\(a), \(b))")
                    index += 1
                }
            }
        }
    }

    @Test func `with laps it goes round again`() {
        let inty = run([VecIntItem([5, 6, 7]), InstructionItem(.vecIntPairs), IntItem(2),
                        InstructionItem(.iteratorSetLaps), InstructionItem(.codeFromIterator)])
        #expect(stackString(inty, .code) == "[ ( [5, 6] [5, 7] [6, 7] [5, 6] [5, 7] [6, 7] ) ]")
    }

    @Test func `each vector type has it`() {
        #expect(stackString(run([VecDoubleItem([0.5, 1.5]), InstructionItem(.vecDoublePairs),
                                 InstructionItem(.iteratorPlay)]), .vecDouble) == "[ [0.5, 1.5] ]")
        #expect(stackString(run([VecBoolItem([true, false, true]), InstructionItem(.vecBoolPairs),
                                 InstructionItem(.iteratorPlay)]), .vecBool)
                == "[ [false, true] [true, true] [true, false] ]")
        #expect(run([VecStringItem(["a", "b", "c"]), InstructionItem(.vecStringPairs),
                     InstructionItem(.iteratorPlay)]).stacks[.vecString]!.count == 3)
    }

    @Test func `fewer than two elements leaves nothing to emit, and is refused`() {
        for v in [VecIntItem([9]), VecIntItem([])] {
            let inty = run([v, InstructionItem(.vecIntPairs)])
            #expect(inty.stacks[.iterator]!.isEmpty)
            #expect(errors(inty).contains { $0.contains("nothing to emit") })
        }
    }

    // MARK: - provenance

    /// A pair's crux makes that pair alone, whatever its cursor.
    @Test func `each pair's crux makes it alone`() {
        let inty = run([VecIntItem([4, 5]), VecIntItem([6, 7, 8]), InstructionItem(.vecIntConcat),
                        InstructionItem(.vecIntPairs), InstructionItem(.iteratorPlay)])
        #expect(inty.stacks[.vecInt]!.count == 10)
        for item in inty.stacks[.vecInt]! {
            let replay = run(item.crux())
            #expect(replay.stacks[.vecInt]!.count == 1)
            #expect(replay.stacks[.vecInt]!.first?.isEqual(to: item) == true, "\(CodeItem(item.crux()).pretty())")
            let again = replay.stacks[.vecInt]!.first!
            #expect(CodeItem(again.crux()).pretty() == CodeItem(item.crux()).pretty(), "a fixed point")
        }
    }

    @Test func `the iterator's crux rebuilds it, and it carries on`() throws {
        let step = InstructionItem(.iteratorStep)
        let inty = run(four + [IntItem(2), InstructionItem(.iteratorSetLaps), step, step, step])
        let live = try #require(inty.stacks[.iterator]!.first as? IteratorItem)
        let rebuilt = try #require(run(live.crux()).stacks[.iterator]!.first as? IteratorItem)
        #expect(rebuilt.isEqual(to: live))
        #expect(stackString(run(live.crux() + [step]), .vecInt) == "[ [2, 3] ]", "pass 3: (1, 2)")
    }

    @Test func `an element of a pair keeps its history`() throws {
        let inty = run([IntItem(3), IntItem(4), InstructionItem(.intAdd), InstructionItem(.vecIntFromInt),
                        IntItem(9), InstructionItem(.vecIntConj), InstructionItem(.vecIntPairs),
                        InstructionItem(.iteratorStep), IntItem(0), InstructionItem(.vecIntNth)])
        let element = try #require(inty.stacks[.int]!.first as? IntItem)
        #expect(element.value == 7)
        #expect(run(element.crux()).stacks[.int]!.first?.isEqual(to: element) == true,
                "\(CodeItem(element.crux()).pretty())")
    }
}
