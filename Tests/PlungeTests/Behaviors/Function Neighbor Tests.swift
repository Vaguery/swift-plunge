//
//  Function Neighbor Tests.swift
//  PlungeTests
//
//  `ZipAdjacent` and `SplitWhere`: a function applied to each element and the
//  next one, for the four vectors and strings.
//

@testable import Plunge
import Testing

@Suite
struct FunctionNeighborTests {

    static func run(_ program: [any Item]) -> Interpreter { FunctionInstructionTests.run(program) }

    static func derived(_ items: any Item...) -> [any Item] { [CodeItem(items), instruction(.codePushAllFunctions)] }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { FunctionInstructionTests.errorKinds(inty) }

    static func replays(_ inty: Interpreter, _ stack: PushStack) -> Bool {
        FunctionInstructionTests.replays(inty, stack)
    }

    /// `(char, char) -> bool`: whether two chars differ.
    static let differ: [any Item] = derived(instruction(.charEq), instruction(.boolNot))

    @Test func `the five collections have both`() {
        #expect(Interpreter.functionNeighborBehaviors.count == 10)
        for prefix in ["vecBool", "vecInt", "vecDouble", "vecString", "string"] {
            for suffix in ["ZipAdjacent", "SplitWhere"] {
                #expect(Interpreter.language[PushInstruction(rawValue: prefix + suffix)!] != nil)
            }
        }
    }

    // MARK: - ZipAdjacent

    /// A bare `.intSubtract` starves and is shelved as `(int, int) -> int`, the
    /// earlier element in its first hole.
    @Test func `zip adjacent applies the function to each element and the next`() {
        let inty = Self.run([instruction(.intSubtract), VecIntItem([1, 4, 9, 16]), instruction(.vecIntZipAdjacent)])
        #expect(stackString(inty, .vecInt) == "[ [-3, -5, -7] ]", "v[i] − v[i + 1], one shorter than v")
        #expect(inty.stacks[.function]!.isEmpty, "the function is taken")
        #expect(Self.errorKinds(inty) == [.missingArgument], "only the bare instruction's own, when it was shelved")
        #expect(Self.replays(inty, .vecInt))
    }

    @Test func `the results collect as a map's do`() {
        let ascending = Self.run([instruction(.intLT), VecIntItem([1, 4, 2, 2]), instruction(.vecIntZipAdjacent)])
        #expect(stackString(ascending, .vecBool) == "[ [true, false, false] ]")
        #expect(stackString(ascending, .vecInt) == "[ ]", "the vector is taken")
        #expect(Self.replays(ascending, .vecBool))

        let same = Self.run([instruction(.charEq), StringItem("aabcc"), instruction(.stringZipAdjacent)])
        #expect(stackString(same, .vecBool) == "[ [true, false, false, true] ]")

        let joined = Self.run([instruction(.stringConcat), VecStringItem(["a", "b", "c"]),
                               instruction(.vecStringZipAdjacent)])
        #expect(stackString(joined, .vecString) == #"[ ["ab", "bc"] ]"#)

        let sums = Self.run([instruction(.doubleAdd), VecDoubleItem([0.5, 1, 2.5]),
                             instruction(.vecDoubleZipAdjacent)])
        #expect(stackString(sums, .vecDouble) == "[ [1.5, 3.5] ]")

        let both = Self.run([instruction(.boolAnd), VecBoolItem([true, true, false]),
                             instruction(.vecBoolZipAdjacent)])
        #expect(stackString(both, .vecBool) == "[ [true, false] ]")
    }

    @Test func `fewer than two elements give an empty collection of the function's output type`() {
        for values in [[Int](), [5]] {
            let compared = Self.run([instruction(.intLT), VecIntItem(values), instruction(.vecIntZipAdjacent)])
            #expect(stackString(compared, .vecBool) == "[ «vecBool []» ]", "\(values): bools, as the function gives")
            #expect(stackString(compared, .vecInt) == "[ ]", "the vector is taken")
            #expect(compared.stacks[.function]!.isEmpty, "and the function")
            #expect(Self.errorKinds(compared) == [.missingArgument], "nothing but the shelving")
            let subtracted = Self.run([instruction(.intSubtract), VecIntItem(values),
                                       instruction(.vecIntZipAdjacent)])
            #expect(stackString(subtracted, .vecInt) == "[ «vecInt []» ]", "\(values)")
        }
        let text = Self.run([instruction(.charEq), StringItem("a"), instruction(.stringZipAdjacent)])
        #expect(stackString(text, .vecBool) == "[ «vecBool []» ]")
    }

    /// The result is one shorter than the collection, so as a mask it does not
    /// fit the collection it came from.
    @Test func `the result is one shorter, so as a mask it misses the collection`() {
        let inty = Self.run([instruction(.intLT), VecIntItem([1, 4, 2]), instruction(.vecIntDup),
                             instruction(.vecIntZipAdjacent), instruction(.vecIntKeepWhere)])
        #expect(stackString(inty, .vecBool) == "[ [true, false] ]")
        #expect(Self.errorKinds(inty) == [.notFound, .missingArgument], "KeepWhere finds no mask of three")
    }

    @Test func `zip adjacent is zip of the collection with itself moved along by one`() {
        let values = [3, 1, 4, 1, 5]
        let adjacent = Self.run([instruction(.intSubtract), VecIntItem(values), instruction(.vecIntZipAdjacent)])
        let zipped = Self.run([instruction(.intSubtract), VecIntItem(Array(values.dropLast())),
                               VecIntItem(Array(values.dropFirst())), instruction(.vecIntZip)])
        #expect(stackString(adjacent, .vecInt) == stackString(zipped, .vecInt))
        #expect(stackString(adjacent, .vecInt) == "[ [2, -3, 3, -4] ]")
    }

    @Test func `an application with no result passes the earlier element through`() {
        // `.intQuot` refuses a zero divisor, so 6 passes through.
        let inty = Self.run([instruction(.intQuot), VecIntItem([6, 0, 5, 1]), instruction(.vecIntZipAdjacent)])
        #expect(stackString(inty, .vecInt) == "[ [6, 0, 5] ]", "6 passed through, 0 / 5, 5 / 1")
    }

    @Test func `with nothing that fits zip adjacent misses, and with no function it waits`() {
        // `(int) -> int` has one int hole, and two are needed.
        let missed = Self.run([instruction(.intNegate), VecIntItem([1, 2]), instruction(.vecIntZipAdjacent)])
        #expect(Self.errorKinds(missed) == [.notFound, .missingArgument])
        #expect(stackString(missed, .vecInt) == "[ ]", "a miss takes the collection, as zip's does")
        #expect(missed.stacks[.function]!.count == 1, "the function that did not fit is left")
        let waiting = Self.run([VecIntItem([1, 2]), instruction(.vecIntZipAdjacent)])
        #expect(Self.errorKinds(waiting) == [.missingArgument])
        #expect(stackString(waiting, .vecInt) == "[ [1, 2] ]")
        #expect(waiting.stacks[.function]!.count == 1, "shelved as a bare function")
    }

    // MARK: - SplitWhere

    /// Cut wherever an element is greater than the next: the ascending runs.
    @Test func `split where cuts between neighbors the function holds for`() {
        let inty = Self.run([instruction(.intGT), VecIntItem([1, 2, 5, 3, 4, 1]), instruction(.vecIntSplitWhere)])
        #expect(stackString(inty, .code) == "[ ( [1, 2, 5] [3, 4] [1] ) ]")
        #expect(stackString(inty, .vecInt) == "[ ]", "the vector is taken")
        #expect(inty.stacks[.function]!.isEmpty, "and the function")
        #expect(Self.errorKinds(inty) == [.missingArgument], "only the bare instruction's own")
        #expect(Self.replays(inty, .code))
    }

    /// A string's pieces are strings, so they come as a vector of strings.
    @Test func `a string's pieces are a vector of strings`() throws {
        let function = try #require(Self.run(Self.differ).stacks[.function]!.first as? FunctionItem)
        #expect(function.holes.map(\.stack) == [.char, .char] && function.output == .bool)
        let inty = Self.run(Self.differ + [StringItem("aaabbc"), instruction(.stringSplitWhere)])
        #expect(stackString(inty, .vecString) == #"[ ["aaa", "bb", "c"] ]"#, "runs of one char")
        #expect(stackString(inty, .string) == "[ ]")
        #expect(Self.errorKinds(inty).isEmpty)
        #expect(Self.replays(inty, .vecString))
    }

    @Test func `the other vectors' pieces are code blocks of vectors`() {
        let bools = Self.run([instruction(.boolGT), VecBoolItem([false, true, false, false]),
                              instruction(.vecBoolSplitWhere)])
        #expect(stackString(bools, .code) == "[ ( [false, true] [false, false] ) ]")
        let doubles = Self.run([instruction(.doubleGT), VecDoubleItem([1.5, 0.5, 2.5]),
                                instruction(.vecDoubleSplitWhere)])
        #expect(stackString(doubles, .code) == "[ ( [1.5] [0.5, 2.5] ) ]")
        let strings = Self.run([instruction(.stringGT), VecStringItem(["b", "c", "a"]),
                                instruction(.vecStringSplitWhere)])
        #expect(stackString(strings, .code) == #"[ ( ["b", "c"] ["a"] ) ]"#)
    }

    @Test func `where the function never holds there is one piece, and where it always does, one each`() {
        let never = Self.run([instruction(.intGT), VecIntItem([1, 2, 3]), instruction(.vecIntSplitWhere)])
        #expect(stackString(never, .code) == "[ ( [1, 2, 3] ) ]")
        let always = Self.run([instruction(.intLT), VecIntItem([1, 2, 3]), instruction(.vecIntSplitWhere)])
        #expect(stackString(always, .code) == "[ ( [1] [2] [3] ) ]")
    }

    @Test func `an empty collection gives no pieces and one element gives one`() {
        let none = Self.run([instruction(.intGT), VecIntItem([]), instruction(.vecIntSplitWhere)])
        #expect(stackString(none, .code) == "[ ( ) ]")
        let one = Self.run([instruction(.intGT), VecIntItem([7]), instruction(.vecIntSplitWhere)])
        #expect(stackString(one, .code) == "[ ( [7] ) ]")
        let noText = Self.run(Self.differ + [StringItem(""), instruction(.stringSplitWhere)])
        #expect(stackString(noText, .vecString) == "[ «vecStr []» ]")
        let oneChar = Self.run(Self.differ + [StringItem("a"), instruction(.stringSplitWhere)])
        #expect(stackString(oneChar, .vecString) == #"[ ["a"] ]"#)
    }

    @Test func `the pieces joined are the collection`() {
        for text in ["", "a", "aab", "abcabc", "zzzz", "abba"] {
            let inty = Self.run(Self.differ + [StringItem(text), instruction(.stringSplitWhere)])
            let pieces = (inty.stacks[.vecString]!.first as? VecStringItem)?.value
            #expect(pieces?.joined() == text, "\(text)")
            #expect(pieces?.allSatisfy { !$0.isEmpty } == true, "no piece is empty")
        }
    }

    /// The pieces come as `Chunks` gives them: one code block, of vectors.
    @Test func `the pieces come as chunks' do`() {
        let split = Self.run([instruction(.intGT), VecIntItem([1, 2, 0, 5]), instruction(.vecIntSplitWhere)])
        let chunked = Self.run([VecIntItem([1, 2, 0, 5]), IntItem(2), instruction(.vecIntChunks)])
        #expect(stackString(split, .code) == "[ ( [1, 2] [0, 5] ) ]")
        #expect(stackString(split, .code) == stackString(chunked, .code))
    }

    @Test func `an application with no result does not cut`() {
        // `(int, int) -> bool` by way of a quotient: a zero divisor refuses and leaves no bool.
        let function = Self.derived(instruction(.intQuot), IntItem(0), instruction(.intGT))
        let inty = Self.run(function + [VecIntItem([8, 2, 0, 3]), instruction(.vecIntSplitWhere)])
        // 8 / 2 > 0 cuts; 2 / 0 refuses, so no cut; 0 / 3 > 0 is false.
        #expect(stackString(inty, .code) == "[ ( [8] [2, 0, 3] ) ]")
    }

    @Test func `with nothing that fits split where misses, and with no function it waits`() {
        // `.intSubtract` has two int holes and gives an int, not a bool.
        let missed = Self.run([instruction(.intSubtract), VecIntItem([1, 2]), instruction(.vecIntSplitWhere)])
        #expect(Self.errorKinds(missed) == [.notFound, .missingArgument])
        #expect(stackString(missed, .vecInt) == "[ ]", "a miss takes the collection, as a filter's does")
        #expect(stackString(missed, .code) == "[ ]")
        let waiting = Self.run([StringItem("ab"), instruction(.stringSplitWhere)])
        #expect(Self.errorKinds(waiting) == [.missingArgument])
        #expect(stackString(waiting, .string) == #"[ "ab" ]"#)
        #expect(waiting.stacks[.function]!.count == 1, "shelved as a bare function")
    }
}
