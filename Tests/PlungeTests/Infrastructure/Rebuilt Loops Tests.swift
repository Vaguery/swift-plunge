//
//  Rebuilt Loops Tests.swift
//  PlungeTests
//
//  `Item.rebuildingLoops` (2026-12-24): a crux whose loop over a collection is
//  written as a loop again, kept only when it gives every case's own answer.
//

@testable import Plunge
import Testing

@Suite
struct RebuiltLoopsTests {

    /// Eight strings as inputs 0 to 7, and the picks as input 8.
    static func pile(_ picks: [Int]) -> CruxCase {
        var inputs: [PushInstruction: any Item] = [.input(8): VecIntItem(picks)]
        for (slot, word) in ["ant", "bee", "cat", "dog", "eel", "fox", "gnu", "hen"].enumerated() {
            inputs[.input(slot)] = StringItem(word)
        }
        return (inputs, [:])
    }

    /// `program` run on `given` with its decisions logged: the top of `stack`,
    /// history and all, and the log.
    static func run(_ program: [any Item], on given: CruxCase,
                    stack: PushStack) -> (answer: (any Item)?, log: [Decision]) {
        let inty = Interpreter.recordingProvenance()
        inty.load(inputs: given.inputs, constants: given.constants, program: program)
        inty.decisionLog = []
        inty.run(stepLimit: 3_000)
        return (inty.stacks[stack]!.first, inty.decisionLog ?? [])
    }

    static func answers(_ program: [any Item], on cases: [CruxCase], stack: PushStack) throws -> [CruxAnswer] {
        try cases.map { given in (given, try #require(run(program, on: given, stack: stack).answer)) }
    }

    /// Pick from the Pile, by a played loop.
    static let picking: [any Item] = [CodeItem([instruction(.inputNth)]), instruction(.input(8)),
                                      instruction(.vecIntIterate), instruction(.vecStringReadStack)]

    /// The answer on the first of `cases`, rebuilt and checked on all of them.
    static func rebuilt(_ program: [any Item], on cases: [CruxCase], stack: PushStack) throws -> RebuiltLoops {
        let made = run(program, on: cases[0], stack: stack)
        let item = try #require(made.answer)
        let checks = try answers(program, on: cases, stack: stack)
        return try #require(item.rebuildingLoops(counts: made.log, checking: checks))
    }

    /// What `program` leaves on top of `stack` on one case.
    static func top(_ program: [any Item], on given: CruxCase, stack: PushStack) -> String? {
        run(program, on: given, stack: stack).answer?.pretty()
    }

    // MARK: - Pick from the Pile

    static let threeLengths = [pile([5, 2, 5, 0]), pile([1, 7]), pile([3, 3, 3])]

    @Test func `a loop of lookups is rebuilt as one loop over the picks`() throws {
        let rebuilt = try Self.rebuilt(Self.picking, on: Self.threeLengths, stack: .vecString)
        #expect(rebuilt.isRebuilt && rebuilt.loops.map(\.passes) == [4] && rebuilt.casesChecked == 3)
        #expect(rebuilt.fallback == nil)
        // The count is the picks' length; the loop looks one input up on each
        // pass; and the collecting reads and clears as many strings as that.
        let count = ".input8 .vecIntLength 1 .vecIntPopItems"
        #expect(CodeItem(rebuilt.program).prettyProgram()
                == "( \(count) ( .input8 .vecIntNth .inputNth ) .codeDoCount .codePop "
                + "\(count) .vecStringReadItems \(count) .stringPopItems )")
        #expect(CodeItem(rebuilt.loops[0].count).prettyProgram() == "( \(count) )")
    }

    @Test(arguments: [[0, 1, 2, 3, 4, 5, 6, 7], [6], [2, 2], [7, 0, 7, 0, 7]])
    func `the rebuilt crux answers as the program does on picks of lengths it never saw`(picks: [Int]) throws {
        let rebuilt = try Self.rebuilt(Self.picking, on: Self.threeLengths, stack: .vecString)
        let unseen = Self.pile(picks)
        #expect(Self.top(rebuilt.program, on: unseen, stack: .vecString)
                == Self.top(Self.picking, on: unseen, stack: .vecString))
    }

    /// The plain crux, for contrast: right for its own length only.
    @Test func `the plain crux is wrong where the rebuilt one is right`() throws {
        let item = try #require(Self.run(Self.picking, on: Self.threeLengths[0], stack: .vecString).answer)
        let other = Self.pile([1, 7])
        #expect(Self.top(item.crux(), on: other, stack: .vecString)
                != Self.top(Self.picking, on: other, stack: .vecString))
    }

    // MARK: - When it does not hold

    @Test func `with no case of another length, the plain crux comes back`() throws {
        let sameLength = [Self.pile([5, 2, 5, 0]), Self.pile([1, 7, 3, 3])]
        let rebuilt = try Self.rebuilt(Self.picking, on: sameLength, stack: .vecString)
        let item = try #require(Self.run(Self.picking, on: sameLength[0], stack: .vecString).answer)
        // With every case the same length the plain crux is right on all of them,
        // so there is nothing to repair.
        #expect(!rebuilt.isRebuilt && rebuilt.loops.isEmpty && rebuilt.fallback == .notNeeded)
        #expect(CodeItem(rebuilt.program).pretty() == CodeItem(item.crux()).pretty())
    }

    @Test func `a counted loop whose count is a literal has no loop over data to rebuild`() throws {
        let program: [any Item] = [instruction(.input(8)), IntItem(3), CodeItem([instruction(.vecIntReverse)]),
                                   instruction(.codeDoTimes)]
        let rebuilt = try Self.rebuilt(program, on: Self.threeLengths, stack: .vecInt)
        #expect(!rebuilt.isRebuilt && rebuilt.fallback == .notNeeded)
    }

    /// The run looped over the picks, and the answer is a string the loop had no
    /// part in. Its crux is right everywhere as it is.
    @Test func `a crux that is right on every case is left alone`() throws {
        let program: [any Item] = [CodeItem([instruction(.intInc)]), instruction(.input(8)),
                                   instruction(.vecIntIterate), instruction(.input(0))]
        let rebuilt = try Self.rebuilt(program, on: Self.threeLengths, stack: .string)
        #expect(!rebuilt.isRebuilt && rebuilt.fallback == .notNeeded)
        #expect(CodeItem(rebuilt.program).prettyProgram() == "( .input0 )")
    }

    /// The sum of the picks, and then 4 more, on cases that all have four picks.
    /// The crux holds two 4s, and is right on every case as it stands: neither 4
    /// is replaced, though one of them is the number of passes.
    @Test func `a number that equals the passes stays a number when nothing is wrong`() throws {
        let fours = [Self.pile([5, 2, 5, 0]), Self.pile([1, 7, 3, 3]), Self.pile([0, 0, 0, 1])]
        let rebuilt = try Self.rebuilt(Self.sumPlusFour, on: fours, stack: .int)
        #expect(!rebuilt.isRebuilt && rebuilt.fallback == .notNeeded)
    }

    /// A string taken from as deep as there are picks. Moving an item records
    /// nothing, so the crux is one input's token, wrong on the other cases, and
    /// no number in it is the count of the loop the run also made.
    @Test func `a wrong crux with no count in it keeps its plain form, and says why`() throws {
        let program: [any Item] = (0...4).map { instruction(.input($0)) }
            + [CodeItem([instruction(.intInc)]), instruction(.input(8)), instruction(.vecIntIterate),
               instruction(.input(8)), instruction(.vecIntLength), instruction(.stringYank)]
        let rebuilt = try Self.rebuilt(program, on: Self.threeLengths, stack: .string)
        #expect(!rebuilt.isRebuilt && rebuilt.fallback == .countNotInCrux,
                "\(String(describing: rebuilt.fallback)) \(CodeItem(rebuilt.program).prettyProgram())")
    }

    @Test func `the reasons for falling back are ordered by how far the try got`() {
        let order: [RebuiltLoops.Fallback] = [.cruxNotReplayed, .notNeeded, .noLoopOverData,
                                              .noCaseOfAnotherLength, .countNotInCrux, .noChoiceHeld]
        #expect(order.sorted() == order && order.max() == .noChoiceHeld)
    }

    @Test func `with no case to check, there is nothing to return`() throws {
        let made = Self.run(Self.picking, on: Self.threeLengths[0], stack: .vecString)
        let item = try #require(made.answer)
        #expect(item.rebuildingLoops(counts: made.log, checking: []) == nil)
    }

    // MARK: - A number that only looks like the count

    /// The sum of the picks, and then 4 more. On four picks the crux holds two
    /// 4s: the number of passes, and the program's own.
    static let sumPlusFour: [any Item] = [IntItem(0), CodeItem([instruction(.intAdd)]), instruction(.input(8)),
                                          instruction(.vecIntIterate), IntItem(4), instruction(.intAdd)]

    @Test func `a literal that happens to equal the count is left alone`() throws {
        let rebuilt = try Self.rebuilt(Self.sumPlusFour, on: Self.threeLengths, stack: .int)
        #expect(rebuilt.isRebuilt)
        // One 4 is still there: the one the program wrote.
        let fours = rebuilt.program.count { $0.exactly(IntItem.self)?.value == 4 }
        #expect(fours == 1, "\(CodeItem(rebuilt.program).prettyProgram())")
        for picks in [[1], [2, 2, 2, 2, 2, 2], [0, 0]] {
            let unseen = Self.pile(picks)
            #expect(Self.top(rebuilt.program, on: unseen, stack: .int)
                    == Self.top(Self.sumPlusFour, on: unseen, stack: .int))
        }
    }
}
