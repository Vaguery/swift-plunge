//
//  Program Form Tests.swift
//  PlungeTests
//
//  The abstract and skeleton forms read off a crux's rolled program
//  (`ProgramForm`, 2026-11-30).
//

@testable import Plunge
import Testing

@Suite
struct ProgramFormTests {

    static func abstractKey(_ program: [any Item]) -> String {
        ProgramForm(rolling: program, output: .int, inputHoles: false).key
    }

    static func skeletonKey(_ program: [any Item]) -> String {
        ProgramForm(rolling: program, output: .int, inputHoles: true).key
    }

    @Test func `constants become holes and inputs stay, in the abstract form`() {
        let program: [any Item] = [InstructionItem(.input(0)), IntItem(5), InstructionItem(.intAdd)]
        #expect(Self.abstractKey(program) == "«fn (int) -> int: .input0 $0 .intAdd»")
    }

    @Test func `inputs become holes too, in the skeleton form`() {
        let one: [any Item] = [InstructionItem(.input(0)), IntItem(5), InstructionItem(.intAdd)]
        let other: [any Item] = [InstructionItem(.input(2)), IntItem(9), InstructionItem(.intAdd)]
        #expect(Self.skeletonKey(one) == Self.skeletonKey(other))
        #expect(Self.abstractKey(one) != Self.abstractKey(other))
    }

    @Test func `a slot used twice is one hole`() {
        let program: [any Item] = [InstructionItem(.constant(3)), InstructionItem(.constant(3)),
                                   InstructionItem(.intAdd)]
        let form = ProgramForm(rolling: program, output: .int, inputHoles: false)
        #expect(form.holeStacks.count == 1)
        #expect(form.key.hasSuffix(": $0 $0 .intAdd»"))
    }

    @Test func `a yank's depth and a clean-up's count stay as they are`() {
        let program: [any Item] = [IntItem(7), InstructionItem(.input(0)), IntItem(1), InstructionItem(.intYankDup),
                                   InstructionItem(.intAdd), IntItem(2), InstructionItem(.doublePopItems)]
        #expect(Self.abstractKey(program)
                == "«fn (int) -> int: $0 .input0 1 .intYankDup .intAdd 2 .doublePopItems»")
    }

    @Test func `a run of passes is rolled first, with holes in the body and on the count`() {
        let pass: [any Item] = [IntItem(3), InstructionItem(.intAdd)]
        let program: [any Item] = [InstructionItem(.input(0))] + Array([[any Item]](repeating: pass, count: 6).joined())
        let key = Self.abstractKey(program)
        #expect(key.contains(".execDoTimes"), "\(key)")
        #expect(!key.contains("3 .intAdd"), "\(key)")
        #expect(key.contains("$0 .intAdd"), "\(key)")
    }
}
