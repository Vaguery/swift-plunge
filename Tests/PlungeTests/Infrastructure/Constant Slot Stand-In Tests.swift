//
//  Constant Slot Stand-In Tests.swift
//  PlungeTests
//
//  A constant slot gives a plain value (2026-12-25). A genome made from a crux
//  used to bind the crux's stand-ins as they were, and a stand-in keeps its own
//  mark whatever history it is given: the genome's own cruxes then said
//  `«observed .errorStackDepth: 84»` of a program that only read `.constant0`.
//

import Foundation
@testable import Plunge
import Testing

@Suite
struct ConstantSlotStandInTests {

    /// An error-stack depth some earlier run observed.
    static let reading = StandInItem(standingInFor: IntItem(84), source: .errorStackDepth, reason: .observed)

    /// The top of `.int` after running `program` with provenance on.
    static func top(_ program: [any Item], constants: [PushInstruction: any Item]) -> any Item {
        ReadValueTests.top(program, inputs: [.input(0): StringItem("spin these words")], constants: constants)
    }

    @Test func `a plain literal is a stand-in's value, and any other item without its history`() {
        #expect(Self.reading.plainLiteral.exactly(IntItem.self)?.value == 84)
        let nested = StandInItem(standingInFor: Self.reading, source: .charLower, reason: .distilled)
        #expect(nested.plainLiteral.exactly(IntItem.self)?.value == 84, "however deep the marks go")
        var summed = IntItem(7)
        summed.call = instructions(.constant(0), .constant(1), .intAdd)
        #expect(summed.plainLiteral.exactly(IntItem.self)?.value == 7)
        #expect(summed.plainLiteral.call.isEmpty)
    }

    @Test func `a genome made from a program binds a stand-in's value, not the stand-in`() {
        let distilled = StandInItem(standingInFor: CharItem("n"), source: .charLower, reason: .distilled)
        let genome = Genome(program: [instruction(.input(0)), Self.reading, instruction(.stringDropLast), distilled])
        #expect(genome.tokens == [.input(0), .constant(0), .stringDropLast, .constant(1)])
        #expect(genome.constants[.constant(0)]?.exactly(IntItem.self)?.value == 84)
        #expect(genome.constants[.constant(1)]?.exactly(CharItem.self)?.value == "n")
        #expect(genome.constants.values.allSatisfy { $0.exactly(StandInItem.self) == nil })
    }

    @Test func `a program made from a crux with a reading in it names its constant in its own crux`() {
        // A run that reads the depth of `.error`, and its crux: the reading, marked.
        let first = Self.top(instructions(.errorStackDepth), constants: [:])
        #expect(CodeItem(first.crux()).pretty() == "( «observed .errorStackDepth: 0» )")
        #expect(first.cruxDependence.contains(.context))
        // The genome of that crux reads a constant. Its crux says so, and no longer
        // claims to depend on the state of a run.
        let genome = Genome(program: first.crux())
        let second = Self.top(genome.translate(), constants: genome.constants)
        #expect((second as? IntItem)?.value == 0)
        #expect(CodeItem(second.crux()).pretty() == "( «.constant0 int: 0» )")
        #expect(!second.cruxDependence.contains(.context))
        #expect(second.cruxDependence.contains(.constant))
    }

    @Test func `a slot that binds a stand-in is still read as a constant`() {
        // A genome saved before this change can hold one.
        let direct = Self.top(instructions(.constant(0)), constants: [.constant(0): Self.reading])
        #expect((direct as? IntItem)?.value == 84)
        #expect(CodeItem(direct.crux()).pretty() == "( «.constant0 int: 84» )")
        let byIndex = Self.top([IntItem(0), instruction(.constantNth)], constants: [.constant(0): Self.reading])
        #expect((byIndex as? IntItem)?.value == 84)
        #expect(!CodeItem(byIndex.crux()).pretty().contains("observed"))
        #expect(!byIndex.cruxDependence.contains(.context))
    }

    @Test func `a filter that refuses a type refuses a stand-in for a value of that type`() {
        let ints = ConstantFilter(refusedStacks: [.int])
        #expect(ints.refuses(Self.reading), "the slot would give an int")
        #expect(!ConstantFilter(refusedStacks: [.string]).refuses(Self.reading))
        #expect(!ConstantFilter().refuses(Self.reading))
    }

    @Test func `a stand-in written in a program still runs as itself`() {
        // Only a constant slot changes: a crux replayed as code keeps its marks.
        let replayed = Self.top([Self.reading], constants: [:])
        #expect(CodeItem(replayed.crux()).pretty() == "( «observed .errorStackDepth: 84» )")
    }
}
