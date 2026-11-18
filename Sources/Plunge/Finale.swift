//
//  Finale.swift
//  Plunge
//
//  A run's last act: the functions left on `.function`, run as code
//  (swift-plunge #68; 2026-11-18). An experiment, off unless asked for.
//

/// What a run does with the functions left on `.function` once `.exec` empties.
///
/// A run often ends with functions it built and never used. A finale gives them a
/// turn: while `.exec` is empty and steps remain, the top function on `.function`
/// runs as code, exactly as `.functionDo` runs it, on the program's own stacks, its
/// instructions taking their arguments from the stacks as they run. The run then
/// goes on until `.exec` empties again, and the next function takes its turn.
///
/// The finale stops at the first function whose holes the stacks can't fill (a
/// stack holding fewer items than the function has holes on it, `.exec` included),
/// when `.function` is empty, or at the step limit. It begins only when `.exec`
/// emptied before the step limit; a run the limit cut short has no finale.
///
/// Only the root run has a finale. The sandboxes that run maps, filters and
/// function application start from the language's default settings, where it is
/// off, and a crux replay drops it (``InterpreterSettings/reconstructing``), since
/// the history it replays already holds what the finale did.
///
/// Every finale step is an ordinary step: it counts against the step limit, runs
/// through `.exec`, records provenance (a result's crux includes the `.functionDo`
/// that ran it) and is seen by every recorder.
public nonisolated enum Finale: String, Sendable, Codable, CaseIterable {
    /// Each leftover function, top first, runs as code by `.functionDo`.
    case functionsAsCode
}

/// What a run's finale did.
public nonisolated struct FinaleReport: Sendable, Codable, Equatable {
    /// Why a finale ended.
    public enum Stop: String, Sendable, Codable, CaseIterable {
        /// `.function` was empty.
        case noFunctions
        /// The top function's holes couldn't be filled from the stacks.
        case missingArgument
        /// The run reached its step limit.
        case stepLimit
    }

    /// How many functions ran.
    public var functionsRun = 0
    /// The steps the finale took.
    public var steps = 0
    public var stop = Stop.noFunctions

    public init(functionsRun: Int = 0, steps: Int = 0, stop: Stop = .noFunctions) {
        self.functionsRun = functionsRun
        self.steps = steps
        self.stop = stop
    }
}

nonisolated extension Interpreter {

    /// Runs the finale the settings ask for, if `.exec` is empty and steps remain;
    /// leaves `finaleReport` saying what it did (nil when it didn't begin).
    func runFinale() {
        finaleReport = nil
        guard config.finale != nil, stacks[.exec]?.isEmpty ?? true, counter < config.stepLimit else { return }
        var report = FinaleReport()
        let start = counter
        while true {
            guard counter < config.stepLimit else { report.stop = .stepLimit; break }
            guard let function = stacks[.function]?.first?.exactly(FunctionItem.self) else {
                report.stop = .noFunctions
                break
            }
            guard canFill(function) else { report.stop = .missingArgument; break }
            push(InstructionItem(.functionDo), to: .exec)
            report.functionsRun += 1
            while counter < config.stepLimit && !stacks[.exec]!.isEmpty {
                if counter & 0xFF == 0, Task.isCancelled { break }
                step()
            }
            if Task.isCancelled { break }
        }
        report.steps = counter - start
        finaleReport = report
    }

    /// Whether every stack holds at least as many items as `function` has holes on it.
    func canFill(_ function: FunctionItem) -> Bool {
        Set(function.holes.map(\.stack)).allSatisfy { stack in
            (stacks[stack]?.count ?? 0) >= function.holeCount(on: stack)
        }
    }
}
