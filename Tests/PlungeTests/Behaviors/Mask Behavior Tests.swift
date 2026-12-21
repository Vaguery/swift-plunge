//
//  Mask Behavior Tests.swift
//  PlungeTests
//
//  A vector of bools as a mask over a collection (`Mask Behaviors.swift`): the
//  positions it marks, the elements it keeps, and how the mask is found.
//

@testable import Plunge
import Testing

@Suite
struct MaskBehaviorTests {

    static func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(program: program)
        inty.run(stepLimit: 1_000)
        return inty
    }


    // MARK: - Positions

    @Test func `a mask gives the positions of its true elements`() {
        let inty = Self.run([VecBoolItem([false, true, true, false, true]), instruction(.vecBoolIndicesOfTrue)])
        #expect((inty.stacks[.vecInt]!.first as? VecIntItem)?.value == [1, 2, 4])
        // A query: the mask is left.
        #expect(inty.stacks[.vecBool]!.count == 1)
        #expect(SequenceBehaviorTests.replays(inty, .vecInt))
    }

    @Test func `a mask with nothing true gives no positions`() {
        let none = Self.run([VecBoolItem([false, false]), instruction(.vecBoolIndicesOfTrue)])
        #expect((none.stacks[.vecInt]!.first as? VecIntItem)?.value == [])
        let empty = Self.run([VecBoolItem([]), instruction(.vecBoolIndicesOfTrue)])
        #expect((empty.stacks[.vecInt]!.first as? VecIntItem)?.value == [])
    }


    // MARK: - Keeping

    @Test func `keeping where a mask is true, for every collection`() {
        let mask = VecBoolItem([true, false, true])
        let ints = Self.run([mask, VecIntItem([5, 6, 7]), instruction(.vecIntKeepWhere)])
        #expect((ints.stacks[.vecInt]!.first as? VecIntItem)?.value == [5, 7])
        let doubles = Self.run([mask, VecDoubleItem([0.5, 1.5, 2.5]), instruction(.vecDoubleKeepWhere)])
        #expect((doubles.stacks[.vecDouble]!.first as? VecDoubleItem)?.value == [0.5, 2.5])
        let strings = Self.run([mask, VecStringItem(["ant", "bee", "cat"]), instruction(.vecStringKeepWhere)])
        #expect((strings.stacks[.vecString]!.first as? VecStringItem)?.value == ["ant", "cat"])
        let text = Self.run([mask, StringItem("abc"), instruction(.stringKeepWhere)])
        #expect((text.stacks[.string]!.first as? StringItem)?.value == "ac")
    }

    @Test func `keeping takes the collection and leaves the mask`() {
        let inty = Self.run([VecBoolItem([true, false, true]), VecIntItem([5, 6, 7]), instruction(.vecIntKeepWhere)])
        #expect(inty.stacks[.vecInt]!.count == 1)
        #expect((inty.stacks[.vecBool]!.first as? VecBoolItem)?.value == [true, false, true])
        #expect(inty.stacks[.vecBool]!.count == 1)
        #expect(inty.stacks[.error]!.isEmpty)
    }

    /// The maintainer's ruling (2026-12-18): the mask is read, so one mask keeps
    /// two collections that run in step in step.
    @Test func `one mask can be laid over several collections in turn`() {
        let inty = Self.run([VecBoolItem([true, false, true]), VecIntItem([5, 6, 7]), instruction(.vecIntKeepWhere),
                             VecStringItem(["ant", "bee", "cat"]), instruction(.vecStringKeepWhere)])
        #expect((inty.stacks[.vecInt]!.first as? VecIntItem)?.value == [5, 7])
        #expect((inty.stacks[.vecString]!.first as? VecStringItem)?.value == ["ant", "cat"])
        #expect(inty.stacks[.vecBool]!.count == 1)
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(SequenceBehaviorTests.replays(inty, .vecInt))
        #expect(SequenceBehaviorTests.replays(inty, .vecString))
    }

    @Test func `the order the two are pushed in does not matter across stacks`() {
        let inty = Self.run([VecIntItem([5, 6, 7]), VecBoolItem([true, false, true]), instruction(.vecIntKeepWhere)])
        #expect((inty.stacks[.vecInt]!.first as? VecIntItem)?.value == [5, 7])
    }

    @Test func `a mask of all false, or none, keeps nothing`() {
        let none = Self.run([VecBoolItem([false, false]), VecIntItem([5, 6]), instruction(.vecIntKeepWhere)])
        #expect((none.stacks[.vecInt]!.first as? VecIntItem)?.value == [])
        let empty = Self.run([VecBoolItem([]), StringItem(""), instruction(.stringKeepWhere)])
        #expect((empty.stacks[.string]!.first as? StringItem)?.value == "")
    }

    @Test(arguments: [PushInstruction.vecBoolKeepWhere, .vecIntKeepWhere, .vecDoubleKeepWhere,
                      .vecStringKeepWhere, .stringKeepWhere])
    func `what is kept replays from its crux`(keep: PushInstruction) throws {
        let collections: [PushInstruction: any Item] = [
            .vecBoolKeepWhere: VecBoolItem([false, true, true]), .vecIntKeepWhere: VecIntItem([5, 6, 7]),
            .vecDoubleKeepWhere: VecDoubleItem([0.5, 1.5, 2.5]),
            .vecStringKeepWhere: VecStringItem(["ant", "bee", "cat"]), .stringKeepWhere: StringItem("abc")
        ]
        let collection = try #require(collections[keep])
        let stack = try #require(PushStack.defaultStack(for: collection))
        // Written `v m`, which is the order that matters where both are vectors of bools.
        let inty = Self.run([collection, VecBoolItem([true, false, true]), instruction(keep)])
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(SequenceBehaviorTests.replays(inty, stack))
    }


    // MARK: - Finding the mask

    @Test func `the mask is the first vector of bools with the collection's length`() {
        // The top mask has two elements and is passed over and left.
        let inty = Self.run([VecBoolItem([true, false, true]), VecBoolItem([true, true]), VecIntItem([5, 6, 7]),
                             instruction(.vecIntKeepWhere)])
        #expect((inty.stacks[.vecInt]!.first as? VecIntItem)?.value == [5, 7])
        // Both masks are still there: the one passed over, and the one read.
        let masks = inty.stacks[.vecBool]!.compactMap { ($0 as? VecBoolItem)?.value }
        #expect(masks == [[true, true], [true, false, true]])
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(SequenceBehaviorTests.replays(inty, .vecInt))
    }

    @Test func `the collection is the anchor: the top one, whatever masks there are`() {
        // The top vector of ints has two elements, so the two-element mask is
        // found, though a three-element mask and vector are there too.
        let inty = Self.run([VecIntItem([5, 6, 7]), VecBoolItem([true, false, true]), VecBoolItem([false, true]),
                             VecIntItem([8, 9]), instruction(.vecIntKeepWhere)])
        let ints = inty.stacks[.vecInt]!.compactMap { ($0 as? VecIntItem)?.value }
        #expect(ints == [[9], [5, 6, 7]])
        let masks = inty.stacks[.vecBool]!.compactMap { ($0 as? VecBoolItem)?.value }
        #expect(masks == [[false, true], [true, false, true]])
    }

    @Test func `no mask of the collection's length is a miss, which takes the collection`() {
        let inty = Self.run([VecBoolItem([true, true]), VecIntItem([5, 6, 7]), instruction(.vecIntKeepWhere)])
        #expect((inty.stacks[.error]!.first as? ErrorItem)?.kind == .notFound)
        #expect(inty.stacks[.error]!.count == 1)
        // As the element-wise arithmetic takes its top vector on a miss.
        #expect(inty.stacks[.vecInt]!.isEmpty)
        #expect(inty.stacks[.vecBool]!.count == 1)
    }

    // Until 2026-12-18 these three were written mask first (`m v`), so on
    // `.vecBool` the collection was the top vector. The maintainer ruled the
    // collection first and the mask last (`v m`); the programs and the values
    // expected below follow that.

    @Test func `on vecBool the mask is the top vector and the collection the first below of its length`() {
        // Written `v m .vecBoolKeepWhere`. The vector of two between them is passed over and left.
        let inty = Self.run([VecBoolItem([true, true, false]), VecBoolItem([false, false]),
                             VecBoolItem([true, false, true]), instruction(.vecBoolKeepWhere)])
        // The result is on top, with the mask it read just beneath.
        let vectors = inty.stacks[.vecBool]!.compactMap { ($0 as? VecBoolItem)?.value }
        #expect(vectors == [[true, false], [true, false, true], [false, false]])
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `on vecBool what is kept replays from its crux`() {
        let inty = Self.run([VecBoolItem([true, true, false]), VecBoolItem([true, false, true]),
                             instruction(.vecBoolKeepWhere)])
        #expect(SequenceBehaviorTests.replays(inty, .vecBool))
    }

    @Test func `on vecBool a mask with no collection of its length is a miss that takes nothing`() {
        let inty = Self.run([VecBoolItem([true, true]), VecBoolItem([true, false, true]),
                             instruction(.vecBoolKeepWhere)])
        // The mask was only read, and nothing else was found to take.
        #expect(inty.stacks[.vecBool]!.count == 2)
        #expect((inty.stacks[.error]!.first as? ErrorItem)?.kind == .notFound)
    }

    // MARK: - Choosing between two

    @Test func `select takes the first-written collection where the mask is true`() {
        // `a b m`: a where true, b elsewhere, as `( then ) ( else ) .codeIf` reads. The mask is on a stack
        // of its own here, so when it was pushed makes no difference.
        let mask = VecBoolItem([true, false, true])
        let ints = Self.run([mask, VecIntItem([1, 2, 3]), VecIntItem([10, 20, 30]), instruction(.vecIntSelect)])
        #expect((ints.stacks[.vecInt]!.first as? VecIntItem)?.value == [1, 20, 3])
        let doubles = Self.run([mask, VecDoubleItem([1, 2, 3]), VecDoubleItem([0.5, 0.5, 0.5]),
                                instruction(.vecDoubleSelect)])
        #expect((doubles.stacks[.vecDouble]!.first as? VecDoubleItem)?.value == [1, 0.5, 3])
        let strings = Self.run([mask, VecStringItem(["a", "b", "c"]), VecStringItem(["x", "y", "z"]),
                                instruction(.vecStringSelect)])
        #expect((strings.stacks[.vecString]!.first as? VecStringItem)?.value == ["a", "y", "c"])
        let text = Self.run([mask, StringItem("abc"), StringItem("xyz"), instruction(.stringSelect)])
        #expect((text.stacks[.string]!.first as? StringItem)?.value == "ayc")
    }

    @Test func `select takes both collections and leaves the mask`() {
        let inty = Self.run([VecBoolItem([true, false]), VecIntItem([1, 2]), VecIntItem([10, 20]),
                             instruction(.vecIntSelect)])
        #expect(inty.stacks[.vecInt]!.count == 1)
        #expect((inty.stacks[.vecBool]!.first as? VecBoolItem)?.value == [true, false])
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(SequenceBehaviorTests.replays(inty, .vecInt))
    }

    @Test func `select finds its second collection and its mask by length`() {
        // A two-element vector and a two-element mask are passed over and left.
        let inty = Self.run([VecBoolItem([true, false, true]), VecBoolItem([true, true]),
                             VecIntItem([1, 2, 3]), VecIntItem([7, 7]), VecIntItem([10, 20, 30]),
                             instruction(.vecIntSelect)])
        let ints = inty.stacks[.vecInt]!.compactMap { ($0 as? VecIntItem)?.value }
        #expect(ints == [[1, 20, 3], [7, 7]])
        #expect(inty.stacks[.vecBool]!.count == 2)
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(SequenceBehaviorTests.replays(inty, .vecInt))
    }

    @Test func `select with no second collection or no mask of the length is a miss`() {
        let noPartner = Self.run([VecBoolItem([true, false, true]), VecIntItem([7, 7]), VecIntItem([10, 20, 30]),
                                  instruction(.vecIntSelect)])
        #expect((noPartner.stacks[.error]!.first as? ErrorItem)?.kind == .notFound)
        let noMask = Self.run([VecBoolItem([true, true]), VecIntItem([1, 2, 3]), VecIntItem([10, 20, 30]),
                               instruction(.vecIntSelect)])
        #expect((noMask.stacks[.error]!.first as? ErrorItem)?.kind == .notFound)
        #expect(noMask.stacks[.vecBool]!.count == 1)
    }

    @Test func `select on vectors of bools finds all three on one stack`() {
        // `a b m`: m on top, b below it, a below them. Element 0 is a's and element 1 is b's.
        let inty = Self.run([VecBoolItem([false, true]), VecBoolItem([true, true]), VecBoolItem([true, false]),
                             instruction(.vecBoolSelect)])
        let vectors = inty.stacks[.vecBool]!.compactMap { ($0 as? VecBoolItem)?.value }
        #expect(vectors == [[false, true], [true, false]])
        #expect(SequenceBehaviorTests.replays(inty, .vecBool))
    }

    @Test func `an element taken out of a selection is the element that went in`() {
        // Element 1 came from b, and element 0 from a; each replays on its own.
        let inty = Self.run([VecBoolItem([true, false]), VecIntItem([1, 2]), VecIntItem([10, 20]),
                             instruction(.vecIntSelect), IntItem(1), instruction(.vecIntNth)])
        #expect((inty.stacks[.int]!.first as? IntItem)?.value == 20)
        #expect(SequenceBehaviorTests.replays(inty, .int))
    }


    // MARK: - One value wherever the mask is true

    @Test func `set-where puts one value wherever the mask is true`() {
        let mask = VecBoolItem([true, false, true])
        let ints = Self.run([mask, VecIntItem([-4, 5, -6]), IntItem(0), instruction(.vecIntSetWhere)])
        #expect((ints.stacks[.vecInt]!.first as? VecIntItem)?.value == [0, 5, 0])
        let doubles = Self.run([mask, VecDoubleItem([1, 2, 3]), DoubleItem(0.5), instruction(.vecDoubleSetWhere)])
        #expect((doubles.stacks[.vecDouble]!.first as? VecDoubleItem)?.value == [0.5, 2, 0.5])
        let strings = Self.run([mask, VecStringItem(["a", "b", "c"]), StringItem("-"),
                                instruction(.vecStringSetWhere)])
        #expect((strings.stacks[.vecString]!.first as? VecStringItem)?.value == ["-", "b", "-"])
        let text = Self.run([mask, StringItem("abc"), CharItem("_"), instruction(.stringSetWhere)])
        #expect((text.stacks[.string]!.first as? StringItem)?.value == "_b_")
        // `v x m`: on `.vecBool` the mask is the top vector, left beneath the result.
        let bools = Self.run([VecBoolItem([true, true, true]), BoolItem(false), VecBoolItem([true, false, false]),
                              instruction(.vecBoolSetWhere)])
        #expect(bools.stacks[.vecBool]!.compactMap { ($0 as? VecBoolItem)?.value }
                == [[false, true, true], [true, false, false]])
        #expect(SequenceBehaviorTests.replays(bools, .vecBool))
    }

    @Test func `set-where takes the collection and the value, and leaves the mask`() {
        let inty = Self.run([VecBoolItem([true, false, true]), VecIntItem([-4, 5, -6]), IntItem(0),
                             instruction(.vecIntSetWhere)])
        #expect(inty.stacks[.vecInt]!.count == 1)
        #expect(inty.stacks[.int]!.isEmpty)
        #expect(inty.stacks[.vecBool]!.count == 1)
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(SequenceBehaviorTests.replays(inty, .vecInt))
    }

    @Test func `set-where finds its mask by the collection's length`() {
        let inty = Self.run([VecBoolItem([true, false, true]), VecBoolItem([true, true]), StringItem("abc"),
                             CharItem("_"), instruction(.stringSetWhere)])
        #expect((inty.stacks[.string]!.first as? StringItem)?.value == "_b_")
        #expect(inty.stacks[.vecBool]!.count == 2)
        #expect(SequenceBehaviorTests.replays(inty, .string))
        let miss = Self.run([VecBoolItem([true, true]), StringItem("abc"), CharItem("_"),
                             instruction(.stringSetWhere)])
        #expect((miss.stacks[.error]!.first as? ErrorItem)?.kind == .notFound)
    }

    @Test func `a mask made from a vector sets that vector's own elements`() {
        // Negative To Zero: the mask of negative elements, then 0 wherever it is true.
        let inty = Self.run([VecIntItem([3, -1, 4, -5]), IntItem(0), instruction(.vecIntLTInt),
                             instruction(.intPop), IntItem(0), instruction(.vecIntSetWhere)])
        #expect((inty.stacks[.vecInt]!.first as? VecIntItem)?.value == [3, 0, 4, 0])
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(SequenceBehaviorTests.replays(inty, .vecInt))
    }

    @Test func `values do not depend on recording`() {
        let program: [any Item] = [VecBoolItem([true, false, true]), VecBoolItem([true, true]),
                                   VecStringItem(["ant", "bee", "cat"]), instruction(.vecStringKeepWhere),
                                   instruction(.vecBoolIndicesOfTrue)]
        let on = Self.run(program)
        let off = Interpreter()
        off.load(program: program)
        off.run(stepLimit: 1_000)
        for stack in PushStack.allCases where stack != .function {
            #expect(stackString(on, stack) == stackString(off, stack), "\(stack)")
        }
    }
}
