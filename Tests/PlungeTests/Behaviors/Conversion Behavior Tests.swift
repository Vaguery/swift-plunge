//
//  Conversion Behavior Tests.swift
//  PlungeTests
//
//  Vectors and code, chars into strings, and a string and its pieces.
//

@testable import Plunge
import Testing

@Suite
struct ConversionBehaviorTests {

    static func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(program: program)
        inty.run(stepLimit: 1_000)
        return inty
    }

    /// The top of `stack` re-run from its crux alone: that value and nothing else.
    static func replays(_ inty: Interpreter, _ stack: PushStack) -> Bool {
        let top = inty.stacks[stack]!.first!
        let fresh = Interpreter()
        fresh.load(program: top.crux())
        fresh.run(stepLimit: 1_000)
        return fresh.stacks[stack]!.count == 1 && fresh.stacks[stack]!.first!.pretty() == top.pretty()
            && PushStack.allCases.filter { $0 != stack && $0 != .exec }.allSatisfy { fresh.stacks[$0]!.isEmpty }
    }

    @Test func `a vector quotes into code and reads back`() {
        let quoted = Self.run([VecIntItem([1, 2, 3]), instruction(.vecIntQuote)])
        #expect(stackString(quoted, .code) == "[ ( [1, 2, 3] ) ]")
        let back = Self.run([VecIntItem([1, 2, 3]), instruction(.vecIntQuote), instruction(.vecFromCode)])
        #expect(stackString(back, .vecInt) == "[ [1, 2, 3] ]")
    }

    @Test func `vecFromCode reads its type off the contents, uniform or refuse`() {
        let ints = Self.run([CodeItem([IntItem(4), IntItem(5)]), instruction(.vecFromCode)])
        #expect(stackString(ints, .vecInt) == "[ [4, 5] ]")
        #expect(Self.replays(ints, .vecInt))

        let words = Self.run([CodeItem([StringItem("a"), StringItem("b")]), instruction(.vecFromCode)])
        #expect(stackString(words, .vecString) == "[ [\"a\", \"b\"] ]")

        let mixed = Self.run([CodeItem([IntItem(4), StringItem("b")]), instruction(.vecFromCode)])
        #expect(mixed.stacks[.error]!.count == 1)
        let empty = Self.run([CodeItem([]), instruction(.vecFromCode)])
        #expect(empty.stacks[.error]!.count == 1)
    }

    /// The containment law (`Containment`). Found by the crux fuzzer on
    /// 2026-12-18, when new instructions moved its random programs: a vector of
    /// strings came out with no history, though the block it came from had one.
    @Test func `a vector born inside a block with a history records where it came from`() throws {
        let inty = Interpreter.recordingProvenance()
        inty.load(inputs: [.input(0): CodeItem([VecStringItem(["ant", "bee"])])],
                  program: [instruction(.input(0)), instruction(.vecFromCode)])
        inty.run(stepLimit: 1_000)
        let vector = try #require(inty.stacks[.vecString]!.first)
        #expect((vector as? VecStringItem)?.value == ["ant", "bee"])
        // Its crux names the input, so it is not mistaken for a literal of the program.
        // (It was `( ["ant", "bee"] )`, the bare vector.)
        #expect(CodeItem(vector.crux()).pretty() == "( «.input0 code: ( [\"ant\", \"bee\"] )» .vecFromCode )")
    }

    @Test func `a vector quoted and read back keeps its own history`() throws {
        // The vector went into the block with a history, so it comes out with that one.
        let inty = Self.run([VecIntItem([1, 2]), VecIntItem([3]), instruction(.vecIntConcat),
                             instruction(.vecIntQuote), instruction(.vecFromCode)])
        let vector = try #require(inty.stacks[.vecInt]!.first)
        #expect(CodeItem(vector.crux()).pretty() == "( [1, 2] [3] .vecIntConcat )")
        #expect(Self.replays(inty, .vecInt))
    }

    @Test func `a vector in a literal block is a literal`() throws {
        let inty = Self.run([CodeItem([VecIntItem([1, 2])]), instruction(.vecFromCode)])
        #expect(try #require(inty.stacks[.vecInt]!.first).call.isEmpty)
    }

    @Test func `chars collect back into a string`() {
        let inty = Self.run([StringItem("abc"), instruction(.stringPushAll),
                             IntItem(3), instruction(.stringReadItems)])
        #expect(stackString(inty, .string) == "[ \"abc\" ]", "the inverse of stringPushAll")
        #expect(inty.stacks[.char]!.count == 3, "read, not taken")
        #expect(Self.replays(inty, .string))

        let all = Self.run([CharItem("x"), CharItem("y"), instruction(.stringReadStack)])
        #expect(stackString(all, .string) == "[ \"xy\" ]")
        #expect(Self.replays(all, .string))
    }

    @Test func `a second way to reverse a string, through its letters`() {
        // Reading chars back is the identity (it inverts `stringPushAll`),
        // so the second route goes through a vector of letters instead.
        let inty = Self.run([StringItem("abc"), StringItem(""), instruction(.stringSplitOn),
                             instruction(.vecStringReverse), StringItem(""), instruction(.vecStringJoin)])
        #expect(stackString(inty, .string) == "[ \"cba\" ]")
    }

    @Test func `split on a separator, then join with it, is the identity`() {
        let split = Self.run([StringItem("a,,b"), StringItem(","), instruction(.stringSplitOn)])
        #expect(stackString(split, .vecString) == "[ [\"a\", \"\", \"b\"] ]")

        let roundTrip = Self.run([StringItem("a,,b"), StringItem(","), instruction(.stringSplitOn),
                                  StringItem(","), instruction(.vecStringJoin)])
        #expect(stackString(roundTrip, .string) == "[ \"a,,b\" ]")

        let letters = Self.run([StringItem("abc"), StringItem(""), instruction(.stringSplitOn)])
        #expect(stackString(letters, .vecString) == "[ [\"a\", \"b\", \"c\"] ]")
    }

    @Test func `join with a separator, as Spin Words needs`() {
        let inty = Self.run([VecStringItem(["spin", "words"]), StringItem(" "), instruction(.vecStringJoin)])
        #expect(stackString(inty, .string) == "[ \"spin words\" ]")
    }
}
