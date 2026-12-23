//
//  Bool Text Conversion Tests.swift
//  PlungeTests
//
//  Bools read from text and written as chars (`Bool Text Conversions.swift`,
//  2026-12-23): `true` and `false` as strings, `'1'` and `'0'` as chars, read
//  strictly. `Lifted Conversion Tests` holds each collection form to its scalar.
//

@testable import Plunge
import Testing

@Suite
struct BoolTextConversionTests {

    static func run(_ program: [any Item]) -> Interpreter { BindingTableTests.run(program) }

    static func top(_ inty: Interpreter, _ stack: PushStack) -> String? { inty.stacks[stack]?.first?.pretty() }

    static func refuses(_ program: [any Item], on stack: PushStack) -> Bool {
        let inty = run(program)
        return inty.stacks[stack]!.isEmpty && FunctionInstructionTests.errorKinds(inty) == [.conversion]
    }

    @Test func `a string is read as a bool, and taken`() {
        let yes = Self.run([StringItem("true"), instruction(.boolFromString)])
        #expect(Self.top(yes, .bool) == "true" && yes.stacks[.string]!.isEmpty)
        #expect(Self.top(Self.run([StringItem("false"), instruction(.boolFromString)]), .bool) == "false")
    }

    @Test(arguments: ["True", "TRUE", " true", "true ", "yes", "1", "t", "", "truefalse", "it is true"])
    func `any other string is refused`(text: String) {
        #expect(Self.refuses([StringItem(text), instruction(.boolFromString)], on: .bool))
    }

    @Test(arguments: [true, false])
    func `reading is the inverse of writing, as a string and as a char`(value: Bool) {
        let text = Self.run([BoolItem(value), instruction(.stringFromBool), instruction(.boolFromString)])
        #expect(Self.top(text, .bool) == "\(value)" && text.stacks[.error]!.isEmpty)
        let char = Self.run([BoolItem(value), instruction(.charFromBool), instruction(.boolFromChar)])
        #expect(Self.top(char, .bool) == "\(value)" && char.stacks[.error]!.isEmpty)
    }

    @Test func `a bool is the char 1 or 0`() {
        #expect(Self.top(Self.run([BoolItem(true), instruction(.charFromBool)]), .char) == "'1'")
        #expect(Self.top(Self.run([BoolItem(false), instruction(.charFromBool)]), .char) == "'0'")
        #expect(Self.top(Self.run([CharItem("1"), instruction(.boolFromChar)]), .bool) == "true")
        #expect(Self.top(Self.run([CharItem("0"), instruction(.boolFromChar)]), .bool) == "false")
    }

    @Test(arguments: ["2", "t", "T", " ", "١"] as [Character])
    func `any other char is refused`(char: Character) {
        #expect(Self.refuses([CharItem(char), instruction(.boolFromChar)], on: .bool))
    }

    @Test func `a vector of bools is a string of bits, and back`() {
        let bits = Self.run([VecBoolItem([true, false, true, true]), instruction(.stringFromVecBool)])
        #expect(Self.top(bits, .string) == "\"1011\"" && bits.stacks[.vecBool]!.isEmpty)
        let back = Self.run([StringItem("1011"), instruction(.vecBoolFromString)])
        #expect(Self.top(back, .vecBool) == "[true, false, true, true]" && back.stacks[.string]!.isEmpty)
    }

    /// The route the ruling was chosen to agree with.
    @Test func `the bits are the digits of the bools as ints`() {
        let direct = Self.run([VecBoolItem([true, false, true]), instruction(.stringFromVecBool)])
        let byDigits = Self.run([VecBoolItem([true, false, true]), instruction(.vecIntFromVecBool),
                                 instruction(.stringFromVecIntDigits)])
        #expect(Self.top(direct, .string) == Self.top(byDigits, .string))
    }

    @Test func `strings are read as bools, each one strictly`() {
        let read = Self.run([VecStringItem(["true", "false", "true"]), instruction(.vecBoolFromVecString)])
        #expect(Self.top(read, .vecBool) == "[true, false, true]")
        let written = Self.run([VecBoolItem([true, false]), instruction(.vecStringFromVecBool),
                                instruction(.vecBoolFromVecString)])
        #expect(Self.top(written, .vecBool) == "[true, false]")
    }

    @Test func `an element that is not a bool refuses the whole, naming its index`() {
        let strings = Self.run([VecStringItem(["true", "false", "maybe"]), instruction(.vecBoolFromVecString)])
        #expect(strings.stacks[.vecBool]!.isEmpty)
        #expect(((strings.stacks[.error]!.first as? ErrorItem)?.value ?? "").contains("index 2"))
        let chars = Self.run([StringItem("10x1"), instruction(.vecBoolFromString)])
        #expect(chars.stacks[.vecBool]!.isEmpty)
        #expect(((chars.stacks[.error]!.first as? ErrorItem)?.value ?? "").contains("index 2"))
    }

    @Test func `an empty collection gives an empty one`() {
        #expect(Self.top(Self.run([StringItem(""), instruction(.vecBoolFromString)]), .vecBool) == "«vecBool []»")
        #expect(Self.top(Self.run([VecBoolItem([]), instruction(.stringFromVecBool)]), .string) == "\"\"")
        let none = Self.run([VecStringItem([]), instruction(.vecBoolFromVecString)])
        #expect(Self.top(none, .vecBool) == "«vecBool []»")
    }
}
