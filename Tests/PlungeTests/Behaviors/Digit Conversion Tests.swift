//
//  Digit Conversion Tests.swift
//  PlungeTests
//
//  `.vecIntFromStringDigits`, `.stringFromVecIntDigits` and `.vecStringLengths`.
//

@testable import Plunge
import Testing

@Suite
struct DigitConversionTests {

    static func run(_ program: [any Item]) -> Interpreter { FunctionInstructionTests.run(program) }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { FunctionInstructionTests.errorKinds(inty) }

    @Test func `a string of digits is read as their values`() {
        let inty = Self.run([StringItem("305"), instruction(.vecIntFromStringDigits)])
        #expect(stackString(inty, .vecInt) == "[ [3, 0, 5] ]")
        #expect(stackString(inty, .string) == "[ ]", "the string is taken")
        #expect(FunctionInstructionTests.replays(inty, .vecInt))
        let empty = Self.run([StringItem(""), instruction(.vecIntFromStringDigits)])
        #expect((empty.stacks[.vecInt]!.first as? VecIntItem)?.value == [])
    }

    /// `.vecIntFromString` gives the char codes instead.
    @Test func `the digits are not the char codes`() {
        let codes = Self.run([StringItem("305"), instruction(.vecIntFromString)])
        #expect(stackString(codes, .vecInt) == "[ [51, 48, 53] ]")
    }

    @Test func `a char that is not a digit refuses, naming its index`() {
        for text in ["3a5", "-12", "1.5", "٣"] {
            let inty = Self.run([StringItem(text), instruction(.vecIntFromStringDigits)])
            #expect(Self.errorKinds(inty) == [.conversion], "\(text)")
            #expect(inty.stacks[.vecInt]!.isEmpty)
        }
        let inty = Self.run([StringItem("3a5"), instruction(.vecIntFromStringDigits)])
        #expect((inty.stacks[.error]!.first as? ErrorItem)?.value.contains("index 1") == true)
    }

    @Test func `digit values are written as a string of digits`() {
        let inty = Self.run([VecIntItem([3, 0, 5]), instruction(.stringFromVecIntDigits)])
        #expect(stackString(inty, .string) == #"[ "305" ]"#)
        #expect(stackString(inty, .vecInt) == "[ ]")
        #expect(FunctionInstructionTests.replays(inty, .string))
        let empty = Self.run([VecIntItem([]), instruction(.stringFromVecIntDigits)])
        #expect((empty.stacks[.string]!.first as? StringItem)?.value == "")
    }

    @Test func `an int outside 0 to 9 refuses, naming its index`() {
        for values in [[1, 10], [-1], [3, 0, 99]] {
            let inty = Self.run([VecIntItem(values), instruction(.stringFromVecIntDigits)])
            #expect(Self.errorKinds(inty) == [.conversion], "\(values)")
        }
        let inty = Self.run([VecIntItem([3, 0, 99]), instruction(.stringFromVecIntDigits)])
        #expect((inty.stacks[.error]!.first as? ErrorItem)?.value.contains("index 2") == true)
    }

    @Test func `the two conversions undo each other`() {
        for text in ["", "0", "007", "9081726354"] {
            let inty = Self.run([StringItem(text), instruction(.vecIntFromStringDigits),
                                 instruction(.stringFromVecIntDigits)])
            #expect((inty.stacks[.string]!.first as? StringItem)?.value == text, "\(text)")
        }
    }

    /// A number's digits, by way of its text.
    @Test func `an int's text read as digits is its digits`() {
        let viaText = Self.run([IntItem(305), instruction(.stringFromInt), instruction(.vecIntFromStringDigits)])
        let direct = Self.run([IntItem(305), instruction(.vecIntFromInt)])
        #expect(stackString(viaText, .vecInt) == stackString(direct, .vecInt))
    }

    @Test func `lengths gives the length of each string, and leaves the vector`() {
        let inty = Self.run([VecStringItem(["ant", "", "zebra"]), instruction(.vecStringLengths)])
        #expect(stackString(inty, .vecInt) == "[ [3, 0, 5] ]")
        #expect(stackString(inty, .vecString) == #"[ ["ant", "", "zebra"] ]"#)
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(FunctionInstructionTests.replays(inty, .vecInt))
        let empty = Self.run([VecStringItem([]), instruction(.vecStringLengths)])
        #expect((empty.stacks[.vecInt]!.first as? VecIntItem)?.value == [])
    }

    /// The lengths run in step with the strings, so their grade sorts the
    /// strings by length.
    @Test func `the grade of the lengths sorts the strings by length`() {
        let inty = Self.run([VecStringItem(["zebra", "ox", "ant"]), instruction(.vecStringLengths),
                             instruction(.vecIntGrade), instruction(.vecStringGather)])
        #expect(stackString(inty, .vecString) == #"[ ["ox", "ant", "zebra"] ]"#)
    }
}
