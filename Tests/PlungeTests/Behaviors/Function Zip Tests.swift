//
//  Function Zip Tests.swift
//  PlungeTests
//
//  `.functionZip`: a zip of two collections whose types the function's first
//  two element holes name.
//

@testable import Plunge
import Testing

@Suite
struct FunctionZipTests {

    static func run(_ program: [any Item], recording: Bool = true) -> Interpreter {
        FunctionInstructionTests.run(program, recording: recording)
    }

    static func derived(_ items: any Item...) -> [any Item] { [CodeItem(items), instruction(.codePushAllFunctions)] }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { FunctionInstructionTests.errorKinds(inty) }

    static func replays(_ inty: Interpreter, _ stack: PushStack) -> Bool {
        FunctionInstructionTests.replays(inty, stack)
    }

    static let zip: any Item = instruction(.functionZip)

    /// `(char, int) -> string`: the char, that many times. Deriving it leaves
    /// `(char) -> string` on `.function` as well, which has one hole and never fits.
    static let repeated: [any Item] = derived(instruction(.stringFromChar), instruction(.stringRepeat))

    /// The holes of the functions left on `.function`, from the top.
    static func left(_ inty: Interpreter) -> [[PushStack]] {
        inty.stacks[.function]!.compactMap { ($0 as? FunctionItem)?.holes.map(\.stack) }
    }

    /// `(int, char) -> int`: the int plus the char's code.
    static let addCode: [any Item] = derived(instruction(.intFromChar), instruction(.intAdd))

    // MARK: - Two types

    @Test func `the function's holes name the two collections`() throws {
        let function = try #require(Self.run(Self.repeated).stacks[.function]!.first as? FunctionItem)
        #expect(function.holes.map(\.stack) == [.char, .int])
        #expect(Self.left(Self.run(Self.repeated)) == [[.char, .int], [.char]])

        let inty = Self.run(Self.repeated + [StringItem("abc"), VecIntItem([1, 2, 3]), Self.zip])
        #expect(stackString(inty, .vecString) == #"[ ["a", "bb", "ccc"] ]"#)
        #expect(stackString(inty, .string) == "[ ]", "the string is taken")
        #expect(stackString(inty, .vecInt) == "[ ]", "and the vector")
        #expect(Self.left(inty) == [[.char]], "and the function; the one that does not fit is left")
        #expect(Self.errorKinds(inty).isEmpty)
        #expect(Self.replays(inty, .vecString))
    }

    /// A bare instruction of two argument types is a zip function as it stands.
    @Test func `a bare instruction of two types zips`() {
        let inty = Self.run([instruction(.stringRepeat), VecStringItem(["ab", "c"]), VecIntItem([2, 3]), Self.zip])
        #expect(stackString(inty, .vecString) == #"[ ["abab", "ccc"] ]"#)
        #expect(stackString(inty, .vecInt) == "[ ]")
        #expect(Self.replays(inty, .vecString))
    }

    /// The first hole's collection is the top of its stack, whatever its length;
    /// the second hole's is found by that length.
    @Test func `the first hole's collection is the top and its partner is found by length`() {
        // (char, int): the string anchors, and the vecInt of length 3 is under one of length 2.
        let inty = Self.run(Self.repeated + [StringItem("de"), StringItem("abc"),
                                             VecIntItem([1, 2, 3]), VecIntItem([9, 9]), Self.zip])
        #expect(stackString(inty, .vecString) == #"[ ["a", "bb", "ccc"] ]"#)
        #expect(stackString(inty, .string) == #"[ "de" ]"#, "the string under the top is left")
        #expect(stackString(inty, .vecInt) == "[ [9, 9] ]", "and the vector that did not match")
        #expect(Self.replays(inty, .vecString))
    }

    @Test func `with the holes the other way round the other collection is the top`() throws {
        let function = try #require(Self.run(Self.addCode).stacks[.function]!.first as? FunctionItem)
        #expect(function.holes.map(\.stack) == [.int, .char])

        // (int, char): the vecInt anchors, so the string of length 2 is found under "abc".
        let inty = Self.run(Self.addCode + [StringItem("de"), StringItem("abc"),
                                            VecIntItem([1, 2, 3]), VecIntItem([1000, 2000]), Self.zip])
        #expect(stackString(inty, .vecInt) == "[ [1100, 2101] [1, 2, 3] ]", "1000 + d, 2000 + e")
        #expect(stackString(inty, .string) == #"[ "abc" ]"#)
        #expect(Self.replays(inty, .vecInt))
    }

    // MARK: - One type

    /// Of one type it is `.vecXZip`: written `a b`, a in the first hole.
    @Test func `of one type it is the zip of that type`() {
        let ints: [any Item] = [instruction(.intSubtract), VecIntItem([7]), VecIntItem([10, 20]), VecIntItem([5, 5, 5]),
                                VecIntItem([1, 2])]
        let (general, typed) = (Self.run(ints + [Self.zip]), Self.run(ints + [instruction(.vecIntZip)]))
        #expect(stackString(general, .vecInt) == "[ [9, 18] [5, 5, 5] [7] ]", "a − b, the partner found under another")
        #expect(stackString(general, .vecInt) == stackString(typed, .vecInt))
        #expect(Self.replays(general, .vecInt))

        let chars: [any Item] = [instruction(.charEq), StringItem("abc"), StringItem("abd")]
        let (same, typedChars) = (Self.run(chars + [Self.zip]), Self.run(chars + [instruction(.stringZip)]))
        #expect(stackString(same, .vecBool) == "[ [true, true, false] ]")
        #expect(stackString(same, .vecBool) == stackString(typedChars, .vecBool))
        #expect(stackString(same, .string) == stackString(typedChars, .string))
    }

    // MARK: - The other holes

    /// A hole that is not one of the two is filled from the run and left, as map's are.
    @Test func `every other hole is read from the run and left`() throws {
        // (string, char, int) -> string: the string, then the char that many times.
        let step = [CodeItem([instruction(.stringFromChar), instruction(.stringRepeat), instruction(.stringConcat)]),
                    instruction(.codePushAllFunctions)] as [any Item]
        let function = try #require(Self.run(step).stacks[.function]!.first as? FunctionItem)
        #expect(function.holes.map(\.stack) == [.string, .char, .int])

        // The first two element holes are the string's and the char's: a vecString and a string.
        let inty = Self.run(step + [IntItem(2), VecStringItem(["x", "y"]), StringItem("ab"), Self.zip])
        #expect(stackString(inty, .vecString) == #"[ ["xaa", "ybb"] ]"#)
        #expect(stackString(inty, .int) == "[ 2 ]", "the int is read and left")
        #expect(stackString(inty, .string) == "[ ]")
        #expect(Self.replays(inty, .vecString))

        let short = Self.run(step + [VecStringItem(["x", "y"]), StringItem("ab"), Self.zip])
        #expect(Self.errorKinds(short).first == .notFound, "no int to fill the third hole")
    }

    // MARK: - No result, and nothing to zip

    @Test func `with no result the first hole's element passes through`() {
        let inty = Self.run([instruction(.intQuot), VecIntItem([10, 20]), VecIntItem([2, 0]), Self.zip])
        #expect(stackString(inty, .vecInt) == "[ [5, 20] ]", "20 / 0 has no result, so 20 stays")
    }

    /// Of two types, what passes through may not be what the others gave.
    @Test func `a pass-through of another type than the results refuses`() {
        // A bare .stringNth is (string, int) -> char; an empty string has no char.
        let inty = Self.run([instruction(.stringNth), VecStringItem(["ab", ""]), VecIntItem([0, 0]), Self.zip])
        #expect(stackString(inty, .string) == "[ ]")
        #expect(Self.errorKinds(inty).first == .mixedTypes)
        #expect(stackString(inty, .vecString) == "[ ]", "the collections were taken")
    }

    /// An empty result has the type the function gives, as a full one has.
    @Test func `two empty collections give an empty one of the function's output type`() {
        let inty = Self.run(Self.repeated + [StringItem(""), VecIntItem([]), Self.zip])
        #expect(inty.stacks[.vecString]!.count == 1)
        #expect((inty.stacks[.vecString]!.first as? VecStringItem)?.value == [])
        #expect(stackString(inty, .string) == "[ ]")
        #expect(stackString(inty, .vecInt) == "[ ]")
        #expect(Self.errorKinds(inty).isEmpty)
        #expect(Self.replays(inty, .vecString))
    }

    // MARK: - Missing arguments and misses

    @Test func `no function is a missing argument and takes nothing`() {
        let inty = Self.run([StringItem("abc"), VecIntItem([1, 2, 3]), Self.zip])
        #expect(Self.errorKinds(inty) == [.missingArgument])
        #expect(stackString(inty, .string) == #"[ "abc" ]"#)
        #expect(stackString(inty, .vecInt) == "[ [1, 2, 3] ]")
    }

    @Test func `no function with two element holes is a miss`() {
        // One hole, and then two holes of which only one is an element's.
        let functions = Self.derived(IntItem(1), instruction(.intAdd)) + [instruction(.vecIntLength)]
        let inty = Self.run(functions + [StringItem("abc"), VecIntItem([1, 2, 3]), Self.zip])
        #expect(Self.errorKinds(inty).first == .notFound)
        #expect(inty.stacks[.function]!.count == 2, "neither function is taken")
        #expect(stackString(inty, .string) == #"[ "abc" ]"#)
        #expect(stackString(inty, .vecInt) == "[ [1, 2, 3] ]")
    }

    @Test func `a stack with no collection is a missing argument`() {
        let noAnchor = Self.run(Self.repeated + [VecIntItem([1, 2, 3]), Self.zip])
        #expect(Self.errorKinds(noAnchor) == [.missingArgument])
        #expect(stackString(noAnchor, .vecInt) == "[ [1, 2, 3] ]")
        #expect(Self.left(noAnchor) == [[.function], [.char, .int], [.char]],
                "the function stays, under the starved instruction shelved as a bare function")

        let noPartner = Self.run(Self.repeated + [StringItem("abc"), Self.zip])
        #expect(Self.errorKinds(noPartner) == [.missingArgument])
        #expect(stackString(noPartner, .string) == #"[ "abc" ]"#)
    }

    @Test func `no partner of the same length is a miss that takes the function and the top`() {
        let inty = Self.run(Self.repeated + [StringItem("de"), StringItem("abc"), VecIntItem([1, 2]), Self.zip])
        #expect(Self.errorKinds(inty) == [.notFound])
        #expect(stackString(inty, .string) == #"[ "de" ]"#, "the top string was the first hole's, and is taken")
        #expect(stackString(inty, .vecInt) == "[ [1, 2] ]", "though this one matches the string under it")
        #expect(Self.left(inty) == [[.char]])
    }

    // MARK: - Recording

    @Test(arguments: [true, false])
    func `recording changes no value`(_ recording: Bool) {
        let inty = Self.run(Self.repeated + [StringItem("de"), StringItem("abc"), VecIntItem([1, 2, 3]),
                                             VecIntItem([9, 9]), Self.zip], recording: recording)
        #expect(stackString(inty, .vecString) == #"[ ["a", "bb", "ccc"] ]"#)
        #expect(stackString(inty, .string) == #"[ "de" ]"#)
        #expect(stackString(inty, .vecInt) == "[ [9, 9] ]")
    }
}
