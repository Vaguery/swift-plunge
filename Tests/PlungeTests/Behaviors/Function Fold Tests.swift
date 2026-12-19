//
//  Function Fold Tests.swift
//  PlungeTests
//
//  The seeded fold, `seed v .vecXFold` (#76): a fold from a given value, whose
//  running value may be of another type than the elements.
//

@testable import Plunge
import Testing

@Suite
struct FunctionFoldTests {

    static func run(_ program: [any Item], recording: Bool = true) -> Interpreter {
        FunctionInstructionTests.run(program, recording: recording)
    }

    static func derived(_ items: any Item...) -> [any Item] { [CodeItem(items), instruction(.codePushAllFunctions)] }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { FunctionInstructionTests.errorKinds(inty) }

    static func replays(_ inty: Interpreter, _ stack: PushStack) -> Bool {
        FunctionInstructionTests.replays(inty, stack)
    }

    /// `(char, int) -> int`: the char's code added to the running int.
    static let addCode: [any Item] = derived(instruction(.intFromChar), instruction(.intAdd))

    // MARK: - A running value of another type

    @Test func `a fold of chars can give an int`() {
        let inty = Self.run(Self.addCode + [IntItem(0), StringItem("abc"), instruction(.stringFold)])
        #expect(stackString(inty, .int) == "[ 294 ]", "97 + 98 + 99")
        #expect(stackString(inty, .string) == "[ ]", "the string is taken")
        #expect(Self.replays(inty, .int))

        let seeded = Self.run(Self.addCode + [IntItem(1_000), StringItem("abc"), instruction(.stringFold)])
        #expect(stackString(seeded, .int) == "[ 1294 ]", "it starts from the seed")
    }

    @Test func `a fold of chars can give a vector`() {
        // (char, vecInt) -> vecInt: the char's code appended.
        let collect = Self.derived(instruction(.intFromChar), instruction(.vecIntConj))
        let inty = Self.run(collect + [VecIntItem([7]), StringItem("ab"), instruction(.stringFold)])
        #expect(stackString(inty, .vecInt) == "[ [7, 97, 98] ]")
        #expect(Self.replays(inty, .vecInt))
    }

    /// The two holes are filled in the order the function has them, whichever
    /// comes first: here the running int's hole is made before the string's.
    @Test func `the running value's hole can come before the element's`() throws {
        // (int, string) -> int: twice the running value, plus the string's length.
        let step = Self.derived(IntItem(2), instruction(.intMultiply), instruction(.stringLength),
                                instruction(.intAdd))
        let inty = Self.run(step + [IntItem(1), VecStringItem(["ab", "c"]), instruction(.vecStringFold)])
        let function = try #require(Self.run(step).stacks[.function]!.first as? FunctionItem)
        #expect(function.holes.map(\.stack) == [.int, .string])
        #expect(stackString(inty, .int) == "[ 9 ]", "(1 × 2 + 2) × 2 + 1")
        #expect(Self.replays(inty, .int))
    }

    // MARK: - A running value of the elements' type

    @Test func `of one type, the first hole is the running value`() {
        // A bare .intSubtract is a − b: the running value minus the element.
        let inty = Self.run([instruction(.intSubtract), IntItem(100), VecIntItem([1, 2, 3]), instruction(.vecIntFold)])
        #expect(stackString(inty, .int) == "[ 94 ]", "((100 − 1) − 2) − 3")
        #expect(Self.replays(inty, .int))
    }

    /// With the first element as the seed and the rest as the collection, a fold
    /// is the reduce it generalizes.
    @Test(arguments: [[5], [3, 9, 2], [1, 2, 3, 4, 5, 6]])
    func `a fold seeded with the first element is reduce`(_ values: [Int]) {
        let function: [any Item] = [instruction(.intSubtract)]
        let fold = Self.run(function + [IntItem(values[0]), VecIntItem(Array(values.dropFirst())),
                                        instruction(.vecIntFold)])
        let reduce = Self.run(function + [VecIntItem(values), instruction(.vecIntReduce)])
        #expect(stackString(fold, .int) == stackString(reduce, .int))
    }

    /// The seed and the collection can share a stack: written `seed v`, the
    /// collection is the top one.
    @Test func `a seed on the collection's own stack is the one below`() {
        let inty = Self.run([instruction(.vecIntConj), VecIntItem([0]), VecIntItem([4, 5]), instruction(.vecIntFold)])
        #expect(stackString(inty, .vecInt) == "[ [0, 4, 5] ]")
        #expect(Self.replays(inty, .vecInt))
    }

    @Test func `every vector folds, as a string does above`() {
        let bools = Self.run([instruction(.boolAnd), BoolItem(true), VecBoolItem([true, false, true]),
                              instruction(.vecBoolFold)])
        #expect(stackString(bools, .bool) == "[ false ]")
        #expect(Self.replays(bools, .bool))

        let doubles = Self.run([instruction(.doubleAdd), DoubleItem(0.5), VecDoubleItem([1, 2]),
                                instruction(.vecDoubleFold)])
        #expect(stackString(doubles, .double) == "[ 3.5 ]")
        #expect(Self.replays(doubles, .double))

        let strings = Self.run([instruction(.stringConcat), StringItem(">"), VecStringItem(["a", "b"]),
                                instruction(.vecStringFold)])
        #expect(stackString(strings, .string) == "[ \">ab\" ]")
        #expect(Self.replays(strings, .string))
    }

    // MARK: - The edges

    @Test func `an empty collection gives the seed`() {
        let ints = Self.run([instruction(.intAdd), IntItem(7), VecIntItem([]), instruction(.vecIntFold)])
        #expect(stackString(ints, .int) == "[ 7 ]")
        #expect(Self.errorKinds(ints).filter { $0 != .missingArgument }.isEmpty, "where reduce refuses")
        #expect(Self.replays(ints, .int))

        let chars = Self.run(Self.addCode + [IntItem(7), StringItem(""), instruction(.stringFold)])
        #expect(stackString(chars, .int) == "[ 7 ]")
    }

    @Test func `an application that leaves nothing keeps the running value`() {
        // 100 / 5 = 20; 20 / 0 refuses inside the sandbox, so 20 carries on; 20 / 2 = 10.
        let inty = Self.run([instruction(.intQuot), IntItem(100), VecIntItem([5, 0, 2]), instruction(.vecIntFold)])
        #expect(stackString(inty, .int) == "[ 10 ]")
        #expect(Self.errorKinds(inty).filter { $0 != .missingArgument }.isEmpty, "the sandbox keeps its error")
    }

    @Test func `other holes are read from the run and left`() {
        // (a, b, k) -> a + b × k: the hole the add was missing is slipped under the product, so it is
        // the first. The running value and the element take the first two int holes, and 10 the third.
        let step = Self.derived(instruction(.intMultiply), instruction(.intAdd))
        let inty = Self.run(step + [IntItem(10), IntItem(1), VecIntItem([2, 3]), instruction(.vecIntFold)])
        #expect(stackString(inty, .int) == "[ 51 10 ]", "(1 + 2 × 10) + 3 × 10, and the filler left")
        #expect(Self.replays(inty, .int))
    }

    @Test func `with no seed the fold waits, taking nothing`() {
        let inty = Self.run(Self.addCode + [StringItem("abc"), instruction(.stringFold)])
        #expect(stackString(inty, .string) == "[ \"abc\" ]")
        #expect(Self.errorKinds(inty).first == .missingArgument)
        #expect(inty.stacks[.function]!.contains { $0.isEqual(to: FunctionItem(bare: instruction(.stringFold))) },
                "and is shelved as a function")
    }

    @Test func `a function stack with nothing that fits is a miss`() {
        // .intInc has no char hole, so it cannot fold a string's chars.
        let inty = Self.run([instruction(.intInc), IntItem(0), StringItem("abc"), instruction(.stringFold)])
        #expect(Self.errorKinds(inty).first == .notFound)
        #expect(stackString(inty, .string) == "[ ]", "the collection is consumed")
        #expect(stackString(inty, .int) == "[ 0 ]", "no seed was taken")
    }

    @Test func `a fold that runs out of steps is refused`() {
        let inty = Interpreter()
        inty.load(program: [instruction(.intAdd), IntItem(0), VecIntItem(Array(1...200)), instruction(.vecIntFold)])
        inty.run(stepLimit: 60)
        #expect(Self.errorKinds(inty).first == .outOfSteps)
        #expect(inty.stacks[.int]!.isEmpty)
    }

    @Test func `values do not depend on recording`() {
        let program: [any Item] = Self.addCode + [IntItem(3), StringItem("hello"), instruction(.stringFold),
                                                  instruction(.intSubtract), VecIntItem([4, 5]),
                                                  instruction(.vecIntFold)]
        let on = Self.run(program)
        let off = Self.run(program, recording: false)
        for stack in PushStack.allCases where stack != .function {
            #expect(stackString(on, stack) == stackString(off, stack), "\(stack)")
        }
    }
}
