@testable import Plunge

// Helpers shared by every suite for writing programs by instruction name.

/// A run of instructions as program items: each name becomes an `InstructionItem`.
///
/// `instructions(.input(0), .constant(0), .intAdd)` is the program `( .input(0) .constant(0) .intAdd )`.
/// Join it to literal items with `+`, or use ``instruction(_:)`` inside a mixed array literal.
func instructions(_ names: PushInstruction...) -> [any Item] {
    names.map { InstructionItem($0) }
}

/// One instruction as a program item, for an array that mixes instructions with literal items:
/// `[IntItem(2), IntItem(3), instruction(.intAdd)]`.
func instruction(_ name: PushInstruction) -> InstructionItem {
    InstructionItem(name)
}
