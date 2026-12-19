//
//  Function Conditional Tests.swift
//  PlungeTests
//
//  `.functionWhen` and `.functionWhenElse`: one function from a predicate and
//  one or two others, of which only the one chosen runs.
//

@testable import Plunge
import Testing

@Suite
struct FunctionConditionalTests {

    static func run(_ program: [any Item], recording: Bool = true) -> Interpreter {
        FunctionInstructionTests.run(program, recording: recording)
    }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { FunctionInstructionTests.errorKinds(inty) }

    /// A function of one x, written `x body…`, unless `at` puts x elsewhere.
    static func function(_ body: [any Item], on stack: PushStack = .int, giving output: PushStack = .int,
                         at position: Int = 0) -> FunctionItem {
        FunctionItem(body: body, holes: [FunctionItem.Hole(stack: stack, positions: [position])], output: output)
    }

    static let isNegative = function([IntItem(0), instruction(.intLT)], giving: .bool)
    static let negate = function([instruction(.intNegate)])
    static let isEven = function([IntItem(2), instruction(.intMod), IntItem(0), instruction(.intEq)], giving: .bool)
    static let isOne = function([IntItem(1), instruction(.intEq)], giving: .bool)
    static let half = function([IntItem(2), instruction(.intQuot)])
    static let triplePlusOne = function([IntItem(3), instruction(.intMultiply), IntItem(1), instruction(.intAdd)])
    /// 100 / x, which refuses at 0.
    static let hundredOver = function([IntItem(100), instruction(.intQuot)], at: 1)
    static let isNotZero = function([IntItem(0), instruction(.intEq), instruction(.boolNot)], giving: .bool)
    static let always = function([instruction(.intPop), BoolItem(true)], giving: .bool)

    // MARK: - When

    @Test func `when applies a function only where the test holds`() {
        let inty = Self.run([Self.isNegative, Self.negate, instruction(.functionWhen),
                             VecIntItem([-3, 4, -5]), instruction(.vecIntMap)])
        #expect(stackString(inty, .vecInt) == "[ [3, 4, 5] ]")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `when makes one function of its two, written p f`() throws {
        let inty = Self.run([Self.isNegative, Self.negate, instruction(.functionWhen)])
        let made = try #require(inty.stacks[.function]!.first as? FunctionItem)
        #expect(inty.stacks[.function]!.count == 1, "both are taken")
        #expect(made.holes.map(\.stack) == [.int])
        #expect(made.output == .int)
        #expect(FunctionInstructionTests.replays(inty, .function))
    }

    // MARK: - When, else

    @Test func `when else chooses between two functions`() {
        let step: [any Item] = [Self.isEven, Self.half, Self.triplePlusOne, instruction(.functionWhenElse)]
        let inty = Self.run(step + [VecIntItem([6, 3, 10, 5]), instruction(.vecIntMap)])
        #expect(stackString(inty, .vecInt) == "[ [3, 10, 5, 16] ]")
        #expect(FunctionInstructionTests.replays(inty, .vecInt))
    }

    /// The Collatz orbit: the chosen step, iterated until 1.
    @Test func `a function that chooses is a step like any other`() {
        let inty = Self.run([Self.isOne, Self.isEven, Self.half, Self.triplePlusOne, instruction(.functionWhenElse),
                             IntItem(6), instruction(.functionIterateUntil)])
        #expect(stackString(inty, .vecInt) == "[ [6, 3, 10, 5, 16, 8, 4, 2, 1] ]")
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(FunctionInstructionTests.replays(inty, .vecInt))
    }

    @Test func `the two branches can give another type than they take`() {
        let yes = Self.function([instruction(.intPop), StringItem("even")], giving: .string)
        let no = Self.function([instruction(.intPop), StringItem("odd")], giving: .string)
        let inty = Self.run([Self.isEven, yes, no, instruction(.functionWhenElse),
                             VecIntItem([1, 2, 4]), instruction(.vecIntMap)])
        #expect(stackString(inty, .vecString) == "[ [\"odd\", \"even\", \"even\"] ]")
    }

    /// All three bool to bool: only the order tells them apart, p f g with g on top.
    @Test func `of one type, they are told apart by where they are`() {
        let identity = Self.function([], on: .bool, giving: .bool)
        let not = Self.function([instruction(.boolNot)], on: .bool, giving: .bool)
        let alwaysFalse = Self.function([instruction(.boolPop), BoolItem(false)], on: .bool, giving: .bool)
        // p = identity, f = not, g = always false: true gives not(true), false gives false.
        let inty = Self.run([identity, not, alwaysFalse, instruction(.functionWhenElse),
                             VecBoolItem([true, false]), instruction(.vecBoolMap)])
        #expect(stackString(inty, .vecBool) == "[ [false, false] ]")
        // p = not, f = identity, g = always false: true gives false, false gives itself.
        let other = Self.run([not, identity, alwaysFalse, instruction(.functionWhenElse),
                              VecBoolItem([true, false]), instruction(.vecBoolMap)])
        #expect(stackString(other, .vecBool) == "[ [false, false] ]")
        // p = always false, f = identity, g = not: every element is negated.
        let third = Self.run([alwaysFalse, identity, not, instruction(.functionWhenElse),
                              VecBoolItem([true, false]), instruction(.vecBoolMap)])
        #expect(stackString(third, .vecBool) == "[ [false, true] ]")
    }

    // MARK: - Only the chosen one runs

    /// 100 / x refuses at 0. Guarded by x ≠ 0, it never runs there.
    @Test func `the function not chosen does not run`() {
        let inty = Self.run([Self.isNotZero, Self.hundredOver, instruction(.functionWhen),
                             VecIntItem([5, 0, 20]), instruction(.vecIntMap)])
        #expect(stackString(inty, .vecInt) == "[ [20, 0, 5] ]")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    /// Where the chosen function refuses there is no result, exactly as when it
    /// is mapped alone: the element passes through.
    @Test func `a chosen function that refuses is as it is alone`() {
        let guarded = Self.run([Self.always, Self.hundredOver, instruction(.functionWhen),
                                VecIntItem([5, 0, 20]), instruction(.vecIntMap)])
        let alone = Self.run([Self.hundredOver, VecIntItem([5, 0, 20]), instruction(.vecIntMap)])
        #expect(stackString(alone, .vecInt) == "[ [20, 0, 5] ]")
        #expect(stackString(guarded, .vecInt) == stackString(alone, .vecInt))
        #expect(guarded.stacks[.error]!.isEmpty, "the sandbox keeps the refusal")

        // With an else that would give 7, the refusal still gives nothing: not the other branch.
        let seven = Self.function([instruction(.intPop), IntItem(7)])
        let either = Self.run([Self.always, Self.hundredOver, seven, instruction(.functionWhenElse),
                               VecIntItem([5, 0, 20]), instruction(.vecIntMap)])
        #expect(stackString(either, .vecInt) == "[ [20, 0, 5] ]")
    }

    /// A predicate that gives no bool chooses nothing.
    @Test func `a test with no answer gives no result`() {
        // 100 / x = 5 refuses at 0.
        let test = Self.function([IntItem(100), instruction(.intQuot), IntItem(5), instruction(.intEq)],
                                 giving: .bool, at: 1)
        let seven = Self.function([instruction(.intPop), IntItem(7)])
        let nine = Self.function([instruction(.intPop), IntItem(9)])
        let inty = Self.run([test, seven, nine, instruction(.functionWhenElse),
                             VecIntItem([20, 0, 3]), instruction(.vecIntMap)])
        #expect(stackString(inty, .vecInt) == "[ [7, 0, 9] ]", "20 holds, 0 has no answer, 3 does not hold")
    }

    // MARK: - Finding the three

    @Test func `a function of more than one argument is not a branch`() {
        // A bare .intAdd has two holes: nothing fits as f.
        let inty = Self.run([Self.isNegative, instruction(.intAdd), instruction(.functionWhen)])
        #expect(Self.errorKinds(inty).first == .notFound)
    }

    @Test func `filled first, it is`() {
        // 10 filled into .intAdd leaves one hole: x + 10 where x is negative.
        let inty = Self.run([Self.isNegative, instruction(.intAdd), IntItem(10), instruction(.functionFill),
                             instruction(.functionWhen), VecIntItem([-3, 4]), instruction(.vecIntMap)])
        #expect(stackString(inty, .vecInt) == "[ [7, 4] ]")
    }

    @Test func `with no predicate on the branch's type there is a miss`() {
        let onChars = Self.function([instruction(.charIsDigit)], on: .char, giving: .bool)
        let inty = Self.run([onChars, Self.negate, instruction(.functionWhen)])
        #expect(Self.errorKinds(inty).first == .notFound)
        // Two branches and nothing else on `.function`: the stack ran out, which is a
        // missing argument, and nothing is taken.
        let short = Self.run([Self.half, Self.triplePlusOne, instruction(.functionWhenElse)])
        #expect(Self.errorKinds(short).first == .missingArgument)
        #expect(short.stacks[.function]!.count == 3, "the two, and the instruction shelved")
    }

    @Test func `when needs a function from a type to itself`() {
        let toString = Self.function([instruction(.intPop), StringItem("x")], giving: .string)
        let inty = Self.run([Self.isNegative, toString, instruction(.functionWhen)])
        #expect(Self.errorKinds(inty).first == .notFound)
    }

    @Test func `an empty function stack is a missing argument`() {
        let inty = Self.run([instruction(.functionWhen)])
        #expect(Self.errorKinds(inty).first == .missingArgument)
    }

    @Test func `values do not depend on recording`() {
        let program: [any Item] = [Self.isOne, Self.isEven, Self.half, Self.triplePlusOne,
                                   instruction(.functionWhenElse), IntItem(7), instruction(.functionIterateUntil),
                                   Self.isNegative, Self.negate, instruction(.functionWhen),
                                   VecIntItem([-1, 2]), instruction(.vecIntMap)]
        let on = Self.run(program)
        let off = Self.run(program, recording: false)
        for stack in PushStack.allCases {
            #expect(stackString(on, stack) == stackString(off, stack), "\(stack)")
        }
    }
}
