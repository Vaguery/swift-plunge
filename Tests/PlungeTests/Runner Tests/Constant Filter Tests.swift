//
//  Constant Filter Tests.swift
//  PlungeTests
//
//  The constant filter (2026-12-06): a run refuses a constant by the type of
//  its value, and leaves the slot unbound.
//

import Foundation
@testable import Plunge
import Testing

@Suite
struct ConstantFilterTests {

    private static let recorders = [RecorderSpec("i", observing: .top(.int), keeping: .finalOnly),
                                    RecorderSpec("d", observing: .top(.double), keeping: .finalOnly),
                                    RecorderSpec("e", observing: .top(.error), keeping: .finalOnly)]

    /// The final items recorder `name` kept when `individual` runs under `filter`.
    private func finals(_ individual: Individual, filter: ConstantFilter) async -> [String: (any Item)?] {
        let runner = Runner(configuration: RunnerConfiguration(recorders: Self.recorders, constantFilter: filter))
        await runner.register(trainingCases: [TrainingCase(id: "c", inputs: [.input(0): IntItem(5)])])
        await runner.register(individuals: [individual])
        let result = await runner.evaluate(pairings: [Pairing(individual: individual.id, trainingCase: "c")])[0]
        return result.traces.mapValues { trace in
            guard case .items(let items) = trace else { return nil }
            return items.last??.item
        }
    }

    @Test func `a filter refuses by the stack a value rests on`() {
        let noInts = ConstantFilter(refusedStacks: [.int])
        #expect(noInts.refuses(IntItem(3)))
        #expect(!noInts.refuses(DoubleItem(3)))
        #expect(!noInts.refuses(VecIntItem([3])), "a vector of ints is its own type")
        #expect(!noInts.refuses(CodeItem([IntItem(3)])), "a code block is judged as a code block")
        #expect(noInts.refuses(.int) && !noInts.refuses(.vecInt))
        let nothing = ConstantFilter(refusesEverything: true)
        #expect(nothing.refuses(IntItem(3)) && nothing.refuses(StringItem("a")) && nothing.refuses(CodeItem([])))
        #expect(ConstantFilter().isEmpty && !noInts.isEmpty && !nothing.isEmpty)
        #expect(!ConstantFilter().refuses(IntItem(3)))
    }

    @Test func `a refused constant is left unbound, whatever slot holds it`() async {
        // x × c: with the int constant refused, .intMultiply comes up short and x is the answer.
        for slot in [0, 13, 200] {
            let program: [any Item] = instructions(.input(0), .constant(slot), .intMultiply)
            let individual = Individual(id: "p", program: program, constants: [.constant(slot): IntItem(2)])
            let free = await finals(individual, filter: ConstantFilter())
            #expect((free["i"] as? IntItem)?.value == 10, "slot \(slot)")
            let refused = await finals(individual, filter: ConstantFilter(refusedStacks: [.int]))
            #expect((refused["i"] as? IntItem)?.value == 5, "slot \(slot)")
            // The other filter leaves it alone: the rule is on the value, not the slot.
            let others = await finals(individual, filter: ConstantFilter(refusedStacks: [.double, .vecInt]))
            #expect((others["i"] as? IntItem)?.value == 10, "slot \(slot)")
        }
    }

    @Test func `a refused constant reads as a missing one`() async {
        // Two constants, one refused: the double arrives, the int is reported missing and counted.
        let program: [any Item] = instructions(.constant(0), .constant(1), .errorMissingConstantCount)
        let individual = Individual(id: "p", program: program,
                                    constants: [.constant(0): IntItem(7), .constant(1): DoubleItem(1.5)])
        let result = await finals(individual, filter: ConstantFilter(refusedStacks: [.int]))
        #expect((result["d"] as? DoubleItem)?.value == 1.5)
        #expect((result["i"] as? IntItem)?.value == 1, "one constant came up missing")
        // Refusing everything leaves both missing.
        let none = await finals(individual, filter: ConstantFilter(refusesEverything: true))
        #expect(none["d"] as? DoubleItem == nil)
        #expect((none["i"] as? IntItem)?.value == 2)
    }

    @Test func `a literal in the code is not a constant, and is not filtered`() async {
        let program: [any Item] = [instruction(.input(0)), IntItem(2), instruction(.intMultiply)]
        let result = await finals(Individual(id: "p", program: program),
                                  filter: ConstantFilter(refusesEverything: true))
        #expect((result["i"] as? IntItem)?.value == 10)
    }

    @Test func `the allowed constants are the individual's own when none is refused`() {
        let constants: [PushInstruction: any Item] = [.constant(0): IntItem(1), .constant(1): StringItem("a")]
        let individual = Individual(id: "p", program: [], constants: constants)
        #expect(RunnerConfiguration().allowedConstants(of: individual).count == 2)
        let noDoubles = RunnerConfiguration(constantFilter: ConstantFilter(refusedStacks: [.double]))
        #expect(noDoubles.allowedConstants(of: individual).count == 2)
        let noInts = RunnerConfiguration(constantFilter: ConstantFilter(refusedStacks: [.int]))
        #expect(Array(noInts.allowedConstants(of: individual).keys) == [.constant(1)])
        let none = RunnerConfiguration(constantFilter: ConstantFilter(refusesEverything: true))
        #expect(none.allowedConstants(of: individual).isEmpty)
    }

    @Test func `a filter round-trips, and an older configuration still decodes`() throws {
        let config = RunnerConfiguration(constantFilter: ConstantFilter(refusedStacks: [.int, .vecDouble]))
        let restored = try JSONDecoder().decode(RunnerConfiguration.self, from: JSONEncoder().encode(config))
        #expect(restored.constantFilter == config.constantFilter)

        var older = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(RunnerConfiguration()))
                                     as? [String: Any])
        older["constantFilter"] = nil
        let decoded = try JSONDecoder().decode(RunnerConfiguration.self,
                                               from: JSONSerialization.data(withJSONObject: older))
        #expect(decoded.constantFilter.isEmpty)
    }
}
