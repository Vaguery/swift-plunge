//
//  Lookup All Behavior Tests.swift
//  PlungeTests
//
//  Looking up several values at once: `IndexOfAll` and `ContainsEach`
//  (`Index Vector Behaviors.swift`).
//

@testable import Plunge
import Testing

@Suite
struct LookupAllBehaviorTests {

    static func run(_ program: [any Item]) -> Interpreter { IndexVectorBehaviorTests.run(program) }

    /// The top vector of ints after running `program`.
    static func positions(_ program: [any Item]) -> [Int]? { IndexVectorBehaviorTests.positions(program) }


    @Test func `each probe's first position in the table`() {
        #expect(Self.positions([VecIntItem([7, 9, 7, 2]), VecIntItem([2, 7, 7]), instruction(.vecIntIndexOfAll)])
                == [3, 0, 0])
        #expect(Self.positions([VecDoubleItem([0.5, 1.5]), VecDoubleItem([1.5]), instruction(.vecDoubleIndexOfAll)])
                == [1])
        #expect(Self.positions([VecStringItem(["ant", "bee"]), VecStringItem(["bee", "ant", "bee"]),
                                instruction(.vecStringIndexOfAll)]) == [1, 0, 1])
        #expect(Self.positions([VecBoolItem([true, false]), VecBoolItem([false, false, true]),
                                instruction(.vecBoolIndexOfAll)]) == [1, 1, 0])
        #expect(Self.positions([StringItem("abc"), StringItem("cab"), instruction(.stringIndexOfAll)]) == [2, 0, 1])
    }

    @Test func `a lookup gives what IndexOf gives for every probe`() throws {
        let table = VecStringItem(["ant", "bee", "ant", "cat"])
        let probes = ["cat", "ant", "bee"]
        let all = Self.positions([table, VecStringItem(probes), instruction(.vecStringIndexOfAll)])
        let each = try probes.map { probe in
            try #require((Self.run([table, StringItem(probe), instruction(.vecStringIndexOf)])
                .stacks[.int]!.first as? IntItem)?.value)
        }
        #expect(all == each)
    }

    @Test func `an absent probe refuses the whole lookup, naming its index`() {
        let inty = Self.run([VecIntItem([7, 9]), VecIntItem([9, 4, 7]), instruction(.vecIntIndexOfAll)])
        let error = inty.stacks[.error]!.first as? ErrorItem
        #expect(error?.kind == .notFound)
        #expect(error?.value.contains("at index 1") == true)
        // A lookup reads, so the table and the probes are both left; no positions are pushed.
        #expect(inty.stacks[.vecInt]!.count == 2)
    }

    @Test func `no probes look up nothing, even in an empty table`() {
        #expect(Self.positions([VecIntItem([]), VecIntItem([]), instruction(.vecIntIndexOfAll)]) == [])
        let inty = Self.run([StringItem(""), StringItem(""), instruction(.stringIndexOfAll)])
        #expect(inty.stacks[.error]!.isEmpty)
    }

    @Test func `whether each probe occurs in the table`() {
        func mask(_ program: [any Item]) -> [Bool]? {
            (Self.run(program).stacks[.vecBool]!.first as? VecBoolItem)?.value
        }
        #expect(mask([VecIntItem([7, 9]), VecIntItem([9, 4, 7]), instruction(.vecIntContainsEach)])
                == [true, false, true])
        #expect(mask([VecDoubleItem([0.5]), VecDoubleItem([0.5, 1.5]), instruction(.vecDoubleContainsEach)])
                == [true, false])
        #expect(mask([VecStringItem(["ant"]), VecStringItem(["bee", "ant"]), instruction(.vecStringContainsEach)])
                == [false, true])
        #expect(mask([StringItem("aeiou"), StringItem("plunge"), instruction(.stringContainsEach)])
                == [false, false, true, false, false, true])
        #expect(mask([VecIntItem([]), VecIntItem([1, 2]), instruction(.vecIntContainsEach)]) == [false, false])
    }

    @Test func `on vecBool the probes are below the mask that is made from them`() {
        // `t p .vecBoolContainsEach`: both are read and left, and the mask goes on top.
        let inty = Self.run([VecBoolItem([true]), VecBoolItem([false, true]), instruction(.vecBoolContainsEach)])
        let vectors = inty.stacks[.vecBool]!.compactMap { ($0 as? VecBoolItem)?.value }
        #expect(vectors == [[false, true], [false, true], [true]])
        #expect(SequenceBehaviorTests.replays(inty, .vecBool))
    }

    @Test func `the probes that are present, looked up`() {
        // Mask the probes by membership, keep those, then look them up: no refusal.
        let inty = Self.run([VecStringItem(["ant", "bee", "cat"]), VecStringItem(["cat", "dog", "ant"]),
                             instruction(.vecStringContainsEach), instruction(.vecStringKeepWhere),
                             instruction(.vecStringIndexOfAll)])
        #expect((inty.stacks[.vecInt]!.first as? VecIntItem)?.value == [2, 0])
        #expect(inty.stacks[.error]!.isEmpty)
        #expect(SequenceBehaviorTests.replays(inty, .vecInt))
    }

    @Test func `a lookup joins two tables that run in step`() {
        // The prices of the items asked for: look the names up, gather the prices.
        let inty = Self.run([VecDoubleItem([0.5, 1.5, 2.5]), VecStringItem(["ant", "bee", "cat"]),
                             VecStringItem(["cat", "ant"]), instruction(.vecStringIndexOfAll),
                             instruction(.vecDoubleGather)])
        #expect((inty.stacks[.vecDouble]!.first as? VecDoubleItem)?.value == [2.5, 0.5])
        #expect(SequenceBehaviorTests.replays(inty, .vecDouble))
    }

    @Test func `a lookup on vecInt replays from its crux`() {
        let inty = Self.run([VecIntItem([7, 9]), VecIntItem([9, 7]), instruction(.vecIntIndexOfAll)])
        #expect((inty.stacks[.vecInt]!.first as? VecIntItem)?.value == [1, 0])
        #expect(SequenceBehaviorTests.replays(inty, .vecInt))
    }

    /// The lookups read the table once (a hash of first positions), where they
    /// first compared every probe with every element. These hold the answers
    /// to what that comparison gave, at the largest vector the defaults allow.
    @Test func `a lookup in the largest vector gives every probe's first position`() {
        let n = InterpreterSettings().maxVectorLength
        // Every value twice, so the first occurrence is the one that counts.
        let table = VecIntItem((0..<n).map { $0 / 2 })
        let probes = VecIntItem(Array((0..<(n / 2)).reversed()))
        #expect(Self.positions([table, probes, instruction(.vecIntIndexOfAll)])
                == (0..<(n / 2)).reversed().map { $0 * 2 })
        let mask = (Self.run([table, VecIntItem([-1, 0, n / 2 - 1, n / 2]), instruction(.vecIntContainsEach)])
            .stacks[.vecBool]!.first as? VecBoolItem)?.value
        #expect(mask == [false, true, true, false])
    }

    @Test func `a lookup compares doubles as the other lookups do`() throws {
        // What `IndexOf` finds for each probe, negative zero included.
        let table = VecDoubleItem([0.0, 1.5, -0.0])
        let probes = [-0.0, 1.5, 0.0]
        let all = (Self.run([table, VecDoubleItem(probes), instruction(.vecDoubleIndexOfAll)])
            .stacks[.vecInt]!.first as? VecIntItem)?.value
        let each = try probes.map { probe in
            try #require((Self.run([table, DoubleItem(probe), instruction(.vecDoubleIndexOf)])
                .stacks[.int]!.first as? IntItem)?.value)
        }
        #expect(all == each)
    }
}
