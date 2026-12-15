//
//  ADF Tests.swift
//  PlungeTests
//
//  Automatically defined functions (2026-12-15): ten slots per run, empty at
//  every load. `.adfK` and `k .codeCall` run a slot "ready to run" (a code
//  block's contents, a function applied, a binding's value with its key, one
//  pass of an iterator kept advanced, any other value pushed); the stores take
//  the top item of their own stack; `k .codeLoad` hands a copy to `.code`.
//  Indices from `.int` are clamped. These tests pin each rule, the refusals,
//  and that a value a call made has a crux that replays without the slots.
//

@testable import Plunge
import Testing
import DequeModule

@Suite
struct ADFTests {

    func run(_ program: [any Item], stepLimit: Int? = nil) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        if let stepLimit { inty.config.stepLimit = stepLimit }
        inty.load(program: program)
        inty.run()
        return inty
    }

    func ints(_ inty: Interpreter) -> [Int] { inty.stacks[.int]!.compactMap { ($0 as? IntItem)?.value } }

    /// The errors, but those that make the functions: starving an instruction is
    /// how each is built.
    func errors(_ inty: Interpreter) -> [String] {
        inty.stacks[.error]!.compactMap { ($0 as? ErrorItem)?.value }.filter { !$0.contains("missing args") }
    }

    let adding = CodeItem([IntItem(3), IntItem(4), InstructionItem(.intAdd)])
    let doubling: [any Item] = [InstructionItem(.intMultiply), IntItem(2), InstructionItem(.functionFill)]

    // MARK: - code

    @Test func `a stored code block runs at each call, and stays`() throws {
        let inty = run([adding, IntItem(0), InstructionItem(.codeStore), InstructionItem(.adf0),
                        InstructionItem(.adf0)])
        #expect(ints(inty) == [7, 7])
        #expect(inty.adfs[0] is CodeItem, "the slot keeps what it held")
        #expect(inty.stacks[.code]!.isEmpty, "the store took the block")
    }

    @Test func `indices are clamped, never wrapped`() {
        let high = run([CodeItem([IntItem(5)]), IntItem(42), InstructionItem(.codeStore), InstructionItem(.adf9)])
        #expect(ints(high) == [5], "42 is the last slot")
        let low = run([CodeItem([IntItem(6)]), IntItem(-3), InstructionItem(.codeStore),
                       IntItem(-8), InstructionItem(.codeCall)])
        #expect(ints(low) == [6], "-3 and -8 are slot 0")
    }

    @Test func `an empty slot is refused`() {
        let inty = run([InstructionItem(.adf4), IntItem(2), InstructionItem(.codeCall)])
        #expect(errors(inty).filter { $0.contains("is empty") }.count == 2)
    }

    @Test func `a new load empties the slots`() {
        let inty = run([adding, IntItem(0), InstructionItem(.codeStore)])
        #expect(inty.adfs[0] != nil)
        inty.load(program: [InstructionItem(.adf0)])
        inty.run()
        #expect(errors(inty).contains { $0.contains("adf0 is empty") })
    }

    // MARK: - the other kinds

    @Test func `a stored function is applied, not pushed`() {
        let inty = run(doubling + [IntItem(0), InstructionItem(.functionStore), IntItem(21), InstructionItem(.adf0)])
        #expect(ints(inty) == [42])
        #expect(inty.stacks[.function]!.isEmpty)
    }

    @Test func `a stored binding runs its value, its key onto int`() {
        let inty = run([adding, IntItem(70), InstructionItem(.codeRefAs), IntItem(1),
                        InstructionItem(.bindingStore), InstructionItem(.adf1)])
        #expect(ints(inty) == [7, 70], "the key first, then what the value made")
        #expect(inty.stacks[.binding]!.allSatisfy { ($0 as? BindingItem)?.key != 70 }, "the store took the pair")
    }

    @Test func `a stored iterator is a generator`() throws {
        let inty = run(doubling + [IntItem(1), InstructionItem(.iteratorUnfolding), IntItem(2),
                                   InstructionItem(.iteratorStore),
                                   InstructionItem(.adf2), InstructionItem(.adf2), InstructionItem(.adf2)])
        #expect(ints(inty) == [4, 2, 1])
        let kept = try #require(inty.adfs[2] as? IteratorItem)
        #expect(kept.value == 3)
        #expect(inty.stacks[.iterator]!.isEmpty)
    }

    @Test func `a finished walk empties its slot`() {
        let walk: [any Item] = [VecIntItem([7, 8]), CodeItem([]), IntItem(0), IntItem(0), BoolItem(true),
                                InstructionItem(.iteratorFromVecInt), IntItem(3), InstructionItem(.iteratorStore)]
        let inty = run(walk + [InstructionItem(.adf3), InstructionItem(.adf3), InstructionItem(.adf3)])
        #expect(ints(inty) == [8, 7])
        #expect(inty.adfs[3] == nil)
        #expect(errors(inty).contains { $0.contains("adf3 is empty") })
    }

    @Test func `a binding holding an iterator advances in its slot`() throws {
        let inty = run(doubling + [IntItem(1), InstructionItem(.iteratorUnfolding), IntItem(80),
                                   InstructionItem(.iteratorRefAs), IntItem(5), InstructionItem(.bindingStore),
                                   InstructionItem(.adf5), InstructionItem(.adf5)])
        #expect(ints(inty) == [2, 80, 1, 80])
        let pair = try #require(inty.adfs[5] as? BindingItem)
        #expect((pair.bound as? IteratorItem)?.value == 2)
    }

    // MARK: - loading

    @Test func `load hands a copy to code, and leaves the slot`() {
        let inty = run([adding, IntItem(0), InstructionItem(.codeStore), IntItem(0), InstructionItem(.codeLoad)])
        #expect(stackString(inty, .code) == "[ ( 3 4 .intAdd ) ]")
        #expect(inty.adfs[0] != nil)
    }

    @Test func `a loaded function is quoted, and runs back onto function`() {
        let inty = run(doubling + [IntItem(0), InstructionItem(.functionStore), IntItem(0),
                                   InstructionItem(.codeLoad), InstructionItem(.codeDo)])
        #expect(inty.stacks[.function]!.count == 1)
        #expect(inty.stacks[.int]!.isEmpty)
    }

    @Test func `loading an empty slot is refused, handing the index back`() {
        let inty = run([IntItem(6), InstructionItem(.codeLoad)])
        #expect(ints(inty) == [6])
        #expect(errors(inty).contains { $0.contains("adf6 is empty") })
    }

    // MARK: - recursion and provenance

    @Test func `a slot that calls itself runs until the steps run out`() {
        let inty = run([CodeItem([IntItem(1), InstructionItem(.adf0)]), IntItem(0), InstructionItem(.codeStore),
                        InstructionItem(.adf0)], stepLimit: 300)
        #expect(inty.counter >= 300)
        #expect(ints(inty).count > 50)
    }

    @Test func `a value a call made replays without the slots`() throws {
        let inty = run(doubling + [IntItem(0), InstructionItem(.functionStore), IntItem(21), InstructionItem(.adf0),
                                   adding, IntItem(1), InstructionItem(.codeStore), InstructionItem(.adf1)])
        for item in inty.stacks[.int]! {
            let replay = run(item.crux())
            #expect(replay.stacks[.int]!.first?.isEqual(to: item) == true, "\(CodeItem(item.crux()).pretty())")
        }
    }
}
