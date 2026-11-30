//
//  Structural Step Cost Tests.swift
//  PlungeTests
//
//  A structural instruction costs the same on a deep stack as on a shallow
//  one. Added 2026-11-29, after a search stalled in evaluation: the view a
//  structural rule reads was still alive when its effect changed the stack, so
//  copy-on-write copied the whole stack at every `.intDup`.
//

@testable import Plunge
import Testing

@Suite
struct StructuralStepCostTests {

    /// The fastest of three runs of `program`, in seconds.
    static func fastest(_ program: [any Item]) -> Double {
        (0..<3).map { _ in
            let interpreter = Interpreter()
            interpreter.config.recordsProvenance = false
            interpreter.config.stepLimit = program.count * 2
            interpreter.load(program: program)
            let clock = ContinuousClock()
            let elapsed = clock.measure { interpreter.run() }
            return Double(elapsed.components.attoseconds) / 1e18 + Double(elapsed.components.seconds)
        }.min() ?? .infinity
    }

    /// 8,000 distinct ints (no loop, so the runaway guard stays out of it), with
    /// and without 2,000 dups on top. Copying the stack at each dup makes the
    /// dups cost thousands of times a literal; done in place, about one each.
    @Test func `a dup on a deep stack costs about what a push does`() {
        let literals: [any Item] = (0..<8_000).map { IntItem($0) }
        let dups = [any Item](repeating: InstructionItem(.intDup), count: 2_000)
        let without = Self.fastest(literals)
        let with = Self.fastest(literals + dups)
        #expect(with < without * 4, "8,000 literals took \(without) s; with 2,000 dups, \(with) s")
    }
}
