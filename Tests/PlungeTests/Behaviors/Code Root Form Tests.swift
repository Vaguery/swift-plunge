//
//  Code Root Form Tests.swift
//  PlungeTests
//
//  The rearranging forms a vector has, for a code block's root items
//  (`Rotate`, `Interleave`, `Chunks`, `Windows`), and the masks that say which
//  root items are of one type (`.codeIsIntEach` and its siblings).
//

@testable import Plunge
import Testing

@Suite
struct CodeRootFormTests {

    static func run(_ program: [any Item]) -> Interpreter { FunctionInstructionTests.run(program) }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { FunctionInstructionTests.errorKinds(inty) }

    static let abc = CodeItem([StringItem("a"), IntItem(1), CodeItem([IntItem(2)]), CharItem("c")])

    @Test func `all fifteen are in the language`() {
        #expect(Interpreter.codeRootFormBehaviors.count == 15)
        for name in Interpreter.codeRootFormBehaviors.keys { #expect(Interpreter.language[name] != nil) }
    }

    // MARK: - Rotate and interleave

    @Test func `rotate moves the first n root items to the end`() {
        let inty = Self.run([Self.abc, IntItem(1), instruction(.codeRotateRoot)])
        #expect(stackString(inty, .code) == #"[ ( 1 ( 2 ) 'c' "a" ) ]"#, "a nested code block moves whole")
        #expect(stackString(inty, .int) == "[ ]", "the number is taken")
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(FunctionInstructionTests.replays(inty, .code))
        let back = Self.run([Self.abc, IntItem(-1), instruction(.codeRotateRoot)])
        #expect(stackString(back, .code) == #"[ ( 'c' "a" 1 ( 2 ) ) ]"#)
        let round = Self.run([Self.abc, IntItem(9), instruction(.codeRotateRoot)])
        #expect(stackString(round, .code) == #"[ ( 1 ( 2 ) 'c' "a" ) ]"#, "9 modulo 4 is 1")
        let empty = Self.run([CodeItem([]), IntItem(3), instruction(.codeRotateRoot)])
        #expect(stackString(empty, .code) == "[ ( ) ]")
    }

    /// As its vector twin: the same positions move.
    @Test func `rotate agrees with the vector's rotate`() {
        for n in [-3, 0, 2, 5] {
            let code = Self.run([VecIntItem([1, 2, 3, 4]), instruction(.codeFromVecInt), IntItem(n),
                                 instruction(.codeRotateRoot), instruction(.vecFromCode)])
            let vector = Self.run([VecIntItem([1, 2, 3, 4]), IntItem(n), instruction(.vecIntRotate)])
            #expect(stackString(code, .vecInt) == stackString(vector, .vecInt), "n = \(n)")
        }
    }

    @Test func `interleave alternates root items, then the rest of the longer`() {
        let inty = Self.run([CodeItem([IntItem(1), IntItem(2), IntItem(3)]), CodeItem([StringItem("a")]),
                             instruction(.codeInterleaveRoot)])
        #expect(stackString(inty, .code) == #"[ ( 1 "a" 2 3 ) ]"#, "the first written goes first")
        #expect(inty.stacks[.code]!.count == 1, "both are taken")
        #expect(FunctionInstructionTests.replays(inty, .code))
        let empties = Self.run([CodeItem([]), CodeItem([]), instruction(.codeInterleaveRoot)])
        #expect(stackString(empties, .code) == "[ ( ) ]")
    }

    // MARK: - Chunks and windows

    @Test func `chunks gives the runs of n root items, each a code block`() {
        let inty = Self.run([CodeItem([IntItem(1), IntItem(2), IntItem(3)]), IntItem(2),
                             instruction(.codeChunksRoot)])
        #expect(stackString(inty, .code) == "[ ( ( 1 2 ) ( 3 ) ) ]", "the last possibly shorter")
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(FunctionInstructionTests.replays(inty, .code))
        let ones = Self.run([CodeItem([IntItem(1), IntItem(2)]), IntItem(0), instruction(.codeChunksRoot)])
        #expect(stackString(ones, .code) == "[ ( ( 1 ) ( 2 ) ) ]", "n below 1 counts as 1")
        let none = Self.run([CodeItem([]), IntItem(2), instruction(.codeChunksRoot)])
        #expect(stackString(none, .code) == "[ ( ) ]")
    }

    @Test func `windows gives every run of n root items, sliding by one`() {
        let inty = Self.run([CodeItem([IntItem(1), IntItem(2), IntItem(3)]), IntItem(2),
                             instruction(.codeWindowsRoot)])
        #expect(stackString(inty, .code) == "[ ( ( 1 2 ) ( 2 3 ) ) ]")
        let tooWide = Self.run([CodeItem([IntItem(1), IntItem(2)]), IntItem(5), instruction(.codeWindowsRoot)])
        #expect(stackString(tooWide, .code) == "[ ( ) ]", "none when n exceeds the count")
    }

    /// A map over chunks is a function of each run of items.
    @Test func `the chunks of a code block are root items a map can take`() {
        let inty = Self.run([instruction(.codeReverseRoot),
                             CodeItem([IntItem(1), IntItem(2), IntItem(3), IntItem(4)]), IntItem(2),
                             instruction(.codeChunksRoot), instruction(.codeMapRoot)])
        #expect(stackString(inty, .code) == "[ ( ( 2 1 ) ( 4 3 ) ) ]")
    }

    // MARK: - Masks by type

    @Test func `a mask says which root items are of one type`() {
        let code = CodeItem([IntItem(1), StringItem("a"), IntItem(2), CodeItem([IntItem(9)]),
                             instruction(.intAdd), VecIntItem([7])])
        func mask(_ test: PushInstruction) -> [Bool]? {
            (Self.run([code, instruction(test)]).stacks[.vecBool]!.first as? VecBoolItem)?.value
        }
        #expect(mask(.codeIsIntEach) == [true, false, true, false, false, false], "the 9 inside is not reached")
        #expect(mask(.codeIsStringEach) == [false, true, false, false, false, false])
        #expect(mask(.codeIsCodeEach) == [false, false, false, true, false, false])
        #expect(mask(.codeIsInstructionEach) == [false, false, false, false, true, false])
        #expect(mask(.codeIsVecIntEach) == [false, false, false, false, false, true])
        #expect(mask(.codeIsBoolEach) == [false, false, false, false, false, false])
    }

    @Test func `each kind of literal has its mask`() {
        let one: [(any Item, PushInstruction)] = [
            (BoolItem(true), .codeIsBoolEach), (IntItem(1), .codeIsIntEach), (DoubleItem(1.5), .codeIsDoubleEach),
            (CharItem("c"), .codeIsCharEach), (StringItem("s"), .codeIsStringEach),
            (VecBoolItem([true]), .codeIsVecBoolEach), (VecIntItem([1]), .codeIsVecIntEach),
            (VecDoubleItem([1.5]), .codeIsVecDoubleEach), (VecStringItem(["s"]), .codeIsVecStringEach),
            (CodeItem([]), .codeIsCodeEach), (instruction(.intAdd), .codeIsInstructionEach)
        ]
        let code = CodeItem(one.map(\.0))
        for (index, pair) in one.enumerated() {
            let inty = Self.run([code, instruction(pair.1)])
            let expected = one.indices.map { $0 == index }
            #expect((inty.stacks[.vecBool]!.first as? VecBoolItem)?.value == expected, "\(pair.1)")
        }
    }

    @Test func `a mask reads the code block and leaves it`() {
        let inty = Self.run([CodeItem([IntItem(1), StringItem("a")]), instruction(.codeIsIntEach)])
        #expect(stackString(inty, .code) == #"[ ( 1 "a" ) ]"#)
        #expect(stackString(inty, .vecBool) == "[ [true, false] ]")
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(FunctionInstructionTests.replays(inty, .vecBool))
        let empty = Self.run([CodeItem([]), instruction(.codeIsIntEach)])
        #expect((empty.stacks[.vecBool]!.first as? VecBoolItem)?.value == [])
    }

    /// The mask is as long as the code block, so `KeepWhere` finds it: the
    /// instructions of a program, in order, with its literals taken out.
    @Test func `a mask and keep where take the items of one type`() {
        let program = CodeItem([IntItem(1), instruction(.intDup), IntItem(2), instruction(.intAdd)])
        let inty = Self.run([program, instruction(.codeIsInstructionEach), instruction(.codeKeepWhereRoot)])
        #expect(stackString(inty, .code) == "[ ( .intDup .intAdd ) ]")
        let literals = Self.run([program, instruction(.codeIsInstructionEach), instruction(.vecBoolNot),
                                 instruction(.codeKeepWhereRoot)])
        #expect(stackString(literals, .code) == "[ ( 1 2 ) ]", "negated, the mask keeps the rest")
    }

    @Test func `only chunks and windows can refuse`() {
        let fallible = Set(Interpreter.instructions(declaring: .fallible))
        let declared = Set(Interpreter.codeRootFormBehaviors.keys).intersection(fallible)
        #expect(declared == [.codeChunksRoot, .codeWindowsRoot])
    }
}
