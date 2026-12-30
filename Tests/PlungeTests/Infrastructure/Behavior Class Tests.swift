//
//  Behavior Class Tests.swift
//  PlungeTests
//
//  Every Behavior declares one `BehaviorClass`. The class is
//  judgment, like a tag, so these tests do not re-derive it. They check each
//  declaration against what the Behavior can reach and what it does when run on
//  a well-stocked interpreter.
//

@testable import Plunge
import Testing

@Suite
struct BehaviorClassTests {

    /// A well-typed item for each stack, so every Behavior finds its arguments.
    /// Samples carry no `call`, which is what lets the structural test tell a
    /// rearranged item from a computed one.
    func sample(for stack: PushStack, flag: Bool) -> any Item {
        switch stack {
        case .bool:      BoolItem(flag)
        case .int:       IntItem(1)
        case .double:    DoubleItem(1.0)
        case .char:      CharItem("a")
        case .string:    StringItem("x y")
        case .code:      CodeItem([IntItem(7)])
        case .vecBool:   VecBoolItem([false, true])
        case .vecInt:    VecIntItem([1, 2, 3])
        case .vecDouble: VecDoubleItem([1.0, 2.0])
        case .vecString: VecStringItem(["a", "b"])
        case .iterator:  IteratorItem(kind: .counting(stride: 1), origin: IntItem(0),
                                      destination: IntItem(3), body: CodeItem([IntItem(7)]), emits: true)
        case .exec:      BoolItem(flag)
        case .binding:       BindingItem(key: 2, bound: BoolItem(flag))
        case .function:  FunctionItem(bare: InstructionItem(flag ? .intAdd : .intSubtract))
        case .error:     ErrorItem("x")
        case .print:     IntItem(1)
        }
    }

    /// An interpreter with five samples on every stack but `.error`.
    func seeded(flag: Bool = false) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        for stack in PushStack.allCases where stack != .error {
            for _ in 0..<5 { inty.stacks[stack]!.prepend(sample(for: stack, flag: flag)) }
        }
        // Every ADF slot holds a block, so a call has something to run (2026-12-15).
        inty.adfs = Array(repeating: CodeItem([IntItem(1)]), count: PushInstruction.listedADFCount)
        return inty
    }

    func members(_ behaviorClass: BehaviorClass) -> [PushInstruction] {
        Interpreter.instructions(in: behaviorClass).sorted { $0.rawValue < $1.rawValue }
    }


    // MARK: - The partition

    @Test func `every instruction declares exactly one class`() {
        var seen = Set<PushInstruction>()
        for behaviorClass in BehaviorClass.allCases {
            let these = Interpreter.instructions(in: behaviorClass)
            #expect(seen.isDisjoint(with: these), "\(behaviorClass) overlaps another class")
            seen.formUnion(these)
        }
        #expect(seen == Set(Interpreter.language.keys))
    }

    /// Pinned so that a new instruction is classed on purpose. Most land in
    /// `.operation` by default; if one should not, this is where it shows.
    @Test func `the partition, pinned`() {
        let counts = Dictionary(uniqueKeysWithValues: BehaviorClass.allCases.map {
            ($0, Interpreter.instructions(in: $0).count)
        })
        #expect(counts == [
            .operation: 1017,   // incl. 18 finds and IndexOf…From; bindingEq/Rekey/Quote/FromCode/Unpack, 10 xRefAs;
                               // functionEq, codePushAllFunctions; 26 element-wise (vecBoolXor 2026-11-15),
                               // 13 broadcast (2026-11-15), 70 sequence, 4 bool orderings,
                               // 70 collection operations with functions, 6 on functions, functionRefAs,
                               // codeFromFunction; the 3 separator appends (2026-12-09); functionQuote,
                               // iteratorUnfolding, iteratorPeekFunction,
                               // iteratorMapping and iteratorReducing (2026-12-15); iteratorRefAs, the 11th xRefAs;
                               // the 4 vecXPairs (2026-12-15); the 13 lifted conversions (2026-12-18);
                               // the 12 comparisons with one scalar, the 3 string Each
                               // comparisons and the 5 char-class masks (2026-12-18);
                               // vecBoolIndicesOfTrue and the 5 xKeepWhere, the 5 xSelect and
                               // the 5 xSetWhere (2026-12-18); the 5 xIndices and the 5
                               // xIndicesOf (2026-12-18); vecIntAbs and vecDoubleAbs (2026-12-18);
                               // the 5 xGather, the 5 xGrade and the 5 xRank (2026-12-18);
                               // the 5 xIndexOfAll and the 5 xContainsEach (2026-12-18);
                               // the other 10 instructions of one int or one double, lifted (2026-12-18);
                               // functionOrbit and functionUntil (2026-12-19); the 5 seeded folds (2026-12-19);
                               // the 13 xChoose, named as the stack family is but operations (2026-12-19);
                               // functionWhen and functionWhenElse (2026-12-19); functionZip (2026-12-19);
                               // the six tests of one number and intIsMultipleOf (2026-12-20);
                               // intDivMod and doubleDivMod (2026-12-20); the 4 Min/Max with one
                               // scalar and the 4 Min/Max Pairwise (2026-12-20); the 6 xIfEmpty (2026-12-20);
                               // the 5 xReplicate and the 5 xReplicateInt (2026-12-20);
                               // the 5 xOccurrencesOfAll and vecIntTally (2026-12-20);
                               // the 18 bag operations (2026-12-20);
                               // the 15 tests of a whole collection: AllEqual, IsDistinct, IsSorted (2026-12-20);
                               // the 5 xShift, 5 xPadStart, 5 xPadEnd and 5 xUninterleave (2026-12-20);
                               // the 5 xTranspose and the 5 xIndicesByColumn (2026-12-20);
                               // the 5 xZipAdjacent and the 5 xSplitWhere (2026-12-20);
                               // the 5 xReduceChunks and the 5 xOuter (2026-12-20);
                               // the 2 AdjacentDifferences, 5 xSplitAt, 5 xFoldChunks and functionOuter (2026-12-20);
                               // functionNot, functionBoth and functionEither (2026-12-21);
                               // codeMapRoot, the 5 xFromCodeItems, the 5 codeFromX, codeGatherRoot and
                               // codeKeepWhereRoot (2026-12-21);
                               // codeRotateRoot, codeInterleaveRoot, codeChunksRoot, codeWindowsRoot and
                               // the 11 codeIsXEach (2026-12-21);
                               // vecDoubleNorm, Distance, Cross and Perp (2026-12-22);
                               // the 5 xFill, iteratorTake and iteratorDrop (2026-12-22);
                               // intFloorQuot, intFloorMod and intFloorDivMod (2026-12-22);
                               // vecIntFromStringDigits, stringFromVecIntDigits and vecStringLengths (2026-12-22);
                               // codeMapPoints (2026-12-22);
                               // the 5 xBindEach and bindingMemo (2026-12-22);
                               // the 5 xMapDo and the 5 xFilterDo (2026-12-23);
                               // the 8 comparisons with one value for at least and at most (2026-12-23);
                               // the 8 LTEEach and GTEEach (2026-12-23);
                               // intGCD, intIsEven, charIsVowel, stringIsVowelEach, 4 on digits in a base (2026-12-23);
                               // boolFromString, boolFromChar, charFromBool, their 3 collection forms (2026-12-23);
                               // the 5 xMapDoVerbose (2026-12-23);
                               // the 5 xMorph and the 5 xMorphNth (2026-12-29);
                               // doublePi, doubleE and doublePhi (2026-12-30);
                               // the 4 inverse trigonometric and the 3 hyperbolic functions (2026-12-30)
            .structural: 171,   // 13 families × 13 stacks (DeleteAtDepth the 13th), execFlush, bindingPopKey
            .contextRead: 227,  // 80 constants, 10 inputs, 27 depth/emptiness (execStackIsEmpty gone
                                // 2026-12-21), 5 counts, errorPreviousStep,
                                // 10 readItems/readStack/fromChars,
                                // 50 lookups, 10 xRef, bindingFreshKey, 4 derefs, bindingDo, 5 key/depth finders,
                                // bindingContainsKey, bindingOccurrencesOfKey, functionRef; iteratorRef (the 11th xRef)
                                // and bindingRun (2026-12-15); inputNth, constantNth and codeLoad (2026-12-15);
                                // the 5 xFromBindings, the 5 xFromKey, bindingKeys, vecIntFromKeyDepths,
                                // bindingDerefOr and bindingMoveKey (2026-12-22);
                                // bindingFlushKey (2026-12-23)
            .control: 60,       // incl. 12 xWith (iteratorWith 2026-12-15) and bindingScope; the 6 function loops;
                                // the 10 adfK and codeCall (2026-12-15); codeStoreDo and codePeekDo
                                // (2026-12-21)
            .channel: 13,       // one print for every stack but the channels and `.exec` (2026-11-13:
                                // printNewline gone, bindingPrint and functionPrint added, execPrint gone)
                                // (2026-11-13: execQuote, an operation, gone)
            .storage: 13        // codeStore, functionStore, bindingStore, iteratorStore (2026-12-15);
                                // the 9 stores of the stacks that hold values (2026-12-21)
        ], "\(counts)")
    }


    // MARK: - What each class can reach

    /// The body's type is what a Behavior can reach, so each class must have its
    /// own: only a context read sees the interpreter, only a channel prints, only
    /// a structural rule changes positions in place. Operations and control share
    /// `values`, and control alone may also write the continuation directly.
    /// Control may also run a function, as operations that apply one do: an
    /// unfolding iterator's pass applies its step (2026-12-15). A store's body is
    /// control effects, which is how a slot is written (2026-12-15).
    @Test func `every class has the body that lets it do what it says`() {
        for (name, behavior) in Interpreter.language {
            let fits = switch (behavior.behaviorClass, behavior.body) {
            case (.operation, .values), (.operation, .applying), (.control, .values), (.control, .control),
                 (.control, .controlApplying),
                 (.structural, .structural), (.contextRead, .contextRead), (.channel, .channel),
                 (.storage, .control): true
            default: false
            }
            #expect(fits, "\(name) is \(behavior.behaviorClass) with a mismatched body")
        }
    }

    /// A context read consumes no data but an int: `readItems` takes a count, and
    /// `.inputNth`, `.constantNth`, `.codeLoad` and `.bindingRun` an index or a key
    /// (2026-12-15); a probe or an item to bind is read and left.
    @Test func `a context read takes at most a count, and reads the rest`() {
        for name in members(.contextRead) {
            for requirement in Interpreter.language[name]!.requirements {
                switch requirement {
                case .takes(.int), .reads: continue
                default: Issue.record("\(name) requires \(requirement)")
                }
            }
        }
    }


    // MARK: - What each class does

    /// A print adds one item to `.print` and nothing to any other stack (`.error`
    /// aside, as for every class).
    @Test func `a channel adds only to .print`() {
        for name in members(.channel) {
            let inty = seeded()
            let before = PushStack.allCases.map { inty.stacks[$0]!.count }
            Interpreter.language[name]!.act(on: inty)
            for (stack, count) in zip(PushStack.allCases, before) where stack != .error {
                if stack == .print {
                    #expect(inty.stacks[stack]!.count == count + 1, "\(name) printed one item")
                } else {
                    #expect(inty.stacks[stack]!.count <= count, "\(name) added to .\(stack)")
                }
            }
        }
    }

    /// Rearranging records nothing (provenance law 1): after a structural rule,
    /// and any loop it started has run, every item is one of the samples, none
    /// carrying a `call` of its own. An operation's result would carry one.
    @Test func `a structural rule makes no new value`() {
        for name in members(.structural) {
            let inty = seeded()
            Interpreter.language[name]!.act(on: inty)
            inty.run()
            for stack in PushStack.allCases where stack != .error {
                for item in inty.stacks[stack]! where !item.call.isEmpty {
                    Issue.record("\(name) left \(item.pretty()) on .\(stack) with a call")
                }
            }
        }
    }

    /// A store writes one ADF slot and nothing else: the item it took is in the
    /// slot, and no stack but the one it took from (and `.int`, for the index)
    /// changed (2026-12-15).
    @Test func `a store writes only its slot`() {
        for name in members(.storage) {
            let inty = seeded()
            inty.adfs = Array(repeating: nil, count: PushInstruction.listedADFCount)
            let before = PushStack.allCases.map { inty.stacks[$0]!.count }
            Interpreter.language[name]!.act(on: inty)
            #expect(inty.adfs.compactMap { $0 }.count == 1, "\(name) filled no slot")
            for (stack, count) in zip(PushStack.allCases, before) where stack != .error {
                #expect(inty.stacks[stack]!.count <= count, "\(name) added to .\(stack)")
            }
        }
    }

    /// Control writes the continuation: on one or other seeding (so both
    /// branches of a conditional are tried), `.exec` ends up holding something
    /// that is not one of the seeded samples.
    @Test func `control writes the continuation`() {
        for name in members(.control) {
            let wrote = [false, true].contains { flag in
                let inty = seeded(flag: flag)
                Interpreter.language[name]!.act(on: inty)
                return inty.stacks[.exec]!.contains { !$0.isEqual(to: BoolItem(flag)) }
            }
            #expect(wrote, "\(name) never wrote .exec")
        }
    }

    /// The converse for operations: one that writes `.exec` is control,
    /// or an operation that delivers its values through an iterator loop (the
    /// explode family and the iterator constructors that start running), or a
    /// structural rule on `.exec` itself.
    @Test func `a plain operation writes the continuation only to deliver values`() {
        for name in members(.operation) {
            let inty = seeded()
            Interpreter.language[name]!.act(on: inty)
            for item in inty.stacks[.exec]! where !item.isEqual(to: BoolItem(false)) {
                let delivers = item is IteratorItem
                    || (item as? InstructionItem)?.value == .iteratorPlay
                #expect(delivers, "\(name) put \(item.pretty()) on .exec")
            }
        }
    }
}
