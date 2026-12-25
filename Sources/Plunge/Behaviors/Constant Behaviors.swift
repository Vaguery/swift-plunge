//
//  Constant Behaviors.swift
//  Plunge
//
//  Created by Bill Tozier on 5/31/26.
//

import DequeModule


nonisolated extension Interpreter {

    /// The behaviors of the listed constants, `.constant(0)` through
    /// `.constant(listedConstantCount - 1)`. Any other constant's behavior is made
    /// by `constantBehavior(_:)` when it is first needed.
    static var constantBehaviors: [PushInstruction: Behavior] {
        var result: [PushInstruction: Behavior] = [:]
        for slot in 0..<PushInstruction.listedConstantCount {
            result[.constant(slot)] = constantBehavior(slot)
        }
        result[.constantNth] = constantNth_Behavior
        return result
    }

    /// The behavior of `.constant(slot)`: push the value the individual binds to
    /// the slot, of whatever type, by way of `.exec`, or refuse when it binds none.
    /// `k .constantNth` (2026-12-15): constant k, by an index from `.int`. k is
    /// clamped, never wrapped (`Position`), to the listed constant slots, or to
    /// the highest slot the individual assigns if that is higher. An unassigned
    /// slot refuses as `.constantK` does. Its value's history is the lookup when
    /// k could differ from case to case, and the slot's own token when it could
    /// not (`slotReadHistory`); the decision log records the choice either way
    /// (`Decision.slotReads`).
    static let constantNth_Behavior =
        Behavior.contextRead(.constantNth, takes: [.int], tags: [.fallible], produces: .continuation) { a, context in
            let selector = a[0] as! IntItem
            let index = selector.value
            let assigned = context.constants.keys.compactMap { $0.isConstant ? $0.slot : nil }.max() ?? 0
            let highest = max(PushInstruction.listedConstantCount - 1, assigned)
            let name = PushInstruction.constant(min(max(index, 0), highest))
            guard var value = context.constants[name].map(Interpreter.constantValue) else {
                return [Router(.error, ErrorItem("No constant assigned for \(name)", kind: .missingConstant,
                                                 source: .constantNth,
                                                 call: context.recording(slotReadHistory(
                                                    of: nil, by: selector, .constantNth, naming: name))))]
            }
            value.call = context.recording(slotReadHistory(of: value, by: selector, .constantNth, naming: name))
            return [Router(.exec, value)]
        }
        .described(
            "Pushes constant k, of whatever type it is, by way of `.exec`: `k .constantNth`, k clamped to the "
            + "listed constant slots; refuses when slot k is unassigned.")

    /// The value a constant slot gives: what it binds, or, when it binds a
    /// stand-in, the value the stand-in stands for. A stand-in keeps its own mark
    /// whatever history it is given, so pushed as it is, a constant's value would
    /// say it was observed or distilled where it was read from a slot (law 4b:
    /// a slot is environment, and naming it reproduces the value).
    @inline(__always)
    static func constantValue(_ bound: any Item) -> any Item {
        bound.exactly(StandInItem.self) == nil ? bound : bound.plainLiteral
    }

    static func constantBehavior(_ slot: Int) -> Behavior {
        let instructionName = PushInstruction.constant(slot)
        return Behavior.contextRead(instructionName, produces: .constant) { _, context in
                if var v = context.constants[instructionName].map(Interpreter.constantValue) {
                    v.call = context.recording([InstructionItem(instructionName, read: v)])
                    return [Router(.exec, v)]
                } else {
                    // As the `.inputN` errors: records the same `[.constantN]` its
                    // success branch does, because a constant slot is environment
                    // state that a re-run supplies again.
                    return [Router(.error,
                                   ErrorItem("No constant assigned for \(instructionName)",
                                             kind: .missingConstant, source: instructionName,
                                             call: context.recording([InstructionItem(instructionName)])))]
                }
            }
            .described("Pushes the run's constant \(slot), of whatever type it is, by way of `.exec`; refuses when "
                       + "the run assigns none.")
    }
}
