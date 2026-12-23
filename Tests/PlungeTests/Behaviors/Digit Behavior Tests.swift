//
//  Digit Behavior Tests.swift
//  PlungeTests
//
//  Digits in a base (`.vecIntFromIntBase`, `.intFromVecIntBase`), the product
//  and the carry of digit vectors (`.vecIntConvolve`, `.vecIntCarry`), and the
//  other instructions that each do most of one benchmark problem: `.intGCD`,
//  `.intIsEven`, `.charIsVowel` and `.stringIsVowelEach` (2026-12-23).
//

@testable import Plunge
import Testing

@Suite
struct DigitBehaviorTests {

    static func run(_ program: [any Item]) -> Interpreter { BindingTableTests.run(program) }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { FunctionInstructionTests.errorKinds(inty) }

    static func top(_ inty: Interpreter, _ stack: PushStack) -> String? { inty.stacks[stack]?.first?.pretty() }

    // MARK: - Digits in a base

    @Test(arguments: [(10, 2, "[1, 0, 1, 0]"), (255, 16, "[15, 15]"), (-305, 10, "[3, 0, 5]"), (0, 7, "[0]"),
                      (Int.min, 2, "[1" + String(repeating: ", 0", count: 63) + "]")])
    func `an int's digits in a base, most significant first, its sign ignored`(n: Int, base: Int, digits: String) {
        let inty = Self.run([IntItem(n), IntItem(base), instruction(.vecIntFromIntBase)])
        #expect(Self.top(inty, .vecInt) == digits)
        #expect(inty.stacks[.int]!.isEmpty, "both ints are taken")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `digits in base 10 are the digits vecIntFromInt gives`() {
        let based = Self.run([IntItem(90_210), IntItem(10), instruction(.vecIntFromIntBase)])
        let plain = Self.run([IntItem(90_210), instruction(.vecIntFromInt)])
        #expect(Self.top(based, .vecInt) == Self.top(plain, .vecInt))
    }

    @Test(arguments: [([1, 0, 1, 0], 2, "10"), ([15, 15], 16, "255"), ([], 5, "0"), ([3, 10, 8], 10, "408")])
    func `digits read back as an int, any int counting as a digit's value`(digits: [Int], base: Int, n: String) {
        let inty = Self.run([VecIntItem(digits), IntItem(base), instruction(.intFromVecIntBase)])
        #expect(Self.top(inty, .int) == n)
        #expect(inty.stacks[.vecInt]!.isEmpty && inty.stacks[.int]!.count == 1, "the vector and the base are taken")
    }

    @Test(arguments: [PushInstruction.vecIntFromIntBase, .intFromVecIntBase, .vecIntCarry], [1, 0, -3])
    func `a base below 2 is refused`(name: PushInstruction, base: Int) {
        let inty = Self.run([VecIntItem([1, 2]), IntItem(9), IntItem(base), instruction(name)])
        #expect(Self.errorKinds(inty) == [.badCount])
    }

    @Test func `digits too many for an int refuse as an overflow`() {
        let inty = Self.run([VecIntItem([Int](repeating: 9, count: 30)), IntItem(10), instruction(.intFromVecIntBase)])
        #expect(Self.errorKinds(inty) == [.overflow])
        #expect(inty.stacks[.int]!.isEmpty)
    }

    // MARK: - Convolve and carry

    @Test func `a convolution multiplies as polynomials, with no carrying`() {
        let inty = Self.run([VecIntItem([1, 2]), VecIntItem([3, 4]), instruction(.vecIntConvolve)])
        #expect(Self.top(inty, .vecInt) == "[3, 10, 8]")
        #expect(inty.stacks[.vecInt]!.count == 1, "both vectors are taken")
        // The lengths need not match, and the order of the two does not matter.
        let uneven = Self.run([VecIntItem([1, 0, 2]), VecIntItem([5]), instruction(.vecIntConvolve)])
        #expect(Self.top(uneven, .vecInt) == "[5, 0, 10]")
        let turned = Self.run([VecIntItem([5]), VecIntItem([1, 0, 2]), instruction(.vecIntConvolve)])
        #expect(Self.top(turned, .vecInt) == "[5, 0, 10]")
    }

    @Test func `a convolution with an empty vector is empty, and one too large is refused`() {
        let empty = Self.run([VecIntItem([1, 2]), VecIntItem([]), instruction(.vecIntConvolve)])
        #expect(Self.top(empty, .vecInt) == "«vecInt []»" && empty.stacks[.error]!.isEmpty)
        let big = Self.run([VecIntItem([Int.max]), VecIntItem([2]), instruction(.vecIntConvolve)])
        #expect(Self.errorKinds(big) == [.overflow])
        let long = [Int](repeating: 1, count: 600)
        let wide = Self.run([VecIntItem(long), VecIntItem(long), instruction(.vecIntConvolve)])
        #expect(Self.errorKinds(wide) == [.sizeRefusal])
    }

    @Test(arguments: [([3, 10, 8], 10, "[4, 0, 8]"), ([9, 9], 10, "[9, 9]"), ([0, 12], 10, "[1, 2]"),
                      ([99, 99], 10, "[1, 0, 8, 9]"), ([1, 3], 2, "[1, 0, 1]"), ([], 10, "«vecInt []»"),
                      ([1, -1], 10, "[0, 9]"), ([0, -1], 10, "[-1, 9, 9]")])
    func `a carry brings every digit into range and keeps the number's value`(digits: [Int], base: Int,
                                                                              carried: String) {
        let inty = Self.run([VecIntItem(digits), IntItem(base), instruction(.vecIntCarry)])
        #expect(Self.top(inty, .vecInt) == carried)
        #expect(inty.stacks[.error]!.isEmpty)
    }

    /// The route the two are for: 12 × 34 = 408.
    @Test func `a long product is a convolution, then a carry`() {
        let inty = Self.run([IntItem(12), instruction(.vecIntFromInt), IntItem(34), instruction(.vecIntFromInt),
                             instruction(.vecIntConvolve), IntItem(10), instruction(.vecIntCarry),
                             instruction(.intFromVecInt)])
        #expect(Self.top(inty, .int) == "408")
    }

    // MARK: - The one-instruction answers

    @Test(arguments: [(12, 18, 6), (18, 12, 6), (-12, 18, 6), (7, 0, 7), (0, 0, 0), (17, 5, 1),
                      (Int.min, 6, 2)])
    func `the greatest common divisor is never negative`(a: Int, b: Int, divisor: Int) {
        let inty = Self.run([IntItem(a), IntItem(b), instruction(.intGCD)])
        #expect(inty.stacks[.int]!.map { $0.pretty() } == ["\(divisor)"], "both ints are taken")
    }

    @Test func `the one divisor an int cannot hold is refused`() {
        #expect(Self.errorKinds(Self.run([IntItem(Int.min), IntItem(0), instruction(.intGCD)])) == [.overflow])
        #expect(Self.errorKinds(Self.run([IntItem(Int.min), IntItem(Int.min), instruction(.intGCD)])) == [.overflow])
    }

    @Test(arguments: [(4, true), (7, false), (0, true), (-3, false), (-8, true)])
    func `even is asked and the int left`(n: Int, even: Bool) {
        let inty = Self.run([IntItem(n), instruction(.intIsEven)])
        #expect(Self.top(inty, .bool) == "\(even)" && Self.top(inty, .int) == "\(n)")
    }

    static func isVowel(_ char: Character) -> Bool {
        let inty = run([CharItem(char), instruction(.charIsVowel)])
        #expect(inty.stacks[.char]!.count == 1, "the char is left")
        return top(inty, .bool) == "true"
    }

    @Test func `the vowels are a, e, i, o and u in either case`() {
        #expect("aeiouAEIOU".allSatisfy(Self.isVowel))
        #expect(!"yYb3 ñ".contains(where: Self.isVowel))
    }

    /// Until the maintainer's ruling of 2026-12-23 an accented vowel was not one,
    /// and this test said so of é.
    @Test func `an accented vowel is a vowel, and a letter that is not a plain one with marks is not`() {
        #expect("éÈïõûÅąǘ".allSatisfy(Self.isVowel))
        // Two marks on one letter, and a vowel written as a letter and a mark.
        #expect(Self.isVowel("É\u{301}") && Self.isVowel("e\u{301}"))
        // No decomposition, or another letter altogether.
        #expect(!"øØæœıÿαа".contains(where: Self.isVowel))
    }

    @Test func `a string's vowels as a mask, the string left`() {
        let inty = Self.run([StringItem("Queue up"), instruction(.stringIsVowelEach)])
        #expect(Self.top(inty, .vecBool) == "[false, true, true, true, true, false, true, false]")
        #expect(Self.top(inty, .string) == "\"Queue up\"")
        let accented = Self.run([StringItem("café"), instruction(.stringIsVowelEach)])
        #expect(Self.top(accented, .vecBool) == "[false, true, false, true]")
    }
}
