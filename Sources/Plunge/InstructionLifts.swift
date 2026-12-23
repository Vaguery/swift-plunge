//
//  InstructionLifts.swift
//  Plunge
//
//  Which instructions are a scalar instruction applied across a collection.
//

/// **A scalar instruction and one instruction that applies it across a
/// collection**: `.stringFromInt` and `.vecStringFromVecInt`, `.intAdd` and
/// `.vecIntAdd`, `.charIsDigit` and `.stringIsDigitEach`, `.intMax` and
/// `.vecIntMaxPairwise`.
///
/// The lifted instruction gives, for each element, exactly what the scalar
/// gives for that element. That makes a lift a rewrite a search can trust: a map
/// of the scalar over a collection can be replaced by the lifted instruction, and
/// the lifted instruction can be opened out into the scalar and a map.
///
/// ```swift
/// let runner = Runner()
/// runner.lifts(of: .intAdd).map(\.lifted)     // [.vecIntAddInt, .vecIntAdd]
/// runner.lift(giving: .vecStringFromVecInt)?.scalar    // .stringFromInt
/// ```
///
/// A lift may also run the other way across its arguments
/// (``Kind-swift.enum/withCollection``): `.vecIntIndexOf` looks one value up in
/// a collection, and `.vecIntIndexOfAll` looks up every element of a second
/// collection in it.
///
/// A lifted instruction refuses where its scalar would, naming the element's
/// index, so the two agree on what they refuse as well as on what they give.
/// The one difference is in what a vector may hold that a scalar may not: a
/// vector of doubles can hold a NaN, which the comparisons count as one value
/// above every number, and no instruction leaves a NaN on `.double`.
public nonisolated struct InstructionLift: Hashable, Sendable {

    /// How a lifted instruction takes its scalar across a collection.
    public enum Kind: String, Sendable, CaseIterable {
        /// A scalar instruction of one argument, applied to every element:
        /// `.stringFromInt` as `.vecStringFromVecInt`.
        case each
        /// A scalar instruction of two arguments, applied to every element and
        /// one scalar, the scalar second: `.intAdd` as `.vecIntAddInt`.
        case withScalar
        /// A scalar instruction of two arguments, applied to the matching
        /// elements of two collections of one length: `.intAdd` as `.vecIntAdd`.
        case pairwise
        /// An instruction of one collection and one scalar, applied to that
        /// collection and every element of a second collection, the fixed
        /// collection first: `.vecIntIndexOf` as `.vecIntIndexOfAll`. The mirror
        /// of ``withScalar``, where the scalar is fixed and the collection's
        /// elements vary.
        case withCollection
    }

    /// The scalar instruction.
    public let scalar: PushInstruction
    /// The instruction that applies it across a collection.
    public let lifted: PushInstruction
    /// How the lifted instruction takes its arguments.
    public let kind: Kind
}


nonisolated extension Interpreter {

    /// **The collection each scalar type's values are the elements of**: a
    /// `vecInt` for an int, a `string` for a char. Read off the item types, so it
    /// cannot disagree with them.
    static let collectionOfScalar: [PushStack: PushStack] = [
        VecBoolItem.Scalar.pushStack: VecBoolItem.pushStack,
        VecIntItem.Scalar.pushStack: VecIntItem.pushStack,
        VecDoubleItem.Scalar.pushStack: VecDoubleItem.pushStack,
        VecStringItem.Scalar.pushStack: VecStringItem.pushStack,
        StringItem.ElementItem.pushStack: StringItem.pushStack
    ]

    /// Every lift in the language, in a fixed order: by kind, then as listed.
    ///
    /// The lists are written out, since nothing in a Behavior's declaration says
    /// that one instruction is another applied element by element. `Instruction
    /// Lift Tests` holds every entry to that, by running both, and checks that
    /// each lifted instruction goes between the collections of its scalar's
    /// stacks.
    static let lifts: [InstructionLift] =
        eachLifts.map { InstructionLift(scalar: $0, lifted: $1, kind: .each) }
        + withScalarLifts.map { InstructionLift(scalar: $0, lifted: $1, kind: .withScalar) }
        + pairwiseLifts.map { InstructionLift(scalar: $0, lifted: $1, kind: .pairwise) }
        + withCollectionLifts.map { InstructionLift(scalar: $0, lifted: $1, kind: .withCollection) }

    private static let eachLifts: [(PushInstruction, PushInstruction)] = [
        // the sixteen conversions between scalar types, and the three with a
        // bool and text in them (2026-12-23)
        (.boolFromString, .vecBoolFromVecString), (.boolFromChar, .vecBoolFromString),
        (.charFromBool, .stringFromVecBool),
        (.boolFromInt, .vecBoolFromVecInt), (.boolFromDouble, .vecBoolFromVecDouble),
        (.intFromBool, .vecIntFromVecBool), (.intFromDouble, .vecIntFromVecDouble),
        (.intFromString, .vecIntFromVecString), (.intFromChar, .vecIntFromString),
        (.doubleFromBool, .vecDoubleFromVecBool), (.doubleFromInt, .vecDoubleFromVecInt),
        (.doubleFromString, .vecDoubleFromVecString), (.doubleFromChar, .vecDoubleFromString),
        (.charFromInt, .stringFromVecInt), (.charFromDouble, .stringFromVecDouble),
        (.stringFromBool, .vecStringFromVecBool), (.stringFromInt, .vecStringFromVecInt),
        (.stringFromDouble, .vecStringFromVecDouble), (.stringFromChar, .vecStringFromString),
        // the tests of one char
        (.charIsDigit, .stringIsDigitEach), (.charIsVowel, .stringIsVowelEach), (.charIsLetter, .stringIsLetterEach),
        (.charIsWhitespace, .stringIsWhitespaceEach), (.charIsUpper, .stringIsUpperEach),
        (.charIsLower, .stringIsLowerEach),
        // logic
        (.boolNot, .vecBoolNot),
        // the instructions of one int or one double that give another
        (.intAbs, .vecIntAbs), (.intNegate, .vecIntNegate), (.intSign, .vecIntSign),
        (.doubleAbs, .vecDoubleAbs), (.doubleNegate, .vecDoubleNegate), (.doubleSign, .vecDoubleSign),
        (.doubleSqrt, .vecDoubleSqrt), (.doubleExp, .vecDoubleExp), (.doubleLog, .vecDoubleLog),
        (.doubleFloor, .vecDoubleFloor), (.doubleCeil, .vecDoubleCeil), (.doubleRound, .vecDoubleRound)
    ]

    private static let withScalarLifts: [(PushInstruction, PushInstruction)] = [
        (.intAdd, .vecIntAddInt), (.intSubtract, .vecIntSubtractInt), (.intMultiply, .vecIntMultiplyInt),
        (.intQuot, .vecIntQuotInt), (.intMod, .vecIntModInt),
        (.intMin, .vecIntMinInt), (.intMax, .vecIntMaxInt),
        (.doubleMin, .vecDoubleMinDouble), (.doubleMax, .vecDoubleMaxDouble),
        (.doubleAdd, .vecDoubleAddDouble), (.doubleSubtract, .vecDoubleSubtractDouble),
        (.doubleMultiply, .vecDoubleMultiplyDouble), (.doubleDivide, .vecDoubleDivideDouble),
        (.doubleMod, .vecDoubleModDouble),
        (.boolAnd, .vecBoolAndBool), (.boolOr, .vecBoolOrBool), (.boolXor, .vecBoolXorBool),
        (.intEq, .vecIntEqInt), (.intLT, .vecIntLTInt), (.intGT, .vecIntGTInt),
        (.doubleEq, .vecDoubleEqDouble), (.doubleLT, .vecDoubleLTDouble), (.doubleGT, .vecDoubleGTDouble),
        (.stringEq, .vecStringEqString), (.stringLT, .vecStringLTString), (.stringGT, .vecStringGTString),
        (.charEq, .stringEqChar), (.charLT, .stringLTChar), (.charGT, .stringGTChar),
        (.intLTE, .vecIntLTEInt), (.intGTE, .vecIntGTEInt),
        (.doubleLTE, .vecDoubleLTEDouble), (.doubleGTE, .vecDoubleGTEDouble),
        (.stringLTE, .vecStringLTEString), (.stringGTE, .vecStringGTEString),
        (.charLTE, .stringLTEChar), (.charGTE, .stringGTEChar)
    ]

    private static let pairwiseLifts: [(PushInstruction, PushInstruction)] = [
        (.intAdd, .vecIntAdd), (.intSubtract, .vecIntSubtract), (.intMultiply, .vecIntMultiply),
        (.intQuot, .vecIntQuot), (.intMod, .vecIntMod),
        (.intMin, .vecIntMinPairwise), (.intMax, .vecIntMaxPairwise),
        (.doubleMin, .vecDoubleMinPairwise), (.doubleMax, .vecDoubleMaxPairwise),
        (.doubleAdd, .vecDoubleAdd), (.doubleSubtract, .vecDoubleSubtract),
        (.doubleMultiply, .vecDoubleMultiply), (.doubleDivide, .vecDoubleDivide), (.doubleMod, .vecDoubleMod),
        (.boolAnd, .vecBoolAnd), (.boolOr, .vecBoolOr), (.boolXor, .vecBoolXor),
        (.boolEq, .vecBoolEqEach),
        (.intEq, .vecIntEqEach), (.intLT, .vecIntLTEach), (.intGT, .vecIntGTEach),
        (.doubleEq, .vecDoubleEqEach), (.doubleLT, .vecDoubleLTEach), (.doubleGT, .vecDoubleGTEach),
        (.stringEq, .vecStringEqEach), (.stringLT, .vecStringLTEach), (.stringGT, .vecStringGTEach),
        (.charEq, .stringEqEach), (.charLT, .stringLTEach), (.charGT, .stringGTEach),
        (.intLTE, .vecIntLTEEach), (.intGTE, .vecIntGTEEach),
        (.doubleLTE, .vecDoubleLTEEach), (.doubleGTE, .vecDoubleGTEEach),
        (.stringLTE, .vecStringLTEEach), (.stringGTE, .vecStringGTEEach),
        (.charLTE, .stringLTEEach), (.charGTE, .stringGTEEach)
    ]

    /// Lookups in one collection, for every element of another (2026-12-18),
    /// and counts in one, of every element of another (2026-12-20).
    ///
    /// `Gather` is listed under `PeekNth`, which leaves its collection, since
    /// that is the instruction a loop over positions can apply again and
    /// again. `Nth` gives the same element and takes the collection with it.
    /// Gather itself takes the collection and leaves the positions.
    private static let withCollectionLifts: [(PushInstruction, PushInstruction)] = [
        (.vecBoolIndexOf, .vecBoolIndexOfAll), (.vecIntIndexOf, .vecIntIndexOfAll),
        (.vecDoubleIndexOf, .vecDoubleIndexOfAll), (.vecStringIndexOf, .vecStringIndexOfAll),
        (.stringIndexOf, .stringIndexOfAll),
        (.vecBoolContains, .vecBoolContainsEach), (.vecIntContains, .vecIntContainsEach),
        (.vecDoubleContains, .vecDoubleContainsEach), (.vecStringContains, .vecStringContainsEach),
        (.stringContains, .stringContainsEach),
        (.vecBoolOccurrencesOf, .vecBoolOccurrencesOfAll), (.vecIntOccurrencesOf, .vecIntOccurrencesOfAll),
        (.vecDoubleOccurrencesOf, .vecDoubleOccurrencesOfAll),
        (.vecStringOccurrencesOf, .vecStringOccurrencesOfAll),
        (.stringOccurrencesOf, .stringOccurrencesOfAll),
        (.vecBoolPeekNth, .vecBoolGather), (.vecIntPeekNth, .vecIntGather),
        (.vecDoublePeekNth, .vecDoubleGather), (.vecStringPeekNth, .vecStringGather),
        (.stringPeekNth, .stringGather)
    ]

    /// The lifts by their scalar, each list in the table's order.
    static let liftsByScalar: [PushInstruction: [InstructionLift]] = Dictionary(grouping: lifts, by: \.scalar)

    /// Each lifted instruction's lift. A lifted instruction has one scalar.
    static let liftByLifted: [PushInstruction: InstructionLift] =
        Dictionary(lifts.map { ($0.lifted, $0) }, uniquingKeysWith: { first, _ in first })
}
