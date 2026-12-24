//
//  RebuiltLoops.swift
//  Plunge
//
//  A crux whose loops over data are loops again. Added 2026-12-24.
//

/// **A crux in which a loop over a collection is written as a loop**, so that it
/// is right on a case whose collection has another length.
///
/// An answer made by looping over the data has one case's passes for its crux:
/// `( .inputNth ) .input8 .vecIntIterate .vecStringReadStack`, run on four
/// picks, has a crux that looks up four inputs and collects four strings. On
/// two picks that crux is wrong. Nothing in it is false, and each lookup reads
/// its own pick, but the number of them is the first case's.
///
/// ``Item/rebuildingLoops(counts:checking:settings:stack:)`` puts the loop back.
///
/// 1. The crux is written out with nothing shared, so every pass is spelled the
///    same way, and passes that differ only by an index are rolled into a
///    counted loop (``CruxCompression/rolledByIndex(_:)``).
/// 2. The run's decision log says how many passes each of its loops made and
///    what set that number (a ``Decision`` named ``Decision/Naming/count``). For
///    a loop over a collection the count has a crux of its own, the collection's
///    length. Each int in the rolled crux that equals a loop's passes is
///    replaced by that count's crux, and each that is one less by the count less
///    one.
/// 3. The result is replayed on every case given, and must give each case's own
///    answer.
///
/// **This is a search, not a rewrite**, as ``LoopMinimization`` is. A crux has
/// no way to know that a 4 in it is "as many as there were picks" and not a 4
/// the program wrote. The replacement is a guess, and it is kept only when the
/// rebuilt crux gives the right answer on every case, at least one of which
/// made a different number of passes. So the result is exactly as trustworthy
/// as the cases.
///
/// **It repairs, and does nothing else.** A plain crux that already gives every
/// case's answer comes back as it is, whatever numbers are in it.
///
/// **When it does not hold, the plain crux comes back** too (``program`` is
/// then `crux()` and ``loops`` is empty): when the passes are not all of one
/// shape, when no case of another length was given, or when the rebuilt crux
/// gives a wrong answer somewhere. ``fallback`` says which.
public nonisolated struct RebuiltLoops: Sendable {

    /// One loop that was put back.
    public struct Loop: Sendable {
        /// The passes it made on the case the item came from.
        public let passes: Int
        /// The crux of the int that set them: a program that leaves the count.
        public let count: [any Item]
    }

    /// Why the plain crux came back, from the least progress made to the most.
    public enum Fallback: String, Sendable, Codable, Comparable {
        /// Written out and rolled, the crux does not give the item's own value
        /// on the case it was made on, so nothing further was tried.
        case cruxNotReplayed
        /// The plain crux already gives every case's answer, so there is
        /// nothing to repair. A number in it that equals a loop's passes is left
        /// as the number it is: replacing it could only be checked on the cases
        /// given, and would be a guess about every other.
        case notNeeded
        /// The run logged no loop of two passes or more whose count read the
        /// case.
        case noLoopOverData
        /// Every such count gives the same number on every case given, so
        /// nothing checked could tell a count from a constant.
        case noCaseOfAnotherLength
        /// The rolled crux holds no int equal to a loop's passes, or to one
        /// less: the loop is not in this item's history, or its passes are not
        /// written as a number there.
        case countNotInCrux
        /// Ints that equal the passes were there, and no choice of them gave
        /// every case's answer.
        case noChoiceHeld

        public static func < (one: Fallback, other: Fallback) -> Bool { one.progress < other.progress }

        private var progress: Int {
            switch self {
            case .cruxNotReplayed: 0
            case .notNeeded: 1
            case .noLoopOverData: 2
            case .noCaseOfAnotherLength: 3
            case .countNotInCrux: 4
            case .noChoiceHeld: 5
            }
        }
    }

    /// The crux with its loops rebuilt; the item's plain crux when none held.
    public let program: [any Item]
    /// The loops rebuilt, in the order the run started them. Empty when the plain
    /// crux came back.
    public let loops: [Loop]
    /// How many cases the result was replayed on.
    public let casesChecked: Int
    /// When the plain crux came back, why: the furthest any of the run's loops
    /// got. Nil when a loop was rebuilt.
    public let fallback: Fallback?

    /// Whether any loop was rebuilt.
    public var isRebuilt: Bool { !loops.isEmpty }
}

/// A case, and the answer the program itself gave on it.
public typealias CruxAnswer = (given: CruxCase, answer: any Item)

nonisolated extension Item {
    /// This item's crux with its loops over data rebuilt as loops, checked on
    /// `answers`, or its plain crux where that does not hold. See
    /// ``RebuiltLoops``.
    ///
    /// - Parameters:
    ///   - counts: The decisions of the run that made the item
    ///     (a ``RecorderTarget/decisions`` trace). Only its counts are read.
    ///   - answers: Cases to check against, each with the answer the program
    ///     gave there on the item's stack. The first is the case the item was
    ///     made on. A loop is rebuilt only if some case made another number of
    ///     passes.
    ///   - settings: The limits to replay under; the defaults, relaxed as every
    ///     replay of a crux is.
    ///   - stack: The stack the item rests on, when that is not its type's own.
    public func rebuildingLoops(counts: [Decision], checking answers: [CruxAnswer],
                                settings: InterpreterSettings = InterpreterSettings(),
                                stack: PushStack? = nil) -> RebuiltLoops? {
        guard let stack = stack ?? PushStack.defaultStack(for: self), !answers.isEmpty else { return nil }
        func plain(_ why: RebuiltLoops.Fallback) -> RebuiltLoops {
            RebuiltLoops(program: crux(), loops: [], casesChecked: answers.count, fallback: why)
        }
        let replayer = LoopRebuilder(settings: settings, stack: stack, answers: answers)
        // Every pass spelled alike, then rolled.
        let current = CruxCompression.rolledByIndex(LoopRebuilder.flattenedIndexFirst(self))
        // Rolled, it must still be this item's crux on the case it came from. It
        // is not yet right on a case of another length: that is what replacing
        // the counts is for.
        guard replayer.gives(answers[0], current) else { return plain(.cruxNotReplayed) }
        // A rebuild repairs a crux that is wrong somewhere. One that is right on
        // every case is left alone (found 2026-12-24, on programs a search made:
        // replacing a 3 that only happened to equal a loop's passes held on the
        // twelve cases checked and was wrong on a third of the others).
        guard !replayer.holds(current) else { return plain(.notNeeded) }

        let tried = replayer.replacingCounts(counts, in: current)
        guard !tried.loops.isEmpty else { return plain(tried.furthest) }
        return RebuiltLoops(program: tried.program, loops: tried.loops, casesChecked: answers.count, fallback: nil)
    }
}

/// Replays candidate cruxes on the cases and compares them with the answers.
private nonisolated struct LoopRebuilder {
    let settings: InterpreterSettings
    let stack: PushStack
    let answers: [CruxAnswer]

    /// What `program` leaves on top of `stack` on one case, or nil when it does
    /// not finish.
    func replay(_ program: [any Item], _ given: CruxCase, on stack: PushStack) -> String? {
        let room = max(settings.stepLimit, CruxCompression.replaySteps(program) * 2 + program.count)
        let redo = Interpreter()
        redo.config = settings.reconstructing
        redo.config.recordsProvenance = false
        redo.config.stepLimit = room
        redo.load(inputs: given.inputs, constants: given.constants, program: program)
        redo.run(stepLimit: room)
        guard redo.stacks[.exec]!.isEmpty else { return nil }
        return redo.stacks[stack]!.first?.pretty()
    }

    /// Whether `program` gives one case's own answer.
    func gives(_ answer: CruxAnswer, _ program: [any Item]) -> Bool {
        replay(program, answer.given, on: stack) == answer.answer.pretty()
    }

    /// Whether `program` gives every case's own answer.
    func holds(_ program: [any Item]) -> Bool {
        answers.allSatisfy { gives($0, program) }
    }

    /// `program` with each logged loop's count put in place of the numbers that
    /// equal its passes, for every loop where that makes the program right; the
    /// loops so rebuilt, and how far the furthest of the others got.
    func replacingCounts(_ counts: [Decision], in program: [any Item]) -> Replaced {
        var current = program
        var rebuilt: [RebuiltLoops.Loop] = []
        var tried = Set<String>()
        var furthest = RebuiltLoops.Fallback.noLoopOverData
        for decision in counts where decision.naming == .count {
            // Once it is right everywhere, the other loops' counts are left alone.
            if !rebuilt.isEmpty, holds(current) { break }
            guard let passes = decision.chosen, passes >= 2 else { continue }
            let count = decision.condition.item.crux()
            // A count that reads nothing from the case is the same everywhere:
            // there is no loop over data to put back.
            guard !decision.condition.item.cruxDependence.isConstantWork,
                  tried.insert("\(passes) " + CodeItem(count).pretty()).inserted else { continue }
            guard countVaries(count, from: passes) else {
                furthest = max(furthest, .noCaseOfAnotherLength)
                continue
            }
            let lessOne = count + [IntItem(-1), InstructionItem(.intAdd)]
            switch rebuilding([passes: count, passes - 1: lessOne], in: current) {
            case .held(let held):
                current = held
                rebuilt.append(RebuiltLoops.Loop(passes: passes, count: count))
            case .noneFound: furthest = max(furthest, .countNotInCrux)
            case .noneHeld: furthest = max(furthest, .noChoiceHeld)
            }
        }
        return Replaced(program: current, loops: rebuilt, furthest: furthest)
    }

    /// What replacing the counts came to.
    struct Replaced {
        let program: [any Item]
        let loops: [RebuiltLoops.Loop]
        /// How far the furthest of the loops not rebuilt got.
        let furthest: RebuiltLoops.Fallback
    }

    /// Whether the count's crux gives some other number than `passes` on at
    /// least one case: without that, nothing checked could tell a count from a
    /// constant.
    func countVaries(_ count: [any Item], from passes: Int) -> Bool {
        answers.contains { replay(count, $0.given, on: .int).map { $0 != "\(passes)" } ?? false }
    }

    /// The stack an element of a `call` leaves its item on, when that can be
    /// told: a literal's or a node's own, and for an input or constant token the
    /// stack of the value it read.
    private static func restingStack(of element: any Item) -> PushStack? {
        if let token = element.exactly(InstructionItem.self) {
            return token.readValue.flatMap { PushStack.defaultStack(for: $0) }
        }
        return PushStack.defaultStack(for: element)
    }

    /// `item`'s history written out leaf by leaf with nothing shared, as
    /// `CruxSharing.flattened` writes it, but with an index before what it
    /// indexes: where a node's first two arguments are something that rests off
    /// `.int` and then a literal int (`v 2 .vecIntNth`), the int is written first.
    ///
    /// The two orders run alike. A crux nets one item on its own stack and
    /// leaves every other stack as it found it, so the int waits untouched on
    /// `.int` while the other argument is built. Written this way each pass of a
    /// loop over a collection begins with its index, which is the form the
    /// roller turns into a counted loop of every pass, with none left over.
    static func flattenedIndexFirst(_ item: any Item) -> [any Item] {
        guard !item.call.isEmpty else { return [item] }
        var leaves: [any Item] = []
        func arranged(_ call: [any Item]) -> [any Item] {
            guard call.count >= 3, let index = call[1].exactly(IntItem.self), index.call.isEmpty,
                  let stack = restingStack(of: call[0]), stack != .int else { return call }
            return [call[1], call[0]] + call.dropFirst(2)
        }
        var pending: [any Item] = arranged(item.call).reversed()
        while let next = pending.popLast() {
            if next.call.isEmpty {
                leaves.append(next)
            } else {
                pending.append(contentsOf: arranged(next.call).reversed())
            }
        }
        return leaves
    }

    /// The most int literals a rebuild chooses among one by one; with more, it
    /// tries only replacing them all.
    static let choiceLimit = 10

    /// `program` with as many as possible of its int literals that are keys of
    /// `replacements` replaced by those keys' programs, such that the result
    /// gives every case's answer; or why there is none.
    ///
    /// A literal that equals a loop's passes may be the count, or a number the
    /// program wrote that happens to match. Nothing in the crux says which, so
    /// each choice of literals is tried, the larger first, and the first that
    /// holds on every case is kept. A program that adds a literal 4 to a sum over
    /// four elements keeps its 4.
    func rebuilding(_ replacements: [Int: [any Item]], in program: [any Item]) -> Rebuilding {
        let found = Self.replacing(replacements, in: program, only: nil).found
        guard found > 0 else { return .noneFound }
        let all = Set(0..<found)
        var choices: [Set<Int>] = [all]
        if found <= Self.choiceLimit {
            // Every choice but the whole and the empty one, larger first.
            let rest = (1..<(1 << found) - 1).map { mask in Set((0..<found).filter { mask & (1 << $0) != 0 }) }
            choices += rest.sorted { $0.count > $1.count }
        }
        for choice in choices {
            let candidate = Self.replacing(replacements, in: program, only: choice).program
            if holds(candidate) { return .held(candidate) }
        }
        return .noneHeld
    }

    /// What a try at replacing one loop's count came to.
    enum Rebuilding {
        /// The program with the count in place, right on every case.
        case held([any Item])
        /// No int in the program equals the passes.
        case noneFound
        /// Some do, and no choice of them is right on every case.
        case noneHeld
    }

    /// `program` with int literals whose values are keys of `replacements`
    /// replaced by those keys' programs, at every depth of code blocks: all of
    /// them, or only those whose place among them, counted from 0 in reading
    /// order, is in `only`. Also how many such literals there are.
    static func replacing(_ replacements: [Int: [any Item]], in program: [any Item],
                          only: Set<Int>?) -> (program: [any Item], found: Int) {
        var found = 0
        func walk(_ items: [any Item]) -> [any Item] {
            items.flatMap { item -> [any Item] in
                if let block = item.exactly(CodeItem.self) { return [CodeItem(walk(block.value))] }
                guard let number = item.exactly(IntItem.self), let replacement = replacements[number.value] else {
                    return [item]
                }
                defer { found += 1 }
                return only?.contains(found) ?? true ? replacement : [item]
            }
        }
        let rewritten = walk(program)
        return (rewritten, found)
    }
}
