//
//  Function Zip Behaviors.swift
//  Plunge
//
//  `.functionZip` (2026-12-19): a zip whose two collections may be of two
//  types. `.vecXZip` zips two collections of one type, named by the
//  instruction; here the function names them.
//
//  - **The function** is the topmost on `.function` that fits: its holes can
//    all be filled, its output is a value a collection holds, and at least two
//    of its holes are on stacks a collection holds (bool, int, double, string,
//    char). The first two such holes, in hole order, are the zip's; every other
//    hole is read from the run's stacks and left, as map's are.
//  - **The collections** are on the stacks those two holes name: a vecInt for
//    an int hole, a string for a char hole, and so on.
//    - *Two types:* the first hole's collection is the top of its stack, and
//      the second hole's is the topmost of the same length on its own stack.
//    - *One type:* written `a b f .functionZip`, as `a b f .vecXZip` is: b is
//      the top of the stack and takes the second hole, a is the first below it
//      of the same length and takes the first.
//  - **The result** is f of each pair, collected as map's results are. With no
//    result from an application, the first hole's element passes through, as
//    zip's does. Two empty collections give an empty collection of the
//    function's output type, as every map's and zip's do.
//
//  A stack with no collection is a missing argument; one with collections but
//  none of the same length is a miss (`notFound`), the function and the first
//  collection taken. The stacks depend on the function, which is the planner's
//  `Requirement.takesFirstChosen`.
//
//  Provenance: as zip's, the fillers read, the two collections (the first
//  hole's, then the second's), the function and the instruction, then the
//  clean-up of what was read.
//

nonisolated extension Interpreter {

    /// The stack of the collection whose elements rest on each element stack.
    static let collectionStack: [PushStack: PushStack] =
        Dictionary(uniqueKeysWithValues: elementStack.map { ($0.value, $0.key) })

    /// Every collection stack, in a fixed order.
    static let zipCollections: [PushStack] = [.vecBool, .vecInt, .vecDouble, .vecString, .string]

    /// The element stacks of `function`'s first two holes a collection can fill,
    /// in hole order; nil when it has fewer, cannot be applied, or gives nothing
    /// a collection holds.
    static func zipHoles(_ function: FunctionItem) -> (first: PushStack, second: PushStack)? {
        guard function.isApplicable, let output = function.output, collectableStacks.contains(output)
        else { return nil }
        let elements = function.holes.map(\.stack).filter { collectionStack[$0] != nil }
        return elements.count >= 2 ? (elements[0], elements[1]) : nil
    }

    /// The same, of an argument the planner resolved (a stand-in after a miss).
    static func zipHoles(of item: any Item) -> (first: PushStack, second: PushStack)? {
        item.exactly(FunctionItem.self).flatMap { zipHoles($0) }
    }

    /// An empty collection whose elements would rest on `element`.
    static func emptyCollection(holding element: PushStack, call: [any Item]) -> (any Item)? {
        switch element {
        case .bool: VecBoolItem([], call: call)
        case .int: VecIntItem([], call: call)
        case .double: VecDoubleItem([], call: call)
        case .string: VecStringItem([], call: call)
        case .char: StringItem("", call: call)
        default: nil
        }
    }

    static let functionZip_Behavior: Behavior = {
        let zipping: Requirement = .takesFirst(.function) { candidate, _ in zipHoles(of: candidate) != nil }
        // The first hole's collection: the top of its stack.
        let anchor: Requirement = .takesFirstChosen(
            among: zipCollections,
            choosing: { resolved in zipHoles(of: resolved[0]).flatMap { collectionStack[$0.first] } },
            matching: { _, _ in true })
        // The second hole's: the topmost of the same length on its stack, which
        // is the first below the anchor when the two holes are of one type.
        let partner: Requirement = .takesFirstChosen(
            among: zipCollections,
            choosing: { resolved in zipHoles(of: resolved[0]).flatMap { collectionStack[$0.second] } },
            matching: { candidate, resolved in Behavior.sameLength(candidate, resolved[1]) })
        return Behavior(.functionZip, requires: [zipping, anchor, partner], tags: [.fallible],
                        behaviorClass: .operation, body: .applying { a, context in zipByHoles(a, context) },
                        produces: mapResults, observes: fillerStacks)
        .described("Zips two collections with the topmost function on `.function` that fits, the function's "
                   + "first two holes of an element type (bool, int, double, string, char) naming the "
                   + "collections' stacks. Of two types, the first hole's collection is the top of its stack and "
                   + "the second's is the topmost of the same length on its own; of one type, `a b f "
                   + ".functionZip` is as `a b f .vecXZip`, a in the first hole. Gives f of each pair, collected; "
                   + "a miss when no collection has the same length; refuses when no function fits, filler runs "
                   + "short, results are mixed or steps run out.")
    }()

    /// `.functionZip`'s body: `a` is the function, the first hole's stack's top
    /// collection, and its same-length partner.
    static func zipByHoles(_ a: [any Item], _ context: ReadContext) -> [Router] {
        let function = asFunction(a[0])
        let holes = zipHoles(function)!
        // Of one type the top is written second, as `.vecXZip` has it.
        let (first, second) = holes.first == holes.second ? (a[2], a[1]) : (a[1], a[2])
        let binding: [PushStack: Int] = holes.first == holes.second ? [holes.first: 2]
                                                                    : [holes.first: 1, holes.second: 1]
        let app: Application
        switch prepare(function, binding: binding, context) {
        case .failure(let why): return refusal(.functionZip, why, context)
        case .success(let ready): app = ready
        }
        let (left, right) = (elements(of: first, context.recording), elements(of: second, context.recording))
        let call = { (stack: PushStack) in
            context.recording(app.recorded(.functionZip, collections: [first, second], producing: stack))
        }
        if left.items.isEmpty, let stack = collectionStack[function.output!],
           let empty = emptyCollection(holding: function.output!, call: call(stack)) {
            return [Router(stack, empty)]
        }
        var results: [any Item] = []
        for index in left.items.indices {
            do throws(ApplicationFailure) {
                results.append(try Self.call(app, [left.items[index], right.items[index]], context)
                               ?? left.items[index])
            } catch {
                return refusal(.functionZip, error.refusal, context)
            }
        }
        guard let made = collected(results, call: []), let stack = PushStack.defaultStack(for: made),
              let output = collected(results, call: call(stack)) else {
            return refusal(.functionZip, Refusal("results are not all one collectable type", kind: .mixedTypes),
                           context)
        }
        return [Router(stack, output)]
    }

    static let functionZipBehaviors: [PushInstruction: Behavior] = [.functionZip: functionZip_Behavior]
}
