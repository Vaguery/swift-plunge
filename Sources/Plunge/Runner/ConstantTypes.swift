//
//  ConstantTypes.swift
//  Plunge
//
//  The types of the constants a genome or an individual binds (2026-12-06). A
//  constant slot has no type, so the type is read from the value bound to it.
//

public nonisolated extension PushStack {

    /// The stack `item` rests on when it is pushed: `.int` for an `IntItem`,
    /// `.vecString` for a `VecStringItem`, `.code` for a code block. Nil for an
    /// instruction, which runs instead of resting on a stack.
    ///
    /// This is the type of a value as the language sees it, and the way to ask
    /// what a constant holds: see ``Genome/constantStack(of:)``.
    static func stack(of item: any Item) -> PushStack? {
        defaultStack(for: item)
    }
}

nonisolated extension Dictionary where Key == PushInstruction, Value == any Item {

    /// The stack the value bound to `slot` rests on; nil when nothing is bound.
    func stack(of slot: PushInstruction) -> PushStack? {
        self[slot].flatMap(PushStack.stack(of:))
    }

    /// Each bound constant slot's stack.
    var stacks: [PushInstruction: PushStack] {
        var result: [PushInstruction: PushStack] = [:]
        for (slot, value) in self where slot.isConstant {
            if let stack = PushStack.stack(of: value) { result[slot] = stack }
        }
        return result
    }

    /// The constant slots whose values rest on `stack`, lowest slot first.
    func slots(holding stack: PushStack) -> [PushInstruction] {
        stacks.filter { $0.value == stack }.keys.sorted { ($0.slot ?? 0) < ($1.slot ?? 0) }
    }
}

public nonisolated extension Genome {

    /// The stack the constant bound to `slot` rests on: the type of the value
    /// the genome gives that slot. Nil when the slot is unbound.
    ///
    /// A constant slot has no type of its own, so `.constant(3)` may hold an
    /// `IntItem` in one genome and a `StringItem` in another.
    ///
    /// ```swift
    /// let genome = Genome(tokens: [.constant(3)], constants: [.constant(3): DoubleItem(1.5)])
    /// genome.constantStack(of: .constant(3))   // .double
    /// genome.constantStack(of: .constant(4))   // nil: nothing is bound there
    /// ```
    func constantStack(of slot: PushInstruction) -> PushStack? {
        constants.stack(of: slot)
    }

    /// The stack of every constant the genome binds, by slot.
    var constantStacks: [PushInstruction: PushStack] {
        constants.stacks
    }

    /// The constant slots whose values rest on `stack`, lowest slot first:
    /// the genome's `int` constants, say. Empty when it binds none of that type.
    func constantSlots(holding stack: PushStack) -> [PushInstruction] {
        constants.slots(holding: stack)
    }
}

public nonisolated extension Individual {

    /// The stack the constant bound to `slot` rests on: the type of the value
    /// the individual gives that slot. Nil when the slot is unbound.
    func constantStack(of slot: PushInstruction) -> PushStack? {
        constants.stack(of: slot)
    }

    /// The stack of every constant the individual binds, by slot.
    var constantStacks: [PushInstruction: PushStack] {
        constants.stacks
    }

    /// The constant slots whose values rest on `stack`, lowest slot first.
    /// Empty when the individual binds none of that type.
    func constantSlots(holding stack: PushStack) -> [PushInstruction] {
        constants.slots(holding: stack)
    }
}
