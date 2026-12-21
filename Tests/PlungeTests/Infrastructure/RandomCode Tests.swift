//
//  RandomCode Tests.swift
//  PlungeTests
//
//  Created by Bill Tozier on 7/17/26.
//
//  The generator's two promises: **a gene stream is instruction tokens and
//  nothing else**, and **a mix means what it says**.
//
//  The second is not obvious, and getting it wrong is how a diagnostic ends up
//  measuring the language's shape instead of the mix under test — constants and
//  inputs live *in* `Interpreter.language`, so a "40% other" built on
//  `randomInstruction()` was really ~33% other, ~31% constants and ~26% inputs.
//

@testable import Plunge
import Testing

@Suite
struct RandomCodeTests {

    /// Realized proportions of a large sample, by tag.
    func composition(of mix: InstructionMix, draws: Int = 20_000) -> [InstructionRole: Double] {
        withFuzzSeed(424_242) {
            var counts: [InstructionRole: Int] = [:]
            for _ in 0..<draws {
                let token = RandomCode.randomInstruction(from: mix)
                let tag = InstructionRole.allCases.first {
                    Interpreter.instructions(role: $0).contains(token)
                }!
                counts[tag, default: 0] += 1
            }
            return counts.mapValues { Double($0) / Double(draws) }
        }
    }

    /// The number of roles, which every expected proportion below is a function of.
    ///
    /// **Written as arithmetic rather than as literals on purpose.** These read
    /// more plainly as "0.25", "0.333", "0.222" — and did, until `.comparison`
    /// arrived and every one of them was wrong at once, saying nothing about what
    /// had changed. A share is `weight / total-weight`, so that is what they say.
    var roleCount: Double { Double(InstructionRole.allCases.count) }

    /// Sampling is uniform *within* a role and weighted *between* them — so this is
    /// the test that a mix is not quietly re-weighted by how many instructions a
    /// role happens to contain.
    @Test func `equal shares really are equal`() {
        let realized = composition(of: .equalShares)
        let want = 1 / roleCount
        for role in InstructionRole.allCases {
            #expect(abs((realized[role] ?? 0) - want) < 0.02,
                    "\(role) drew \(realized[role] ?? 0), wanted \(want)")
        }
    }

    /// Weights 3 : 2 each — so the target takes `3 / (3 + 2(n-1))` and the rest
    /// share the remainder evenly.
    @Test func `enriched weights the target three against two`() {
        let realized = composition(of: .enriched(.stackFamily))
        let total = 3 + 2 * (roleCount - 1)
        #expect(abs((realized[.stackFamily] ?? 0) - 3 / total) < 0.02)
        for role in InstructionRole.allCases where role != .stackFamily {
            #expect(abs((realized[role] ?? 0) - 2 / total) < 0.02, "\(role)")
        }
    }

    /// Weights 3 : 8 each — the mirror of `enriched`, moving the same role by the
    /// same unit in the other direction.
    @Test func `depleted weights the target three against eight`() {
        let realized = composition(of: .depleted(.constant))
        let total = 3 + 8 * (roleCount - 1)
        #expect(abs((realized[.constant] ?? 0) - 3 / total) < 0.02)
        for role in InstructionRole.allCases where role != .constant {
            #expect(abs((realized[role] ?? 0) - 8 / total) < 0.02, "\(role)")
        }
    }

    /// The control, and the reason the others exist: drawing from the language as
    /// it is over-weights whatever role the language happens to hold most of and
    /// starves the smallest, a shape nobody chose. The fuzz and stress tests draw
    /// by role instead (`equalShares`, pinned above), so what a random program is
    /// made of does not move as the language grows.
    ///
    /// Compared against the *actual* role fractions rather than frozen numbers, so
    /// it stays true as `.other` grows with each new instruction. What it pins is
    /// that `uniformOverLanguage` really is proportional to role size, and that
    /// those sizes are far from equal: one role holds more than twice an equal
    /// share and one less than half of one.
    ///
    /// Until 2026-12-21 the last line was a floor on the stack family's share of
    /// the language ("furniture is a large minority"), lowered from 0.25 to 0.20,
    /// 0.15 and 0.10 as instructions were added, every one of them `.other`. It
    /// said which role was over-weighted, and that stopped being the stack family:
    /// `.other` is the large one now. The two lines that replace it say only that
    /// the shares are unequal, which more instructions can only make truer.
    ///
    /// The floor also came from when starvation was only a bad thing, so that a
    /// language short of furniture and values looked like one that could not run.
    /// A starved instruction is now shelved on `.function` as a bare function,
    /// "the prime source of function items" (the maintainer, 2026-12-21).
    @Test func `the language's own shape is not neutral`() {
        let realized = composition(of: .uniformOverLanguage)
        let total = Double(Interpreter.language.count)
        func fraction(_ tag: InstructionRole) -> Double {
            Double(Interpreter.instructions(role: tag).count) / total
        }
        #expect(abs((realized[.stackFamily] ?? 0) - fraction(.stackFamily)) < 0.02)
        #expect(abs((realized[.constant] ?? 0) - fraction(.constant)) < 0.02)
        #expect(abs((realized[.other] ?? 0) - fraction(.other)) < 0.02)
        #expect((realized[.input] ?? 0) < 0.03, "inputs are a sliver of the language")
        let shares = InstructionRole.allCases.map(fraction)
        let equal = 1 / roleCount
        #expect((shares.max() ?? 0) > 2 * equal, "one role holds more than twice an equal share")
        #expect((shares.min() ?? 1) < equal / 2, "and one less than half of one")
    }

    /// A weight of zero means never.
    @Test func `a tag weighted zero is never drawn`() {
        let realized = composition(of: InstructionMix([.other: 1, .stackFamily: 1]), draws: 2_000)
        #expect(realized[.constant] == nil)
        #expect(realized[.input] == nil)
        #expect(abs((realized[.other] ?? 0) - 0.5) < 0.03)
    }

    /// The sweep is the balanced center, each role enriched and depleted in turn,
    /// and the language-shaped control — so it grows by two whenever a role is
    /// added, which `.comparison` did.
    @Test func `the standard sweep covers every role in both directions`() {
        let names = InstructionMix.standardSweep.map(\.name)
        #expect(names.count == 2 * InstructionRole.allCases.count + 2)
        #expect(names.first == "equal")
        #expect(names.last == "language-shaped")
        for role in InstructionRole.allCases {
            #expect(names.contains("\(role.rawValue)-rich"), "\(role) never enriched")
            #expect(names.contains("\(role.rawValue)-poor"), "\(role) never depleted")
        }
    }

    /// Adding a role without adding it to `.equalShares` would draw it at weight
    /// **zero** — `randomRole()` filters to `weights[role] > 0` — so the
    /// instructions would silently vanish from every generated program. This is the
    /// check that catches that, and it is why `.comparison` had to be added there.
    @Test func `every role is reachable under equal shares`() {
        let realized = composition(of: .equalShares)
        for role in InstructionRole.allCases {
            #expect((realized[role] ?? 0) > 0, "\(role) is never drawn")
        }
    }


    // MARK: - what a gene may be

    /// **Instruction tokens and nothing else.** No literals — every value reaches
    /// a program through a constant or an input token, which is what lets a search
    /// tune an individual's constants independently of its structure.
    ///
    /// And **never an IteratorItem**: an iterator is a live loop rather than a
    /// value, and the instructions construct them.
    @Test func `a gene stream is instruction tokens only`() {
        withFuzzSeed(7) {
            let program = RandomCode.randomProgram(3_000)

            #expect(program.count == 3_000)
            #expect(program.allSatisfy { $0 is InstructionItem },
                    "a literal, a block or an iterator got into the gene pool")
            #expect(program.contains { $0 is IteratorItem } == false)

            // Every token names a real behavior — nothing is invented from parts.
            let names = program.compactMap { ($0 as? InstructionItem)?.value }
            #expect(names.allSatisfy { Interpreter.language[$0] != nil })
        }
    }

    /// The genome's *other* half: constant and input bindings can be any Item at
    /// all, including a code block. That asymmetry is deliberate — it is a value,
    /// not a gene in the instruction stream.
    @Test func `a bound value may be anything except an iterator`() {
        withFuzzSeed(11) {
            let values = (0..<400).map { _ in RandomCode.randomPushItem() }

            #expect(values.contains { $0 is CodeItem }, "a block is a legitimate input")
            #expect(values.contains { $0 is IntItem })
            #expect(values.contains { $0 is InstructionItem })
            #expect(values.contains { $0 is IteratorItem } == false,
                    "a live loop is never a value handed in from outside")
        }
    }
}
