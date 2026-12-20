//
//  Exec Hole Function Tests.swift
//  PlungeTests
//
//  A function with a hole on `.exec` has a hole no filler can fill: the next
//  item of the program is not an argument. Starving an instruction that
//  rearranged `.exec` (`.execSwap`, `.execDup`) used to make one, and a crux
//  brought it back mid-program as a stand-in. `.functionApply` then crashed on a
//  missing filler (found 2026-11-13, transplanting a result's crux into its own
//  program, with the since-removed `.execQuote`). Every function instruction's
//  sieve now passes over it.
//
//  Those instructions were removed 2026-12-19, and nothing takes from `.exec`
//  now, so no run makes such a function. The shape can still be built with the
//  public initializer or decoded from an archive, so the sieves keep the guard
//  and these tests build the two functions by hand.
//

@testable import Plunge
import Testing

@Suite
struct ExecHoleFunctionTests {

    /// `«fn (exec, exec) -> exec: $0 $1 .codeSwap»`: holes on `.exec`, an output
    /// there. The body is beside the point; the shape is what the sieves read.
    static let swap = FunctionItem(
        body: [instruction(.codeSwap)],
        holes: [.init(stack: .exec, positions: [0]), .init(stack: .exec, positions: [0])],
        output: .exec)
    /// `«fn (exec) -> exec: $0 .codeDup»`: a hole of its own output's type, so it
    /// would pass for a step function.
    static let dup = FunctionItem(
        body: [instruction(.codeDup)], holes: [.init(stack: .exec, positions: [0])], output: .exec)

    static func run(_ program: [any Item], with function: FunctionItem) -> Interpreter {
        let inty = Interpreter()
        inty.load(stacks: [.function: [function]], program: program)
        inty.run()
        return inty
    }

    @Test func `a function with a hole on exec is not applicable`() {
        #expect(Self.swap.holes.map(\.stack) == [.exec, .exec])
        #expect(Self.swap.output == .exec)
        #expect(!Self.swap.isApplicable)
        #expect(!Self.dup.isApplicable)
        #expect(FunctionItem(bare: instruction(.intAdd)).isApplicable)
    }

    @Test(arguments: [
        PushInstruction.functionApply, .functionFill, .functionCompose, .functionIterate, .functionIterateUntil,
        .functionOrbit, .functionUntil,
        .vecIntMap, .vecIntFilter, .vecIntReduce, .codeFromFunction
    ])
    func `function instructions pass over it`(_ instruction: PushInstruction) {
        for function in [Self.swap, Self.dup] {
            let inty = Self.run([VecIntItem([1, 2]), IntItem(3), InstructionItem(instruction)], with: function)
            #expect(inty.stacks[.exec]!.isEmpty)
            if instruction != .codeFromFunction {
                #expect(inty.stacks[.function]!.contains { $0.isEqual(to: function) },
                        "\(instruction) took \(function.pretty())")
            }
        }
    }

    /// The route the crash took: a crux replays the function as a stand-in, and
    /// a function instruction runs after it.
    @Test func `a crux can bring it back mid-program`() {
        let standIn = StandInItem(standingInFor: Self.swap, source: .functionDup, reason: .observed)
        let inty = Interpreter()
        inty.load(program: [standIn, IntItem(4), instruction(.functionApply), instruction(.functionFill)])
        inty.run()
        #expect(inty.stacks[.function]!.first?.isEqual(to: Self.swap) == true)
        #expect(inty.stacks[.int]!.first?.pretty() == "4")
    }
}
