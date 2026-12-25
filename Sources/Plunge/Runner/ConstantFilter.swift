//
//  ConstantFilter.swift
//  Plunge
//
//  Which of an individual's constants a run may use (2026-12-06). A rule on the
//  value a slot holds, not on the slot: any item may be bound to any constant
//  slot, so the slot's number says nothing about the type of what it holds.
//

/// **The constants a run refuses,** by the type of the value: a problem's rule
/// that its programs get no `int` constant, say, or no constant at all.
///
/// A refused constant is left unbound for the run, so `.constantN` reports it
/// missing and pushes nothing, as it does for a slot the individual never
/// bound. The individual still holds the value, and a program that reads the
/// slot still runs.
///
/// The filter judges a value by the stack it would rest on: an `IntItem` is
/// refused by `refusedStacks: [.int]`, a `VecIntItem` only by `.vecInt`. It
/// looks at constants alone. A literal written in a program's code is not a
/// constant and is not filtered, and neither is an instruction that gives a
/// value from the run's state (`.pushStepCount`, `.intStackDepth`).
public nonisolated struct ConstantFilter: Codable, Hashable, Sendable {
    /// Whether every constant is refused, of whatever type.
    public var refusesEverything: Bool
    /// The stacks whose constants are refused.
    public var refusedStacks: Set<PushStack>

    /// Creates a filter. With no arguments it refuses nothing.
    public init(refusesEverything: Bool = false, refusedStacks: Set<PushStack> = []) {
        self.refusesEverything = refusesEverything
        self.refusedStacks = refusedStacks
    }

    /// Whether the filter refuses nothing.
    public var isEmpty: Bool { !refusesEverything && refusedStacks.isEmpty }

    /// Whether a constant of `stack`'s type is refused.
    public func refuses(_ stack: PushStack) -> Bool {
        refusesEverything || refusedStacks.contains(stack)
    }

    /// Whether `value`, bound to a constant slot, is refused. A value that rests
    /// on no stack is refused only when everything is. A stand-in is judged as
    /// the value it stands for, which is what its slot gives (``Item/plainLiteral``).
    public func refuses(_ value: any Item) -> Bool {
        if isEmpty { return false }
        let given: any Item = value.exactly(StandInItem.self) == nil ? value : value.plainLiteral
        guard let stack = PushStack.defaultStack(for: given) else { return refusesEverything }
        return refuses(stack)
    }

    // Decoded by key, so that a filter encoded before a later rule was added
    // still decodes.
    private enum CodingKeys: String, CodingKey {
        case refusesEverything, refusedStacks
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(refusesEverything: try container.decodeIfPresent(Bool.self, forKey: .refusesEverything) ?? false,
                  refusedStacks: try container.decodeIfPresent(Set<PushStack>.self, forKey: .refusedStacks) ?? [])
    }
}

nonisolated extension RunnerConfiguration {

    /// `individual`'s constants, less those the constant filter refuses.
    func allowedConstants(of individual: Individual) -> [PushInstruction: any Item] {
        allowedConstants(individual.constants)
    }

    /// `constants`, less those the constant filter refuses. The dictionary is
    /// handed back whole when nothing in it is refused.
    func allowedConstants(_ constants: [PushInstruction: any Item]) -> [PushInstruction: any Item] {
        guard !constantFilter.isEmpty, !constants.isEmpty else { return constants }
        if constantFilter.refusesEverything { return [:] }
        guard constants.values.contains(where: constantFilter.refuses) else { return constants }
        return constants.filter { !constantFilter.refuses($0.value) }
    }
}
