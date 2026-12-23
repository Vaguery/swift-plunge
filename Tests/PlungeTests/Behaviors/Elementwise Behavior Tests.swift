//
//  Elementwise Behavior Tests.swift
//  PlungeTests
//
//  Element-wise vector operations: `a b .op`, with `a` the first vector below
//  the top `b` of the same length (the sieve); arithmetic and logic take the
//  pair, dot products and comparisons read it.
//

@testable import Plunge
import Testing

@Suite
struct ElementwiseBehaviorTests {

    static func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(program: program)
        inty.run(stepLimit: 1_000)
        return inty
    }

    /// The top of `stack` re-run from its crux on a fresh interpreter: the same
    /// value, nothing else on that stack, and no error.
    static func replays(_ inty: Interpreter, _ stack: PushStack) -> Bool {
        let top = inty.stacks[stack]!.first!
        let fresh = Interpreter()
        fresh.load(program: top.crux())
        fresh.run(stepLimit: 1_000)
        return fresh.stacks[stack]!.map { $0.pretty() } == [top.pretty()] && fresh.stacks[.error]!.isEmpty
    }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] {
        inty.stacks[.error]!.compactMap { ($0 as? ErrorItem)?.kind }
    }

    @Test func `arithmetic combines adjacent vectors in written order`() {
        let inty = Self.run([VecIntItem([10, 20, 30]), VecIntItem([1, 2, 3]), instruction(.vecIntSubtract)])
        #expect(stackString(inty, .vecInt) == "[ [9, 18, 27] ]")
        #expect(Self.replays(inty, .vecInt))

        let doubles = Self.run([VecDoubleItem([1, 2]), VecDoubleItem([4, 8]), instruction(.vecDoubleDivide)])
        #expect(stackString(doubles, .vecDouble) == "[ [0.25, 0.25] ]")
    }

    @Test func `the partner is the first same-length vector, past a shorter one`() {
        let inty = Self.run([VecIntItem([100, 200]), VecIntItem([7]), VecIntItem([1, 2]), instruction(.vecIntAdd)])
        #expect(stackString(inty, .vecInt) == "[ [101, 202] [7] ]", "[7] is passed over and left")
        #expect(Self.replays(inty, .vecInt))
    }

    @Test func `no same-length partner is a miss that still takes the top`() {
        let inty = Self.run([VecIntItem([7]), VecIntItem([1, 2]), instruction(.vecIntAdd)])
        #expect(stackString(inty, .vecInt) == "[ [7] ]")
        #expect(Self.errorKinds(inty) == [.notFound])
    }

    @Test func `a lone vector starves and is shelved`() {
        let inty = Self.run([VecIntItem([1, 2]), instruction(.vecIntAdd)])
        #expect(stackString(inty, .vecInt) == "[ [1, 2] ]")
        #expect(Self.errorKinds(inty) == [.missingArgument])
        #expect(stackString(inty, .function) == "[ «fn (vecInt, vecInt) -> vecInt: $0 $1 .vecIntAdd» ]")
    }

    @Test func `arithmetic refuses as its scalar does, naming the index`() {
        let zero = Self.run([VecIntItem([4, 6]), VecIntItem([2, 0]), instruction(.vecIntQuot)])
        #expect(zero.stacks[.vecInt]!.isEmpty, "both taken")
        let message = (zero.stacks[.error]!.first as? ErrorItem)?.value ?? ""
        #expect(message.contains("at index 1") && message.contains("Divide by zero"))

        let overflow = Self.run([VecIntItem([Int.max]), VecIntItem([1]), instruction(.vecIntAdd)])
        #expect(overflow.stacks[.error]!.count == 1)
        let infinite = Self.run([VecDoubleItem([1]), VecDoubleItem([0]), instruction(.vecDoubleDivide)])
        #expect(infinite.stacks[.vecDouble]!.isEmpty && infinite.stacks[.error]!.count == 1)
    }

    @Test func `dot products read the pair`() {
        let inty = Self.run([VecIntItem([1, 2, 3]), VecIntItem([4, 5, 6]), instruction(.vecIntDot)])
        #expect(stackString(inty, .int) == "[ 32 ]")
        #expect(inty.stacks[.vecInt]!.count == 2, "both read and left")
        #expect(Self.replays(inty, .int))

        let empty = Self.run([VecDoubleItem([]), VecDoubleItem([]), instruction(.vecDoubleDot)])
        #expect(stackString(empty, .double) == "[ 0.0 ]")
    }

    @Test func `comparisons give a vector of bools and leave the pair`() {
        let inty = Self.run([VecIntItem([1, 5, 3]), VecIntItem([2, 5, 1]), instruction(.vecIntLTEach)])
        #expect(stackString(inty, .vecBool) == "[ [true, false, false] ]")
        #expect(inty.stacks[.vecInt]!.count == 2)
        #expect(Self.replays(inty, .vecBool))

        let strings = Self.run([VecStringItem(["a", "b"]), VecStringItem(["a", "c"]), instruction(.vecStringEqEach)])
        #expect(stackString(strings, .vecBool) == "[ [true, false] ]")

        // Every NaN is one value, above every number (the vector rules).
        let nan = Self.run([VecDoubleItem([.nan, 1]), VecDoubleItem([.nan, .nan]), instruction(.vecDoubleEqEach)])
        #expect(stackString(nan, .vecBool) == "[ [true, false] ]")
        let above = Self.run([VecDoubleItem([.nan]), VecDoubleItem([1]), instruction(.vecDoubleGTEach)])
        #expect(stackString(above, .vecBool) == "[ [true] ]")
    }

    @Test func `a comparison of a pair of bool vectors replays on its own stack`() {
        let inty = Self.run([VecBoolItem([true, false]), VecBoolItem([true, true]), instruction(.vecBoolEqEach)])
        #expect(stackString(inty, .vecBool) == "[ [true, false] [true, true] [true, false] ]")
        #expect(Self.replays(inty, .vecBool))
    }

    @Test func `logic on vectors of bools`() {
        let inty = Self.run([VecBoolItem([true, true, false]), VecBoolItem([true, false, false]),
                             instruction(.vecBoolOr), instruction(.vecBoolNot)])
        #expect(stackString(inty, .vecBool) == "[ [false, false, true] ]")
        #expect(Self.replays(inty, .vecBool))
    }

    // MARK: - Every element with one scalar

    @Test func `comparing every element with one value gives a vector of bools`() {
        let ints = Self.run([VecIntItem([5, 12, 9]), IntItem(9), instruction(.vecIntGTInt)])
        #expect(stackString(ints, .vecBool) == "[ [false, true, false] ]")
        let less = Self.run([VecIntItem([5, 12, 9]), IntItem(9), instruction(.vecIntLTInt)])
        #expect(stackString(less, .vecBool) == "[ [true, false, false] ]")
        let equal = Self.run([VecIntItem([5, 12, 9]), IntItem(9), instruction(.vecIntEqInt)])
        #expect(stackString(equal, .vecBool) == "[ [false, false, true] ]")

        let doubles = Self.run([VecDoubleItem([0.5, 2.5]), DoubleItem(1), instruction(.vecDoubleGTDouble)])
        #expect(stackString(doubles, .vecBool) == "[ [false, true] ]")
        let strings = Self.run([VecStringItem(["ant", "bee", "cat"]), StringItem("bee"),
                                instruction(.vecStringEqString)])
        #expect(stackString(strings, .vecBool) == "[ [false, true, false] ]")
        let before = Self.run([VecStringItem(["ant", "bee", "cat"]), StringItem("bee"),
                               instruction(.vecStringLTString)])
        #expect(stackString(before, .vecBool) == "[ [true, false, false] ]")
    }

    @Test func `comparing every char of a string with one char`() {
        let dashes = Self.run([StringItem("a-b-c"), CharItem("-"), instruction(.stringEqChar)])
        #expect(stackString(dashes, .vecBool) == "[ [false, true, false, true, false] ]")
        let early = Self.run([StringItem("adz"), CharItem("m"), instruction(.stringLTChar)])
        #expect(stackString(early, .vecBool) == "[ [true, true, false] ]")
        let late = Self.run([StringItem("adz"), CharItem("m"), instruction(.stringGTChar)])
        #expect(stackString(late, .vecBool) == "[ [false, false, true] ]")
    }

    @Test func `at least and at most between matching elements include equality`() {
        let pair: [any Item] = [VecIntItem([1, 5, 3]), VecIntItem([2, 5, 1])]
        let most = Self.run(pair + [instruction(.vecIntLTEEach)])
        #expect(stackString(most, .vecBool) == "[ [true, true, false] ]")
        let least = Self.run(pair + [instruction(.vecIntGTEEach)])
        #expect(stackString(least, .vecBool) == "[ [false, true, true] ]")
        let negated = Self.run(pair + [instruction(.vecIntLTEach), instruction(.vecBoolNot)])
        #expect(stackString(negated, .vecBool) == stackString(least, .vecBool), "≥ is not <")
        #expect(stackString(least, .vecInt) == "[ [2, 5, 1] [1, 5, 3] ]", "both are left")
        #expect(Self.replays(least, .vecBool))

        let doubles = Self.run([VecDoubleItem([0.5, 1, 2.5]), VecDoubleItem([1, 1, 1]),
                                instruction(.vecDoubleGTEEach), instruction(.vecDoubleLTEEach)])
        #expect(stackString(doubles, .vecBool) == "[ [true, true, false] [false, true, true] ]")
        let strings = Self.run([VecStringItem(["ant", "bee"]), VecStringItem(["bee", "bee"]),
                                instruction(.vecStringGTEEach), instruction(.vecStringLTEEach)])
        #expect(stackString(strings, .vecBool) == "[ [true, true] [false, true] ]")
        let chars = Self.run([StringItem("abc"), StringItem("bbb"), instruction(.stringGTEEach),
                              instruction(.stringLTEEach)])
        #expect(stackString(chars, .vecBool) == "[ [true, true, false] [false, true, true] ]")
        // The pair is found by length, as for the three older relations.
        let unequal = Self.run([VecIntItem([1, 2]), VecIntItem([1]), instruction(.vecIntGTEEach)])
        #expect(unequal.stacks[.vecBool]!.isEmpty)
    }

    /// "At least" and "at most" (2026-12-23). Each is its strict form or equality,
    /// and the negation of the other strict form.
    @Test func `at least and at most include the value itself`() {
        let least = Self.run([VecIntItem([5, 12, 9]), IntItem(9), instruction(.vecIntGTEInt)])
        #expect(stackString(least, .vecBool) == "[ [false, true, true] ]")
        let most = Self.run([VecIntItem([5, 12, 9]), IntItem(9), instruction(.vecIntLTEInt)])
        #expect(stackString(most, .vecBool) == "[ [true, false, true] ]")
        let negated = Self.run([VecIntItem([5, 12, 9]), IntItem(9), instruction(.vecIntLTInt),
                                instruction(.vecBoolNot)])
        #expect(stackString(negated, .vecBool) == stackString(least, .vecBool), "≥ is not <")
        #expect(stackString(least, .vecInt) == "[ [5, 12, 9] ]" && stackString(least, .int) == "[ 9 ]",
                "both are left")
        #expect(Self.replays(least, .vecBool))

        let doubles = Self.run([VecDoubleItem([0.5, 1, 2.5]), DoubleItem(1), instruction(.vecDoubleGTEDouble),
                                instruction(.vecDoubleLTEDouble)])
        #expect(stackString(doubles, .vecBool) == "[ [true, true, false] [false, true, true] ]")
        let strings = Self.run([VecStringItem(["ant", "bee", "cat"]), StringItem("bee"),
                                instruction(.vecStringGTEString), instruction(.vecStringLTEString)])
        #expect(stackString(strings, .vecBool) == "[ [true, true, false] [false, true, true] ]")
        let chars = Self.run([StringItem("amz"), CharItem("m"), instruction(.stringGTEChar),
                              instruction(.stringLTEChar)])
        #expect(stackString(chars, .vecBool) == "[ [true, true, false] [false, true, true] ]")
        let empty = Self.run([VecIntItem([]), IntItem(3), instruction(.vecIntGTEInt)])
        #expect((empty.stacks[.vecBool]!.first as? VecBoolItem)?.value == [])
    }

    @Test func `a comparison with one value leaves both arguments, and replays`() {
        let inty = Self.run([VecIntItem([5, 12, 9]), IntItem(9), instruction(.vecIntGTInt)])
        #expect(stackString(inty, .vecInt) == "[ [5, 12, 9] ]")
        #expect(stackString(inty, .int) == "[ 9 ]")
        #expect(Self.replays(inty, .vecBool))
        let text = Self.run([StringItem("a-b"), CharItem("-"), instruction(.stringEqChar)])
        #expect(stackString(text, .string) == "[ \"a-b\" ]")
        #expect(text.stacks[.char]!.count == 1)
        #expect(Self.replays(text, .vecBool))
    }

    @Test func `a comparison with one value follows the vectors' order`() {
        // Every NaN is one value, above every number, as for `Each`.
        let nan = Self.run([VecDoubleItem([.nan, 1]), DoubleItem(1), instruction(.vecDoubleGTDouble)])
        #expect(stackString(nan, .vecBool) == "[ [true, false] ]")
        let empty = Self.run([VecIntItem([]), IntItem(3), instruction(.vecIntEqInt)])
        #expect((empty.stacks[.vecBool]!.first as? VecBoolItem)?.value == [])
    }

    // MARK: - Two strings, char by char

    @Test func `two strings compare char by char into a vector of bools`() {
        let equal = Self.run([StringItem("jelly"), StringItem("hello"), instruction(.stringEqEach)])
        #expect(stackString(equal, .vecBool) == "[ [false, true, true, true, false] ]")
        // `a b`: whether a's char is less than b's, in Unicode order.
        let less = Self.run([StringItem("abc"), StringItem("bbb"), instruction(.stringLTEach)])
        #expect(stackString(less, .vecBool) == "[ [true, false, false] ]")
        let greater = Self.run([StringItem("abc"), StringItem("bbb"), instruction(.stringGTEach)])
        #expect(stackString(greater, .vecBool) == "[ [false, false, true] ]")
        let empty = Self.run([StringItem(""), StringItem(""), instruction(.stringEqEach)])
        #expect((empty.stacks[.vecBool]!.first as? VecBoolItem)?.value == [])
    }

    @Test func `a string comparison finds the first string below of the same length`() {
        // "help" is passed over and left, as a vector of another length is.
        let inty = Self.run([StringItem("jelly"), StringItem("help"), StringItem("hello"),
                             instruction(.stringEqEach)])
        #expect(stackString(inty, .vecBool) == "[ [false, true, true, true, false] ]")
        #expect(inty.stacks[.string]!.count == 3)
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(Self.replays(inty, .vecBool))
    }

    @Test func `a string comparison with no string of the same length is a miss`() {
        let inty = Self.run([StringItem("help"), StringItem("hello"), instruction(.stringEqEach)])
        #expect(inty.stacks[.vecBool]!.isEmpty)
        // A comparison reads, so both strings are left.
        #expect(inty.stacks[.string]!.count == 2)
        #expect((inty.stacks[.error]!.first as? ErrorItem)?.kind == .notFound)
        #expect(inty.stacks[.error]!.count == 1)
    }

    // MARK: - One vector, element by element

    @Test func `the absolute value of every element`() {
        let ints = Self.run([VecIntItem([-3, 0, 4]), instruction(.vecIntAbs)])
        #expect(stackString(ints, .vecInt) == "[ [3, 0, 4] ]")
        #expect(ints.stacks[.error]!.isEmpty)
        #expect(Self.replays(ints, .vecInt))
        let doubles = Self.run([VecDoubleItem([-1.5, 2.0, -0.0]), instruction(.vecDoubleAbs)])
        #expect((doubles.stacks[.vecDouble]!.first as? VecDoubleItem)?.value == [1.5, 2.0, 0.0])
        #expect(Self.replays(doubles, .vecDouble))
    }

    @Test func `the absolute values of an empty vector are an empty vector`() {
        let inty = Self.run([VecIntItem([]), instruction(.vecIntAbs)])
        #expect(stackString(inty, .vecInt) == "[ «vecInt []» ]")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `an element whose absolute value overflows refuses the whole, naming its index`() {
        let inty = Self.run([VecIntItem([1, .min, -2]), instruction(.vecIntAbs)])
        // The vector is taken, as `.intAbs` takes the int it refuses.
        #expect(inty.stacks[.vecInt]!.isEmpty)
        #expect(Self.errorKinds(inty) == [.overflow])
        let message = (inty.stacks[.error]!.first as? ErrorItem)?.value ?? ""
        #expect(message.contains("at index 1") && message.contains(".vecIntAbs"))
    }

    @Test func `values do not depend on recording`() {
        let program: [any Item] = [VecIntItem([3, 1]), VecIntItem([9]), VecIntItem([2, 2]),
                                   instruction(.vecIntMultiply), VecIntItem([1, 1]), instruction(.vecIntGTEach)]
        let on = Self.run(program)
        let off = Interpreter()
        off.load(program: program)
        off.run(stepLimit: 1_000)
        for stack in PushStack.allCases where stack != .function {
            #expect(stackString(on, stack) == stackString(off, stack), "\(stack)")
        }
    }
}
