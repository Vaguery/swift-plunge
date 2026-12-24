//
//  Runs Parting.swift
//  PlungeTests
//
//  Where two runs of one program part, and what parted them (2026-12-24).
//
//  One program run on two cases does the same things, step for step, until
//  some instruction does something different. After that the stacks differ, so
//  later instructions starve, find other items or take other branches, and
//  none of that explains anything the first difference does not. This tool
//  finds the first difference and names its kind.
//
//  It exists to size the gaps in the decision log. A kind the log records
//  (a conditional, a pick by a computed int, a counted loop) is one a tool can
//  already reconcile. A kind it does not record (an iterator's passes, a
//  refusal that depends on a value, a search that found another item) is one
//  where two runs part with nothing to say why.
//
//  **How two runs are kept in step.** Both interpreters take one step at a
//  time. They are in step while their stacks have the same depths and `.exec`
//  holds the same kinds of item in the same order (an instruction by its name,
//  anything else by the stack it rests on). Values are not compared: two cases
//  are supposed to hold different values. So a difference in values alone is
//  not a parting. Three things are, each read at the step it happens:
//
//  1. **A logged choice differs.** Both runs keep a decision log, and the
//     decisions made at this step are compared. This is the only way to see a
//     choice that leaves the depths alone: a yank from another depth, a read of
//     another input. A parting found this way is one the logs show.
//  2. **The plan differs.** One run starves and the other does not, a search
//     misses in one, or a search takes an item at another depth. Read from the
//     plan the instruction is about to run (`Behavior.plan(on:)`), as the
//     starvation probe reads it.
//  3. **The stacks differ afterward**: a new error in one run only, a loop that
//     ended in one, a result that landed elsewhere.
//
//  **What explains a parting.** Two records can: the decision log, as in 1, and
//  the refusal log (`RecorderTarget.refusals`), which holds every error that
//  was not starvation. Both runs keep both. A parting found by its plans or by
//  the stacks afterward is one the refusal log shows when the two runs recorded
//  different refusals at that step: one divided by zero and the other did not,
//  or one's lookup found nothing.
//
//  A tool for analysis, not part of the library: it reaches the interpreter's
//  internals. The experiment that uses it is in this folder, off unless asked
//  for; `Runs Parting Tests` checks the tool itself on small programs.
//

import Foundation
@testable import Plunge

/// The first step at which two runs of one program did different things.
nonisolated struct Parting {

    /// What kind of event parted the runs.
    enum Kind: String, CaseIterable {
        // Kinds the decision log records.
        case conditional = "a conditional"
        case depthPick = "a pick by depth or count"
        case keyLookup = "a binding looked up by key"
        case codePoint = "a code point by index"
        case slotRead = "an input or constant by slot"
        case countedLoop = "a counted loop's count"
        // Kinds it does not.
        case whileTest = "a while-loop's test"
        case iteratorPasses = "an iterator's passes"
        case refusal = "a refusal that depends on a value"
        case miss = "a lookup or find that found nothing"
        case searchByShape = "a search down .function"
        case searchByData = "a search for an item of matching size"
        case starved = "starvation"
        case results = "results that depend on a value"
        case other = "something else"
    }

    /// The step at which they parted, counted from 0.
    let step: Int
    /// The instruction both runs ran at that step; nil when a literal parted
    /// them (one whose push was refused for size in one run).
    let instruction: PushInstruction?
    let kind: Kind
    /// Whether the two runs' decision logs show it: they logged different
    /// outcomes at that step. A parting found any other way (by the plans, or by
    /// the stacks afterward) is one the logs are silent about, whatever its kind.
    let logged: Bool
    /// Whether the two runs' refusal logs show it: at that step they recorded
    /// different refusals, by kind. Read only when `logged` is false, since a
    /// logged choice is taken as the explanation where there is one.
    let refused: Bool
    /// What each run did, for a reader.
    let detail: String
}


nonisolated enum RunsParting {

    /// One case: the inputs, and the constants both runs share.
    typealias Case = [PushInstruction: any Item]

    /// What an item on `.exec` is, for keeping two runs in step: an instruction
    /// by name, anything else by the stack it will rest on.
    static func execKind(_ item: any Item) -> String {
        if let instruction = item.exactly(InstructionItem.self) { return instruction.value.rawValue }
        if item.exactly(StandInItem.self) != nil { return "stand-in" }
        return PushStack.defaultStack(for: item)?.rawValue ?? "item"
    }

    /// The depths of every stack, and the kinds of what `.exec` holds.
    static func shape(of interpreter: Interpreter) -> [String] {
        PushStack.allStacks.map { "\($0.rawValue):\(interpreter.stacks[$0]?.count ?? 0)" }
            + (interpreter.stacks[.exec] ?? []).map(execKind)
    }

    /// A plan as text: what it would do, and for a ready plan, where each
    /// argument was found.
    static func text(_ plan: GatherPlan) -> String {
        switch plan {
        case .short(let stack): "short of \(stack.rawValue)"
        case .miss(let stack, _): "nothing fits on \(stack.rawValue)"
        case .ready(_, let claims): "ready " + claims.map { "\($0.stack.rawValue)@\($0.index)" }.joined(separator: " ")
        }
    }

    static let whileLoops: Set<PushInstruction> = [.codeWhile, .codeDoWhile, .functionWhile]

    /// Whether an instruction plays, steps or collects an iterator: one that
    /// takes or reads an item from `.iterator`, or one of the `Iterate` family,
    /// which build an iterator and play it in one instruction.
    static func isIteratorInstruction(_ name: PushInstruction) -> Bool {
        guard let signature = Interpreter.signatures[name] else { return false }
        return signature.consumes[.iterator] != nil || signature.reads[.iterator] != nil
            || name.rawValue.hasSuffix("Iterate")
    }

    /// The kind of a logged decision.
    static func kind(of decision: Decision) -> Parting.Kind {
        let name = decision.instruction
        if whileLoops.contains(name) { return .whileTest }
        if Decision.conditionals.contains(name) { return .conditional }
        if Decision.countedLoops.contains(name) { return .countedLoop }
        if Decision.sizeSearches.contains(name) { return .searchByData }
        if isIteratorInstruction(name) { return .iteratorPasses }
        if Decision.keyLookups.contains(name) { return .keyLookup }
        if Decision.codePoints.contains(name) { return .codePoint }
        if Decision.slotReads.contains(name) { return .slotRead }
        return .depthPick
    }

    /// The kind of parting when two plans for `name` differ.
    static func kind(ofPlans one: GatherPlan, _ other: GatherPlan, for name: PushInstruction) -> Parting.Kind {
        /// The stack a search was made on, when a plan names one.
        func searched(_ plan: GatherPlan) -> PushStack? {
            if case .miss(let stack, _) = plan { return stack }
            return nil
        }
        if let stack = searched(one) ?? searched(other) {
            return stack == .function ? .searchByShape : .searchByData
        }
        if case .ready(_, let mine) = one, case .ready(_, let theirs) = other {
            // Both ready, with an argument found at another depth, or another
            // number of arguments altogether.
            let differing = zip(mine, theirs).first { $0.stack != $1.stack || $0.index != $1.index }
            if mine.count == theirs.count, let differing {
                return differing.0.stack == .function ? .searchByShape : .searchByData
            }
        }
        return .starved
    }

    /// A fresh interpreter loaded with `program` on one case, keeping a decision log.
    static func loaded(_ program: [any Item], inputs: Case, constants: Case,
                       settings: InterpreterSettings) -> Interpreter {
        let interpreter = Interpreter()
        interpreter.config = settings
        interpreter.load(inputs: inputs, constants: constants, program: program)
        interpreter.decisionLog = []
        interpreter.refusalLog = []
        return interpreter
    }

    /// The first step at which `program` does different things on two cases, or
    /// nil if the two runs stay in step to the end.
    static func firstParting(of program: [any Item], on first: Case, and second: Case, constants: Case = [:],
                             settings: InterpreterSettings = InterpreterSettings()) -> Parting? {
        let one = loaded(program, inputs: first, constants: constants, settings: settings)
        let other = loaded(program, inputs: second, constants: constants, settings: settings)
        // Two cases of one problem load alike; if these do not, nothing ran.
        guard shape(of: one) == shape(of: other) else { return nil }

        var step = 0
        while one.counter < settings.stepLimit, let next = one.stacks[.exec]?.first {
            let name = next.exactly(InstructionItem.self)?.value
            // A difference in the plans is a parting whatever follows, but whether
            // the logs show it is only known once the step has run.
            let planned = name.flatMap { partedByPlan($0, one, other, at: step) }
            let (errorsOne, errorsOther) = (one.stacks[.error]!.count, other.stacks[.error]!.count)
            let (madeOne, madeOther) = (one.decisionLog?.count ?? 0, other.decisionLog?.count ?? 0)
            let (refusedOne, refusedOther) = (one.refusalLog?.count ?? 0, other.refusalLog?.count ?? 0)
            one.step()
            other.step()
            // The refusals each run recorded at this step, by kind.
            let refused = (one.refusalLog ?? []).dropFirst(refusedOne).map(\.kind)
                != (other.refusalLog ?? []).dropFirst(refusedOther).map(\.kind)

            let decidedOne = Array((one.decisionLog ?? []).dropFirst(madeOne))
            let decidedOther = Array((other.decisionLog ?? []).dropFirst(madeOther))
            if decidedOne.map(\.outcome) != decidedOther.map(\.outcome),
               let decision = decidedOne.first ?? decidedOther.first {
                let outcomes = "\(decidedOne.map(\.outcome)) against \(decidedOther.map(\.outcome))"
                return Parting(step: step, instruction: name, kind: kind(of: decision), logged: true,
                               refused: false, detail: outcomes)
            }
            if let planned {
                return Parting(step: planned.step, instruction: planned.instruction, kind: planned.kind,
                               logged: false, refused: refused, detail: planned.detail)
            }
            if shape(of: one) != shape(of: other) {
                let raised = (kinds(of: one, since: errorsOne), kinds(of: other, since: errorsOther))
                let detail = "errors \(raised.0.map(\.rawValue)) against \(raised.1.map(\.rawValue))"
                return Parting(step: step, instruction: name, kind: kind(afterStep: name, errors: raised),
                               logged: false, refused: refused, detail: detail)
            }
            step += 1
        }
        return nil
    }

    /// The parting, if the two runs are about to run different plans for `name`.
    private static func partedByPlan(_ name: PushInstruction, _ one: Interpreter, _ other: Interpreter,
                                     at step: Int) -> Parting? {
        guard let behavior = one.behaviors[name] else { return nil }
        let (mine, theirs) = (plan(behavior, on: one), plan(behavior, on: other))
        guard text(mine) != text(theirs) else { return nil }
        // Whether the refusal logs show it is known only once the step has run.
        return Parting(step: step, instruction: name, kind: kind(ofPlans: mine, theirs, for: name),
                       logged: false, refused: false, detail: "\(text(mine)) against \(text(theirs))")
    }

    /// The plan `behavior` is about to run. The instruction is still on `.exec`
    /// and comes off first, as `step` takes it off before the Behavior looks.
    private static func plan(_ behavior: Behavior, on interpreter: Interpreter) -> GatherPlan {
        let token = interpreter.stacks[.exec]!.removeFirst()
        defer { interpreter.stacks[.exec]!.prepend(token) }
        return behavior.plan(on: interpreter)
    }

    /// The kinds of the errors a run raised since its `.error` stack held `count`.
    private static func kinds(of interpreter: Interpreter, since count: Int) -> [ErrorKind] {
        let errors = interpreter.stacks[.error]!
        return errors.prefix(max(0, errors.count - count)).compactMap { ($0 as? ErrorItem)?.kind }
    }

    /// The kind of parting when the stacks differ after a step whose plans and
    /// logged decisions agreed.
    private static func kind(afterStep name: PushInstruction?,
                             errors: ([ErrorKind], [ErrorKind])) -> Parting.Kind {
        guard let name else { return errors.0 != errors.1 ? .refusal : .other }
        if whileLoops.contains(name) { return .whileTest }
        if errors.0 != errors.1 {
            return (errors.0 + errors.1).contains(.notFound) ? .miss : .refusal
        }
        if isIteratorInstruction(name) { return .iteratorPasses }
        return .results
    }
}
