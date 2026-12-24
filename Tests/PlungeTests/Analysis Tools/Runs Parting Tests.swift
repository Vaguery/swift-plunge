//
//  Runs Parting Tests.swift
//  PlungeTests
//
//  The parting tool (`Runs Parting.swift`) checked on small programs whose
//  first difference is known: one for each kind it names, and the cases that
//  are not partings at all.
//

@testable import Plunge
import Testing

@Suite
struct RunsPartingTests {

    /// Where `program` parts on two cases that differ in input 0.
    static func parting(_ program: [any Item], _ first: any Item, _ second: any Item,
                        shared: [PushInstruction: any Item] = [:]) -> Parting? {
        var one = shared, other = shared
        one[.input(0)] = first
        other[.input(0)] = second
        return RunsParting.firstParting(of: program, on: one, and: other)
    }

    static let x = instruction(.input(0))

    // MARK: - Not partings

    @Test func `a program that reads no input never parts`() {
        let program: [any Item] = [IntItem(3), IntItem(4), instruction(.intAdd), instruction(.intAdd)]
        #expect(Self.parting(program, IntItem(1), IntItem(2)) == nil)
    }

    @Test func `different values alone are not a parting`() {
        let program: [any Item] = [Self.x, IntItem(4), instruction(.intAdd), Self.x, instruction(.intMultiply)]
        #expect(Self.parting(program, IntItem(1), IntItem(200)) == nil)
    }

    @Test func `starving the same way on both cases is not a parting`() {
        let program: [any Item] = [Self.x, instruction(.intAdd), instruction(.stringLength)]
        #expect(Self.parting(program, IntItem(1), IntItem(2)) == nil)
    }

    // MARK: - Kinds the decision log records

    @Test func `a conditional that goes two ways`() throws {
        let program: [any Item] = [Self.x, IntItem(5), instruction(.intGT), CodeItem([StringItem("big")]),
                                   CodeItem([IntItem(0)]), instruction(.codeIf)]
        let parting = try #require(Self.parting(program, IntItem(7), IntItem(3)))
        #expect(parting.kind == .conditional && parting.instruction == .codeIf && parting.logged)
        // Six steps in: an input goes to `.exec` and then to its stack, two steps.
        #expect(parting.step == 6)
    }

    /// The depths stay the same whichever int is yanked: only the log shows it.
    @Test func `a pick by a computed depth, which leaves every depth alone`() throws {
        let program: [any Item] = [IntItem(10), IntItem(20), IntItem(30), Self.x, instruction(.intYank)]
        let parting = try #require(Self.parting(program, IntItem(0), IntItem(2)))
        #expect(parting.kind == .depthPick && parting.instruction == .intYank)
        #expect(Self.parting(program, IntItem(2), IntItem(99)) == nil, "both clamp to the bottom")
    }

    @Test func `a binding looked up by a computed key`() throws {
        let program: [any Item] = [IntItem(100), IntItem(7), instruction(.intRefAs), IntItem(200), IntItem(8),
                                   instruction(.intRefAs), Self.x, instruction(.bindingDeref)]
        #expect(try #require(Self.parting(program, IntItem(7), IntItem(8))).kind == .keyLookup)
    }

    @Test func `an input read by a computed slot`() throws {
        let shared: [PushInstruction: any Item] = [.input(1): StringItem("bee"), .input(2): StringItem("cat")]
        let parting = try #require(Self.parting([Self.x, instruction(.inputNth)], IntItem(1), IntItem(2),
                                                shared: shared))
        #expect(parting.kind == .slotRead && parting.logged)
    }

    @Test func `a counted loop with another count`() throws {
        let program: [any Item] = [IntItem(0), Self.x, CodeItem([instruction(.intInc)]), instruction(.codeDoTimes)]
        let parting = try #require(Self.parting(program, IntItem(2), IntItem(5)))
        #expect(parting.kind == .countedLoop && parting.instruction == .codeDoTimes)
    }

    // MARK: - Kinds it does not

    @Test func `a while-loop that runs longer on one case`() throws {
        let test: [any Item] = [IntItem(0), instruction(.intGT), instruction(.intPop)]
        let body = CodeItem([instruction(.intDec)] + test)
        let program: [any Item] = [Self.x] + test + [body, instruction(.codeWhile)]
        let parting = try #require(Self.parting(program, IntItem(1), IntItem(3)))
        #expect(parting.kind == .whileTest)
        #expect(parting.logged == Decision.conditionals.contains(.codeWhile))
    }

    @Test func `an iterator over a longer collection`() throws {
        let program: [any Item] = [Self.x, CodeItem([instruction(.intInc)]), instruction(.iteratorOverVecInt),
                                   instruction(.iteratorPlay)]
        let parting = try #require(Self.parting(program, VecIntItem([1, 2]), VecIntItem([1, 2, 3, 4])))
        #expect(parting.kind == .iteratorPasses,
                "\(parting.kind) at \(String(describing: parting.instruction)): \(parting.detail)")
        #expect(parting.logged == Decision.selections.contains(.iteratorPlay))
    }

    /// A loop over an empty vector never starts, so no play logs its passes: the
    /// runs part at the instruction that would have built the loop, and the logs
    /// say nothing. "Logged" is read from the logs, not from the kind.
    @Test func `a loop that does not start on one case parts the runs with nothing logged`() throws {
        let program: [any Item] = [CodeItem([instruction(.intInc)]), Self.x, instruction(.vecIntIterate)]
        let parting = try #require(Self.parting(program, VecIntItem([]), VecIntItem([1, 2])))
        #expect(parting.instruction == .vecIntIterate && !parting.logged, "\(parting.kind): \(parting.detail)")
    }

    @Test func `a division that refuses on one case`() throws {
        let program: [any Item] = [IntItem(10), Self.x, instruction(.intQuot), IntItem(1), instruction(.intAdd)]
        let parting = try #require(Self.parting(program, IntItem(2), IntItem(0)))
        #expect(parting.kind == .refusal && parting.instruction == .intQuot && parting.step == 3)
        // The decision log says nothing, and the refusal log shows it: one run
        // recorded a refusal at that step and the other none.
        #expect(!parting.logged && parting.refused)
    }

    @Test func `a find that misses on one case`() throws {
        let program: [any Item] = [Self.x, CharItem("z"), instruction(.stringIndexOf)]
        let parting = try #require(Self.parting(program, StringItem("jazz"), StringItem("jam")))
        #expect(parting.kind == .miss && !parting.logged && parting.refused)
    }

    /// A logged choice is the explanation where there is one, and the refusal
    /// log is not consulted.
    @Test func `a parting the decision log shows is not counted as a refusal`() throws {
        let program: [any Item] = [Self.x, IntItem(5), instruction(.intGT), CodeItem([StringItem("big")]),
                                   CodeItem([IntItem(0)]), instruction(.codeIf)]
        let parting = try #require(Self.parting(program, IntItem(7), IntItem(3)))
        #expect(parting.logged && !parting.refused)
    }

    /// A loop that never starts raises no error, so neither record shows it.
    @Test func `a parting with no error is in neither record`() throws {
        let program: [any Item] = [CodeItem([instruction(.intInc)]), Self.x, instruction(.vecIntIterate)]
        let parting = try #require(Self.parting(program, VecIntItem([]), VecIntItem([1, 2])))
        #expect(!parting.logged && !parting.refused)
    }

    /// The partner is found by length, so the input's length says which.
    @Test func `a vector paired with another one, by its length`() throws {
        let program: [any Item] = [VecIntItem([1, 2]), VecIntItem([1, 2, 3]), Self.x, instruction(.vecIntAdd)]
        let found = try #require(Self.parting(program, VecIntItem([5, 5]), VecIntItem([5, 5, 5])))
        #expect(found.kind == .searchByData && found.instruction == .vecIntAdd)
        #expect(found.logged == Decision.selections.contains(.vecIntAdd))
        // No partner at all on one case: the same kind, as a miss.
        let missed = try #require(Self.parting(program, VecIntItem([5, 5]), VecIntItem([5])))
        #expect(missed.kind == .searchByData)
    }

    /// A map takes the topmost function that fits. Which functions are on the
    /// stack was settled earlier, by the conditional, so that is what parted the
    /// runs: the search comes second.
    @Test func `a search down the function stack comes after what filled it`() throws {
        let program: [any Item] = [Self.x, IntItem(5), instruction(.intGT), CodeItem([instruction(.intInc)]),
                                   CodeItem([instruction(.stringLength)]), instruction(.codeIf),
                                   VecIntItem([1, 2]), instruction(.vecIntMap)]
        let parting = try #require(Self.parting(program, IntItem(7), IntItem(3)))
        #expect(parting.kind == .conditional)
    }
}
