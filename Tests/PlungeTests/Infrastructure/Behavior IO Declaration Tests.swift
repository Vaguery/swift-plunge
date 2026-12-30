//
//  Behavior IO Declaration Tests.swift
//  PlungeTests
//
//  Every Behavior declares what it produces (`Produces`). These
//  drive each one on varied, seeded stacks (the `BehaviorIOSurvey` sampler) and
//  check that what it returns stays inside what it declares, so the language's
//  input-output map is a property of the definitions that running confirms.
//

@testable import Plunge
import Testing

@Suite
struct BehaviorIODeclarationTests {

    static let trials = 20

    /// The stacks of `routers`, sorted, so a declared list compares as a multiset.
    static func stacks(_ routers: [Router]) -> [PushStack] {
        routers.map(\.stack).sorted { $0.rawValue < $1.rawValue }
    }

    static func sorted(_ stacks: [PushStack]) -> [PushStack] {
        stacks.sorted { $0.rawValue < $1.rawValue }
    }

    static func counts(_ inty: Interpreter) -> [PushStack: Int] {
        Dictionary(uniqueKeysWithValues: PushStack.allCases.map { ($0, inty.stacks[$0]!.count) })
    }

    /// Whether `part` is a sub-multiset of `whole`.
    static func isSubmultiset(_ part: [PushStack], of whole: [PushStack]) -> Bool {
        var remaining = whole
        for stack in part {
            guard let index = remaining.firstIndex(of: stack) else { return false }
            remaining.remove(at: index)
        }
        return true
    }

    /// What `routers` would deliver if run to the end on an otherwise empty
    /// interpreter: the stacks that grew.
    static func delivered(by routers: [Router]) -> Set<PushStack> {
        let inty = Interpreter()
        for router in routers { inty.push(router.item, to: router.stack) }
        inty.run(stepLimit: 5_000)
        return Set(PushStack.allCases.filter { ![.exec, .iterator].contains($0) && !inty.stacks[$0]!.isEmpty })
    }

    /// Why `results` (the non-error Routers) fall outside `produces`, or nil if
    /// they do not.
    static func violation(_ results: [Router], of produces: Produces) -> String? {
        let got = stacks(results)
        switch produces {
        case .results(let declared):
            return got == sorted(declared) ? nil : "gave \(got), declared \(declared)"
        case .alternatives(let options):
            return options.contains { sorted($0) == got } ? nil : "gave \(got), declared one of \(options)"
        case .deferred(let stack):
            guard results.count == 1, results[0].stack == .exec,
                  PushStack.defaultStack(for: results[0].item) == stack
            else { return "gave \(got), declared a deferred .\(stack)" }
            return nil
        case .input, .constant:
            return got == [.exec] ? nil : "gave \(got), declared an input or a constant on .exec"
        case .delivery(let stack):
            guard got.allSatisfy({ [.exec, .iterator].contains($0) }) else { return "gave \(got), declared a loop" }
            let landed = delivered(by: results)
            return landed.isSubset(of: [stack]) ? nil : "delivered to \(landed), declared .\(stack)"
        case .positions:
            // A loop that copies (`DupTimes`) hands back an iterator and its play.
            return got.allSatisfy { [.exec, .iterator].contains($0) } ? nil : "gave \(got), declared positions"
        case .several(let stack):
            return got.allSatisfy { $0 == stack } ? nil : "gave \(got), declared any number on .\(stack)"
        case .continuation:
            return nil
        case .printed:
            return got.allSatisfy { $0 == .print } ? nil : "gave \(got), declared one item on .print"
        }
    }

    /// Every instruction, sorted, so each runs as its own case and in parallel.
    static let instructions = Interpreter.language.keys.sorted { $0.rawValue < $1.rawValue }

    /// A body's results for a plan already committed, the claims handed on as `Behavior.act` hands them.
    static func results(of behavior: Behavior, _ arguments: [any Item], _ claims: [Claim],
                        _ inty: Interpreter) -> [Router] {
        behavior.computeResults(from: arguments, leaving: claims, on: inty)
    }

    /// Runs `name`'s Behavior `trials` times on sampled stacks and checks each
    /// outcome: results inside the declaration, an error only from a `.fallible`
    /// Behavior (a refusal handing back at most its own arguments), and no stack
    /// changed in place except by a structural rule (its own) or control.
    @Test(arguments: instructions)
    func `results stay inside what the Behavior declares`(_ name: PushInstruction) {
        let behavior = Interpreter.language[name]!
        let index = Self.instructions.firstIndex(of: name)!
        var sampler = BehaviorIOSurvey.Sampler(rng: SeededRNG(seed: 41 + UInt64(index)))
        var ran = 0
        // A sieve needs the right item somewhere on its stack (a function that
        // fits, a partner of the same length), so its instruction gets more draws.
        let sieves = behavior.requirements.contains {
            switch $0 {
            case .takesFirst, .readsFirst, .takesFirstChosen: true
            default: false
            }
        }

        for trial in 0..<(sieves ? 3 * Self.trials : Self.trials) {
            let inty = sampler.interpreter()
            if behavior.behaviorClass == .contextRead {   // the constants and inputs; slow to bind
                withFuzzSeed(UInt64(trial)) { RandomCode.setRandomConstants(in: inty) }
            }
            let planner = Planner(for: inty)
            guard case .ready(let arguments, let claims) = planner.plan(behavior.requirements) else { continue }
            planner.commit(claims)
            ran += 1
            let before = Self.counts(inty)
            #if DEBUG
            // The stack watch exists in debug builds only.
            let watch = ReadContext.StackWatch(inty)
            let routers = ReadContext.$watch.withValue(watch) { Self.results(of: behavior, arguments, claims, inty) }
            let undeclared = watch.stacks.subtracting(behavior.observes)
            #expect(undeclared.isEmpty, "looks at \(undeclared.sorted()) without declaring it in `observes`")
            #else
            let routers = Self.results(of: behavior, arguments, claims, inty)
            #endif

            let free = Self.free(behavior)
            for (stack, count) in Self.counts(inty) where !free.contains(stack) {
                #expect(count == before[stack], "changed .\(stack) in place")
            }

            let errors = routers.filter { $0.stack == .error }
            let results = routers.filter { $0.stack != .error }
            guard !errors.isEmpty else {
                if let why = Self.violation(results, of: behavior.produces) { Issue.record("\(why)") }
                continue
            }
            // An unbound constant or input is the environment's error, not the edge's.
            let kinds = errors.compactMap { ($0.item as? ErrorItem)?.kind }
            let environmental = kinds.allSatisfy { [.missingConstant, .missingInput].contains($0) }
            if behavior.produces != .continuation, !environmental {
                #expect(behavior.tags.contains(.fallible),
                        "erred without `.fallible`: \((errors[0].item as? ErrorItem)?.value ?? "?")")
            }
            // A refusal may hand its arguments back untouched, and nothing else.
            let argumentStacks = Self.sorted(arguments.compactMap { PushStack.defaultStack(for: $0) })
            if !results.isEmpty, !Self.isSubmultiset(Self.stacks(results), of: argumentStacks) {
                if let why = Self.violation(results, of: behavior.produces) { Issue.record("refused, and \(why)") }
            }
        }
        #expect(ran > 0 || behavior.requirements.count > 4, "never found its arguments")
    }


    // MARK: - The map

    /// The stacks `behavior` may change in place.
    static func free(_ behavior: Behavior) -> Set<PushStack> {
        switch behavior.produces {
        case .positions(let stack): [stack, .error]   // a copy refused at maxStackDepth
        case .continuation:         Set(PushStack.allCases)   // control can bury an element anywhere
        default:                    []
        }
    }

    /// Which shape each instruction's output declaration has.
    static func shape(_ produces: Produces) -> String {
        switch produces {
        case .results(let stacks) where stacks.isEmpty: "nothing"
        case .results(let stacks) where stacks.count == 1: "one result"
        case .results: "fixed results"
        case .alternatives: "alternatives"
        case .deferred: "deferred"
        case .input: "input"
        case .constant: "constant"
        case .delivery: "delivery"
        case .several: "several"
        case .positions: "positions"
        case .continuation: "continuation"
        case .printed: "printed"
        }
    }

    /// The shape of the whole map, pinned so a change to it is noticed.
    @Test func `the map's shape`() {
        var counts: [String: Int] = [:]
        for signature in Interpreter.signatures.values { counts[Self.shape(signature.produces), default: 0] += 1 }
        #expect(Interpreter.signatures.count == Interpreter.language.count)
        #expect(counts == [
            // 2026-11-11: the `.function` family, `errorPreviousStep`, and the five
            // reduces, whose result is now always the element's type.
            // 2026-11-12: 25 element-wise vector operations, one result each; 70
            // sequence operations, the five Frequencies with two results; the
            // four scalar bool orderings; 70 with functions (the five Partitions
            // two results, the five Zips collected as map's); the function
            // instructions (apply and the iterations any value) and its binders.
            // codeFromFunction one result; the six function loops continuations.
            // 2026-11-13: printing moves an item onto `.print`; printNewline gone,
            // bindingPrint and functionPrint added. Later the same day: execQuote
            // (one result) and execPrint (printed) gone.
            // 2026-11-15: vecBoolXor and 13 broadcast vector operations, one result each.
            // 2026-11-19: constants lost their types; the 80 deferred pushes are
            // now the 80 listed constants, whose type the individual decides.
            // 2026-12-09: the three separator appends, one result each.
            // 2026-12-15: functionQuote, iteratorUnfolding, iteratorMapping and
            // iteratorReducing, one result each; iteratorPeekFunction, a result or none.
            // Iterators bound: iteratorRefAs, one result; iteratorRef, a pair and a key;
            // iteratorWith and bindingRun, the continuation. The four vecXPairs,
            // one result each: an iterator over the pairs. inputNth and constantNth,
            // the continuation, as the derefs; the ADFs: the 10 adfK and codeCall
            // the continuation, codeLoad one result, the 4 stores nothing.
            // 2026-12-18: the 13 lifted conversions, one result each; then the 12
            // comparisons with one scalar, the 3 string Each comparisons and the 5
            // char-class masks, one result each. Then vecBoolIndicesOfTrue and the
            // 5 xKeepWhere, one result each; the 5 xSelect and the 5 xSetWhere, one
            // result each. The 5 xIndices and the 5 xIndicesOf, one result each.
            // 2026-12-19: functionOrbit (a vector or a string) and functionUntil (a
            // value on any stack), alternatives both. The 5 seeded folds, whose value
            // lands on the stack of the function's output: alternatives.
            // The 13 xChoose, one result each. functionWhen and functionWhenElse, a
            // function each. functionZip, a collection of whatever its function gives:
            // alternatives.
            // The 12 rearrangements of `.exec` removed: 12 fewer rearrangements.
            // 2026-12-20: the six tests of one number and intIsMultipleOf, one result each.
            // intDivMod and doubleDivMod, two results each on one stack.
            // The smaller and the larger with one scalar and pairwise, 8, one result each.
            // The 6 xIfEmpty, one result each.
            // The 5 xReplicate and the 5 xReplicateInt, one result each.
            // The 5 xOccurrencesOfAll and vecIntTally, one result each.
            // The 18 bag operations (Difference, Intersect and IsSubset, six stacks), one result each.
            // The 15 tests of a whole collection (AllEqual, IsDistinct, IsSorted, five stacks), one result each.
            // The 5 xShift, 5 xPadStart and 5 xPadEnd, one result each.
            // The 5 xUninterleave, two results each on one stack.
            // The 5 xTranspose and the 5 xIndicesByColumn, one result each.
            // The 5 xSplitWhere, one result each; the 5 xZipAdjacent, alternatives as a zip's are.
            // The 5 xReduceChunks, one result each; the 5 xOuter, alternatives as a zip's are.
            // The 2 AdjacentDifferences and the 5 xSplitAt, one result each.
            // The 5 xFoldChunks and functionOuter, alternatives as a zip's are.
            // functionNot, functionBoth and functionEither, one function each.
            // The 13 on a code block's root items (map, 10 conversions, gather, keep), one result each.
            // The 4 rearranging root forms and the 11 codeIsXEach, one result each.
            // 2026-12-21: execStackIsEmpty (one result) gone.
            // vecDoubleNorm, Distance and Perp, one result each; vecDoubleCross, a double or a vector.
            // The 5 xFill, one result each; iteratorTake and iteratorDrop, alternatives as a loop's endings are.
            // intFloorQuot and intFloorMod, one result each; intFloorDivMod, two on one stack.
            // vecIntFromStringDigits, stringFromVecIntDigits and vecStringLengths, one result each.
            // codeMapPoints (2026-12-22): one result.
            // The binding tables (2026-12-22): the 5 xFromBindings, the 5 xFromKey, bindingKeys and
            // vecIntFromKeyDepths, one result each; bindingMemo, a value or a value and its pair.
            // 2026-12-23: the 5 xMapDo, a collection of whatever type the body makes; the 5 xFilterDo, one each.
            // 2026-12-23: the 8 LTE and GTE comparisons with one value, one result each.
            // 2026-12-23: the 8 LTEEach and GTEEach, one result each.
            // +8 one result: the trivializers and the digit instructions (2026-12-23)
            // 2026-12-23: the 6 conversions between bools and text, one result each.
            // 2026-12-23: the 5 xMapDoVerbose, a code block each.
            // 2026-12-29: the 5 xMorph, an iterator each, and the 5 xMorphNth, one result each.
            // 2026-12-30: doublePi, doubleE and doublePhi, one result each from no arguments.
            // 2026-12-30: the 4 inverse trigonometric and the 3 hyperbolic functions, one result each.
            "one result": 973, "fixed results": 99, "alternatives": 60,
            // 2026-12-21: the 9 stores of the stacks that hold values give nothing;
            // codeStoreDo and codePeekDo are continuations.
            // 2026-12-22: the 5 xBindEach push a pair for each element (several);
            // bindingDerefOr and bindingMoveKey are continuations.
            "constant": 80, "input": 10, "delivery": 7, "several": 6, "nothing": 13,
            // 2026-12-23: bindingFlushKey is a continuation.
            "positions": 171, "continuation": 69, "printed": 13
        ])
    }

    @Test func `backward chaining starts from the instructions producing a stack`() {
        let bools = Set(Interpreter.producers[.bool] ?? [])
        #expect(bools.isSuperset(of: [.intGT, .boolEq, .intStackIsEmpty, .boolAnd]))
        #expect(!bools.contains(.intAdd))
        #expect(Interpreter.producers.values.allSatisfy { !$0.contains(.constant(3)) },
                "a constant has no type, so it produces none")
        #expect(Interpreter.producers[.char]?.contains(.stringPushAll) == true,
                "a delivery counts where it delivers")
        #expect(Interpreter.producers.values.allSatisfy { !$0.contains(.codeIf) }, "a continuation produces no type")
    }

    @Test func `a signature reads its inputs off the requirements`() {
        let construct = Interpreter.signatures[.vecIntConstruct]!
        #expect(construct.consumes == [.vecInt: 1])
        #expect(construct.variadic == [.int])
        #expect(construct.produces == .results([.vecInt]))

        let greater = Interpreter.signatures[.intGT]!
        #expect(greater.reads == [.int: 2] && greater.consumes.isEmpty)
        #expect(greater.produces == .results([.bool]) && !greater.isPartial)
        #expect(Interpreter.signatures[.intQuot]!.isPartial)

        #expect(Interpreter.signatures[.intYank]!.produces == .positions(.int))
        #expect(Interpreter.signatures[.intYank]!.needs == [.int: 2])
    }
}
