//
//  Size Search Decision Tests.swift
//  PlungeTests
//
//  A search for an item of matching size, in the decision log (2026-12-24): a
//  second collection as long as the first, or a mask as long as the collection,
//  logged as a lookup by key, the key being the length looked for.
//

@testable import Plunge
import Testing

@Suite
struct SizeSearchDecisionTests {

    static func decisions(_ program: [any Item], input: any Item, forcing: [Int: Int]? = nil) -> [Decision] {
        DecisionLogTests.decisions(IteratorPassDecisionTests.run(program, input: input, forcing: forcing))
    }

    static func crux(_ decision: Decision) -> String { CodeItem(decision.condition.item.crux()).pretty() }

    static let x = instruction(.input(0))

    /// Vectors of two, three and two ints, then the input, added to its partner.
    static let add: [any Item] = [VecIntItem([10, 20]), VecIntItem([1, 2, 3]), VecIntItem([7, 7]), x,
                                  instruction(.vecIntAdd)]

    @Test func `a partner found by length logs the length looked for and the lengths on offer`() throws {
        let decision = try #require(Self.decisions(Self.add, input: VecIntItem([5, 5, 5])).first)
        #expect(decision.instruction == .vecIntAdd && decision.naming == .key)
        // From the top down the stack offered vectors of 2, 3 and 2 elements.
        #expect(decision.options == [2, 3] && decision.chosen == 1)
        #expect((decision.condition.item as? IntItem)?.value == 3)
        #expect(Self.crux(decision) == "( «.input0 vecInt: [5, 5, 5]» .vecIntLength 1 .vecIntPopItems )")
    }

    @Test func `the item on top fitting is still a choice, since on another case it might not`() throws {
        let decision = try #require(Self.decisions(Self.add, input: VecIntItem([5, 5])).first)
        #expect(decision.options == [2, 3] && decision.chosen == 0)
    }

    @Test func `a miss is the option past the last, as an unbound key is`() throws {
        let log = Self.decisions(Self.add, input: VecIntItem([5]))
        let decision = try #require(log.first)
        #expect(decision.options == [2, 3] && decision.chosen == 2 && decision.outcome == 2)
        #expect((decision.condition.item as? IntItem)?.value == 1, "the length it looked for")
    }

    @Test func `with nothing below to choose from, nothing is logged`() {
        #expect(Self.decisions([Self.x, instruction(.vecIntAdd)], input: VecIntItem([5])).isEmpty, "it starves")
    }

    @Test func `a mask is found by the collection's length`() throws {
        let program: [any Item] = [VecBoolItem([true]), VecBoolItem([true, false, true]), Self.x,
                                   instruction(.vecIntKeepWhere)]
        let decision = try #require(Self.decisions(program, input: VecIntItem([4, 5, 6])).first)
        #expect(decision.instruction == .vecIntKeepWhere && decision.options == [3, 1] && decision.chosen == 0)
        #expect(Self.crux(decision) == "( «.input0 vecInt: [4, 5, 6]» .vecIntLength 1 .vecIntPopItems )")
    }

    @Test func `a comparison between matching elements searches too, and leaves what it read`() throws {
        let program: [any Item] = [VecIntItem([1, 2]), VecIntItem([9]), Self.x, instruction(.vecIntEqEach)]
        let decision = try #require(Self.decisions(program, input: VecIntItem([1, 5])).first)
        #expect(decision.options == [1, 2] && decision.chosen == 1)
    }

    @Test func `an instruction with two searches logs each`() throws {
        // `a b m .vecIntSelect`: b is on top, a is found by its length, and so is the mask.
        let program: [any Item] = [VecBoolItem([true, false]), VecIntItem([1, 2]), VecIntItem([8]), Self.x,
                                   instruction(.vecIntSelect)]
        let log = Self.decisions(program, input: VecIntItem([5, 6]))
        #expect(log.count == 2 && log.allSatisfy { $0.instruction == .vecIntSelect && $0.naming == .key })
    }

    @Test func `a search cannot be forced: the decision is logged as made`() throws {
        let decision = try #require(Self.decisions(Self.add, input: VecIntItem([5, 5, 5]), forcing: [0: 0]).first)
        #expect(!decision.flipped && decision.chosen == 1)
    }

    @Test func `the searches are read off the declarations, and leave out searches for a function`() {
        #expect(Decision.sizeSearches.isSuperset(of: [.vecIntAdd, .vecDoubleDot, .vecIntKeepWhere, .stringSelect,
                                                      .vecIntReplicate, .vecIntBindEach, .codeKeepWhereRoot]))
        #expect(Decision.sizeSearches.isDisjoint(with: [.vecIntMap, .functionApply, .vecIntAddInt, .intAdd]))
        #expect(Decision.selections.isSuperset(of: Decision.sizeSearches))
    }

    @Test func `every instruction's watch is the first of the sets that holds it`() {
        let sets: [(Decision.Watch, Set<PushInstruction>)] = [
            (.conditional, Decision.conditionals), (.pending, Decision.pendingSelections),
            (.count, Decision.countedLoops), (.passes, Decision.iteratorPlays), (.searches, Decision.sizeSearches)
        ]
        for instruction in PushInstruction.allCases {
            let first = sets.first { $0.1.contains(instruction) }?.0
            #expect(Decision.watch(of: instruction) == first, "\(instruction)")
        }
        #expect(Decision.watch(of: .input(400)) == nil && Decision.watch(of: .constant(400)) == nil)
    }
}
