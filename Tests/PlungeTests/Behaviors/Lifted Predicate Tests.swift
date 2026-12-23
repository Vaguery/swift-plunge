//
//  Lifted Predicate Tests.swift
//  PlungeTests
//
//  The tests of one char applied to every char of a string
//  (`Lifted Predicates.swift`): what each gives, and the law that holds each to
//  its scalar.
//

@testable import Plunge
import Testing

@Suite
struct LiftedPredicateTests {

    static func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(program: program)
        inty.run(stepLimit: 1_000)
        return inty
    }

    /// The vector of bools a lifted predicate gives for `text`.
    static func mask(_ lifted: PushInstruction, _ text: String) -> [Bool]? {
        (run([StringItem(text), instruction(lifted)]).stacks[.vecBool]!.first as? VecBoolItem)?.value
    }

    struct Lift: Sendable, CustomTestStringConvertible {
        let lifted: PushInstruction
        let scalar: PushInstruction
        var testDescription: String { ".\(lifted)" }
    }

    static let lifts: [Lift] = [
        Lift(lifted: .stringIsDigitEach, scalar: .charIsDigit),
        Lift(lifted: .stringIsLetterEach, scalar: .charIsLetter),
        Lift(lifted: .stringIsWhitespaceEach, scalar: .charIsWhitespace),
        Lift(lifted: .stringIsUpperEach, scalar: .charIsUpper),
        Lift(lifted: .stringIsLowerEach, scalar: .charIsLower),
        Lift(lifted: .stringIsVowelEach, scalar: .charIsVowel)
    ]

    /// Letters of both cases and none, digits of two scripts, spaces, punctuation.
    static let sample = "aZ 9\t٣é!字\n"

    @Test(arguments: lifts)
    func `a lifted predicate answers as its scalar does for every char`(lift: Lift) throws {
        let lifted = try #require(Self.mask(lift.lifted, Self.sample))
        try #require(lifted.count == Self.sample.count)
        for (char, answer) in zip(Self.sample, lifted) {
            let alone = Self.run([CharItem(char), instruction(lift.scalar)]).stacks[.bool]!.first as? BoolItem
            #expect(alone?.value == answer, "\(char.debugDescription): \(String(describing: alone?.value)) alone")
        }
    }

    @Test(arguments: lifts)
    func `a lifted predicate reads its string, and its result replays`(lift: Lift) {
        let inty = Self.run([StringItem(Self.sample), instruction(lift.lifted)])
        #expect((inty.stacks[.string]!.first as? StringItem)?.value == Self.sample)
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(SequenceBehaviorTests.replays(inty, .vecBool))
    }

    @Test func `the classes of a string's chars`() {
        #expect(Self.mask(.stringIsDigitEach, "a1 b22") == [false, true, false, false, true, true])
        #expect(Self.mask(.stringIsLetterEach, "a1 b22") == [true, false, false, true, false, false])
        #expect(Self.mask(.stringIsWhitespaceEach, "a1 b22") == [false, false, true, false, false, false])
        #expect(Self.mask(.stringIsUpperEach, "aB c") == [false, true, false, false])
        #expect(Self.mask(.stringIsLowerEach, "aB c") == [true, false, false, true])
    }

    @Test func `an empty string gives an empty vector of bools`() {
        #expect(Self.mask(.stringIsDigitEach, "") == [])
    }
}
