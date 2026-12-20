//
//  Replicate Behaviors.swift
//  Plunge
//
//  Each element repeated a number of times (2026-12-20).
//
//  - **`v counts .vecIntReplicate`** repeats v[i] counts[i] times, in order:
//    `"abc" [2, 0, 1] .stringReplicate` gives "aac". `KeepWhere` is the case
//    where every count is 0 or 1, and APL's replicate is the name.
//  - **`v n .vecIntReplicateInt`** repeats every element n times: "abc" and 2
//    give "aabbcc". `.vecIntRepeat` is the other way round, the whole vector n
//    times over ("abcabc").
//
//  **The counts are a selector**, so they follow `KeepWhere`'s mask and
//  `Gather`'s positions: written last, found by length, read and left. `v` is
//  the top item of the instruction's own stack and the counts are the first
//  vector of ints, from the top of `.vecInt` down, with as many elements. None
//  of that length is a miss, which still takes `v`. On `.vecInt` both are
//  there: the counts are the top vector and `v` the first one below it of the
//  same length. The one int of `ReplicateInt` is taken, as `Repeat` takes its
//  own.
//
//  A count of zero or less gives no copies, as `Repeat` has it. A result over
//  the size limit is refused before it is built.
//
//  Provenance: every copy is the element that went in, as a `Gather`'s are.
//

nonisolated extension Interpreter {

    /// The stacks with a `Replicate`: the collections a `Gather` works on.
    static let replicateStacks: [PushStack] = [.vecBool, .vecInt, .vecDouble, .vecString, .string]

    /// The positions that repeat position i `counts[i]` times, or nil when
    /// there would be more than the size limit.
    static func replicatedPositions(_ counts: [Int]) -> [Int]? {
        var total = 0
        for count in counts where count > 0 {
            let (sum, overflowed) = total.addingReportingOverflow(count)
            guard !overflowed, sum <= IteratorItem.collectionLimit else { return nil }
            total = sum
        }
        var positions: [Int] = []
        positions.reserveCapacity(total)
        for (index, count) in counts.enumerated() where count > 0 {
            positions.append(contentsOf: repeatElement(index, count: count))
        }
        return positions
    }

    private static func tooLong(_ label: PushInstruction) -> String {
        "\(label): the result is over the limit of \(IteratorItem.collectionLimit) elements"
    }

    /// `v counts .label`: `v[i]` repeated `counts[i]` times.
    static func replicate(_ label: PushInstruction, on stack: PushStack) -> Behavior {
        // On `.vecInt` the counts are the top vector and the collection is found
        // below it; elsewhere the collection is on top and the counts are found.
        let sameStack = stack == .vecInt
        let requirements: [Requirement] = sameStack
            ? [.reads(.vecInt), .takesFirst(.vecInt, matching: fitsFirstArgument)]
            : [.takes(stack), .readsFirst(.vecInt, matching: fitsFirstArgument)]
        return Behavior(label, requires: requirements, tags: [.fallible], behaviorClass: .operation,
                        body: .values { a, recording in
                            let (collection, read) = sameStack ? (a[1], a[0]) : (a[0], a[1])
                            guard let counts = read.exactly(VecIntItem.self)?.value else { return [] }
                            let source: [any Item] = [collection, read, InstructionItem(label)]
                            guard let positions = replicatedPositions(counts) else {
                                return [Behavior.refusal(
                                    tooLong(label), kind: .sizeRefusal, source: label,
                                    call: recording(Behavior.reading([.vecInt: 1], producing: .error, from: source)))]
                            }
                            let call = recording(Behavior.reading([.vecInt: 1], producing: stack, from: source))
                            return [Router(stack, Interpreter.elements(of: collection, recording)
                                .rebuild(positions, call))]
                        }, produces: .results([stack]))
        .described("Repeats each element by its own count: `v counts .\(label)` gives v[i] counts[i] times over, in "
                   + "order, where "
                   + (sameStack
                      ? "counts is the top vector of ints and v the first one below it with as many elements"
                      : "v is the top \(stack.noun) and counts the first vector of ints, from the top of `.vecInt` "
                        + "down, with as many elements")
                   + " (a miss if there is none); a count of 0 or less gives no copies; takes v and leaves counts; "
                   + "refuses a result over the size limit.")
    }

    /// `v n .label`: every element of `v` repeated `n` times.
    static func replicateByOne(_ label: PushInstruction, on stack: PushStack) -> Behavior {
        Behavior(label, requires: [.takes(stack), .takes(.int)], tags: [.fallible], behaviorClass: .operation,
                 body: .values { a, recording in
                    let (collection, count) = (a[0], a[1])
                    guard let times = count.exactly(IntItem.self)?.value else { return [] }
                    let source: [any Item] = [collection, count, InstructionItem(label)]
                    let elements = Interpreter.elements(of: collection, recording)
                    let counts = Array(repeating: times, count: elements.items.count)
                    guard let positions = replicatedPositions(counts) else {
                        return [Behavior.refusal(tooLong(label), kind: .sizeRefusal, source: label,
                                                 call: recording(source))]
                    }
                    return [Router(stack, elements.rebuild(positions, recording(source)))]
                 }, produces: .results([stack]))
        .described("Repeats every element: `v n .\(label)` gives each element of v n times over, in order, where v "
                   + "is the top \(stack.noun) and n the top int; n ≤ 0 gives an empty one; takes both; refuses a "
                   + "result over the size limit.")
    }

    /// The names of `stack`'s two instructions.
    static func replicateInstructions(on stack: PushStack) -> (byCounts: PushInstruction, byOne: PushInstruction) {
        (PushInstruction(rawValue: "\(stack.rawValue)Replicate")!,
         PushInstruction(rawValue: "\(stack.rawValue)ReplicateInt")!)
    }

    static let replicateBehaviors: [PushInstruction: Behavior] = Dictionary(
        uniqueKeysWithValues: replicateStacks.flatMap { stack -> [(PushInstruction, Behavior)] in
            let names = replicateInstructions(on: stack)
            return [(names.byCounts, replicate(names.byCounts, on: stack)),
                    (names.byOne, replicateByOne(names.byOne, on: stack))]
        })
}
