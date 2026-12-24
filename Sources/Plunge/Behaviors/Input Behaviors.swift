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
    /// it is that one. Never shadowed, unlike `k .bindingDeref`. Refuses when no
    /// input is bound, handing k back, and when slot k is unbound, as `.inputK`
    /// refuses.
    ///
    /// **Its value's history** (`slotReadHistory`): the lookup itself, `k
    /// .inputNth`, when k could differ from case to case, and the slot's own
    /// token, `.inputK`, when it could not. The decision log records the choice
    /// either way (`Decision.slotReads`, #141).
    /// **The history of a value read by a computed slot** (2026-12-24): what `k
    /// .inputNth` or `k .constantNth` records for `value`, read from the slot
    /// `name`, or for the error when the slot holds nothing (`value` nil).
    ///
    /// - When k's own history reads an input or the run's state, the slot can
    ///   differ from case to case, and the history is the lookup: k, then the
    ///   instruction. Its crux is `( … .inputNth )`, which is right on every case
    ///   where k's crux is. Before this the history was the slot's token alone,
    ///   so the crux named one case's slot and the instruction that chose it was
    ///   in no crux (the maintainer's ruling reversed that).
    /// - When k is a literal, or made from constants and literals only, the slot
    ///   is the same on every case. The history is the slot's own token, as
    ///   `.inputK` or `.constantK` records it: the shorter crux, and already
    ///   right everywhere. It also keeps the distilled and abstract forms of a
    ///   crux as they were, since a constant read by a fixed slot is still a
    ///   plain constant token to them.
    ///
    /// Either way the token carries the value it read, to be shown.
    static func slotReadHistory(of value: (any Item)?, by index: IntItem, _ lookup: PushInstruction,
                                naming name: PushInstruction) -> [any Item] {
        func token(_ instruction: PushInstruction) -> InstructionItem {
            value.map { InstructionItem(instruction, read: $0) } ?? InstructionItem(instruction)
        }
        return index.cruxDependence.isConstantWork ? [token(name)] : [index, token(lookup)]
    }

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
                let call = context.recording(slotReadHistory(of: nil, by: index, .inputNth, naming: name))
                return [Router(.error, ErrorItem("No input for \(name)", kind: .missingInput, source: .inputNth,
                                                 call: call))]
            }
            value.call = context.recording(slotReadHistory(of: value, by: index, .inputNth, naming: name))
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
