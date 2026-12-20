//
//  Tally Behavior Tests.swift
//  PlungeTests
//
//  How many of each: of several keys (`OccurrencesOfAll`, for the five
//  collections) and of every number from 0 up (`.vecIntTally`).
//  `Instruction Lift Tests` runs each `OccurrencesOfAll` against its scalar.
//

@testable import Plunge
import Testing

@Suite
struct TallyBehaviorTests {

    static func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(program: program)
        inty.run(stepLimit: 1_000)
        return inty
    }

    /// The top vector of ints after running `program`.
    static func counts(_ program: [any Item]) -> [Int]? {
        (run(program).stacks[.vecInt]!.first as? VecIntItem)?.value
    }

    // MARK: - Of several keys

    @Test func `how many times each key occurs, in the keys' order`() {
        #expect(Self.counts([StringItem("banana"), StringItem("nab"), instruction(.stringOccurrencesOfAll)])
                == [2, 3, 1])
        #expect(Self.counts([VecStringItem(["ant", "bee", "ant"]), VecStringItem(["bee", "ant"]),
                             instruction(.vecStringOccurrencesOfAll)]) == [1, 2])
        #expect(Self.counts([VecBoolItem([true, true, false]), VecBoolItem([false, true]),
                             instruction(.vecBoolOccurrencesOfAll)]) == [1, 2])
        #expect(Self.counts([VecDoubleItem([0.5, 1.5, 0.5]), VecDoubleItem([0.5, 2.5]),
                             instruction(.vecDoubleOccurrencesOfAll)]) == [2, 0])
        #expect(Self.counts([VecIntItem([7, 7, 9, 2]), VecIntItem([9, 7]), instruction(.vecIntOccurrencesOfAll)])
                == [1, 2])
    }

    @Test func `an absent key counts 0, and it never refuses`() {
        let inty = Self.run([StringItem("banana"), StringItem("xyz"), instruction(.stringOccurrencesOfAll)])
        #expect((inty.stacks[.vecInt]!.first as? VecIntItem)?.value == [0, 0, 0])
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(Self.counts([StringItem(""), StringItem("ab"), instruction(.stringOccurrencesOfAll)]) == [0, 0])
        #expect(Self.counts([StringItem("banana"), StringItem(""), instruction(.stringOccurrencesOfAll)]) == [])
    }

    @Test func `a key written twice is counted twice`() {
        #expect(Self.counts([StringItem("banana"), StringItem("aa"), instruction(.stringOccurrencesOfAll)])
                == [3, 3])
    }

    @Test func `it reads the collection and the keys, and leaves both`() {
        let inty = Self.run([StringItem("banana"), StringItem("nab"), instruction(.stringOccurrencesOfAll)])
        #expect(stackString(inty, .string) == "[ \"nab\" \"banana\" ]")
        #expect(callString(topItem(inty, .vecInt))
                == "( \"banana\" \"nab\" .stringOccurrencesOfAll 2 .stringPopItems )")
        #expect(PredicateBehaviorTests.replays(inty, .vecInt))
    }

    @Test func `on vecInt the keys are the top vector and the collection the next`() {
        // Written `v keys .vecIntOccurrencesOfAll`.
        let inty = Self.run([VecIntItem([7, 7, 9, 2]), VecIntItem([9, 7]), instruction(.vecIntOccurrencesOfAll)])
        let left = inty.stacks[.vecInt]!.compactMap { ($0 as? VecIntItem)?.value }
        #expect(left == [[1, 2], [9, 7], [7, 7, 9, 2]], "the counts on top, both arguments beneath")
        // The counts' crux clears both vectors it read from under its result.
        let fresh = Self.run(topItem(inty, .vecInt).crux())
        #expect(fresh.stacks[.vecInt]!.compactMap { ($0 as? VecIntItem)?.value } == [[1, 2]])
        #expect(fresh.stacks[.error]!.isEmpty)
    }

    @Test func `every NaN is one value, as wherever a vector's elements are compared`() {
        #expect(Self.counts([VecDoubleItem([.nan, 1.0, .nan]), VecDoubleItem([.nan, 1.0]),
                             instruction(.vecDoubleOccurrencesOfAll)]) == [2, 1])
    }

    /// Two tallies over the same keys are the same length, so they pair. The
    /// letters two words share, counted with repeats, are the sum of the
    /// smaller count of each letter.
    @Test func `two tallies over one alphabet line up for a pairwise minimum`() {
        let alphabet = StringItem("abcdefghijklmnopqrstuvwxyz")
        let inty = Self.run([StringItem("banana"), alphabet, instruction(.stringOccurrencesOfAll),
                             StringItem("cabana"), alphabet, instruction(.stringOccurrencesOfAll),
                             instruction(.vecIntMinPairwise), instruction(.vecIntSum)])
        #expect(stackString(inty, .int) == "[ 5 ]", "three a's, one b and one n")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    // MARK: - Of every number from 0 up

    @Test func `a tally counts each of 0 up to the largest element`() {
        #expect(Self.counts([VecIntItem([2, 0, 2, 2]), instruction(.vecIntTally)]) == [1, 0, 3])
        #expect(Self.counts([VecIntItem([0]), instruction(.vecIntTally)]) == [1])
        #expect(Self.counts([VecIntItem([3]), instruction(.vecIntTally)]) == [0, 0, 0, 1])
    }

    @Test func `a negative element is not counted`() {
        #expect(Self.counts([VecIntItem([-1, 2, -5, 0]), instruction(.vecIntTally)]) == [1, 0, 1])
        #expect(Self.counts([VecIntItem([-1, -5]), instruction(.vecIntTally)]) == [], "nothing from 0 up")
        #expect(Self.counts([VecIntItem([]), instruction(.vecIntTally)]) == [])
    }

    @Test func `a tally takes its vector and records the one call`() {
        let inty = Self.run([VecIntItem([2, 0, 2]), instruction(.vecIntTally)])
        #expect(inty.stacks[.vecInt]!.count == 1)
        #expect(callString(topItem(inty, .vecInt)) == "( [2, 0, 2] .vecIntTally )")
        #expect(PredicateBehaviorTests.replays(inty, .vecInt))
    }

    @Test func `a tally longer than the size limit is refused`() {
        let inty = Self.run([VecIntItem([1, IteratorItem.collectionLimit]), instruction(.vecIntTally)])
        #expect(PredicateBehaviorTests.errorKinds(inty) == [.sizeRefusal])
        let largest = Self.run([VecIntItem([Int.max]), instruction(.vecIntTally)])
        #expect(PredicateBehaviorTests.errorKinds(largest) == [.sizeRefusal])
    }

    @Test func `a tally is the count of each key from 0 to the largest`() {
        let v = VecIntItem([4, 1, 1, 0, 4, 4])
        let byKeys = Self.counts([v, IntItem(0), IntItem(5), instruction(.vecIntRange),
                                  instruction(.vecIntOccurrencesOfAll)])
        #expect(Self.counts([v, instruction(.vecIntTally)]) == byKeys)
        #expect(byKeys == [1, 2, 0, 0, 3])
    }

    /// The inverse of replicate: the positions of a tally, each repeated by its
    /// count, are the vector sorted.
    @Test func `replicating a tally's positions by the tally gives the vector sorted`() {
        let inty = Self.run([VecIntItem([4, 1, 1, 0, 4, 4]), instruction(.vecIntTally), instruction(.vecIntIndices),
                             instruction(.vecIntSwap), instruction(.vecIntReplicate)])
        #expect((inty.stacks[.vecInt]!.first as? VecIntItem)?.value == [0, 1, 1, 4, 4, 4])
        #expect(inty.stacks[.error]!.isEmpty)
    }
}
