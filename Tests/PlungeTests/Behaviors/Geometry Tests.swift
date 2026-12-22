//
//  Geometry Tests.swift
//  PlungeTests
//
//  `.vecDoubleNorm`, `.vecDoubleDistance`, `.vecDoubleCross` and
//  `.vecDoublePerp`.
//

@testable import Plunge
import Testing

@Suite
struct GeometryTests {

    static func run(_ program: [any Item]) -> Interpreter { FunctionInstructionTests.run(program) }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { FunctionInstructionTests.errorKinds(inty) }

    static func double(_ inty: Interpreter) -> Double? { (inty.stacks[.double]!.first as? DoubleItem)?.value }

    static func vectors(_ inty: Interpreter) -> [[Double]] {
        inty.stacks[.vecDouble]!.compactMap { ($0 as? VecDoubleItem)?.value }
    }

    // MARK: - Norm and distance

    @Test func `norm is the square root of the sum of squares, and leaves the vector`() {
        let inty = Self.run([VecDoubleItem([3, 4]), instruction(.vecDoubleNorm)])
        #expect(Self.double(inty) == 5)
        #expect(Self.vectors(inty) == [[3, 4]])
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(FunctionInstructionTests.replays(inty, .double))
        #expect(Self.double(Self.run([VecDoubleItem([]), instruction(.vecDoubleNorm)])) == 0)
        #expect(Self.double(Self.run([VecDoubleItem([-2]), instruction(.vecDoubleNorm)])) == 2)
    }

    @Test func `distance is the norm of the difference, and leaves both points`() {
        let inty = Self.run([VecDoubleItem([1, 1]), VecDoubleItem([4, 5]), instruction(.vecDoubleDistance)])
        #expect(Self.double(inty) == 5)
        #expect(Self.vectors(inty) == [[4, 5], [1, 1]])
        #expect(FunctionInstructionTests.replays(inty, .double))
        let same = Self.run([VecDoubleItem([2, 3, 4]), VecDoubleItem([2, 3, 4]), instruction(.vecDoubleDistance)])
        #expect(Self.double(same) == 0)
    }

    /// As `.vecDoubleDot`: the partner is the first below the top of its length.
    @Test func `distance pairs points of the same length`() {
        let found = Self.run([VecDoubleItem([0, 0]), VecDoubleItem([9, 9, 9]), VecDoubleItem([3, 4]),
                              instruction(.vecDoubleDistance)])
        #expect(Self.double(found) == 5, "the three-element vector is passed over")
        #expect(found.stacks[.vecDouble]!.count == 3)
        let missed = Self.run([VecDoubleItem([9, 9, 9]), VecDoubleItem([3, 4]), instruction(.vecDoubleDistance)])
        #expect(Self.errorKinds(missed) == [.notFound])
    }

    @Test func `a norm or distance that is not finite refuses`() {
        let huge = Double.greatestFiniteMagnitude
        #expect(Self.errorKinds(Self.run([VecDoubleItem([huge, huge]), instruction(.vecDoubleNorm)])) == [.overflow])
        #expect(Self.errorKinds(Self.run([VecDoubleItem([huge]), VecDoubleItem([-huge]),
                                          instruction(.vecDoubleDistance)])) == [.overflow])
    }

    // MARK: - Cross

    @Test func `the cross product of two plane vectors is one double`() {
        let inty = Self.run([VecDoubleItem([1, 0]), VecDoubleItem([0, 1]), instruction(.vecDoubleCross)])
        #expect(Self.double(inty) == 1, "y is counter-clockwise of x")
        #expect(Self.vectors(inty) == [[0, 1], [1, 0]], "both are left")
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(FunctionInstructionTests.replays(inty, .double))
        let clockwise = Self.run([VecDoubleItem([0, 1]), VecDoubleItem([1, 0]), instruction(.vecDoubleCross)])
        #expect(Self.double(clockwise) == -1, "the first written is a")
        let parallel = Self.run([VecDoubleItem([2, 4]), VecDoubleItem([1, 2]), instruction(.vecDoubleCross)])
        #expect(Self.double(parallel) == 0)
    }

    @Test func `the cross product of two space vectors is the vector at right angles to both`() {
        let inty = Self.run([VecDoubleItem([1, 0, 0]), VecDoubleItem([0, 1, 0]), instruction(.vecDoubleCross)])
        #expect(Self.vectors(inty) == [[0, 0, 1], [0, 1, 0], [1, 0, 0]], "x cross y is z, on top of the two")
        #expect(inty.stacks[.double]!.isEmpty)
        #expect(FunctionInstructionTests.replays(inty, .vecDouble))
        let general = Self.run([VecDoubleItem([1, 2, 3]), VecDoubleItem([4, 5, 6]), instruction(.vecDoubleCross)])
        #expect(Self.vectors(general).first == [-3, 6, -3])
    }

    @Test func `a cross product of any other length refuses`() {
        for values in [[Double](), [1], [1, 2, 3, 4]] {
            let inty = Self.run([VecDoubleItem(values), VecDoubleItem(values), instruction(.vecDoubleCross)])
            #expect(Self.errorKinds(inty) == [.undefined], "\(values.count) elements")
            #expect(inty.stacks[.vecDouble]!.count == 2, "both are left, having only been read")
        }
    }

    /// The turn at b on the way from a to c: positive is a left turn. This is
    /// the test a convex hull is built from.
    @Test func `the cross product of two edges says which way a path turns`() {
        // a = (0, 0), b = (1, 0), c = (1, 1): edges (1, 0) and (0, 1), a left turn.
        let left = Self.run([VecDoubleItem([1, 0]), VecDoubleItem([0, 1]), instruction(.vecDoubleCross),
                             instruction(.doubleIsPositive)])
        #expect((left.stacks[.bool]!.first as? BoolItem)?.value == true)
    }

    // MARK: - Perp

    @Test func `perp turns a plane vector a quarter turn counter-clockwise`() {
        let inty = Self.run([VecDoubleItem([3, 4]), instruction(.vecDoublePerp)])
        #expect(Self.vectors(inty) == [[-4, 3]], "the vector is taken")
        #expect(FunctionInstructionTests.replays(inty, .vecDouble))
        let four = Self.run([VecDoubleItem([3, 4]), instruction(.vecDoublePerp), instruction(.vecDoublePerp),
                             instruction(.vecDoublePerp), instruction(.vecDoublePerp)])
        #expect(Self.vectors(four) == [[3, 4]], "four quarter turns")
    }

    @Test func `a vector and its perp are at right angles, and the perp is counter-clockwise of it`() {
        let dot = Self.run([VecDoubleItem([3, 4]), VecDoubleItem([3, 4]), instruction(.vecDoublePerp),
                            instruction(.vecDoubleDot)])
        #expect(Self.double(dot) == 0)
        let cross = Self.run([VecDoubleItem([3, 4]), VecDoubleItem([3, 4]), instruction(.vecDoublePerp),
                              instruction(.vecDoubleCross)])
        #expect(Self.double(cross) == 25, "the square of the length")
    }

    @Test func `perp refuses a vector that is not in the plane`() {
        let inty = Self.run([VecDoubleItem([1, 2, 3]), instruction(.vecDoublePerp)])
        #expect(Self.errorKinds(inty) == [.undefined])
    }
}
