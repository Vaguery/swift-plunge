//
//  Index Rolling Tests.swift
//  PlungeTests
//
//  Passes that differ by an index, rolled into a counted loop
//  (`CruxCompression.rolledByIndex`, 2026-11-20). Each rolled crux is replayed
//  to the value of the crux it came from.
//

@testable import Plunge
import Testing

@Suite
struct IndexRollingTests {

    static let inputs: [PushInstruction: any Item] = [.input(0): VecIntItem([5, 6, 7, 8, 9]), .input(1): IntItem(4)]

    static func printed(_ crux: [any Item]) -> String { CodeItem(crux).pretty() }

    /// The top int `program` leaves, with its history.
    static func top(_ program: [any Item]) -> any Item {
        let inty = Interpreter.recordingProvenance()
        inty.load(inputs: inputs, constants: [:], program: program)
        inty.run(stepLimit: 10_000)
        return inty.stacks[.int]!.first!
    }

    static func uses(_ crux: [any Item], _ instruction: PushInstruction) -> Bool {
        crux.contains { item in
            (item as? InstructionItem)?.value == instruction
                || ((item as? CodeItem).map { uses($0.value, instruction) } ?? false)
        }
    }

    @Test func `identical passes roll anywhere in a crux, not only at its end`() {
        // Typed literals, not a `+` chain: Linux's type checker times out on the chain.
        let crux: [any Item] = [instruction(.input(1)), IntItem(3), instruction(.intAdd),
                                IntItem(3), instruction(.intAdd), IntItem(3), instruction(.intAdd),
                                IntItem(5), instruction(.intMultiply)]
        let rolled = CruxCompression.rolledByIndex(crux)
        #expect(Self.printed(rolled) == "( .input1 ( 3 .intAdd ) 3 .codeDoTimes .codePop 5 .intMultiply )")
        #expect(Self.top(rolled).pretty() == Self.top(crux).pretty())
    }

    @Test func `a loop's counter read first in each pass becomes the loop's own index`() {
        // The sum of 0 to 7 onto the input, each pass's counter written out as a
        // join writes it: the loop's minted start, plus the pass.
        let start = StandInItem(standingInFor: IntItem(0), source: .codeDoCount, reason: .minted)
        let crux = instructions(.input(1)) + [start] + instructions(.intAdd) + (1..<8).flatMap { pass -> [any Item] in
            [start, IntItem(pass)] + instructions(.intAdd, .intAdd)
        }
        let rolled = CruxCompression.rolledByIndex(crux)
        #expect(Self.printed(rolled) == "( .input1 8 ( .intAdd ) .codeDoCount .codePop )")
        #expect(Self.top(rolled).pretty() == "32")
    }

    @Test func `a crux whose counter is shared still rolls to the same value`() {
        let item = Self.top(instructions(.input(1)) + [IntItem(8), CodeItem(instructions(.intAdd))]
                            + instructions(.codeDoCount))
        let rolled = CruxCompression.rolledByIndex(item.crux())
        #expect(Self.top(rolled).pretty() == item.pretty())
    }

    @Test func `a pass may start at its index`() {
        // input1 + v[0] + v[1] + v[2] + v[3] + v[4], each element fetched by a
        // literal index: passes taken from the index on need no lookup.
        let crux = instructions(.input(1)) + (0..<5).flatMap { index -> [any Item] in
            instructions(.input(0)) + [IntItem(index)] + instructions(.vecIntNth, .intAdd)
        }
        let rolled = CruxCompression.rolledByIndex(crux)
        #expect(Self.uses(rolled, .codeDoCount), "\(Self.printed(rolled))")
        #expect(rolled.count < crux.count)
        #expect(Self.top(rolled).pretty() == "39")
        #expect(Self.top(crux).pretty() == "39")
    }

    @Test func `an index counting down rolls into a range`() {
        // Elements 4 down to 1, each subtracted in turn.
        let crux = instructions(.input(1)) + [4, 3, 2, 1].flatMap { index -> [any Item] in
            instructions(.input(0)) + [IntItem(index)] + instructions(.vecIntNth, .intSubtract)
        }
        let rolled = CruxCompression.rolledByIndex(crux)
        #expect(Self.uses(rolled, .codeDoRange), "\(Self.printed(rolled))")
        #expect(Self.top(rolled).pretty() == Self.top(crux).pretty())
    }

    @Test func `an index read twice is bound, and an int a fixed distance off is the index plus it`() {
        // v[i] · v[i + 1] for i = 0 to 3, summed onto input1.
        let crux = instructions(.input(1)) + (0..<4).flatMap { index -> [any Item] in
            instructions(.input(0)) + [IntItem(index)] + instructions(.vecIntNth, .input(0)) + [IntItem(index + 1)]
                + instructions(.vecIntNth, .intMultiply, .intAdd)
        }
        let rolled = CruxCompression.rolledByIndex(crux)
        #expect(Self.uses(rolled, .bindingDeref), "\(Self.printed(rolled))")
        #expect(rolled.count < crux.count)
        #expect(Self.top(rolled).pretty() == Self.top(crux).pretty())
    }

    @Test func `passes are not rolled when that would not shorten the crux`() {
        let crux = instructions(.input(1)) + [IntItem(0)] + instructions(.intAdd) + [IntItem(1)] + instructions(.intAdd)
        #expect(Self.printed(CruxCompression.rolledByIndex(crux)) == Self.printed(crux))
    }

    @Test func `passes inside a code block roll too`() {
        let inner: [any Item] = instructions(.input(1))
            + Array(repeating: [IntItem(2), instruction(.intMultiply)] as [any Item], count: 4).flatMap { $0 }
        let crux: [any Item] = [CodeItem(inner)] + instructions(.codeDo)
        let rolled = CruxCompression.rolledByIndex(crux)
        #expect(Self.printed(rolled) == "( ( .input1 ( 2 .intMultiply ) 4 .codeDoTimes .codePop ) .codeDo )")
        #expect(Self.top(rolled).pretty() == "64")
    }

    @Test func `a block that looks up the index runs in its own pass`() {
        // Five blocks, each run by the `.codeDo` after it; the first fetches its
        // element differently, so a run cut from the first `.codeDo` would leave
        // each block to run in the next pass, after the index had moved on.
        let crux = instructions(.input(1))
            + [CodeItem(instructions(.input(0), .vecIntFirst, .intAdd))] + instructions(.codeDo)
            + (1..<5).flatMap { index -> [any Item] in
                [CodeItem(instructions(.input(0)) + [IntItem(index)]
                          + instructions(.vecIntNth, .intAdd))] + instructions(.codeDo)
            }
        let rolled = CruxCompression.rolledByIndex(crux)
        #expect(Self.uses(rolled, .bindingDeref), "\(Self.printed(rolled))")
        #expect(Self.top(rolled).pretty() == Self.top(crux).pretty())
        #expect(Self.top(crux).pretty() == "39")
    }

    // MARK: - The step budget of a rolled crux

    /// Whether `program`, given the budget a replay gives it, runs to its end.
    static func finishes(_ program: [any Item]) -> (finished: Bool, top: Int?) {
        let inty = Interpreter()
        inty.config.stepLimit = CruxCompression.replaySteps(program) * 2 + program.count
        inty.load(program: program)
        inty.run()
        return (inty.stacks[.exec]!.isEmpty, (inty.stacks[.int]!.first as? IntItem)?.value)
    }

    /// A crux rolled by index is short and runs long, so its budget has to count
    /// the loop's passes (2026-12-18; found by the decision fuzzer, whose replay
    /// of a rolled crux of 42 passes ran out of steps).
    @Test func `the step budget counts the passes of a loop rolled by index`() {
        // 0 + 0 + 1 + … + 199, as rolling by index writes a counted loop.
        let counted: [any Item] = [IntItem(0), IntItem(200), CodeItem(instructions(.intAdd))]
            + instructions(.codeDoCount, .codePop)
        #expect(CruxCompression.replaySteps(counted) > 200)
        let ran = Self.finishes(counted)
        #expect(ran.finished)
        #expect(ran.top == 19_900)
    }

    @Test func `the step budget counts the passes of a range`() {
        // 0 + 5 + 6 + … + 204.
        let ranged: [any Item] = [IntItem(0), IntItem(5), IntItem(205), CodeItem(instructions(.intAdd))]
            + instructions(.codeDoRange, .codePop)
        #expect(CruxCompression.replaySteps(ranged) > 200)
        let ran = Self.finishes(ranged)
        #expect(ran.finished)
        #expect(ran.top == (5..<205).reduce(0, +))
    }

    @Test func `the step budget takes a count and a body in either order`() {
        let body = CodeItem([IntItem(1)] + instructions(.intAdd))
        let countFirst: [any Item] = [IntItem(0), IntItem(150), body] + instructions(.codeDoTimes, .codePop)
        let bodyFirst: [any Item] = [IntItem(0), body, IntItem(150)] + instructions(.codeDoTimes, .codePop)
        #expect(CruxCompression.replaySteps(countFirst) == CruxCompression.replaySteps(bodyFirst))
        #expect(Self.finishes(countFirst).top == 150)
        #expect(Self.finishes(bodyFirst).top == 150)
    }

    @Test func `a loop whose count is not a literal is budgeted as written`() {
        let unknown: [any Item] = instructions(.input(0)) + [CodeItem(instructions(.intAdd))]
            + instructions(.codeDoCount)
        #expect(CruxCompression.replaySteps(unknown) == unknown.count)
    }

    // MARK: - The step budget of a crux that applies functions

    /// A map is one item and charges every step its applications take, so the
    /// count of items is far short of the steps (2026-12-19; found by the
    /// distilled-crux fuzzer, on an abstract crux that wrote one `.stringMinBy`
    /// 64 times and ran out of the budget its length gave it).
    @Test func `the count of items does not see what a function application charges`() {
        // .intInc, shelved as a function, mapped over 600 ints.
        let mapped: [any Item] = instructions(.intInc) + [VecIntItem(Array(0..<600))] + instructions(.vecIntMap)
        #expect(CruxCompression.replaySteps(mapped) == mapped.count)
        let short = Interpreter()
        short.config.stepLimit = CruxCompression.replaySteps(mapped) * 2 + mapped.count
        short.load(program: mapped)
        short.run()
        #expect(short.stacks[.vecInt]!.isEmpty, "the map ran out of steps")

        let limit = InterpreterSettings().stepLimit
        let budget = CruxCompression.replaySteps(mapped, perApplication: limit)
        #expect(budget == mapped.count + limit, "one instruction runs a function")
        let roomy = Interpreter()
        roomy.config.stepLimit = budget
        roomy.load(program: mapped)
        roomy.run()
        #expect((roomy.stacks[.vecInt]!.first as? VecIntItem)?.value == Array(1...600))
        #expect(roomy.counter > mapped.count * 100, "it took \(roomy.counter) steps for \(mapped.count) items")
    }

    @Test func `an application in a counted loop is budgeted once for each pass`() {
        let body = CodeItem([VecIntItem([1, 2])] + instructions(.vecIntMap))
        let looped: [any Item] = [IntItem(7), body] + instructions(.codeDoTimes)
        let plain = CruxCompression.replaySteps(looped)
        #expect(CruxCompression.replaySteps(looped, perApplication: 100) == plain + 7 * 100)
        #expect(CruxCompression.replaySteps(looped, perApplication: 0) == plain)
    }

    @Test func `only instructions that run a function get the allowance`() {
        let plain: [any Item] = [IntItem(1), IntItem(2)] + instructions(.intAdd, .intDup, .codeIf, .codeDo)
        #expect(CruxCompression.replaySteps(plain, perApplication: 1_000) == plain.count)
        #expect(CruxCompression.runsAFunction(.vecIntMap))
        #expect(CruxCompression.runsAFunction(.functionIterate))
        #expect(CruxCompression.runsAFunction(.stringMinBy))
        #expect(!CruxCompression.runsAFunction(.intAdd))
    }
}
