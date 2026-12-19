//
//  Chosen Stack Sieve Tests.swift
//  PlungeTests
//
//  The planner's sieve on a stack an earlier argument names
//  (`Requirement.takesFirstChosen`, 2026-12-19): where `.takesMany` lets an
//  argument say how many, this lets one say where.
//

@testable import Plunge
import Testing

@Suite
struct ChosenStackSieveTests {

    /// An int says where to look: 1 the vecInts, 2 the strings, anything else
    /// nowhere (0 is the stand-in a sieve leaves when it misses).
    static func chosen(
        matching: @escaping @Sendable (any Item, [any Item]) -> Bool = { _, _ in true }
    ) -> Requirement {
        .takesFirstChosen(among: [.vecInt, .string], choosing: { resolved in
            switch (resolved[0] as? IntItem)?.value {
            case 1: .vecInt
            case 2: .string
            default: nil
            }
        }, matching: matching)
    }

    static func stocked(_ which: Int) -> Interpreter {
        let inty = Interpreter()
        inty.stacks[.int]!.prepend(IntItem(which))
        inty.stacks[.vecInt]!.prepend(
            contentsOf: [VecIntItem([1]), VecIntItem([2, 2]), VecIntItem([3, 3])] as [any Item])
        inty.stacks[.string]!.prepend(contentsOf: [StringItem("a"), StringItem("bb")] as [any Item])
        return inty
    }

    /// An earlier argument names the stack, and the claim is made there.
    @Test(arguments: [(1, PushStack.vecInt, "[1]"), (2, PushStack.string, "\"a\"")])
    func `an argument chooses the stack`(_ which: Int, _ stack: PushStack, _ top: String) {
        let inty = Self.stocked(which)
        let planner = Planner(for: inty)
        guard case .ready(let arguments, let claims) = planner.plan([.takes(.int), Self.chosen()]) else {
            Issue.record("each stack has a top"); return
        }
        #expect(arguments.count == 2)
        #expect(claims.map(\.stack) == [.int, stack])
        #expect(claims.map(\.index) == [0, 0])
        planner.commit(claims)
        #expect(inty.stacks[stack]!.count == (stack == .vecInt ? 2 : 1), "taken from the chosen stack, as \(top) was")
        #expect(inty.stacks[stack == .vecInt ? .string : .vecInt]!.count == (stack == .vecInt ? 2 : 3))
    }

    /// It is a sieve there: the topmost it accepts, and later claims go around it.
    @Test func `on the chosen stack it takes the topmost item it accepts`() {
        let inty = Self.stocked(1)
        let pairs = Self.chosen { candidate, _ in (candidate as? VecIntItem)?.value.count == 2 }
        let plan = Planner(for: inty).plan([.takes(.int), pairs, pairs, .takes(.vecInt)])
        guard case .ready(let arguments, let claims) = plan else {
            Issue.record("two vectors of two, and one more"); return
        }
        #expect(arguments.dropFirst().compactMap { ($0 as? VecIntItem)?.value } == [[2, 2], [3, 3], [1]])
        #expect(claims.map(\.index) == [0, 1, 2, 0])
    }

    /// It sees the arguments before it, the ones it chose among them.
    @Test func `a second chosen sieve can match the first`() {
        let inty = Self.stocked(1)
        let any = Self.chosen()
        let sameLength = Self.chosen { candidate, resolved in Behavior.sameLength(candidate, resolved[1]) }
        inty.stacks[.vecInt]!.prepend(VecIntItem([7, 7]))
        guard case .ready(let arguments, let claims) = Planner(for: inty).plan([.takes(.int), any, sameLength])
        else { Issue.record("[7, 7] has a partner under [1]"); return }
        #expect(arguments.dropFirst().compactMap { ($0 as? VecIntItem)?.value } == [[7, 7], [2, 2]])
        #expect(claims.map(\.index) == [0, 0, 2])
    }

    /// An empty chosen stack is short, and names the stack; one with nothing
    /// that fits is a miss that keeps the other claims.
    @Test func `short and miss are the chosen stack's`() {
        let empty = Self.stocked(2)
        empty.stacks[.string]!.removeAll()
        guard case .short(let stack) = Planner(for: empty).plan([.takes(.int), Self.chosen()]) else {
            Issue.record("there are no strings"); return
        }
        #expect(stack == .string)

        let none = Self.chosen { candidate, _ in (candidate as? StringItem)?.value == "zzz" }
        guard case .miss(let missed, let claims) = Planner(for: Self.stocked(2)).plan([.takes(.int), none]) else {
            Issue.record("no string is zzz"); return
        }
        #expect(missed == .string)
        #expect(claims.map(\.stack) == [.int], "the int's claim is kept for the refusal")
    }

    /// With no stack chosen there is nowhere to look: a miss, on the first of
    /// the stacks it might have been; an earlier sieve's miss stands in front.
    @Test func `no stack chosen is a miss`() {
        guard case .miss(let missed, let claims) = Planner(for: Self.stocked(3)).plan([.takes(.int), Self.chosen()])
        else { Issue.record("3 names no stack"); return }
        #expect(missed == .vecInt)
        #expect(claims.map(\.stack) == [.int])

        // The even sieve misses (the only int is 1), and its stand-in chooses nothing.
        let odd = Self.stocked(1)
        #expect(odd.stacks[.vecInt]!.count == 3)
        let requirements: [Requirement] = [PlannerTests.even, Self.chosen(), .takes(.string)]
        guard case .miss(let first, let none) = Planner(for: odd).plan(requirements) else {
            Issue.record("1 is not even"); return
        }
        #expect(first == .int, "the first miss is the one reported")
        #expect(none.map(\.stack) == [.string], "what follows is still claimed")

        // Starvation after it still outranks the miss.
        odd.stacks[.string]!.removeAll()
        guard case .short(let short) = Planner(for: odd).plan(requirements) else {
            Issue.record("no strings"); return
        }
        #expect(short == .string)
    }
}
