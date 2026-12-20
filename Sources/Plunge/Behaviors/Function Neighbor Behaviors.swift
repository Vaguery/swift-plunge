//
//  Function Neighbor Behaviors.swift
//  Plunge
//
//  A function applied to each element and the next one (2026-12-20), for the
//  four vectors and strings.
//
//  - **`v f .vecIntZipAdjacent`** gives f(v[i], v[i + 1]) for each i: the
//    differences between neighbors with `.intSubtract`, whether each is less
//    than the next with `.intLT`. It is `.vecIntZip` of v with itself moved
//    along by one, and the result is **one shorter than v**.
//  - **`v f .vecIntSplitWhere`** cuts v between two neighbors wherever f holds
//    for them, and gives the pieces. With `.intGT` it cuts wherever an element
//    is greater than the next, which leaves the ascending runs. Ruby's
//    `slice_when`.
//
//  **The function is found**, as every collection instruction's is: the topmost
//  on `.function` with two holes of the element's type, the earlier element in
//  the first of them. `ZipAdjacent` takes one that gives a value a collection
//  holds (zip's fit), `SplitWhere` one that gives a bool. Every other hole is
//  read from the run and left, as map's are.
//
//  **Fewer than two elements have no neighbors.** `ZipAdjacent` then gives an
//  empty collection of the function's output type (the maintainer's ruling,
//  2026-12-20), as an empty zip does. `SplitWhere` gives the pieces there are:
//  none for an empty collection, and one for a single element.
//
//  **The pieces come as `Chunks` gives them**: a vector's as one code block of
//  vectors on `.code`, a string's as a vector of strings. No piece is empty.
//
//  An application with no result passes v[i] through in `ZipAdjacent`, as
//  zip's does, and counts as false in `SplitWhere`, as filter's does.
//
//  Provenance: as map's, the fillers read, the collection, the function and
//  the instruction, then the clean-up of what was read.
//

nonisolated extension Interpreter {

    // MARK: - Each element with the next

    static func zipAdjacentBehavior(_ instruction: PushInstruction, over collection: PushStack) -> Behavior {
        let element = elementStack[collection]!
        return functionBehavior(
            instruction, .zip, over: collection, produces: mapResults,
            summary: "Applies a function to each element and the next: `v f .\(instruction)` gives f(v[i], v[i + 1]) "
            + "for each i, in the first two \(element) holes of the topmost function on `.function` that fits, so "
            + "the result is one shorter than v; fewer than two elements give an empty collection of the "
            + "function's output type; refuses when no function fits, filler runs short, results are mixed or "
            + "steps run out.") { a, context in
            let app: Application
            switch application(.zip, a, context) {
            case .failure(let why): return refusal(instruction, why, context)
            case .success(let ready): app = ready
            }
            let items = elements(of: a[0], context.recording).items
            let call = { (stack: PushStack) in context.recording(app.recorded(instruction, a[0], producing: stack)) }
            // No neighbors: empty, of the type a full result would be.
            if items.count < 2, let made = app.function.output, let stack = collectionStack[made],
               let empty = emptyCollection(holding: made, call: call(stack)) {
                return [Router(stack, empty)]
            }
            var results: [any Item] = []
            for index in items.indices.dropLast() {
                do throws(ApplicationFailure) {
                    results.append(try Self.call(app, [items[index], items[index + 1]], context) ?? items[index])
                } catch {
                    return refusal(instruction, error.refusal, context)
                }
            }
            guard let made = collected(results, call: []), let stack = PushStack.defaultStack(for: made),
                  let output = collected(results, call: call(stack)) else {
                return refusal(instruction, Refusal("results are not all one collectable type", kind: .mixedTypes),
                               context)
            }
            return [Router(stack, output)]
        }
    }

    // MARK: - Cut where neighbors are related

    /// The runs of `count` positions cut after each position in `cuts`.
    static func runs(_ count: Int, cutAfter cuts: [Int]) -> [Range<Int>] {
        guard count > 0 else { return [] }
        var pieces: [Range<Int>] = []
        var start = 0
        for cut in cuts {
            pieces.append(start ..< cut + 1)
            start = cut + 1
        }
        pieces.append(start ..< count)
        return pieces
    }

    static func splitWhereBehavior(_ instruction: PushInstruction, over collection: PushStack) -> Behavior {
        let element = elementStack[collection]!
        // A string's pieces are strings, which a vector holds; a vector's are
        // vectors, which only a code block holds.
        let result: PushStack = collection == .string ? .vecString : .code
        let pieces = collection == .string ? "a vector of strings" : "a code block of vectors"
        return functionBehavior(
            instruction, .relation, over: collection, produces: .results([result]),
            summary: "Splits between neighbors: `v f .\(instruction)` cuts v between v[i] and v[i + 1] wherever "
            + "the topmost bool-valued function on `.function` that fits gives true for them (v[i] in its first "
            + "\(element) hole, v[i + 1] in its second), and pushes the pieces as \(pieces); an empty one gives no "
            + "pieces; refuses when no function fits, filler runs short or steps run out.") { a, context in
            let app: Application
            switch application(.relation, a, context) {
            case .failure(let why): return refusal(instruction, why, context)
            case .success(let ready): app = ready
            }
            let items = elements(of: a[0], context.recording).items
            var cuts: [Int] = []
            for index in items.indices.dropLast() {
                do throws(ApplicationFailure) {
                    let related = try Self.call(app, [items[index], items[index + 1]], context) as? BoolItem
                    if related?.value == true { cuts.append(index) }
                } catch {
                    return refusal(instruction, error.refusal, context)
                }
            }
            let call = context.recording(app.recorded(instruction, a[0], producing: result))
            let parts = runs(items.count, cutAfter: cuts).compactMap { collected(Array(items[$0]), call: []) }
            if collection == .string {
                return [Router(.vecString, VecStringItem(parts.compactMap { ($0 as? StringItem)?.value },
                                                         call: call))]
            }
            return [Router(.code, CodeItem(parts, call: call))]
        }
    }

    // MARK: - The family

    static let functionNeighborBehaviors: [PushInstruction: Behavior] = {
        var family: [PushInstruction: Behavior] = [:]
        for collection in functionCollections {
            let zip = PushInstruction(rawValue: collection.rawValue + "ZipAdjacent")!
            let split = PushInstruction(rawValue: collection.rawValue + "SplitWhere")!
            family[zip] = zipAdjacentBehavior(zip, over: collection)
            family[split] = splitWhereBehavior(split, over: collection)
        }
        return family
    }()
}
