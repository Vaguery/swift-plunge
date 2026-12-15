//
//  BehaviorBody.swift
//  Plunge
//
//  What a Behavior's code is allowed to see and return.
//

/// **A Behavior's body, by what it may touch.** No body mutates the interpreter:
/// each returns what it wants done, and `Behavior.act` is the one place that does
/// it. So the class a Behavior declares is enforced by the type of its body, not
/// just checked by a test.
///
/// | Body | Sees | Returns | Class |
/// |---|---|---|---|
/// | `values` | its arguments | results | operation, or control writing `.exec` by `Router` |
/// | `structural` | one stack, read-only | a position effect, or a loop | structural |
/// | `contextRead` | the interpreter, read-only | results | context read |
/// | `applying` | its arguments, and the environment read-only | results, and work done | operation that runs a function |
/// | `control` | its arguments | continuation writes and results | control |
/// | `controlApplying` | its arguments, and the environment | continuation writes, results, work | control |
/// | `channel` | its arguments | the items to put on `.print` | channel |
nonisolated enum BehaviorBody: Sendable {
    case values(@Sendable ([any Item], ProvenanceRecording) -> [Router])
    case structural(PushStack, @Sendable ([any Item], StackView) -> StructuralStep)
    case contextRead(@Sendable ([any Item], ReadContext) -> [Router])
    /// An operation that runs a function (map, filter, reduce): a function of its
    /// arguments *and* the environment its function sees (constants, inputs), as
    /// a constant is. It may report work done in sub-interpreters, which `act`
    /// charges to the run.
    case applying(@Sendable ([any Item], ReadContext) -> [Router])
    case control(@Sendable ([any Item], ProvenanceRecording) -> [ControlEffect])
    /// Control that may run a function in a sub-interpreter, as `applying` does:
    /// the iterator passes, since an unfolding iterator applies its step function
    /// each pass (2026-12-15). The context is made only when the body asks for it
    /// (the third argument), so a pass that applies nothing pays nothing for it;
    /// work done is charged to the run.
    case controlApplying(@Sendable ([any Item], ProvenanceRecording, () -> ReadContext) -> [ControlEffect])
    case channel(@Sendable ([any Item], ProvenanceRecording) -> [any Item])
}
