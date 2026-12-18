//
//  Index Vector Behavior Tests.swift
//  PlungeTests
//
//  Positions as vectors of ints (`Index Vector Behaviors.swift`).
//

@testable import Plunge
import Testing

@Suite
struct IndexVectorBehaviorTests {

    static func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.load(program: program)
        inty.run(stepLimit: 1_000)
        return inty
    }

    /// The top vector of ints after running `program`.
    static func positions(_ program: [any Item]) -> [Int]? {
        (run(program).stacks[.vecInt]!.first as? VecIntItem)?.value
    }


    // MARK: - Every position

    @Test func `every position of a collection`() {
        #expect(Self.positions([VecBoolItem([true, false, true]), instruction(.vecBoolIndices)]) == [0, 1, 2])
        #expect(Self.positions([VecIntItem([7, 7, 9, 2]), instruction(.vecIntIndices)]) == [0, 1, 2, 3])
        #expect(Self.positions([VecDoubleItem([0.5]), instruction(.vecDoubleIndices)]) == [0])
        #expect(Self.positions([VecStringItem(["a", "b"]), instruction(.vecStringIndices)]) == [0, 1])
        #expect(Self.positions([StringItem("héllo"), instruction(.stringIndices)]) == [0, 1, 2, 3, 4])
    }

    @Test func `an empty collection has no positions`() {
        #expect(Self.positions([VecStringItem([]), instruction(.vecStringIndices)]) == [])
        #expect(Self.positions([StringItem(""), instruction(.stringIndices)]) == [])
    }

    @Test func `the positions of a vector of ints land above it, and replay`() {
        let inty = Self.run([VecIntItem([7, 9]), instruction(.vecIntIndices)])
        let vectors = inty.stacks[.vecInt]!.compactMap { ($0 as? VecIntItem)?.value }
        #expect(vectors == [[0, 1], [7, 9]])
        #expect(SequenceBehaviorTests.replays(inty, .vecInt))
    }


    // MARK: - Every position of a value

    @Test func `every position of a value`() {
        #expect(Self.positions([VecIntItem([7, 2, 7, 7]), IntItem(7), instruction(.vecIntIndicesOf)]) == [0, 2, 3])
        #expect(Self.positions([VecBoolItem([true, false, true]), BoolItem(false),
                                instruction(.vecBoolIndicesOf)]) == [1])
        #expect(Self.positions([VecStringItem(["a", "b", "a"]), StringItem("a"),
                                instruction(.vecStringIndicesOf)]) == [0, 2])
        #expect(Self.positions([StringItem("banana"), CharItem("a"), instruction(.stringIndicesOf)]) == [1, 3, 5])
    }

    @Test func `a value that is absent is nowhere, not a miss`() {
        let inty = Self.run([VecIntItem([7, 2]), IntItem(5), instruction(.vecIntIndicesOf)])
        #expect((inty.stacks[.vecInt]!.first as? VecIntItem)?.value == [])
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(Self.positions([StringItem(""), CharItem("a"), instruction(.stringIndicesOf)]) == [])
    }

    @Test func `positions of a double follow the vectors' equality`() {
        // Every NaN is one value, so a NaN can be found.
        #expect(Self.positions([VecDoubleItem([.nan, 1, .nan]), VecDoubleItem([.nan]), IntItem(0),
                                instruction(.vecDoubleNth), instruction(.vecDoubleIndicesOf)]) == [0, 2])
        #expect(Self.positions([VecDoubleItem([0.5, 1.5, 0.5]), DoubleItem(0.5),
                                instruction(.vecDoubleIndicesOf)]) == [0, 2])
    }

    @Test func `finding every position leaves both arguments, and replays`() {
        let inty = Self.run([StringItem("banana"), CharItem("a"), instruction(.stringIndicesOf)])
        #expect((inty.stacks[.string]!.first as? StringItem)?.value == "banana")
        #expect(inty.stacks[.char]!.count == 1)
        #expect(SequenceBehaviorTests.replays(inty, .vecInt))
        let ints = Self.run([VecIntItem([7, 2, 7]), IntItem(7), instruction(.vecIntIndicesOf)])
        let vectors = ints.stacks[.vecInt]!.compactMap { ($0 as? VecIntItem)?.value }
        #expect(vectors == [[0, 2], [7, 2, 7]])
        #expect(ints.stacks[.int]!.count == 1)
        #expect(SequenceBehaviorTests.replays(ints, .vecInt))
    }

    @Test func `the positions of true are the positions a mask marks`() {
        let mask = VecBoolItem([false, true, true, false])
        #expect(Self.positions([mask, BoolItem(true), instruction(.vecBoolIndicesOf)])
                == Self.positions([mask, instruction(.vecBoolIndicesOfTrue)]))
    }
}
