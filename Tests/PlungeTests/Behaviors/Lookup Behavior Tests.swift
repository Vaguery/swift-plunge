//
//  Lookup Behavior Tests.swift
//  PlungeTests
//
//  Pattern lookup on the stacks: the probe is
//  read; a copy of the first match below it goes on top and its position onto
//  `.int`; a miss is a refusal; `…From` continues a walk.
//

@testable import Plunge
import Testing

@Suite
struct LookupBehaviorTests {

    static func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(program: program)
        inty.run(stepLimit: 1_000)
        return inty
    }

    @Test func `nearest copies the closest item and leaves the probe`() {
        // .double reads, top first: 10.0 (the probe), 9.5, 3.0, 11.0.
        let inty = Self.run([DoubleItem(11), DoubleItem(3), DoubleItem(9.5), DoubleItem(10),
                             instruction(.doubleLookupNearest)])
        #expect(stackString(inty, .double) == "[ 9.5 10.0 9.5 3.0 11.0 ]")
        #expect(stackString(inty, .int) == "[ 2 ]", "found at depth 1, so 2: where it sits under the copy")
    }

    @Test func `the position reaches the match with yank`() {
        let inty = Self.run([StringItem("pear"), StringItem("apple pie"), StringItem("apple"),
                             instruction(.stringLookupPrefix), instruction(.stringYank)])
        #expect(stackString(inty, .string) == "[ \"apple pie\" \"apple pie\" \"apple\" \"pear\" ]")
    }

    @Test func `walking every match: use the copy, then continue from the position`() {
        // Strings containing "a", below the probe "a": "cat" then "bat"; "dog" never.
        let inty = Self.run([StringItem("bat"), StringItem("dog"), StringItem("cat"), StringItem("a"),
                             instruction(.stringLookupContaining), instruction(.stringPop),
                             instruction(.stringLookupContainingFrom)])
        #expect(stackString(inty, .string) == "[ \"bat\" \"a\" \"cat\" \"dog\" \"bat\" ]")
        #expect(stackString(inty, .int) == "[ 4 ]")
    }

    @Test func `a miss is a refusal that consumes nothing`() {
        let inty = Self.run([VecIntItem([9]), VecIntItem([1, 2]), IntItem(1), instruction(.vecIntLookupPrefixFrom)])
        #expect(stackString(inty, .vecInt) == "[ [1, 2] [9] ]")
        #expect(stackString(inty, .int) == "[ 1 ]", "the start is handed back")
        #expect((inty.stacks[.error]!.first as? ErrorItem)?.kind == .notFound, "a miss, not starvation")

        let alone = Self.run([IntItem(5), instruction(.intLookupNearest)])
        #expect(stackString(alone, .int) == "[ 5 ]", "nothing below the probe")
    }

    @Test func `on the int stack the position lands on top, so a yank reaches the match`() {
        let inty = Self.run([IntItem(40), IntItem(7), IntItem(12), instruction(.intLookupNearest)])
        #expect(stackString(inty, .int) == "[ 2 7 12 7 40 ]", "the position above the copy")

        let yanked = Self.run([IntItem(40), IntItem(7), IntItem(12), instruction(.intLookupNearest),
                               instruction(.intYank)])
        #expect(stackString(yanked, .int) == "[ 7 7 12 40 ]", "the yank takes the position and fetches the match")
    }

    @Test func `a dictionary as association blocks on code`() {
        let entryA = CodeItem([StringItem("a"), IntItem(1)])
        let entryB = CodeItem([StringItem("b"), IntItem(2)])
        let inty = Self.run([entryA, entryB, StringItem("a"), instruction(.stringQuote), instruction(.codeLookupPrefix),
                             IntItem(1), instruction(.codeEmitNthRoot)])
        #expect(inty.stacks[.int]!.first!.pretty() == "1", "the value stored under \"a\"")
    }

    @Test func `shape matches the same tree with atoms as parameters`() {
        let probe = CodeItem([IntItem(1), instruction(.intAdd)])
        let wrongOp = CodeItem([IntItem(5), instruction(.intSubtract)])
        let sameShape = CodeItem([IntItem(5), instruction(.intAdd)])
        let inty = Self.run([sameShape, wrongOp, probe, instruction(.codeLookupShape)])
        #expect(inty.stacks[.code]!.first!.pretty() == "( 5 .intAdd )")
    }

    @Test func `the copy keeps its own history`() {
        let inty = Self.run([IntItem(2), IntItem(3), instruction(.intAdd), IntItem(4), instruction(.intLookupEqual)])
        // No 4 below the probe: a refusal.
        #expect(inty.stacks[.error]!.count == 1)

        let found = Self.run([IntItem(2), IntItem(3), instruction(.intAdd), IntItem(6), instruction(.intLookupNearest)])
        let copy = found.stacks[.int]![1]   // under its position
        #expect(copy.pretty() == "5")
        #expect(CodeItem(copy.crux()).pretty() == "( 2 3 .intAdd )")
    }
}
