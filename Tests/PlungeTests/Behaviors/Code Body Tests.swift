//
//  Code Body Tests.swift
//  PlungeTests
//
//  `MapDo` and `FilterDo`: a code block as the body of a map or a filter. A
//  body's result is the last thing it pushed. `MapDoVerbose` is in
//  `Code Body Verbose Tests.swift`.
//

@testable import Plunge
import Testing

@Suite
struct CodeBodyTests {

    static func run(_ program: [any Item]) -> Interpreter { FunctionInstructionTests.run(program) }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { FunctionInstructionTests.errorKinds(inty) }

    static let square = CodeItem([instruction(.intDup), instruction(.intMultiply)])

    /// Ten until 2026-12-23, when the five `MapDoVerbose` were added.
    @Test func `all fifteen are in the language`() {
        #expect(Interpreter.codeBodyBehaviors.count == 15)
        for name in Interpreter.codeBodyBehaviors.keys { #expect(Interpreter.language[name] != nil) }
    }

    // MARK: - MapDo

    @Test func `a body is run for each element and its results collected`() {
        let inty = Self.run([VecIntItem([1, 2, 3]), Self.square, instruction(.vecIntMapDo)])
        #expect(stackString(inty, .vecInt) == "[ [1, 4, 9] ]")
        #expect(inty.stacks[.code]!.isEmpty, "the body is taken")
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(FunctionInstructionTests.replays(inty, .vecInt))
    }

    /// The program this instruction is short for.
    @Test func `it is the iterator form in one instruction`() {
        let short = Self.run([VecIntItem([3, -4, 5]), Self.square, instruction(.vecIntMapDo)])
        let long = Self.run([VecIntItem([3, -4, 5]), Self.square, IntItem(0), IntItem(0), BoolItem(true),
                             instruction(.iteratorFromVecInt), instruction(.vecFromIterator)])
        #expect(stackString(short, .vecInt) == "[ [9, 16, 25] ]")
        #expect(stackString(short, .vecInt) == stackString(long, .vecInt))
    }

    @Test func `the results need not be of the elements' type`() {
        let lengths = Self.run([VecStringItem(["a", "bcd"]), CodeItem([instruction(.stringLength)]),
                                instruction(.vecStringMapDo)])
        #expect(stackString(lengths, .vecInt) == "[ [1, 3] ]")
        let upper = Self.run([StringItem("ab"), CodeItem([instruction(.charUpper)]), instruction(.stringMapDo)])
        #expect(stackString(upper, .string) == #"[ "AB" ]"#, "chars collect into a string")
    }

    /// The ruling: the last thing pushed is the result, whatever else was left.
    @Test func `the last thing a body pushed is its result, and the rest is discarded`() {
        // The body leaves a string and then an int: the int is the result.
        let body = CodeItem([StringItem("ignored"), instruction(.intInc)])
        let inty = Self.run([VecIntItem([1, 2]), body, instruction(.vecIntMapDo)])
        #expect(stackString(inty, .vecInt) == "[ [2, 3] ]")
        #expect(inty.stacks[.string]!.isEmpty, "what the sandbox held besides is gone")
        // The other way round, the strings are the results.
        let other = CodeItem([instruction(.intInc), StringItem("s")])
        let strings = Self.run([VecIntItem([1, 2]), other, instruction(.vecIntMapDo)])
        #expect(stackString(strings, .vecString) == #"[ ["s", "s"] ]"#)
    }

    @Test func `a body that pushes nothing passes its element through`() {
        let inty = Self.run([VecIntItem([1, 2]), CodeItem([]), instruction(.vecIntMapDo)])
        #expect(stackString(inty, .vecInt) == "[ [1, 2] ]")
    }

    /// `.stringFirst` gives a char for "a". For "" it refuses and pushes nothing,
    /// so that run's result is its element, a string.
    @Test func `results of more than one type refuse`() {
        let mixed = Self.run([VecStringItem(["a", ""]), CodeItem([instruction(.stringFirst)]),
                              instruction(.vecStringMapDo)])
        #expect(Self.errorKinds(mixed) == [.mixedTypes])
        #expect(mixed.stacks[.string]!.isEmpty && mixed.stacks[.vecString]!.isEmpty)
    }

    @Test func `an empty collection comes back as it is, the body not run`() {
        let inty = Self.run([VecDoubleItem([]), CodeItem([instruction(.doubleFloor)]), instruction(.vecDoubleMapDo)])
        #expect((inty.stacks[.vecDouble]!.first as? VecDoubleItem)?.value == [])
        #expect(inty.stacks[.code]!.isEmpty && inty.stacks[.error]!.isEmpty)
    }

    @Test func `a body that never ends refuses when the steps run out`() {
        let forever = CodeItem([CodeItem([instruction(.codePeekDo)]), instruction(.codePeekDo)])
        let inty = Self.run([VecIntItem([1]), forever, instruction(.vecIntMapDo)])
        #expect(Self.errorKinds(inty).contains(.outOfSteps))
        #expect(inty.stacks[.vecInt]!.isEmpty)
    }

    // MARK: - FilterDo

    @Test func `the elements whose body made true are kept, in order`() {
        let positive = CodeItem([IntItem(0), instruction(.intGT)])
        let inty = Self.run([VecIntItem([3, -1, 0, 7]), positive, instruction(.vecIntFilterDo)])
        #expect(stackString(inty, .vecInt) == "[ [3, 7] ]")
        #expect(inty.stacks[.code]!.isEmpty && inty.stacks[.error]!.isEmpty)
        #expect(FunctionInstructionTests.replays(inty, .vecInt))
        let letters = Self.run([StringItem("a1b2"), CodeItem([instruction(.charIsLetter)]),
                                instruction(.stringFilterDo)])
        #expect(stackString(letters, .string) == #"[ "ab" ]"#)
    }

    @Test func `a last push that is not true drops the element`() {
        // An int is not a bool, so nothing is kept.
        let ints = Self.run([VecIntItem([1, 2]), Self.square, instruction(.vecIntFilterDo)])
        #expect((ints.stacks[.vecInt]!.first as? VecIntItem)?.value == [])
        // A body that pushes nothing leaves the element, which is not a bool.
        let nothing = Self.run([VecIntItem([1, 2]), CodeItem([]), instruction(.vecIntFilterDo)])
        #expect((nothing.stacks[.vecInt]!.first as? VecIntItem)?.value == [])
        #expect(nothing.stacks[.error]!.isEmpty)
    }

    /// The one case where an empty body keeps anything: the element is the bool.
    @Test func `over bools, an empty body keeps the true ones`() {
        let inty = Self.run([VecBoolItem([true, false, true]), CodeItem([]), instruction(.vecBoolFilterDo)])
        #expect(stackString(inty, .vecBool) == "[ [true, true] ]")
    }

    @Test func `with no code block each waits`() {
        let inty = Self.run([VecIntItem([1]), instruction(.vecIntMapDo), instruction(.vecIntFilterDo)])
        #expect(Self.errorKinds(inty) == [.missingArgument, .missingArgument])
        #expect(stackString(inty, .vecInt) == "[ [1] ]")
    }
}
