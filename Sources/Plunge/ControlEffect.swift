//
//  ControlEffect.swift
//  Plunge
//
//  What a control Behavior writes, beyond its ordinary results.
//

/// **A write to the continuation**, for the control Behaviors that need more than
/// a `Router` onto `.exec` can say. `Behavior.act` applies these in order, then
/// pushes the `.result`s, exactly as the old direct-write bodies did.
nonisolated enum ControlEffect: Sendable {
    /// An ordinary result, pushed after the continuation writes.
    case result(Router)
    /// Put `items` on top of `.exec` in reading order, so the first runs first:
    /// how `.codeDo` runs a code block's contents.
    case place([any Item])
    /// Push `payload`, then insert `token` into `.exec` `depth` items below it
    /// (clamped): how `.iteratorPlay` schedules its next pass.
    case bury(any Item, depth: Int, under: [Router])
    /// Put `item` in ADF `slot`, or empty it (nil): how a store, and a call that
    /// advanced or finished an iterator, write the slots (2026-12-15).
    case storeADF(Int, (any Item)?)
}
