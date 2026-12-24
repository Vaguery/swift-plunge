//
//  RecordedRefusal.swift
//  Plunge
//
//  One refusal, as the refusal log records it (2026-12-24).
//

/// **One error a run recorded that was not starvation**, with the step it
/// happened at: what a ``RecorderTarget/refusals`` recorder collects.
///
/// An instruction that has its arguments and cannot use them refuses: it leaves
/// an error and no result. Whether it does depends on the values, so the same
/// program can refuse on one case and not on another, and from that step on the
/// two runs differ. Nothing in a result's crux shows that, and nothing in the
/// decision log does either, since a refusal is not a choice: there is no other
/// way for it to go. This record is what a tool comparing two runs needs to say
/// that a refusal is where they parted.
///
/// The error is kept with its history. An error's crux is a program that
/// reproduces the refusal from its arguments, so ``error`` says which values
/// were refused and where they came from.
///
/// Starvation is not recorded here. A starved instruction took nothing, and its
/// own values decided nothing: what left the stack short was an earlier event.
public nonisolated struct RecordedRefusal: Sendable, Equatable, Codable {
    /// The step the error was recorded at (the run's step counter), as
    /// ``Decision/step`` is for a decision.
    public let step: Int
    /// The error, an ``ErrorItem``, history and all.
    public let error: AnyItem

    /// The error's kind; ``ErrorKind/other`` if it is somehow not an error.
    public var kind: ErrorKind { (error.item as? ErrorItem)?.kind ?? .other }

    /// The instruction that raised it; nil when the interpreter raised it on its
    /// own account, as it does a size refusal or a guard's stop.
    public var instruction: PushInstruction? { (error.item as? ErrorItem)?.source }

    /// Creates a record of `error`, raised at `step`.
    public init(step: Int, error: ErrorItem) {
        self.step = step
        self.error = AnyItem(error)
    }
}
