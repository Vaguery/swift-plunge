//
//  Inverse Trig and Hyperbolic Tests.swift
//  PlungeTests
//
//  The seven instructions: arcsine, arccosine, arctangent, the angle of a
//  point, and the hyperbolic sine, cosine and tangent. What each gives, where
//  each refuses, and that a result replays from its crux.
//
//  **Values are compared approximately.** These functions are RealModule's,
//  which hands a double to the platform's math library, and two platforms'
//  libraries can differ in the last place (the maintainer's ruling of
//  2026-12-30: rely on the library and match approximately). So a value is
//  held to within a few doubles of the expected one (`isNear`), never to its
//  exact digits. What is exact is exact everywhere and is tested so: the
//  refusals, the arguments taken, and a crux's text.
//

import Foundation
@testable import Plunge
import Testing

@Suite
struct InverseTrigAndHyperbolicTests {

    static let all: [PushInstruction] = [.doubleAsin, .doubleAcos, .doubleAtan, .doubleAtan2, .doubleSinh,
                                         .doubleCosh, .doubleTanh]

    static func run(_ program: [any Item]) -> Interpreter { NumericBehaviorTests.run(program) }

    /// The top double after `values` and then `instruction`, or nil when it left none.
    static func top(_ values: [Double], _ instruction: PushInstruction) -> Double? {
        (run(values.map { DoubleItem($0) } + instructions(instruction)).stacks[.double]!.first as? DoubleItem)?.value
    }

    /// Whether `value` is within `places` doubles of `expected`: the room two
    /// good math libraries need to agree. Near zero, within 1e-15.
    static func isNear(_ value: Double?, _ expected: Double, places: Double = 4) -> Bool {
        guard let value, value.isFinite else { return false }
        return abs(value - expected) <= max(places * expected.ulp, 1e-15)
    }

    /// The `.double` stack and the number of errors after `values` and then `instruction`.
    static func doubles(_ values: [Double], _ instruction: PushInstruction) -> (String, Int) {
        NumericBehaviorTests.doubles(values, instruction)
    }

    static func errorKinds(_ values: [Double], _ instruction: PushInstruction) -> [ErrorKind] {
        run(values.map { DoubleItem($0) } + instructions(instruction)).stacks[.error]!
            .compactMap { ($0 as? ErrorItem)?.kind }
    }

    @Test func `all seven are in the language, each taking doubles and giving one`() {
        for name in Self.all {
            let behavior = Interpreter.language[name]
            #expect(behavior != nil, "\(name)")
            #expect(behavior?.summary.isEmpty == false, "\(name) has a summary")
        }
        #expect(Interpreter.language[.doubleAtan2]?.requirements.count == 2)
    }

    @Test func `the inverse functions give angles in radians`() {
        let pi = Double.pi
        #expect(Self.isNear(Self.top([1.0], .doubleAsin), pi / 2))
        #expect(Self.isNear(Self.top([-1.0], .doubleAsin), -pi / 2))
        #expect(Self.isNear(Self.top([0.5], .doubleAsin), pi / 6))
        #expect(Self.isNear(Self.top([0.0], .doubleAsin), 0))
        #expect(Self.isNear(Self.top([1.0], .doubleAcos), 0))
        #expect(Self.isNear(Self.top([-1.0], .doubleAcos), pi))
        #expect(Self.isNear(Self.top([0.0], .doubleAcos), pi / 2))
        #expect(Self.isNear(Self.top([1.0], .doubleAtan), pi / 4))
        #expect(Self.isNear(Self.top([0.0], .doubleAtan), 0))
        #expect(Self.isNear(Self.top([1e300], .doubleAtan), pi / 2))
    }

    @Test func `the angle of a point takes y and then x`() {
        // `y x .doubleAtan2`: the point (x, y).
        let pi = Double.pi
        #expect(Self.isNear(Self.top([1.0, 1.0], .doubleAtan2), pi / 4), "(1, 1)")
        #expect(Self.isNear(Self.top([1.0, 0.0], .doubleAtan2), pi / 2), "(0, 1): straight up")
        #expect(Self.isNear(Self.top([0.0, 1.0], .doubleAtan2), 0), "(1, 0): along the x axis")
        #expect(Self.isNear(Self.top([0.0, -1.0], .doubleAtan2), pi), "(−1, 0)")
        #expect(Self.isNear(Self.top([1.0, -1.0], .doubleAtan2), 3 * pi / 4), "(−1, 1)")
        #expect(Self.isNear(Self.top([-1.0, -1.0], .doubleAtan2), -3 * pi / 4), "(−1, −1)")
        #expect(Self.isNear(Self.top([3.0, 4.0], .doubleAtan2), 0.6435011087932844), "(4, 3)")
        // Both arguments are taken, and what was below them is left.
        let left = Self.run([DoubleItem(7.0), DoubleItem(3.0), DoubleItem(4.0), instruction(.doubleAtan2)])
        #expect(left.stacks[.double]!.count == 2)
        #expect((left.stacks[.double]!.last as? DoubleItem)?.value == 7.0)
    }

    @Test func `the hyperbolic functions`() {
        #expect(Self.isNear(Self.top([0.0], .doubleSinh), 0))
        #expect(Self.isNear(Self.top([0.0], .doubleCosh), 1))
        #expect(Self.isNear(Self.top([0.0], .doubleTanh), 0))
        #expect(Self.isNear(Self.top([1.0], .doubleSinh), 1.1752011936438014))
        #expect(Self.isNear(Self.top([1.0], .doubleCosh), 1.5430806348152437))
        #expect(Self.isNear(Self.top([1.0], .doubleTanh), 0.7615941559557649))
        #expect(Self.isNear(Self.top([-1.0], .doubleSinh), -1.1752011936438014), "odd")
        #expect(Self.isNear(Self.top([-1.0], .doubleCosh), 1.5430806348152437), "even")
        #expect(Self.isNear(Self.top([40.0], .doubleTanh), 1))
        #expect(Self.isNear(Self.top([-40.0], .doubleTanh), -1))
    }

    @Test func `each refuses where it has no finite real value`() {
        // No angle has a sine or a cosine beyond 1.
        #expect(Self.errorKinds([1.5], .doubleAsin) == [.undefined])
        #expect(Self.errorKinds([-1.0000000000000002], .doubleAcos) == [.undefined])
        // The point (0, 0) has no direction.
        #expect(Self.errorKinds([0.0, 0.0], .doubleAtan2) == [.undefined])
        #expect(Self.errorKinds([-0.0, 0.0], .doubleAtan2) == [.undefined])
        // Well past 710 the hyperbolic sine and cosine are more than a double holds.
        #expect(Self.errorKinds([720.0], .doubleSinh) == [.overflow])
        #expect(Self.errorKinds([-720.0], .doubleCosh) == [.overflow])
        #expect(Self.doubles([700.0], .doubleCosh).1 == 0)
        // A refusal takes the argument and leaves no result.
        #expect(Self.doubles([1.5], .doubleAsin) == ("[ ]", 1))
    }

    @Test func `a non-finite input is refused by every one`() {
        for name in Self.all where name != .doubleAtan2 {
            for value in [Double.infinity, -.infinity, .nan] {
                #expect(Self.doubles([value], name) == ("[ ]", 1), "\(name) of \(value)")
            }
        }
        #expect(Self.doubles([1.0, .infinity], .doubleAtan2) == ("[ ]", 1))
        #expect(Self.doubles([.nan, 1.0], .doubleAtan2) == ("[ ]", 1))
    }

    @Test func `each result replays from its crux`() throws {
        let programs: [[any Item]] = [
            [DoubleItem(0.25), instruction(.doubleAsin)], [DoubleItem(0.25), instruction(.doubleAcos)],
            [DoubleItem(3.0), instruction(.doubleAtan)], [DoubleItem(3.0), DoubleItem(-4.0), instruction(.doubleAtan2)],
            [DoubleItem(2.5), instruction(.doubleSinh)], [DoubleItem(2.5), instruction(.doubleCosh)],
            [DoubleItem(0.3), instruction(.doubleTanh)]
        ]
        for program in programs {
            let item = try #require(Self.run(program).stacks[.double]!.first)
            let crux = item.crux()
            #expect(CodeItem(crux).pretty() == CodeItem(program).pretty())
            // On one machine a replay is exact: the same library computes it again.
            #expect(Self.run(crux).stacks[.double]!.first?.isEqual(to: item) == true)
        }
    }

    @Test func `they undo and agree with the functions already here, to a few last places`() throws {
        func top(_ program: [any Item]) throws -> Double {
            try #require(Self.run(program).stacks[.double]!.first as? DoubleItem).value
        }
        for x in [-0.9, -0.3, 0.0, 0.2, 0.75] {
            // The sine of the arcsine, and the cosine of the arccosine.
            #expect(abs(try top([DoubleItem(x), instruction(.doubleAsin), instruction(.doubleSin)]) - x) < 1e-15)
            #expect(abs(try top([DoubleItem(x), instruction(.doubleAcos), instruction(.doubleCos)]) - x) < 1e-15)
            // The tangent of the arctangent.
            #expect(abs(try top([DoubleItem(x), instruction(.doubleAtan), instruction(.doubleTan)]) - x) < 1e-15)
            // cosh² − sinh² = 1.
            let sinh = try top([DoubleItem(x), instruction(.doubleSinh)])
            let cosh = try top([DoubleItem(x), instruction(.doubleCosh)])
            #expect(abs(cosh * cosh - sinh * sinh - 1) < 1e-15)
            // tanh = sinh / cosh.
            #expect(abs(try top([DoubleItem(x), instruction(.doubleTanh)]) - sinh / cosh) < 1e-15)
        }
    }
}
