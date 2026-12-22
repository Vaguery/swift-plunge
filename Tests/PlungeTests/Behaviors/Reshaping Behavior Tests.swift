//
//  Reshaping Behavior Tests.swift
//  PlungeTests
//
//  `Shift`, `PadStart`, `PadEnd` and `Uninterleave`, for the four vectors and
//  strings.
//

@testable import Plunge
import Testing

@Suite
struct ReshapingBehaviorTests {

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

    @Test func `the five collections have all four`() {
        #expect(Interpreter.reshapingBehaviors.count == 25, "20, and the five fills (2026-12-22)")
        for prefix in ["vecBool", "vecInt", "vecDouble", "vecString", "string"] {
            for suffix in ["Shift", "PadStart", "PadEnd", "Uninterleave"] {
                #expect(Interpreter.language[PushInstruction(rawValue: prefix + suffix)!] != nil)
            }
        }
    }

    // MARK: - Shift

    @Test func `a positive shift drops from the front and fills the end`() {
        #expect(Self.ints([VecIntItem([1, 2, 3, 4]), IntItem(0), IntItem(1), instruction(.vecIntShift)])
                == [2, 3, 4, 0])
        #expect(Self.text([StringItem("abcd"), CharItem("-"), IntItem(2), instruction(.stringShift)]) == "cd--")
        let bools = Self.run([VecBoolItem([true, true, true]), BoolItem(false), IntItem(1),
                              instruction(.vecBoolShift)])
        #expect((bools.stacks[.vecBool]!.first as? VecBoolItem)?.value == [true, true, false])
        let doubles = Self.run([VecDoubleItem([1.5, 2.5]), DoubleItem(0), IntItem(1), instruction(.vecDoubleShift)])
        #expect((doubles.stacks[.vecDouble]!.first as? VecDoubleItem)?.value == [2.5, 0])
        let strings = Self.run([VecStringItem(["ant", "bee"]), StringItem(""), IntItem(1),
                                instruction(.vecStringShift)])
        #expect((strings.stacks[.vecString]!.first as? VecStringItem)?.value == ["bee", ""])
    }

    @Test func `a negative shift drops from the end and fills the front`() {
        #expect(Self.ints([VecIntItem([1, 2, 3, 4]), IntItem(0), IntItem(-1), instruction(.vecIntShift)])
                == [0, 1, 2, 3])
        #expect(Self.text([StringItem("abcd"), CharItem("-"), IntItem(-3), instruction(.stringShift)]) == "---a")
    }

    @Test func `a shift keeps the length, whatever the number`() {
        #expect(Self.text([StringItem("abc"), CharItem("-"), IntItem(0), instruction(.stringShift)]) == "abc")
        #expect(Self.text([StringItem("abc"), CharItem("-"), IntItem(3), instruction(.stringShift)]) == "---")
        #expect(Self.text([StringItem("abc"), CharItem("-"), IntItem(99), instruction(.stringShift)]) == "---")
        #expect(Self.text([StringItem("abc"), CharItem("-"), IntItem(Int.max), instruction(.stringShift)]) == "---")
        #expect(Self.text([StringItem("abc"), CharItem("-"), IntItem(Int.min), instruction(.stringShift)]) == "---")
        #expect(Self.text([StringItem(""), CharItem("-"), IntItem(4), instruction(.stringShift)]) == "")
    }

    /// Written `v x n`: on `.vecInt` the fill and the number are both ints, the
    /// number on top.
    @Test func `the number is the top int and the fill the one below it`() {
        let inty = Self.run([VecIntItem([1, 2, 3]), IntItem(9), IntItem(2), instruction(.vecIntShift)])
        #expect((inty.stacks[.vecInt]!.first as? VecIntItem)?.value == [3, 9, 9], "shifted by 2, filled with 9")
        #expect(inty.stacks[.int]!.isEmpty, "both ints are taken")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `shift takes all three arguments`() {
        let inty = Self.run([StringItem("abc"), CharItem("-"), IntItem(1), instruction(.stringShift)])
        #expect(inty.stacks[.string]!.count == 1)
        #expect(inty.stacks[.char]!.isEmpty && inty.stacks[.int]!.isEmpty)
    }

    @Test func `rotate brings the elements round and shift does not`() {
        #expect(Self.text([StringItem("abcd"), IntItem(1), instruction(.stringRotate)]) == "bcda")
        #expect(Self.text([StringItem("abcd"), CharItem("-"), IntItem(1), instruction(.stringShift)]) == "bcd-")
    }

    /// Each char beside the next one, compared with the original: a mask as
    /// long as the string, true where a char equals the one after it.
    @Test func `a shift by one and an Each comparison compare neighbors`() {
        let inty = Self.run([StringItem("aabcc"), StringItem("aabcc"), CharItem(" "), IntItem(1),
                             instruction(.stringShift), instruction(.stringEqEach)])
        #expect((inty.stacks[.vecBool]!.first as? VecBoolItem)?.value == [true, false, false, true, false])
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `a shift cannot refuse and a pad can`() {
        let fallible = Set(Interpreter.instructions(declaring: .fallible))
        for prefix in ["vecBool", "vecInt", "vecDouble", "vecString", "string"] {
            #expect(!fallible.contains(PushInstruction(rawValue: prefix + "Shift")!))
            #expect(fallible.contains(PushInstruction(rawValue: prefix + "PadStart")!))
            #expect(fallible.contains(PushInstruction(rawValue: prefix + "PadEnd")!))
            #expect(!fallible.contains(PushInstruction(rawValue: prefix + "Uninterleave")!))
        }
    }

    // MARK: - Pad

    @Test func `pad end adds the fill at the end until there are n`() {
        #expect(Self.ints([VecIntItem([1, 2]), IntItem(0), IntItem(5), instruction(.vecIntPadEnd)])
                == [1, 2, 0, 0, 0])
        #expect(Self.text([StringItem("ab"), CharItem("."), IntItem(4), instruction(.stringPadEnd)]) == "ab..")
        let bools = Self.run([VecBoolItem([true]), BoolItem(false), IntItem(3), instruction(.vecBoolPadEnd)])
        #expect((bools.stacks[.vecBool]!.first as? VecBoolItem)?.value == [true, false, false])
        let doubles = Self.run([VecDoubleItem([1.5]), DoubleItem(0), IntItem(2), instruction(.vecDoublePadEnd)])
        #expect((doubles.stacks[.vecDouble]!.first as? VecDoubleItem)?.value == [1.5, 0])
        let strings = Self.run([VecStringItem(["ant"]), StringItem("?"), IntItem(2), instruction(.vecStringPadEnd)])
        #expect((strings.stacks[.vecString]!.first as? VecStringItem)?.value == ["ant", "?"])
    }

    @Test func `pad start adds the fill at the start until there are n`() {
        #expect(Self.ints([VecIntItem([1, 2]), IntItem(0), IntItem(5), instruction(.vecIntPadStart)])
                == [0, 0, 0, 1, 2])
        #expect(Self.text([StringItem("42"), CharItem("0"), IntItem(5), instruction(.stringPadStart)]) == "00042")
        let strings = Self.run([VecStringItem(["ant"]), StringItem("?"), IntItem(2),
                                instruction(.vecStringPadStart)])
        #expect((strings.stacks[.vecString]!.first as? VecStringItem)?.value == ["?", "ant"])
    }

    @Test func `padding never shortens`() {
        for pad in [PushInstruction.stringPadStart, .stringPadEnd] {
            #expect(Self.text([StringItem("abc"), CharItem("."), IntItem(3), instruction(pad)]) == "abc")
            #expect(Self.text([StringItem("abc"), CharItem("."), IntItem(1), instruction(pad)]) == "abc")
            #expect(Self.text([StringItem("abc"), CharItem("."), IntItem(0), instruction(pad)]) == "abc")
            #expect(Self.text([StringItem("abc"), CharItem("."), IntItem(-7), instruction(pad)]) == "abc")
        }
    }

    @Test func `padding an empty collection gives n fills`() {
        #expect(Self.ints([VecIntItem([]), IntItem(7), IntItem(3), instruction(.vecIntPadEnd)]) == [7, 7, 7])
        #expect(Self.text([StringItem(""), CharItem("x"), IntItem(2), instruction(.stringPadStart)]) == "xx")
    }

    @Test func `a pad over the size limit is refused before it is built`() {
        for pad in [PushInstruction.vecIntPadStart, .vecIntPadEnd] {
            let inty = Self.run([VecIntItem([1]), IntItem(0), IntItem(Int.max), instruction(pad)])
            #expect(PredicateBehaviorTests.errorKinds(inty) == [.sizeRefusal])
            #expect(inty.stacks[.vecInt]!.isEmpty, "the arguments are taken, as Repeat's are")
        }
        let justOver = Self.run([VecBoolItem([]), BoolItem(true), IntItem(IteratorItem.collectionLimit + 1),
                                 instruction(.vecBoolPadEnd)])
        #expect(PredicateBehaviorTests.errorKinds(justOver) == [.sizeRefusal])
    }

    // MARK: - Uninterleave

    @Test func `uninterleave gives the even positions, then the odd ones on top`() {
        let inty = Self.run([VecIntItem([10, 11, 12, 13, 14]), instruction(.vecIntUninterleave)])
        #expect(inty.stacks[.vecInt]!.compactMap { ($0 as? VecIntItem)?.value } == [[11, 13], [10, 12, 14]],
                "top first: the odd positions, then the even ones beneath")
        let text = Self.run([StringItem("a1b2c3"), instruction(.stringUninterleave)])
        #expect(text.stacks[.string]!.compactMap { ($0 as? StringItem)?.value } == ["123", "abc"])
        let bools = Self.run([VecBoolItem([true, false, true, false]), instruction(.vecBoolUninterleave)])
        #expect(bools.stacks[.vecBool]!.compactMap { ($0 as? VecBoolItem)?.value }
                == [[false, false], [true, true]])
        let doubles = Self.run([VecDoubleItem([0.5, 1.5, 2.5]), instruction(.vecDoubleUninterleave)])
        #expect(doubles.stacks[.vecDouble]!.compactMap { ($0 as? VecDoubleItem)?.value } == [[1.5], [0.5, 2.5]])
        let strings = Self.run([VecStringItem(["x", "1", "y", "2"]), instruction(.vecStringUninterleave)])
        #expect(strings.stacks[.vecString]!.compactMap { ($0 as? VecStringItem)?.value }
                == [["1", "2"], ["x", "y"]])
    }

    @Test func `uninterleave of none or one gives an empty top`() {
        let none = Self.run([StringItem(""), instruction(.stringUninterleave)])
        #expect(none.stacks[.string]!.compactMap { ($0 as? StringItem)?.value } == ["", ""])
        let one = Self.run([StringItem("a"), instruction(.stringUninterleave)])
        #expect(one.stacks[.string]!.compactMap { ($0 as? StringItem)?.value } == ["", "a"])
    }

    @Test func `interleave puts an uninterleaved collection back together`() {
        for text in ["", "a", "ab", "abc", "a1b2c3", "a1b2c3d"] {
            #expect(Self.text([StringItem(text), instruction(.stringUninterleave), instruction(.stringInterleave)])
                    == text, "\(text)")
        }
        for values in [[Int](), [1], [1, 2, 3, 4], [1, 2, 3, 4, 5]] {
            #expect(Self.ints([VecIntItem(values), instruction(.vecIntUninterleave), instruction(.vecIntInterleave)])
                    == values, "\(values)")
        }
    }

    /// A flat list of points, x then y, becomes the xs and the ys.
    @Test func `uninterleave separates the coordinates of a flat list of points`() {
        let inty = Self.run([VecDoubleItem([0, 1, 2, 3, 4, 5]), instruction(.vecDoubleUninterleave)])
        #expect(inty.stacks[.vecDouble]!.compactMap { ($0 as? VecDoubleItem)?.value } == [[1, 3, 5], [0, 2, 4]],
                "the ys on top, the xs beneath")
    }

    // MARK: - What they record

    @Test func `the results replay from their cruxes, leaving nothing else`() {
        let shifted = Self.run([StringItem("abc"), CharItem("-"), IntItem(1), instruction(.stringShift)])
        #expect(callString(topItem(shifted, .string)) == "( \"abc\" '-' 1 .stringShift )")
        #expect(PredicateBehaviorTests.replays(shifted, .string))
        let padded = Self.run([VecIntItem([1]), IntItem(0), IntItem(3), instruction(.vecIntPadStart)])
        #expect(callString(topItem(padded, .vecInt)) == "( [1] 0 3 .vecIntPadStart )")
        #expect(PredicateBehaviorTests.replays(padded, .vecInt))
        let halves = Self.run([VecIntItem([1, 2, 3]), instruction(.vecIntUninterleave)])
        #expect(PredicateBehaviorTests.replays(halves, .vecInt), "each of the two results alone")
    }

    /// An element that was in the collection is that element still, and a fill
    /// is the value that went in.
    @Test func `an element taken out is the source's element, and a fill the fill`() throws {
        let fed = Interpreter.recordingProvenance()
        fed.load(inputs: [.input(0): VecStringItem(["ant", "bee"]), .input(1): StringItem("?")], constants: [:],
                 program: [instruction(.input(0)), instruction(.input(1)), IntItem(1),
                           instruction(.vecStringShift), instruction(.vecStringPushAll)])
        fed.run(stepLimit: 1_000)
        let out = fed.stacks[.string]!
        #expect(out.compactMap { ($0 as? StringItem)?.value } == ["?", "bee"], "the fill on top, then bee")
        let fill = out[0].crux().compactMap { $0.exactly(InstructionItem.self)?.value }
        #expect(fill == [.input(1)], "\(CodeItem(out[0].crux()).pretty())")
        let kept = out[1].crux()
        #expect(kept.compactMap { $0.exactly(InstructionItem.self)?.value } == [.input(0), .vecStringNth],
                "\(CodeItem(kept).pretty())")
        #expect(kept.compactMap { $0.exactly(IntItem.self)?.value } == [1], "position 1 of the input")
    }
}
