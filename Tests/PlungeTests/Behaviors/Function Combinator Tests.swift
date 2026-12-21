//
//  Function Combinator Tests.swift
//  PlungeTests
//
//  `.functionNot`, `.functionBoth` and `.functionEither`: predicates made from
//  predicates.
//

@testable import Plunge
import Testing

@Suite
struct FunctionCombinatorTests {

    static func run(_ program: [any Item]) -> Interpreter { FunctionInstructionTests.run(program) }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { FunctionInstructionTests.errorKinds(inty) }

    static func function(_ body: [any Item], on stack: PushStack = .int, giving output: PushStack = .bool,
                         at position: Int = 0) -> FunctionItem {
        FunctionItem(body: body, holes: [FunctionItem.Hole(stack: stack, positions: [position])], output: output)
    }

    static let isNegative = function([IntItem(0), instruction(.intLT)])
    static let isEven = function([IntItem(2), instruction(.intMod), IntItem(0), instruction(.intEq)])
    static let isSmall = function([IntItem(10), instruction(.intLT)])
    /// 100 / x = 5, which gives no bool at 0.
    static let fiveIntoHundred = function([IntItem(100), instruction(.intQuot), IntItem(5), instruction(.intEq)],
                                          at: 1)
    static let isLetter = function([instruction(.charIsLetter)], on: .char)
    static let isUpper = function([instruction(.charIsUpper)], on: .char)
    static let isDigit = function([instruction(.charIsDigit)], on: .char)

    // MARK: - Not

    @Test func `not negates a test of one value`() {
        let inty = Self.run([Self.isEven, instruction(.functionNot), VecIntItem([1, 2, 3, 4]),
                             instruction(.vecIntFilter)])
        #expect(stackString(inty, .vecInt) == "[ [1, 3] ]")
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(inty.stacks[.function]!.isEmpty, "the test was taken to make its negation, and that by the filter")
    }

    @Test func `not keeps the test's holes and gives a bool`() throws {
        let inty = Self.run([Self.isEven, instruction(.functionNot)])
        let made = try #require(inty.stacks[.function]!.first as? FunctionItem)
        #expect(made.holes.map(\.stack) == [.int] && made.output == .bool)
        #expect(inty.stacks[.function]!.count == 1)
        #expect(FunctionInstructionTests.replays(inty, .function))
    }

    /// A bare `.charEq` is a test of two chars. Negated, it says they differ,
    /// which cuts a string into runs of one char.
    @Test func `not negates a test of two values`() throws {
        let inty = Self.run([instruction(.charEq), instruction(.functionNot)])
        let made = try #require(inty.stacks[.function]!.first as? FunctionItem)
        #expect(made.holes.map(\.stack) == [.char, .char] && made.output == .bool)
        let runs = Self.run([instruction(.charEq), instruction(.functionNot), StringItem("aaabbc"),
                             instruction(.stringSplitWhere)])
        #expect(stackString(runs, .vecString) == #"[ ["aaa", "bb", "c"] ]"#)
    }

    @Test func `not twice is the test again`() {
        let once = Self.run([Self.isEven, VecIntItem([1, 2, 3, 4]), instruction(.vecIntFilter)])
        let thrice = Self.run([Self.isEven, instruction(.functionNot), instruction(.functionNot),
                               VecIntItem([1, 2, 3, 4]), instruction(.vecIntFilter)])
        #expect(stackString(once, .vecInt) == "[ [2, 4] ]")
        #expect(stackString(thrice, .vecInt) == stackString(once, .vecInt))
    }

    @Test func `a test with no answer has a negation with none`() {
        // 100 / x = 5 has no answer at 0, so neither it nor its negation keeps the 0.
        let plain = Self.run([Self.fiveIntoHundred, VecIntItem([20, 0, 3]), instruction(.vecIntFilter)])
        let negated = Self.run([Self.fiveIntoHundred, instruction(.functionNot), VecIntItem([20, 0, 3]),
                                instruction(.vecIntFilter)])
        #expect(stackString(plain, .vecInt) == "[ [20] ]")
        #expect(stackString(negated, .vecInt) == "[ [3] ]")
    }

    @Test func `not finds the topmost function that gives a bool`() {
        // `.intNegate` gives an int, and is passed over and left.
        let inty = Self.run([Self.isEven, instruction(.intNegate), instruction(.functionNot)])
        #expect(inty.stacks[.function]!.count == 2)
        let missed = Self.run([instruction(.intNegate), instruction(.functionNot)])
        #expect(Self.errorKinds(missed).contains(.notFound))
        let empty = Self.run([instruction(.functionNot)])
        #expect(Self.errorKinds(empty) == [.missingArgument])
    }

    // MARK: - Both and Either

    @Test func `both holds where the two tests hold`() {
        let inty = Self.run([Self.isLetter, Self.isUpper, instruction(.functionBoth), StringItem("aB3 cD"),
                             instruction(.stringFilter)])
        #expect(stackString(inty, .string) == #"[ "BD" ]"#)
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(inty.stacks[.function]!.isEmpty)
    }

    @Test func `either holds where one of the two tests holds`() {
        let inty = Self.run([Self.isDigit, Self.isUpper, instruction(.functionEither), StringItem("aB3 cD"),
                             instruction(.stringFilter)])
        #expect(stackString(inty, .string) == #"[ "B3D" ]"#)
        let ints = Self.run([Self.isNegative, Self.isEven, instruction(.functionEither),
                             VecIntItem([-3, -2, 1, 2]), instruction(.vecIntFilter)])
        #expect(stackString(ints, .vecInt) == "[ [-3, -2, 2] ]")
    }

    @Test func `each makes one function of its two, a test of one value`() throws {
        for joiner in [PushInstruction.functionBoth, .functionEither] {
            let inty = Self.run([Self.isNegative, Self.isEven, instruction(joiner)])
            let made = try #require(inty.stacks[.function]!.first as? FunctionItem)
            #expect(made.holes.map(\.stack) == [.int] && made.output == .bool, "\(joiner)")
            #expect(inty.stacks[.function]!.count == 1, "\(joiner)")
            #expect(FunctionInstructionTests.replays(inty, .function), "\(joiner)")
        }
    }

    /// Written `p q`: p is asked first, and q only where it must be.
    @Test func `the second test runs only where the first leaves the answer open`() {
        // q is 100 / x = 5, which has no answer at 0. In a Both guarded by "x is negative" it is
        // never asked of 0, so 0 is simply false. (Had it been asked, 0 would have no answer,
        // would pass through the map as an int, and the map would refuse the mixed results.)
        let guarded = Self.run([Self.isNegative, Self.fiveIntoHundred, instruction(.functionBoth),
                                VecIntItem([0, 20, -20]), instruction(.vecIntMap)])
        #expect(stackString(guarded, .vecBool) == "[ [false, false, false] ]",
                "0 and 20 are not negative; 100 / -20 is not 5")
        #expect(guarded.stacks[.error]!.isEmpty)
        // In an Either it is asked exactly where p fails: of 0, which then has no answer and is
        // not kept, and of 20. Of -1 it is not asked, and 100 / -1 is not 5 in any case.
        let asked = Self.run([Self.isNegative, Self.fiveIntoHundred, instruction(.functionEither),
                              VecIntItem([-1, 0, 20]), instruction(.vecIntFilter)])
        #expect(stackString(asked, .vecInt) == "[ [-1, 20] ]")
    }

    /// p is 100 / x = 5, which has no answer at 0. Nothing chooses there, so 0
    /// is not kept by either joiner, though 0 is even.
    @Test func `a first test with no answer gives no result`() {
        let both = Self.run([Self.fiveIntoHundred, Self.isEven, instruction(.functionBoth),
                             VecIntItem([0, 20, 3, 4]), instruction(.vecIntFilter)])
        #expect(stackString(both, .vecInt) == "[ [20] ]", "20 passes both; 4 fails the first")
        let either = Self.run([Self.fiveIntoHundred, Self.isEven, instruction(.functionEither),
                               VecIntItem([0, 20, 3, 4]), instruction(.vecIntFilter)])
        #expect(stackString(either, .vecInt) == "[ [20, 4] ]", "4 fails the first and is even")
    }

    @Test func `the two are found from the top down, on one type`() {
        // q is the topmost test of one value; p the next on q's type, past a test of chars.
        let inty = Self.run([Self.isNegative, Self.isLetter, Self.isEven, instruction(.functionBoth),
                             VecIntItem([-3, -2, 2]), instruction(.vecIntFilter)])
        #expect(stackString(inty, .vecInt) == "[ [-2] ]")
        #expect(inty.stacks[.function]!.count == 1, "the test of chars is left")
    }

    @Test func `with no second test on the type there is a miss`() {
        let inty = Self.run([Self.isLetter, Self.isEven, instruction(.functionBoth)])
        #expect(Self.errorKinds(inty).first == .notFound)
        // A bare `.intLT` has two holes, and is not a test of one value.
        let relation = Self.run([Self.isEven, instruction(.intLT), instruction(.functionEither)])
        #expect(Self.errorKinds(relation).contains(.notFound))
        let empty = Self.run([instruction(.functionBoth)])
        #expect(Self.errorKinds(empty) == [.missingArgument])
    }

    /// De Morgan, over a range of ints: not (p and q) is (not p) or (not q).
    @Test func `not both is either not`() {
        let values = VecIntItem(Array(-4...12))
        let left = Self.run([Self.isSmall, Self.isEven, instruction(.functionBoth), instruction(.functionNot),
                             values, instruction(.vecIntFilter)])
        let right = Self.run([Self.isSmall, instruction(.functionNot), Self.isEven, instruction(.functionNot),
                              instruction(.functionEither), values, instruction(.vecIntFilter)])
        #expect(stackString(left, .vecInt) == "[ [-3, -1, 1, 3, 5, 7, 9, 10, 11, 12] ]")
        #expect(stackString(left, .vecInt) == stackString(right, .vecInt))
    }
}
