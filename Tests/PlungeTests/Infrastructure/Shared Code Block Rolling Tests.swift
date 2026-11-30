//
//  Shared Code Block Rolling Tests.swift
//  PlungeTests
//
//  Rolling a history whose leaves are code blocks built by copying (2026-11-29).
//  A program that edits code can nest a block inside itself again and again:
//  each copy shares the storage of the one before, so the block is small in
//  memory but exponentially long written out. Rolling once compared such leaves
//  by writing them out, and read every nested item to find what a loop's body
//  depends on; a Collatz search spent hours on one 60-node history this way.
//  There the copies were the bodies of loops rolling had already made, nested
//  in the loops above them.
//

import Foundation
@testable import Plunge
import Testing

@Suite
struct SharedCodeBlockRollingTests {

    /// A block nested `depth` levels, each level holding the one below twice
    /// (the same storage), around an input read: 2^depth reads written out.
    static func doubled(_ depth: Int) -> CodeItem {
        var block = CodeItem([instruction(.input(0))])
        for _ in 0..<depth { block = CodeItem([block, block]) }
        return block
    }

    /// The top int after reading `block`'s length into a running sum `passes`
    /// times, with its history.
    static func summed(_ block: CodeItem, passes: Int) -> any Item {
        let program: [any Item] = [block, IntItem(0)]
            + (0..<passes).flatMap { _ in instructions(.codeLength, .intAdd) }
        let inty = Interpreter.recordingProvenance()
        inty.load(inputs: [.input(0): IntItem(1)], constants: [:], program: program)
        inty.run(stepLimit: 10_000)
        return inty.stacks[.int]!.first!
    }

    @Test func `blocks with the same storage are the same leaf at once`() {
        let block = Self.doubled(40)
        #expect(CruxCompression.sameLeaf(block, block))
    }

    @Test func `blocks are compared item by item`() {
        let one = CodeItem(instructions(.intAdd, .intMultiply))
        let same = CodeItem(instructions(.intAdd, .intMultiply).map { $0 })
        let other = CodeItem(instructions(.intAdd, .intSubtract))
        let shorter = CodeItem(instructions(.intAdd))
        #expect(CruxCompression.sameLeaf(one, same))
        #expect(!CruxCompression.sameLeaf(one, other))
        #expect(!CruxCompression.sameLeaf(one, shorter))
        #expect(CruxCompression.sameLeaf(CodeItem([one, IntItem(3)]), CodeItem([same, IntItem(3)])))
        #expect(!CruxCompression.sameLeaf(CodeItem([one, IntItem(3)]), CodeItem([same, IntItem(4)])))
        // An input read is compared as the program would write it, without the
        // value it read.
        #expect(CruxCompression.sameLeaf(IntItem(2), IntItem(2)))
        #expect(!CruxCompression.sameLeaf(IntItem(2), DoubleItem(2)))
    }

    @Test func `a shared block is read once for what its contents depend on`() {
        #expect(CruxDependence.contents(of: Self.doubled(40)) == .input)
        let constant = CodeItem([CodeItem(instructions(.constant(0))), Self.doubled(30)])
        #expect(CruxDependence.contents(of: constant) == [.input, .constant])
    }

    @Test func `a loop over a doubled block rolls, and to the same value`() {
        // 2^8 reads written out, within the interpreter's limit on a block's size.
        let item = Self.summed(Self.doubled(8), passes: 12)
        let rolled = DistilledCrux(item: item, program: [], derived: []).rolledProgram
        #expect(IndexRollingTests.uses(rolled, .execDoTimes), "the passes were rolled into a loop")
        let inty = Interpreter.recordingProvenance()
        inty.load(inputs: [.input(0): IntItem(1)], constants: [:], program: rolled)
        inty.run(stepLimit: 10_000)
        #expect(inty.stacks[.int]?.first?.pretty() == item.pretty())
    }

    @Test func `the Collatz history that stalled a search rolls and abstracts in a moment`() throws {
        let archive = try JSONDecoder().decode(ItemArchive.self, from: Data(CollatzRollingFixture.archive.utf8))
        let distilled = try #require(archive.items.first)
        let clock = ContinuousClock()
        let start = clock.now
        let crux = DistilledCrux(item: distilled, program: [], derived: [])
        let rolled = crux.rolledProgram
        // Its rolled history nests copies of loop bodies; freeing it once took minutes.
        _ = crux.abstracted()
        _ = crux.skeleton()
        let spent = clock.now - start
        // About a minute in a debug build before the fix; hundredths of a second after.
        #expect(spent < .seconds(10), "rolling took \(spent)")
        #expect(rolled.count == 239)
        #expect(rolled.count < distilled.crux().count)
    }
}
