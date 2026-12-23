//
//  Binding Table Tests.swift
//  PlungeTests
//
//  `.binding` as a table: a collection bound under a vector of keys and read
//  back (`BindEach`, `FromBindings`, `FromKey`, `.bindingKeys`,
//  `.vecIntFromKeyDepths`), and three for one key (`.bindingDerefOr`,
//  `.bindingMoveKey`, `.bindingMemo`).
//

@testable import Plunge
import Testing

@Suite
struct BindingTableTests {

    static func run(_ program: [any Item], inputs: [PushInstruction: any Item] = [:]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(inputs: inputs, program: program)
        inty.run(stepLimit: 2_000)
        return inty
    }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { FunctionInstructionTests.errorKinds(inty) }

    static func bindings(_ inty: Interpreter) -> [String] { inty.stacks[.binding]!.map { $0.pretty() } }

    /// `"abc"` bound under 10, 20, 30.
    static let letters: [any Item] = [StringItem("abc"), VecIntItem([10, 20, 30]), instruction(.stringBindEach)]

    @Test func `all twenty-one are in the language`() {
        // 21 with `.bindingFlushKey` (2026-12-23); 20 before.
        #expect(Interpreter.bindingTableBehaviors.count == 21)
        for name in Interpreter.bindingTableBehaviors.keys { #expect(Interpreter.language[name] != nil) }
    }

    // MARK: - FlushKey

    @Test func `a flush removes every binding of one key and leaves the others`() {
        let inty = Self.run([VecIntItem([1, 2, 3, 4]), VecIntItem([7, 8, 7, 7]), instruction(.vecIntBindEach),
                             IntItem(7), instruction(.bindingFlushKey)])
        #expect(Self.bindings(inty) == ["«bind: 8 -> 2»"])
        #expect(stackString(inty, .int) == "[ 7 ]", "the key is left")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `flushing an unbound key does nothing, and is no refusal`() {
        let inty = Self.run(Self.letters + [IntItem(99), instruction(.bindingFlushKey)])
        #expect(Self.bindings(inty).count == 3 && inty.stacks[.error]!.isEmpty)
    }

    @Test func `a flush with no key starves`() {
        let inty = Self.run(Self.letters + [instruction(.bindingFlushKey)])
        #expect(Self.errorKinds(inty) == [.missingArgument])
        #expect(inty.stacks[.function]!.count == 1 && Self.bindings(inty).count == 3)
    }

    // MARK: - BindEach

    @Test func `each element is bound under its key, the last on top`() {
        let inty = Self.run(Self.letters)
        #expect(Self.bindings(inty) == ["«bind: 30 -> 'c'»", "«bind: 20 -> 'b'»", "«bind: 10 -> 'a'»"])
        #expect(inty.stacks[.string]!.isEmpty, "the collection is taken")
        #expect(stackString(inty, .vecInt) == "[ [10, 20, 30] ]", "the keys are left")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `there is one for each collection`() {
        let strings = Self.run([VecStringItem(["x", "y"]), VecIntItem([1, 2]), instruction(.vecStringBindEach)])
        #expect(Self.bindings(strings) == ["«bind: 2 -> \"y\"»", "«bind: 1 -> \"x\"»"])
        let doubles = Self.run([VecDoubleItem([1.5]), VecIntItem([7]), instruction(.vecDoubleBindEach)])
        #expect(Self.bindings(doubles) == ["«bind: 7 -> 1.5»"])
        let bools = Self.run([VecBoolItem([true, false]), VecIntItem([0, 1]), instruction(.vecBoolBindEach)])
        #expect(Self.bindings(bools) == ["«bind: 1 -> false»", "«bind: 0 -> true»"])
    }

    /// Both are vectors of ints: the keys are the top one, written last.
    @Test func `on vecInt the keys are the top vector and the values the one below`() {
        let inty = Self.run([VecIntItem([100, 200]), VecIntItem([5, 6]), instruction(.vecIntBindEach)])
        #expect(Self.bindings(inty) == ["«bind: 6 -> 200»", "«bind: 5 -> 100»"])
        #expect(stackString(inty, .vecInt) == "[ [5, 6] ]")
    }

    @Test func `the keys are the first vector of ints as long as the collection`() {
        let inty = Self.run([VecIntItem([1, 2, 3]), VecIntItem([9]), StringItem("abc"),
                             instruction(.stringBindEach)])
        #expect(Self.bindings(inty).first == "«bind: 3 -> 'c'»", "the [9] on top is passed over")
        #expect(stackString(inty, .vecInt) == "[ [9] [1, 2, 3] ]")

        let none = Self.run([VecIntItem([9]), StringItem("abc"), instruction(.stringBindEach)])
        #expect(Self.errorKinds(none) == [.notFound], "no keys of that length is a miss")
        #expect(none.stacks[.binding]!.isEmpty)
    }

    @Test func `a key that occurs twice keeps both values, the later one newest`() {
        let inty = Self.run([StringItem("ab"), VecIntItem([4, 4]), instruction(.stringBindEach),
                             IntItem(4), instruction(.bindingDeref)])
        #expect(stackString(inty, .char) == "[ 'b' ]")
        #expect(inty.stacks[.binding]!.count == 2)
    }

    @Test func `an empty collection binds nothing`() {
        let inty = Self.run([StringItem(""), VecIntItem([]), instruction(.stringBindEach)])
        #expect(inty.stacks[.binding]!.isEmpty && inty.stacks[.error]!.isEmpty)
    }

    /// The table the planning note asked for: a score's grade by a floor lookup.
    @Test func `a table of thresholds answers by a floor lookup`() {
        let table: [any Item] = [StringItem("DCBA"), VecIntItem([60, 70, 80, 90]), instruction(.stringBindEach)]
        let grade = Self.run(table + [IntItem(85), instruction(.bindingFloorKey), instruction(.bindingDeref)])
        #expect(stackString(grade, .char) == "[ 'B' ]")
        // Below the lowest threshold nothing is found. Until 2026-12-22 a score
        // under 10 found an input's key or none, by the number of inputs.
        let low = Self.run(table + [IntItem(3), instruction(.bindingFloorKey)], inputs: [.input(0): IntItem(3)])
        #expect(Self.errorKinds(low) == [.notFound])
    }

    // MARK: - FromBindings

    @Test func `the newest value under each key comes back as a collection`() {
        let inty = Self.run(Self.letters + [VecIntItem([30, 10, 30]), instruction(.stringFromBindings)])
        #expect(stackString(inty, .string) == #"[ "cac" ]"#)
        #expect(stackString(inty, .vecInt) == "[ [30, 10, 30] [10, 20, 30] ]", "the keys are left")
        #expect(inty.stacks[.binding]!.count == 3, "and so is the table")
    }

    @Test func `a substitution is a table and a gather from it`() {
        // 'a' is 97: each char's code is its key.
        let inty = Self.run([StringItem("xyz"), VecIntItem([97, 98, 99]), instruction(.stringBindEach),
                             instruction(.vecIntPop), VecIntItem([99, 97, 98, 97]), instruction(.stringFromBindings)])
        #expect(stackString(inty, .string) == #"[ "zxyx" ]"#)
    }

    @Test func `a key that holds none of the type refuses and names the key`() {
        let unbound = Self.run(Self.letters + [VecIntItem([10, 11]), instruction(.stringFromBindings)])
        #expect(Self.errorKinds(unbound) == [.notFound])
        #expect(((unbound.stacks[.error]!.first as? ErrorItem)?.value ?? "").contains("key 11"))
        #expect(unbound.stacks[.string]!.isEmpty)

        let wrongType = Self.run(Self.letters + [VecIntItem([10]), instruction(.vecIntFromBindings)])
        #expect(Self.errorKinds(wrongType) == [.notFound], "key 10 holds a char, not an int")
    }

    @Test func `the newest value of the type is found under one of another type`() {
        let inty = Self.run([IntItem(5), IntItem(1), instruction(.intRefAs), StringItem("s"), IntItem(1),
                             instruction(.stringRefAs), VecIntItem([1]), instruction(.vecIntFromBindings)])
        #expect(stackString(inty, .vecInt) == "[ [5] [1] ]")
    }

    @Test func `no keys give an empty collection`() {
        let inty = Self.run([VecIntItem([]), instruction(.vecDoubleFromBindings)])
        #expect((inty.stacks[.vecDouble]!.first as? VecDoubleItem)?.value == [])
    }

    // MARK: - FromKey, keys and depths

    /// Bind each word's length under... here, each number under its last digit.
    static let grouped: [any Item] = [VecIntItem([12, 25, 32, 45, 52]), VecIntItem([2, 5, 2, 5, 2]),
                                      instruction(.vecIntBindEach), instruction(.vecIntPop)]

    @Test func `everything under one key comes back oldest first`() {
        let inty = Self.run(Self.grouped + [IntItem(2), instruction(.vecIntFromKey)])
        #expect(stackString(inty, .vecInt) == "[ [12, 32, 52] ]")
        #expect(stackString(inty, .int) == "[ 2 ]", "the key is left")
        #expect(inty.stacks[.binding]!.count == 5)
    }

    @Test func `an unbound key gives an empty collection, and other types are skipped`() {
        let none = Self.run(Self.grouped + [IntItem(9), instruction(.vecIntFromKey)])
        #expect((none.stacks[.vecInt]!.first as? VecIntItem)?.value == [])
        #expect(none.stacks[.error]!.isEmpty)
        let mixed = Self.run(Self.grouped + [StringItem("s"), IntItem(2), instruction(.stringRefAs),
                                             IntItem(2), instruction(.vecIntFromKey), instruction(.vecStringFromKey)])
        #expect(stackString(mixed, .vecInt) == "[ [12, 32, 52] ]")
        #expect(stackString(mixed, .vecString) == #"[ ["s"] ]"#)
    }

    @Test func `the distinct keys come back ascending`() {
        let inty = Self.run(Self.grouped + [instruction(.bindingKeys)])
        #expect(stackString(inty, .vecInt) == "[ [2, 5] ]")
        let empty = Self.run([instruction(.bindingKeys)], inputs: [.input(0): IntItem(1)])
        #expect((empty.stacks[.vecInt]!.first as? VecIntItem)?.value == [], "an input is not a key")
        // A program's own variable has a negative key.
        let variable = Self.run(Self.grouped + [IntItem(7), instruction(.intRef), instruction(.bindingKeys)])
        #expect(stackString(variable, .vecInt) == "[ [-1, 2, 5] ]")
    }

    @Test func `a tally by key has its zeros`() {
        let inty = Self.run(Self.grouped + [VecIntItem([0, 2, 5, 2]), instruction(.vecIntFromKeyDepths)])
        #expect(stackString(inty, .vecInt) == "[ [0, 3, 2, 3] [0, 2, 5, 2] ]")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    // MARK: - One key

    @Test func `derefOr runs the bound value, or the default`() {
        let fallback = CodeItem([CharItem("?")])
        let bound = Self.run(Self.letters + [IntItem(20), fallback, instruction(.bindingDerefOr)])
        #expect(stackString(bound, .char) == "[ 'b' ]")
        #expect(stackString(bound, .int) == "[ 20 ]", "the key is left")
        #expect(bound.stacks[.code]!.isEmpty, "the default is taken")

        let unbound = Self.run(Self.letters + [IntItem(21), fallback, instruction(.bindingDerefOr)])
        #expect(stackString(unbound, .char) == "[ '?' ]")
        #expect(unbound.stacks[.error]!.isEmpty, "where .bindingDeref refuses")

        let code = Self.run([CodeItem([IntItem(2), IntItem(3), instruction(.intAdd)]), IntItem(8),
                             instruction(.codeRefAs), IntItem(8), fallback, instruction(.bindingDerefOr)])
        #expect(stackString(code, .int) == "[ 5 8 ]", "a bound code block runs")
    }

    @Test func `moving a key takes its newest binding to the top under the new key`() {
        let inty = Self.run(Self.letters + [IntItem(10), IntItem(25), instruction(.bindingMoveKey)])
        #expect(Self.bindings(inty) == ["«bind: 25 -> 'a'»", "«bind: 30 -> 'c'»", "«bind: 20 -> 'b'»"])
        #expect(inty.stacks[.int]!.isEmpty, "both keys are taken")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `a moved binding shadows the new key's older one, and leaves the old key's older ones`() {
        let program: [any Item] = [StringItem("ab"), VecIntItem([1, 1]), instruction(.stringBindEach),
                                   CharItem("z"), IntItem(2), instruction(.charRefAs),
                                   IntItem(1), IntItem(2), instruction(.bindingMoveKey)]
        let inty = Self.run(program)
        #expect(Self.bindings(inty) == ["«bind: 2 -> 'b'»", "«bind: 2 -> 'z'»", "«bind: 1 -> 'a'»"])
    }

    @Test func `moving an unbound key refuses and hands both keys back`() {
        let inty = Self.run(Self.letters + [IntItem(11), IntItem(25), instruction(.bindingMoveKey)])
        #expect(Self.errorKinds(inty) == [.notFound])
        #expect(stackString(inty, .int) == "[ 25 11 ]")
        #expect(inty.stacks[.binding]!.count == 3)
    }

    /// x times x, written `x .intDup .intMultiply`.
    static let square = FunctionItem(body: [instruction(.intDup), instruction(.intMultiply)],
                                     holes: [FunctionItem.Hole(stack: .int, positions: [0])], output: .int)

    @Test func `memo applies the function once and binds what it gave`() {
        let first = Self.run([Self.square, IntItem(7), instruction(.bindingMemo)])
        #expect(stackString(first, .int) == "[ 49 7 ]", "the value, above the key it left")
        #expect(Self.bindings(first) == ["«bind: 7 -> 49»"])
        #expect(first.stacks[.function]!.isEmpty, "the function is taken")
        #expect(first.stacks[.error]!.isEmpty)
    }

    @Test func `memo gives the bound value without applying the function`() {
        // Key 7 already holds 1, so the square is not worked out.
        let inty = Self.run([IntItem(1), IntItem(7), instruction(.intRefAs), Self.square, IntItem(7),
                             instruction(.bindingMemo)])
        #expect(stackString(inty, .int) == "[ 1 7 ]")
        #expect(inty.stacks[.binding]!.count == 1, "nothing new is bound")
        #expect(inty.stacks[.function]!.isEmpty, "the function is taken all the same")
    }

    /// Found by the crux fuzz on 2026-12-23. A pair holds any item but a pair, so
    /// a function that gives a binding has nothing the memo could bind.
    @Test func `memo passes over a function whose output is a binding`() {
        // x 5 .intRefAs: binds x under 5, and its output is the pair.
        let binds = FunctionItem(body: [IntItem(5), instruction(.intRefAs)],
                                 holes: [FunctionItem.Hole(stack: .int, positions: [0])], output: .binding)
        let alone = Self.run([binds, IntItem(7), instruction(.bindingMemo)])
        #expect(Self.errorKinds(alone) == [.notFound], "no function fits")
        #expect(alone.stacks[.binding]!.isEmpty, "and no pair of pairs is made")
        // With a function that does fit below it, that one is used.
        let both = Self.run([Self.square, binds, IntItem(7), instruction(.bindingMemo)])
        #expect(Self.bindings(both) == ["«bind: 7 -> 49»"])
        #expect(both.stacks[.function]!.count == 1, "the one that did not fit is left")
    }

    @Test func `moving a pair that holds a bare instruction keeps a history`() {
        let inty = Self.run([BindingItem(key: 1, bound: instruction(.intAdd)), IntItem(1), IntItem(2),
                             instruction(.bindingMoveKey)])
        #expect(Self.bindings(inty) == ["«bind: 2 -> .intAdd»"])
        #expect(!inty.stacks[.binding]!.first!.call.isEmpty, "observed, since no binder makes it")
    }

    @Test func `memo with no function of an int misses, and with none at all it waits`() {
        let ofAString = FunctionItem(body: [instruction(.stringLength)],
                                     holes: [FunctionItem.Hole(stack: .string, positions: [0])], output: .int)
        let missed = Self.run([ofAString, IntItem(7), instruction(.bindingMemo)])
        #expect(Self.errorKinds(missed) == [.notFound])
        let waiting = Self.run([IntItem(7), instruction(.bindingMemo)])
        #expect(Self.errorKinds(waiting) == [.missingArgument])
        #expect(stackString(waiting, .int) == "[ 7 ]")
    }
}
