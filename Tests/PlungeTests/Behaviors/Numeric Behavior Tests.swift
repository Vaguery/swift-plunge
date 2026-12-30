//
//  Numeric Behavior Tests.swift
//  PlungeTests
//
//  Abs, negate, sign and power for ints and doubles; sqrt, exp, log and the
//  roundings for doubles. Every result is the
//  intended one or an error. And the numbers the language names: π, e and φ.
//

import Foundation
@testable import Plunge
import Testing

@Suite
struct NumericBehaviorTests {

    static func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(program: program)
        inty.run(stepLimit: 1_000)
        return inty
    }

    static func ints(_ values: [Int], _ instruction: PushInstruction) -> (String, Int) {
        let inty = run(values.map { IntItem($0) } + instructions(instruction))
        return (stackString(inty, .int), inty.stacks[.error]!.count)
    }

    static func doubles(_ values: [Double], _ instruction: PushInstruction) -> (String, Int) {
        let inty = run(values.map { DoubleItem($0) } + instructions(instruction))
        return (stackString(inty, .double), inty.stacks[.error]!.count)
    }

    @Test func `int abs, negate and sign`() {
        #expect(Self.ints([-5], .intAbs) == ("[ 5 ]", 0))
        #expect(Self.ints([5], .intNegate) == ("[ -5 ]", 0))
        #expect(Self.ints([-7], .intSign) == ("[ -1 ]", 0))
        #expect(Self.ints([0], .intSign) == ("[ 0 ]", 0))
        #expect(Self.ints([Int.min], .intAbs).1 == 1, "|Int.min| overflows")
    }

    @Test func `int power is base to the exponent, as written`() {
        #expect(Self.ints([2, 10], .intPow) == ("[ 1024 ]", 0))
        #expect(Self.ints([7, 0], .intPow) == ("[ 1 ]", 0))
        #expect(Self.ints([-1, -3], .intPow) == ("[ -1 ]", 0))
        #expect(Self.ints([2, -1], .intPow).1 == 1, "no int result")
        #expect(Self.ints([10, 40], .intPow).1 == 1, "overflow")
    }

    @Test func `double abs, negate, sign and power`() {
        #expect(Self.doubles([-2.5], .doubleAbs) == ("[ 2.5 ]", 0))
        #expect(Self.doubles([2.5], .doubleNegate) == ("[ -2.5 ]", 0))
        #expect(Self.doubles([-0.1], .doubleSign) == ("[ -1.0 ]", 0))
        #expect(Self.doubles([.nan], .doubleSign).1 == 1)
        #expect(Self.doubles([2.0, 0.5], .doublePow).0 == "[ 1.4142135623730951 ]")
        #expect(Self.doubles([-8.0, 0.5], .doublePow).1 == 1, "no real result")
    }

    @Test func `roots, exponentials and logarithms refuse outside their domains`() {
        #expect(Self.doubles([9.0], .doubleSqrt) == ("[ 3.0 ]", 0))
        #expect(Self.doubles([-1.0], .doubleSqrt).1 == 1)
        #expect(Self.doubles([0.0], .doubleExp) == ("[ 1.0 ]", 0))
        #expect(Self.doubles([1000.0], .doubleExp).1 == 1, "overflow")
        #expect(Self.doubles([1.0], .doubleLog) == ("[ 0.0 ]", 0))
        #expect(Self.doubles([0.0], .doubleLog).1 == 1)
    }

    @Test func `the three roundings`() {
        #expect(Self.doubles([-2.5], .doubleFloor).0 == "[ -3.0 ]")
        #expect(Self.doubles([-2.5], .doubleCeil).0 == "[ -2.0 ]")
        #expect(Self.doubles([2.5], .doubleRound).0 == "[ 3.0 ]")
        #expect(Self.doubles([-2.5], .doubleRound).0 == "[ -3.0 ]", "halves away from zero")
    }

    @Test func `absolute value in one step, beside the older five`() {
        let older = Self.run([IntItem(-5), instruction(.intDup), IntItem(0), instruction(.intSwap),
                              instruction(.intSubtract), instruction(.intMax)])
        #expect(stackString(older, .int) == Self.ints([-5], .intAbs).0)
    }

    // MARK: - Numbers the language names (2026-12-30)

    static let namedNumbers: [PushInstruction] = [.doublePi, .doubleE, .doublePhi]

    @Test func `pi, e and phi each push the nearest double to the number`() {
        #expect(Self.doubles([], .doublePi) == ("[ 3.141592653589793 ]", 0))
        #expect(Self.doubles([], .doubleE) == ("[ 2.718281828459045 ]", 0))
        #expect(Self.doubles([], .doublePhi) == ("[ 1.618033988749895 ]", 0))
        #expect(DoubleArithmetic.pi == Double.pi)
        #expect(DoubleArithmetic.e == M_E)
        // φ is the positive number whose square is one more than itself.
        let phi = DoubleArithmetic.phi
        #expect(abs(phi * phi - (phi + 1)) <= (phi + 1).ulp)
    }

    @Test func `a named number takes nothing: it never starves, and it leaves what is on the stack`() {
        for name in Self.namedNumbers {
            let empty = Self.run(instructions(name))
            #expect(empty.stacks[.double]!.count == 1 && empty.stacks[.error]!.isEmpty, "\(name)")
            let behavior = Interpreter.language[name]
            #expect(behavior?.requirements.isEmpty == true, "\(name) asks for nothing")
        }
        // The top of a stack is printed first.
        #expect(Self.doubles([1.5, 2.5], .doublePi) == ("[ 3.141592653589793 2.5 1.5 ]", 0))
    }

    @Test func `a named number's crux is its instruction alone, and replays to the same value`() throws {
        for name in Self.namedNumbers {
            let item = try #require(Self.run(instructions(name)).stacks[.double]!.first)
            let crux = item.crux()
            #expect(crux.count == 1 && (crux.first as? InstructionItem)?.value == name, "\(CodeItem(crux).pretty())")
            #expect(Self.run(crux).stacks[.double]!.first?.isEqual(to: item) == true)
        }
    }

    @Test func `a named number is an argument like any other double, and stays in the crux by name`() throws {
        // The circumference of a circle of radius 1.5: 2 π r.
        let inty = Self.run([DoubleItem(2.0), instruction(.doublePi), instruction(.doubleMultiply),
                             DoubleItem(1.5), instruction(.doubleMultiply)])
        let item = try #require(inty.stacks[.double]!.first as? DoubleItem)
        #expect(item.value == 2.0 * Double.pi * 1.5)
        #expect(CodeItem(item.crux()).pretty() == "( 2.0 .doublePi .doubleMultiply 1.5 .doubleMultiply )")
        // φ less 1 is its own reciprocal's nearest double; the subtraction is exact.
        #expect(Self.run([instruction(.doublePhi), DoubleItem(1.0), instruction(.doubleSubtract)])
            .stacks[.double]!.first?.pretty() == "0.6180339887498949")
    }
}
