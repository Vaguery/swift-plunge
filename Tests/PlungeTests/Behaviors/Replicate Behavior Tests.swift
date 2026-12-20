//
//  Replicate Behavior Tests.swift
//  PlungeTests
//
//  Each element repeated: by a vector of counts (`Replicate`) or by one count
//  (`ReplicateInt`), for the four vectors and strings.
//

@testable import Plunge
import Testing

@Suite
struct ReplicateBehaviorTests {

    static func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(program: program)
        inty.run(stepLimit: 1_000)
        return inty
    }

    static func text(_ program: [any Item]) -> String? {
        (run(program).stacks[.string]!.first as? StringItem)?.value
    }

    @Test func `the five collections have both`() {
        #expect(Interpreter.replicateBehaviors.count == 10)
        for stack in Interpreter.replicateStacks {
            let names = Interpreter.replicateInstructions(on: stack)
            #expect(Interpreter.language[names.byCounts] != nil && Interpreter.language[names.byOne] != nil)
        }
    }

    // MARK: - By a vector of counts

    @Test func `each element is repeated by its own count, in order`() {
        let counts = VecIntItem([2, 0, 1])
        #expect(Self.text([StringItem("abc"), counts, instruction(.stringReplicate)]) == "aac")
        let bools = Self.run([VecBoolItem([true, false, false]), counts, instruction(.vecBoolReplicate)])
        #expect((bools.stacks[.vecBool]!.first as? VecBoolItem)?.value == [true, true, false])
        let doubles = Self.run([VecDoubleItem([0.5, 1.5, 2.5]), counts, instruction(.vecDoubleReplicate)])
        #expect((doubles.stacks[.vecDouble]!.first as? VecDoubleItem)?.value == [0.5, 0.5, 2.5])
        let strings = Self.run([VecStringItem(["ant", "bee", "cat"]), counts, instruction(.vecStringReplicate)])
        #expect((strings.stacks[.vecString]!.first as? VecStringItem)?.value == ["ant", "ant", "cat"])
    }

    @Test func `a count of zero or less gives no copies`() {
        #expect(Self.text([StringItem("abc"), VecIntItem([-4, 0, 3]), instruction(.stringReplicate)]) == "ccc")
        #expect(Self.text([StringItem("abc"), VecIntItem([0, 0, 0]), instruction(.stringReplicate)]) == "")
        #expect(Self.text([StringItem(""), VecIntItem([]), instruction(.stringReplicate)]) == "")
    }

    @Test func `counts of 0 and 1 keep what a mask keeps`() {
        let byCounts = Self.text([StringItem("abcd"), VecIntItem([1, 0, 0, 1]), instruction(.stringReplicate)])
        let byMask = Self.text([StringItem("abcd"), VecBoolItem([true, false, false, true]),
                                instruction(.stringKeepWhere)])
        #expect(byCounts == "ad" && byCounts == byMask)
    }

    @Test func `replicate takes the collection and leaves the counts`() {
        let inty = Self.run([VecStringItem(["ant", "bee"]), VecIntItem([1, 2]), instruction(.vecStringReplicate)])
        #expect(inty.stacks[.vecString]!.count == 1)
        #expect((inty.stacks[.vecInt]!.first as? VecIntItem)?.value == [1, 2])
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `one vector of counts repeats several collections the same way`() {
        let inty = Self.run([VecStringItem(["ant", "bee"]), StringItem("xy"), VecIntItem([2, 1]),
                             instruction(.vecStringReplicate), instruction(.stringReplicate)])
        #expect((inty.stacks[.vecString]!.first as? VecStringItem)?.value == ["ant", "ant", "bee"])
        #expect((inty.stacks[.string]!.first as? StringItem)?.value == "xxy")
        #expect(inty.stacks[.vecInt]!.count == 1)
    }

    /// The counts are found by length, from the top of `.vecInt` down: one of
    /// another length is passed over and left.
    @Test func `the counts are the first vector of ints with as many elements`() {
        let found = Self.run([StringItem("ab"), VecIntItem([3, 1]), VecIntItem([9, 9, 9]),
                              instruction(.stringReplicate)])
        #expect((found.stacks[.string]!.first as? StringItem)?.value == "aaab")
        #expect(found.stacks[.vecInt]!.count == 2)
        let missed = Self.run([StringItem("ab"), VecIntItem([9, 9, 9]), instruction(.stringReplicate)])
        #expect(PredicateBehaviorTests.errorKinds(missed) == [.notFound])
        #expect(missed.stacks[.string]!.isEmpty, "a miss still takes the collection, as KeepWhere's does")
    }

    @Test func `on vecInt the counts are the top vector and the collection the first below of that length`() {
        // Written `v counts .vecIntReplicate`.
        let inty = Self.run([VecIntItem([10, 20, 30]), VecIntItem([7]), VecIntItem([0, 2, 1]),
                             instruction(.vecIntReplicate)])
        let left = inty.stacks[.vecInt]!.compactMap { ($0 as? VecIntItem)?.value }
        #expect(left == [[20, 20, 30], [0, 2, 1], [7]],
                "the result on top, the counts it read, and the one passed over")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `a result over the size limit is refused before it is built`() {
        let inty = Self.run([StringItem("ab"), VecIntItem([Int.max, Int.max]), instruction(.stringReplicate)])
        #expect(PredicateBehaviorTests.errorKinds(inty) == [.sizeRefusal])
        let together = Self.run([VecBoolItem([true, false]), VecIntItem([IteratorItem.collectionLimit, 1]),
                                 instruction(.vecBoolReplicate)])
        #expect(PredicateBehaviorTests.errorKinds(together) == [.sizeRefusal], "each count fits; their sum does not")
        #expect(together.stacks[.vecBool]!.isEmpty)
    }

    // MARK: - By one count

    @Test func `every element is repeated n times, in order`() {
        #expect(Self.text([StringItem("abc"), IntItem(2), instruction(.stringReplicateInt)]) == "aabbcc")
        let ints = Self.run([VecIntItem([4, 5]), IntItem(3), instruction(.vecIntReplicateInt)])
        #expect((ints.stacks[.vecInt]!.first as? VecIntItem)?.value == [4, 4, 4, 5, 5, 5])
        #expect(ints.stacks[.int]!.isEmpty, "the int is taken, as Repeat takes its own")
        #expect(Self.text([StringItem("abc"), IntItem(0), instruction(.stringReplicateInt)]) == "")
        #expect(Self.text([StringItem("abc"), IntItem(-2), instruction(.stringReplicateInt)]) == "")
    }

    @Test func `by one count each element is repeated, where Repeat repeats the whole`() {
        #expect(Self.text([StringItem("abc"), IntItem(2), instruction(.stringReplicateInt)]) == "aabbcc")
        #expect(Self.text([StringItem("abc"), IntItem(2), instruction(.stringRepeat)]) == "abcabc")
    }

    @Test func `by one count a result over the size limit is refused`() {
        let inty = Self.run([StringItem("ab"), IntItem(Int.max), instruction(.stringReplicateInt)])
        #expect(PredicateBehaviorTests.errorKinds(inty) == [.sizeRefusal])
    }

    // MARK: - What they record

    @Test func `the results replay from their cruxes, leaving nothing else`() {
        let byCounts = Self.run([VecStringItem(["ant", "bee"]), VecIntItem([2, 1]),
                                 instruction(.vecStringReplicate)])
        #expect(callString(topItem(byCounts, .vecString))
                == "( [\"ant\", \"bee\"] [2, 1] .vecStringReplicate 1 .vecIntPopItems )")
        #expect(PredicateBehaviorTests.replays(byCounts, .vecString))
        let onInts = Self.run([VecIntItem([10, 20]), VecIntItem([2, 1]), instruction(.vecIntReplicate)])
        #expect(PredicateBehaviorTests.replays(onInts, .vecInt))
        let byOne = Self.run([StringItem("ab"), IntItem(3), instruction(.stringReplicateInt)])
        #expect(callString(topItem(byOne, .string)) == "( \"ab\" 3 .stringReplicateInt )")
        #expect(PredicateBehaviorTests.replays(byOne, .string))
    }

    /// Every copy is the element that went in: taken out again, it is that
    /// element of the source, not an element of the replicated vector.
    @Test func `a copy taken out is the element of the source`() throws {
        let fed = Interpreter.recordingProvenance()
        fed.load(inputs: [.input(0): VecStringItem(["ant", "bee"])], constants: [:],
                 program: [instruction(.input(0)), VecIntItem([1, 2]), instruction(.vecStringReplicate), IntItem(2),
                           instruction(.vecStringNth)])
        fed.run(stepLimit: 1_000)
        let copy = try #require(fed.stacks[.string]!.first)
        #expect((copy as? StringItem)?.value == "bee", "position 2 of [ant, bee, bee]")
        let crux = copy.crux()
        #expect(crux.compactMap { $0.exactly(InstructionItem.self)?.value } == [.input(0), .vecStringNth],
                "\(CodeItem(crux).pretty())")
        #expect(crux.compactMap { $0.exactly(IntItem.self)?.value } == [1], "position 1 of the input")
    }

    // MARK: - In use

    /// Double Letters: every letter twice, every "!" three times, anything else
    /// once. The counts are 1, plus the letter mask, plus twice the "!" mask.
    @Test func `the counts of Double Letters as masks, then one replicate`() {
        let input = StringItem("a1!b")
        let program: [any Item] = [input]
            + instructions(.stringIsLetterEach, .vecIntFromVecBool)
            + [CharItem("!")] + instructions(.stringEqChar, .vecIntFromVecBool)
            + [IntItem(2)] + instructions(.vecIntMultiplyInt, .vecIntAdd)
            + [IntItem(1)] + instructions(.vecIntAddInt, .stringReplicate)
        let inty = Self.run(program)
        #expect((inty.stacks[.string]!.first as? StringItem)?.value == "aa1!!!bb")
        #expect(inty.stacks[.error]!.isEmpty)
    }
}
