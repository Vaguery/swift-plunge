//
//  Elementwise Behaviors.swift
//  Plunge
//
//  Element-wise operations on two vectors (2026-11-12): arithmetic, the dot
//  product, comparisons and logic, element by element. And their broadcast
//  twins (2026-11-15): every element of one vector with one scalar, so that a
//  vector can be scaled, shifted or masked without a vector of constants as long
//  as itself.
//
//  **The pair is found by the sieve.** Written `a b .vecIntAdd`, `b` is the top
//  vector and `a` is the first vector below it **with the same length**
//  (`Behavior.sameLength`, the user's ruling): a shorter or longer vector in
//  between is passed over and left. None of that length is a miss (`notFound`),
//  which still takes `b` (the arithmetic and logic, which consume) or leaves it
//  (the dot product and comparisons, which read). A lone vector is a missing
//  argument. A crux writes the pair adjacent, `a b .vecIntAdd`, where a replay's
//  sieve finds `a` first.
//
//  Arithmetic refuses as its scalar instruction does (overflow, division by
//  zero, a double that is not finite), naming the index; it shares the scalar's
//  code (`IntArithmetic`, `DoubleArithmetic`). Comparisons follow the vector
//  rules (`VectorItem.key`): every NaN is one value, above every number. Their
//  names end in `Each`, since `vecIntLT` and its kin compare whole vectors.
//

nonisolated extension Interpreter {

    /// `a b .label`: the vector of `a[i] op b[i]`.
    static func elementwise<V: VectorItem>(
        _ label: PushInstruction, _ type: V.Type, _ verb: String, refuses: String,
        _ op: @escaping @Sendable (V.Element, V.Element, PushInstruction) throws(Refusal) -> V.Element
    ) -> Behavior {
        Behavior.operation(label, takes: V.self, V.self, gives: V.self,
                           pairedBy: Behavior.sameLength) { a, b throws(Refusal) in
            var result: [V.Element] = []
            result.reserveCapacity(a.count)
            for index in a.indices {
                do throws(Refusal) {
                    result.append(try op(a[index], b[index], label))
                } catch {
                    throw Refusal("at index \(index): \(error.message)", kind: error.kind)
                }
            }
            return result
        }
        .described("\(verb) element by element: `a b .\(label)` gives a[i] and b[i] combined, where b is the top "
                   + "\(V.pushStack.noun) and a the first one below it of the same length (a miss if there is "
                   + "none); refuses \(refuses), naming the index.")
    }

    /// `a b .label`: the vector of whether `a[i]` and `b[i]` stand in `relation`,
    /// read and left.
    static func elementwiseComparison<V: VectorItem>(
        _ label: PushInstruction, _ type: V.Type, _ relation: String,
        _ holds: @escaping @Sendable (V.Key, V.Key) -> Bool
    ) -> Behavior {
        Behavior.operation(label, reads: V.self, V.self, gives: VecBoolItem.self,
                           pairedBy: Behavior.sameLength) { a, b in
            zip(a, b).map { holds(V.key($0), V.key($1)) }
        }
        .described("Pushes whether each element of a is \(relation) the matching element of b: `a b .\(label)`, "
                   + "where b is the top \(V.pushStack.noun) and a the first one below it of the same length (a "
                   + "miss if there is none); leaves both.")
    }

    // MARK: - Arithmetic

    static let vecIntAdd_Behavior = elementwise(.vecIntAdd, VecIntItem.self, "Adds", refuses: "on overflow",
                                                IntArithmetic.add)
    static let vecIntSubtract_Behavior = elementwise(.vecIntSubtract, VecIntItem.self, "Subtracts (a − b)",
                                                     refuses: "on overflow", IntArithmetic.subtract)
    static let vecIntMultiply_Behavior = elementwise(.vecIntMultiply, VecIntItem.self, "Multiplies",
                                                     refuses: "on overflow", IntArithmetic.multiply)
    static let vecIntQuot_Behavior = elementwise(.vecIntQuot, VecIntItem.self, "Divides (a ÷ b, toward zero)",
                                                 refuses: "a zero divisor or overflow", IntArithmetic.quot)
    static let vecIntMod_Behavior = elementwise(.vecIntMod, VecIntItem.self, "Takes remainders (a mod b)",
                                                refuses: "a zero divisor or overflow", IntArithmetic.mod)

    static let vecDoubleAdd_Behavior = elementwise(.vecDoubleAdd, VecDoubleItem.self, "Adds",
                                                   refuses: "a result that is not finite", DoubleArithmetic.add)
    static let vecDoubleSubtract_Behavior = elementwise(.vecDoubleSubtract, VecDoubleItem.self, "Subtracts (a − b)",
                                                        refuses: "a result that is not finite",
                                                        DoubleArithmetic.subtract)
    static let vecDoubleMultiply_Behavior = elementwise(.vecDoubleMultiply, VecDoubleItem.self, "Multiplies",
                                                        refuses: "a result that is not finite",
                                                        DoubleArithmetic.multiply)
    static let vecDoubleDivide_Behavior = elementwise(.vecDoubleDivide, VecDoubleItem.self, "Divides (a ÷ b)",
                                                      refuses: "a result that is not finite",
                                                      DoubleArithmetic.divide)
    static let vecDoubleMod_Behavior = elementwise(.vecDoubleMod, VecDoubleItem.self, "Takes remainders (a mod b)",
                                                   refuses: "a result that is not finite", DoubleArithmetic.mod)

    // MARK: - Dot products

    static let vecIntDot_Behavior =
        Behavior.operation(.vecIntDot, reads: VecIntItem.self, VecIntItem.self, gives: IntItem.self,
                           pairedBy: Behavior.sameLength) { a, b throws(Refusal) in
            var sum = 0
            for index in a.indices {
                sum = try IntArithmetic.add(sum, IntArithmetic.multiply(a[index], b[index], .vecIntDot), .vecIntDot)
            }
            return sum
        }
        .described("Pushes the dot product of two vectors of ints, the sum of a[i] × b[i]: `a b .vecIntDot`, where b "
                   + "is the top vector and a the first one below it of the same length (a miss if there is none); "
                   + "leaves both; empty vectors give 0; refuses on overflow.")

    static let vecDoubleDot_Behavior =
        Behavior.operation(.vecDoubleDot, reads: VecDoubleItem.self, VecDoubleItem.self, gives: DoubleItem.self,
                           pairedBy: Behavior.sameLength) { a, b throws(Refusal) in
            var sum = 0.0
            for index in a.indices { sum += a[index] * b[index] }
            return try DoubleArithmetic.finite(sum, .vecDoubleDot, "a dot product of \(a.count) terms")
        }
        .described("Pushes the dot product of two vectors of doubles, the sum of a[i] × b[i]: `a b .vecDoubleDot`, "
                   + "where b is the top vector and a the first one below it of the same length (a miss if there is "
                   + "none); leaves both; empty vectors give 0; refuses a result that is not finite.")

    // MARK: - Comparisons

    static let vecBoolEqEach_Behavior = elementwiseComparison(.vecBoolEqEach, VecBoolItem.self, "equal to") { $0 == $1 }
    static let vecIntEqEach_Behavior = elementwiseComparison(.vecIntEqEach, VecIntItem.self, "equal to") { $0 == $1 }
    static let vecDoubleEqEach_Behavior =
        elementwiseComparison(.vecDoubleEqEach, VecDoubleItem.self, "equal to") { $0 == $1 }
    static let vecStringEqEach_Behavior =
        elementwiseComparison(.vecStringEqEach, VecStringItem.self, "equal to") { $0 == $1 }
    static let vecIntLTEach_Behavior = elementwiseComparison(.vecIntLTEach, VecIntItem.self, "less than") { $0 < $1 }
    static let vecIntGTEach_Behavior = elementwiseComparison(.vecIntGTEach, VecIntItem.self, "greater than") { $0 > $1 }
    static let vecDoubleLTEach_Behavior =
        elementwiseComparison(.vecDoubleLTEach, VecDoubleItem.self, "less than") { $0 < $1 }
    static let vecDoubleGTEach_Behavior = elementwiseComparison(.vecDoubleGTEach, VecDoubleItem.self,
                                                                "greater than") { $0 > $1 }
    static let vecStringLTEach_Behavior = elementwiseComparison(.vecStringLTEach, VecStringItem.self,
                                                                "less than") { $0 < $1 }
    static let vecStringGTEach_Behavior = elementwiseComparison(.vecStringGTEach, VecStringItem.self,
                                                                "greater than") { $0 > $1 }

    // MARK: - Logic

    static let vecBoolAnd_Behavior =
        Behavior.operation(.vecBoolAnd, takes: VecBoolItem.self, VecBoolItem.self, gives: VecBoolItem.self,
                           pairedBy: Behavior.sameLength) { a, b in zip(a, b).map { $0 && $1 } }
        .described("Ands element by element: `a b .vecBoolAnd` gives a[i] ∧ b[i], where b is the top vector and a "
                   + "the first one below it of the same length (a miss if there is none).")

    static let vecBoolOr_Behavior =
        Behavior.operation(.vecBoolOr, takes: VecBoolItem.self, VecBoolItem.self, gives: VecBoolItem.self,
                           pairedBy: Behavior.sameLength) { a, b in zip(a, b).map { $0 || $1 } }
        .described("Ors element by element: `a b .vecBoolOr` gives a[i] ∨ b[i], where b is the top vector and a "
                   + "the first one below it of the same length (a miss if there is none).")

    static let vecBoolNot_Behavior =
        Behavior.operation(.vecBoolNot, takes: VecBoolItem.self, gives: VecBoolItem.self) { a in a.map { !$0 } }
        .described("Negates every element of a vector of bools.")

    static let vecBoolXor_Behavior =
        Behavior.operation(.vecBoolXor, takes: VecBoolItem.self, VecBoolItem.self, gives: VecBoolItem.self,
                           pairedBy: Behavior.sameLength) { a, b in zip(a, b).map { $0 != $1 } }
        .described("Exclusive-ors element by element: `a b .vecBoolXor` gives a[i] ⊕ b[i], where b is the top vector "
                   + "and a the first one below it of the same length (a miss if there is none).")

    // MARK: - Broadcast

    /// `v k .label`: the vector of `v[i] op k`, for the top vector and the top
    /// scalar of its element type.
    static func broadcast<V: VectorItem>(
        _ label: PushInstruction, _ type: V.Type, _ wording: (verb: String, formula: String), refuses: String,
        _ op: @escaping @Sendable (V.Element, V.Element, PushInstruction) throws(Refusal) -> V.Element
    ) -> Behavior {
        let (verb, formula) = wording
        return Behavior.operation(label, takes: V.self, V.Scalar.self, gives: V.self) { v, k throws(Refusal) in
            var result: [V.Element] = []
            result.reserveCapacity(v.count)
            for index in v.indices {
                do throws(Refusal) {
                    result.append(try op(v[index], k, label))
                } catch {
                    throw Refusal("at index \(index): \(error.message)", kind: error.kind)
                }
            }
            return result
        }
        .described("\(verb) every element and one \(V.Scalar.pushStack.noun): `v k .\(label)` gives \(formula) for "
                   + "each element, where v is the top \(V.pushStack.noun) and k the top \(V.Scalar.pushStack.noun); "
                   + "refuses \(refuses), naming the index.")
    }

    /// `v k .label` for vectors of bools: the vector of `v[i] op k`.
    static func broadcastLogic(_ label: PushInstruction, _ verb: String, formula: String,
                               _ op: @escaping @Sendable (Bool, Bool) -> Bool) -> Behavior {
        Behavior.operation(label, takes: VecBoolItem.self, BoolItem.self, gives: VecBoolItem.self) { v, k in
            v.map { op($0, k) }
        }
        .described("\(verb) every element with one bool: `v k .\(label)` gives \(formula) for each element, where v "
                   + "is the top vector of bools and k the top bool.")
    }

    static let vecIntAddInt_Behavior = broadcast(.vecIntAddInt, VecIntItem.self, ("Adds", "v[i] + k"),
                                                 refuses: "on overflow", IntArithmetic.add)
    static let vecIntSubtractInt_Behavior = broadcast(.vecIntSubtractInt, VecIntItem.self, ("Subtracts",
                                                      "v[i] − k"), refuses: "on overflow",
                                                      IntArithmetic.subtract)
    static let vecIntMultiplyInt_Behavior = broadcast(.vecIntMultiplyInt, VecIntItem.self, ("Multiplies",
                                                      "v[i] × k"), refuses: "on overflow",
                                                      IntArithmetic.multiply)
    static let vecIntQuotInt_Behavior = broadcast(.vecIntQuotInt, VecIntItem.self, ("Divides (toward zero)",
                                                  "v[i] ÷ k"), refuses: "a zero divisor or overflow",
                                                  IntArithmetic.quot)
    static let vecIntModInt_Behavior = broadcast(.vecIntModInt, VecIntItem.self, ("Takes remainders of",
                                                 "v[i] mod k"), refuses: "a zero divisor or overflow",
                                                 IntArithmetic.mod)

    static let vecDoubleAddDouble_Behavior = broadcast(.vecDoubleAddDouble, VecDoubleItem.self, ("Adds",
                                                       "v[i] + k"), refuses: "a result that is not finite",
                                                       DoubleArithmetic.add)
    static let vecDoubleSubtractDouble_Behavior = broadcast(.vecDoubleSubtractDouble, VecDoubleItem.self,
                                                            ("Subtracts", "v[i] − k"),
                                                            refuses: "a result that is not finite",
                                                            DoubleArithmetic.subtract)
    static let vecDoubleMultiplyDouble_Behavior = broadcast(.vecDoubleMultiplyDouble, VecDoubleItem.self,
                                                            ("Multiplies", "v[i] × k"),
                                                            refuses: "a result that is not finite",
                                                            DoubleArithmetic.multiply)
    static let vecDoubleDivideDouble_Behavior = broadcast(.vecDoubleDivideDouble, VecDoubleItem.self, ("Divides",
                                                          "v[i] ÷ k"), refuses: "a result that is not finite",
                                                          DoubleArithmetic.divide)
    static let vecDoubleModDouble_Behavior = broadcast(.vecDoubleModDouble, VecDoubleItem.self,
                                                       ("Takes remainders of", "v[i] mod k"),
                                                       refuses: "a result that is not finite", DoubleArithmetic.mod)

    static let vecBoolAndBool_Behavior = broadcastLogic(.vecBoolAndBool, "Ands", formula: "v[i] ∧ k") { $0 && $1 }
    static let vecBoolOrBool_Behavior = broadcastLogic(.vecBoolOrBool, "Ors", formula: "v[i] ∨ k") { $0 || $1 }
    static let vecBoolXorBool_Behavior = broadcastLogic(.vecBoolXorBool, "Exclusive-ors",
                                                        formula: "v[i] ⊕ k") { $0 != $1 }

    // MARK: - Broadcast comparisons
    //
    // Every element compared with one scalar (2026-12-18): the comparisons the
    // broadcast twins left out, so that a vector of bools can be made against one
    // value and not only against another vector. They read and leave both
    // arguments, as the `Each` comparisons do, and compare as those do
    // (`VectorItem.key`). A string is compared with a char, in Unicode order.
    //
    // The same three relations as `Each`: `.vecBoolNot` gives the other three.

    /// `v k .label`: the vector of whether `v[i]` stands in `relation` to `k`,
    /// both read and left.
    static func broadcastComparison<V: VectorItem>(
        _ label: PushInstruction, _ type: V.Type, _ relation: (words: String, formula: String),
        _ holds: @escaping @Sendable (V.Key, V.Key) -> Bool
    ) -> Behavior {
        Behavior.operation(label, reads: V.self, V.Scalar.self, gives: VecBoolItem.self) { v, k in
            let key = V.key(k)
            return v.map { holds(V.key($0), key) }
        }
        .described("Pushes whether each element is \(relation.words) one \(V.Scalar.pushStack.noun): `v k .\(label)` "
                   + "gives \(relation.formula) for each element, where v is the top \(V.pushStack.noun) and k the "
                   + "top \(V.Scalar.pushStack.noun); leaves both.")
    }

    /// `s c .label`: the vector of whether each char of `s` stands in `relation`
    /// to `c`, both read and left.
    static func charComparison(
        _ label: PushInstruction, _ relation: (words: String, formula: String),
        _ holds: @escaping @Sendable (Character, Character) -> Bool
    ) -> Behavior {
        Behavior.operation(label, reads: StringItem.self, CharItem.self, gives: VecBoolItem.self) { s, c in
            s.map { holds($0, c) }
        }
        .described("Pushes whether each char of a string is \(relation.words) one char: `s c .\(label)` gives "
                   + "\(relation.formula) for each char, in Unicode order; leaves both.")
    }

    static let equalTo = (words: "equal to", formula: "v[i] = k")
    static let lessThan = (words: "less than", formula: "v[i] < k")
    static let greaterThan = (words: "greater than", formula: "v[i] > k")

    static let vecIntEqInt_Behavior = broadcastComparison(.vecIntEqInt, VecIntItem.self, equalTo) { $0 == $1 }
    static let vecIntLTInt_Behavior = broadcastComparison(.vecIntLTInt, VecIntItem.self, lessThan) { $0 < $1 }
    static let vecIntGTInt_Behavior = broadcastComparison(.vecIntGTInt, VecIntItem.self, greaterThan) { $0 > $1 }
    static let vecDoubleEqDouble_Behavior =
        broadcastComparison(.vecDoubleEqDouble, VecDoubleItem.self, equalTo) { $0 == $1 }
    static let vecDoubleLTDouble_Behavior =
        broadcastComparison(.vecDoubleLTDouble, VecDoubleItem.self, lessThan) { $0 < $1 }
    static let vecDoubleGTDouble_Behavior =
        broadcastComparison(.vecDoubleGTDouble, VecDoubleItem.self, greaterThan) { $0 > $1 }
    static let vecStringEqString_Behavior =
        broadcastComparison(.vecStringEqString, VecStringItem.self, equalTo) { $0 == $1 }
    static let vecStringLTString_Behavior =
        broadcastComparison(.vecStringLTString, VecStringItem.self, lessThan) { $0 < $1 }
    static let vecStringGTString_Behavior =
        broadcastComparison(.vecStringGTString, VecStringItem.self, greaterThan) { $0 > $1 }
    static let stringEqChar_Behavior = charComparison(.stringEqChar, equalTo) { $0 == $1 }
    static let stringLTChar_Behavior = charComparison(.stringLTChar, lessThan) { $0 < $1 }
    static let stringGTChar_Behavior = charComparison(.stringGTChar, greaterThan) { $0 > $1 }

    // MARK: - Two strings, char by char
    //
    // The `Each` comparisons for strings (2026-12-18), which only the vectors
    // had. They pair as every `Each` does, and as `.stringZip` already pairs
    // strings: the top string and the first one below it of the same length, a
    // miss if there is none.
    //
    // **Considered and set aside (the maintainer, 2026-12-18): what to do when
    // the lengths differ.** Strings of one length are rarer than vectors of one
    // length, so these will miss more often. Three other rules were surveyed for
    // the whole family. Working to the longer needs a stand-in for the missing
    // elements, and no one stand-in serves every operation: the identity and
    // zero disagree for multiplication and `and`, and neither works for
    // division, the remainder or a zip. Truncating to the shorter is defined for
    // all of them but drops data silently, and turns a recorded miss into a
    // plausible value, which matters most for linear algebra, where a mismatch
    // means the computation is wrong. So equal lengths stand. If the rule is
    // ever loosened, the candidate is a fail-over: pair by equal length when a
    // partner exists, and only on a miss take the next one down, truncated to
    // the shorter. It needs no stand-in and would apply to every operation
    // alike. How often these instructions miss has not been measured.

    /// `a b .label`: the vector of whether `a`'s char and `b`'s at each position
    /// stand in `relation`, both read and left.
    static func stringComparison(
        _ label: PushInstruction, _ relation: String,
        _ holds: @escaping @Sendable (Character, Character) -> Bool
    ) -> Behavior {
        Behavior.operation(label, reads: StringItem.self, StringItem.self, gives: VecBoolItem.self,
                           pairedBy: Behavior.sameLength) { a, b in
            zip(a, b).map { holds($0, $1) }
        }
        .described("Pushes whether each char of a is \(relation) the matching char of b: `a b .\(label)`, where b "
                   + "is the top string and a the first one below it of the same length (a miss if there is "
                   + "none); leaves both.")
    }

    static let stringEqEach_Behavior = stringComparison(.stringEqEach, "equal to") { $0 == $1 }
    static let stringLTEach_Behavior = stringComparison(.stringLTEach, "less than, in Unicode order,") { $0 < $1 }
    static let stringGTEach_Behavior =
        stringComparison(.stringGTEach, "greater than, in Unicode order,") { $0 > $1 }

    // MARK: - The family

    static let elementwiseBehaviors: [PushInstruction: Behavior] = [
        .stringEqEach: stringEqEach_Behavior, .stringLTEach: stringLTEach_Behavior,
        .stringGTEach: stringGTEach_Behavior,
        .vecIntEqInt: vecIntEqInt_Behavior, .vecIntLTInt: vecIntLTInt_Behavior, .vecIntGTInt: vecIntGTInt_Behavior,
        .vecDoubleEqDouble: vecDoubleEqDouble_Behavior, .vecDoubleLTDouble: vecDoubleLTDouble_Behavior,
        .vecDoubleGTDouble: vecDoubleGTDouble_Behavior,
        .vecStringEqString: vecStringEqString_Behavior, .vecStringLTString: vecStringLTString_Behavior,
        .vecStringGTString: vecStringGTString_Behavior,
        .stringEqChar: stringEqChar_Behavior, .stringLTChar: stringLTChar_Behavior,
        .stringGTChar: stringGTChar_Behavior,
        .vecIntAdd: vecIntAdd_Behavior,
        .vecIntSubtract: vecIntSubtract_Behavior,
        .vecIntMultiply: vecIntMultiply_Behavior,
        .vecIntQuot: vecIntQuot_Behavior,
        .vecIntMod: vecIntMod_Behavior,
        .vecDoubleAdd: vecDoubleAdd_Behavior,
        .vecDoubleSubtract: vecDoubleSubtract_Behavior,
        .vecDoubleMultiply: vecDoubleMultiply_Behavior,
        .vecDoubleDivide: vecDoubleDivide_Behavior,
        .vecDoubleMod: vecDoubleMod_Behavior,
        .vecIntDot: vecIntDot_Behavior,
        .vecDoubleDot: vecDoubleDot_Behavior,
        .vecBoolEqEach: vecBoolEqEach_Behavior,
        .vecIntEqEach: vecIntEqEach_Behavior,
        .vecDoubleEqEach: vecDoubleEqEach_Behavior,
        .vecStringEqEach: vecStringEqEach_Behavior,
        .vecIntLTEach: vecIntLTEach_Behavior,
        .vecIntGTEach: vecIntGTEach_Behavior,
        .vecDoubleLTEach: vecDoubleLTEach_Behavior,
        .vecDoubleGTEach: vecDoubleGTEach_Behavior,
        .vecStringLTEach: vecStringLTEach_Behavior,
        .vecStringGTEach: vecStringGTEach_Behavior,
        .vecBoolAnd: vecBoolAnd_Behavior,
        .vecBoolOr: vecBoolOr_Behavior,
        .vecBoolNot: vecBoolNot_Behavior,
        .vecBoolXor: vecBoolXor_Behavior,
        .vecIntAddInt: vecIntAddInt_Behavior,
        .vecIntSubtractInt: vecIntSubtractInt_Behavior,
        .vecIntMultiplyInt: vecIntMultiplyInt_Behavior,
        .vecIntQuotInt: vecIntQuotInt_Behavior,
        .vecIntModInt: vecIntModInt_Behavior,
        .vecDoubleAddDouble: vecDoubleAddDouble_Behavior,
        .vecDoubleSubtractDouble: vecDoubleSubtractDouble_Behavior,
        .vecDoubleMultiplyDouble: vecDoubleMultiplyDouble_Behavior,
        .vecDoubleDivideDouble: vecDoubleDivideDouble_Behavior,
        .vecDoubleModDouble: vecDoubleModDouble_Behavior,
        .vecBoolAndBool: vecBoolAndBool_Behavior,
        .vecBoolOrBool: vecBoolOrBool_Behavior,
        .vecBoolXorBool: vecBoolXorBool_Behavior
    ]
}
