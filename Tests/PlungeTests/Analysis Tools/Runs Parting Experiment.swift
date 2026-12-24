//
//  Runs Parting Experiment.swift
//  PlungeTests
//
//  What first parts two runs of a random program, tallied (2026-12-24).
//
//  Each random program is run on two cases whose inputs have the same types
//  and differ only in their data, and the first difference between the runs is
//  named (`Runs Parting.swift`).
//  The tally answers two questions about the decision log:
//
//  - Of the programs whose runs part, how many part at a choice the log
//    records, how many at a refusal the refusal log records, and how many at
//    neither?
//  - Is starvation, or a search down `.function`, ever the first difference? If
//    not, neither needs an entry of its own: each follows from something
//    earlier.
//
//  Off unless asked for. Run it with
//
//      PUSH_PARTING=300 swift test --filter RunsPartingExperiment
//
//  where the number is how many programs to draw for each mix. It prints a
//  table for each mix and asserts only that the generator still works. It is
//  slow, since both runs' stacks are compared after every step: 300 programs a
//  mix take about a minute, and 4,000 about fifteen.
//
//  **Measured 2026-12-24**, on 0.10.0, with 4,000 programs of 150 tokens for
//  each of three mixes. Of 12,000 pairs, 719 parted (4.2% under equal shares,
//  5.9% container-heavy, 7.8% loop-heavy); the rest stayed in step to the end,
//  since most random programs do nothing that depends on a value.
//
//      at a choice the log records               194   27.0%
//        a pick by depth or count                134
//        a counted loop's count                   51
//        the others                                9
//      at an event it does not                   525   73.0%
//        an iterator's passes                    253   35.2%
//        results that depend on a value           76   10.6%
//        a search for an item of matching size    67    9.3%
//        a refusal that depends on a value        53    7.4%
//        a lookup or find that found nothing      42    5.8%
//        a while-loop's test                      27    3.8%
//        a search down .function                   3    0.4%
//        starvation                                2    0.3%
//        a literal                                 2    0.3%
//
//  What it showed:
//
//  - **Starvation is almost never first** (2 of 719, both `.vecBoolConstruct`,
//    which wants as many items as one of its arguments says), and neither is a
//    search down `.function` (3). Both follow from something earlier, so
//    neither needs a log entry of its own.
//  - **Iterators are the largest gap**: a third of all partings, and three in
//    five under the loop-heavy mix, nearly all at `.iteratorPlay`.
//  - **"Results that depend on a value" is mostly a gap in an existing list.**
//    `DupTimes` and `DupItems` copy by a count and are not among the logged
//    picks by depth or count, though `PopItems` is. `.codeDo` of a code block
//    built from data, and `BindEach`, are the rest.
//  - **A search by matching size is common**: pairing two collections by
//    length, or finding a mask, where the length is data.
//
//  These are random programs on random inputs. A problem whose cases differ in
//  the length of a vector would lean further toward iterators and searches by
//  size than this does.
//
//  **Measured again later on 2026-12-24**, the same draw, after four changes to
//  the log: each test of a while-loop, an iterator's passes when its loop
//  starts, the depth a delayed play takes, and `DupItems` and `DupTimes`. By
//  then "logged" was read from the two runs' logs themselves, not from the kind
//  of event. 772 pairs parted (a parting is now seen at an earlier logged
//  choice in a few runs, so the count is not the same).
//
//      at a choice the logs show                 591   76.6%
//        an iterator's passes                    298
//        a pick by depth or count                216
//        a counted loop's count                   48
//        a while-loop's test                      22
//        the others                                7
//      at an event they do not                   181   23.4%
//        a search for an item of matching size    66    8.5%
//        a refusal that depends on a value        51    6.6%
//        a lookup or find that found nothing      43    5.6%
//        results that depend on a value           12    1.6%
//        a search down .function                   3
//        an iterator's passes                      2
//        starvation, a literal                     4
//
//  By mix the logged share is 72.8% under equal shares, 54.5% container-heavy
//  and 93.7% loop-heavy. The two iterator partings still unlogged are a loop
//  over an empty collection, which never starts, and a play on an iterator
//  whose cursor had been moved.
//
//  **Measured a third time that evening**, the same draw, after searches by
//  matching size were logged and the tool was taught to read the refusal log
//  (`RecorderTarget.refusals`) beside the decision log. 813 pairs parted; again
//  more than before, since a search that is logged is seen to differ at the
//  step it happens, where before only its consequences were.
//
//      at a choice the decision logs show        703   86.5%
//        an iterator's passes                    299
//        a pick by depth or count                214
//        a search for an item of matching size   115
//        a counted loop's count                   47
//        a while-loop's test                      23
//        a conditional, a code point               5
//      at a refusal the refusal logs show         90   11.1%
//        a refusal that depends on a value        52
//        a lookup or find that found nothing      38
//      at neither                                 20    2.5%
//        results that depend on a value           13    1.6%
//        starvation                                2
//        an iterator's passes                      2
//        a literal                                 2
//        an instruction short of an argument       1
//
//  By mix, the two records together explain 98.0% under equal shares, 96.1%
//  container-heavy and 98.3% loop-heavy. No search down `.function` came
//  first. The 13 results that depend on a value are `.codeDo` of a code block
//  built from data (7), `BindEach` (5) and `.bindingScope` (1).
//

import Foundation
@testable import Plunge
import Testing

@Suite
struct RunsPartingExperiment {

    static var programs: Int? {
        ProcessInfo.processInfo.environment["PUSH_PARTING"].flatMap(Int.init)
    }

    /// What explains a parting, if anything does.
    enum Shown: String, CaseIterable {
        case decisions = "logged  "
        case refusals = "refused "
        case nothing = "unlogged"

        init(_ parting: Parting) {
            self = parting.logged ? .decisions : parting.refused ? .refusals : .nothing
        }
    }

    /// A kind of parting, and what showed it.
    struct Row: Hashable {
        let kind: Parting.Kind
        let shown: Shown
    }

    /// One mix's tally.
    struct Tally {
        var pairs = 0
        var inStep = 0
        var byKind: [Row: Int] = [:]
        /// The instructions at which runs parted, for each row.
        var instructions: [Row: [String: Int]] = [:]
        /// The first few partings of each unlogged row, as text: what each run did.
        var examples: [Row: [String]] = [:]
        var steps: [Int] = []

        mutating func record(_ parting: Parting?) {
            pairs += 1
            guard let parting else {
                inStep += 1
                return
            }
            let row = Row(kind: parting.kind, shown: Shown(parting))
            byKind[row, default: 0] += 1
            instructions[row, default: [:]][parting.instruction?.rawValue ?? "a literal", default: 0] += 1
            if row.shown == .nothing, examples[row, default: []].count < 3 {
                let name = parting.instruction.map { ".\($0.rawValue)" } ?? "a literal"
                examples[row, default: []].append("\(name) at step \(parting.step): \(parting.detail)")
            }
            steps.append(parting.step)
        }

        var parted: Int { pairs - inStep }
        func count(_ shown: Shown) -> Int { byKind.filter { $0.key.shown == shown }.values.reduce(0, +) }

        func report(_ title: String) -> String {
            func share(_ count: Int, of total: Int) -> String {
                let percent = total == 0 ? 0 : 100.0 * Double(count) / Double(total)
                return "\(count) (\(percent.formatted(.number.precision(.fractionLength(1))))%)"
            }
            var lines = ["RUNS PARTING, \(title): \(pairs) programs, each on two cases",
                         "  stayed in step to the end: \(share(inStep, of: pairs))",
                         "  parted: \(share(parted, of: pairs)); at a logged choice "
                         + "\(share(count(.decisions), of: parted)), at a recorded refusal "
                         + "\(share(count(.refusals), of: parted)), at neither \(share(count(.nothing), of: parted))"]
            if let median = steps.sorted().dropFirst(steps.count / 2).first {
                lines.append("  median step of the parting: \(median)")
            }
            for shown in Shown.allCases {
                for kind in Parting.Kind.allCases {
                    let row = Row(kind: kind, shown: shown)
                    let count = byKind[row] ?? 0
                    guard count > 0 else { continue }
                    let top = (instructions[row] ?? [:])
                        .sorted { $0.value > $1.value || ($0.value == $1.value && $0.key < $1.key) }.prefix(5)
                        .map { "\($0.key) \($0.value)" }.joined(separator: ", ")
                    lines.append("  \(shown.rawValue) \(kind.rawValue): "
                                 + "\(share(count, of: parted))  [\(top)]")
                    for example in examples[row] ?? [] { lines.append("      e.g. \(example)") }
                }
            }
            return lines.joined(separator: "\n")
        }
    }

    /// One draw: a program, its constants, and two cases.
    struct Drawn {
        let program: [any Item]
        let constants: RunsParting.Case
        let first: RunsParting.Case
        let second: RunsParting.Case
    }

    /// A random program with its constants, and two cases of one problem: the
    /// second's inputs are redrawn, then fitted to the first's types
    /// (`DistilledCruxFuzzTests.sameTypes`), since a case with an input of
    /// another type is another problem.
    static func draw(mix: InstructionMix, tokens: Int) -> Drawn {
        let program = FibonacciGenome.translate(RandomCode.randomProgram(tokens, mix: mix))
        let interpreter = Interpreter()
        interpreter.load(program: program)
        RandomCode.setRandomInputs(in: interpreter)
        RandomCode.setRandomConstants(in: interpreter)
        let first = interpreter.inputs
        RandomCode.setRandomInputs(in: interpreter)
        var second = DistilledCruxFuzzTests.sameTypes(interpreter.inputs, as: first).inputs
        // Only data varies between the cases. A random input can be a code
        // block, an instruction or a loop; two cases that differ in one of those
        // are running different programs, and would part at the input itself.
        for (slot, value) in first where !Self.isData(value) { second[slot] = value }
        return Drawn(program: program, constants: interpreter.constants, first: first, second: second)
    }

    /// The stacks whose items are data: the scalars, strings and vectors.
    static let dataStacks: Set<PushStack> = [.bool, .int, .double, .char, .string, .vecBool, .vecInt, .vecDouble,
                                             .vecString]

    static func isData(_ item: any Item) -> Bool {
        PushStack.defaultStack(for: item).map(dataStacks.contains) ?? false
    }

    @Test(.enabled(if: RunsPartingExperiment.programs != nil), arguments: [
        ("equal shares", InstructionMix.equalShares),
        ("loop-heavy", InstructionMix.loopHeavy),
        ("container-heavy", InstructionMix.containerHeavy)
    ])
    func `what first parts two runs of a random program`(_ named: (String, InstructionMix)) {
        var settings = InterpreterSettings()
        settings.stepLimit = 3_000
        var tally = Tally()
        for seed in 0..<UInt64(Self.programs ?? 0) {
            withFuzzSeed(20_261_224 &+ seed) {
                let drawn = Self.draw(mix: named.1, tokens: 150)
                tally.record(RunsParting.firstParting(of: drawn.program, on: drawn.first, and: drawn.second,
                                                      constants: drawn.constants, settings: settings))
            }
        }
        print(tally.report(named.0))
        fflush(nil)
        // Guards the experiment itself: a generator that stopped drawing
        // programs would make the table vacuous.
        #expect(tally.pairs == Self.programs)
    }
}
