//
//  ElidedPrint Tests.swift
//  PlungeTests
//
//  An item printed onto `.print`, which is not its own stack, keeps the move
//  there when its history is elided (found by the crux fuzz, 2026-12-15): the
//  elided history is the stand-in and its type's print, so a replay prints it.
//

@testable import Plunge
import Testing
import DequeModule

@Suite
struct ElidedPrintTests {

    func run(_ program: [any Item], depth: Int) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.config.maxCallDepth = depth
        inty.load(program: program)
        inty.run()
        return inty
    }

    /// Three adds: some history to print.
    let deep: [any Item] = [IntItem(1), IntItem(2), InstructionItem(.intAdd), IntItem(3), InstructionItem(.intAdd),
                            IntItem(4), InstructionItem(.intAdd)]

    /// The depth limit at which `program`'s top `stack` item just fits, so that
    /// printing it, one level more, is the push that elides.
    func justFitting(_ program: [any Item], on stack: PushStack) throws -> Int {
        try #require(run(program, depth: 1_000).stacks[stack]!.first).callDepth
    }

    @Test func `an elided int printed replays onto print`() throws {
        let depth = try justFitting(deep, on: .int)
        let inty = run(deep + [InstructionItem(.intPrint)], depth: depth)
        let printed = try #require(inty.stacks[.print]!.first)
        #expect(printed.call.contains { ($0 as? StandInItem)?.reason == .elided }, "the history was elided")
        let replay = run(printed.crux(), depth: depth)
        #expect(replay.stacks[.print]!.first?.isEqual(to: printed) == true, "\(CodeItem(printed.crux()).pretty())")
        #expect(replay.stacks[.int]!.isEmpty)
    }

    @Test func `an elided iterator printed replays onto print, and leaves no copy`() throws {
        let loop = deep + [InstructionItem(.vecIntFromInt), CodeItem([]), InstructionItem(.iteratorOverVecInt)]
        let depth = try justFitting(loop, on: .iterator)
        let inty = run(loop + [InstructionItem(.iteratorPrint)], depth: depth)
        let printed = try #require(inty.stacks[.print]!.first)
        #expect(printed.call.contains { ($0 as? StandInItem)?.reason == .elided }, "the history was elided")
        let replay = run(printed.crux(), depth: depth)
        #expect(replay.stacks[.print]!.first?.isEqual(to: printed) == true, "\(CodeItem(printed.crux()).pretty())")
        #expect(replay.stacks[.iterator]!.isEmpty, "the print's copy cleared away")
    }
}
