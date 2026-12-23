//
//  Input Behaviors.swift
//  Plunge
//
//  Created by Bill Tozier on 5/31/26.
//

import DequeModule

nonisolated extension Interpreter {

    /// The behaviors of the listed inputs, `.input(0)` through
    /// `.input(listedInputCount - 1)`. Any other input's behavior is made by
    /// `inputBehavior(_:)` when it is first needed.
    static var inputBehaviors: [PushInstruction: Behavior] {
        var result: [PushInstruction: Behavior] = [:]
        for slot in 0..<PushInstruction.listedInputCount {
            result[.input(slot)] = inputBehavior(slot)
        }
        result[.inputNth] = inputNth_Behavior
        return result
    }

    /// `k .inputNth` (2026-12-15): input k, by an index from `.int`, so a loop can
    /// walk the inputs as `.vecXNth` walks a vector. k is clamped, never wrapped
    /// (`Position`): below 0 it is input 0, above the highest input the run binds
    /// it is that one. Then it is exactly `.inputK`, its value's crux the same
    /// `.inputK` token, so the index drops out of the crux as a key does from
    /// `.bindingDeref`'s; the decision log records the choice (`Decision.slotReads`,
    /// #141). Never shadowed, unlike `k .bindingDeref`. Refuses when
    /// no input is bound, handing k back, and when slot k is unbound, as `.inputK`
    /// refuses.
    static let inputNth_Behavior =
        Behavior.contextRead(.inputNth, takes: [.int], tags: [.fallible], produces: .continuation) { a, context in
            let index = a[0] as! IntItem
            guard let highest = context.inputs.keys.compactMap({ $0.isInput ? $0.slot : nil }).max() else {
                return [Router(.int, index), Router(.error, ErrorItem(
                    "inputNth: this run binds no inputs", kind: .missingInput, source: .inputNth)
                    .observed(by: .inputNth, context.recording))]
            }
            let name = PushInstruction.input(min(max(index.value, 0), highest))
            guard var value = context.inputs[name] else {
                return [Router(.error, ErrorItem("No input for \(name)", kind: .missingInput, source: .inputNth,
                                                 call: context.recording([InstructionItem(name)])))]
            }
            value.call = context.recording([InstructionItem(name, read: value)])
            return [Router(.exec, value)]
        }
        .described(
            "Pushes input k onto its own stack, by way of `.exec`: `k .inputNth`, k clamped to the inputs the run "
            + "binds; refuses when none is bound, or slot k is unbound.")

    /// The behavior of `.input(slot)`: push the value the training case binds to
    /// the slot, by way of `.exec`, or refuse when it binds none.
    static func inputBehavior(_ slot: Int) -> Behavior {
        let instructionName = PushInstruction.input(slot)
        return Behavior.contextRead(instructionName, produces: .input) { _, context in
                if var v = context.inputs[instructionName] {
                    v.call = context.recording([InstructionItem(instructionName, read: v)])
                    return [Router(.exec, v)]
                } else {
                    // Records the same `[.inputN]` its success branch does: a
                    // binding is environment state, re-supplied when a crux is
                    // re-run, so naming the instruction reproduces this error
                    // against the same environment. (Contrast the "on empty
                    // stack" and "missing args" errors, which depend on transient
                    // stack state and are their own literal crux — provenance law
                    // 4b.)
                    return [
                        Router(
                            .error,
                            ErrorItem(
                                "No input for \(instructionName)",
                                kind: .missingInput, source: instructionName,
                                call: context.recording([InstructionItem(instructionName)]))
                        )
                    ]
                }
            }
            .described(
                "Pushes input \(slot)'s value onto its own stack, by way of `.exec`; refuses when that input is "
                + "unbound.")
    }
}
