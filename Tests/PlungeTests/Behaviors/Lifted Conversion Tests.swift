//
//  Lifted Conversion Tests.swift
//  PlungeTests
//
//  The scalar conversions applied to each element of a collection
//  (`Lifted Conversions.swift`): what each gives, where each refuses, and the
//  law that holds them to their scalars.
//

@testable import Plunge
import Testing

@Suite
struct LiftedConversionTests {

    static func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(program: program)
        inty.run(stepLimit: 1_000)
        return inty
    }

    /// The top item of `stack` after running `program`.
    static func result(of program: [any Item], on stack: PushStack) -> (any Item)? {
        run(program).stacks[stack]!.first
    }

    /// One scalar conversion, its lifted form, and a collection every element of
    /// which the scalar can convert.
    struct Lift: Sendable, CustomTestStringConvertible {
        let lifted: PushInstruction
        let scalar: PushInstruction
        let sample: any Item
        var testDescription: String { ".\(lifted)" }
    }

    /// All nineteen: the three older lifted forms, the thirteen of 2026-12-18, and
    /// the three with a bool and text in them (2026-12-23).
    static let lifts: [Lift] = [
        Lift(lifted: .vecBoolFromVecInt, scalar: .boolFromInt, sample: VecIntItem([0, 3, -1])),
        Lift(lifted: .vecBoolFromVecDouble, scalar: .boolFromDouble, sample: VecDoubleItem([0.0, 2.5, -0.0])),
        Lift(lifted: .vecIntFromVecBool, scalar: .intFromBool, sample: VecBoolItem([true, false])),
        Lift(lifted: .vecIntFromVecDouble, scalar: .intFromDouble, sample: VecDoubleItem([2.9, -2.9, 0])),
        Lift(lifted: .vecIntFromVecString, scalar: .intFromString, sample: VecStringItem(["12", "-7", "0"])),
        Lift(lifted: .vecIntFromString, scalar: .intFromChar, sample: StringItem("Az é")),
        Lift(lifted: .vecDoubleFromVecBool, scalar: .doubleFromBool, sample: VecBoolItem([true, false])),
        Lift(lifted: .vecDoubleFromVecInt, scalar: .doubleFromInt, sample: VecIntItem([1, -20, 300])),
        Lift(lifted: .vecDoubleFromVecString, scalar: .doubleFromString,
             sample: VecStringItem(["2.5", "-1e3", "7"])),
        Lift(lifted: .vecDoubleFromString, scalar: .doubleFromChar, sample: StringItem("Az é")),
        Lift(lifted: .stringFromVecInt, scalar: .charFromInt, sample: VecIntItem([65, 122, 233])),
        Lift(lifted: .stringFromVecDouble, scalar: .charFromDouble, sample: VecDoubleItem([65.9, 122.0])),
        Lift(lifted: .vecStringFromVecBool, scalar: .stringFromBool, sample: VecBoolItem([true, false])),
        Lift(lifted: .vecStringFromVecInt, scalar: .stringFromInt, sample: VecIntItem([1, -20, 300])),
        Lift(lifted: .vecStringFromVecDouble, scalar: .stringFromDouble, sample: VecDoubleItem([2.5, 1e-05, -3])),
        Lift(lifted: .vecStringFromString, scalar: .stringFromChar, sample: StringItem("a b")),
        Lift(lifted: .vecBoolFromVecString, scalar: .boolFromString, sample: VecStringItem(["true", "false"])),
        Lift(lifted: .vecBoolFromString, scalar: .boolFromChar, sample: StringItem("1011")),
        Lift(lifted: .stringFromVecBool, scalar: .charFromBool, sample: VecBoolItem([true, false, true]))
    ]

    /// The one stack an instruction gives its result to.
    static func output(of instruction: PushInstruction) throws -> PushStack {
        let stacks = try #require(Interpreter.signatures[instruction]).produces.valueStacks
        return try #require(stacks.count == 1 ? stacks.first : nil)
    }


    // MARK: - The law

    @Test(arguments: lifts)
    func `a lifted conversion gives what its scalar gives for every element`(lift: Lift) throws {
        let whole = try #require(Self.result(of: [lift.sample, instruction(lift.lifted)],
                                             on: Self.output(of: lift.lifted)))
        let elements = Interpreter.elements(of: lift.sample, .off).items
        let converted = Interpreter.elements(of: whole, .off).items
        try #require(converted.count == elements.count)
        let scalarStack = try Self.output(of: lift.scalar)
        for (element, lifted) in zip(elements, converted) {
            let alone = try #require(Self.result(of: [element, instruction(lift.scalar)], on: scalarStack))
            #expect(alone.isEqual(to: lifted),
                    "\(element.pretty()): \(alone.pretty()) alone, \(lifted.pretty()) lifted")
        }
    }

    @Test(arguments: lifts)
    func `a lifted conversion goes from its scalar's collection to its result's`(lift: Lift) throws {
        let collection: [PushStack: PushStack] = [
            .bool: .vecBool, .int: .vecInt, .double: .vecDouble, .string: .vecString, .char: .string
        ]
        let scalar = try #require(Interpreter.signatures[lift.scalar])
        let lifted = try #require(Interpreter.signatures[lift.lifted])
        let source = try #require(scalar.consumes.keys.first)
        #expect(Array(lifted.consumes.keys) == [try #require(collection[source])])
        #expect(try Self.output(of: lift.lifted) == collection[try Self.output(of: lift.scalar)])
    }

    /// Sixteen until 2026-12-23, when the three conversions between bools and
    /// text were added.
    @Test func `the nineteen are different instructions`() {
        #expect(Set(Self.lifts.map(\.lifted)).count == 19)
        #expect(Set(Self.lifts.map(\.scalar)).count == 19)
    }

    @Test(arguments: lifts)
    func `a lifted conversion's result replays from its crux`(lift: Lift) throws {
        let inty = Self.run([lift.sample, instruction(lift.lifted)])
        #expect(SequenceBehaviorTests.replays(inty, try Self.output(of: lift.lifted)))
    }


    // MARK: - What each gives

    @Test func `numbers and bools as text`() {
        let ints = Self.result(of: [VecIntItem([1, -20, 300]), instruction(.vecStringFromVecInt)], on: .vecString)
        #expect((ints as? VecStringItem)?.value == ["1", "-20", "300"])
        let doubles = Self.result(of: [VecDoubleItem([2.5, -3]), instruction(.vecStringFromVecDouble)], on: .vecString)
        #expect((doubles as? VecStringItem)?.value == ["2.5", "-3.0"])
        let bools = Self.result(of: [VecBoolItem([true, false]), instruction(.vecStringFromVecBool)], on: .vecString)
        #expect((bools as? VecStringItem)?.value == ["true", "false"])
    }

    @Test func `text parsed as numbers`() {
        let ints = Self.result(of: [VecStringItem(["12", "-7"]), instruction(.vecIntFromVecString)], on: .vecInt)
        #expect((ints as? VecIntItem)?.value == [12, -7])
        let doubles = Self.result(of: [VecStringItem(["2.5", "7"]), instruction(.vecDoubleFromVecString)],
                                  on: .vecDouble)
        #expect((doubles as? VecDoubleItem)?.value == [2.5, 7.0])
    }

    @Test func `a string and its chars' codes`() {
        let codes = Self.result(of: [StringItem("Az"), instruction(.vecIntFromString)], on: .vecInt)
        #expect((codes as? VecIntItem)?.value == [65, 122])
        let asDoubles = Self.result(of: [StringItem("Az"), instruction(.vecDoubleFromString)], on: .vecDouble)
        #expect((asDoubles as? VecDoubleItem)?.value == [65.0, 122.0])
        let text = Self.result(of: [VecIntItem([65, 122]), instruction(.stringFromVecInt)], on: .string)
        #expect((text as? StringItem)?.value == "Az")
        let truncated = Self.result(of: [VecDoubleItem([65.9, 122.2]), instruction(.stringFromVecDouble)], on: .string)
        #expect((truncated as? StringItem)?.value == "Az")
        let pieces = Self.result(of: [StringItem("a b"), instruction(.vecStringFromString)], on: .vecString)
        #expect((pieces as? VecStringItem)?.value == ["a", " ", "b"])
    }

    @Test func `the codes of a string give the string back`() {
        let back = Self.result(of: [StringItem("Az é"), instruction(.vecIntFromString), instruction(.stringFromVecInt)],
                               on: .string)
        #expect((back as? StringItem)?.value == "Az é")
    }

    /// What the readers take beyond plain digits, pinned so a change is noticed.
    /// The maintainer ruled that hexadecimal doubles stay (2026-12-23).
    @Test func `which text reads as a number`() {
        func double(_ text: String) -> String? {
            Self.run([StringItem(text), instruction(.doubleFromString)]).stacks[.double]!.first?.pretty()
        }
        func int(_ text: String) -> String? {
            Self.run([StringItem(text), instruction(.intFromString)]).stacks[.int]!.first?.pretty()
        }
        #expect(double("0x1F") == "31.0" && double("0x1p3") == "8.0" && double(".5") == "0.5")
        #expect(double("1e3") == "1000.0" && double("017") == "17.0")
        #expect(double("0o17") == nil && double("0b101") == nil && double(" 2.5") == nil)
        // The capital prefix is refused by the instruction itself, signed or not, since Swift's reader takes
        // it on Linux and not on macOS (ruled 2026-12-30). A capital digit or exponent letter is still read.
        #expect(double("0X1F") == nil && double("-0X1F") == nil && double("+0X1p3") == nil)
        #expect(double("-0x1F") == "-31.0" && double("0x1f") == "31.0" && double("0x1P3") == "8.0")
        #expect(double("1E3") == "1000.0")
        #expect(int("+5") == "5" && int("007") == "7")
        #expect(int("0x1F") == nil && int("0o17") == nil && int("1_000") == nil && int("42 ") == nil)
    }

    @Test func `numbers as bools`() {
        let fromInts = Self.result(of: [VecIntItem([0, 3, -1]), instruction(.vecBoolFromVecInt)], on: .vecBool)
        #expect((fromInts as? VecBoolItem)?.value == [false, true, true])
        let fromDoubles = Self.result(of: [VecDoubleItem([0.0, 2.5]), instruction(.vecBoolFromVecDouble)],
                                      on: .vecBool)
        #expect((fromDoubles as? VecBoolItem)?.value == [false, true])
        let asDoubles = Self.result(of: [VecBoolItem([true, false]), instruction(.vecDoubleFromVecBool)],
                                    on: .vecDouble)
        #expect((asDoubles as? VecDoubleItem)?.value == [1.0, 0.0])
    }

    @Test func `an empty collection gives an empty one of the result's type`() {
        let strings = Self.result(of: [VecIntItem([]), instruction(.vecStringFromVecInt)], on: .vecString)
        #expect((strings as? VecStringItem)?.value == [])
        let ints = Self.result(of: [StringItem(""), instruction(.vecIntFromString)], on: .vecInt)
        #expect((ints as? VecIntItem)?.value == [])
        let text = Self.result(of: [VecIntItem([]), instruction(.stringFromVecInt)], on: .string)
        #expect((text as? StringItem)?.value == "")
    }


    // MARK: - Where each refuses

    /// One refusal: nothing on `stack`, and one error of `kind` that names `index`.
    static func refuses(_ program: [any Item], on stack: PushStack, kind: ErrorKind, at index: Int) -> Bool {
        let inty = run(program)
        guard inty.stacks[stack]!.isEmpty, inty.stacks[.error]!.count == 1,
              let error = inty.stacks[.error]!.first as? ErrorItem else { return false }
        return error.kind == kind && error.value.contains("at index \(index):")
    }

    @Test func `text that is not a number refuses, naming the index`() {
        #expect(Self.refuses([VecStringItem(["12", "x", "y"]), instruction(.vecIntFromVecString)],
                             on: .vecInt, kind: .conversion, at: 1))
        #expect(Self.refuses([VecStringItem(["2.5", "7", "seven"]), instruction(.vecDoubleFromVecString)],
                             on: .vecDouble, kind: .conversion, at: 2))
        #expect(Self.refuses([VecStringItem(["inf"]), instruction(.vecDoubleFromVecString)],
                             on: .vecDouble, kind: .overflow, at: 0))
    }

    @Test func `a number that is no char's code refuses, naming the index`() {
        #expect(Self.refuses([VecIntItem([65, -1]), instruction(.stringFromVecInt)],
                             on: .string, kind: .conversion, at: 1))
        #expect(Self.refuses([VecDoubleItem([65, 0xD800]), instruction(.stringFromVecDouble)],
                             on: .string, kind: .conversion, at: 1))
        #expect(Self.refuses([VecDoubleItem([.infinity]), instruction(.stringFromVecDouble)],
                             on: .string, kind: .overflow, at: 0))
    }

    @Test func `a char of several scalars refuses, naming the index`() {
        // "e" and a combining acute accent: one char, two scalars.
        let text = StringItem("a" + "e\u{301}")
        #expect(Self.refuses([text, instruction(.vecIntFromString)], on: .vecInt, kind: .conversion, at: 1))
        #expect(Self.refuses([text, instruction(.vecDoubleFromString)], on: .vecDouble, kind: .conversion, at: 1))
    }
}
