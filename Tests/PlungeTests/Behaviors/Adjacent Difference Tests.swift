//
//  Adjacent Difference Tests.swift
//  PlungeTests
//
//  `.vecIntAdjacentDifferences` and `.vecDoubleAdjacentDifferences`: each
//  element less the one before it.
//

@testable import Plunge
import Testing

@Suite
struct AdjacentDifferenceTests {

    static func run(_ program: [any Item]) -> Interpreter { FunctionInstructionTests.run(program) }

    static func ints(_ program: [any Item]) -> [Int]? {
        (run(program).stacks[.vecInt]!.first as? VecIntItem)?.value
    }

    @Test func `each element less the one before it, one shorter than the vector`() {
        #expect(Self.ints([VecIntItem([1, 4, 9, 16]), instruction(.vecIntAdjacentDifferences)]) == [3, 5, 7])
        #expect(Self.ints([VecIntItem([5, 5, 2]), instruction(.vecIntAdjacentDifferences)]) == [0, -3])
        let doubles = Self.run([VecDoubleItem([0.5, 2, 1.5]), instruction(.vecDoubleAdjacentDifferences)])
        #expect((doubles.stacks[.vecDouble]!.first as? VecDoubleItem)?.value == [1.5, -0.5])
    }

    @Test func `the vector is taken`() {
        let inty = Self.run([VecIntItem([1, 4]), instruction(.vecIntAdjacentDifferences)])
        #expect(stackString(inty, .vecInt) == "[ [3] ]")
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(FunctionInstructionTests.replays(inty, .vecInt))
    }

    @Test func `fewer than two elements give an empty vector`() {
        #expect(Self.ints([VecIntItem([]), instruction(.vecIntAdjacentDifferences)]) == [])
        #expect(Self.ints([VecIntItem([7]), instruction(.vecIntAdjacentDifferences)]) == [])
        let doubles = Self.run([VecDoubleItem([2.5]), instruction(.vecDoubleAdjacentDifferences)])
        #expect((doubles.stacks[.vecDouble]!.first as? VecDoubleItem)?.value == [])
    }

    /// The differences of a vector's running totals are the vector without its
    /// first element.
    @Test func `the differences of the prefix sums are the vector less its first element`() {
        for values in [[3, 1, 4, 1, 5], [-2, 7], [9], [Int]()] {
            #expect(Self.ints([VecIntItem(values), instruction(.vecIntPrefixSums),
                               instruction(.vecIntAdjacentDifferences)]) == Array(values.dropFirst()), "\(values)")
        }
    }

    /// And the running totals of the differences, with the first element put
    /// back in front, are the vector.
    @Test func `the prefix sums of the first element and the differences are the vector`() {
        let values = [3, 1, 4, 1, 5]
        let differences = Self.ints([VecIntItem(values), instruction(.vecIntAdjacentDifferences)])!
        #expect(Self.ints([VecIntItem([values[0]] + differences), instruction(.vecIntPrefixSums)]) == values)
    }

    @Test func `zip adjacent with a subtraction gives the opposite sign`() {
        let zipped = Self.run([instruction(.intSubtract), VecIntItem([1, 4, 9]), instruction(.vecIntZipAdjacent)])
        #expect(stackString(zipped, .vecInt) == "[ [-3, -5] ]", "v[i] − v[i + 1]")
        #expect(Self.ints([VecIntItem([1, 4, 9]), instruction(.vecIntAdjacentDifferences)]) == [3, 5])
    }

    @Test func `a difference that overflows or is not finite refuses`() {
        let ints = Self.run([VecIntItem([Int.min, 1]), instruction(.vecIntAdjacentDifferences)])
        #expect(FunctionInstructionTests.errorKinds(ints) == [.overflow])
        #expect(ints.stacks[.vecInt]!.isEmpty)
        let doubles = Self.run([VecDoubleItem([-.greatestFiniteMagnitude, .greatestFiniteMagnitude]),
                                instruction(.vecDoubleAdjacentDifferences)])
        #expect(FunctionInstructionTests.errorKinds(doubles) == [.overflow])
    }
}
