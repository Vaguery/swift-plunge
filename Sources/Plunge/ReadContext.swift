//
//  ReadContext.swift
//  Plunge
//
//  The read-only view a context read gets of the interpreter.
//

import DequeModule

/// **The interpreter, read-only**: everything a context read may consult — the
/// environment (constants and inputs), the clock, and the shape and contents of
/// the stacks — and nothing it could change. A context read is a source: what it
/// returns goes through the same `Router`s as any result.
///
/// It holds the interpreter rather than copying from it, so building one costs
/// nothing; what it exposes is only ever read.
nonisolated struct ReadContext {
    private let interpreter: Interpreter
    /// Where the arguments this instruction read and left sit now, on each
    /// stack: their depths, deepest first.
    private let left: [PushStack: [Int]]

    /// `claims` are the instruction's, already committed (`Planner.commit`): the
    /// ones not consumed say which arguments it read and left on their stacks.
    /// (A `.needs` claim is not consumed either and is set aside the same way; no
    /// body that reads a context makes one.)
    init(_ interpreter: Interpreter, after claims: [Claim] = []) {
        self.interpreter = interpreter
        guard claims.contains(where: { !$0.consumed }) else {
            left = [:]
            return
        }
        var left: [PushStack: [Int]] = [:]
        for claim in claims where !claim.consumed {
            // A claim's index was counted before the taken arguments above it went.
            let above = claims.count { $0.consumed && $0.stack == claim.stack && $0.index < claim.index }
            left[claim.stack, default: []].append(claim.index - above)
        }
        self.left = left.mapValues { $0.sorted(by: >) }
    }

    /// Work an `applying` body did that the step counter should see: steps run
    /// in a sub-interpreter by map, filter, reduce, an iterator's body or a
    /// function derivation. The body only reports it;
    /// `Behavior.act` adds it to the counter, so no body mutates the interpreter.
    let meter = WorkMeter()

    /// The steps left in this run's budget, less what this read has charged.
    var remainingSteps: Int { max(0, interpreter.config.stepLimit - interpreter.counter - meter.steps) }

    /// The heaviest item this run allows (`InterpreterSettings.maxItemWeight`),
    /// for a body that can tell its result is too heavy before building it.
    var maxItemWeight: Int { interpreter.config.maxItemWeight }
    /// The most points this run allows a code block (`InterpreterSettings.maxCodePoints`).
    var maxCodePoints: Int { interpreter.config.maxCodePoints }

    /// Reports `steps` of work done (see `meter`).
    func charge(_ steps: Int) { meter.steps += steps }
    /// A fresh `.binding` key: the interpreter's next, counting down past those this
    /// read has already drawn. `Behavior.act` moves the counter past them.
    func freshKey() -> Int {
        defer { meter.keysDrawn += 1 }
        return interpreter.nextRefKey - meter.keysDrawn
    }

    /// The constant bindings (`.constant(3)`, `.constant(58)`), each of any type.
    var constants: [PushInstruction: any Item] { interpreter.constants }
    /// The input bindings (`.input0` …).
    var inputs: [PushInstruction: any Item] { interpreter.inputs }
    /// What each ADF slot holds, nil for an empty one.
    var adfs: [(any Item)?] { interpreter.adfs }
    /// This run's instructions: the language, less any the run disabled
    /// (`RunnerConfiguration.disabledBehaviors`). A sandbox runs with the same
    /// table, so a disabled instruction stays disabled inside a function.
    var behaviors: BehaviorTable { interpreter.behaviors }
    /// Steps completed before this one (`.pushStepCount`).
    var stepCount: Int { interpreter.counter }
    /// How many sandboxes deep this run is (`Interpreter.sandboxDepth`).
    var sandboxDepth: Int { interpreter.sandboxDepth }
    /// Whether this run may start a sandbox of its own (`Interpreter.maxSandboxDepth`).
    var maySandbox: Bool { interpreter.sandboxDepth < Interpreter.maxSandboxDepth }
    /// The functions this run already derived from a code block with these contents:
    /// nil if none was derived, `.some(nil)` if its derivation was refused.
    func derivation(of key: String) -> [FunctionItem]?? { interpreter.derivations[key] }
    /// Records a code block's derivation for the rest of the run.
    func remember(_ functions: [FunctionItem]?, for key: String) { interpreter.derivations[key] = functions }
    /// Whether the step before this one placed anything on `.error`.
    var previousStepErred: Bool { interpreter.lastErrorStep == interpreter.counter - 1 }
    /// Whether provenance is being recorded.
    var recording: ProvenanceRecording { interpreter.recording }

    /// How many items `stack` holds.
    func depth(of stack: PushStack) -> Int {
        noteLooking(at: stack)
        return interpreter.stacks[stack]?.count ?? 0
    }

    /// The whole of `stack`, top first. A copy-on-write value: reading it copies
    /// nothing.
    func items(of stack: PushStack) -> Deque<any Item> {
        noteLooking(at: stack)
        return interpreter.stacks[stack] ?? []
    }

    /// `stack` without the arguments this instruction read from it and left, top
    /// first: what the run holds *beside* the instruction's own arguments.
    ///
    /// An instruction's arguments are out of play while it works, whether it
    /// takes them or reads them and puts them back (the maintainer's ruling,
    /// 2026-12-30). So whatever a body draws from the run beyond its arguments,
    /// such as the fillers for a function's holes, it draws from here, and an
    /// argument is never also a filler. Until then a query that left its
    /// collection could fill a hole of the collection's type with the collection
    /// itself, and its record pushed that one item twice (#155).
    ///
    /// With nothing read from `stack` this is `items(of:)` and copies nothing;
    /// otherwise it copies the stack once.
    func itemsBesideArguments(of stack: PushStack) -> Deque<any Item> {
        var items = self.items(of: stack)
        // Deepest first, so a removal moves none of the others.
        for depth in left[stack] ?? [] where depth < items.count { items.remove(at: depth) }
        return items
    }

    #if DEBUG
    /// Collects the stacks a body looks at on one interpreter (not the
    /// sub-interpreters a map runs), so a test can hold each Behavior's
    /// `observes` to what it reads. Debug builds only.
    final class StackWatch: @unchecked Sendable {
        let target: ObjectIdentifier
        var stacks: Set<PushStack> = []
        init(_ interpreter: Interpreter) { target = ObjectIdentifier(interpreter) }
    }
    @TaskLocal static var watch: StackWatch?
    private func noteLooking(at stack: PushStack) {
        if let watch = Self.watch, watch.target == ObjectIdentifier(interpreter) { watch.stacks.insert(stack) }
    }
    #else
    @inline(__always) private func noteLooking(at stack: PushStack) {}
    #endif

    /// How many errors of `kind` are on `.error`, from the running tally.
    func errorCount(of kind: ErrorKind) -> Int { interpreter.stacks.errorCount(of: kind) }
}


/// The work a context read reports (`ReadContext.meter`).
nonisolated final class WorkMeter {
    var steps = 0
    /// Fresh `.binding` keys drawn (`freshKey`).
    var keysDrawn = 0
}
