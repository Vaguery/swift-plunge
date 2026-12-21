//
//  Collection Test Behavior Tests.swift
//  PlungeTests
//
//  The three tests of a whole collection: `AllEqual`, `IsDistinct` and
//  `IsSorted`, for the four vectors and strings.
//

@testable import Plunge
import Testing

@Suite
struct CollectionTestBehaviorTests {

    static func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(program: program)
        inty.run(stepLimit: 1_000)
        return inty
    }

    /// The bool a test of `collection` leaves.
    static func answer(_ collection: any Item, _ test: PushInstruction) -> Bool? {
        (run([collection, instruction(test)]).stacks[.bool]!.first as? BoolItem)?.value
    }

    static let prefixes = ["vecBool", "vecInt", "vecDouble", "vecString", "string"]

    static func named(_ prefix: String, _ suffix: String) -> PushInstruction {
        PushInstruction(rawValue: prefix + suffix)!
    }

    @Test func `the five collections have all three`() {
        #expect(Interpreter.collectionTestBehaviors.count == 15)
        for prefix in Self.prefixes {
            for suffix in ["AllEqual", "IsDistinct", "IsSorted"] {
                #expect(Interpreter.language[Self.named(prefix, suffix)] != nil)
            }
        }
    }

    // MARK: - AllEqual

    @Test func `all equal holds when every element is the first`() {
        #expect(Self.answer(VecIntItem([7, 7, 7]), .vecIntAllEqual) == true)
        #expect(Self.answer(VecIntItem([7, 7, 8]), .vecIntAllEqual) == false)
        #expect(Self.answer(VecBoolItem([false, false]), .vecBoolAllEqual) == true)
        #expect(Self.answer(VecBoolItem([false, true]), .vecBoolAllEqual) == false)
        #expect(Self.answer(VecDoubleItem([1.5, 1.5]), .vecDoubleAllEqual) == true)
        #expect(Self.answer(VecDoubleItem([1.5, 2.5]), .vecDoubleAllEqual) == false)
        #expect(Self.answer(VecStringItem(["ant", "ant"]), .vecStringAllEqual) == true)
        #expect(Self.answer(VecStringItem(["ant", "bee"]), .vecStringAllEqual) == false)
        #expect(Self.answer(StringItem("aaaa"), .stringAllEqual) == true)
        #expect(Self.answer(StringItem("aaab"), .stringAllEqual) == false)
    }

    // MARK: - IsDistinct

    @Test func `is distinct holds when no value occurs twice`() {
        #expect(Self.answer(VecIntItem([3, 1, 2]), .vecIntIsDistinct) == true)
        #expect(Self.answer(VecIntItem([3, 1, 3]), .vecIntIsDistinct) == false, "the repeat need not be a neighbor")
        #expect(Self.answer(VecBoolItem([true, false]), .vecBoolIsDistinct) == true)
        #expect(Self.answer(VecBoolItem([true, false, true]), .vecBoolIsDistinct) == false)
        #expect(Self.answer(VecDoubleItem([0.5, 1.5]), .vecDoubleIsDistinct) == true)
        #expect(Self.answer(VecDoubleItem([0.5, 0.5]), .vecDoubleIsDistinct) == false)
        #expect(Self.answer(VecStringItem(["ant", "bee"]), .vecStringIsDistinct) == true)
        #expect(Self.answer(VecStringItem(["ant", "bee", "ant"]), .vecStringIsDistinct) == false)
        #expect(Self.answer(StringItem("abc"), .stringIsDistinct) == true)
        #expect(Self.answer(StringItem("abca"), .stringIsDistinct) == false)
    }

    /// `IsDistinct` says whether `Distinct` would remove anything.
    @Test func `is distinct agrees with distinct`() {
        for values in [[Int](), [4], [4, 4], [1, 2, 3], [1, 2, 1], [5, 5, 5, 6]] {
            let deduped = Self.run([VecIntItem(values), instruction(.vecIntDistinct)])
            let kept = (deduped.stacks[.vecInt]!.first as? VecIntItem)?.value
            #expect(Self.answer(VecIntItem(values), .vecIntIsDistinct) == (kept == values), "\(values)")
        }
    }

    // MARK: - IsSorted

    @Test func `is sorted holds when no element is less than the one before`() {
        #expect(Self.answer(VecIntItem([1, 2, 9]), .vecIntIsSorted) == true)
        #expect(Self.answer(VecIntItem([1, 9, 2]), .vecIntIsSorted) == false)
        #expect(Self.answer(VecIntItem([9, 2, 1]), .vecIntIsSorted) == false, "descending is not sorted")
        #expect(Self.answer(VecBoolItem([false, false, true]), .vecBoolIsSorted) == true, "false before true")
        #expect(Self.answer(VecBoolItem([true, false]), .vecBoolIsSorted) == false)
        #expect(Self.answer(VecDoubleItem([-1.5, 0, 2.5]), .vecDoubleIsSorted) == true)
        #expect(Self.answer(VecDoubleItem([2.5, 0]), .vecDoubleIsSorted) == false)
        #expect(Self.answer(VecStringItem(["ant", "bee", "cat"]), .vecStringIsSorted) == true)
        #expect(Self.answer(VecStringItem(["bee", "ant"]), .vecStringIsSorted) == false)
        #expect(Self.answer(StringItem("abcz"), .stringIsSorted) == true)
        #expect(Self.answer(StringItem("abzc"), .stringIsSorted) == false)
    }

    @Test func `equal neighbors are in order`() {
        #expect(Self.answer(VecIntItem([1, 2, 2, 3]), .vecIntIsSorted) == true)
        #expect(Self.answer(StringItem("aabbb"), .stringIsSorted) == true)
        // Strictly ascending is the two tests together.
        #expect(Self.answer(VecIntItem([1, 2, 2, 3]), .vecIntIsDistinct) == false)
        #expect(Self.answer(VecIntItem([1, 2, 3]), .vecIntIsDistinct) == true)
    }

    /// `IsSorted` says whether `Sort` would change anything.
    @Test func `is sorted agrees with sort`() {
        for values in [[Int](), [4], [4, 4], [1, 2, 3], [1, 3, 2], [3, 2, 1], [2, 2, 1], [1, 1, 2, 2]] {
            let sorted = Self.run([VecIntItem(values), instruction(.vecIntSort)])
            let ordered = (sorted.stacks[.vecInt]!.first as? VecIntItem)?.value
            #expect(Self.answer(VecIntItem(values), .vecIntIsSorted) == (ordered == values), "\(values)")
        }
        for text in ["", "a", "abc", "acb", "Ba", "aB"] {
            let sorted = Self.run([StringItem(text), instruction(.stringSort)])
            let ordered = (sorted.stacks[.string]!.first as? StringItem)?.value
            #expect(Self.answer(StringItem(text), .stringIsSorted) == (ordered == text), "\(text)")
        }
    }

    // MARK: - Doubles

    /// As the rest of the language compares doubles: every NaN is the same NaN
    /// and comes after every number, and +0 equals −0.
    @Test func `doubles compare as the vector lookups and sorts compare them`() {
        #expect(Self.answer(VecDoubleItem([.nan, .nan]), .vecDoubleAllEqual) == true)
        #expect(Self.answer(VecDoubleItem([.nan, .nan]), .vecDoubleIsDistinct) == false)
        #expect(Self.answer(VecDoubleItem([0.0, -0.0]), .vecDoubleAllEqual) == true)
        #expect(Self.answer(VecDoubleItem([0.0, -0.0]), .vecDoubleIsDistinct) == false)
        #expect(Self.answer(VecDoubleItem([1, .infinity, .nan]), .vecDoubleIsSorted) == true)
        #expect(Self.answer(VecDoubleItem([.nan, 1]), .vecDoubleIsSorted) == false)
        #expect(Self.answer(VecDoubleItem([.nan, .nan]), .vecDoubleIsSorted) == true)
    }

    // MARK: - Shared

    @Test func `an empty collection and one element pass all three`() {
        let empties: [any Item] = [VecBoolItem([]), VecIntItem([]), VecDoubleItem([]), VecStringItem([]),
                                   StringItem("")]
        let singles: [any Item] = [VecBoolItem([true]), VecIntItem([5]), VecDoubleItem([.nan]),
                                   VecStringItem(["ant"]), StringItem("a")]
        for (index, prefix) in Self.prefixes.enumerated() {
            for suffix in ["AllEqual", "IsDistinct", "IsSorted"] {
                let test = Self.named(prefix, suffix)
                #expect(Self.answer(empties[index], test) == true, "\(test) of none")
                #expect(Self.answer(singles[index], test) == true, "\(test) of one")
            }
        }
    }

    @Test func `each test reads its collection and leaves it`() {
        let inty = Self.run([VecIntItem([1, 2, 2]), instruction(.vecIntAllEqual), instruction(.vecIntIsDistinct),
                             instruction(.vecIntIsSorted)])
        #expect((inty.stacks[.vecInt]!.first as? VecIntItem)?.value == [1, 2, 2])
        #expect(inty.stacks[.vecInt]!.count == 1)
        #expect(inty.stacks[.bool]!.compactMap { ($0 as? BoolItem)?.value } == [true, false, false],
                "sorted on top, then distinct, then all equal")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `with no collection a test waits as a bare function`() {
        let inty = Self.run([instruction(.stringIsSorted)])
        #expect(inty.stacks[.bool]!.isEmpty)
        #expect(PredicateBehaviorTests.errorKinds(inty) == [.missingArgument])
        #expect(inty.stacks[.function]!.count == 1)
    }

    /// The answer's crux reads the collection and clears it away, as a query's does.
    @Test func `the crux of an answer replays to the answer alone`() {
        let inty = Self.run([StringItem("abc"), instruction(.stringIsSorted)])
        let answer = inty.stacks[.bool]!.first!
        let replay = Interpreter()
        replay.load(program: answer.crux())
        replay.run(stepLimit: 1_000)
        #expect((replay.stacks[.bool]!.first as? BoolItem)?.value == true)
        #expect(replay.stacks[.string]!.isEmpty)
    }
}
