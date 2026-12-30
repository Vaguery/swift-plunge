//
//  Instruction Infrastructure.swift
//  Plunge
//
//  Created by Bill Tozier on 5/30/26.
//

import DequeModule
import Foundation


// Propeller replica language

// The enum below is the list of every name, which grows with the language, so
// its body length is exempt from the lint rule.
/// The name of every named instruction: every instruction except the input and
/// constant families (see ``PushInstruction``).
///
/// A name's raw value is the instruction's name, the one the
/// <doc:InstructionReference> lists it under. Code rarely needs this type: a
/// ``PushInstruction`` has a shorthand for every name, so `.intAdd` can be written
/// wherever an instruction is expected.
public nonisolated enum InstructionName: String, CaseIterable, // swiftlint:disable:this type_body_length
                                         Codable, Sendable {


    // BOOL instructions
    //
    case boolAnd, boolIfPThenQ, boolIfQThenP, boolNand, boolNor, boolNot, boolNotP, boolNotPandQ, boolNotQ, boolOr, boolP, boolPandNotQ, boolQ, boolXnor, boolXor

    // bool comparison (false before true, 2026-11-12)
    case boolEq, boolLT, boolLTE, boolGT, boolGTE

    // bool conversion
    case boolFromDouble, boolFromInt

    // bool combinators
    case boolDeepDup, boolDup, boolDupItems, boolDupTimes, boolStackIsEmpty, boolFlush, boolPop, boolPopItems, boolRot, boolShove, boolStackDepth, boolSwap, boolYank, boolYankDup


    // CHAR instructions
    //
    case charIsDigit, charIsLetter, charIsWhitespace

    // char comparison
    case charEq, charGT, charGTE, charLT, charLTE

    // char conversion
    case charFromDouble, charFromInt

    // char combinators
    case charDeepDup, charDup, charDupItems, charDupTimes, charStackIsEmpty, charFlush, charPop, charPopItems, charRot, charShove, charStackDepth, charSwap, charYank, charYankDup


    // CODE instructions
    // wherever a tree ordering is needed, it is pre-order (a node before its children)
    //
    case codeConcat, codeContainer, codeContains, codeCutAtGap, codeCutRoot, codeDepth, codeDo, codeFlatten, codeFlattenOnce, codeFlattenNth, codeFlattenRange, codePair, codeDoIf, codeIndexOf, codeOccurrencesOf, codeInsertAtGap, codeItemIsEmpty, codeIterate, codeIterateEmit, codeIterateDo, codeIterateRoot, codeLength, codeLengthRoot, codeNth, codeNthRoot, codePeekNth, codePeekNthRoot, codeDoNth, codeDoNthRoot, codeEmitNth, codeEmitNthRoot, codeRemoveNth, codeReplace, codeReplaceFirst, codeWidth, codeWrap, codeWrapRange

    /// Drive an iterator to exhaustion and box everything it emitted into a code block.
    ///
    /// **The general case of collecting**, and the reason it never refuses: a
    /// CodeItem is this language's vector-of-anything, so *every* iterator has an
    /// answer here. `.vecFromIterator` is the special case for when the emissions
    /// happen to be uniform scalars and a real vector will hold them.
    ///
    /// It is also one of the few genuine **producers** of `.code`, which is the
    /// language's structurally scarcest resource — until now, only the five quotes
    /// made new code out of anything (Stack economics, part 1).
    case codeFromIterator

    // code comparison
    case codeEq

    // code conversion
    case intQuote, boolQuote, charQuote, stringQuote, doubleQuote

    /// Box a live iterator and park it on `.code`.
    ///
    /// The other quotes lift a *value* out of reach of its own stack's
    /// combinators. This one lifts a **loop** out of reach of a pending
    /// continuation, which is a sharper thing to want: `.iteratorPlay` advances
    /// whatever is on top of `.iterator` and does not name its iterator, so before
    /// this the only way to keep a loop from being advanced was to have a *second*
    /// loop to displace it with. A lone iterator could be re-aimed or killed, never
    /// shelved.
    ///
    /// `( «iter» ) .codeDo` gives it back: the code block unwraps onto `.exec`, and an
    /// iterator is not an instruction, so `pushDefault` routes it home to
    /// `.iterator`. Nothing new was needed for the return trip.
    case iteratorQuote

    /// Boxes the top function in a one-item code block on `.code` (2026-12-15).
    /// Before this, the only way a function reached code was `.codeFromFunction`,
    /// which gives its body with the holes left out, so the function did not
    /// survive the trip. `( «fn» ) .codeDo` gives it back, as for an iterator:
    /// a function is not an instruction, so `pushDefault` routes it home to
    /// `.function`. The function is not applied by running the block; code
    /// that wants it applied says so (`.functionApply`).
    case functionQuote

    /// An iterator that unfolds a self-contained step function from a seed,
    /// x, f(x), f(f(x)), …, and the getter for its function (2026-12-15).
    case iteratorUnfolding, iteratorPeekFunction
    /// An iterator that maps a self-contained function over a vector's or a
    /// string's elements, f(v[0]), f(v[1]), … (2026-12-15).
    case iteratorMapping
    /// An iterator that folds a self-contained function of two elements over a
    /// vector's or a string's elements, giving each running value (2026-12-15).
    case iteratorReducing

    // code combinators
    case codeDeepDup, codeDup, codeDupItems, codeDupTimes, codeStackIsEmpty, codeFlush, codePop, codePopItems, codeRot, codeShove, codeStackDepth, codeSwap, codeYank, codeYankDup


    // DOUBLE instructions
    //
    case doubleAdd, doubleCos, doubleDec, doubleDivide, doubleInc, doubleMax, doubleMin, doublePeekMax, doublePeekMin, doubleMod, doubleMultiply, doubleQuot, doubleSin, doubleSubtract, doubleTan

    // double comparison
    case doubleEq, doubleGT, doubleGTE, doubleLT, doubleLTE

    // double conversion
    case doubleFromBool, doubleFromChar, doubleFromString, doubleFromInt

    // double combinators
    case doubleDeepDup, doubleDup, doubleDupItems, doubleDupTimes, doubleStackIsEmpty, doubleFlush, doublePop, doublePopItems, doubleRot, doubleShove, doubleStackDepth, doubleSwap, doubleYank, doubleYankDup


    // code control: branching, loops and combinators. Each takes its code blocks
    // from `.code`; they were named `exec…` (`execIf`, `execDoTimes` and the rest)
    // through 0.9.0, after Push, and renamed 2026-12-21 (#129). The order of the
    // cases is the one they had then.
    //
    case codeDoCount, codeDoRange, codeDoTimes, codeDoWhile, codeIf, codeK, codeS, codeWhen, codeWhile, codeY

    // EXEC instructions
    //

    // No instruction takes an argument from `.exec`. It holds what is about to
    // run, not arguments: it is special in the way the channels are. `execEq`
    // (removed 2026-11-07), `execQuote` and `execPrint` (removed 2026-11-13) did:
    // with blocks landing on `.code` intact, `( A ) ( B ) .codeEq`, a literal
    // `( x )` and `( x ) .codePrint` do the same jobs, and a crux written prefix,
    // as theirs were, cannot reproduce an operand that was derived rather than
    // written. The twelve rearrangements of its stack family (`execDup`,
    // `execSwap`, `execPop` and the rest) were the last, removed 2026-12-19:
    // `.code`'s family does the same on blocks that are arguments.

    // What is left of the stack family on .exec: stopping, and its depth.
    // `execStackIsEmpty` was removed 2026-12-21: it was true only as the last
    // thing to run (in a function's body as in a program), and `.execStackDepth`
    // says as much.
    case execFlush, execStackDepth




    // INT instructions
    //
    case intAdd, intDec, intInc, intMax, intMin, intPeekMax, intPeekMin, intMod, intMultiply, intQuot, intSubtract

    // int comparison
    case intEq, intGT, intGTE, intLT, intLTE

    // int conversion
    case intFromBool, intFromChar, intFromDouble, intFromString

    // int combinators
    case intDeepDup, intDup, intDupItems, intDupTimes, intStackIsEmpty, intFlush, intPop, intPopItems, intRot, intShove, intStackDepth, intSwap, intYank, intYankDup


    // ITERATOR instructions
    //
    // An iterator encapsulates the state of one loop: where it started, where it
    // ends, its stride, how far it has come, and the body it emits each pass.
    // Stepping is the only thing that moves it; the getters below are the only
    // things that read it.
    case iteratorStep, iteratorPlay, iteratorPlayDelayed, iteratorPopState

    // iterator getters
    //
    // `Peek` rather than the bare field name, because these are the language's
    // one deliberate exception to "an instruction eats its argument": they hand
    // the iterator back untouched. A live loop is not a value, and a getter that
    // killed it to report its stride would be useless in the body, which is
    // exactly where a program wants to ask. The name is the warning label.
    case iteratorPeekStart, iteratorPeekEnd, iteratorPeekStride, iteratorPeekBody
    case iteratorPeekLaps

    // iterator setters
    //
    // These re-aim a loop that is already running. They consume their new value
    // and hand the iterator back changed — so unlike `Peek` they are ordinary in
    // that respect, and only the iterator itself survives.
    //
    // **A change that finishes the loop destroys it.** Carry the counter past the
    // end, hand a counting iterator a string to count from, or set a negative
    // depth, and there is nothing left to emit — so nothing comes back. That is
    // the same rule every other path already follows: a spent iterator is not a
    // thing.
    case iteratorSetStart, iteratorSetEnd, iteratorSetCounter, iteratorSetDepth

    /// How many times a walking iterator goes round its source. Cycling is an
    /// attribute rather than a kind, and this is the only way to set it: no
    /// constructor takes it, so an iterator that never asks pays nothing — not an
    /// argument, and not a longer crux.
    ///
    /// **Refused for `.counting` and `.repeating`**, which keep their span in
    /// `destination`; laps there would be a second number meaning the same thing.
    /// A sawtooth counter is a cycling walk over a vector of the numbers.
    case iteratorSetLaps

    /// Rewind a loop: the cursor goes back to 0, and start, end, stride and body
    /// are left exactly as they were.
    ///
    /// It is not `0 .iteratorSetCounter` with fewer keystrokes. **It takes no
    /// arguments**, and `.int` is unmet more often than not (Stack economics), so
    /// the setter frequently cannot fire where this always can. In a language whose
    /// defining flaw is argument starvation, a zero-argument form of a useful
    /// operation earns its own instruction.
    case iteratorRestart

    // iterator construction
    //
    // All construct-only: they build an iterator and leave it alone, never
    // running it. They exist so `crux()` has something to say — an iterator's
    // record rebuilds it by state, and re-running that record has to produce the
    // iterator rather than run its loop.
    case iteratorFromIntRange
    case iteratorFromString, iteratorFromStringLetters, iteratorFromStringWords
    case iteratorFromVecBool, iteratorFromVecDouble, iteratorFromVecInt, iteratorFromVecString
    // A CodeItem is the universal box: it can hold any item, so ONE constructor
    // covers a repeating iterator over all thirteen stacks rather than thirteen.
    // The `IntoExec` variants exist because `.exec` is the one target that cannot
    // be derived from the element — its contents are heterogeneous *and* pending —
    // and a PushStack is not expressible as a Push value, so the exception has to
    // live in the name.
    case iteratorFromCodeRoot, iteratorFromCodeRootIntoExec, iteratorFromCode, iteratorFromCodeEmit, iteratorFromCodeDo
    case iteratorRepeating, iteratorRepeatingIntoExec

    // iterator combinators
    case iteratorDeepDup, iteratorDup, iteratorDupItems, iteratorDupTimes, iteratorStackIsEmpty, iteratorEq, iteratorFlush, iteratorPop, iteratorPopItems, iteratorRot, iteratorShove, iteratorStackDepth, iteratorSwap, iteratorYank, iteratorYankDup


    // PRINT instructions
    //
    case bindingPrint, boolPrint, charPrint, codePrint, doublePrint, functionPrint, intPrint, iteratorPrint
    case stringPrint, vecBoolPrint, vecDoublePrint, vecIntPrint, vecStringPrint


    // STRING instructions
    //
    case stringAppendComma, stringAppendNewline, stringAppendSpace, stringButLast, stringConcat, stringConj, stringContainsRun, stringContains, stringDrop, stringFirst, stringIndexOf, stringItemIsEmpty, stringIterate, stringLast, stringLength, stringNth, stringNthWord, stringPeekNthWord, stringOccurrencesOf, stringOccurrencesOfRun, stringRemove, stringReplaceRun, stringReplace, stringReplaceFirstRun, stringReplaceFirst, stringRest, stringReverse, stringSet, stringPushAllWords, stringSlice, stringTake, stringCut, stringDropLast, stringTakeLast, stringPeekNth

    // string comparison
    case stringEq, stringGT, stringGTE, stringLT, stringLTE

    // string conversion
    case stringFromBool, stringFromChar, stringFromDouble, stringFromInt, stringPushAllLetters, stringPushAll

    // string combinators
    case stringDeepDup, stringDup, stringDupItems, stringDupTimes, stringStackIsEmpty, stringFlush, stringPop, stringPopItems, stringRot, stringShove, stringStackDepth, stringSwap, stringYank, stringYankDup


    // VECBOOL instructions
    //
    case vecBoolButLast, vecBoolConcat, vecBoolConj, vecBoolContains, vecBoolDrop, vecBoolFirst, vecBoolIndexOf, vecBoolItemIsEmpty, vecBoolIterate, vecBoolLast, vecBoolLength, vecBoolNth, vecBoolOccurrencesOf, vecBoolRemove, vecBoolReplace, vecBoolReplaceFirst, vecBoolRest, vecBoolReverse, vecBoolSet, vecBoolSlice, vecBoolTake, vecBoolCut, vecBoolContainsRun, vecBoolIndexOfRun, vecBoolOccurrencesOfRun, vecBoolReplaceRun, vecBoolReplaceFirstRun, vecBoolReadItems, vecBoolReadStack, vecBoolDropLast, vecBoolTakeLast, vecBoolPeekNth

    // vecBool comparison
    case vecBoolEq

    // vecBool conversion
    case vecBoolPushAll, vecBoolConstruct

    // vecBool combinators
    case vecBoolDeepDup, vecBoolDup, vecBoolDupItems, vecBoolDupTimes, vecBoolStackIsEmpty, vecBoolFlush, vecBoolPop, vecBoolPopItems, vecBoolRot, vecBoolShove, vecBoolStackDepth, vecBoolSwap, vecBoolYank, vecBoolYankDup


    /// Drive an iterator to exhaustion and collect what it emits into a vector of
    /// the matching type — the one vector instruction belonging to no one vector
    /// type, because **its result type is its argument's**. Hand it an
    /// Int-emitting iterator and a `vecInt` comes back; a Bool-emitting one and a
    /// `vecBool` does.
    ///
    /// That polymorphism is what lets this exist without a sieve. A genome cannot
    /// *ask* for "an iterator that emits Ints" — `.iterator` is homogeneous by
    /// type and heterogeneous by behavior, and asking for the top one and hoping
    /// is all anything can do. So this
    /// takes whatever iterator is there and answers in kind, rather than
    /// demanding a type it has no way to find.
    case vecFromIterator

    // VECDOUBLE instructions
    //
    case vecDoubleButLast, vecDoubleConcat, vecDoubleConj, vecDoubleContains, vecDoubleDrop, vecDoubleFirst, vecDoubleIndexOf, vecDoubleItemIsEmpty, vecDoubleIterate, vecDoubleLast, vecDoubleLength, vecDoubleNth, vecDoubleOccurrencesOf, vecDoubleRemove, vecDoubleReplace, vecDoubleReplaceFirst, vecDoubleRest, vecDoubleReverse, vecDoubleSet, vecDoubleSlice, vecDoubleTake, vecDoubleCut, vecDoubleContainsRun, vecDoubleIndexOfRun, vecDoubleOccurrencesOfRun, vecDoubleReplaceRun, vecDoubleReplaceFirstRun, vecDoubleReadItems, vecDoubleReadStack, vecDoubleLT, vecDoubleLTE, vecDoubleGT, vecDoubleGTE, vecDoubleDropLast, vecDoubleTakeLast, vecDoublePeekNth

    // vecDouble comparison
    case vecDoubleEq

    // vecDouble conversion
    case vecDoublePushAll, vecDoubleConstruct

    // vecDouble combinators
    case vecDoubleDeepDup, vecDoubleDup, vecDoubleDupItems, vecDoubleDupTimes, vecDoubleStackIsEmpty, vecDoubleFlush, vecDoublePop, vecDoublePopItems, vecDoubleRot, vecDoubleShove, vecDoubleStackDepth, vecDoubleSwap, vecDoubleYank, vecDoubleYankDup


    // VECINT instructions
    //
    case vecIntButLast, vecIntConcat, vecIntConj, vecIntContains, vecIntDrop, vecIntFirst, vecIntIndexOf, vecIntItemIsEmpty, vecIntIterate, vecIntLast, vecIntLength, vecIntNth, vecIntOccurrencesOf, vecIntRemove, vecIntReplace, vecIntReplaceFirst, vecIntRest, vecIntReverse, vecIntSet, vecIntSlice, vecIntTake, vecIntCut, vecIntContainsRun, vecIntIndexOfRun, vecIntOccurrencesOfRun, vecIntReplaceRun, vecIntReplaceFirstRun, vecIntReadItems, vecIntReadStack, vecIntLT, vecIntLTE, vecIntGT, vecIntGTE, vecIntDropLast, vecIntTakeLast, vecIntPeekNth

    // vecInt comparison
    case vecIntEq

    // vecInt conversion
    case vecIntPushAll, vecIntConstruct

    // vecInt combinators
    case vecIntDeepDup, vecIntDup, vecIntDupItems, vecIntDupTimes, vecIntStackIsEmpty, vecIntFlush, vecIntPop, vecIntPopItems, vecIntRot, vecIntShove, vecIntStackDepth, vecIntSwap, vecIntYank, vecIntYankDup


    // VECSTRING instructions
    //
    case vecStringButLast, vecStringConcat, vecStringConj, vecStringContains, vecStringDrop, vecStringFirst, vecStringIndexOf, vecStringItemIsEmpty, vecStringIterate, vecStringLast, vecStringLength, vecStringNth, vecStringOccurrencesOf, vecStringRemove, vecStringReplace, vecStringReplaceFirst, vecStringRest, vecStringReverse, vecStringSet, vecStringSlice, vecStringTake, vecStringCut, vecStringContainsRun, vecStringIndexOfRun, vecStringOccurrencesOfRun, vecStringReplaceRun, vecStringReplaceFirstRun, vecStringReadItems, vecStringReadStack, vecStringLT, vecStringLTE, vecStringGT, vecStringGTE, vecStringDropLast, vecStringTakeLast, vecStringPeekNth

    // vecString comparison
    case vecStringEq

    // vecString conversion
    case vecStringPushAll, vecStringConstruct

    // vecString combinators
    case vecStringDeepDup, vecStringDup, vecStringDupItems, vecStringDupTimes, vecStringStackIsEmpty, vecStringFlush, vecStringPop, vecStringPopItems, vecStringRot, vecStringShove, vecStringStackDepth, vecStringSwap, vecStringYank, vecStringYankDup





    // Collection reductions
    case vecIntSum, vecDoubleSum, vecIntMax, vecIntMin, vecDoubleMax, vecDoubleMin,
         vecStringMax, vecStringMin, stringMax, stringMin

    // Pattern lookup on the stacks
    case intLookupEqual, intLookupEqualFrom, doubleLookupEqual, doubleLookupEqualFrom, charLookupEqual, charLookupEqualFrom,
         stringLookupEqual, stringLookupEqualFrom, codeLookupEqual, codeLookupEqualFrom, vecBoolLookupEqual, vecBoolLookupEqualFrom,
         vecIntLookupEqual, vecIntLookupEqualFrom, vecDoubleLookupEqual, vecDoubleLookupEqualFrom, vecStringLookupEqual, vecStringLookupEqualFrom,
         intLookupNearest, intLookupNearestFrom, doubleLookupNearest, doubleLookupNearestFrom, charLookupNearest, charLookupNearestFrom,
         stringLookupPrefix, stringLookupPrefixFrom, stringLookupContaining, stringLookupContainingFrom, codeLookupPrefix, codeLookupPrefixFrom,
         codeLookupContaining, codeLookupContainingFrom, vecBoolLookupPrefix, vecBoolLookupPrefixFrom, vecBoolLookupContaining, vecBoolLookupContainingFrom,
         vecIntLookupPrefix, vecIntLookupPrefixFrom, vecIntLookupContaining, vecIntLookupContainingFrom, vecDoubleLookupPrefix, vecDoubleLookupPrefixFrom,
         vecDoubleLookupContaining, vecDoubleLookupContainingFrom, vecStringLookupPrefix, vecStringLookupPrefixFrom, vecStringLookupContaining, vecStringLookupContainingFrom,
         codeLookupShape, codeLookupShapeFrom

    // Lookup within a collection, and IndexOf from a start
    case vecIntFindNearest, vecIntFindNearestFrom, vecDoubleFindNearest, vecDoubleFindNearestFrom,
         stringFindNearest, stringFindNearestFrom, vecStringFindPrefix, vecStringFindPrefixFrom,
         vecStringFindContaining, vecStringFindContainingFrom, codeFindPrefix, codeFindPrefixFrom,
         vecBoolIndexOfFrom, vecIntIndexOfFrom, vecDoubleIndexOfFrom, vecStringIndexOfFrom,
         stringIndexOfFrom, stringIndexOfRunFrom

    // Deletion at a depth, every generated family but .exec's
    case boolDeleteAtDepth, intDeleteAtDepth, doubleDeleteAtDepth, charDeleteAtDepth, stringDeleteAtDepth,
         codeDeleteAtDepth, vecIntDeleteAtDepth, vecBoolDeleteAtDepth, vecDoubleDeleteAtDepth,
         vecStringDeleteAtDepth, iteratorDeleteAtDepth, bindingDeleteAtDepth, functionDeleteAtDepth
    // A conditional with no code blocks (2026-12-19): `x y b .xChoose`, an operation, for every stack but .exec
    case boolChoose, intChoose, doubleChoose, charChoose, stringChoose, codeChoose, vecIntChoose,
         vecBoolChoose, vecDoubleChoose, vecStringChoose, iteratorChoose, bindingChoose, functionChoose

    // The .binding stack: its generated family,
    case bindingDeepDup, bindingDup, bindingDupItems, bindingDupTimes, bindingStackIsEmpty, bindingEq, bindingFlush, bindingPop, bindingPopItems,
         bindingRot, bindingShove, bindingStackDepth, bindingSwap, bindingYank, bindingYankDup
    // the binders,
    case boolRef, intRef, doubleRef, charRef, stringRef, codeRef, vecBoolRef, vecIntRef, vecDoubleRef, vecStringRef
    case boolWith, intWith, doubleWith, charWith, stringWith, codeWith, vecBoolWith, vecIntWith, vecDoubleWith,
         vecStringWith
    case boolRefAs, intRefAs, doubleRefAs, charRefAs, stringRefAs, codeRefAs, vecBoolRefAs, vecIntRefAs, vecDoubleRefAs,
         vecStringRefAs
    case functionRef, functionWith, functionRefAs
    /// Iterators may be bound (2026-12-15): their binders, and `.bindingRun`, the
    /// action beside `.bindingDeref` that takes its key and, for a bound
    /// iterator, runs one pass and binds the advanced iterator in its place.
    case iteratorRef, iteratorWith, iteratorRefAs, bindingRun
    /// An input or a constant by an index from `.int`, clamped (2026-12-15).
    case inputNth, constantNth
    /// Automatically defined functions (2026-12-15): ten slots, called by name or
    /// by an index, stored from their stacks, loaded as data.
    case adf0, adf1, adf2, adf3, adf4, adf5, adf6, adf7, adf8, adf9
    case codeCall, codeLoad, codeStore, functionStore, bindingStore, iteratorStore
    // A store for every stack that holds values, a store that also runs, and a run that keeps (2026-12-21)
    case boolStore, intStore, doubleStore, charStore, stringStore,
         vecBoolStore, vecIntStore, vecDoubleStore, vecStringStore,
         codeStoreDo, codePeekDo
    case bindingRekey, bindingScope, bindingQuote, bindingFromCode, bindingFreshKey, bindingUnpack
    // and the lookups.
    case bindingDeref, bindingDerefFrom, bindingDerefToCode, bindingDerefToCodeFrom, bindingDo, bindingNearestKey,
         bindingFloorKey, bindingCeilingKey, bindingKeyOf, bindingPopKey, bindingKeyDepth, bindingContainsKey,
         bindingOccurrencesOfKey

    // The .function stack: a block's functions,
    case codePushAllFunctions
    // and its generated family.
    case functionDeepDup, functionDup, functionDupItems, functionDupTimes, functionStackIsEmpty, functionEq,
         functionFlush, functionPop, functionPopItems, functionRot, functionShove, functionStackDepth, functionSwap,
         functionYank, functionYankDup

    // Short iterator constructors
    case iteratorOverString, iteratorOverVecBool, iteratorOverVecInt, iteratorOverVecDouble,
         iteratorOverVecString, iteratorOverCodeRoot

    // Map, filter and reduce
    case vecBoolMap, vecIntMap, vecDoubleMap, vecStringMap, vecBoolFilter, vecIntFilter, vecDoubleFilter,
         vecStringFilter, vecBoolReduce, vecIntReduce, vecDoubleReduce, vecStringReduce,
         stringMap, stringFilter, stringReduce
    // Seeded folds (2026-12-19, #76): the running value may be of another type than the elements
    case vecBoolFold, vecIntFold, vecDoubleFold, vecStringFold, stringFold

    // Conversions
    case vecBoolQuote, vecIntQuote, vecDoubleQuote, vecStringQuote, vecFromCode,
         stringReadItems, stringReadStack, stringSplitOn, vecStringJoin

    // Text
    case charUpper, charLower, charIsUpper, charIsLower, stringUpper, stringLower, stringIndexOfRun,
         stringStartsWith, stringEndsWith, stringTrim

    // Numbers
    case intAbs, intNegate, intSign, intPow, doubleAbs, doubleNegate, doubleSign, doublePow,
         doubleSqrt, doubleExp, doubleLog, doubleFloor, doubleCeil, doubleRound

    // Numbers the language names (2026-12-30): each takes nothing and pushes one double
    case doublePi, doubleE, doublePhi

    // The inverse trigonometric and the hyperbolic functions (2026-12-30), the same on every platform
    case doubleAsin, doubleAcos, doubleAtan, doubleAtan2, doubleSinh, doubleCosh, doubleTanh

    // Tests of one number, and of one int against another (2026-12-20)
    case intIsZero, intIsNegative, intIsPositive, intIsMultipleOf,
         doubleIsZero, doubleIsNegative, doubleIsPositive

    // A quotient and its remainder from one division (2026-12-20)
    case intDivMod, doubleDivMod

    // The smaller or the larger of every element and one scalar, or of two vectors' elements (2026-12-20)
    case vecIntMinInt, vecIntMaxInt, vecDoubleMinDouble, vecDoubleMaxDouble,
         vecIntMinPairwise, vecIntMaxPairwise, vecDoubleMinPairwise, vecDoubleMaxPairwise

    // A collection or its fallback (2026-12-20): `a b .xIfEmpty`, for the six collections
    case stringIfEmpty, codeIfEmpty, vecBoolIfEmpty, vecIntIfEmpty, vecDoubleIfEmpty, vecStringIfEmpty

    // Each element repeated (2026-12-20): `v counts .xReplicate` by a vector of counts, `v n .xReplicateInt` by one
    case vecBoolReplicate, vecIntReplicate, vecDoubleReplicate, vecStringReplicate, stringReplicate,
         vecBoolReplicateInt, vecIntReplicateInt, vecDoubleReplicateInt, vecStringReplicateInt, stringReplicateInt

    // How many of each (2026-12-20): of several keys, and of every number from 0 up
    case vecBoolOccurrencesOfAll, vecIntOccurrencesOfAll, vecDoubleOccurrencesOfAll, vecStringOccurrencesOfAll,
         stringOccurrencesOfAll, vecIntTally

    // The set operations, counting repeats (2026-12-20)
    case vecBoolDifferenceBag, vecIntDifferenceBag, vecDoubleDifferenceBag, vecStringDifferenceBag,
         stringDifferenceBag, codeDifferenceBag,
         vecBoolIntersectBag, vecIntIntersectBag, vecDoubleIntersectBag, vecStringIntersectBag,
         stringIntersectBag, codeIntersectBag,
         vecBoolIsSubsetBag, vecIntIsSubsetBag, vecDoubleIsSubsetBag, vecStringIsSubsetBag,
         stringIsSubsetBag, codeIsSubsetBag

    // Tests of a whole collection (2026-12-20): every element the first, no value twice, in ascending order
    case vecBoolAllEqual, vecIntAllEqual, vecDoubleAllEqual, vecStringAllEqual, stringAllEqual,
         vecBoolIsDistinct, vecIntIsDistinct, vecDoubleIsDistinct, vecStringIsDistinct, stringIsDistinct,
         vecBoolIsSorted, vecIntIsSorted, vecDoubleIsSorted, vecStringIsSorted, stringIsSorted

    // Shift, pad and uninterleave (2026-12-20): `v x n .xShift`, `.xPadStart` and `.xPadEnd`, `v .xUninterleave`
    case vecBoolShift, vecIntShift, vecDoubleShift, vecStringShift, stringShift,
         vecBoolPadStart, vecIntPadStart, vecDoublePadStart, vecStringPadStart, stringPadStart,
         vecBoolPadEnd, vecIntPadEnd, vecDoublePadEnd, vecStringPadEnd, stringPadEnd,
         vecBoolUninterleave, vecIntUninterleave, vecDoubleUninterleave, vecStringUninterleave, stringUninterleave

    // Rows read as columns (2026-12-20, #79): `v w .xTranspose`, and its positions, `v w .xIndicesByColumn`
    case vecBoolTranspose, vecIntTranspose, vecDoubleTranspose, vecStringTranspose, stringTranspose,
         vecBoolIndicesByColumn, vecIntIndicesByColumn, vecDoubleIndicesByColumn, vecStringIndicesByColumn,
         stringIndicesByColumn

    // A function on each element and the next (2026-12-20): `v f .xZipAdjacent`, and `v f .xSplitWhere`, which cuts
    case vecBoolZipAdjacent, vecIntZipAdjacent, vecDoubleZipAdjacent, vecStringZipAdjacent, stringZipAdjacent,
         vecBoolSplitWhere, vecIntSplitWhere, vecDoubleSplitWhere, vecStringSplitWhere, stringSplitWhere

    // A function over rows (2026-12-20): `v n f .xReduceChunks` folds each run of n, `a b f .xOuter` takes every pair
    case vecBoolReduceChunks, vecIntReduceChunks, vecDoubleReduceChunks, vecStringReduceChunks, stringReduceChunks,
         vecBoolOuter, vecIntOuter, vecDoubleOuter, vecStringOuter, stringOuter

    // Four more for neighbors and rows (2026-12-20): differences, a split by a mask, a seeded fold of each run,
    // and every pair of two collections of any two types
    case vecIntAdjacentDifferences, vecDoubleAdjacentDifferences,
         vecBoolSplitAt, vecIntSplitAt, vecDoubleSplitAt, vecStringSplitAt, stringSplitAt,
         vecBoolFoldChunks, vecIntFoldChunks, vecDoubleFoldChunks, vecStringFoldChunks, stringFoldChunks,
         functionOuter

    // A code block's root items as a collection (2026-12-21): a function over them, the items of one type as a
    // vector and back, and the items at positions or where a mask is true
    case codeMapRoot, codeMapPoints,
         vecBoolFromCodeItems, vecIntFromCodeItems, vecDoubleFromCodeItems, vecStringFromCodeItems,
         stringFromCodeItems,
         codeFromVecBool, codeFromVecInt, codeFromVecDouble, codeFromVecString, codeFromString,
         codeGatherRoot, codeKeepWhereRoot

    // More for a code block's root items (2026-12-21): the rearranging forms a vector has, and a mask of the
    // items of one type
    case codeRotateRoot, codeInterleaveRoot, codeChunksRoot, codeWindowsRoot,
         codeIsBoolEach, codeIsIntEach, codeIsDoubleEach, codeIsCharEach, codeIsStringEach,
         codeIsVecBoolEach, codeIsVecIntEach, codeIsVecDoubleEach, codeIsVecStringEach,
         codeIsCodeEach, codeIsInstructionEach

    // Geometry on a vector of doubles (2026-12-22)
    case vecDoubleNorm, vecDoubleDistance, vecDoubleCross, vecDoublePerp

    // A collection of n copies of one value, and the next n emissions of an iterator taken or
    // skipped (2026-12-22)
    case vecBoolFill, vecIntFill, vecDoubleFill, vecStringFill, stringFill, iteratorTake, iteratorDrop

    // Floored division (2026-12-22): the quotient rounded down, the remainder with the divisor's sign
    case intFloorQuot, intFloorMod, intFloorDivMod

    // A string of digits as their values and back, and the length of each string (2026-12-22)
    case vecIntFromStringDigits, stringFromVecIntDigits, vecStringLengths

    // The binding stack as a table (2026-12-22): a collection bound under a vector of keys and read back,
    // the keys and their counts, and three for one key
    case vecBoolBindEach, vecIntBindEach, vecDoubleBindEach, vecStringBindEach, stringBindEach, vecBoolFromBindings,
         vecIntFromBindings, vecDoubleFromBindings, vecStringFromBindings, stringFromBindings, vecBoolFromKey,
         vecIntFromKey, vecDoubleFromKey, vecStringFromKey, stringFromKey, bindingKeys, vecIntFromKeyDepths,
         bindingDerefOr, bindingMoveKey, bindingMemo

    // A code block as the body of a map or a filter (2026-12-23)
    case vecBoolMapDo, vecIntMapDo, vecDoubleMapDo, vecStringMapDo, stringMapDo, vecBoolFilterDo, vecIntFilterDo,
         vecDoubleFilterDo, vecStringFilterDo, stringFilterDo

    // At least and at most, every element against one value (2026-12-23)
    case vecIntLTEInt, vecIntGTEInt, vecDoubleLTEDouble, vecDoubleGTEDouble, vecStringLTEString, vecStringGTEString,
         stringLTEChar, stringGTEChar

    // At least and at most between matching elements (2026-12-23)
    case vecIntLTEEach, vecIntGTEEach, vecDoubleLTEEach, vecDoubleGTEEach, vecStringLTEEach, vecStringGTEEach,
         stringLTEEach, stringGTEEach

    // Trivializers, digits in a base, and a key's whole flush (2026-12-23)
    case intGCD, intIsEven, charIsVowel, stringIsVowelEach, vecIntFromIntBase, intFromVecIntBase, vecIntConvolve,
         vecIntCarry, bindingFlushKey

    // Bools read from text and written as chars (2026-12-23)
    case boolFromString, boolFromChar, charFromBool, vecBoolFromVecString, vecBoolFromString, stringFromVecBool

    // A body run on each element, everything it left kept (2026-12-23)
    case vecBoolMapDoVerbose, vecIntMapDoVerbose, vecDoubleMapDoVerbose, vecStringMapDoVerbose, stringMapDoVerbose

    // Set operations on collections
    case vecBoolDistinct, vecIntDistinct, vecDoubleDistinct, vecStringDistinct, stringDistinct, codeDistinct, vecBoolIntersect, vecIntIntersect, vecDoubleIntersect, vecStringIntersect, stringIntersect, codeIntersect,
         vecBoolDifference, vecIntDifference, vecDoubleDifference, vecStringDifference, stringDifference, codeDifference, vecBoolIsSubset, vecIntIsSubset, vecDoubleIsSubset, vecStringIsSubset, stringIsSubset, codeIsSubset






    // Introspection
    case pushStepCount, errorStackDepth, errorMissingArgCount, errorMissingInputCount, errorMissingConstantCount,
         errorPreviousStep

    // Element-wise vector operations (2026-11-12): the second vector is the first
    // below the top with the same length (`Behavior.sameLength`).
    case vecIntAdd, vecIntSubtract, vecIntMultiply, vecIntQuot, vecIntMod,
         vecDoubleAdd, vecDoubleSubtract, vecDoubleMultiply, vecDoubleDivide, vecDoubleMod,
         vecIntDot, vecDoubleDot,
         vecBoolEqEach, vecIntEqEach, vecDoubleEqEach, vecStringEqEach,
         vecIntLTEach, vecIntGTEach, vecDoubleLTEach, vecDoubleGTEach, vecStringLTEach, vecStringGTEach,
         // every element compared with one scalar (2026-12-18)
         vecIntEqInt, vecIntLTInt, vecIntGTInt, vecDoubleEqDouble, vecDoubleLTDouble, vecDoubleGTDouble,
         vecStringEqString, vecStringLTString, vecStringGTString, stringEqChar, stringLTChar, stringGTChar,
         // two strings compared char by char (2026-12-18)
         stringEqEach, stringLTEach, stringGTEach,
         // each char of a string tested for a class (2026-12-18)
         stringIsDigitEach, stringIsLetterEach, stringIsWhitespaceEach, stringIsUpperEach, stringIsLowerEach,
         // a vector of bools as a mask over a collection (2026-12-18)
         vecBoolIndicesOfTrue,
         vecBoolKeepWhere, vecIntKeepWhere, vecDoubleKeepWhere, vecStringKeepWhere, stringKeepWhere,
         vecBoolSelect, vecIntSelect, vecDoubleSelect, vecStringSelect, stringSelect,
         vecBoolSetWhere, vecIntSetWhere, vecDoubleSetWhere, vecStringSetWhere, stringSetWhere,
         // positions as vectors of ints (2026-12-18)
         vecBoolIndices, vecIntIndices, vecDoubleIndices, vecStringIndices, stringIndices,
         vecBoolIndicesOf, vecIntIndicesOf, vecDoubleIndicesOf, vecStringIndicesOf, stringIndicesOf,
         vecBoolGather, vecIntGather, vecDoubleGather, vecStringGather, stringGather,
         vecBoolGrade, vecIntGrade, vecDoubleGrade, vecStringGrade, stringGrade,
         vecBoolRank, vecIntRank, vecDoubleRank, vecStringRank, stringRank,
         vecBoolIndexOfAll, vecIntIndexOfAll, vecDoubleIndexOfAll, vecStringIndexOfAll, stringIndexOfAll,
         vecBoolContainsEach, vecIntContainsEach, vecDoubleContainsEach, vecStringContainsEach, stringContainsEach,
         vecBoolAnd, vecBoolOr, vecBoolNot, vecBoolXor,
         // a scalar instruction of one argument, on every element (2026-12-18)
         vecIntAbs, vecDoubleAbs,
         vecIntNegate, vecIntSign, vecDoubleNegate, vecDoubleSign, vecDoubleSqrt,
         vecDoubleExp, vecDoubleLog, vecDoubleFloor, vecDoubleCeil, vecDoubleRound

    // Broadcast vector operations (2026-11-15): every element with one scalar.
    case vecIntAddInt, vecIntSubtractInt, vecIntMultiplyInt, vecIntQuotInt, vecIntModInt,
         vecDoubleAddDouble, vecDoubleSubtractDouble, vecDoubleMultiplyDouble, vecDoubleDivideDouble,
         vecDoubleModDouble,
         vecBoolAndBool, vecBoolOrBool, vecBoolXorBool

    // Collection operations without functions (2026-11-12)
    case vecBoolSort, vecIntSort, vecDoubleSort, vecStringSort, stringSort,
         vecIntIndexOfMax, vecIntIndexOfMin, vecDoubleIndexOfMax, vecDoubleIndexOfMin,
         vecStringIndexOfMax, vecStringIndexOfMin,
         vecIntProduct, vecDoubleProduct, vecIntMean, vecDoubleMean,
         vecBoolLastIndexOf, vecIntLastIndexOf, vecDoubleLastIndexOf, vecStringLastIndexOf, stringLastIndexOf,
         vecIntRange, vecIntRangeBy,
         vecBoolRotate, vecIntRotate, vecDoubleRotate, vecStringRotate, stringRotate,
         vecBoolInterleave, vecIntInterleave, vecDoubleInterleave, vecStringInterleave, stringInterleave,
         vecBoolRepeat, vecIntRepeat, vecDoubleRepeat, vecStringRepeat, stringRepeat,
         vecBoolFrequencies, vecIntFrequencies, vecDoubleFrequencies, vecStringFrequencies, stringFrequencies,
         vecIntPrefixSums, vecDoublePrefixSums,
         vecDoubleFromVecInt, vecIntFromVecDouble, vecIntFromVecBool, vecIntFromInt, intFromVecInt,
         // every other scalar conversion, applied to each element (2026-12-18)
         vecBoolFromVecInt, vecBoolFromVecDouble, vecIntFromVecString, vecIntFromString,
         vecDoubleFromVecBool, vecDoubleFromVecString, vecDoubleFromString,
         stringFromVecInt, stringFromVecDouble,
         vecStringFromVecBool, vecStringFromVecInt, vecStringFromVecDouble, vecStringFromString,
         vecBoolLT, vecBoolLTE, vecBoolGT, vecBoolGTE, vecBoolMax, vecBoolMin,
         vecBoolChunks, vecIntChunks, vecDoubleChunks, vecStringChunks, stringChunks,
         vecBoolWindows, vecIntWindows, vecDoubleWindows, vecStringWindows, stringWindows,
         // every pair (v[i], v[j]), i < j (2026-12-15)
         vecBoolPairs, vecIntPairs, vecDoublePairs, vecStringPairs,
         // the points of one shortest path of edits from a sequence to another, as an
         // iterator, and one point of it (2026-12-29)
         stringMorph, vecBoolMorph, vecIntMorph, vecDoubleMorph, vecStringMorph,
         stringMorphNth, vecBoolMorphNth, vecIntMorphNth, vecDoubleMorphNth, vecStringMorphNth,
         codeReverseRoot, codeFirstRoot, codeLastRoot, codeTakeRoot, codeDropRoot

    // Collection operations with functions (2026-11-12): each takes the topmost
    // function on `.function` that fits
    case vecBoolZip, vecBoolScan, vecBoolSortBy, vecBoolMinBy, vecBoolMaxBy, vecBoolOccurrencesWhere,
         vecBoolContainsWhere, vecBoolAllWhere, vecBoolIndexOfWhere, vecBoolLastIndexOfWhere, vecBoolFindWhere,
         vecBoolTakeWhile, vecBoolDropWhile, vecBoolPartition, vecIntZip, vecIntScan, vecIntSortBy, vecIntMinBy,
         vecIntMaxBy, vecIntOccurrencesWhere, vecIntContainsWhere, vecIntAllWhere, vecIntIndexOfWhere,
         vecIntLastIndexOfWhere, vecIntFindWhere, vecIntTakeWhile, vecIntDropWhile, vecIntPartition, vecDoubleZip,
         vecDoubleScan, vecDoubleSortBy, vecDoubleMinBy, vecDoubleMaxBy, vecDoubleOccurrencesWhere,
         vecDoubleContainsWhere, vecDoubleAllWhere, vecDoubleIndexOfWhere, vecDoubleLastIndexOfWhere,
         vecDoubleFindWhere, vecDoubleTakeWhile, vecDoubleDropWhile, vecDoublePartition, vecStringZip, vecStringScan,
         vecStringSortBy, vecStringMinBy, vecStringMaxBy, vecStringOccurrencesWhere, vecStringContainsWhere,
         vecStringAllWhere, vecStringIndexOfWhere, vecStringLastIndexOfWhere, vecStringFindWhere, vecStringTakeWhile,
         vecStringDropWhile, vecStringPartition, stringZip, stringScan, stringSortBy, stringMinBy, stringMaxBy,
         stringOccurrencesWhere, stringContainsWhere, stringAllWhere, stringIndexOfWhere, stringLastIndexOfWhere,
         stringFindWhere, stringTakeWhile, stringDropWhile, stringPartition

    // Instructions on functions (2026-11-12)
    case functionApply, functionCompose, functionFill, functionArity, functionIterate, functionIterateUntil
    case functionOrbit, functionUntil
    // Functions that choose (2026-12-19)
    case functionWhen, functionWhenElse
    // Predicates from predicates (2026-12-21)
    case functionNot, functionBoth, functionEither
    // A zip of two collections whose types the function names (2026-12-19)
    case functionZip
    // Functions as loop bodies, and a function's body as a block
    case codeFromFunction, functionDo, functionDoTimes, functionDoCount, functionDoRange, functionWhile, functionIf

}

nonisolated extension InstructionName {
    /// This name's position in `allCases`: its slot in a `BehaviorTable`.
    ///
    /// Read straight from the enum's storage, which for a payload-free enum is the
    /// case's declaration index: `allCases` order, with nothing to maintain when a
    /// case is added. `Stack Ordinal Tests` pins the assumption; `unsafeBitCast`
    /// traps if the enum ever outgrows two bytes. The point is to avoid hashing:
    /// the enum is String-backed and hashes its raw string.
    @inline(__always)
    var ordinal: Int { Int(unsafeBitCast(self, to: UInt16.self)) }
}

/// Which `Behavior` runs for each instruction. Named instructions are an array
/// in `InstructionName.allCases` order, addressed by `ordinal`; the input and
/// constant families keep their listed members (`PushInstruction.allCases`) in
/// arrays by slot, and build a member past those when it is first asked for. It
/// reads like the dictionary it replaced — `behaviors[.intAdd]`,
/// `behaviors[.intAdd] = nil` to disable one — but a lookup is an index, not a
/// String hash.
///
/// Built from `Interpreter.language` once; copies share storage until one is
/// edited, so handing the same table to every interpreter in a batch is free.
nonisolated struct BehaviorTable: Sendable {
    private var named: [Behavior?]
    private var inputs: [Behavior?]
    private var constants: [Behavior?]
    /// Family members past the listed ones that are disabled.
    private var disabledBeyond: Set<PushInstruction> = []

    init(_ language: [PushInstruction: Behavior], disabling disabled: Set<PushInstruction> = []) {
        named = [Behavior?](repeating: nil, count: InstructionName.allCases.count)
        inputs = [Behavior?](repeating: nil, count: PushInstruction.listedInputCount)
        constants = [Behavior?](repeating: nil, count: PushInstruction.listedConstantCount)
        for (instruction, behavior) in language where !disabled.contains(instruction) {
            self[instruction] = behavior
        }
        for instruction in disabled { self[instruction] = nil }
    }

    subscript(instruction: PushInstruction) -> Behavior? {
        @inline(__always) get {
            switch instruction {
            case .named(let name):
                return named[name.ordinal]
            case .input(let slot):
                if slot >= 0, slot < inputs.count { return inputs[slot] }
                guard slot >= 0, !disabledBeyond.contains(instruction) else { return nil }
                return Interpreter.inputBehavior(slot)
            case .constant(let slot):
                if slot >= 0, slot < constants.count { return constants[slot] }
                guard slot >= 0, !disabledBeyond.contains(instruction) else { return nil }
                return Interpreter.constantBehavior(slot)
            }
        }
        set {
            switch instruction {
            case .named(let name):
                named[name.ordinal] = newValue
            case .input(let slot) where slot >= 0 && slot < inputs.count:
                inputs[slot] = newValue
            case .constant(let slot) where slot >= 0 && slot < constants.count:
                constants[slot] = newValue
            default:
                // Past the listed members a family's behavior is always the
                // standard one, so the table only remembers which are disabled.
                if newValue == nil { disabledBeyond.insert(instruction) } else { disabledBeyond.remove(instruction) }
            }
        }
    }
}
