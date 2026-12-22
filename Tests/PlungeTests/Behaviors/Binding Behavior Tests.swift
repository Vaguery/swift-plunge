//
//  Binding Behavior Tests.swift
//  PlungeTests
//
//  The `.binding` stack: keyed bindings, empty at load, fresh keys counting
//  down from −1, binders that read and leave, scoped `with` blocks, and lookups
//  that read their key; plus `xDeleteAtDepth`, the generated deletion at a depth.
//
//  Until 2026-12-22 a load bound key i to input i and fresh keys counted up
//  from 10. The maintainer ruled the inputs off `.binding`. The tests here that
//  shadowed an input's pair now shadow a pair the program wrote (`table`, a
//  literal pair for each), and check what they checked. The first test held the
//  old rule and now holds the new one.
//

@testable import Plunge
import Testing

@Suite
struct BindingBehaviorTests {

    static func run(_ program: [any Item], inputs: [PushInstruction: any Item] = [:]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(inputs: inputs, program: program)
        inty.run(stepLimit: 1_000)
        return inty
    }

    /// The first fresh key, −1. The next is one less.
    static let fresh = Interpreter.firstFreshKey

    /// `item` re-run from its crux against the same inputs comes back on top of
    /// `stack`, the same value.
    static func replays(_ item: any Item, on stack: PushStack,
                        inputs: [PushInstruction: any Item] = [:]) -> Bool {
        let redo = Interpreter()
        redo.load(inputs: inputs, program: item.crux())
        redo.run(stepLimit: 10_000)
        return redo.stacks[stack]!.first?.pretty() == item.pretty()
    }

    @Test func `no input is bound at load, and an input is read by number with inputNth`() {
        let inputs: [PushInstruction: any Item] = [.input(0): IntItem(5), .input(2): StringItem("x")]
        let inty = Self.run([], inputs: inputs)
        #expect(inty.stacks[.binding]!.isEmpty)

        let miss = Self.run([IntItem(2), instruction(.bindingDeref)], inputs: inputs)
        #expect(miss.stacks[.string]!.isEmpty, "key 2 is not input 2")
        #expect((miss.stacks[.error]!.first as? ErrorItem)?.kind == .notFound)

        let read = Self.run([IntItem(2), instruction(.inputNth)], inputs: inputs)
        #expect(stackString(read, .string) == "[ \"x\" ]")
    }

    /// Only a pair written as a literal can hold a bare instruction (no binder
    /// makes one; until 2026-12-22 an input's pair could). It unpacks onto
    /// `.code` as a one-instruction code block. (Found by the crux fuzz,
    /// 2026-11-19: `.code` used to refuse the bare instruction while the key's
    /// crux still cleared a code block from `.code`.)
    @Test func `unpacking a pair that holds a bare instruction gives a one-instruction code block`() {
        let inty = Self.run([BindingItem(key: 0, bound: instruction(.intAdd)), instruction(.bindingUnpack)])
        #expect(stackString(inty, .code) == "[ ( .intAdd ) ]")
        #expect(stackString(inty, .int) == "[ 0 ]")
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(Self.replays(inty.stacks[.code]!.first!, on: .code))
        #expect(Self.replays(inty.stacks[.int]!.first!, on: .int))
    }

    @Test func `a binder reads its item, binds a copy to a fresh key, and pushes the key`() {
        let inty = Self.run([IntItem(7), instruction(.intRef)])
        #expect(stackString(inty, .int) == "[ \(Self.fresh) 7 ]")
        #expect(inty.stacks[.binding]!.first!.pretty() == "«bind: \(Self.fresh) -> 7»")
        #expect(Self.replays(inty.stacks[.binding]!.first!, on: .binding))

        let two = Self.run([StringItem("a"), instruction(.stringRef), instruction(.stringRef)])
        #expect(stackString(two, .int) == "[ \(Self.fresh - 1) \(Self.fresh) ]", "each key is new")
    }

    @Test func `rekeying assigns, shadowing the older binding without losing it`() {
        let table: [any Item] = [BindingItem(key: 3, bound: IntItem(99))]
        let inty = Self.run(table + [IntItem(7), instruction(.intRef), instruction(.intPop), instruction(.intPop),
                                     IntItem(3), instruction(.bindingRekey), IntItem(3), instruction(.bindingDeref)])
        #expect(stackString(inty, .int) == "[ 7 3 ]", "the variable says 7")
        #expect(inty.stacks[.binding]!.map { $0.pretty() } == ["«bind: 3 -> 7»", "«bind: 3 -> 99»"],
                "the 99 is still bound, below")
        #expect(Self.replays(inty.stacks[.binding]!.first!, on: .binding))
    }

    @Test func `older bindings are reached from a depth, and come back after a pop`() {
        let table: [any Item] = [BindingItem(key: 3, bound: IntItem(99))]
        let shadow: [any Item] = [IntItem(7), instruction(.intRef), instruction(.intPop), instruction(.intPop),
                                  IntItem(3), instruction(.bindingRekey)]
        let depth = Self.run(table + shadow + [IntItem(3), instruction(.bindingKeyDepth)])
        #expect(stackString(depth, .int) == "[ 0 3 ]")

        let below = Self.run(table + shadow + [IntItem(3), IntItem(1), instruction(.bindingDerefFrom)])
        #expect(stackString(below, .int) == "[ 99 3 ]", "the shadowed binding, from depth 1")

        let unbound = Self.run(table + shadow
                               + [IntItem(3), instruction(.bindingPopKey), instruction(.bindingDeref)])
        #expect(stackString(unbound, .int) == "[ 99 3 ]")
        #expect(unbound.stacks[.binding]!.count == 1)
    }

    @Test func `a bound block runs when dereferenced, and is data when delivered`() {
        let add = CodeItem([IntItem(2), IntItem(3), instruction(.intAdd)])
        let run = Self.run([add, instruction(.codeRef), instruction(.bindingDeref)])
        #expect(stackString(run, .int) == "[ 5 \(Self.fresh) ]")

        let data = Self.run([add, instruction(.codeRef), instruction(.codePop), instruction(.bindingDerefToCode)])
        #expect(data.stacks[.code]!.first!.pretty() == "( 2 3 .intAdd )")

        let quoted = Self.run([DoubleItem(1.5), instruction(.doubleRef), instruction(.bindingDerefToCode)])
        #expect(quoted.stacks[.code]!.first!.pretty() == "( 1.5 )")
        #expect(Self.replays(quoted.stacks[.code]!.first!, on: .code))
    }

    @Test func `with binds for the length of a body, then pops the binding`() {
        let body = CodeItem([instruction(.bindingDerefToCode)])
        let inty = Self.run([IntItem(5), body, instruction(.intWith)])
        #expect(inty.stacks[.code]!.first!.pretty() == "( 5 )", "the body saw the binding")
        #expect(inty.stacks[.binding]!.isEmpty, "and it is gone after")
        #expect(stackString(inty, .int) == "[ \(Self.fresh) 5 ]", "the item read, and its key")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `a miss refuses and consumes nothing`() {
        let inty = Self.run([IntItem(42), instruction(.bindingDeref)])
        #expect(stackString(inty, .int) == "[ 42 ]")
        #expect((inty.stacks[.error]!.first as? ErrorItem)?.kind == .notFound, "a miss, not starvation")

        let below = Self.run([IntItem(7), instruction(.intRef), instruction(.intPop), IntItem(Self.fresh), IntItem(1),
                              instruction(.bindingDerefFrom)])
        #expect(stackString(below, .int) == "[ 1 \(Self.fresh) 7 ]", "the depth is handed back")

        let unbind = Self.run([IntItem(3), instruction(.bindingPopKey)])
        #expect(stackString(unbind, .int) == "[ 3 ]")
        #expect(unbind.stacks[.error]!.count == 1)
    }

    @Test func `pairs to and from code`() {
        let inty = Self.run([StringItem("v"), instruction(.stringRef), instruction(.bindingQuote)])
        #expect(inty.stacks[.code]!.first!.pretty() == "( \(Self.fresh) \"v\" )")
        #expect(Self.replays(inty.stacks[.code]!.first!, on: .code))

        let back = Self.run([CodeItem([IntItem(4), StringItem("w")]), instruction(.bindingFromCode)])
        #expect(back.stacks[.binding]!.first!.pretty() == "«bind: 4 -> \"w\"»")

        let wrong = Self.run([CodeItem([StringItem("w"), IntItem(4)]), instruction(.bindingFromCode)])
        #expect(wrong.stacks[.binding]!.isEmpty && wrong.stacks[.error]!.count == 1)

        let literal = Self.run([BindingItem(key: 8, bound: CharItem("c"))])
        #expect(literal.stacks[.binding]!.first!.pretty() == "«bind: 8 -> 'c'»", "a literal pair lands on .binding")
    }

    @Test func `keys found by distance, from below, and by value`() {
        let table: [any Item] = [BindingItem(key: 2, bound: IntItem(20)),
                                 BindingItem(key: 6, bound: StringItem("s"))]
        let nearest = Self.run(table + [IntItem(5), instruction(.bindingNearestKey)])
        #expect(stackString(nearest, .int) == "[ 6 5 ]")
        let floor = Self.run(table + [IntItem(5), instruction(.bindingFloorKey)])
        #expect(stackString(floor, .int) == "[ 2 5 ]")
        let none = Self.run(table + [IntItem(1), instruction(.bindingFloorKey)])
        #expect(stackString(none, .int) == "[ 1 ]")
        #expect(none.stacks[.error]!.count == 1)

        let byValue = Self.run(table + [StringItem("s"), instruction(.stringQuote), instruction(.bindingKeyOf)])
        #expect(stackString(byValue, .int) == "[ 6 ]")
    }

    @Test func `assignment binds a value to a given key, taking both`() {
        let table: [any Item] = [BindingItem(key: 3, bound: IntItem(99))]
        let int = Self.run(table + [IntItem(7), IntItem(3), instruction(.intRefAs)])
        #expect(stackString(int, .int) == "[ ]", "the value below, the key on top; both taken")
        #expect(int.stacks[.binding]!.first!.pretty() == "«bind: 3 -> 7»", "shadowing the 99 bound to 3")
        #expect(Self.replays(int.stacks[.binding]!.first!, on: .binding))

        let string = Self.run([StringItem("x"), IntItem(-2), instruction(.stringRefAs)])
        #expect(string.stacks[.binding]!.first!.pretty() == "«bind: -2 -> \"x\"»")
        #expect(Self.replays(string.stacks[.binding]!.first!, on: .binding))
    }

    @Test func `unpacking puts the value on its stack and the key above it, and assignment undoes it`() {
        let pair: [any Item] = [IntItem(7), IntItem(3), instruction(.intRefAs)]
        let int = Self.run(pair + [instruction(.bindingUnpack)])
        #expect(stackString(int, .int) == "[ 3 7 ]")
        #expect(int.stacks[.binding]!.isEmpty)
        #expect(Self.replays(int.stacks[.int]![0], on: .int), "the key, with the value cleared from under it")
        #expect(Self.replays(int.stacks[.int]![1], on: .int), "the value, as it was bound")

        let round = Self.run(pair + [instruction(.bindingUnpack), instruction(.intRefAs)])
        #expect(round.stacks[.binding]!.map { $0.pretty() } == ["«bind: 3 -> 7»"])

        let block = Self.run([CodeItem([IntItem(1), instruction(.intAdd)]), instruction(.codeRef), instruction(.intPop),
                              instruction(.codePop), instruction(.bindingUnpack)])
        #expect(block.stacks[.code]!.first!.pretty() == "( 1 .intAdd )", "a block lands as data, not run")
        #expect(stackString(block, .int) == "[ \(Self.fresh) ]")
        #expect(Self.replays(block.stacks[.int]![0], on: .int))
    }

    @Test func `do pops a binding and runs its value`() {
        let table: [any Item] = [BindingItem(key: 3, bound: IntItem(99))]
        let shadow: [any Item] = [IntItem(7), IntItem(3), instruction(.intRefAs)]
        let int = Self.run(table + shadow + [IntItem(3), instruction(.bindingDo)])
        #expect(stackString(int, .int) == "[ 7 3 ]", "the value, above the key it left")
        #expect(int.stacks[.binding]!.map { $0.pretty() } == ["«bind: 3 -> 99»"], "the older binding shows again")
        #expect(int.stacks[.error]!.isEmpty, "an int value never stands in for the key")

        let add = CodeItem([IntItem(2), IntItem(3), instruction(.intAdd)])
        let block = Self.run([add, instruction(.codeRef), instruction(.codePop), instruction(.bindingDo)])
        #expect(stackString(block, .int) == "[ 5 \(Self.fresh) ]", "a block runs")
        #expect(block.stacks[.binding]!.isEmpty)

        let miss = Self.run([IntItem(4), instruction(.bindingDo)])
        #expect(stackString(miss, .int) == "[ 4 ]")
        #expect(miss.stacks[.error]!.count == 1)
    }

    @Test func `whether a key is bound, and how many times, without refusing`() {
        let table: [any Item] = [BindingItem(key: 3, bound: IntItem(99))]
        let twice: [any Item] = [IntItem(7), IntItem(3), instruction(.intRefAs)]
        let count = Self.run(table + twice + [IntItem(3), instruction(.bindingOccurrencesOfKey)])
        #expect(stackString(count, .int) == "[ 2 3 ]")
        let bound = Self.run(table + [IntItem(3), instruction(.bindingContainsKey)])
        #expect(stackString(bound, .bool) == "[ true ]")
        #expect(stackString(bound, .int) == "[ 3 ]")

        let unbound = Self.run([IntItem(5), instruction(.bindingContainsKey), instruction(.bindingOccurrencesOfKey)])
        #expect(stackString(unbound, .bool) == "[ false ]")
        #expect(stackString(unbound, .int) == "[ 0 5 ]")
        #expect(unbound.stacks[.error]!.isEmpty)
    }

    @Test func `keys found from above`() {
        let table: [any Item] = [BindingItem(key: 2, bound: IntItem(20)),
                                 BindingItem(key: 6, bound: StringItem("s"))]
        let ceiling = Self.run(table + [IntItem(3), instruction(.bindingCeilingKey)])
        #expect(stackString(ceiling, .int) == "[ 6 3 ]")
        let exact = Self.run(table + [IntItem(2), instruction(.bindingCeilingKey)])
        #expect(stackString(exact, .int) == "[ 2 2 ]")
        let none = Self.run(table + [IntItem(7), instruction(.bindingCeilingKey)])
        #expect(stackString(none, .int) == "[ 7 ]")
        #expect(none.stacks[.error]!.count == 1)
    }

    @Test func `fresh keys are a deterministic gensym, reset at every load`() {
        let inty = Self.run([instruction(.bindingFreshKey), instruction(.bindingFreshKey)])
        #expect(stackString(inty, .int) == "[ \(Self.fresh - 1) \(Self.fresh) ]")
        inty.load(program: [instruction(.bindingFreshKey)])
        inty.run(stepLimit: 10)
        #expect(stackString(inty, .int) == "[ \(Self.fresh) ]")
    }

    @Test func `deletion at a depth, the depth clamped`() {
        let middle = Self.run([IntItem(1), IntItem(2), IntItem(3), IntItem(1), instruction(.intDeleteAtDepth)])
        #expect(stackString(middle, .int) == "[ 3 1 ]")
        let deep = Self.run([StringItem("a"), StringItem("b"), IntItem(99), instruction(.stringDeleteAtDepth)])
        #expect(stackString(deep, .string) == "[ \"b\" ]", "past the bottom deletes the bottom")
        let negative = Self.run([CharItem("a"), CharItem("b"), IntItem(-4), instruction(.charDeleteAtDepth)])
        #expect(stackString(negative, .char) == "[ 'a' ]", "below zero deletes the top")
    }
}
