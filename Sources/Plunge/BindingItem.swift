//
//  BindingItem.swift
//  Plunge
//
//  A keyed binding on the `.binding` stack.
//

/// **A binding: an int key and the item bound to it.** The `.binding` stack holds
/// these, and a variable is every pair with one key: the topmost is its current
/// value, the ones below it are older values it shadows, so each variable is a
/// stack of its own.
///
/// - **Keys are ints.** `.binding` is empty at load. A fresh key, for a variable
///   the program makes with `.xRef`, is negative: −1, then −2
///   (`Interpreter.nextRefKey`). The keys from 0 up are the program's to compute.
/// - **The value is any item but a pair** (a pair of pairs has no binder). Until
///   2026-12-15 an iterator could not be bound either; Design Principles §10 is
///   about a loop's state leaking onto other stacks, not about storing the loop,
///   and a bound iterator is a generator (`.bindingRun`). A copy of an item, bound, keeps the
///   item's own history (law 1), so dereferencing it gives back the item with
///   its provenance intact.
/// - **The key is `value`**, as an iterator's cursor is: the part a pair is
///   addressed by.
///
/// A literal pair in a program lands on `.binding`, as a code block lands on `.code`.
/// One made by a binder records how to make it again (`BindingItem.rebuilt`).
public nonisolated struct BindingItem: Item, Pretty {
    /// The key.
    public var value: Int
    /// The item bound to the key.
    public let bound: any Item

    /// This item's provenance, behind one optional reference; see `CallStorage`.
    var callStorage = CallStorage.literal
    public var call: [any Item] {
        get { callStorage.call }
        set { callStorage = CallStorage(newValue) }
    }
    public var callMeasure: CallMeasure { callStorage.measure }
    public var callWeight: Int { Int(callStorage.measure.weight) }
    public var cruxDependence: CruxDependence { callStorage.measure.dependence }
    public var callDepth: Int { Int(callStorage.measure.depth) }

    /// Creates a binding of `key` to `bound`.
    public init(key: Int, bound: any Item, call: [any Item] = []) {
        self.value = key
        self.bound = bound
        self.callStorage = CallStorage(call)
    }

    /// The key.
    public var key: Int { value }

    /// The key and what it holds.
    public var weight: Int {
        let (sum, overflowed) = bound.weight.addingReportingOverflow(1)
        return overflowed ? Int.max : sum
    }

    /// A pair is a container: one level above what it holds.
    public var nestingDepth: Int { bound.nestingDepth + 1 }

    public func isEqual(to other: any Item) -> Bool {
        guard let other = other as? BindingItem else { return false }
        return value == other.value && bound.isEqual(to: other.bound)
    }

    /// `«bind: 3 -> 'a'»`. Rendered by `NestedRendering`, since the value can be a
    /// code block holding pairs.
    public func pretty() -> String {
        NestedRendering.render(self)
    }
}

nonisolated extension BindingItem: HoldsCall {}


nonisolated extension BindingItem {

    /// The binder for each stack whose items can be bound.
    static let binders: [PushStack: PushInstruction] = [
        .bool: .boolRef, .int: .intRef, .double: .doubleRef, .char: .charRef, .string: .stringRef,
        .code: .codeRef, .vecBool: .vecBoolRef, .vecInt: .vecIntRef, .vecDouble: .vecDoubleRef,
        .vecString: .vecStringRef, .function: .functionRef, .iterator: .iteratorRef
    ]

    /// **How a pair binding `bound` to `key` is made again**, for its `call`:
    /// bind `bound` with its type's binder, clear away what the binder leaves
    /// (the fresh key on `.int`, and `bound` itself, which it read), then re-key
    /// the new pair to `key`:
    ///
    ///     5 .intRef .intPop .intPop «observed .intRef: 12» .bindingRekey
    ///
    /// `key` carries its own history (a stand-in for a fresh key, or the
    /// argument a `.bindingRekey` was given). Nil for an item with no binder.
    static func rebuilt(binding bound: any Item, to key: any Item) -> [any Item]? {
        guard let stack = PushStack.defaultStack(for: bound), let binder = binders[stack] else { return nil }
        return [bound, InstructionItem(binder), InstructionItem(.intPop), InstructionItem(stack.popInstruction),
                key, InstructionItem(.bindingRekey)]
    }
}

nonisolated extension BindingItem {
    /// A pair hands over its history (`CallStorage.drain`); its bound value is
    /// freed with it, one level down.
    @_documentation(visibility: internal)
    public mutating func detachForRelease(into work: inout [any Item]) {
        callStorage.detach(into: &work)
    }
}
