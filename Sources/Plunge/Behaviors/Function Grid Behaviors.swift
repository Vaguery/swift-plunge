//
//  Function Grid Behaviors.swift
//  Plunge
//
//  A function over rows (2026-12-20), for the four vectors and strings: a fold
//  of each run of n elements, and every pair of two collections' elements.
//
//  - **`v n f .vecIntReduceChunks`** folds each run of n consecutive elements
//    to one value, as `.vecIntReduce` folds a whole vector: `.intAdd` over
//    `[1, 2, 3, 4, 5, 6]` by 2 gives `[3, 7, 11]`. Read as rows of n, it is the
//    fold of every row. It is `Chunks` and then `Reduce` of each piece, without
//    the code block of pieces in between.
//  - **`a b f .vecIntOuter`** gives f(a[i], b[j]) for every element of a with
//    every element of b: `.intMultiply` over `[1, 2, 3]` and `[1, 2]` gives
//    `[1, 2, 2, 4, 3, 6]`. The result is flat and **row by row**: all of
//    a[0]'s pairs, then all of a[1]'s. So it is a table in rows of b's length,
//    which `Chunks`, `ReduceChunks` and `Transpose` each take as their width.
//
//  **The function is found**, as every collection instruction's is: the topmost
//  on `.function` with two holes of the element's type. `ReduceChunks` takes
//  one that gives a value of that type (reduce's fit) and `Outer` one that
//  gives a value a collection holds (zip's fit). Every other hole is read from
//  the run and left, as map's are.
//
//  **A run length below 1 counts as 1**, as `Chunks` has it, and then every
//  run is one element and the result is v. A last run that is short is folded
//  as it is. An empty collection gives an empty one.
//
//  **`Outer`'s two collections need not match in length**, where `Zip`'s must:
//  b is the top of the stack and a the next one below it. If either is empty
//  the result is an empty collection of the function's output type. A result
//  over the size limit is refused before the function is applied at all.
//
//  An application with no result keeps the running value in `ReduceChunks`, as
//  reduce's does, and passes a[i] through in `Outer`, as zip's does.
//
//  Provenance: as map's, the fillers read, the arguments in written order, the
//  function and the instruction, then the clean-up of what was read.
//

nonisolated extension Interpreter {

    // MARK: - A fold of each run

    static func reduceChunksBehavior(_ instruction: PushInstruction, over collection: PushStack) -> Behavior {
        let element = elementStack[collection]!
        let requirements: [Requirement] = [.takes(collection), .takes(.int), fitting(.reduce, over: element)]
        return Behavior(instruction, requires: requirements, tags: [.fallible], behaviorClass: .operation,
                        body: .applying { a, context in reduceChunks(instruction, a, context) },
                        produces: .results([collection]), observes: fillerStacks)
        .described("Folds each run: `v n f .\(instruction)` folds the topmost function on `.function` that fits "
                   + "over each run of n consecutive elements of v, from the run's first element, and gives one "
                   + "value for each run, where v is the top \(collection.noun) and n the top int; the last run "
                   + "may be shorter, and n below 1 counts as 1; refuses when no function fits, filler runs short "
                   + "or steps run out.")
    }

    /// `ReduceChunks`' body: `a` is the collection, the run length and the function.
    static func reduceChunks(_ instruction: PushInstruction, _ a: [any Item], _ context: ReadContext) -> [Router] {
        let app: Application
        switch application(.reduce, a, context) {
        case .failure(let why): return refusal(instruction, why, context)
        case .success(let ready): app = ready
        }
        let view = elements(of: a[0], context.recording)
        let size = a[1].exactly(IntItem.self)?.value ?? 1
        let call = context.recording(app.recorded(instruction, collections: [a[0], a[1]], producing: view.stack))
        var results: [any Item] = []
        for run in pieces(view.items.count, size: size, sliding: false) {
            var running = view.items[run.start]
            for item in view.items[(run.start + 1) ..< (run.start + run.length)] {
                do throws(ApplicationFailure) {
                    running = try Self.call(app, [running, item], context) ?? running
                } catch {
                    return refusal(instruction, error.refusal, context)
                }
            }
            results.append(running)
        }
        guard !results.isEmpty else { return [Router(view.stack, view.rebuild([], call))] }
        guard let output = collected(results, call: call), PushStack.defaultStack(for: output) == view.stack else {
            return refusal(instruction, Refusal("the folded values are not all \(view.element) items",
                                                kind: .mixedTypes), context)
        }
        return [Router(view.stack, output)]
    }

    // MARK: - Every pair

    static func outerBehavior(_ instruction: PushInstruction, over collection: PushStack) -> Behavior {
        let element = elementStack[collection]!
        let requirements: [Requirement] = [.takes(collection), .takes(collection), fitting(.zip, over: element)]
        return Behavior(instruction, requires: requirements, tags: [.fallible], behaviorClass: .operation,
                        body: .applying { a, context in outer(instruction, a, context) },
                        produces: mapResults, observes: fillerStacks)
        .described("Applies a function to every pair: `a b f .\(instruction)` gives f(a[i], b[j]) for every "
                   + "element of a with every element of b, row by row (all of a[0]'s pairs first), in the first "
                   + "two \(element) holes of the topmost function on `.function` that fits, where b is the top "
                   + "\(collection.noun) and a the next one below it, of any length; either one empty gives an "
                   + "empty collection of the function's output type; refuses a result over the size limit, or "
                   + "when no function fits, filler runs short, results are mixed or steps run out.")
    }

    /// `Outer`'s body: `a` is the top collection (written second), the one below
    /// it (written first) and the function.
    static func outer(_ instruction: PushInstruction, _ a: [any Item], _ context: ReadContext) -> [Router] {
        let app: Application
        switch application(.zip, a, context) {
        case .failure(let why): return refusal(instruction, why, context)
        case .success(let ready): app = ready
        }
        let (rows, columns) = (elements(of: a[1], context.recording).items,
                               elements(of: a[0], context.recording).items)
        let (count, overflowed) = rows.count.multipliedReportingOverflow(by: columns.count)
        guard !overflowed, count <= IteratorItem.collectionLimit else {
            return refusal(instruction, Refusal(
                "\(rows.count) by \(columns.count) elements is over the limit of \(IteratorItem.collectionLimit)",
                kind: .sizeRefusal), context)
        }
        let call = { (stack: PushStack) in
            context.recording(app.recorded(instruction, collections: [a[1], a[0]], producing: stack))
        }
        // No pairs: empty, of the type a full result would be.
        if count == 0, let made = app.function.output, let stack = collectionStack[made],
           let empty = emptyCollection(holding: made, call: call(stack)) {
            return [Router(stack, empty)]
        }
        var results: [any Item] = []
        results.reserveCapacity(count)
        for row in rows {
            for column in columns {
                do throws(ApplicationFailure) {
                    results.append(try Self.call(app, [row, column], context) ?? row)
                } catch {
                    return refusal(instruction, error.refusal, context)
                }
            }
        }
        guard let made = collected(results, call: []), let stack = PushStack.defaultStack(for: made),
              let output = collected(results, call: call(stack)) else {
            return refusal(instruction, Refusal("results are not all one collectable type", kind: .mixedTypes),
                           context)
        }
        return [Router(stack, output)]
    }

    // MARK: - The family

    static let functionGridBehaviors: [PushInstruction: Behavior] = {
        var family: [PushInstruction: Behavior] = [:]
        for collection in functionCollections {
            let fold = PushInstruction(rawValue: collection.rawValue + "ReduceChunks")!
            let pairs = PushInstruction(rawValue: collection.rawValue + "Outer")!
            family[fold] = reduceChunksBehavior(fold, over: collection)
            family[pairs] = outerBehavior(pairs, over: collection)
        }
        return family
    }()
}
