//
//  Constant Types Tests.swift
//  PlungeTests
//
//  The types of the constants a genome or an individual binds (2026-12-06):
//  read from the values, since a slot has no type.
//

import Foundation
@testable import Plunge
import Testing

@Suite
struct ConstantTypesTests {

    private static let constants: [PushInstruction: any Item] = [
        .constant(0): StringItem("a"), .constant(3): IntItem(7), .constant(13): IntItem(2),
        .constant(200): DoubleItem(1.5), .constant(41): CodeItem([IntItem(1)]), .constant(5): VecIntItem([1, 2])
    ]

    @Test func `an item's stack is the one it rests on`() {
        #expect(PushStack.stack(of: IntItem(3)) == .int)
        #expect(PushStack.stack(of: VecStringItem(["a"])) == .vecString)
        #expect(PushStack.stack(of: BoolItem(true)) == .bool)
        #expect(PushStack.stack(of: CodeItem([IntItem(3)])) == .code, "a code block is a code block, whatever it holds")
        #expect(PushStack.stack(of: InstructionItem(.intAdd)) == nil, "an instruction runs; it rests nowhere")
    }

    @Test func `a genome's constant has the type of its value, whatever its slot`() {
        let genome = Genome(tokens: [.constant(0), .constant(3)], constants: Self.constants)
        #expect(genome.constantStack(of: .constant(0)) == .string, "slot 0 is not an int because it is slot 0")
        #expect(genome.constantStack(of: .constant(13)) == .int)
        #expect(genome.constantStack(of: .constant(200)) == .double, "a slot past the listed ones is read the same way")
        #expect(genome.constantStack(of: .constant(41)) == .code)
        #expect(genome.constantStack(of: .constant(4)) == nil, "nothing is bound there")
        #expect(genome.constantStack(of: .intAdd) == nil && genome.constantStack(of: .input(0)) == nil)
        #expect(genome.constantStacks == [.constant(0): .string, .constant(3): .int, .constant(13): .int,
                                          .constant(200): .double, .constant(41): .code, .constant(5): .vecInt])
    }

    @Test func `the slots holding a type come lowest first`() {
        let genome = Genome(tokens: [], constants: Self.constants)
        #expect(genome.constantSlots(holding: .int) == [.constant(3), .constant(13)])
        #expect(genome.constantSlots(holding: .double) == [.constant(200)])
        #expect(genome.constantSlots(holding: .vecInt) == [.constant(5)], "a vector of ints is its own type")
        #expect(genome.constantSlots(holding: .bool).isEmpty)
        #expect(Genome(tokens: [.intAdd]).constantStacks.isEmpty)
    }

    @Test func `an individual answers as its genome does`() {
        let genome = Genome(tokens: [.constant(3)], constants: Self.constants)
        let fromGenome = Individual(id: "g", genome: genome)
        let fromProgram = Individual(id: "p", program: [], constants: Self.constants)
        for individual in [fromGenome, fromProgram] {
            #expect(individual.constantStacks == genome.constantStacks)
            #expect(individual.constantStack(of: .constant(13)) == .int)
            #expect(individual.constantSlots(holding: .int) == [.constant(3), .constant(13)])
        }
    }
}
