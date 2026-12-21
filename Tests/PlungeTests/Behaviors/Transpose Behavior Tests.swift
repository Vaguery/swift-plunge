//
//  Transpose Behavior Tests.swift
//  PlungeTests
//
//  `Transpose` and `IndicesByColumn`: a flat collection read as rows of a
//  given width and taken column by column, for the four vectors and strings.
//

@testable import Plunge
import Testing

@Suite
struct TransposeBehaviorTests {

    static func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(program: program)
        inty.run(stepLimit: 1_000)
        return inty
    }

    static func text(_ program: [any Item]) -> String? {
        (run(program).stacks[.string]!.first as? StringItem)?.value
    }

    static func ints(_ program: [any Item]) -> [Int]? {
        (run(program).stacks[.vecInt]!.first as? VecIntItem)?.value
    }

    @Test func `the five collections have both`() {
        #expect(Interpreter.transposeBehaviors.count == 10)
        for prefix in ["vecBool", "vecInt", "vecDouble", "vecString", "string"] {
            for suffix in ["Transpose", "IndicesByColumn"] {
                #expect(Interpreter.language[PushInstruction(rawValue: prefix + suffix)!] != nil)
            }
        }
    }

    // MARK: - Transpose

    @Test func `rows of w elements are read column by column`() {
        // ab / cd / ef, read down the columns.
        #expect(Self.text([StringItem("abcdef"), IntItem(2), instruction(.stringTranspose)]) == "acebdf")
        // abc / def.
        #expect(Self.text([StringItem("abcdef"), IntItem(3), instruction(.stringTranspose)]) == "adbecf")
        #expect(Self.ints([VecIntItem([1, 2, 3, 4, 5, 6]), IntItem(2), instruction(.vecIntTranspose)])
                == [1, 3, 5, 2, 4, 6])
        let bools = Self.run([VecBoolItem([true, false, true, false]), IntItem(2), instruction(.vecBoolTranspose)])
        #expect((bools.stacks[.vecBool]!.first as? VecBoolItem)?.value == [true, true, false, false])
        let strings = Self.run([VecStringItem(["a", "1", "b", "2"]), IntItem(2), instruction(.vecStringTranspose)])
        #expect((strings.stacks[.vecString]!.first as? VecStringItem)?.value == ["a", "b", "1", "2"])
    }

    /// Three points, x then y, become the xs and then the ys.
    @Test func `a flat list of points becomes its xs and then its ys`() {
        let inty = Self.run([VecDoubleItem([0.5, 10, 1.5, 20, 2.5, 30]), IntItem(2),
                             instruction(.vecDoubleTranspose)])
        #expect((inty.stacks[.vecDouble]!.first as? VecDoubleItem)?.value == [0.5, 1.5, 2.5, 10, 20, 30])
        #expect(inty.stacks[.int]!.isEmpty, "the width is taken")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    /// 1 2 / 3 4 / 5: the second column has no third element, and is two long.
    @Test func `a short last row stays short, and a column skips what it lacks`() {
        #expect(Self.ints([VecIntItem([1, 2, 3, 4, 5]), IntItem(2), instruction(.vecIntTranspose)])
                == [1, 3, 5, 2, 4])
        // abc / de.
        #expect(Self.text([StringItem("abcde"), IntItem(3), instruction(.stringTranspose)]) == "adbec")
        // abcd / efg.
        #expect(Self.text([StringItem("abcdefg"), IntItem(4), instruction(.stringTranspose)]) == "aebfcgd")
    }

    @Test func `the result is always a rearrangement of the collection`() {
        let values = Array(1...11)
        for width in -2...14 {
            let transposed = Self.ints([VecIntItem(values), IntItem(width), instruction(.vecIntTranspose)])
            #expect(transposed?.sorted() == values, "width \(width)")
        }
    }

    @Test func `one column or one row leaves the collection as it is`() {
        for width in [1, 0, -5, 6, 7, 99, Int.max, Int.min] {
            #expect(Self.text([StringItem("abcdef"), IntItem(width), instruction(.stringTranspose)]) == "abcdef",
                    "width \(width)")
        }
        #expect(Self.text([StringItem(""), IntItem(3), instruction(.stringTranspose)]) == "")
        #expect(Self.text([StringItem("a"), IntItem(3), instruction(.stringTranspose)]) == "a")
    }

    @Test func `with no remainder, transposing by the number of rows undoes it`() {
        #expect(Self.text([StringItem("abcdef"), IntItem(2), instruction(.stringTranspose), IntItem(3),
                           instruction(.stringTranspose)]) == "abcdef")
        #expect(Self.text([StringItem("abcdefghijkl"), IntItem(4), instruction(.stringTranspose), IntItem(3),
                           instruction(.stringTranspose)]) == "abcdefghijkl")
    }

    @Test func `a width of two gives what uninterleave gives, end to end`() {
        for text in ["", "a", "ab", "a1b2c3", "a1b2c3d"] {
            let halves = Self.run([StringItem(text), instruction(.stringUninterleave)])
            let parts = halves.stacks[.string]!.compactMap { ($0 as? StringItem)?.value }
            #expect(Self.text([StringItem(text), IntItem(2), instruction(.stringTranspose)]) == parts[1] + parts[0],
                    "\(text)")
        }
    }

    // MARK: - IndicesByColumn

    @Test func `indices by column gives the positions a transpose takes from`() {
        #expect(Self.ints([VecDoubleItem([0, 0, 0, 0, 0, 0]), IntItem(2), instruction(.vecDoubleIndicesByColumn)])
                == [0, 2, 4, 1, 3, 5])
        #expect(Self.ints([StringItem("abcde"), IntItem(2), instruction(.stringIndicesByColumn)])
                == [0, 2, 4, 1, 3])
        #expect(Self.ints([VecBoolItem([true, false, true]), IntItem(2), instruction(.vecBoolIndicesByColumn)])
                == [0, 2, 1])
        #expect(Self.ints([VecStringItem(["a", "b", "c", "d"]), IntItem(3), instruction(.vecStringIndicesByColumn)])
                == [0, 3, 1, 2])
        #expect(Self.ints([VecIntItem([9, 9, 9, 9]), IntItem(2), instruction(.vecIntIndicesByColumn)])
                == [0, 2, 1, 3])
        #expect(Self.ints([StringItem(""), IntItem(2), instruction(.stringIndicesByColumn)]) == [])
    }

    @Test func `indices by column reads both arguments and leaves them`() {
        let inty = Self.run([StringItem("abcd"), IntItem(2), instruction(.stringIndicesByColumn)])
        #expect((inty.stacks[.string]!.first as? StringItem)?.value == "abcd")
        #expect((inty.stacks[.int]!.first as? IntItem)?.value == 2)
        #expect(inty.stacks[.error]!.isEmpty)
        let onInts = Self.run([VecIntItem([7, 8, 9]), IntItem(2), instruction(.vecIntIndicesByColumn)])
        #expect(onInts.stacks[.vecInt]!.compactMap { ($0 as? VecIntItem)?.value } == [[0, 2, 1], [7, 8, 9]],
                "the positions on top of the vector they were read from")
    }

    @Test func `gathering at the positions transposes`() {
        for (text, width) in [("abcdef", 2), ("abcde", 2), ("abcdefg", 3), ("abc", 9), ("", 2)] {
            let direct = Self.text([StringItem(text), IntItem(width), instruction(.stringTranspose)])
            let gathered = Self.text([StringItem(text), IntItem(width), instruction(.stringIndicesByColumn),
                                      instruction(.stringGather)])
            #expect(direct == gathered, "\(text) by \(width)")
        }
    }

    /// One vector of positions rearranges every collection that runs in step.
    @Test func `one set of positions transposes two collections the same way`() {
        let inty = Self.run([VecStringItem(["a", "b", "c", "d", "e"]), StringItem("ABCDE"), IntItem(2),
                             instruction(.stringIndicesByColumn), instruction(.stringGather),
                             instruction(.vecStringGather)])
        #expect((inty.stacks[.string]!.first as? StringItem)?.value == "ACEBD")
        #expect((inty.stacks[.vecString]!.first as? VecStringItem)?.value == ["a", "c", "e", "b", "d"])
        #expect(inty.stacks[.error]!.isEmpty)
    }

    /// The grade of a rearrangement's positions is its inverse, remainder or not.
    @Test func `gathering at the grade of the positions undoes a transpose`() {
        for (text, width) in [("abcdef", 2), ("abcde", 2), ("abcdefg", 3), ("abcdefghijk", 4)] {
            let back = Self.run([StringItem(text), IntItem(width), instruction(.stringIndicesByColumn),
                                 instruction(.vecIntGrade), IntItem(width), instruction(.stringTranspose),
                                 instruction(.stringGather)])
            #expect((back.stacks[.string]!.first as? StringItem)?.value == text, "\(text) by \(width)")
            #expect(back.stacks[.error]!.isEmpty)
        }
    }

    // MARK: - What they record

    @Test func `the results replay from their cruxes, leaving nothing else`() {
        let transposed = Self.run([StringItem("abcde"), IntItem(2), instruction(.stringTranspose)])
        #expect(callString(topItem(transposed, .string)) == "( \"abcde\" 2 .stringTranspose )")
        #expect(PredicateBehaviorTests.replays(transposed, .string))
        let positions = Self.run([StringItem("abcde"), IntItem(2), instruction(.stringIndicesByColumn)])
        #expect(PredicateBehaviorTests.replays(positions, .vecInt))
    }

    /// A transpose rearranges: an element taken out of the result is the
    /// element of the source, not an element of the transposed vector.
    @Test func `an element taken out is the element of the source`() throws {
        let fed = Interpreter.recordingProvenance()
        fed.load(inputs: [.input(0): VecStringItem(["a", "b", "c", "d"])], constants: [:],
                 program: [instruction(.input(0)), IntItem(2), instruction(.vecStringTranspose), IntItem(1),
                           instruction(.vecStringNth)])
        fed.run(stepLimit: 1_000)
        let taken = try #require(fed.stacks[.string]!.first)
        #expect((taken as? StringItem)?.value == "c", "a c b d, element 1")
        let crux = taken.crux()
        #expect(crux.compactMap { $0.exactly(InstructionItem.self)?.value } == [.input(0), .vecStringNth],
                "\(CodeItem(crux).pretty())")
        #expect(crux.compactMap { $0.exactly(IntItem.self)?.value } == [2], "position 2 of the input")
    }

    @Test func `neither can refuse`() {
        let fallible = Set(Interpreter.instructions(declaring: .fallible))
        #expect(fallible.isDisjoint(with: Interpreter.transposeBehaviors.keys))
    }
}
