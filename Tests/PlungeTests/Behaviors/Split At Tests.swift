//
//  Split At Tests.swift
//  PlungeTests
//
//  `SplitAt`: a collection cut before each element whose mask is true, for the
//  four vectors and strings.
//

@testable import Plunge
import Testing

@Suite
struct SplitAtTests {

    static func run(_ program: [any Item]) -> Interpreter { FunctionInstructionTests.run(program) }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { FunctionInstructionTests.errorKinds(inty) }

    @Test func `the five collections have one`() {
        for prefix in ["vecBool", "vecInt", "vecDouble", "vecString", "string"] {
            #expect(Interpreter.language[PushInstruction(rawValue: prefix + "SplitAt")!] != nil)
        }
    }

    @Test func `a true starts a piece`() {
        let inty = Self.run([VecIntItem([1, 2, 3, 4, 5]), VecBoolItem([false, false, true, false, true]),
                             instruction(.vecIntSplitAt)])
        #expect(stackString(inty, .code) == "[ ( [1, 2] [3, 4] [5] ) ]")
        #expect(stackString(inty, .vecInt) == "[ ]", "the vector is taken")
        #expect(stackString(inty, .vecBool) == "[ [false, false, true, false, true] ]", "the mask is left")
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(FunctionInstructionTests.replays(inty, .code))
    }

    @Test func `a string's pieces are a vector of strings`() {
        let inty = Self.run([StringItem("oneTwoThree"),
                             VecBoolItem([false, false, false, true, false, false, true, false, false, false, false]),
                             instruction(.stringSplitAt)])
        #expect(stackString(inty, .vecString) == #"[ ["one", "Two", "Three"] ]"#)
        #expect(stackString(inty, .string) == "[ ]")
        #expect(FunctionInstructionTests.replays(inty, .vecString))
    }

    /// camelCase into words: the mask of capitals is where each word starts.
    @Test func `the mask of capitals splits camel case into words`() {
        // `.stringIsUpperEach` reads the string and leaves it for the split.
        let inty = Self.run([StringItem("oneTwoThree"), instruction(.stringIsUpperEach),
                             instruction(.stringSplitAt)])
        #expect(stackString(inty, .vecString) == #"[ ["one", "Two", "Three"] ]"#)
        #expect(stackString(inty, .string) == "[ ]", "the split took it")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `the other vectors' pieces are code blocks of vectors`() {
        let doubles = Self.run([VecDoubleItem([1.5, 2.5, 3.5]), VecBoolItem([true, true, false]),
                                instruction(.vecDoubleSplitAt)])
        #expect(stackString(doubles, .code) == "[ ( [1.5] [2.5, 3.5] ) ]")
        let strings = Self.run([VecStringItem(["a", "b"]), VecBoolItem([false, true]),
                                instruction(.vecStringSplitAt)])
        #expect(stackString(strings, .code) == #"[ ( ["a"] ["b"] ) ]"#)
    }

    @Test func `the first element starts a piece whatever its mask says, so no piece is empty`() {
        let marked = Self.run([VecIntItem([1, 2, 3]), VecBoolItem([true, false, true]), instruction(.vecIntSplitAt)])
        let unmarked = Self.run([VecIntItem([1, 2, 3]), VecBoolItem([false, false, true]),
                                 instruction(.vecIntSplitAt)])
        #expect(stackString(marked, .code) == "[ ( [1, 2] [3] ) ]")
        #expect(stackString(marked, .code) == stackString(unmarked, .code))
    }

    @Test func `all false gives one piece, all true one each, and an empty collection none`() {
        let whole = Self.run([VecIntItem([1, 2, 3]), VecBoolItem([false, false, false]),
                              instruction(.vecIntSplitAt)])
        #expect(stackString(whole, .code) == "[ ( [1, 2, 3] ) ]")
        let each = Self.run([VecIntItem([1, 2, 3]), VecBoolItem([true, true, true]), instruction(.vecIntSplitAt)])
        #expect(stackString(each, .code) == "[ ( [1] [2] [3] ) ]")
        let none = Self.run([VecIntItem([]), VecBoolItem([]), instruction(.vecIntSplitAt)])
        #expect(stackString(none, .code) == "[ ( ) ]")
        let noText = Self.run([StringItem(""), VecBoolItem([]), instruction(.stringSplitAt)])
        #expect(stackString(noText, .vecString) == "[ «vecStr []» ]")
    }

    /// The mask is found by length, from the top of `.vecBool` down.
    @Test func `the mask is the first vector of bools with as many elements`() {
        let found = Self.run([StringItem("abc"), VecBoolItem([false, true, false]), VecBoolItem([true]),
                              instruction(.stringSplitAt)])
        #expect(stackString(found, .vecString) == #"[ ["a", "bc"] ]"#)
        #expect(found.stacks[.vecBool]!.count == 2, "both masks are left")
        let missed = Self.run([StringItem("abc"), VecBoolItem([true]), instruction(.stringSplitAt)])
        #expect(Self.errorKinds(missed) == [.notFound])
        #expect(stackString(missed, .string) == "[ ]", "a miss still takes the collection, as KeepWhere's does")
    }

    @Test func `on vecBool the mask is the top vector and the collection the first below of that length`() {
        let inty = Self.run([VecBoolItem([true, true, false]), VecBoolItem([true]),
                             VecBoolItem([false, false, true]), instruction(.vecBoolSplitAt)])
        #expect(stackString(inty, .code) == "[ ( [true, true] [false] ) ]")
        #expect(stackString(inty, .vecBool) == "[ [false, false, true] [true] ]",
                "the mask it read, and the one passed over")
    }

    /// The same cuts by a test of neighbors and by a mask of where pieces start.
    @Test func `split where and split at make the same cuts`() {
        let byTest = Self.run([instruction(.intGT), VecIntItem([1, 2, 5, 3, 4, 1]), instruction(.vecIntSplitWhere)])
        let byMask = Self.run([VecIntItem([1, 2, 5, 3, 4, 1]), VecBoolItem([false, false, false, true, false, true]),
                               instruction(.vecIntSplitAt)])
        #expect(stackString(byTest, .code) == stackString(byMask, .code))
    }

    @Test func `a split by a mask cannot refuse`() {
        let fallible = Set(Interpreter.instructions(declaring: .fallible))
        for prefix in ["vecBool", "vecInt", "vecDouble", "vecString", "string"] {
            #expect(!fallible.contains(PushInstruction(rawValue: prefix + "SplitAt")!))
        }
    }
}
