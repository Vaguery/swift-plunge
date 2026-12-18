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
        let inty = Self.run([VecBoolItem([true, false, true]), collection, instruction(keep)])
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

    @Test func `on vecBool the mask is the first one below the top of the same length`() {
        // Written mask first: `m v .vecBoolKeepWhere`.
        let inty = Self.run([VecBoolItem([true, false, true]), VecBoolItem([false, true, true]),
                             instruction(.vecBoolKeepWhere)])
        // The result is on top, with the mask it read just beneath.
        let vectors = inty.stacks[.vecBool]!.compactMap { ($0 as? VecBoolItem)?.value }
        #expect(vectors == [[false, true], [true, false, true]])
        #expect(SequenceBehaviorTests.replays(inty, .vecBool))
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
