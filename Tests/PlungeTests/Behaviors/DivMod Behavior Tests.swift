//
//  DivMod Behavior Tests.swift
//  PlungeTests
//
//  One division, both answers: the quotient and then the remainder, which ends
//  on top. Each answer is what `Quot` and `Mod` give on their own.
//

@testable import Plunge
import Testing

@Suite
struct DivModBehaviorTests {

    static func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(program: program)
        inty.run(stepLimit: 10_000)
        return inty
    }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { PredicateBehaviorTests.errorKinds(inty) }

    static let ints = [Int.min, -17, -5, -1, 0, 3, 7, 17, Int.max]
    static let doubles: [Double] = [-17.5, -2.0, -0.75, 0.0, 0.5, 3.0, 7.25, 1e18]

    // MARK: - Ints

    /// Stacks print top first: the remainder 2, over the quotient 3.
    @Test func `a b intDivMod gives the quotient and then the remainder, on top`() {
        let inty = Self.run([IntItem(17), IntItem(5), instruction(.intDivMod)])
        #expect(stackString(inty, .int) == "[ 2 3 ]")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `each answer records the division and the clean-up that leaves it alone`() {
        let inty = Self.run([IntItem(17), IntItem(5), instruction(.intDivMod)])
        let remainder = inty.stacks[.int]![0], quotient = inty.stacks[.int]![1]
        #expect(callString(quotient) == "( 17 5 .intDivMod 1 .intPopItems )")
        #expect(callString(remainder) == "( 17 5 .intDivMod .intSwap .intPop )")
        #expect(PredicateBehaviorTests.replays(inty, .int))
    }

    @Test func `the answers are intQuot's and intMod's, wherever those answer`() {
        for a in Self.ints {
            for b in Self.ints {
                let both = Self.run([IntItem(a), IntItem(b), instruction(.intDivMod)])
                let quotient = Self.run([IntItem(a), IntItem(b), instruction(.intQuot)])
                let remainder = Self.run([IntItem(a), IntItem(b), instruction(.intMod)])
                let apart = quotient.stacks[.int]!.map { $0.pretty() }
                let onTop = remainder.stacks[.int]!.map { $0.pretty() }
                guard apart.count == 1, onTop.count == 1 else {
                    #expect(stackString(both, .int) == "[ ]", "\(a) \(b): one refuses, so this gives neither")
                    #expect(both.stacks[.error]!.count == 1)
                    continue
                }
                #expect(both.stacks[.int]!.map { $0.pretty() } == onTop + apart, "\(a) \(b)")
                #expect(both.stacks[.error]!.isEmpty)
            }
        }
    }

    @Test func `the quotient times the divisor, plus the remainder, is the dividend`() {
        for a in [-17, -5, 0, 7, 17, 92] {
            for b in [-5, -1, 2, 3, 25] {
                let inty = Self.run([IntItem(a), IntItem(b), instruction(.intDivMod)])
                let values = inty.stacks[.int]!.compactMap { ($0 as? IntItem)?.value }
                #expect(values.count == 2 && values[1] * b + values[0] == a, "\(a) \(b)")
            }
        }
    }

    @Test func `intDivMod refuses a zero divisor and an overflow, taking both ints and giving neither answer`() {
        let byZero = Self.run([IntItem(7), IntItem(0), instruction(.intDivMod)])
        #expect(stackString(byZero, .int) == "[ ]")
        #expect(Self.errorKinds(byZero) == [.divideByZero])
        #expect(callString(topItem(byZero, .error)) == "( 7 0 .intDivMod )")
        let overflow = Self.run([IntItem(Int.min), IntItem(-1), instruction(.intDivMod)])
        #expect(stackString(overflow, .int) == "[ ]")
        #expect(Self.errorKinds(overflow) == [.overflow])
    }

    /// 92 cents: three quarters, one dime, one nickel and two cents. Each
    /// division takes the remainder of the one before and leaves its quotient.
    @Test func `a chain from large units to small leaves each count, the last remainder on top`() {
        let inty = Self.run([IntItem(92), IntItem(25), instruction(.intDivMod), IntItem(10), instruction(.intDivMod),
                             IntItem(5), instruction(.intDivMod)])
        #expect(stackString(inty, .int) == "[ 2 1 1 3 ]")
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(PredicateBehaviorTests.replays(inty, .int))
    }

    /// 58 + 67 digit by digit is 15 units and 11 tens. With the units on top
    /// and a carry of 0 above them, each step adds the carry to a digit and
    /// divides by ten: the remainder is the finished digit, appended to the
    /// vector, and the quotient under it is the carry. The last carry is the
    /// top digit: 125, low digit first.
    @Test func `a carry is one division: the digit is moved away, and the carry is left by the next digit`() {
        let step: [any Item] = [instruction(.intAdd), IntItem(10), instruction(.intDivMod), instruction(.vecIntConj)]
        let inty = Self.run([VecIntItem([]), IntItem(11), IntItem(15), IntItem(0)] + step + step
                            + [instruction(.vecIntConj)])
        #expect(stackString(inty, .vecInt) == "[ [5, 2, 1] ]")
        #expect(stackString(inty, .int) == "[ ]")
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(PredicateBehaviorTests.replays(inty, .vecInt))
    }

    // MARK: - As functions

    /// A block's functions are one for each value it pushes, so a division in a
    /// block gives two, in the order of the answers: the quotient's below and
    /// the remainder's on top. Each map takes the topmost.
    @Test func `a block with a division makes two functions, the remainder's on top`() {
        let block = PredicateBehaviorTests.derived(IntItem(10), instruction(.intDivMod))
        #expect(Self.run(block).stacks[.function]!.count == 2)
        let inty = Self.run(block + [VecIntItem([12, 345, 7]), instruction(.vecIntMap),
                                     VecIntItem([12, 345, 7]), instruction(.vecIntMap)])
        #expect(stackString(inty, .vecInt) == "[ [1, 34, 0] [2, 5, 7] ]", "the remainders first, then the quotients")
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(PredicateBehaviorTests.replays(inty, .vecInt))
    }

    /// A starved instruction is shelved as one function, whose output is the
    /// last of its results: here the remainder. The quotient is not given.
    @Test func `a bare division applied as a function gives the remainder alone`() {
        let inty = Self.run([instruction(.intDivMod), IntItem(17), IntItem(5), instruction(.functionApply)])
        #expect(stackString(inty, .int) == "[ 2 ]")
    }

    // MARK: - Doubles

    @Test func `a b doubleDivMod gives the whole-number quotient and then the remainder, on top`() {
        let inty = Self.run([DoubleItem(7.5), DoubleItem(2.0), instruction(.doubleDivMod)])
        #expect(stackString(inty, .double) == "[ 1.5 3.0 ]")
        let negative = Self.run([DoubleItem(-7.5), DoubleItem(2.0), instruction(.doubleDivMod)])
        #expect(stackString(negative, .double) == "[ -1.5 -3.0 ]", "truncated toward zero; the remainder has a's sign")
        #expect(callString(inty.stacks[.double]![1]) == "( 7.5 2.0 .doubleDivMod 1 .doublePopItems )")
        #expect(callString(inty.stacks[.double]![0]) == "( 7.5 2.0 .doubleDivMod .doubleSwap .doublePop )")
        #expect(PredicateBehaviorTests.replays(inty, .double))
    }

    @Test func `the answers are doubleQuot's and doubleMod's, wherever those answer`() {
        for a in Self.doubles {
            for b in Self.doubles {
                let both = Self.run([DoubleItem(a), DoubleItem(b), instruction(.doubleDivMod)])
                let quotient = Self.run([DoubleItem(a), DoubleItem(b), instruction(.doubleQuot)])
                let remainder = Self.run([DoubleItem(a), DoubleItem(b), instruction(.doubleMod)])
                let apart = quotient.stacks[.double]!.map { $0.pretty() }
                let onTop = remainder.stacks[.double]!.map { $0.pretty() }
                guard apart.count == 1, onTop.count == 1 else {
                    #expect(stackString(both, .double) == "[ ]", "\(a) \(b): one refuses, so this gives neither")
                    #expect(both.stacks[.error]!.count == 1)
                    continue
                }
                #expect(both.stacks[.double]!.map { $0.pretty() } == onTop + apart, "\(a) \(b)")
            }
        }
    }

    @Test func `doubleDivMod refuses a zero divisor`() {
        let inty = Self.run([DoubleItem(7.5), DoubleItem(0.0), instruction(.doubleDivMod)])
        #expect(stackString(inty, .double) == "[ ]")
        #expect(Self.errorKinds(inty) == [.divideByZero])
    }

    // MARK: - Floored division (2026-12-22)

    /// What the three floored instructions give for one pair of ints.
    struct Floored {
        let quot: Int?
        let mod: Int?
        let both: [Int]
    }

    /// A worked example: a, b, and the floored quotient and remainder.
    struct Example {
        let a: Int
        let b: Int
        let quot: Int
        let mod: Int
        init(_ a: Int, _ b: Int, _ quot: Int, _ mod: Int) { (self.a, self.b, self.quot, self.mod) = (a, b, quot, mod) }
    }

    static func floored(_ a: Int, _ b: Int) -> Floored {
        func top(_ name: PushInstruction) -> Interpreter {
            let inty = Interpreter()
            inty.load(program: [IntItem(a), IntItem(b), InstructionItem(name)])
            inty.run(stepLimit: 100)
            return inty
        }
        let both = top(.intFloorDivMod).stacks[.int]!.compactMap { ($0 as? IntItem)?.value }
        return Floored(quot: (top(.intFloorQuot).stacks[.int]!.first as? IntItem)?.value,
                       mod: (top(.intFloorMod).stacks[.int]!.first as? IntItem)?.value, both: both)
    }

    @Test func `floored division rounds the quotient down, and the remainder takes the divisor's sign`() {
        let cases = [
            Example(7, 10, 0, 7), Example(-7, 10, -1, 3), Example(7, -10, -1, -3), Example(-7, -10, 0, -7),
            Example(17, 5, 3, 2), Example(-17, 5, -4, 3), Example(17, -5, -4, -3), Example(-17, -5, 3, -2),
            Example(20, 5, 4, 0), Example(-20, 5, -4, 0), Example(0, 3, 0, 0)
        ]
        for example in cases {
            let got = Self.floored(example.a, example.b)
            #expect(got.quot == example.quot, "\(example.a) floor-divided by \(example.b)")
            #expect(got.mod == example.mod, "\(example.a) floor-mod \(example.b)")
            #expect(got.both == [example.mod, example.quot], "the remainder on top, the quotient beneath")
        }
    }

    /// The defining identity, and the remainder's range, over a grid of ints.
    @Test func `a floored quotient and remainder put the dividend back together`() {
        for a in -12...12 {
            for b in [-5, -3, -1, 1, 2, 7] {
                let got = Self.floored(a, b)
                guard let quot = got.quot, let mod = got.mod else {
                    Issue.record("\(a) and \(b) gave no answer")
                    continue
                }
                #expect(quot * b + mod == a, "\(a), \(b)")
                #expect(mod == 0 || (mod < 0) == (b < 0), "\(a), \(b): the remainder has the divisor's sign")
                #expect(abs(mod) < abs(b), "\(a), \(b)")
            }
        }
    }

    @Test func `where both numbers are positive, floored and truncating division agree`() {
        for (a, b) in [(17, 5), (20, 4), (3, 9), (0, 2)] {
            let inty = Interpreter()
            inty.load(program: [IntItem(a), IntItem(b), InstructionItem(.intDivMod)])
            inty.run(stepLimit: 100)
            #expect(inty.stacks[.int]!.compactMap { ($0 as? IntItem)?.value } == Self.floored(a, b).both)
        }
    }

    @Test func `floored division refuses where truncating division does`() {
        func kinds(_ a: Int, _ b: Int, _ name: PushInstruction) -> [ErrorKind] {
            let inty = Interpreter()
            inty.load(program: [IntItem(a), IntItem(b), InstructionItem(name)])
            inty.run(stepLimit: 100)
            return inty.stacks[.error]!.compactMap { ($0 as? ErrorItem)?.kind }
        }
        for name in [PushInstruction.intFloorQuot, .intFloorMod, .intFloorDivMod] {
            #expect(kinds(5, 0, name) == [.divideByZero], "\(name)")
            #expect(kinds(Int.min, -1, name) == [.overflow], "\(name)")
        }
    }

    /// A borrow: a digit gone negative in base 10 is one floored DivMod by the base.
    @Test func `a negative digit is borrowed in one floored divmod`() {
        // 3 − 7 = −4 in the ones place: the digit is 6 and the carry to the next place is −1.
        #expect(Self.floored(-4, 10).both == [6, -1])
    }
}
