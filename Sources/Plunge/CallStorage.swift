//
//  CallStorage.swift
//  Plunge
//
//  An item's history, stored behind one optional reference, and its measure.
//  Split out of Items.swift, which keeps the `Item` protocol and the provenance law.
//

import Foundation


// An item's `callWeight` and `callDepth`, packed into the 8 bytes `callWeight`
// alone used to take. That matters: a small item (`IntItem` is a value, its
// `call` and this) must stay within the three words an `any Item` stores inline,
// or every one of them is boxed on the heap. Both halves saturate at
// `UInt32.max`, far above any budget.
//
/// The size and depth of an item's history, stored together.
public nonisolated struct CallMeasure: Sendable, Hashable {
    /// The size of the history: 1 for a literal.
    public let weight: UInt32
    /// How deeply the history nests: 0 for a literal.
    public let depth: UInt32
    /// What the history reads beyond its literals; see ``CruxDependence``.
    public let dependence: CruxDependence

    public init(weight: UInt32, depth: UInt32, dependence: CruxDependence = []) {
        self.weight = weight
        self.depth = depth
        self.dependence = dependence
    }

    /// A literal: an empty `call`, weight 1, depth 0, depending on nothing.
    public static let literal = CallMeasure(weight: 1, depth: 0)
}

/// An item's provenance, its `call` and that call's `CallMeasure`, behind one
/// optional reference: `nil`, and so free, for a literal.
///
/// **Why one reference.** An `any Item` holds a value of up to three words (24
/// bytes) inline; anything larger is put in a heap box, allocated each time such a
/// value is made into an `any Item` and freed with it. `call` (8 bytes) plus its
/// measure (8) left only one word for the value, so every string, character,
/// vector and error was boxed, which the Phase 4 profile found among the largest
/// per-step costs. With recording off (the search) every `call` is empty, so this is
/// `nil` and costs nothing to make or copy. With recording on, a non-empty `call`
/// costs one more allocation, for the box.
///
/// The box is immutable; assigning `call` replaces it, so items keep value
/// semantics.
///
/// **Members** ride in the same box. A vector's or string's elements
/// are raw values, so they cannot carry a history of their own; when recording,
/// the container keeps each element's origin, as a piece table (`Pieces`), for the
/// extraction instructions to hand back (the containment law, `Containment`). Only
/// an item with a `call` keeps them: a literal's elements are addressed from the
/// literal, and assigning a new `call` (elision, a stand-in) drops them with the
/// history they belong to. They cost little memory beyond the runs themselves,
/// because every source and item they name is also reachable from the
/// container's `call`.
nonisolated struct CallStorage: Sendable {
    /// Immutable to everyone but its own release: `call` and `members` are
    /// emptied only by `deinit` and by `detach(into:)`, and only when nothing else
    /// holds the box, which is why the unchecked `Sendable` is sound.
    private final class Box: @unchecked Sendable {
        var call: [any Item]
        let measure: CallMeasure
        var members: Pieces?
        /// The program position this item was loaded from, for a source trace
        /// (`SourceTrace`); -1 when untagged. Set only in a literal's empty box.
        var origin: Int32 = -1
        /// The value an input or constant token read, for a history to show
        /// (`InstructionItem.readValue`). Set only in a literal's empty box.
        var readValue: (any Item)?
        init(call: [any Item], measure: CallMeasure, members: Pieces?) {
            self.call = call; self.measure = measure; self.members = members
        }

        /// **Freeing a deep history without recursion.** Freed the ordinary way,
        /// a history costs stack frames per level, and an item too large to sit
        /// inline in an `any Item` (a code block, a binding, an iterator) costs more:
        /// on a concurrency worker thread a chain of code blocks crashed the process at
        /// 950 levels in release and under 800 in debug (measured 2026-11-10). So a
        /// deep one is taken apart from a work list instead: each item hands over
        /// its own history when nothing else holds it, and is then freed empty.
        /// A shallow history is freed the ordinary way, which is cheaper.
        deinit {
            guard measure.depth > CallStorage.drainDepth else { return }
            var work = call
            call = []
            CallStorage.appendItems(of: members, to: &work)
            members = nil
            CallStorage.drain(&work)
        }
    }
    private var box: Box?

    /// Histories at most this deep are freed by ordinary recursion.
    static let drainDepth: UInt32 = 32

    /// Frees `work` one item at a time, each first handing over whatever only it
    /// holds (`Item.detachForRelease(into:)`), so no release recurses.
    ///
    /// A code block's contents are handed over once however many blocks share
    /// them: a block copied by dup or yank shares its contents' storage, and a
    /// history can nest such copies inside one another, so handing over each
    /// copy's contents made freeing exponential in the nesting (2026-11-29: a
    /// rolled Collatz history took ten minutes to free). Each block's contents
    /// are held until the end and let go of most deeply nesting first, so that
    /// letting go of one frees only items whose own contents are still held:
    /// no release recurses. The arrays held keep their storage alive, so no
    /// address is reused while this runs.
    static func drain(_ work: inout [any Item]) {
        var opened = Set<UnsafeRawPointer>()
        var held: [(depth: Int, contents: [any Item])] = []
        while var item = work.popLast() {
            guard var block = item as? CodeItem else {
                item.detachForRelease(into: &work)
                continue
            }
            // Let go of the popped copy, so `block` alone holds what it held and can
            // hand it over.
            item = IntItem(0)
            block.callStorage.detach(into: &work)
            let contents = block.value, depth = block.nestingDepth
            block.value = []
            guard !contents.isEmpty,
                  let storage = contents.withUnsafeBufferPointer({ $0.baseAddress.map(UnsafeRawPointer.init) }),
                  opened.insert(storage).inserted else { continue }
            work.append(contentsOf: contents)
            held.append((depth, contents))
        }
        // Deepest nesting first: whatever nests inside an array is still held when
        // it goes. An order of release, not a ranking.
        held.sort { $0.depth > $1.depth }
        for index in held.indices { held[index].contents = [] }
    }

    /// The items a piece table names, for `drain`.
    static func appendItems(of members: Pieces?, to work: inout [any Item]) {
        guard let members else { return }
        for run in members.runs {
            switch run {
            case .item(let item): work.append(item)
            case .span(let source, _, _, _): work.append(source)
            }
        }
    }

    /// Moves this history into `work` if nothing else holds it, leaving it empty,
    /// so freeing it recurses no further (`drain`).
    mutating func detach(into work: inout [any Item]) {
        guard box != nil, isKnownUniquelyReferenced(&box), let unique = box else { return }
        work.append(contentsOf: unique.call)
        unique.call = []
        Self.appendItems(of: unique.members, to: &work)
        unique.members = nil
    }

    static let literal = CallStorage(box: nil)
    private init(box: Box?) { self.box = box }

    init(_ call: [any Item], members: Pieces? = nil) {
        box = call.isEmpty ? nil : Box(call: call, measure: CallMeasure.of(call), members: members)
    }

    var call: [any Item] { box?.call ?? [] }
    var measure: CallMeasure { box?.measure ?? .literal }
    var members: Pieces? { box?.members }

    /// A literal tagged with the program position it was loaded from, for a source
    /// trace (`SourceTrace`). Its history is still empty, so it is a literal to
    /// everything else; the box only carries the tag, and copies of the item share
    /// it. Giving the item a history replaces the box, and the tag with it.
    static func tagged(origin: Int) -> CallStorage {
        let box = Box(call: [], measure: .literal, members: nil)
        box.origin = Int32(clamping: origin)
        return CallStorage(box: box)
    }

    /// A literal token tagged with the value it read (an input or constant token
    /// in a history). Still a literal to everything else, like `tagged(origin:)`.
    static func reading(_ value: any Item) -> CallStorage {
        let box = Box(call: [], measure: .literal, members: nil)
        box.readValue = value
        return CallStorage(box: box)
    }

    /// The value this literal token read, if any.
    var readValue: (any Item)? { box?.readValue }

    /// The program position a source trace tagged this literal with, if any.
    var origin: Int? {
        guard let box, box.origin >= 0 else { return nil }
        return Int(box.origin)
    }

    /// The same history, members and depth, with `weight` as its measured weight
    /// (the length of its crux, which can be far below its tree's). The `call`
    /// array is shared, not copied, so the history is still the same node to
    /// `CruxSharing`.
    func remeasured(weight: Int) -> CallStorage {
        guard let box else { return self }
        return CallStorage(box: Box(
            call: box.call,
            measure: CallMeasure(weight: UInt32(clamping: weight), depth: box.measure.depth,
                                 dependence: box.measure.dependence),
            members: box.members))
    }
}

/// An item that keeps its history in a `CallStorage`: every item type but
/// `StandInItem`, which never has one. Lets the push boundary record a measured
/// weight (`Interpreter.elidingOverBudgetProvenance`).
nonisolated protocol HoldsCall: Item {
    var callStorage: CallStorage { get set }
}

nonisolated extension BoolItem: HoldsCall {
    @_documentation(visibility: internal)
    public mutating func detachForRelease(into work: inout [any Item]) { callStorage.detach(into: &work) }
}
nonisolated extension CharItem: HoldsCall {
    @_documentation(visibility: internal)
    public mutating func detachForRelease(into work: inout [any Item]) { callStorage.detach(into: &work) }
}
nonisolated extension CodeItem: HoldsCall {
    /// A code block hands over its contents as well as its history, so a history that
    /// runs through code blocks is freed without recursion too.
    @_documentation(visibility: internal)
    public mutating func detachForRelease(into work: inout [any Item]) {
        callStorage.detach(into: &work)
        work.append(contentsOf: value)
        value = []
    }
}
nonisolated extension DoubleItem: HoldsCall {
    @_documentation(visibility: internal)
    public mutating func detachForRelease(into work: inout [any Item]) { callStorage.detach(into: &work) }
}
nonisolated extension InstructionItem: HoldsCall {
    @_documentation(visibility: internal)
    public mutating func detachForRelease(into work: inout [any Item]) { callStorage.detach(into: &work) }
}
nonisolated extension IntItem: HoldsCall {
    @_documentation(visibility: internal)
    public mutating func detachForRelease(into work: inout [any Item]) { callStorage.detach(into: &work) }
}
nonisolated extension StringItem: HoldsCall {
    @_documentation(visibility: internal)
    public mutating func detachForRelease(into work: inout [any Item]) { callStorage.detach(into: &work) }
}
nonisolated extension VecBoolItem: HoldsCall {
    @_documentation(visibility: internal)
    public mutating func detachForRelease(into work: inout [any Item]) { callStorage.detach(into: &work) }
}
nonisolated extension VecDoubleItem: HoldsCall {
    @_documentation(visibility: internal)
    public mutating func detachForRelease(into work: inout [any Item]) { callStorage.detach(into: &work) }
}
nonisolated extension VecIntItem: HoldsCall {
    @_documentation(visibility: internal)
    public mutating func detachForRelease(into work: inout [any Item]) { callStorage.detach(into: &work) }
}
nonisolated extension VecStringItem: HoldsCall {
    @_documentation(visibility: internal)
    public mutating func detachForRelease(into work: inout [any Item]) { callStorage.detach(into: &work) }
}
nonisolated extension ErrorItem: HoldsCall {
    @_documentation(visibility: internal)
    public mutating func detachForRelease(into work: inout [any Item]) { callStorage.detach(into: &work) }
}
nonisolated extension IteratorItem: HoldsCall {
    @_documentation(visibility: internal)
    public mutating func detachForRelease(into work: inout [any Item]) { callStorage.detach(into: &work) }
}

nonisolated extension HoldsCall {
    /// This item with `call` as its history, keeping its members: a fold
    /// (`CruxCompression.folded`) rewrites how the history is written, not where
    /// the elements came from.
    func recalled(_ call: [any Item]) -> any Item {
        var copy = self
        copy.callStorage = CallStorage(call, members: callStorage.members)
        return copy
    }

    /// This item with its weight measured as `weight`; see `CallStorage.remeasured`.
    func remeasured(weight: Int) -> any Item {
        var copy = self
        copy.callStorage = callStorage.remeasured(weight: weight)
        return copy
    }
}

nonisolated extension CallMeasure {
    /// The measure of a `call`; see `Item.measureCall`.
    static func of(_ call: [any Item]) -> CallMeasure {
        var weight: UInt32 = 1
        var deepest: UInt32 = 0
        for child in call {
            let (sum, overflowed) = weight.addingReportingOverflow(UInt32(clamping: child.callWeight))
            weight = overflowed ? .max : sum
            deepest = max(deepest, UInt32(clamping: child.callDepth))
        }
        if weight > reuseThreshold { weight = Swift.min(weight, withReuse(call)) }
        let depth: UInt32 = call.isEmpty ? 0 : (deepest == .max ? .max : deepest + 1)
        return CallMeasure(weight: weight, depth: depth, dependence: CruxDependence.of(call))
    }

    /// Above this weight, `of` also looks for reuse among the arguments
    /// (`withReuse`). Below it, the plain sum is cheap and already within budget.
    static let reuseThreshold: UInt32 = 1_024

    /// What one reuse can add to a crux: a copy where the node is used again
    /// (`.xDup`, or `n .xYankDup`, at most two items), and as much again where it
    /// was first written, now that it is built once and copied.
    static let reuseCost: UInt32 = 4

    /// The weight with reuse counted as reuse. An argument that is the same node
    /// as an earlier argument, or that is itself an argument of another argument,
    /// is built once by the crux (`CruxSharing`), so it costs `reuseCost` here, not
    /// its weight again.
    ///
    /// **Why it matters.** A query leaves its arguments, so a run of queries
    /// builds each value from the ones before it, and the plain sum counts the
    /// shared part once per use. Over budget, every push then measured its crux
    /// by walking the whole history (`Interpreter.withinBudget`): a chain of 1,500
    /// `.boolLTE` results, each read from the two before it, took 130 times as
    /// long to replay with provenance as without (found 2026-11-14, crux fuzz).
    ///
    /// **Why decisions don't change.** This weight is still at least the crux's
    /// length, so an item kept without measuring would also have been kept after
    /// measuring, and an item over it is still measured exactly. Only how often
    /// the crux is measured changes.
    static func withReuse(_ call: [any Item]) -> UInt32 {
        let arguments = CruxSharing.argumentCount(call)
        let keys = call.prefix(arguments).map(CruxSharing.shareableKey)
        // Nodes that are arguments of some argument.
        var inner = Set<CruxSharing.Key>()
        for (child, key) in zip(call, keys) where key != nil {
            let grandchildren = child.call
            for grandchild in grandchildren.prefix(CruxSharing.argumentCount(grandchildren)) {
                if let innerKey = CruxSharing.shareableKey(grandchild) { inner.insert(innerKey) }
            }
        }
        var seen = Set<CruxSharing.Key>()
        var weight: UInt32 = 1
        for (index, child) in call.enumerated() {
            var cost = UInt32(clamping: child.callWeight)
            if index < arguments, let key = keys[index], !seen.insert(key).inserted || inner.contains(key) {
                cost = reuseCost
            }
            let (sum, overflowed) = weight.addingReportingOverflow(cost)
            weight = overflowed ? .max : sum
        }
        return weight
    }
}
