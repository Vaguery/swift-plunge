//
//  Code Collection Tests.swift
//  PlungeTests
//
//  A code block's root items as a collection: `.codeMapRoot`, the
//  `FromCodeItems` and `codeFromVecX` conversions, `.codeGatherRoot` and
//  `.codeKeepWhereRoot`.
//

@testable import Plunge
import Testing

@Suite
struct CodeCollectionTests {

    static func run(_ program: [any Item]) -> Interpreter { FunctionInstructionTests.run(program) }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { FunctionInstructionTests.errorKinds(inty) }

    static func replays(_ inty: Interpreter, _ stack: PushStack) -> Bool {
        FunctionInstructionTests.replays(inty, stack)
    }

    static let mixed = CodeItem([IntItem(1), StringItem("a"), IntItem(2), CharItem("c"), DoubleItem(2.5),
                                 BoolItem(true), CodeItem([IntItem(9)]), IntItem(3)])

    @Test func `all thirteen are in the language`() {
        #expect(Interpreter.codeCollectionBehaviors.count == 13)
        for name in Interpreter.codeCollectionBehaviors.keys { #expect(Interpreter.language[name] != nil) }
    }

    // MARK: - codeMapRoot

    /// The pieces of a vector come as a code block of vectors. A function of a
    /// vector, mapped over them, gives a code block of values, which is a vector.
    @Test func `a function mapped over the chunks of a vector gives a value for each`() {
        let inty = Self.run([instruction(.vecIntSum), VecIntItem([1, 2, 3, 4, 5]), IntItem(2),
                             instruction(.vecIntChunks), instruction(.codeMapRoot)])
        #expect(stackString(inty, .code) == "[ ( 3 7 5 ) ]")
        #expect(inty.stacks[.function]!.isEmpty, "the function is taken")
        #expect(Self.errorKinds(inty) == [.missingArgument], "only the bare instruction's own, when it was shelved")
        #expect(Self.replays(inty, .code))
        let vector = Self.run([instruction(.vecIntSum), VecIntItem([1, 2, 3, 4, 5]), IntItem(2),
                               instruction(.vecIntChunks), instruction(.codeMapRoot), instruction(.vecFromCode)])
        #expect(stackString(vector, .vecInt) == "[ [3, 7, 5] ]")
    }

    @Test func `items of another type pass through unchanged`() {
        let inty = Self.run([instruction(.intInc), CodeItem([IntItem(1), StringItem("a"), IntItem(2)]),
                             instruction(.codeMapRoot)])
        #expect(stackString(inty, .code) == #"[ ( 2 "a" 3 ) ]"#)
        let untouched = Self.run([instruction(.intInc), CodeItem([StringItem("a"), CharItem("b")]),
                                  instruction(.codeMapRoot)])
        #expect(stackString(untouched, .code) == #"[ ( "a" 'b' ) ]"#, "no item fits, so it comes back as it was")
        #expect(untouched.stacks[.function]!.isEmpty, "the function is taken all the same")
    }

    @Test func `a nested code block is one item`() {
        let nested = CodeItem([IntItem(1), CodeItem([IntItem(2), IntItem(3)]), IntItem(4)])
        let onInts = Self.run([instruction(.intInc), nested, instruction(.codeMapRoot)])
        #expect(stackString(onInts, .code) == "[ ( 2 ( 2 3 ) 5 ) ]", "the ints inside are not reached")
        // A function of a code block takes the nested one whole.
        let onCode = Self.run([instruction(.codeReverseRoot), nested, instruction(.codeMapRoot)])
        #expect(stackString(onCode, .code) == "[ ( 1 ( 3 2 ) 4 ) ]")
    }

    @Test func `the results need not be of the items' type`() {
        let inty = Self.run([instruction(.intIsPositive), CodeItem([IntItem(4), IntItem(-4), StringItem("a")]),
                             instruction(.codeMapRoot)])
        #expect(stackString(inty, .code) == #"[ ( true false "a" ) ]"#)
    }

    /// The first hole takes the item; the rest are read from the run and left.
    @Test func `the function's other holes are read from the run and left`() {
        let inty = Self.run([instruction(.intSubtract), IntItem(10), CodeItem([IntItem(1), IntItem(2)]),
                             instruction(.codeMapRoot)])
        #expect(stackString(inty, .code) == "[ ( -9 -8 ) ]", "each item less 10")
        #expect(stackString(inty, .int) == "[ 10 ]", "the 10 is read and left")
    }

    @Test func `an application with no result passes its item through`() {
        // 100 / x refuses at 0.
        let hundredOver = FunctionItem(body: [IntItem(100), instruction(.intQuot)],
                                       holes: [FunctionItem.Hole(stack: .int, positions: [1])], output: .int)
        let inty = Self.run([hundredOver, CodeItem([IntItem(5), IntItem(0), IntItem(20)]),
                             instruction(.codeMapRoot)])
        #expect(stackString(inty, .code) == "[ ( 20 0 5 ) ]")
        #expect(inty.stacks[.error]!.isEmpty, "the sandbox keeps the refusal")
    }

    @Test func `an empty code block maps to an empty one`() {
        let inty = Self.run([instruction(.intInc), CodeItem([]), instruction(.codeMapRoot)])
        #expect(stackString(inty, .code) == "[ ( ) ]")
    }

    @Test func `with nothing that fits a map misses, and with no function it waits`() {
        // A function with no hole has nowhere to put an item.
        let constant = FunctionItem(body: [IntItem(1)], holes: [], output: .int)
        let missed = Self.run([constant, CodeItem([IntItem(1)]), instruction(.codeMapRoot)])
        #expect(Self.errorKinds(missed) == [.notFound])
        #expect(stackString(missed, .code) == "[ ]", "a miss takes the code block, as a vector's map does")
        let waiting = Self.run([CodeItem([IntItem(1)]), instruction(.codeMapRoot)])
        #expect(Self.errorKinds(waiting) == [.missingArgument])
        #expect(stackString(waiting, .code) == "[ ( 1 ) ]", "nothing is taken")
    }

    // MARK: - FromCodeItems

    @Test func `the items of one type are collected in order, the rest skipped`() {
        let ints = Self.run([Self.mixed, instruction(.vecIntFromCodeItems)])
        #expect(stackString(ints, .vecInt) == "[ [1, 2, 3] ]", "the 9 inside the nested code block is not reached")
        #expect(stackString(ints, .code) == "[ ]", "the code block is taken")
        #expect(ints.stacks[.error]!.isEmpty)
        #expect(Self.replays(ints, .vecInt))
        #expect(stackString(Self.run([Self.mixed, instruction(.vecStringFromCodeItems)]), .vecString)
                == #"[ ["a"] ]"#)
        #expect(stackString(Self.run([Self.mixed, instruction(.vecDoubleFromCodeItems)]), .vecDouble)
                == "[ [2.5] ]")
        #expect(stackString(Self.run([Self.mixed, instruction(.vecBoolFromCodeItems)]), .vecBool) == "[ [true] ]")
        #expect(stackString(Self.run([Self.mixed, instruction(.stringFromCodeItems)]), .string) == #"[ "c" ]"#)
    }

    @Test func `a code block with none of the type gives an empty collection`() {
        let inty = Self.run([CodeItem([StringItem("a")]), instruction(.vecIntFromCodeItems)])
        #expect((inty.stacks[.vecInt]!.first as? VecIntItem)?.value == [])
        let text = Self.run([CodeItem([]), instruction(.stringFromCodeItems)])
        #expect((text.stacks[.string]!.first as? StringItem)?.value == "")
    }

    /// `.vecFromCode` refuses a code block of mixed types; this searches one.
    @Test func `where vecFromCode refuses a mixed code block, this takes what is there`() {
        let refused = Self.run([Self.mixed, instruction(.vecFromCode)])
        #expect(refused.stacks[.vecInt]!.isEmpty && !refused.stacks[.error]!.isEmpty)
        let taken = Self.run([Self.mixed, instruction(.vecIntFromCodeItems)])
        #expect(stackString(taken, .vecInt) == "[ [1, 2, 3] ]")
    }

    // MARK: - codeFromVecX

    @Test func `a collection's elements become the root items of a code block`() {
        let ints = Self.run([VecIntItem([1, 2, 3]), instruction(.codeFromVecInt)])
        #expect(stackString(ints, .code) == "[ ( 1 2 3 ) ]")
        #expect(stackString(ints, .vecInt) == "[ ]", "the vector is taken")
        #expect(Self.replays(ints, .code))
        #expect(stackString(Self.run([StringItem("ab"), instruction(.codeFromString)]), .code) == "[ ( 'a' 'b' ) ]")
        #expect(stackString(Self.run([VecStringItem(["a", "b"]), instruction(.codeFromVecString)]), .code)
                == #"[ ( "a" "b" ) ]"#)
        #expect(stackString(Self.run([VecBoolItem([true, false]), instruction(.codeFromVecBool)]), .code)
                == "[ ( true false ) ]")
        #expect(stackString(Self.run([VecDoubleItem([1.5, 2.5]), instruction(.codeFromVecDouble)]), .code)
                == "[ ( 1.5 2.5 ) ]")
        #expect(stackString(Self.run([VecIntItem([]), instruction(.codeFromVecInt)]), .code) == "[ ( ) ]")
    }

    @Test func `quote wraps the whole vector as one item, where this spreads its elements`() {
        #expect(stackString(Self.run([VecIntItem([1, 2]), instruction(.vecIntQuote)]), .code) == "[ ( [1, 2] ) ]")
        #expect(stackString(Self.run([VecIntItem([1, 2]), instruction(.codeFromVecInt)]), .code) == "[ ( 1 2 ) ]")
    }

    @Test func `to a code block and back is the collection`() {
        let ints = Self.run([VecIntItem([3, 1, 2]), instruction(.codeFromVecInt), instruction(.vecIntFromCodeItems)])
        #expect(stackString(ints, .vecInt) == "[ [3, 1, 2] ]")
        let text = Self.run([StringItem("abc"), instruction(.codeFromString), instruction(.stringFromCodeItems)])
        #expect(stackString(text, .string) == #"[ "abc" ]"#)
        let viaVecFromCode = Self.run([VecIntItem([3, 1, 2]), instruction(.codeFromVecInt),
                                       instruction(.vecFromCode)])
        #expect(stackString(viaVecFromCode, .vecInt) == "[ [3, 1, 2] ]")
    }

    // MARK: - Gather and keep

    @Test func `gather takes the root items at the positions, in their order`() {
        let code = CodeItem([StringItem("a"), IntItem(1), CodeItem([IntItem(2)])])
        let inty = Self.run([code, VecIntItem([2, 0, 0]), instruction(.codeGatherRoot)])
        #expect(stackString(inty, .code) == #"[ ( ( 2 ) "a" "a" ) ]"#, "a nested code block moves whole")
        #expect(stackString(inty, .vecInt) == "[ [2, 0, 0] ]", "the positions are read and left")
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(Self.replays(inty, .code))
        let clamped = Self.run([code, VecIntItem([-5, 99]), instruction(.codeGatherRoot)])
        #expect(stackString(clamped, .code) == #"[ ( "a" ( 2 ) ) ]"#, "each position is clamped into range")
    }

    @Test func `gathering from an empty code block refuses unless nothing is asked for`() {
        let refused = Self.run([CodeItem([]), VecIntItem([0]), instruction(.codeGatherRoot)])
        #expect(Self.errorKinds(refused) == [.emptyCollection])
        let nothing = Self.run([CodeItem([]), VecIntItem([]), instruction(.codeGatherRoot)])
        #expect(stackString(nothing, .code) == "[ ( ) ]")
        #expect(nothing.stacks[.error]!.isEmpty)
    }

    @Test func `keep where keeps the root items where the mask is true`() {
        let inty = Self.run([CodeItem([IntItem(1), StringItem("a"), IntItem(2)]),
                             VecBoolItem([true, false, true]), instruction(.codeKeepWhereRoot)])
        #expect(stackString(inty, .code) == "[ ( 1 2 ) ]")
        #expect(stackString(inty, .vecBool) == "[ [true, false, true] ]", "the mask is read and left")
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(Self.replays(inty, .code))
    }

    /// The mask is found by length, from the top of `.vecBool` down.
    @Test func `the mask is the first vector of bools with as many elements as there are root items`() {
        let found = Self.run([CodeItem([IntItem(1), IntItem(2)]), VecBoolItem([false, true]), VecBoolItem([true]),
                              instruction(.codeKeepWhereRoot)])
        #expect(stackString(found, .code) == "[ ( 2 ) ]")
        #expect(found.stacks[.vecBool]!.count == 2, "both masks are left")
        let missed = Self.run([CodeItem([IntItem(1), IntItem(2)]), VecBoolItem([true]),
                               instruction(.codeKeepWhereRoot)])
        #expect(Self.errorKinds(missed) == [.notFound])
        #expect(stackString(missed, .code) == "[ ]", "a miss still takes the code block, as KeepWhere's does")
    }

    /// A vector's pieces are root items, so a mask of three keeps whole pieces.
    @Test func `a mask keeps whole pieces of a chunked vector`() {
        let kept = Self.run([VecIntItem([1, 2, 3, 4, 5]), IntItem(2), instruction(.vecIntChunks),
                             VecBoolItem([true, false, true]), instruction(.codeKeepWhereRoot)])
        #expect(stackString(kept, .code) == "[ ( [1, 2] [5] ) ]")
    }
}
