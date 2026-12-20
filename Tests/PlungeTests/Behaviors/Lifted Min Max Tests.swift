//
//  Lifted Min Max Tests.swift
//  PlungeTests
//
//  The smaller or the larger of every element and one scalar, and of the
//  matching elements of two vectors. `Instruction Lift Tests` runs each against
//  its scalar; these are the cases that suite's samples do not reach.
//

@testable import Plunge
import Testing

@Suite
struct LiftedMinMaxTests {

    static func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(program: program)
        inty.run(stepLimit: 10_000)
        return inty
    }

    // MARK: - With one scalar

    @Test func `every element against one int`() {
        let raised = Self.run([VecIntItem([-3, 0, 4, -1]), IntItem(0), instruction(.vecIntMaxInt)])
        #expect(stackString(raised, .vecInt) == "[ [0, 0, 4, 0] ]", "Negative To Zero")
        #expect(stackString(raised, .int) == "[ ]", "the int is taken, as .vecIntAddInt takes its own")
        let capped = Self.run([VecIntItem([-3, 0, 4, 9]), IntItem(4), instruction(.vecIntMinInt)])
        #expect(stackString(capped, .vecInt) == "[ [-3, 0, 4, 4] ]")
        #expect(callString(topItem(capped, .vecInt)) == "( [-3, 0, 4, 9] 4 .vecIntMinInt )")
        #expect(PredicateBehaviorTests.replays(capped, .vecInt))
    }

    @Test func `a MaxInt and then a MinInt hold every element inside a range`() {
        let inty = Self.run([VecIntItem([-7, 2, 5, 40]), IntItem(0), instruction(.vecIntMaxInt), IntItem(10),
                             instruction(.vecIntMinInt)])
        #expect(stackString(inty, .vecInt) == "[ [0, 2, 5, 10] ]")
        #expect(PredicateBehaviorTests.replays(inty, .vecInt))
    }

    @Test func `every element against one double`() {
        let inty = Self.run([VecDoubleItem([-1.5, 0.25, 3.0]), DoubleItem(0.5), instruction(.vecDoubleMaxDouble)])
        #expect(stackString(inty, .vecDouble) == "[ [0.5, 0.5, 3.0] ]")
        let capped = Self.run([VecDoubleItem([-1.5, 0.25, 3.0]), DoubleItem(0.5), instruction(.vecDoubleMinDouble)])
        #expect(stackString(capped, .vecDouble) == "[ [-1.5, 0.25, 0.5] ]")
        #expect(PredicateBehaviorTests.replays(capped, .vecDouble))
    }

    @Test func `an empty vector gives an empty vector, and takes the scalar`() {
        let inty = Self.run([VecIntItem([]), IntItem(3), instruction(.vecIntMaxInt)])
        #expect(stackString(inty, .vecInt) == "[ «vecInt []» ]", "an empty vector prints with its type")
        #expect(stackString(inty, .int) == "[ ]")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    // MARK: - Pairwise

    @Test func `the matching elements of two vectors of ints`() {
        let larger = Self.run([VecIntItem([5, -2, 9]), VecIntItem([3, -2, 14]), instruction(.vecIntMaxPairwise)])
        #expect(stackString(larger, .vecInt) == "[ [5, -2, 14] ]")
        #expect(callString(topItem(larger, .vecInt)) == "( [5, -2, 9] [3, -2, 14] .vecIntMaxPairwise )")
        let smaller = Self.run([VecIntItem([5, -2, 9]), VecIntItem([3, -2, 14]), instruction(.vecIntMinPairwise)])
        #expect(stackString(smaller, .vecInt) == "[ [3, -2, 9] ]")
        #expect(PredicateBehaviorTests.replays(smaller, .vecInt))
    }

    @Test func `the matching elements of two vectors of doubles`() {
        let larger = Self.run([VecDoubleItem([0.5, 2.5]), VecDoubleItem([2.0, 0.5]),
                               instruction(.vecDoubleMaxPairwise)])
        #expect(stackString(larger, .vecDouble) == "[ [2.0, 2.5] ]")
        let smaller = Self.run([VecDoubleItem([0.5, 2.5]), VecDoubleItem([2.0, 0.5]),
                                instruction(.vecDoubleMinPairwise)])
        #expect(stackString(smaller, .vecDouble) == "[ [0.5, 0.5] ]")
    }

    /// The partner is the first vector below the top of the same length, as for
    /// `.vecIntAdd`: one of another length in between is passed over and left.
    @Test func `the pair is found by equal length, and a vector with no partner is a miss`() {
        let found = Self.run([VecIntItem([1, 8]), VecIntItem([0, 0, 0]), VecIntItem([4, 2]),
                              instruction(.vecIntMaxPairwise)])
        #expect(stackString(found, .vecInt) == "[ [4, 8] [0, 0, 0] ]")
        let missed = Self.run([VecIntItem([1, 8, 3]), VecIntItem([4, 2]), instruction(.vecIntMaxPairwise)])
        #expect(PredicateBehaviorTests.errorKinds(missed) == [.notFound])
    }

    // MARK: - What a vector holds that a scalar does not

    /// As wherever a vector's elements are ordered, a NaN is one value above
    /// every number, whichever side it is on.
    @Test func `a NaN counts as greater than every number`() {
        let nan = Double.nan
        func elements(_ program: [any Item]) -> [String] {
            (Self.run(program).stacks[.vecDouble]!.first as? VecDoubleItem)?.value.map { "\($0)" } ?? []
        }
        #expect(elements([VecDoubleItem([nan, 1.0]), DoubleItem(5.0), instruction(.vecDoubleMaxDouble)])
                == ["nan", "5.0"])
        #expect(elements([VecDoubleItem([nan, 1.0]), DoubleItem(5.0), instruction(.vecDoubleMinDouble)])
                == ["5.0", "1.0"])
        #expect(elements([VecDoubleItem([nan, 1.0]), VecDoubleItem([2.0, nan]), instruction(.vecDoubleMaxPairwise)])
                == ["nan", "nan"])
        #expect(elements([VecDoubleItem([nan, 1.0]), VecDoubleItem([2.0, nan]), instruction(.vecDoubleMinPairwise)])
                == ["2.0", "1.0"])
    }

    /// The two zeros are equal, so which is kept shows only in the sign: the
    /// one `.doubleMax` and `.doubleMin` keep.
    @Test(arguments: [(PushInstruction.doubleMax, PushInstruction.vecDoubleMaxDouble),
                      (.doubleMin, .vecDoubleMinDouble)])
    func `of two equal zeros the one kept is the one the scalar keeps`(
        scalar: PushInstruction, lifted: PushInstruction
    ) throws {
        for (a, b) in [(0.0, -0.0), (-0.0, 0.0)] {
            let alone = try #require(Self.run([DoubleItem(a), DoubleItem(b), instruction(scalar)])
                .stacks[.double]!.first as? DoubleItem)
            let whole = try #require(Self.run([VecDoubleItem([a]), DoubleItem(b), instruction(lifted)])
                .stacks[.vecDouble]!.first as? VecDoubleItem)
            #expect(whole.value.map(\.sign) == [alone.value.sign], "\(a) \(b) .\(scalar)")
        }
    }
}
