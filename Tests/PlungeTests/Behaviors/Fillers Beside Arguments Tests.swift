//
//  Fillers Beside Arguments Tests.swift
//  PlungeTests
//
//  An instruction's arguments are out of play while it works, whether it takes
//  them or reads them and leaves them (the maintainer's ruling, 2026-12-30, on
//  #155). So a hole that is filled from the run is filled from beside the
//  arguments: a query that leaves its collection does not fill a hole of the
//  collection's type with the collection, and `.bindingMemo` does not fill a
//  second int hole with its own key.
//

@testable import Plunge
import Testing

@Suite
struct FillersBesideArgumentsTests {

    static func run(_ program: [any Item]) -> Interpreter { PredicateBehaviorTests.run(program) }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { PredicateBehaviorTests.errorKinds(inty) }

    /// One instruction as a function, each argument a hole in written order:
    /// `.vecIntContains` is «fn (vecInt, int) -> bool: $0 $1 .vecIntContains».
    static func bare(_ name: PushInstruction) -> FunctionItem { FunctionItem(bare: InstructionItem(name)) }

    /// Whether the crux of the one item on `stack` is a fixed point: run alone it
    /// leaves an equal item, and that item's crux is the same crux.
    static func cruxIsFixed(_ inty: Interpreter, _ stack: PushStack) -> Bool {
        guard let item = inty.stacks[stack]!.first else { return false }
        let crux = item.crux()
        let again = run(crux)
        guard again.stacks[stack]!.count == 1, let replayed = again.stacks[stack]!.first else { return false }
        return replayed.isEqual(to: item) && CodeItem(replayed.crux()).pretty() == CodeItem(crux).pretty()
    }

    // MARK: - The view a body gets

    @Test func `the context sets aside what an instruction read and left, wherever taking left it`() throws {
        // An instruction that takes the top int and reads the next one: claims at
        // depths 0 and 1, and once the first is taken the one read is on top.
        let ints = Self.run([IntItem(1), IntItem(2), IntItem(3), IntItem(4)])
        let planner = Planner(for: ints)
        guard case .ready(_, let claims) = planner.plan([.takes(.int), .reads(.int)]) else {
            Issue.record("the plan is not ready")
            return
        }
        planner.commit(claims)
        let context = ReadContext(ints, after: claims)
        #expect(context.items(of: .int).map { $0.pretty() } == ["3", "2", "1"], "the stack as it stands")
        #expect(context.itemsBesideArguments(of: .int).map { $0.pretty() } == ["2", "1"], "without the 3 it read")
        #expect(context.itemsBesideArguments(of: .double).isEmpty)

        // A pair of reads, the second sieved from deeper: both are set aside.
        let vectors = Self.run([VecIntItem([3, 4]), VecIntItem([7]), VecIntItem([1, 2])])
        let pairing = Planner(for: vectors)
        let sameLength: @Sendable (any Item, [any Item]) -> Bool = { Behavior.sameLength($0, $1[0]) }
        guard case .ready(_, let pair) = pairing.plan([.reads(.vecInt), .readsFirst(.vecInt, matching: sameLength)])
        else {
            Issue.record("the plan is not ready")
            return
        }
        pairing.commit(pair)
        #expect(ReadContext(vectors, after: pair).itemsBesideArguments(of: .vecInt).map { $0.pretty() } == ["[7]"])

        // With nothing read, the two views are the same.
        #expect(ReadContext(vectors).itemsBesideArguments(of: .vecInt).count == 3)
    }

    // MARK: - Collection queries that take a function

    @Test func `a search fills a hole of its collection's type from below the collection`() {
        // How many elements of [2, 3, 2] does [1, 2] contain? The vector hole is
        // filled with [1, 2], the vector below the collection. Until 2026-12-30 it
        // was filled with the collection itself, and the answer was 3.
        let inty = Self.run([Self.bare(.vecIntContains), VecIntItem([1, 2]), VecIntItem([2, 3, 2]),
                             instruction(.vecIntOccurrencesWhere)])
        #expect(stackString(inty, .int) == "[ 2 ]")
        #expect(stackString(inty, .vecInt) == "[ [2, 3, 2] [1, 2] ]", "the collection and the filler are both left")
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(Self.cruxIsFixed(inty, .int))
    }

    @Test func `a collection alone is not its own filler: the search refuses and leaves it`() {
        let inty = Self.run([Self.bare(.vecIntContains), VecIntItem([2, 3, 2]), instruction(.vecIntOccurrencesWhere)])
        #expect(Self.errorKinds(inty) == [.notFound], "filler runs short")
        #expect(stackString(inty, .vecInt) == "[ [2, 3, 2] ]")
        #expect(inty.stacks[.int]!.isEmpty)
    }

    @Test func `a program that wants the collection in the hole duplicates it`() {
        let inty = Self.run([Self.bare(.vecIntContains), VecIntItem([2, 3, 2]), instruction(.vecIntDup),
                             instruction(.vecIntOccurrencesWhere)])
        #expect(stackString(inty, .int) == "[ 3 ]", "every element is in the copy")
        #expect(Self.cruxIsFixed(inty, .int))
    }

    @Test func `least and greatest by a key read the key's other vector from below the collection`() {
        // The key of an element is how often it occurs in [1, 1, 2, 3, 3, 3]: 3
        // three times, 1 twice, 2 once. Filled with the collection itself, every
        // key would be 1 and both answers the first element, 3.
        let counts: [any Item] = [Self.bare(.vecIntOccurrencesOf), VecIntItem([1, 1, 2, 3, 3, 3]),
                                  VecIntItem([3, 1, 2])]
        let least = Self.run(counts + [instruction(.vecIntMinBy)])
        #expect(stackString(least, .int) == "[ 2 ]")
        #expect(Self.cruxIsFixed(least, .int))
        let greatest = Self.run(counts + [instruction(.vecIntMaxBy)])
        #expect(stackString(greatest, .int) == "[ 3 ]")
        #expect(Self.cruxIsFixed(greatest, .int))
    }

    @Test func `the program of issue 155 leaves a crux that is a fixed point, each vector pushed once`() throws {
        // The composed function has two vecBool holes and a bool hole. The bool
        // hole takes each element of the top vector; the other two are filled from
        // the two vectors below it. Until 2026-12-30 they were filled with
        // [true, true] and the collection, the record pushed the collection twice,
        // and the replayed crux filled both holes with it.
        let inty = Self.run([
            VecBoolItem([false]), VecBoolItem([true, true]), VecBoolItem([true, false, true]),
            Self.bare(.boolNotPandQ), Self.bare(.vecBoolIsSubsetBag),
            instruction(.functionCompose), instruction(.vecBoolMinBy)
        ])
        #expect(inty.stacks[.vecBool]!.count == 3, "all three vectors are left")
        let result = try #require(inty.stacks[.bool]!.first)
        let pushed = result.crux().compactMap { ($0 as? VecBoolItem)?.value }
        #expect(pushed == [[false], [true, true], [true, false, true]],
                "the fillers, deepest first, then the collection")
        #expect(Self.cruxIsFixed(inty, .bool))
    }

    // MARK: - The memo

    @Test func `a memo fills a second int hole from below its key, not with the key`() {
        // `k f .bindingMemo` with f a bare subtraction: k in the first hole, and the
        // int below k in the second: 7 − 10. Until 2026-12-30, 7 − 7.
        let inty = Self.run([Self.bare(.intSubtract), IntItem(10), IntItem(7), instruction(.bindingMemo)])
        #expect(stackString(inty, .int) == "[ -3 7 10 ]", "the result, on the key and the filler it left")
        #expect(inty.stacks[.binding]!.map { $0.pretty() } == ["«bind: 7 -> -3»"])
        #expect(inty.stacks[.error]!.isEmpty)

        let alone = Self.run([Self.bare(.intSubtract), IntItem(7), instruction(.bindingMemo)])
        #expect(Self.errorKinds(alone) == [.notFound], "the key alone is no filler")
        #expect(stackString(alone, .int) == "[ 7 ]")
        #expect(alone.stacks[.binding]!.isEmpty)
    }

    // MARK: - Two arguments on one stack are two items

    @Test func `a comparison of two vectors never compares a vector with itself`() {
        // Both vectors are arguments, and the planner gives no item to two of them.
        let alone = Self.run([VecIntItem([1, 2]), instruction(.vecIntGTEEach)])
        #expect(alone.stacks[.vecBool]!.isEmpty)
        #expect(Self.errorKinds(alone) == [.missingArgument], "one vector is not a pair")

        let pair = Self.run([VecIntItem([1, 5]), VecIntItem([2, 2]), instruction(.vecIntGTEEach)])
        #expect(stackString(pair, .vecBool) == "[ [false, true] ]", "a[i] ≥ b[i], b the top vector")
        #expect(stackString(pair, .vecInt) == "[ [2, 2] [1, 5] ]", "both are left")

        let unmatched = Self.run([VecIntItem([1, 5, 9]), VecIntItem([2, 2]), instruction(.vecIntGTEEach)])
        #expect(unmatched.stacks[.vecBool]!.isEmpty)
        #expect(Self.errorKinds(unmatched) == [.notFound], "no partner of its length, and it is not its own")

        let whole = Self.run([VecIntItem([1, 2]), instruction(.vecIntGTE)])
        #expect(whole.stacks[.bool]!.isEmpty)
        #expect(Self.errorKinds(whole) == [.missingArgument])
    }
}
