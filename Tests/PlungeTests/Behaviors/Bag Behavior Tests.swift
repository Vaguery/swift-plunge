//
//  Bag Behavior Tests.swift
//  PlungeTests
//
//  The set operations, counting repeats: `DifferenceBag`, `IntersectBag` and
//  `IsSubsetBag`, for the four vectors, strings and code blocks.
//

@testable import Plunge
import Testing

@Suite
struct BagBehaviorTests {

    static func run(_ program: [any Item], input: (any Item)? = nil) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(inputs: input.map { [.input(0): $0] } ?? [:], constants: [:], program: program)
        inty.run(stepLimit: 1_000)
        return inty
    }

    static func text(_ a: String, _ b: String, _ instruction: PushInstruction) -> String? {
        (run([StringItem(a), StringItem(b), InstructionItem(instruction)]).stacks[.string]!.first as? StringItem)?.value
    }

    static func holds(_ a: String, _ b: String) -> Bool? {
        (run([StringItem(a), StringItem(b), instruction(.stringIsSubsetBag)]).stacks[.bool]!.first as? BoolItem)?.value
    }

    /// A collection's elements, printed. A code block's are its root items,
    /// which `Interpreter.elements` does not take.
    static func printed(_ item: any Item) -> [String] {
        if let code = item as? CodeItem { return code.value.map { $0.pretty() } }
        return Interpreter.elements(of: item, .off).items.map { $0.pretty() }
    }

    static func name(_ stack: PushStack, _ suffix: String) -> PushInstruction {
        PushInstruction(rawValue: stack.rawValue + suffix)!
    }

    /// Two collections for each stack, with repeats on both sides.
    static let samples: [PushStack: [any Item]] = [
        .vecBool: [VecBoolItem([true, false, true, true]), VecBoolItem([true, true, false, false])],
        .vecInt: [VecIntItem([3, 1, 3, 3, 2]), VecIntItem([3, 3, 5, 1])],
        .vecDouble: [VecDoubleItem([0.5, 0.5, 1.5]), VecDoubleItem([0.5, 2.5])],
        .vecString: [VecStringItem(["ant", "bee", "ant"]), VecStringItem(["ant", "cat"])],
        .string: [StringItem("banana"), StringItem("aan")],
        .code: [CodeItem([IntItem(1), IntItem(2), IntItem(1)]), CodeItem([IntItem(1), instruction(.intAdd)])]
    ]

    @Test func `the six stacks with the set operations have all three`() {
        #expect(Interpreter.bagBehaviors.count == 18)
        #expect(Set(Self.samples.keys) == Set(Interpreter.bagStacks))
        for stack in Interpreter.bagStacks {
            for suffix in ["Difference", "Intersect", "IsSubset"] {
                #expect(Interpreter.language[Self.name(stack, suffix)] != nil, "the set operation")
                #expect(Interpreter.language[Self.name(stack, suffix + "Bag")] != nil, "the bag operation")
            }
        }
    }

    // MARK: - One for one

    @Test func `each occurrence in b accounts for one in a, where the set operations account for all`() {
        #expect(Self.text("hello", "lo", .stringDifferenceBag) == "hel")
        #expect(Self.text("hello", "lo", .stringDifference) == "he")
        #expect(Self.text("hello", "lo", .stringIntersectBag) == "lo")
        #expect(Self.text("hello", "lo", .stringIntersect) == "llo")
    }

    @Test func `the first occurrences are the ones paired off, and the rest keep their order`() {
        #expect(Self.text("banana", "aan", .stringDifferenceBag) == "bna")
        #expect(Self.text("banana", "aan", .stringIntersectBag) == "ana")
    }

    @Test func `nothing in common, and nothing at all`() {
        #expect(Self.text("abc", "xyz", .stringDifferenceBag) == "abc")
        #expect(Self.text("abc", "xyz", .stringIntersectBag) == "")
        #expect(Self.text("abc", "", .stringDifferenceBag) == "abc")
        #expect(Self.text("", "abc", .stringDifferenceBag) == "")
        #expect(Self.text("aa", "aaaa", .stringDifferenceBag) == "", "more in b than in a removes only what is there")
    }

    /// Every element of a is in exactly one of the two results, each in a's
    /// order, so merging them back by position gives a.
    @Test(arguments: Interpreter.bagStacks)
    func `the difference and the intersection split a between them`(_ stack: PushStack) throws {
        let pair = try #require(Self.samples[stack])
        let difference = try #require(Self.run([pair[0], pair[1], InstructionItem(Self.name(stack, "DifferenceBag"))])
            .stacks[stack]!.first)
        let intersection = try #require(Self.run([pair[0], pair[1], InstructionItem(Self.name(stack, "IntersectBag"))])
            .stacks[stack]!.first)
        let whole = Self.printed(pair[0])
        var removed = Self.printed(intersection)[...]
        var left = Self.printed(difference)[...]
        #expect(removed.count + left.count == whole.count)
        // Walking a, each element is the next of one result or the other; the
        // intersection has the first occurrences, so it is tried first while
        // it still has that element to give.
        let other = Self.printed(pair[1])
        var available = Dictionary(grouping: other, by: { $0 }).mapValues(\.count)
        for element in whole {
            if let count = available[element], count > 0 {
                available[element] = count - 1
                #expect(removed.popFirst() == element)
            } else {
                #expect(left.popFirst() == element)
            }
        }
        #expect(removed.isEmpty && left.isEmpty)
    }

    @Test func `the two that give a collection take both arguments`() {
        let inty = Self.run([VecIntItem([3, 1, 3]), VecIntItem([3]), instruction(.vecIntDifferenceBag)])
        #expect(inty.stacks[.vecInt]!.compactMap { ($0 as? VecIntItem)?.value } == [[1, 3]])
        #expect(callString(topItem(inty, .vecInt)) == "( [3, 1, 3] [3] .vecIntDifferenceBag )")
        #expect(PredicateBehaviorTests.replays(inty, .vecInt))
    }

    @Test func `every NaN is one value, and code is compared by value`() {
        let doubles = Self.run([VecDoubleItem([.nan, 1.0, .nan]), VecDoubleItem([.nan]),
                                instruction(.vecDoubleDifferenceBag)])
        #expect((doubles.stacks[.vecDouble]!.first as? VecDoubleItem)?.value.map { "\($0)" } == ["1.0", "nan"])
        let code = Self.run([CodeItem([IntItem(1), IntItem(2), IntItem(1)]), CodeItem([IntItem(1)]),
                             instruction(.codeDifferenceBag)])
        #expect(stackString(code, .code) == "[ ( 2 1 ) ]")
    }

    /// An element kept is the element that went in: taken out again, it is
    /// that element of the source.
    @Test func `an element kept keeps its origin`() throws {
        let inty = Self.run([instruction(.input(0)), VecStringItem(["ant"]), instruction(.vecStringDifferenceBag),
                             IntItem(1), instruction(.vecStringNth)],
                            input: VecStringItem(["ant", "bee", "ant"]))
        let kept = try #require(inty.stacks[.string]!.first)
        #expect((kept as? StringItem)?.value == "ant", "position 1 of [bee, ant]")
        let crux = kept.crux()
        #expect(crux.compactMap { $0.exactly(InstructionItem.self)?.value } == [.input(0), .vecStringNth],
                "\(CodeItem(crux).pretty())")
        #expect(crux.compactMap { $0.exactly(IntItem.self)?.value } == [2], "position 2 of the input")
    }

    // MARK: - The test

    @Test func `a is a sub-bag of b when no element occurs more often in a`() {
        #expect(Self.holds("aab", "abab") == true)
        #expect(Self.holds("aab", "abc") == false, "two a's are wanted and there is one")
        #expect(Self.holds("", "abc") == true)
        #expect(Self.holds("a", "") == false)
        #expect(Self.holds("abc", "cba") == true, "order does not matter")
    }

    @Test func `the set test holds where the bag test does not`() {
        let set = Self.run([StringItem("aab"), StringItem("abc"), instruction(.stringIsSubset)])
        #expect((set.stacks[.bool]!.first as? BoolItem)?.value == true)
        #expect(Self.holds("aab", "abc") == false)
    }

    @Test func `the test reads both and leaves them`() {
        let inty = Self.run([StringItem("aab"), StringItem("abab"), instruction(.stringIsSubsetBag)])
        #expect(stackString(inty, .string) == "[ \"abab\" \"aab\" ]")
        #expect(callString(topItem(inty, .bool)) == "( \"aab\" \"abab\" .stringIsSubsetBag 2 .stringPopItems )")
        #expect(PredicateBehaviorTests.replays(inty, .bool))
    }

    /// Both ways round, for every sample: the test holds exactly when the
    /// difference is empty.
    @Test(arguments: Interpreter.bagStacks, [false, true])
    func `the test holds exactly when the difference is empty`(_ stack: PushStack, _ swapped: Bool) throws {
        let pair = try #require(Self.samples[stack])
        let (a, b) = swapped ? (pair[1], pair[0]) : (pair[0], pair[1])
        let test = Self.run([a, b, InstructionItem(Self.name(stack, "IsSubsetBag"))])
        let difference = try #require(Self.run([a, b, InstructionItem(Self.name(stack, "DifferenceBag"))])
            .stacks[stack]!.first)
        #expect((test.stacks[.bool]!.first as? BoolItem)?.value
                == Self.printed(difference).isEmpty)
        // A collection is always a sub-bag of itself.
        let own = Self.run([a, a, InstructionItem(Self.name(stack, "IsSubsetBag"))])
        #expect((own.stacks[.bool]!.first as? BoolItem)?.value == true)
    }

    // MARK: - In use

    /// Super Anagrams: can x be spelled from the letters of y, each used once?
    @Test(arguments: [("", "", true), ("a", "", false), ("ab", "cba", true), ("aab", "ab", false),
                      ("anagram", "nagaramx", true), ("hello", "olleh", true), ("zip", "pizza", true),
                      ("pizza", "zip", false)])
    func `super anagrams is one instruction`(_ x: String, _ y: String, _ expected: Bool) {
        #expect(Self.holds(x, y) == expected, "\(x) in \(y)")
    }
}
