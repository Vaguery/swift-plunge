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
//  Two more follow from those (2026-12-20), each described where it is built:
//  `seed v n .vecIntFoldChunks`, the fold of each run from a seed, and
//  `.functionOuter`, every pair from two collections of any two types.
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
        switch application(.zip, a, context) {
        case .failure(let why): return refusal(instruction, why, context)
        case .success(let app): return everyPair(instruction, app, rows: a[1], columns: a[0], context)
        }
    }

    /// `app` of every element of `rows` with every element of `columns`, row by
    /// row, collected as map's results are.
    static func everyPair(_ instruction: PushInstruction, _ app: Application, rows first: any Item,
                          columns second: any Item, _ context: ReadContext) -> [Router] {
        let (rows, columns) = (elements(of: first, context.recording).items,
                               elements(of: second, context.recording).items)
        let (count, overflowed) = rows.count.multipliedReportingOverflow(by: columns.count)
        guard !overflowed, count <= IteratorItem.collectionLimit else {
            return refusal(instruction, Refusal(
                "\(rows.count) by \(columns.count) elements is over the limit of \(IteratorItem.collectionLimit)",
                kind: .sizeRefusal), context)
        }
        let call = { (stack: PushStack) in
            context.recording(app.recorded(instruction, collections: [first, second], producing: stack))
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

    // MARK: - Every pair, of two types
    //
    // `.functionOuter` (2026-12-20) is to `Outer` what `.functionZip` is to
    // `Zip`: the function's first two holes of an element type name the two
    // collections' stacks, so the two may be of different types. The first
    // hole's collection gives the rows. Each is the top of its own stack, since
    // nothing is matched by length. Of one type it is that type's `Outer`:
    // written `a b f`, b the top and a the next one below it, a in the first hole.

    static let functionOuter_Behavior: Behavior = {
        let pairing: Requirement = .takesFirst(.function) { candidate, _ in zipHoles(of: candidate) != nil }
        let first: Requirement = .takesFirstChosen(
            among: zipCollections,
            choosing: { resolved in zipHoles(of: resolved[0]).flatMap { collectionStack[$0.first] } },
            matching: { _, _ in true })
        let second: Requirement = .takesFirstChosen(
            among: zipCollections,
            choosing: { resolved in zipHoles(of: resolved[0]).flatMap { collectionStack[$0.second] } },
            matching: { _, _ in true })
        return Behavior(.functionOuter, requires: [pairing, first, second], tags: [.fallible],
                        behaviorClass: .operation, body: .applying { a, context in
            let function = asFunction(a[0])
            let holes = zipHoles(function)!
            // Of one type the top is written second, as `.vecXOuter` has it.
            let oneType = holes.first == holes.second
            let (rows, columns) = oneType ? (a[2], a[1]) : (a[1], a[2])
            let binding: [PushStack: Int] = oneType ? [holes.first: 2] : [holes.first: 1, holes.second: 1]
            switch prepare(function, binding: binding, context) {
            case .failure(let why): return refusal(.functionOuter, why, context)
            case .success(let app): return everyPair(.functionOuter, app, rows: rows, columns: columns, context)
            }
        }, produces: mapResults, observes: fillerStacks)
        .described("Applies a function to every pair from two collections, with the topmost function on "
                   + "`.function` that fits, its first two holes of an element type (bool, int, double, string, "
                   + "char) naming the collections' stacks. Each collection is the top of its own stack; of one "
                   + "type, `a b f .functionOuter` is as `a b f .vecXOuter`. Gives f of every element of the "
                   + "first hole's collection with every element of the second's, row by row, collected; either "
                   + "one empty gives an empty collection of the function's output type; refuses a result over "
                   + "the size limit, or when no function fits, filler runs short, results are mixed or steps "
                   + "run out.")
    }()

    // MARK: - A seeded fold of each run
    //
    // `seed v n .vecIntFoldChunks` (2026-12-20) is to `ReduceChunks` what `Fold`
    // is to `Reduce`: every run of n elements is folded from the seed, so the
    // values may be of another type than the elements. **One seed serves every
    // run** (the maintainer's ruling, 2026-12-20). The function is found as
    // `Fold` finds its own, with one more condition: its output must be a value
    // a collection holds, since there is one for each run. The seed is taken
    // from the stack of that output. With `.int` for both, n is the top int and
    // the seed the one below it.

    static func foldChunksBehavior(_ instruction: PushInstruction, over collection: PushStack) -> Behavior {
        let element = elementStack[collection]!
        let folding: Requirement = .takesFirst(.function) { candidate, _ in
            maybeFunction(candidate).map {
                fitsFold($0, over: element) && collectableStacks.contains($0.output!)
            } == true
        }
        // Resolved after the collection, the run length and the function.
        let seed: [Requirement] = holeSourceStacks.map { stack in
            .takesMany(stack) { maybeFunction($0[2])?.output == stack ? 1 : 0 }
        }
        return Behavior(instruction, requires: [.takes(collection), .takes(.int), folding] + seed,
                        tags: [.fallible], behaviorClass: .operation,
                        body: .applying { a, context in foldChunks(instruction, a, context) },
                        produces: mapResults, observes: fillerStacks)
        .described("Folds each run from a seed: `seed v n .\(instruction)` takes the topmost function on "
                   + "`.function` that fits (a hole of its own output's type for the running value, the first "
                   + "such, a \(element) hole for the element, and an output a collection holds) and a seed from "
                   + "its output's stack, and folds it over each run of n consecutive elements of v from that "
                   + "seed, one value for each run; n below 1 counts as 1, and an empty one gives an empty "
                   + "collection of the function's output type; refuses when none fits, filler runs short or "
                   + "steps run out.")
    }

    /// `FoldChunks`' body: `a` is the collection, the run length, the function
    /// and the seed.
    static func foldChunks(_ instruction: PushInstruction, _ a: [any Item], _ context: ReadContext) -> [Router] {
        let (collection, function, seed) = (a[0], asFunction(a[2]), a[3])
        let element = elementStack[PushStack.defaultStack(for: collection)!]!
        let running = function.output!
        let app: Application
        switch prepare(function, binding: running == element ? [element: 2] : [running: 1, element: 1], context) {
        case .failure(let why): return refusal(instruction, why, context)
        case .success(let ready): app = ready
        }
        // As `fold`: of one type the running value's hole is the first; of two,
        // whichever the function has first.
        let elementFirst = running != element
            && function.holes.first { $0.stack == running || $0.stack == element }?.stack == element
        let items = elements(of: collection, context.recording).items
        let size = a[1].exactly(IntItem.self)?.value ?? 1
        var results: [any Item] = []
        for run in pieces(items.count, size: size, sliding: false) {
            var accumulator = seed
            for item in items[run.start ..< run.start + run.length] {
                do throws(ApplicationFailure) {
                    accumulator = try Self.call(app, elementFirst ? [item, accumulator] : [accumulator, item],
                                                context) ?? accumulator
                } catch {
                    return refusal(instruction, error.refusal, context)
                }
            }
            results.append(accumulator)
        }
        guard let stack = collectionStack[running] else {
            return refusal(instruction, Refusal("no collection holds a \(running)", kind: .mixedTypes), context)
        }
        let call = context.recording(app.recorded(instruction, collections: [seed, collection, a[1]],
                                                  producing: stack))
        guard let output = results.isEmpty ? emptyCollection(holding: running, call: call)
                                           : collected(results, call: call) else {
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
            let seeded = PushInstruction(rawValue: collection.rawValue + "FoldChunks")!
            family[seeded] = foldChunksBehavior(seeded, over: collection)
        }
        family[.functionOuter] = functionOuter_Behavior
        return family
    }()
}
