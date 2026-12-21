//
//  Function Grid Tests.swift
//  PlungeTests
//
//  `ReduceChunks` and `Outer`: a fold of each run of n elements, and a
//  function of every pair of two collections' elements, for the four vectors
//  and strings.
//

@testable import Plunge
import Testing

@Suite
struct FunctionGridTests {

    static func run(_ program: [any Item]) -> Interpreter { FunctionInstructionTests.run(program) }

    static func derived(_ items: any Item...) -> [any Item] { [CodeItem(items), instruction(.codePushAllFunctions)] }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { FunctionInstructionTests.errorKinds(inty) }

    static func replays(_ inty: Interpreter, _ stack: PushStack) -> Bool {
        FunctionInstructionTests.replays(inty, stack)
    }

    @Test func `the five collections have all three, and there is one outer for two types`() {
        #expect(Interpreter.functionGridBehaviors.count == 16)
        #expect(Interpreter.language[.functionOuter] != nil)
        for prefix in ["vecBool", "vecInt", "vecDouble", "vecString", "string"] {
            for suffix in ["ReduceChunks", "Outer", "FoldChunks"] {
                #expect(Interpreter.language[PushInstruction(rawValue: prefix + suffix)!] != nil)
            }
        }
    }

    // MARK: - ReduceChunks

    @Test func `reduce chunks folds each run of n elements to one value`() {
        let inty = Self.run([instruction(.intAdd), VecIntItem([1, 2, 3, 4, 5, 6]), IntItem(2),
                             instruction(.vecIntReduceChunks)])
        #expect(stackString(inty, .vecInt) == "[ [3, 7, 11] ]")
        #expect(stackString(inty, .int) == "[ ]", "the run length is taken")
        #expect(inty.stacks[.function]!.isEmpty, "and the function")
        #expect(Self.errorKinds(inty) == [.missingArgument], "only the bare instruction's own, when it was shelved")
        #expect(Self.replays(inty, .vecInt))
    }

    @Test func `each of the five collections folds its runs`() {
        let greatest = Self.run([instruction(.doubleMax), VecDoubleItem([1.5, 9, 2.5, 3]), IntItem(2),
                                 instruction(.vecDoubleReduceChunks)])
        #expect(stackString(greatest, .vecDouble) == "[ [9.0, 3.0] ]")
        let joined = Self.run([instruction(.stringConcat), VecStringItem(["a", "b", "c", "d"]), IntItem(2),
                               instruction(.vecStringReduceChunks)])
        #expect(stackString(joined, .vecString) == #"[ ["ab", "cd"] ]"#)
        let every = Self.run([instruction(.boolAnd), VecBoolItem([true, true, true, false]), IntItem(2),
                              instruction(.vecBoolReduceChunks)])
        #expect(stackString(every, .vecBool) == "[ [true, false] ]")
        // `.charSwap` is `(char, char) -> char`: the two swapped, the running value left on top.
        let firsts = Self.run([instruction(.charSwap), StringItem("abcdefg"), IntItem(3),
                               instruction(.stringReduceChunks)])
        #expect(stackString(firsts, .string) == #"[ "adg" ]"#, "\(stackString(firsts, .error))")
    }

    @Test func `a short last run is folded as it is`() {
        let inty = Self.run([instruction(.intAdd), VecIntItem([1, 2, 3, 4, 5]), IntItem(2),
                             instruction(.vecIntReduceChunks)])
        #expect(stackString(inty, .vecInt) == "[ [3, 7, 5] ]", "the last run is the 5 alone")
    }

    @Test func `a run length below one counts as one, and gives the collection`() {
        for size in [1, 0, -3, Int.min] {
            let inty = Self.run([instruction(.intAdd), VecIntItem([4, 5, 6]), IntItem(size),
                                 instruction(.vecIntReduceChunks)])
            #expect(stackString(inty, .vecInt) == "[ [4, 5, 6] ]", "n = \(size)")
        }
    }

    @Test func `a run of the whole length or more is reduce, as a vector of one`() {
        for size in [3, 4, Int.max] {
            let inty = Self.run([instruction(.intAdd), VecIntItem([4, 5, 6]), IntItem(size),
                                 instruction(.vecIntReduceChunks)])
            #expect(stackString(inty, .vecInt) == "[ [15] ]", "n = \(size)")
        }
    }

    @Test func `an empty collection gives an empty one`() {
        let inty = Self.run([instruction(.intAdd), VecIntItem([]), IntItem(2), instruction(.vecIntReduceChunks)])
        #expect(stackString(inty, .vecInt) == "[ «vecInt []» ]")
        #expect(Self.errorKinds(inty) == [.missingArgument], "nothing but the shelving")
    }

    /// `Chunks` and a `Reduce` of each piece, without the code block between.
    @Test func `reduce chunks gives what reducing each chunk gives`() {
        let values = [3, 1, 4, 1, 5, 9, 2]
        let direct = Self.run([instruction(.intMax), VecIntItem(values), IntItem(3),
                               instruction(.vecIntReduceChunks)])
        let pieces = [[3, 1, 4], [1, 5, 9], [2]].map { piece -> Int? in
            let reduced = Self.run([instruction(.intMax), VecIntItem(piece), instruction(.vecIntReduce)])
            return (reduced.stacks[.int]!.first as? IntItem)?.value
        }
        #expect((direct.stacks[.vecInt]!.first as? VecIntItem)?.value == pieces.compactMap { $0 })
        #expect(stackString(direct, .vecInt) == "[ [4, 9, 2] ]")
    }

    @Test func `an application with no result keeps the running value`() {
        // `.intQuot` refuses a zero divisor, so the 8 carries on.
        let inty = Self.run([instruction(.intQuot), VecIntItem([8, 0, 9, 3]), IntItem(2),
                             instruction(.vecIntReduceChunks)])
        #expect(stackString(inty, .vecInt) == "[ [8, 3] ]")
    }

    @Test func `with nothing that fits reduce chunks misses, and short an argument it waits`() {
        // `.intLT` has two int holes and gives a bool, not an int.
        let missed = Self.run([instruction(.intLT), VecIntItem([1, 2]), IntItem(2),
                               instruction(.vecIntReduceChunks)])
        #expect(Self.errorKinds(missed) == [.notFound, .missingArgument])
        #expect(stackString(missed, .vecInt) == "[ ]", "a miss takes the collection and the int, as a refusal does")
        let noInt = Self.run([instruction(.stringConcat), VecStringItem(["a"]), instruction(.vecStringReduceChunks)])
        #expect(Self.errorKinds(noInt) == [.missingArgument, .missingArgument], "the shelving, and no run length")
        #expect(stackString(noInt, .vecString) == #"[ ["a"] ]"#, "nothing is taken")
    }

    // MARK: - Outer

    @Test func `outer applies the function to every pair, row by row`() {
        let inty = Self.run([instruction(.intMultiply), VecIntItem([1, 2, 3]), VecIntItem([1, 2]),
                             instruction(.vecIntOuter)])
        #expect(stackString(inty, .vecInt) == "[ [1, 2, 2, 4, 3, 6] ]", "a[0]'s pairs, then a[1]'s, then a[2]'s")
        #expect(inty.stacks[.function]!.isEmpty, "the function is taken")
        #expect(Self.errorKinds(inty) == [.missingArgument], "only the bare instruction's own")
        #expect(Self.replays(inty, .vecInt))
    }

    /// Written `a b f`: a's element goes in the first hole.
    @Test func `the first collection's element is the function's first argument`() {
        let inty = Self.run([instruction(.intSubtract), VecIntItem([10, 20]), VecIntItem([1, 2, 3]),
                             instruction(.vecIntOuter)])
        #expect(stackString(inty, .vecInt) == "[ [9, 8, 7, 19, 18, 17] ]")
    }

    @Test func `the results collect as a map's do`() {
        let same = Self.run([instruction(.charEq), StringItem("ab"), StringItem("ba"), instruction(.stringOuter)])
        #expect(stackString(same, .vecBool) == "[ [false, true, true, false] ]")
        #expect(stackString(same, .string) == "[ ]", "both strings are taken")
        #expect(Self.replays(same, .vecBool))
        let joined = Self.run([instruction(.stringConcat), VecStringItem(["a", "b"]), VecStringItem(["x", "y"]),
                               instruction(.vecStringOuter)])
        #expect(stackString(joined, .vecString) == #"[ ["ax", "ay", "bx", "by"] ]"#)
        let sums = Self.run([instruction(.doubleAdd), VecDoubleItem([0.5]), VecDoubleItem([1, 2]),
                             instruction(.vecDoubleOuter)])
        #expect(stackString(sums, .vecDouble) == "[ [1.5, 2.5] ]")
        let either = Self.run([instruction(.boolOr), VecBoolItem([false, true]), VecBoolItem([false]),
                               instruction(.vecBoolOuter)])
        #expect(stackString(either, .vecBool) == "[ [false, true] ]")
    }

    @Test func `the two collections need not match in length, and the lower one is the rows`() {
        let inty = Self.run([instruction(.intAdd), VecIntItem([100]), VecIntItem([1, 2, 3, 4]),
                             instruction(.vecIntOuter)])
        #expect(stackString(inty, .vecInt) == "[ [101, 102, 103, 104] ]")
        let turned = Self.run([instruction(.intAdd), VecIntItem([1, 2, 3, 4]), VecIntItem([100]),
                               instruction(.vecIntOuter)])
        #expect(stackString(turned, .vecInt) == "[ [101, 102, 103, 104] ]", "four rows of one")
    }

    @Test func `either one empty gives an empty collection of the function's output type`() {
        let noRows = Self.run([instruction(.intLT), VecIntItem([]), VecIntItem([1, 2]), instruction(.vecIntOuter)])
        #expect(stackString(noRows, .vecBool) == "[ «vecBool []» ]")
        #expect(stackString(noRows, .vecInt) == "[ ]", "both are taken")
        let noColumns = Self.run([instruction(.intMultiply), VecIntItem([1, 2]), VecIntItem([]),
                                  instruction(.vecIntOuter)])
        #expect(stackString(noColumns, .vecInt) == "[ «vecInt []» ]")
    }

    /// The result is a table in rows of b's length: `Chunks` by that width gives
    /// the rows, `ReduceChunks` folds each, and `Transpose` turns it.
    @Test func `the result is a table in rows of the second collection's length`() {
        let table: [any Item] = [instruction(.intMultiply), VecIntItem([1, 2, 3]), VecIntItem([1, 10]),
                                 instruction(.vecIntOuter)]
        let rows = Self.run(table + [IntItem(2), instruction(.vecIntChunks)])
        #expect(stackString(rows, .code) == "[ ( [1, 10] [2, 20] [3, 30] ) ]")
        let rowSums = Self.run([instruction(.intAdd)] + table + [IntItem(2), instruction(.vecIntReduceChunks)])
        #expect(stackString(rowSums, .vecInt) == "[ [11, 22, 33] ]")
        let turned = Self.run(table + [IntItem(2), instruction(.vecIntTranspose)])
        #expect(stackString(turned, .vecInt) == "[ [1, 2, 3, 10, 20, 30] ]")
    }

    @Test func `a result over the size limit is refused before the function is applied`() {
        let wide = Array(repeating: 1, count: 400)
        let inty = FunctionInstructionTests.run([instruction(.intAdd), VecIntItem(wide), VecIntItem(wide),
                                                 instruction(.vecIntOuter)])
        #expect(Self.errorKinds(inty) == [.sizeRefusal, .missingArgument], "400 by 400 is over 100,000")
        #expect(stackString(inty, .vecInt) == "[ ]", "the collections are taken")
        #expect(inty.counter < 10, "no application ran: \(inty.counter) steps")
    }

    @Test func `an application with no result passes the row's element through`() {
        // `.intQuot` refuses a zero divisor, so 6 passes through.
        let inty = Self.run([instruction(.intQuot), VecIntItem([6]), VecIntItem([0, 2]), instruction(.vecIntOuter)])
        #expect(stackString(inty, .vecInt) == "[ [6, 3] ]")
    }

    @Test func `with nothing that fits outer misses, and with one collection it waits`() {
        // `(int) -> int` has one int hole, and two are needed.
        let missed = Self.run([instruction(.intNegate), VecIntItem([1]), VecIntItem([2]), instruction(.vecIntOuter)])
        #expect(Self.errorKinds(missed) == [.notFound, .missingArgument])
        #expect(stackString(missed, .vecInt) == "[ ]", "a miss takes both collections, as zip's does")
        let waiting = Self.run([instruction(.intAdd), VecIntItem([1, 2]), instruction(.vecIntOuter)])
        #expect(Self.errorKinds(waiting) == [.missingArgument, .missingArgument], "the shelving, and one short")
        #expect(stackString(waiting, .vecInt) == "[ [1, 2] ]", "nothing is taken")
    }

    // MARK: - functionOuter

    /// `(char, int) -> string`: the char, that many times.
    static let repeated: [any Item] = derived(instruction(.stringFromChar), instruction(.stringRepeat))

    @Test func `function outer pairs two collections of two types`() {
        let inty = Self.run(Self.repeated + [StringItem("ab"), VecIntItem([1, 2, 3]), instruction(.functionOuter)])
        #expect(stackString(inty, .vecString) == #"[ ["a", "aa", "aaa", "b", "bb", "bbb"] ]"#,
                "the first hole's collection gives the rows")
        #expect(stackString(inty, .string) == "[ ]", "the string is taken")
        #expect(stackString(inty, .vecInt) == "[ ]", "and the vector")
        #expect(Self.errorKinds(inty).isEmpty)
        #expect(Self.replays(inty, .vecString))
    }

    /// Where `.functionZip` finds its second collection by length, here each is
    /// the top of its own stack.
    @Test func `each collection is the top of its own stack, of any length`() {
        let inty = Self.run(Self.repeated + [StringItem("zz"), StringItem("a"), VecIntItem([9, 9]),
                                             VecIntItem([1, 2, 3]), instruction(.functionOuter)])
        #expect(stackString(inty, .vecString) == #"[ ["a", "aa", "aaa"] ]"#)
        #expect(stackString(inty, .string) == #"[ "zz" ]"#)
        #expect(stackString(inty, .vecInt) == "[ [9, 9] ]")
    }

    @Test func `of one type function outer is that type's outer`() {
        let general = Self.run([instruction(.intSubtract), VecIntItem([10, 20]), VecIntItem([1, 2, 3]),
                                instruction(.functionOuter)])
        let typed = Self.run([instruction(.intSubtract), VecIntItem([10, 20]), VecIntItem([1, 2, 3]),
                              instruction(.vecIntOuter)])
        #expect(stackString(general, .vecInt) == "[ [9, 8, 7, 19, 18, 17] ]")
        #expect(stackString(general, .vecInt) == stackString(typed, .vecInt))
    }

    @Test func `function outer with either collection empty, or a table too large`() {
        let empty = Self.run(Self.repeated + [StringItem(""), VecIntItem([1, 2]), instruction(.functionOuter)])
        #expect(stackString(empty, .vecString) == "[ «vecStr []» ]", "of the function's output type")
        let wide = Array(repeating: 1, count: 400)
        let large = Self.run([instruction(.intAdd), VecIntItem(wide), VecIntItem(wide), instruction(.functionOuter)])
        #expect(Self.errorKinds(large) == [.sizeRefusal, .missingArgument])
    }

    @Test func `with nothing that fits function outer misses, and short a collection it waits`() {
        let missed = Self.run([instruction(.intNegate), VecIntItem([1]), instruction(.functionOuter)])
        #expect(Self.errorKinds(missed) == [.notFound, .missingArgument])
        let waiting = Self.run(Self.repeated + [StringItem("ab"), instruction(.functionOuter)])
        #expect(Self.errorKinds(waiting) == [.missingArgument], "no vector of ints for the second hole")
        #expect(stackString(waiting, .string) == #"[ "ab" ]"#, "nothing is taken")
    }

    // MARK: - FoldChunks

    /// `(int, char) -> int`: the int plus the char's code.
    static let addCode: [any Item] = derived(instruction(.intFromChar), instruction(.intAdd))

    @Test func `fold chunks folds each run from the seed`() {
        // Each run of 2 chars, summed into an int from 0.
        let inty = Self.run(Self.addCode + [IntItem(0), StringItem("abcd"), IntItem(2),
                                            instruction(.stringFoldChunks)])
        #expect(stackString(inty, .vecInt) == "[ [195, 199] ]", "97 + 98, and 99 + 100")
        #expect(stackString(inty, .string) == "[ ]", "the string is taken")
        #expect(stackString(inty, .int) == "[ ]", "the run length and the seed are taken")
        #expect(Self.errorKinds(inty).isEmpty)
        #expect(Self.replays(inty, .vecInt))
    }

    /// Written `seed v n`: with ints for both, n is the top int and the seed the
    /// one below it.
    @Test func `the run length is the top int and the seed the one below it`() {
        let inty = Self.run([instruction(.intAdd), IntItem(100), VecIntItem([1, 2, 3, 4, 5]), IntItem(2),
                             instruction(.vecIntFoldChunks)])
        #expect(stackString(inty, .vecInt) == "[ [103, 107, 105] ]", "each run of 2 from 100; the last run is 5")
        #expect(stackString(inty, .int) == "[ ]")
    }

    @Test func `one seed serves every run`() {
        let inty = Self.run([instruction(.stringConcat), StringItem(">"), VecStringItem(["a", "b", "c"]),
                             IntItem(1), instruction(.vecStringFoldChunks)])
        #expect(stackString(inty, .vecString) == #"[ [">a", ">b", ">c"] ]"#)
    }

    @Test func `from a seed, a fold of chunks is reduce chunks with a start`() {
        let seeded = Self.run([instruction(.intAdd), IntItem(0), VecIntItem([1, 2, 3, 4, 5, 6]), IntItem(3),
                               instruction(.vecIntFoldChunks)])
        let unseeded = Self.run([instruction(.intAdd), VecIntItem([1, 2, 3, 4, 5, 6]), IntItem(3),
                                 instruction(.vecIntReduceChunks)])
        #expect(stackString(seeded, .vecInt) == "[ [6, 15] ]")
        #expect(stackString(seeded, .vecInt) == stackString(unseeded, .vecInt))
    }

    @Test func `an empty collection gives an empty one of the function's output type`() {
        let inty = Self.run(Self.addCode + [IntItem(0), StringItem(""), IntItem(2),
                                            instruction(.stringFoldChunks)])
        #expect(stackString(inty, .vecInt) == "[ «vecInt []» ]")
        #expect(stackString(inty, .int) == "[ ]", "the seed is taken all the same")
    }

    @Test func `a run length below one counts as one`() {
        let inty = Self.run([instruction(.intAdd), IntItem(10), VecIntItem([1, 2]), IntItem(-4),
                             instruction(.vecIntFoldChunks)])
        #expect(stackString(inty, .vecInt) == "[ [11, 12] ]")
    }

    @Test func `with nothing that fits fold chunks misses, and with no seed it waits`() {
        // `.intLT` gives a bool and has no bool hole for a running value.
        let missed = Self.run([instruction(.intLT), VecIntItem([1, 2]), IntItem(2), instruction(.vecIntFoldChunks)])
        #expect(Self.errorKinds(missed) == [.notFound, .missingArgument])
        let noSeed = Self.run(Self.addCode + [StringItem("ab"), instruction(.stringFoldChunks)])
        #expect(Self.errorKinds(noSeed) == [.missingArgument], "no int for the run length")
        #expect(stackString(noSeed, .string) == #"[ "ab" ]"#, "nothing is taken")
    }
}
