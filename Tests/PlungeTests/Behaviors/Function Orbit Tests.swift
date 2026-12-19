//
//  Function Orbit Tests.swift
//  PlungeTests
//
//  `.functionOrbit` and `.functionUntil`: the counted orbit and the tested last
//  value, beside `.functionIterate` and `.functionIterateUntil`.
//

@testable import Plunge
import Testing

@Suite
struct FunctionOrbitTests {

    static func run(_ program: [any Item], recording: Bool = true) -> Interpreter {
        FunctionInstructionTests.run(program, recording: recording)
    }

    static func derived(_ items: any Item...) -> [any Item] { [CodeItem(items), instruction(.codePushAllFunctions)] }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { FunctionInstructionTests.errorKinds(inty) }

    /// Halve until 1: the predicate x = 1 below, the step x / 2 on top.
    static let halvingToOne: [any Item] = derived(IntItem(1), instruction(.intEq))
        + derived(IntItem(2), instruction(.intQuot))

    // MARK: - The counted orbit

    @Test func `an orbit keeps every value, the seed included`() {
        let inty = Self.run([instruction(.intInc), IntItem(5), IntItem(3), instruction(.functionOrbit)])
        #expect(stackString(inty, .vecInt) == "[ [5, 6, 7, 8] ]", "n + 1 values for n steps")
        #expect(stackString(inty, .int) == "[ ]", "the seed and the count are taken")
        #expect(inty.stacks[.function]!.isEmpty, "and the function")
        #expect(FunctionInstructionTests.replays(inty, .vecInt))

        let doubled = Self.run(Self.derived(IntItem(2), instruction(.intMultiply))
                               + [IntItem(1), IntItem(10), instruction(.functionOrbit)])
        #expect(stackString(doubled, .vecInt) == "[ [1, 2, 4, 8, 16, 32, 64, 128, 256, 512, 1024] ]")
    }

    @Test func `no steps give the seed alone`() {
        let inty = Self.run([instruction(.intInc), IntItem(5), IntItem(0), instruction(.functionOrbit)])
        #expect(stackString(inty, .vecInt) == "[ [5] ]")
        #expect(FunctionInstructionTests.replays(inty, .vecInt))
    }

    /// The two counted loops agree: the orbit's last value is what iterate gives.
    @Test(arguments: [0, 1, 4, 9])
    func `the last of an orbit is what iterate gives`(_ count: Int) throws {
        let step = Self.derived(IntItem(3), instruction(.intMultiply))
        let orbit = Self.run(step + [IntItem(2), IntItem(count), instruction(.functionOrbit)])
        let last = Self.run(step + [IntItem(2), IntItem(count), instruction(.functionIterate)])
        let values = try #require(orbit.stacks[.vecInt]!.first as? VecIntItem).value
        #expect(values.count == count + 1)
        #expect(values.first == 2)
        #expect(values.last == (last.stacks[.int]!.first as? IntItem)?.value)
    }

    @Test func `an orbit of chars is a string, and of doubles a vector of doubles`() {
        let chars = Self.run([instruction(.charUpper), CharItem("a"), IntItem(2), instruction(.functionOrbit)])
        #expect(stackString(chars, .string) == "[ \"aAA\" ]")
        #expect(FunctionInstructionTests.replays(chars, .string))

        let doubles = Self.run(Self.derived(DoubleItem(0.5), instruction(.doubleMultiply))
                               + [DoubleItem(8), IntItem(3), instruction(.functionOrbit)])
        #expect(stackString(doubles, .vecDouble) == "[ [8.0, 4.0, 2.0, 1.0] ]")
    }

    @Test func `an orbit reads its step's other holes from the run, and leaves them`() {
        // A bare .intAdd: the running value takes the first hole, and 10 on .int fills the other each time.
        let inty = Self.run([instruction(.intAdd), IntItem(10), IntItem(1), IntItem(3), instruction(.functionOrbit)])
        #expect(stackString(inty, .vecInt) == "[ [1, 11, 21, 31] ]")
        #expect(stackString(inty, .int) == "[ 10 ]", "the filler is read and left")
        #expect(FunctionInstructionTests.replays(inty, .vecInt))
    }

    @Test func `an orbit refuses a negative count`() {
        let inty = Self.run([instruction(.intInc), IntItem(5), IntItem(-1), instruction(.functionOrbit)])
        #expect(Self.errorKinds(inty).first == .badCount)
        #expect(stackString(inty, .vecInt) == "[ ]")
    }

    /// A count over the limit is refused from the count alone: no application runs.
    @Test func `an orbit over the size limit is refused before it is built`() {
        let inty = Self.run([instruction(.intInc), IntItem(0), IntItem(IteratorItem.collectionLimit),
                             instruction(.functionOrbit)])
        #expect(Self.errorKinds(inty).first == .sizeRefusal)
        #expect(inty.counter < 20, "took \(inty.counter) steps")
    }

    /// The fencepost at the longest vector the defaults allow: 999 steps make
    /// 1,000 values, which fits; one more is refused where it is pushed.
    @Test func `the longest orbit has one fewer step than the longest vector`() throws {
        let limit = InterpreterSettings().maxVectorLength
        let fits = Self.run([instruction(.intInc), IntItem(0), IntItem(limit - 1), instruction(.functionOrbit)])
        #expect(try #require(fits.stacks[.vecInt]!.first as? VecIntItem).value == Array(0..<limit))
        let over = Self.run([instruction(.intInc), IntItem(0), IntItem(limit), instruction(.functionOrbit)])
        #expect(over.stacks[.vecInt]!.isEmpty)
        #expect(Self.errorKinds(over).first == .sizeRefusal)
    }

    /// A step on vectors has an orbit no vector can hold, known from the step's type.
    @Test func `an orbit of values no collection holds is refused`() {
        let inty = Self.run([instruction(.vecIntReverse), VecIntItem([1, 2]), IntItem(2), instruction(.functionOrbit)])
        #expect(Self.errorKinds(inty).first == .mixedTypes)
    }

    @Test func `an orbit that runs out of steps is refused`() {
        let inty = Interpreter()
        inty.load(program: [instruction(.intInc), IntItem(0), IntItem(900), instruction(.functionOrbit)])
        inty.run(stepLimit: 100)
        #expect(Self.errorKinds(inty).first == .outOfSteps)
        #expect(inty.stacks[.vecInt]!.isEmpty)
    }

    // MARK: - Until, the last value

    @Test func `until gives the first value the test holds for`() {
        let inty = Self.run(Self.halvingToOne + [IntItem(16), instruction(.functionUntil)])
        #expect(stackString(inty, .int) == "[ 1 ]")
        #expect(stackString(inty, .vecInt) == "[ ]", "no orbit is kept")
        #expect(inty.stacks[.function]!.isEmpty, "both functions are taken")
        #expect(FunctionInstructionTests.replays(inty, .int))

        // Count up from 3 until a value over 10, with a bare step.
        let up = Self.run(Self.derived(IntItem(10), instruction(.intGT))
                          + [instruction(.intInc), IntItem(3), instruction(.functionUntil)])
        #expect(stackString(up, .int) == "[ 11 ]")
        #expect(FunctionInstructionTests.replays(up, .int))
    }

    @Test func `a seed the test already holds for is the answer`() {
        let inty = Self.run(Self.halvingToOne + [IntItem(1), instruction(.functionUntil)])
        #expect(stackString(inty, .int) == "[ 1 ]")
        #expect(FunctionInstructionTests.replays(inty, .int))
    }

    /// The two tested loops agree: until gives the last value of iterate until's orbit.
    @Test(arguments: [1, 7, 16, 27])
    func `until is the last of iterate until's orbit`(_ seed: Int) throws {
        let last = Self.run(Self.halvingToOne + [IntItem(seed), instruction(.functionUntil)])
        let orbit = Self.run(Self.halvingToOne + [IntItem(seed), instruction(.functionIterateUntil)])
        let values = try #require(orbit.stacks[.vecInt]!.first as? VecIntItem).value
        #expect((last.stacks[.int]!.first as? IntItem)?.value == values.last)
    }

    /// Unlike an orbit, the answer need not be a value a vector holds.
    @Test func `until works on values no collection holds`() {
        // Drop the first element until the vector is empty.
        let isEmpty = [instruction(.vecIntItemIsEmpty)] as [any Item]
        let inty = Self.run(isEmpty + [instruction(.vecIntRest), VecIntItem([4, 5, 6]), instruction(.functionUntil)])
        // The two bare functions were shelved by starving, which leaves their errors; no other is made.
        #expect(inty.stacks[.vecInt]!.map { ($0 as? VecIntItem)?.value } == [[]])
        #expect(inty.stacks[.error]!.count == 2)
        #expect(FunctionInstructionTests.replays(inty, .vecInt))
    }

    @Test func `a test that never holds runs out of steps`() {
        let never = Self.derived(IntItem(-1), instruction(.intEq))
        let inty = Self.run(never + [instruction(.intInc), IntItem(0), instruction(.functionUntil)])
        #expect(Self.errorKinds(inty).first == .outOfSteps)
        #expect(stackString(inty, .int) == "[ ]")
    }

    @Test func `a step with no test below it is a miss`() {
        let inty = Self.run([instruction(.intInc), instruction(.vecIntMap), IntItem(1), instruction(.functionUntil)])
        #expect(Self.errorKinds(inty).first == .notFound)
    }

    // MARK: - Both

    @Test func `values do not depend on recording`() {
        let program: [any Item] = [instruction(.intInc), IntItem(2), IntItem(5), instruction(.functionOrbit)]
            + Self.halvingToOne + [IntItem(40), instruction(.functionUntil)]
        let on = Self.run(program)
        let off = Self.run(program, recording: false)
        for stack in PushStack.allCases where stack != .function {
            #expect(stackString(on, stack) == stackString(off, stack), "\(stack)")
        }
    }
}
