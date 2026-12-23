//
//  Code Body Verbose Tests.swift
//  PlungeTests
//
//  `MapDoVerbose` (2026-12-23): a code block run on each element, with
//  everything it left kept, one code block for each element.
//

@testable import Plunge
import Testing

@Suite
struct CodeBodyVerboseTests {

    static func run(_ program: [any Item]) -> Interpreter { FunctionInstructionTests.run(program) }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { FunctionInstructionTests.errorKinds(inty) }

    static func code(_ inty: Interpreter) -> String { stackString(inty, .code) }

    static let divMod = CodeItem([IntItem(10), instruction(.intDivMod)])

    @Test func `both results of a body are kept, where MapDo keeps the last`() {
        let verbose = Self.run([VecIntItem([47, 23]), Self.divMod, instruction(.vecIntMapDoVerbose)])
        #expect(Self.code(verbose) == "[ ( ( 4 7 ) ( 2 3 ) ) ]")
        #expect(verbose.stacks[.vecInt]!.isEmpty && verbose.stacks[.error]!.isEmpty, "the collection is taken")
        let last = Self.run([VecIntItem([47, 23]), Self.divMod, instruction(.vecIntMapDo)])
        #expect(stackString(last, .vecInt) == "[ [7, 3] ]")
    }

    /// Each stack bottom to top, the stacks in the language's fixed order: bools
    /// before ints, ints before strings.
    @Test func `a block lists each stack bottom to top, in the fixed order of the stacks`() {
        let body = CodeItem([StringItem("n"), instruction(.intDup), IntItem(0), instruction(.intGT)])
        let inty = Self.run([VecIntItem([5, -2]), body, instruction(.vecIntMapDoVerbose)])
        #expect(Self.code(inty) == "[ ( ( true 5 5 0 \"n\" ) ( false -2 -2 0 \"n\" ) ) ]")
    }

    @Test(arguments: [47, -3, 0])
    func `a block, run, puts back what the body left`(element: Int) {
        let body = CodeItem([StringItem("n"), instruction(.intDup), IntItem(10), instruction(.intDivMod),
                             instruction(.intIsEven)])
        let direct = Self.run([IntItem(element)] + body.value)
        let viaBlock = Self.run([VecIntItem([element]), body, instruction(.vecIntMapDoVerbose),
                                 IntItem(0), instruction(.codeNthRoot), instruction(.codeDo)])
        for stack in [PushStack.bool, .int, .string] {
            #expect(stackString(viaBlock, stack) == stackString(direct, stack), "\(stack)")
        }
    }

    /// The example in the *Functions* article: a comparison leaves what it read.
    @Test func `what a comparison read and left is in the block beside its answer`() {
        let inty = Self.run([VecIntItem([5, -2]), CodeItem([IntItem(0), instruction(.intGT)]),
                             instruction(.vecIntMapDoVerbose)])
        #expect(Self.code(inty) == "[ ( ( true 5 0 ) ( false -2 0 ) ) ]")
    }

    @Test func `an element the body never took is in its block`() {
        let inty = Self.run([VecIntItem([1, 2]), CodeItem([StringItem("x")]), instruction(.vecIntMapDoVerbose)])
        #expect(Self.code(inty) == "[ ( ( 1 \"x\" ) ( 2 \"x\" ) ) ]")
    }

    @Test func `a body that leaves nothing gives an empty block, one for each element`() {
        let inty = Self.run([VecIntItem([1, 2, 3]), CodeItem([instruction(.intPop)]),
                             instruction(.vecIntMapDoVerbose)])
        #expect(Self.code(inty) == "[ ( ( ) ( ) ( ) ) ]")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `an empty collection gives an empty code block, and an empty body gives each element`() {
        let none = Self.run([VecIntItem([]), Self.divMod, instruction(.vecIntMapDoVerbose)])
        #expect(Self.code(none) == "[ ( ) ]" && none.stacks[.error]!.isEmpty)
        let asIs = Self.run([VecIntItem([7, 8]), CodeItem([]), instruction(.vecIntMapDoVerbose)])
        #expect(Self.code(asIs) == "[ ( ( 7 ) ( 8 ) ) ]")
    }

    @Test func `there is one for each collection`() {
        let chars = Self.run([StringItem("ab"), CodeItem([instruction(.charUpper)]),
                              instruction(.stringMapDoVerbose)])
        #expect(Self.code(chars) == "[ ( ( 'A' ) ( 'B' ) ) ]")
        let strings = Self.run([VecStringItem(["ab", "c"]), CodeItem([instruction(.stringLength)]),
                                instruction(.vecStringMapDoVerbose)])
        #expect(Self.code(strings) == "[ ( ( 2 \"ab\" ) ( 1 \"c\" ) ) ]")
        let doubles = Self.run([VecDoubleItem([1.5]), CodeItem([instruction(.doubleNegate)]),
                                instruction(.vecDoubleMapDoVerbose)])
        #expect(Self.code(doubles) == "[ ( ( -1.5 ) ) ]")
        let bools = Self.run([VecBoolItem([true, false]), CodeItem([instruction(.boolNot)]),
                              instruction(.vecBoolMapDoVerbose)])
        #expect(Self.code(bools) == "[ ( ( false ) ( true ) ) ]")
    }

    @Test func `an error a body raises stays in its sandbox`() {
        let inty = Self.run([VecIntItem([4, 0]), CodeItem([IntItem(8), instruction(.intSwap), instruction(.intQuot)]),
                             instruction(.vecIntMapDoVerbose)])
        #expect(Self.code(inty) == "[ ( ( 2 ) ( ) ) ]")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `a result over the size limit refuses`() {
        let wide = CodeItem([IntItem(0), IntItem(600), instruction(.vecIntRange), instruction(.codeFromVecInt)])
        let inty = Self.run([VecIntItem([1, 2, 3]), wide, instruction(.vecIntMapDoVerbose)])
        #expect(Self.errorKinds(inty) == [.sizeRefusal])
        #expect(inty.stacks[.code]!.isEmpty)
    }

    @Test func `a body that never ends refuses when the steps run out`() {
        let forever = CodeItem([CodeItem([]), instruction(.codeY)])
        let inty = Self.run([VecIntItem([1]), forever, instruction(.vecIntMapDoVerbose)])
        #expect(Self.errorKinds(inty) == [.outOfSteps])
    }

    @Test func `the result replays from its crux`() {
        let inty = Self.run([VecIntItem([47, 23]), Self.divMod, instruction(.vecIntMapDoVerbose)])
        #expect(FunctionInstructionTests.replays(inty, .code))
        let inner = Self.run([VecIntItem([47, 23]), Self.divMod, instruction(.vecIntMapDoVerbose),
                              IntItem(1), instruction(.codeNthRoot)])
        #expect(Self.code(inner) == "[ ( 2 3 ) ]")
        #expect(FunctionInstructionTests.replays(inner, .code))
    }
}
