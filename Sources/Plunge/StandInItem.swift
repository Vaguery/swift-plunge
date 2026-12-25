//
//  StandInItem.swift
//  Plunge
//
//  A literal standing in for a history the interpreter could not, or chose not
//  to, keep. Added 2026-11-07 for provenance completeness.
//

/// A literal that **stands in for a lost history**, and says so.
///
/// The crux rule is: running an item's crux reproduces the item's value on its
/// stack, and every literal that stands in for a history is marked. A bare
/// literal would reproduce the value too, but it can't be told apart from a
/// literal the program really contained, so nothing could count how much of a
/// run's provenance is actually derived. A stand-in is that mark.
///
/// **It runs as the literal it replaces.** On `.exec`, `Interpreter.step` pushes a
/// copy of `value` whose `call` is this stand-in, so a replay reproduces the
/// original item exactly, history included. It never rests on a stack of its own
/// (`PushStack.defaultStack(for:)` is `nil`, as for `InstructionItem`).
///
/// **It names its cause.** `source` is the instruction that observed or produced
/// the value (`nil` for the interpreter's own diagnostics), and `reason` says why
/// the history is missing:
///
/// - `.observed`: the value was read from transient execution state, such as a
///   stack's depth or the step count, so re-running the instruction on a fresh
///   interpreter would find a different world (provenance law 4b). Prints as
///   `«observed .boolStackDepth: 4»`.
/// - `.elided`: the history existed but was over the `maxCallWeight` or
///   `maxCallDepth` budget, so it was dropped at the push boundary. Prints as
///   `«elided .intAdd: 4537»`.
/// - `.minted`: a constant the instruction supplies itself, such as the 0 a
///   `.codeDoTimes` counts from. No history is lost (the instruction *is* the
///   cause), but without the mark it would be indistinguishable from a
///   substitution. Prints as `«minted .codeDoTimes: 0»`.
///
/// **It is a literal leaf.** Its own `call` is always empty, so `crux()` emits it
/// unchanged and every downstream crux carries it, which is what lets a probe
/// count stand-ins. Assigning a `call` is ignored.
///
/// **It is not forbidden anywhere.** A stand-in in evolved code is just a
/// labeled constant, so there's no need for a category of instruction that
/// programs may not contain.
public nonisolated struct StandInItem: Item, Equatable, Pretty {

    /// Why the history is missing.
    public enum Reason: String, Sendable, Codable {
        /// Read from transient execution state (provenance law 4b).
        case observed
        /// Over the provenance budget, and dropped at the push boundary.
        case elided
        /// A constant the instruction supplies itself; nothing is lost.
        case minted
        /// A placeholder's mark inside a function derivation
        /// (`.codePushAllFunctions`): `value` is the hole's number, not the
        /// placeholder. It never leaves the derivation's sandbox: a derived
        /// function records its holes as positions (`FunctionItem.Hole`).
        case hole
        /// The value of work that read nothing but constants, put in place of that
        /// work by a distilled crux (`Item.distilledCrux()`). `source` is the
        /// instruction that finished the work. Programs never make one.
        case distilled
    }

    /// The literal this stands in for, without a history of its own.
    public var value: any Item
    /// The instruction that observed or produced the value; `nil` for the
    /// interpreter's own diagnostics.
    public let source: PushInstruction?
    /// Why the history is missing.
    public let reason: Reason
    /// What the missing history read, for an elided or distilled stand-in: kept
    /// so a value whose history was dropped is still known to read an input (or
    /// not), and a distilled value to read constant slots (or not).
    let keptDependence: CruxDependence
    /// For an elided or distilled stand-in, the ``Item/fullSize`` of the history
    /// it replaced, so a crux that holds it is still as big as the work it
    /// stands for; 1 for any other.
    public let replacedSize: Int

    /// Always empty: a stand-in is a literal. Assignment is ignored.
    public var call: [any Item] {
        get { [] }
        // swiftlint:disable:next unused_setter_value
        set { }
    }
    public var callWeight: Int { Int(CallMeasure.literal.weight) }
    public var callDepth: Int { Int(CallMeasure.literal.depth) }
    /// What the value depends on: for an observed stand-in, the run's state; for
    /// an elided one, whatever its dropped history read; for a minted one,
    /// nothing, since the instruction supplies it. A hole's mark depends on the
    /// derivation's state.
    public var cruxDependence: CruxDependence {
        switch reason {
        case .observed, .hole: .context
        case .elided, .distilled: keptDependence
        case .minted: []
        }
    }
    public var weight: Int { value.weight }
    public var nestingDepth: Int { value.nestingDepth }

    /// A stand-in for `value`, which is stored without its history.
    /// For an elided or distilled stand-in, `value`'s history is the one replaced,
    /// and its ``Item/fullSize`` is kept as ``replacedSize``.
    public init(standingInFor value: any Item, source: PushInstruction?, reason: Reason) {
        let keeps = reason == .elided || reason == .distilled
        self.init(standingInFor: value, source: source, reason: reason, dependence: value.cruxDependence,
                  replacedSize: keeps ? value.fullSize : 1)
    }

    /// A stand-in whose dropped history read `dependence` and was `replacedSize`
    /// in full: for rebuilding an elided or distilled stand-in, whose value no
    /// longer carries its history.
    init(standingInFor value: any Item, source: PushInstruction?, reason: Reason, dependence: CruxDependence,
         replacedSize: Int = 1) {
        var bare = value
        bare.call = []
        self.value = bare
        self.source = source
        self.reason = reason
        let keeps = reason == .elided || reason == .distilled
        self.keptDependence = keeps ? dependence : []
        self.replacedSize = keeps ? max(1, replacedSize) : 1
    }

    /// Whether this stand-in keeps what its missing history read (elided and
    /// distilled ones do), so an archive must keep it too.
    var keepsDependence: Bool { reason == .elided || reason == .distilled }

    /// The item this stand-in releases when it runs: `value`, whose `call` is
    /// this stand-in when recording, so a replay reproduces the original exactly.
    func released(_ recording: ProvenanceRecording) -> any Item {
        var item = value
        item.call = recording([self])
        return item
    }

    public static func == (lhs: StandInItem, rhs: StandInItem) -> Bool {
        lhs.value.isEqual(to: rhs.value) && lhs.source == rhs.source && lhs.reason == rhs.reason
    }

    /// `«observed .intStackDepth: 4»`: the reason, the instruction that observed
    /// or produced the value (`interpreter` for the interpreter's own diagnostics),
    /// and the literal it stands in for.
    public func pretty() -> String {
        let name = source.map { ".\($0.rawValue)" } ?? "interpreter"
        return "«\(reason.rawValue) \(name): \(value.pretty())»"
    }
}

nonisolated extension Item {
    /// This item as a constant slot holds it: the plain value, with no history.
    /// A stand-in gives the value it stands for.
    ///
    /// A constant slot is read by `.constantN`, and the value's history is then
    /// that read. A stand-in keeps its own mark whatever history it is given, so
    /// one bound to a slot would go on saying that the program observed or
    /// distilled the value (`«observed .errorStackDepth: 84»`) in the crux of a
    /// program that only read its constant. Whatever makes a genome from a crux
    /// binds this instead (2026-12-25).
    public var plainLiteral: any Item {
        var value: any Item = self
        while let standIn = value.exactly(StandInItem.self) { value = standIn.value }
        value.call = []
        return value
    }

    /// This item, recorded as **observed** by `source`: its `call` is a single
    /// stand-in when recording, empty otherwise.
    ///
    /// For results read from transient execution state (provenance law 4b), such
    /// as `.boolStackDepth`, `.pushStepCount`, the "missing args" errors and the
    /// interpreter's own diagnostics. Re-running the instruction on a fresh
    /// interpreter would not find the same state, so the value is recorded as a
    /// literal, and the stand-in marks it as one and names its cause.
    @inline(__always)
    func observed(by source: PushInstruction?, _ recording: ProvenanceRecording) -> Self {
        marked(.observed, by: source, recording)
    }

    /// This item, recorded as a constant `source` supplies itself (`.minted`): its
    /// `call` is a single stand-in when recording, empty otherwise.
    @inline(__always)
    func minted(by source: PushInstruction, _ recording: ProvenanceRecording) -> Self {
        marked(.minted, by: source, recording)
    }

    @inline(__always)
    private func marked(_ reason: StandInItem.Reason, by source: PushInstruction?,
                        _ recording: ProvenanceRecording) -> Self {
        // The "missing args" error is the commonest event in a random program, so
        // the search (recording off) must pay nothing here, not even a copy.
        guard recording.isOn else { return self }
        var marked = self
        marked.call = [StandInItem(standingInFor: self, source: source, reason: reason)]
        return marked
    }
}
