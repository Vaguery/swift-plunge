//
//  Number Predicate Tests.swift
//  PlungeTests
//
//  Tests of one number (is it zero, negative, positive) and of one int against
//  another (is it a multiple). Each reads its arguments and leaves them, as a
//  comparison does.
//

@testable import Plunge
import Testing

@Suite
struct NumberPredicateTests {

    static func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(program: program)
        inty.run(stepLimit: 10_000)
        return inty
    }

    /// The bools a program leaves, and how many errors.
    static func bools(_ program: [any Item]) -> (String, Int) {
        let inty = run(program)
        return (stackString(inty, .bool), inty.stacks[.error]!.count)
    }

    static let ints = [Int.min, -3, -1, 0, 1, 4, Int.max]
    static let doubles: [Double] = [-.infinity, -2.5, -0.0, 0.0, 1e-300, 7.0, .infinity, .nan]

    // MARK: - One int

    @Test(arguments: [
        (PushInstruction.intIsZero, PushInstruction.intEq),
        (.intIsNegative, .intLT),
        (.intIsPositive, .intGT)
    ])
    func `a test of one int gives what the comparison with 0 gives`(
        test: PushInstruction, comparison: PushInstruction
    ) {
        for x in Self.ints {
            let tested = Self.bools([IntItem(x), instruction(test)])
            let compared = Self.bools([IntItem(x), IntItem(0), instruction(comparison)])
            #expect(tested == compared, "\(x) .\(test)")
            #expect(tested.1 == 0)
        }
    }

    @Test func `the three tests of one int`() {
        #expect(Self.bools([IntItem(0), instruction(.intIsZero)]).0 == "[ true ]")
        #expect(Self.bools([IntItem(-3), instruction(.intIsZero)]).0 == "[ false ]")
        #expect(Self.bools([IntItem(-3), instruction(.intIsNegative)]).0 == "[ true ]")
        #expect(Self.bools([IntItem(0), instruction(.intIsNegative)]).0 == "[ false ]")
        #expect(Self.bools([IntItem(4), instruction(.intIsPositive)]).0 == "[ true ]")
        #expect(Self.bools([IntItem(0), instruction(.intIsPositive)]).0 == "[ false ]")
    }

    @Test func `a test of one int leaves the int, and its crux clears it`() {
        let inty = Self.run([IntItem(-3), instruction(.intIsNegative)])
        #expect(stackString(inty, .int) == "[ -3 ]")
        #expect(callString(topItem(inty, .bool)) == "( -3 .intIsNegative 1 .intPopItems )")
        #expect(PredicateBehaviorTests.replays(inty, .bool))
    }

    // MARK: - One double

    @Test(arguments: [
        (PushInstruction.doubleIsZero, PushInstruction.doubleEq),
        (.doubleIsNegative, .doubleLT),
        (.doubleIsPositive, .doubleGT)
    ])
    func `a test of one double gives what the comparison with 0 gives`(
        test: PushInstruction, comparison: PushInstruction
    ) {
        for x in Self.doubles {
            let tested = Self.bools([DoubleItem(x), instruction(test)])
            let compared = Self.bools([DoubleItem(x), DoubleItem(0), instruction(comparison)])
            #expect(tested == compared, "\(x) .\(test)")
            #expect(tested.1 == 0)
        }
    }

    @Test func `negative zero is zero, and a NaN is none of the three`() {
        #expect(Self.bools([DoubleItem(-0.0), instruction(.doubleIsZero)]).0 == "[ true ]")
        #expect(Self.bools([DoubleItem(-0.0), instruction(.doubleIsNegative)]).0 == "[ false ]")
        #expect(Self.bools([DoubleItem(-2.5), instruction(.doubleIsNegative)]).0 == "[ true ]")
        #expect(Self.bools([DoubleItem(.infinity), instruction(.doubleIsPositive)]).0 == "[ true ]")
        for test in [PushInstruction.doubleIsZero, .doubleIsNegative, .doubleIsPositive] {
            #expect(Self.bools([DoubleItem(.nan), instruction(test)]) == ("[ false ]", 0), "NaN .\(test)")
        }
    }

    @Test func `a test of one double leaves the double, and its crux clears it`() {
        let inty = Self.run([DoubleItem(2.5), instruction(.doubleIsPositive)])
        #expect(stackString(inty, .double) == "[ 2.5 ]")
        #expect(callString(topItem(inty, .bool)) == "( 2.5 .doubleIsPositive 1 .doublePopItems )")
        #expect(PredicateBehaviorTests.replays(inty, .bool))
    }

    // MARK: - A multiple

    @Test func `a b intIsMultipleOf tells whether a is a whole multiple of b`() {
        #expect(Self.bools([IntItem(12), IntItem(3), instruction(.intIsMultipleOf)]) == ("[ true ]", 0))
        #expect(Self.bools([IntItem(12), IntItem(5), instruction(.intIsMultipleOf)]) == ("[ false ]", 0))
        #expect(Self.bools([IntItem(3), IntItem(12), instruction(.intIsMultipleOf)]) == ("[ false ]", 0),
                "written order: 3 is not a multiple of 12")
        #expect(Self.bools([IntItem(-12), IntItem(3), instruction(.intIsMultipleOf)]) == ("[ true ]", 0))
        #expect(Self.bools([IntItem(12), IntItem(-3), instruction(.intIsMultipleOf)]) == ("[ true ]", 0))
        #expect(Self.bools([IntItem(0), IntItem(7), instruction(.intIsMultipleOf)]) == ("[ true ]", 0))
    }

    @Test func `intIsMultipleOf never refuses: only 0 is a multiple of 0`() {
        #expect(Self.bools([IntItem(0), IntItem(0), instruction(.intIsMultipleOf)]) == ("[ true ]", 0))
        #expect(Self.bools([IntItem(5), IntItem(0), instruction(.intIsMultipleOf)]) == ("[ false ]", 0),
                "where 5 0 .intMod refuses")
        #expect(Self.bools([IntItem(Int.min), IntItem(-1), instruction(.intIsMultipleOf)]) == ("[ true ]", 0),
                "where the quotient overflows")
    }

    /// Two pairs are left out, where `.intMod` refuses and this answers: a
    /// divisor of 0, and the most negative int with −1, whose remainder is
    /// refused as an overflow. The test above pins both.
    @Test func `intIsMultipleOf gives what a zero remainder gives, wherever intMod answers`() {
        for a in Self.ints {
            for b in Self.ints where b != 0 && !(a == Int.min && b == -1) {
                let tested = Self.bools([IntItem(a), IntItem(b), instruction(.intIsMultipleOf)])
                let byRemainder = Self.bools([IntItem(a), IntItem(b), instruction(.intMod), IntItem(0),
                                              instruction(.intEq)])
                #expect(tested == byRemainder, "\(a) \(b)")
            }
        }
    }

    @Test func `intIsMultipleOf leaves both ints, and its crux clears them`() {
        let inty = Self.run([IntItem(12), IntItem(3), instruction(.intIsMultipleOf)])
        #expect(stackString(inty, .int) == "[ 3 12 ]")
        #expect(callString(topItem(inty, .bool)) == "( 12 3 .intIsMultipleOf 2 .intPopItems )")
        #expect(PredicateBehaviorTests.replays(inty, .bool))
    }

    // MARK: - As predicates

    /// A test with no number to read starves, and is shelved on `.function`.
    @Test func `a bare test is a predicate for a search or a filter`() {
        let counted = Self.run([instruction(.intIsNegative), VecIntItem([3, -1, 4, -5]),
                                instruction(.vecIntOccurrencesWhere)])
        #expect(stackString(counted, .int) == "[ 2 ]")
        let kept = Self.run([instruction(.doubleIsPositive), VecDoubleItem([0.0, 1.5, -2.0, 3.0]),
                             instruction(.vecDoubleFilter)])
        #expect(stackString(kept, .vecDouble) == "[ [1.5, 3.0] ]")
        #expect(kept.stacks[.error]!.count == 1, "the starved test's own record, and nothing from the filter")
    }

    @Test func `a divisor in a block makes a multiple-of predicate: the element is a, as written`() {
        let inty = Self.run(PredicateBehaviorTests.derived(IntItem(3), instruction(.intIsMultipleOf))
                            + [VecIntItem([3, 4, 6, 9, 10]), instruction(.vecIntFilter)])
        #expect(stackString(inty, .vecInt) == "[ [3, 6, 9] ]", "the example in the Functions article")
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(PredicateBehaviorTests.replays(inty, .vecInt))
    }
}
