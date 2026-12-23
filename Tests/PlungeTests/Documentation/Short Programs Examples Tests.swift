//
//  Short Programs Examples Tests.swift
//  PlungeTests
//
//  The programs in the DocC article *Small Problems, Short Programs*, run
//  through the public API, so the article cannot drift from the language. Each
//  test names the section its program comes from; keep the two identical.
//

import Plunge
import Testing

@Suite
struct ShortProgramsExamplesTests {

    /// A program from its parts: an item as it is, anything else as
    /// `pushItem(_:)` makes it.
    static func items(_ parts: [Any]) -> [any Item] {
        let made = parts.compactMap { ($0 as? any Item) ?? pushItem($0) }
        #expect(made.count == parts.count, "a part of the program is not an item")
        return made
    }

    /// A code block of `parts`.
    static func block(_ parts: Any...) -> CodeItem { CodeItem(items(parts)) }

    /// Runs `parts` on `inputs` and returns each listed stack's final contents,
    /// top first, with its count last.
    static func run(_ parts: [Any], inputs: [Any] = [], reading stacks: [PushStack]) async -> [PushStack: [String]] {
        var bound: [PushInstruction: any Item] = [:]
        for (slot, value) in items(inputs).enumerated() { bound[.input(slot)] = value }
        return await DocumentationExamplesTests.finalStacks(stacks, after: items(parts), inputs: bound)
    }

    static let input0 = PushInstruction.input(0)
    static let input1 = PushInstruction.input(1)
    static let input2 = PushInstruction.input(2)

    /// "One value against every element".
    @Test func `negative to zero`() async {
        let left = await Self.run([Self.input0, 0, PushInstruction.vecIntMaxInt], inputs: [[3, -1, 0, -7, 5]],
                                  reading: [.vecInt])
        #expect(left[.vecInt] == ["[3, 0, 0, 0, 5]", "(1 items)"])
    }

    /// "Positions are values": the substitution cipher, by lookup and by table.
    @Test func `substitution cipher`() async {
        let inputs: [Any] = ["abc", "xyz", "cabba"]
        let byLookup = await Self.run(
            [Self.input0, Self.input2, PushInstruction.stringIndexOfAll, Self.input1, PushInstruction.stringGather],
            inputs: inputs, reading: [.string, .vecInt])
        #expect(byLookup[.string]?.first == "\"zxyyx\"")
        #expect(byLookup[.vecInt] == ["[2, 0, 1, 1, 0]", "(1 items)"])

        let byTable = await Self.run(
            [Self.input1, Self.input0, PushInstruction.vecIntFromString, PushInstruction.stringBindEach,
             Self.input2, PushInstruction.vecIntFromString, PushInstruction.stringFromBindings],
            inputs: inputs, reading: [.string, .error])
        #expect(byTable[.string]?.first == "\"zxyyx\"")
        #expect(byTable[.error] == ["(0 items)"])

        // A char of the message that the alphabet lacks refuses the whole lookup.
        let missed = await Self.run(
            [Self.input0, Self.input2, PushInstruction.stringIndexOfAll, Self.input1, PushInstruction.stringGather],
            inputs: ["abc", "xyz", "cab!"], reading: [.error, .vecInt])
        // The gather then starves, so its error is the one on top.
        #expect(missed[.error] == ["«err missingArgument: .stringGather»", "«err notFound: .stringIndexOfAll»",
                                   "(2 items)"])
        #expect(missed[.vecInt] == ["(0 items)"])
    }

    static let letterScores = [1, 3, 3, 2, 1, 4, 2, 4, 1, 8, 5, 1, 3, 1, 1, 3, 10, 1, 1, 1, 1, 4, 4, 8, 4, 10]

    /// "A table that runs in step with another", and its trap.
    @Test func `scrabble score`() async {
        let lookup: [Any] = [PushInstruction.stringIndexOfAll, PushInstruction.vecIntGather,
                             PushInstruction.vecIntSum]
        let start: [Any] = [Self.letterScores, "abcdefghijklmnopqrstuvwxyz", Self.input0,
                            PushInstruction.stringLower]
        let filter: [Any] = [Self.block(PushInstruction.charIsLetter), PushInstruction.stringFilterDo]

        let word = await Self.run(start + lookup, inputs: ["Quiz"], reading: [.int])
        #expect(word[.int]?.first == "22")
        let phrase = await Self.run(start + filter + lookup, inputs: ["Hi, Quiz!"], reading: [.int])
        #expect(phrase[.int]?.first == "27")

        // The trap: without the filter, text that is not all letters refuses the
        // lookup, the gather starves, and the sum is the sum of the table itself.
        let trapped = await Self.run(start + lookup, inputs: ["Hi, Quiz!"], reading: [.int, .error])
        #expect(trapped[.int]?.first == "87")
        #expect(trapped[.error]?.last == "(2 items)")
    }

    /// "A trap worth knowing": the crux of the wrong answer never mentions the
    /// input, and the right program's does.
    @Test func `the trapped score does not depend on the input`() async {
        let lookup: [Any] = [PushInstruction.stringIndexOfAll, PushInstruction.vecIntGather,
                             PushInstruction.vecIntSum]
        let program = Self.items([Self.letterScores, "abcdefghijklmnopqrstuvwxyz", Self.input0,
                                  PushInstruction.stringLower] + lookup)
        let runner = Runner(configuration: RunnerConfiguration(
            recorders: [RecorderSpec("answer", observing: .top(.int), keeping: .finalOnly)],
            cruxInputTokens: [.input(0)]))
        await runner.register(individuals: [Individual(id: "p", program: program)])
        await runner.register(trainingCases: [
            TrainingCase(id: "word", inputs: [.input(0): StringItem("Quiz")]),
            TrainingCase(id: "text", inputs: [.input(0): StringItem("Hi, Quiz!")])])
        let results = await runner.evaluate(pairings: [Pairing(individual: "p", trainingCase: "word"),
                                                       Pairing(individual: "p", trainingCase: "text")])
        #expect(results.map { $0.cruxMentionsInput["answer"] } == [true, false])
    }

    /// "Two results from one instruction".
    @Test func `coin sums`() async {
        let left = await Self.run(
            [Self.input0, 25, PushInstruction.intDivMod, 10, PushInstruction.intDivMod, 5, PushInstruction.intDivMod],
            inputs: [99], reading: [.int])
        #expect(left[.int] == ["4", "0", "(4 items)"])
    }

    /// "A starved instruction is a function".
    @Test func `leaders`() async {
        let left = await Self.run(
            [PushInstruction.intMax, Self.input0, PushInstruction.vecIntReverse, PushInstruction.vecIntScan,
             PushInstruction.vecIntReverse, Self.input0, PushInstruction.vecIntEqEach,
             Self.input0, PushInstruction.vecIntKeepWhere],
            inputs: [[16, 17, 4, 3, 5, 2]], reading: [.vecInt, .vecBool, .error])
        #expect(left[.vecInt] == ["[17, 5, 2]", "[16, 17, 4, 3, 5, 2]", "(3 items)"])
        #expect(left[.vecBool]?.first == "[false, true, false, false, true, true]")
        #expect(left[.error] == ["«err missingArgument: .intMax»", "(1 items)"])
    }

    /// "A choice without a branch".
    @Test(arguments: [(15, "\"FizzBuzz\""), (9, "\"Fizz\""), (10, "\"Buzz\""), (7, "\"7\"")])
    func `fizz buzz`(number: Int, said: String) async {
        let left = await Self.run(
            ["Fizz", Self.input0, 3, PushInstruction.intIsMultipleOf, PushInstruction.intFromBool,
             PushInstruction.stringRepeat,
             "Buzz", Self.input0, 5, PushInstruction.intIsMultipleOf, PushInstruction.intFromBool,
             PushInstruction.stringRepeat,
             PushInstruction.stringConcat, Self.input0, PushInstruction.stringFromInt,
             PushInstruction.stringIfEmpty],
            inputs: [number], reading: [.string])
        #expect(left[.string] == [said, "(1 items)"])
    }

    /// "The same problem two ways": by a mask, and by a map with a body.
    @Test func `spin words`() async {
        let sentence = "Hey fellow warriors of code"
        let spun = "\"Hey wollef sroirraw of code\""
        let byMask = await Self.run(
            [PushInstruction.stringReverse,
             Self.input0, " ", PushInstruction.stringSplitOn,
             PushInstruction.vecStringLengths, 5, PushInstruction.vecIntGTEInt,
             PushInstruction.vecStringDup, PushInstruction.vecStringMap, PushInstruction.vecStringSwap,
             PushInstruction.vecStringSelect, " ", PushInstruction.vecStringJoin],
            inputs: [sentence], reading: [.string])
        #expect(byMask[.string]?.first == spun)

        let body = Self.block(PushInstruction.stringLength, 4, PushInstruction.intGT,
                              Self.block(PushInstruction.stringReverse), PushInstruction.codeWhen)
        let byBody = await Self.run(
            [Self.input0, " ", PushInstruction.stringSplitOn, body, PushInstruction.vecStringMapDo,
             " ", PushInstruction.vecStringJoin],
            inputs: [sentence], reading: [.string])
        #expect(byBody[.string]?.first == spun)
    }

    /// "Variables as a table".
    @Test func `words of each length`() async {
        let grouped: [Any] = [Self.input0, " ", PushInstruction.stringSplitOn, PushInstruction.vecStringLengths,
                              PushInstruction.vecStringBindEach]
        let tally = await Self.run(grouped + [PushInstruction.bindingKeys, PushInstruction.vecIntFromKeyDepths],
                                   inputs: ["the cat sat on a warm mat"], reading: [.vecInt])
        #expect(tally[.vecInt] == ["[1, 1, 4, 1]", "[1, 2, 3, 4]", "(3 items)"])
        let threes = await Self.run(grouped + [3, PushInstruction.vecStringFromKey],
                                    inputs: ["the cat sat on a warm mat"], reading: [.vecString])
        #expect(threes[.vecString]?.first == "[\"the\", \"cat\", \"sat\", \"mat\"]")
    }
}
