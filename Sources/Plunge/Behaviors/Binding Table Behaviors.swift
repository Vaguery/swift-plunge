//
//  Binding Table Behaviors.swift
//  Plunge
//
//  `.binding` as a table (2026-12-22): doors wider than one key at a time.
//
//  A key's bindings were reached one at a time: `.xRefAs` binds one value,
//  `.bindingDeref` reads one. But `.binding` is already a map from ints to
//  values (`.bindingFloorKey` finds the nearest key below a number) and, since
//  a key keeps its older bindings beneath the newest, a set of stacks named by
//  ints. A vector of keys is the door both wanted:
//
//  - **`v keys .vecIntBindEach`** binds `v[i]` under `keys[i]`: a table from a
//    vector of keys and a collection of values, in one step.
//  - **`keys .vecIntFromBindings`** gives the newest value under each key, as a
//    vector: a gather from the table.
//  - **`k .vecIntFromKey`** gives everything bound under k, oldest first: one
//    group, after values were bound under a computed key.
//  - **`.bindingKeys`** gives the distinct keys bound, ascending, and
//    **`keys .vecIntFromKeyDepths`** how many bindings each key has: a tally,
//    with its zeros.
//
//  There is one `BindEach`, `FromBindings` and `FromKey` for each of the four
//  vectors and for strings, whose elements are chars.
//
//  And three for one key:
//
//  - **`k ( default ) .bindingDerefOr`** runs what k holds, or the default
//    where `.bindingDeref` refuses.
//  - **`a b .bindingMoveKey`** gives a's newest binding the key b.
//  - **`k f .bindingMemo`** gives what k holds, or applies f to k and binds the
//    result under k.
//
//  **Where these keys live.** Fresh keys are negative and no input is bound at
//  load (`Interpreter.firstFreshKey`), so the keys from 0 up hold only what a
//  program binds there. A table keyed by a score, a char's code or a position
//  meets nothing else.
//
//  **How each follows the rulings.** Written "the thing worked on first, what
//  chooses from it last": `v keys`. `BindEach` takes v, since its elements go
//  into the table, and leaves keys; on `.vecInt` keys is the top vector and v
//  the first below it of the same length, elsewhere keys is the first vector of
//  ints as long as v. A lookup reads its keys and leaves them, as every lookup
//  on `.binding` leaves its key. A key with no binding of the type asked for is
//  a miss and refuses in `FromBindings`, naming the key; in `FromKey` and
//  `FromKeyDepths`, "none" is an answer (an empty collection, a zero), as it is
//  for `.bindingOccurrencesOfKey`.
//
//  `BindEach` binds in order, so the last element's pair is on top, and a key
//  that occurs twice in `keys` keeps both values, the later one newest.
//
//  Provenance: what a lookup gives depends on what `.binding` held, so it is
//  observed (law 4b), as the older lookups' results are. Each pair `BindEach`
//  makes records its own making and no other pair's: its element and its key,
//  each taken out of its vector, bound and re-keyed (`BindingItem.rebuilt`).
//

nonisolated extension Interpreter {

    /// A collection with table instructions: its stack, and its elements'.
    struct TableCollection {
        let stack: PushStack
        let element: PushStack
        var name: String { stack.rawValue }
    }

    static let tableCollections: [TableCollection] = [
        TableCollection(stack: .vecBool, element: .bool), TableCollection(stack: .vecInt, element: .int),
        TableCollection(stack: .vecDouble, element: .double), TableCollection(stack: .vecString, element: .string),
        TableCollection(stack: .string, element: .char)
    ]

    // MARK: - A collection into the table

    /// `v keys .label`: `v[i]` bound under `keys[i]`.
    static func bindEach(_ label: PushInstruction, _ collection: TableCollection) -> Behavior {
        let stack = collection.stack
        // On `.vecInt` the keys are the top vector and the collection is found
        // below it; elsewhere the collection is on top and the keys are found.
        let sameStack = stack == .vecInt
        let requirements: [Requirement] = sameStack
            ? [.reads(.vecInt), .takesFirst(.vecInt, matching: fitsFirstArgument)]
            : [.takes(stack), .readsFirst(.vecInt, matching: fitsFirstArgument)]
        return Behavior(label, requires: requirements, tags: [], behaviorClass: .operation,
                        body: .values { a, recording in
                            let (values, read) = sameStack ? (a[1], a[0]) : (a[0], a[1])
                            guard let keys = read.exactly(VecIntItem.self)?.value else { return [] }
                            // Each pair is made again by itself: its element and its key,
                            // each as its vector says to take it out, bound and re-keyed.
                            let elements = Interpreter.elements(of: values, recording)
                            let keyItems = Interpreter.elements(of: read, recording)
                            return keys.indices.map { index in
                                let item = elements.traced(index) ?? elements.items[index]
                                let key = keyItems.traced(index) ?? keyItems.items[index]
                                let call = recording(BindingItem.rebuilt(binding: item, to: key) ?? [])
                                return Router(.binding, BindingItem(key: keys[index], bound: item, call: call))
                            }
                        }, produces: .several(.binding))
        .described("Binds each element under a key: `v keys .\(label)` binds v[i] under keys[i], in order, so the "
                   + "last is on top of `.binding`, where "
                   + (sameStack
                      ? "keys is the top vector of ints and v the first one below it of the same length"
                      : "v is the top \(stack.noun) and keys the first vector of ints, from the top of `.vecInt` "
                        + "down, as long as v")
                   + " (a miss if there is none); takes v and leaves keys; a key that occurs twice keeps both "
                   + "values, the later one newest.")
    }

    // MARK: - The table into a collection

    /// The vector of keys on top of `.vecInt`, read and left, or the starvation.
    static func tableKeys(_ label: PushInstruction, _ context: ReadContext) -> Result<[Int], RouterList> {
        guard let keys = context.items(of: .vecInt).first?.exactly(VecIntItem.self) else {
            return .failure(RouterList(routers: refMissing(label, on: .vecInt, context.recording)))
        }
        return .success(keys.value)
    }

    /// Routers as an `Error`, so a starvation can be a `Result`'s failure.
    struct RouterList: Error { let routers: [Router] }

    /// `keys .label`: the newest value under each key.
    static func fromBindings(_ label: PushInstruction, _ collection: TableCollection) -> Behavior {
        Behavior.contextRead(label, reads: [.vecInt], observes: [.vecInt, .binding], tags: [.fallible],
                             produces: .results([collection.stack])) { _, context in
            let keys: [Int]
            switch tableKeys(label, context) {
            case .failure(let starved): return starved.routers
            case .success(let found): keys = found
            }
            let pairs = context.items(of: .binding)
            var values: [any Item] = []
            values.reserveCapacity(keys.count)
            for key in keys {
                // The newest binding of the key that holds this type: an older one of
                // another type does not hide it, and a newer one of another type does not either.
                let held = pairs.lazy.compactMap { $0 as? BindingItem }
                    .first { $0.key == key && PushStack.defaultStack(for: $0.bound) == collection.element }
                guard let held else {
                    return [refNotFound(label, "key \(key) holds no \(collection.element.noun)", context.recording)]
                }
                values.append(held.bound)
            }
            let made = values.isEmpty ? emptyCollection(holding: collection.element, call: [])
                                      : collected(values, call: [])
            guard let made else { return [] }
            return [Router(collection.stack, made.observed(by: label, context.recording))]
        }
        .described("Looks up several keys: `keys .\(label)` gives the newest \(collection.element.noun) bound "
                   + "under each key, in keys' order, as a \(collection.stack.noun), leaving keys; refuses when "
                   + "a key holds none, naming the key.")
    }

    /// `k .label`: every value of one type under k, oldest first.
    static func fromKey(_ label: PushInstruction, _ collection: TableCollection) -> Behavior {
        Behavior.contextRead(label, reads: [.int], observes: [.int, .binding],
                             produces: .results([collection.stack])) { _, context in
            guard let key = context.items(of: .int).first as? IntItem else {
                return refMissing(label, on: .int, context.recording)
            }
            let values: [any Item] = context.items(of: .binding).reversed().compactMap { item in
                guard let pair = item as? BindingItem, pair.key == key.value,
                      PushStack.defaultStack(for: pair.bound) == collection.element else { return nil }
                return pair.bound
            }
            let made = values.isEmpty ? emptyCollection(holding: collection.element, call: [])
                                      : collected(values, call: [])
            guard let made else { return [] }
            return [Router(collection.stack, made.observed(by: label, context.recording))]
        }
        .described("Gives everything bound under one key: `k .\(label)` gives every \(collection.element.noun) "
                   + "bound under k, the oldest first, as a \(collection.stack.noun), leaving k; values of "
                   + "another type are skipped, and a key with none gives an empty one.")
    }

    /// The distinct keys bound, ascending.
    static let bindingKeys_Behavior =
        Behavior.contextRead(.bindingKeys, observes: [.binding], produces: .results([.vecInt])) { _, context in
            let keys = Set(context.items(of: .binding).compactMap { ($0 as? BindingItem)?.key }).sorted()
            return [Router(.vecInt, VecIntItem(keys).observed(by: .bindingKeys, context.recording))]
        }
        .described("Pushes the distinct keys bound on `.binding`, ascending, as a vector of ints; an empty one "
                   + "when nothing is bound.")

    /// `keys .vecIntFromKeyDepths`: how many bindings each key has.
    static let vecIntFromKeyDepths_Behavior =
        Behavior.contextRead(.vecIntFromKeyDepths, reads: [.vecInt], observes: [.vecInt, .binding],
                             produces: .results([.vecInt])) { _, context in
            let keys: [Int]
            switch tableKeys(.vecIntFromKeyDepths, context) {
            case .failure(let starved): return starved.routers
            case .success(let found): keys = found
            }
            var counts: [Int: Int] = [:]
            for item in context.items(of: .binding) {
                if let pair = item as? BindingItem { counts[pair.key, default: 0] += 1 }
            }
            let tally = VecIntItem(keys.map { counts[$0] ?? 0 })
            return [Router(.vecInt, tally.observed(by: .vecIntFromKeyDepths, context.recording))]
        }
        .described("Counts the bindings of several keys: `keys .vecIntFromKeyDepths` gives how many bindings each "
                   + "key has, the shadowed ones included and 0 for an unbound key, as a vector of ints, "
                   + "leaving keys.")

    // MARK: - One key

    /// What running `value` puts on `.exec`: a code block's contents, anything
    /// else as itself. The first to run is last.
    static func running(_ value: any Item, _ recording: ProvenanceRecording) -> [Router] {
        if let block = value.exactly(CodeItem.self) {
            return Containment.contents(of: block, recording).reversed().map { Router(.exec, $0) }
        }
        return [Router(.exec, value)]
    }

    /// `k ( default ) .bindingDerefOr`: `.bindingDeref`, with a code block to run
    /// where it would refuse.
    ///
    /// A context read takes nothing but an int, so the default is read here and
    /// cleared by a `.codePop` that runs first, before anything the value does.
    static let bindingDerefOr_Behavior =
        Behavior.contextRead(.bindingDerefOr, reads: [.code, .int], observes: [.code, .int, .binding],
                             produces: .continuation) { _, context in
            guard let fallback = context.items(of: .code).first else {
                return refMissing(.bindingDerefOr, on: .code, context.recording)
            }
            guard let key = context.items(of: .int).first?.exactly(IntItem.self) else {
                return refMissing(.bindingDerefOr, on: .int, context.recording)
            }
            let pairs = context.items(of: .binding)
            let held = bindingDepth(of: key.value, in: pairs).flatMap { pairs[$0].exactly(BindingItem.self)?.bound }
            return running(held ?? fallback, context.recording) + [Router(.exec, InstructionItem(.codePop))]
        }
        .described("Runs the value bound to key k, as `.bindingDeref` does, or a default: "
                   + "`k ( default ) .bindingDerefOr` takes the code block and leaves k, and runs the code block's "
                   + "contents when k is unbound.")

    /// `k .bindingFlushKey`: every binding of k, removed. Through the
    /// continuation, as one `.bindingPopKey` for each, so nothing new is made
    /// and each removal is the weakening `.bindingPopKey` already is. An unbound
    /// key has nothing to remove, and that is no refusal, as flushing an empty
    /// stack is none.
    static let bindingFlushKey_Behavior =
        Behavior.contextRead(.bindingFlushKey, reads: [.int], observes: [.int, .binding],
                             produces: .continuation) { _, context in
            guard let key = context.items(of: .int).first?.exactly(IntItem.self) else {
                return refMissing(.bindingFlushKey, on: .int, context.recording)
            }
            let bound = context.items(of: .binding).count { $0.exactly(BindingItem.self)?.key == key.value }
            return (0..<bound).map { _ in Router(.exec, InstructionItem(.bindingPopKey)) }
        }
        .described("Discards every binding of key k, leaving k: `k .bindingFlushKey` runs one `.bindingPopKey` for "
                   + "each; an unbound key is left as it is, with no refusal.")

    /// `a b .bindingMoveKey`: a's newest binding becomes b's newest, on top of
    /// `.binding`. The older bindings of a stay under a.
    ///
    /// As `.bindingRun` replaces a pair, through the continuation: `a
    /// .bindingPopKey .intPop`, then the pair under its new key, which lands on
    /// top. Its crux binds the value and re-keys it to b.
    static let bindingMoveKey_Behavior =
        Behavior.contextRead(.bindingMoveKey, takes: [.int, .int], observes: [.binding], tags: [.fallible],
                             produces: .continuation) { a, context in
            let recording = context.recording
            guard let to = a[0].exactly(IntItem.self), let from = a[1].exactly(IntItem.self) else { return [] }
            let pairs = context.items(of: .binding)
            guard let depth = bindingDepth(of: from.value, in: pairs),
                  let value = pairs[depth].exactly(BindingItem.self)?.bound else {
                return [Router(.int, from), Router(.int, to),
                        refNotFound(.bindingMoveKey, "key \(from.value) is unbound", recording)]
            }
            // A value no binder binds (a bare instruction, from a pair written as a
            // literal) has no making to record, so the moved pair is observed.
            var moved = BindingItem(key: to.value, bound: value)
            if let remade = BindingItem.rebuilt(binding: value, to: to) {
                moved.call = recording(remade)
            } else {
                moved = moved.observed(by: .bindingMoveKey, recording)
            }
            return [Router(.exec, moved), Router(.exec, InstructionItem(.intPop)),
                    Router(.exec, InstructionItem(.bindingPopKey)), Router(.exec, from)]
        }
        .described("Moves a binding to another key: `a b .bindingMoveKey` gives key a's newest binding the key b "
                   + "and puts it on top of `.binding`, shadowing any older binding of b; a's older bindings "
                   + "stay under a; takes both; refuses when a is unbound, handing both back.")

    /// `k f .bindingMemo`: what k holds, or `f` of k, bound under k.
    ///
    /// A function whose output is a binding does not fit: its result could not
    /// be bound, since a pair holds any item but a pair (`BindingItem`). Until
    /// 2026-12-23 such a function fitted, and the memo bound its pair under k: a
    /// pair of pairs, with no history, which the crux fuzz found.
    static let bindingMemo_Behavior: Behavior = {
        let ofAnInt: Requirement = .takesFirst(.function) { candidate, _ in
            applicable(candidate).map {
                $0.holes.first?.stack == .int && $0.output != nil && $0.output != .binding
            } == true
        }
        let values = holeSourceStacks.filter { $0 != .binding }
        let outcomes = holeSourceStacks.map { [$0] } + values.map { [$0, .binding] }
        return Behavior(.bindingMemo, requires: [ofAnInt, .reads(.int)], tags: [.fallible],
                        behaviorClass: .operation, body: .applying { a, context in
            let function = asFunction(a[0])
            guard let key = a[1].exactly(IntItem.self), let output = function.output else { return [] }
            let pairs = context.items(of: .binding)
            if let depth = bindingDepth(of: key.value, in: pairs),
               let value = pairs[depth].exactly(BindingItem.self)?.bound {
                return [Router(PushStack.defaultStack(for: value) ?? .code, value)]
            }
            let app: Application
            switch prepare(function, binding: [.int: 1], context) {
            case .failure(let why): return refusal(.bindingMemo, why, context)
            case .success(let ready): app = ready
            }
            do throws(ApplicationFailure) {
                guard let result = try Interpreter.call(app, [key], context) else {
                    return refusal(.bindingMemo, Refusal("the function left nothing on its output stack",
                                                         kind: .notFound), context)
                }
                let value = result.observed(by: .bindingMemo, context.recording)
                // A result that no binder binds (a function can leave one on a stack
                // that is not its own) is pushed and not bound.
                guard let remade = BindingItem.rebuilt(binding: value, to: key) else {
                    return [Router(output, value)]
                }
                let pair = BindingItem(key: key.value, bound: value, call: context.recording(remade))
                return [Router(output, value), Router(.binding, pair)]
            } catch {
                return refusal(.bindingMemo, error.refusal, context)
            }
        }, produces: .alternatives(outcomes), observes: fillerStacks)
        .described("Looks a value up, or works it out once: `k f .bindingMemo` pushes the value bound to key k "
                   + "onto its stack; when k is unbound it applies to k the topmost function on "
                   + "`.function` whose first hole is an int and whose output is not a binding, pushes the "
                   + "result and binds it under k; takes the function and leaves k; refuses when the "
                   + "function leaves nothing, filler runs short or steps run out.")
    }()

    // MARK: - The family

    static let bindingTableBehaviors: [PushInstruction: Behavior] = {
        var family: [PushInstruction: Behavior] = [
            .bindingKeys: bindingKeys_Behavior,
            .vecIntFromKeyDepths: vecIntFromKeyDepths_Behavior,
            .bindingDerefOr: bindingDerefOr_Behavior,
            .bindingFlushKey: bindingFlushKey_Behavior,
            .bindingMoveKey: bindingMoveKey_Behavior,
            .bindingMemo: bindingMemo_Behavior
        ]
        for collection in tableCollections {
            let each = PushInstruction(rawValue: "\(collection.name)BindEach")!
            family[each] = bindEach(each, collection)
            let gathered = PushInstruction(rawValue: "\(collection.name)FromBindings")!
            family[gathered] = fromBindings(gathered, collection)
            let group = PushInstruction(rawValue: "\(collection.name)FromKey")!
            family[group] = fromKey(group, collection)
        }
        return family
    }()
}
