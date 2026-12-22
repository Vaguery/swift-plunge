//
//  Fill Take Drop Tests.swift
//  PlungeTests
//
//  `Fill` (n copies of one value as a collection), and `.iteratorTake` and
//  `.iteratorDrop` (the next n emissions of an iterator, taken or skipped).
//

@testable import Plunge
import Testing

@Suite
struct FillTakeDropTests {

    static func run(_ program: [any Item]) -> Interpreter { FunctionInstructionTests.run(program) }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { FunctionInstructionTests.errorKinds(inty) }

    /// A walk over v with no body, unplayed: `v ( ) 0 0 true .iteratorFromVecInt`.
    static func walk(_ values: [Int], body: [any Item] = []) -> [any Item] {
        [VecIntItem(values), CodeItem(body), IntItem(0), IntItem(0), BoolItem(true),
         instruction(.iteratorFromVecInt)]
    }

    // MARK: - Fill

    @Test func `fill gives n copies of one value`() {
        let ints = Self.run([IntItem(7), IntItem(3), instruction(.vecIntFill)])
        #expect(stackString(ints, .vecInt) == "[ [7, 7, 7] ]", "the 7 written first, the count on top")
        #expect(stackString(ints, .int) == "[ ]", "both ints are taken")
        #expect(FunctionInstructionTests.replays(ints, .vecInt))
        #expect(stackString(Self.run([CharItem("x"), IntItem(2), instruction(.stringFill)]), .string)
                == #"[ "xx" ]"#)
        #expect(stackString(Self.run([BoolItem(true), IntItem(2), instruction(.vecBoolFill)]), .vecBool)
                == "[ [true, true] ]")
        #expect(stackString(Self.run([DoubleItem(1.5), IntItem(2), instruction(.vecDoubleFill)]), .vecDouble)
                == "[ [1.5, 1.5] ]")
        #expect(stackString(Self.run([StringItem("a"), IntItem(2), instruction(.vecStringFill)]), .vecString)
                == #"[ ["a", "a"] ]"#)
    }

    @Test func `a count of zero or less fills nothing, and one over the limit refuses`() {
        let none = Self.run([IntItem(7), IntItem(0), instruction(.vecIntFill)])
        #expect((none.stacks[.vecInt]!.first as? VecIntItem)?.value == [])
        let negative = Self.run([CharItem("x"), IntItem(-4), instruction(.stringFill)])
        #expect((negative.stacks[.string]!.first as? StringItem)?.value == "")
        let huge = Self.run([BoolItem(true), IntItem(Int.max), instruction(.vecBoolFill)])
        #expect(Self.errorKinds(huge) == [.sizeRefusal])
    }

    @Test func `fill is a one-element vector repeated`() {
        let filled = Self.run([IntItem(7), IntItem(3), instruction(.vecIntFill)])
        let repeated = Self.run([VecIntItem([7]), IntItem(3), instruction(.vecIntRepeat)])
        #expect(stackString(filled, .vecInt) == stackString(repeated, .vecInt))
    }

    // MARK: - Take

    @Test func `take gives the next n emissions and leaves the iterator past them`() throws {
        let inty = Self.run(Self.walk([10, 20, 30, 40]) + [IntItem(2), instruction(.iteratorTake)])
        #expect(stackString(inty, .vecInt) == "[ [10, 20] ]")
        #expect(stackString(inty, .int) == "[ ]", "the count is taken")
        #expect(inty.stacks[.error]!.isEmpty)
        let rest = try #require(inty.stacks[.iterator]!.first as? IteratorItem)
        #expect(rest.value == 2, "two passes taken")
        // Taking again carries on from there.
        let more = Self.run(Self.walk([10, 20, 30, 40]) + [IntItem(2), instruction(.iteratorTake), IntItem(1),
                                                            instruction(.iteratorTake)])
        #expect(stackString(more, .vecInt) == "[ [30] [10, 20] ]")
    }

    @Test func `taking the last emission ends the loop`() {
        let exact = Self.run(Self.walk([10, 20]) + [IntItem(2), instruction(.iteratorTake)])
        #expect(stackString(exact, .vecInt) == "[ [10, 20] ]")
        #expect(exact.stacks[.iterator]!.isEmpty)
        let over = Self.run(Self.walk([10, 20]) + [IntItem(9), instruction(.iteratorTake)])
        #expect(stackString(over, .vecInt) == "[ [10, 20] ]", "fewer when the loop ends first")
        #expect(over.stacks[.iterator]!.isEmpty)
        #expect(over.stacks[.error]!.isEmpty)
    }

    /// The emissions are taken as they are. The body stays with the iterator,
    /// and comes back to `.code` when the loop ends.
    @Test func `a body is not run, and returns to code when the loop ends`() {
        let body: [any Item] = [instruction(.intInc)]
        let part = Self.run(Self.walk([1, 2, 3], body: body) + [IntItem(2), instruction(.iteratorTake)])
        #expect(stackString(part, .vecInt) == "[ [1, 2] ]", "not incremented")
        #expect(part.stacks[.code]!.isEmpty && part.stacks[.iterator]!.count == 1)
        let all = Self.run(Self.walk([1, 2, 3], body: body) + [IntItem(3), instruction(.iteratorTake)])
        #expect(stackString(all, .vecInt) == "[ [1, 2, 3] ]")
        #expect(stackString(all, .code) == "[ ( .intInc ) ]")
    }

    @Test func `chars are taken as a string`() {
        let inty = Self.run([StringItem("hello"), CodeItem([]), IntItem(0), IntItem(0), BoolItem(true),
                             instruction(.iteratorFromString), IntItem(3), instruction(.iteratorTake)])
        #expect(stackString(inty, .string) == #"[ "hel" ]"#)
        #expect(inty.stacks[.iterator]!.count == 1)
    }

    /// An unfolding iterator never ends, so `.vecFromIterator` cannot drain it;
    /// a take reads as much as is wanted.
    @Test func `take reads a prefix of an endless iterator`() {
        let inty = Self.run([instruction(.intInc), IntItem(5), instruction(.iteratorUnfolding), IntItem(4),
                             instruction(.iteratorTake)])
        #expect(stackString(inty, .vecInt) == "[ [5, 6, 7, 8] ]")
        #expect(inty.stacks[.iterator]!.count == 1, "still going")
        let again = Self.run([instruction(.intInc), IntItem(5), instruction(.iteratorUnfolding), IntItem(4),
                              instruction(.iteratorTake), IntItem(2), instruction(.iteratorTake)])
        #expect(stackString(again, .vecInt) == "[ [9, 10] [5, 6, 7, 8] ]")
    }

    @Test func `take refuses a count below one or over the limit, handing the iterator back`() {
        for count in [0, -3] {
            let inty = Self.run(Self.walk([1, 2]) + [IntItem(count), instruction(.iteratorTake)])
            #expect(Self.errorKinds(inty) == [.emptyCollection], "n = \(count)")
            #expect(inty.stacks[.iterator]!.count == 1)
            #expect(inty.stacks[.vecInt]!.isEmpty)
        }
        let huge = Self.run(Self.walk([1, 2]) + [IntItem(Int.max), instruction(.iteratorTake)])
        #expect(Self.errorKinds(huge) == [.sizeRefusal])
        #expect(huge.stacks[.iterator]!.count == 1)
    }

    @Test func `the taken vector replays from its crux, leaving nothing else`() {
        let part = Self.run(Self.walk([10, 20, 30]) + [IntItem(2), instruction(.iteratorTake)])
        #expect(FunctionInstructionTests.replays(part, .vecInt))
        let all = Self.run(Self.walk([10, 20], body: [instruction(.intInc)]) + [IntItem(2),
                                                                                 instruction(.iteratorTake)])
        #expect(FunctionInstructionTests.replays(all, .vecInt))
    }

    // MARK: - Drop

    @Test func `drop skips the next n emissions`() {
        let inty = Self.run(Self.walk([10, 20, 30, 40]) + [IntItem(1), instruction(.iteratorDrop), IntItem(2),
                                                            instruction(.iteratorTake)])
        #expect(stackString(inty, .vecInt) == "[ [20, 30] ]")
        let none = Self.run(Self.walk([10, 20]) + [IntItem(-5), instruction(.iteratorDrop),
                                                    instruction(.vecFromIterator)])
        #expect(stackString(none, .vecInt) == "[ [10, 20] ]", "n of 0 or less skips none")
    }

    @Test func `dropping past the end ends the loop`() {
        let inty = Self.run(Self.walk([10, 20], body: [instruction(.intInc)]) + [IntItem(Int.max),
                                                                                 instruction(.iteratorDrop)])
        #expect(inty.stacks[.iterator]!.isEmpty)
        #expect(stackString(inty, .code) == "[ ( .intInc ) ]", "the body returns to code")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `drop and take together are a slice of what an iterator emits`() {
        let inty = Self.run([instruction(.intInc), IntItem(0), instruction(.iteratorUnfolding), IntItem(100),
                             instruction(.iteratorDrop), IntItem(3), instruction(.iteratorTake)])
        #expect(stackString(inty, .vecInt) == "[ [100, 101, 102] ]")
    }
}
