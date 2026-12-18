//
//  Index Vector Behavior Tests.swift
//  PlungeTests
//
//  Positions as vectors of ints (`Index Vector Behaviors.swift`).
//

@testable import Plunge
import Testing

@Suite
struct IndexVectorBehaviorTests {

    static func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(program: program)
        inty.run(stepLimit: 1_000)
        return inty
    }

    /// The top vector of ints after running `program`.
    static func positions(_ program: [any Item]) -> [Int]? {
        (run(program).stacks[.vecInt]!.first as? VecIntItem)?.value
    }


    // MARK: - Every position

    @Test func `every position of a collection`() {
        #expect(Self.positions([VecBoolItem([true, false, true]), instruction(.vecBoolIndices)]) == [0, 1, 2])
        #expect(Self.positions([VecIntItem([7, 7, 9, 2]), instruction(.vecIntIndices)]) == [0, 1, 2, 3])
        #expect(Self.positions([VecDoubleItem([0.5]), instruction(.vecDoubleIndices)]) == [0])
        #expect(Self.positions([VecStringItem(["a", "b"]), instruction(.vecStringIndices)]) == [0, 1])
        #expect(Self.positions([StringItem("héllo"), instruction(.stringIndices)]) == [0, 1, 2, 3, 4])
    }

    @Test func `an empty collection has no positions`() {
        #expect(Self.positions([VecStringItem([]), instruction(.vecStringIndices)]) == [])
        #expect(Self.positions([StringItem(""), instruction(.stringIndices)]) == [])
    }

    @Test func `the positions of a vector of ints land above it, and replay`() {
        let inty = Self.run([VecIntItem([7, 9]), instruction(.vecIntIndices)])
        let vectors = inty.stacks[.vecInt]!.compactMap { ($0 as? VecIntItem)?.value }
        #expect(vectors == [[0, 1], [7, 9]])
        #expect(SequenceBehaviorTests.replays(inty, .vecInt))
    }


    // MARK: - Every position of a value

    @Test func `every position of a value`() {
        #expect(Self.positions([VecIntItem([7, 2, 7, 7]), IntItem(7), instruction(.vecIntIndicesOf)]) == [0, 2, 3])
        #expect(Self.positions([VecBoolItem([true, false, true]), BoolItem(false),
                                instruction(.vecBoolIndicesOf)]) == [1])
        #expect(Self.positions([VecStringItem(["a", "b", "a"]), StringItem("a"),
                                instruction(.vecStringIndicesOf)]) == [0, 2])
        #expect(Self.positions([StringItem("banana"), CharItem("a"), instruction(.stringIndicesOf)]) == [1, 3, 5])
    }

    @Test func `a value that is absent is nowhere, not a miss`() {
        let inty = Self.run([VecIntItem([7, 2]), IntItem(5), instruction(.vecIntIndicesOf)])
        #expect((inty.stacks[.vecInt]!.first as? VecIntItem)?.value == [])
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(Self.positions([StringItem(""), CharItem("a"), instruction(.stringIndicesOf)]) == [])
    }

    @Test func `positions of a double follow the vectors' equality`() {
        // Every NaN is one value, so a NaN can be found.
        #expect(Self.positions([VecDoubleItem([.nan, 1, .nan]), VecDoubleItem([.nan]), IntItem(0),
                                instruction(.vecDoubleNth), instruction(.vecDoubleIndicesOf)]) == [0, 2])
        #expect(Self.positions([VecDoubleItem([0.5, 1.5, 0.5]), DoubleItem(0.5),
                                instruction(.vecDoubleIndicesOf)]) == [0, 2])
    }

    @Test func `finding every position leaves both arguments, and replays`() {
        let inty = Self.run([StringItem("banana"), CharItem("a"), instruction(.stringIndicesOf)])
        #expect((inty.stacks[.string]!.first as? StringItem)?.value == "banana")
        #expect(inty.stacks[.char]!.count == 1)
        #expect(SequenceBehaviorTests.replays(inty, .vecInt))
        let ints = Self.run([VecIntItem([7, 2, 7]), IntItem(7), instruction(.vecIntIndicesOf)])
        let vectors = ints.stacks[.vecInt]!.compactMap { ($0 as? VecIntItem)?.value }
        #expect(vectors == [[0, 2], [7, 2, 7]])
        #expect(ints.stacks[.int]!.count == 1)
        #expect(SequenceBehaviorTests.replays(ints, .vecInt))
    }

    @Test func `the positions of true are the positions a mask marks`() {
        let mask = VecBoolItem([false, true, true, false])
        #expect(Self.positions([mask, BoolItem(true), instruction(.vecBoolIndicesOf)])
                == Self.positions([mask, instruction(.vecBoolIndicesOfTrue)]))
    }


    // MARK: - Gathering

    @Test func `gather takes the elements at the positions, in the positions' order`() {
        let where_ = VecIntItem([2, 0, 0])
        let bools = Self.run([VecBoolItem([true, false, false]), where_, instruction(.vecBoolGather)])
        #expect((bools.stacks[.vecBool]!.first as? VecBoolItem)?.value == [false, true, true])
        let doubles = Self.run([VecDoubleItem([0.5, 1.5, 2.5]), where_, instruction(.vecDoubleGather)])
        #expect((doubles.stacks[.vecDouble]!.first as? VecDoubleItem)?.value == [2.5, 0.5, 0.5])
        let strings = Self.run([VecStringItem(["ant", "bee", "cat"]), where_, instruction(.vecStringGather)])
        #expect((strings.stacks[.vecString]!.first as? VecStringItem)?.value == ["cat", "ant", "ant"])
        let text = Self.run([StringItem("abc"), where_, instruction(.stringGather)])
        #expect((text.stacks[.string]!.first as? StringItem)?.value == "caa")
    }

    @Test func `the result is as long as the positions, not as the collection`() {
        let longer = Self.run([StringItem("ab"), VecIntItem([0, 1, 0, 1, 0]), instruction(.stringGather)])
        #expect((longer.stacks[.string]!.first as? StringItem)?.value == "ababa")
        let none = Self.run([StringItem("ab"), VecIntItem([]), instruction(.stringGather)])
        #expect((none.stacks[.string]!.first as? StringItem)?.value == "")
        #expect(none.stacks[.error]!.isEmpty)
    }

    @Test func `gather takes the collection and leaves the positions`() {
        let inty = Self.run([VecStringItem(["ant", "bee"]), VecIntItem([1, 0]), instruction(.vecStringGather)])
        #expect(inty.stacks[.vecString]!.count == 1)
        #expect((inty.stacks[.vecInt]!.first as? VecIntItem)?.value == [1, 0])
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `one vector of positions reorders several collections the same way`() {
        let inty = Self.run([VecStringItem(["ant", "bee", "cat"]), VecDoubleItem([0.5, 1.5, 2.5]),
                             VecIntItem([2, 1, 0]), instruction(.vecStringGather), instruction(.vecDoubleGather)])
        #expect((inty.stacks[.vecString]!.first as? VecStringItem)?.value == ["cat", "bee", "ant"])
        #expect((inty.stacks[.vecDouble]!.first as? VecDoubleItem)?.value == [2.5, 1.5, 0.5])
        #expect(inty.stacks[.vecInt]!.count == 1)
    }

    @Test func `on vecInt the positions are the top vector and the collection the next`() {
        // Written `v p .vecIntGather`.
        let inty = Self.run([VecIntItem([10, 20, 30]), VecIntItem([2, 0, 0]), instruction(.vecIntGather)])
        // The result is on top, with the positions it read just beneath.
        let vectors = inty.stacks[.vecInt]!.compactMap { ($0 as? VecIntItem)?.value }
        #expect(vectors == [[30, 10, 10], [2, 0, 0]])
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `a position out of range is clamped, as an index is`() {
        let inty = Self.run([StringItem("abc"), VecIntItem([-5, 99, 1]), instruction(.stringGather)])
        #expect((inty.stacks[.string]!.first as? StringItem)?.value == "acb")
    }

    @Test func `gathering from an empty collection refuses, unless no position is asked for`() {
        let refused = Self.run([VecDoubleItem([]), VecIntItem([0]), instruction(.vecDoubleGather)])
        #expect((refused.stacks[.error]!.first as? ErrorItem)?.kind == .emptyCollection)
        // The collection is taken, as `.vecDoubleNth` takes the one it refuses; the positions are left.
        #expect(refused.stacks[.vecDouble]!.isEmpty)
        #expect(refused.stacks[.vecInt]!.count == 1)
        let nothing = Self.run([VecDoubleItem([]), VecIntItem([]), instruction(.vecDoubleGather)])
        #expect((nothing.stacks[.vecDouble]!.first as? VecDoubleItem)?.value == [])
        #expect(nothing.stacks[.error]!.isEmpty)
    }

    @Test func `gather with no positions to read does nothing`() {
        let inty = Self.run([StringItem("abc"), instruction(.stringGather)])
        #expect((inty.stacks[.string]!.first as? StringItem)?.value == "abc")
        #expect((inty.stacks[.error]!.first as? ErrorItem)?.kind == .missingArgument)
    }

    @Test(arguments: [PushInstruction.vecBoolGather, .vecIntGather, .vecDoubleGather, .vecStringGather,
                      .stringGather])
    func `what is gathered replays from its crux`(gather: PushInstruction) throws {
        let collections: [PushInstruction: any Item] = [
            .vecBoolGather: VecBoolItem([false, true, true]), .vecIntGather: VecIntItem([5, 6, 7]),
            .vecDoubleGather: VecDoubleItem([0.5, 1.5, 2.5]),
            .vecStringGather: VecStringItem(["ant", "bee", "cat"]), .stringGather: StringItem("abc")
        ]
        let collection = try #require(collections[gather])
        let stack = try #require(PushStack.defaultStack(for: collection))
        let inty = Self.run([collection, VecIntItem([2, 2, 0]), instruction(gather)])
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(SequenceBehaviorTests.replays(inty, stack))
    }

    @Test func `an element taken out of a gathering is the element that went in`() {
        // Element 0 of the result is element 2 of the vector; it replays on its own.
        let inty = Self.run([VecIntItem([10, 20, 30]), VecIntItem([2, 0]), instruction(.vecIntGather),
                             IntItem(0), instruction(.vecIntNth)])
        #expect((inty.stacks[.int]!.first as? IntItem)?.value == 30)
        #expect(SequenceBehaviorTests.replays(inty, .int))
    }


    // MARK: - Grading and ranking

    @Test func `the grade is the positions that would sort`() {
        #expect(Self.positions([VecIntItem([30, 10, 20]), instruction(.vecIntGrade)]) == [1, 2, 0])
        #expect(Self.positions([VecDoubleItem([2.5, -1.0, 0.5]), instruction(.vecDoubleGrade)]) == [1, 2, 0])
        #expect(Self.positions([VecStringItem(["cat", "ant", "bee"]), instruction(.vecStringGrade)]) == [1, 2, 0])
        #expect(Self.positions([VecBoolItem([true, false, true]), instruction(.vecBoolGrade)]) == [1, 0, 2])
        #expect(Self.positions([StringItem("cab"), instruction(.stringGrade)]) == [1, 2, 0])
    }

    @Test func `the rank is each element's place in the sorted order`() {
        #expect(Self.positions([VecIntItem([30, 10, 20]), instruction(.vecIntRank)]) == [2, 0, 1])
        #expect(Self.positions([VecDoubleItem([2.5, -1.0, 0.5]), instruction(.vecDoubleRank)]) == [2, 0, 1])
        #expect(Self.positions([VecStringItem(["cat", "ant", "bee"]), instruction(.vecStringRank)]) == [2, 0, 1])
        #expect(Self.positions([VecBoolItem([true, false, true]), instruction(.vecBoolRank)]) == [1, 0, 2])
        #expect(Self.positions([StringItem("cab"), instruction(.stringRank)]) == [2, 0, 1])
    }

    @Test func `equal elements keep their order, and no two share a rank`() {
        #expect(Self.positions([VecIntItem([5, 5, 3]), instruction(.vecIntGrade)]) == [2, 0, 1])
        #expect(Self.positions([VecIntItem([5, 5, 3]), instruction(.vecIntRank)]) == [1, 2, 0])
    }

    @Test func `grading and ranking nothing give nothing`() {
        #expect(Self.positions([VecStringItem([]), instruction(.vecStringGrade)]) == [])
        #expect(Self.positions([StringItem(""), instruction(.stringRank)]) == [])
    }

    @Test func `grading and ranking take the collection`() {
        let graded = Self.run([VecStringItem(["b", "a"]), instruction(.vecStringGrade)])
        #expect(graded.stacks[.vecString]!.isEmpty)
        // On `.vecInt` the positions replace the vector they were made from.
        let ranked = Self.run([VecIntItem([30, 10, 20]), instruction(.vecIntRank)])
        #expect(ranked.stacks[.vecInt]!.count == 1)
        #expect(ranked.stacks[.error]!.isEmpty)
    }

    /// The law that makes a grade worth having, run for every collection.
    @Test(arguments: [
        (PushInstruction.vecBoolGrade, PushInstruction.vecBoolGather, PushInstruction.vecBoolSort),
        (.vecIntGrade, .vecIntGather, .vecIntSort), (.vecDoubleGrade, .vecDoubleGather, .vecDoubleSort),
        (.vecStringGrade, .vecStringGather, .vecStringSort), (.stringGrade, .stringGather, .stringSort)
    ])
    func `gathering a collection at its own grade sorts it`(
        grade: PushInstruction, gather: PushInstruction, sort: PushInstruction
    ) throws {
        let collections: [PushInstruction: any Item] = [
            .vecBoolGrade: VecBoolItem([true, false, true, false]), .vecIntGrade: VecIntItem([3, -1, 3, 0]),
            .vecDoubleGrade: VecDoubleItem([2.5, -1.0, 2.5, 0.0]),
            .vecStringGrade: VecStringItem(["cat", "ant", "cat", "bee"]), .stringGrade: StringItem("banana")
        ]
        let collection = try #require(collections[grade])
        let stack = try #require(PushStack.defaultStack(for: collection))
        // `v v .xGrade .xGather`: the copy is graded, and the original gathered at the grade.
        let gathered = Self.run([collection, collection, instruction(grade), instruction(gather)])
        let sorted = Self.run([collection, instruction(sort)])
        let result = try #require(gathered.stacks[stack]!.first)
        #expect(result.isEqual(to: try #require(sorted.stacks[stack]!.first)))
        #expect(gathered.stacks[.error]!.isEmpty)
        #expect(SequenceBehaviorTests.replays(gathered, stack))
    }

    @Test func `one vector sorted by another`() {
        // The names in order of their scores: grade the scores, gather the names.
        let inty = Self.run([VecStringItem(["ant", "bee", "cat"]), VecDoubleItem([2.5, 0.5, 1.5]),
                             instruction(.vecDoubleGrade), instruction(.vecStringGather)])
        #expect((inty.stacks[.vecString]!.first as? VecStringItem)?.value == ["bee", "cat", "ant"])
        #expect(SequenceBehaviorTests.replays(inty, .vecString))
    }

    @Test func `the grade of a grade is the rank`() {
        let twice = Self.positions([VecIntItem([30, 10, 20, 10]), instruction(.vecIntGrade), instruction(.vecIntGrade)])
        #expect(twice == Self.positions([VecIntItem([30, 10, 20, 10]), instruction(.vecIntRank)]))
    }

    @Test func `a grade and a rank replay from their cruxes`() {
        #expect(SequenceBehaviorTests.replays(Self.run([VecStringItem(["b", "a"]), instruction(.vecStringGrade)]),
                                              .vecInt))
        #expect(SequenceBehaviorTests.replays(Self.run([StringItem("cab"), instruction(.stringRank)]), .vecInt))
    }
}
