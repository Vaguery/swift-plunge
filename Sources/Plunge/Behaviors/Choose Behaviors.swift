//
//  Choose Behaviors.swift
//  Plunge
//
//  `.xChoose`, for every stack but `.exec` (2026-12-19): a conditional with no
//  code blocks. `x y b .intChoose` gives x when b is true and y otherwise.
//
//  **It is a function of three values, and records all three** (the user's
//  ruling: "an arity-3 one-output function over `(X X bool) -> X`"). The other
//  conditionals choose code (`.codeIf`, `.codeWhen`, `.codeDoIf`) and record
//  nothing, so the bool that chose is in no result's crux, and the branch not
//  taken has no history at all. Here both values exist before the choice, so
//  the result's history is `x y b .xChoose`: its crux carries the test and both
//  alternatives, and gives the right value on a case where the test comes out
//  the other way.
//
//  **Written `x y b`**: the values first and whatever chooses between them last,
//  as a mask is written last (`a b m .vecXSelect`), and true picks the
//  first-written, as it does there. On `.bool` all three are bools, and the top
//  one chooses.
//
//  **It consumes all three**, the bool too (the user's ruling: "like
//  `.codeIf`"), where a mask is read and left.
//
//  It is named as the stack family is, one for each stack, but it is not one of
//  that family: those move items and record nothing, and this makes a value.
//  `.exec` has none, since `.codeIf` is that choice.
//

nonisolated extension Interpreter {

    /// The stacks with a `Choose`: every stack with a generated family but `.exec`.
    static let chooseStacks: [PushStack] = generatedFamilyStacks.filter { $0 != .exec }

    /// The name of `stack`'s `Choose`.
    static func chooseInstruction(on stack: PushStack) -> PushInstruction {
        PushInstruction(rawValue: "\(stack.rawValue)Choose")!
    }

    /// `x y b .xChoose` on `stack`. The bool is taken first, so on `.bool` it is
    /// the top one; then y, then x.
    static func chooseBehavior(on stack: PushStack) -> Behavior {
        let label = chooseInstruction(on: stack)
        return Behavior(label, requires: [.takes(.bool), .takes(stack), .takes(stack)], tags: [],
                        behaviorClass: .operation, body: .values { a, recording in
            let (test, second, first) = (a[0].exactly(BoolItem.self)!, a[1], a[2])
            let chosen = test.value ? first : second
            guard recording.isOn else { return [Router(stack, chosen)] }
            return [Router(stack, stamped(chosen, [first, second, test, InstructionItem(label)]))]
        }, produces: .results([stack]))
        .described("Chooses between two \(stack.plural) by a bool: `x y b .\(label)` gives x when b is true and y "
                   + "otherwise, taking all three"
                   + (stack == .bool ? " (the top bool chooses)" : "")
                   + "; the result records both and the bool.")
    }

    static let chooseBehaviors: [PushInstruction: Behavior] =
        Dictionary(uniqueKeysWithValues: chooseStacks.map { (chooseInstruction(on: $0), chooseBehavior(on: $0)) })
}
