//
//  FunctionQuote Tests.swift
//  PlungeTests
//
//  A function into code and back (2026-12-15).
//
//  Before `.functionQuote`, the only route from `.function` to `.code` was
//  `.codeFromFunction`, which keeps the body and drops the holes, so the
//  function itself never survived the trip. The quote boxes the function
//  whole; running the box puts it back on `.function`, unapplied, exactly as
//  `.iteratorQuote` parks a loop. Applying it is the code's own business.
//

@testable import Plunge
import Testing
import DequeModule

@Suite
struct FunctionQuoteTests {

    /// A run that starves `.intAdd`, so a bare function lands on `.function`.
    func withShelvedAdd() -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.stacks[.exec] = Deque(instructions(.intAdd) as [any Item])
        inty.run()
        return inty
    }

    @Test func `quoting boxes the function on code`() throws {
        let inty = withShelvedAdd()
        let shelved = try #require(inty.stacks[.function]!.first as? FunctionItem)
        doThis(.functionQuote, to: inty)

        let block = try #require(inty.stacks[.code]!.first as? CodeItem)
        #expect(block.value.count == 1)
        #expect((block.value.first as? FunctionItem)?.isEqual(to: shelved) == true,
                "the function itself, holes and all")
        #expect(inty.stacks[.function]!.isEmpty, "and off .function")
    }

    /// The return trip needed nothing new: `.codeDo` unwraps the block onto
    /// `.exec`, and a function is not an instruction, so it is routed home.
    /// It is not applied: the ints stay where they are.
    @Test func `codeDo gives the function back, unapplied`() throws {
        let inty = withShelvedAdd()
        let shelved = try #require(inty.stacks[.function]!.first as? FunctionItem)
        inty.stacks[.int] = Deque([IntItem(2), IntItem(3)] as [any Item])
        inty.stacks[.exec] = Deque(instructions(.functionQuote, .codeDo) as [any Item])
        inty.run()

        #expect((inty.stacks[.function]!.first as? FunctionItem)?.isEqual(to: shelved) == true)
        #expect(stackString(inty, .int) == "[ 2 3 ]", "running the box does not apply it")
        #expect(stackString(inty, .code) == "[ ]", "and the box is gone")
    }

    /// Code that wants the function applied says so.
    @Test func `the code applies it when it asks to`() {
        let inty = withShelvedAdd()
        inty.stacks[.int] = Deque([IntItem(2), IntItem(3)] as [any Item])
        inty.stacks[.exec] = Deque(instructions(.functionQuote, .codeDo, .functionApply) as [any Item])
        inty.run()

        #expect(stackString(inty, .int) == "[ 5 ]")
    }

    /// Law 2: relocation across stacks records as the other quotes do, and the
    /// recorded block rebuilds the same box.
    @Test func `a quoted function reproduces itself`() throws {
        let inty = withShelvedAdd()
        doThis(.functionQuote, to: inty)
        let block = try #require(inty.stacks[.code]!.first)

        let redo = Interpreter.recordingProvenance()
        redo.load(program: block.crux())
        redo.run()

        let rebuilt = try #require(redo.stacks[.code]!.first)
        #expect(rebuilt.pretty() == block.pretty())
        #expect(CodeItem(rebuilt.crux()).pretty() == CodeItem(block.crux()).pretty(), "and is a fixed point")
    }
}
