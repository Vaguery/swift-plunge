//
//  Digit Behaviors.swift
//  Plunge
//
//  Numbers as vectors of digits, in any base (2026-12-23).
//
//  A number too large for an int can be held as its digits, most significant
//  first, as `.vecIntFromInt` gives them in base 10. These work on such
//  vectors:
//
//  - **`n b .vecIntFromIntBase`** gives the digits of n in base b, ignoring
//    its sign: `10 2` gives `[1, 0, 1, 0]`.
//  - **`v b .intFromVecIntBase`** reads them back: `[1, 0, 1, 0] 2` gives 10.
//    Any int counts as a digit's value, as for `.intFromVecInt`.
//  - **`a b .vecIntConvolve`** multiplies two digit vectors as polynomials,
//    with no carrying: `[1, 2] [3, 4]` gives `[3, 10, 8]`, since
//    12 × 34 = 3 hundreds, 10 tens and 8 ones.
//  - **`v b .vecIntCarry`** carries: it brings every digit into `0 ..< b`,
//    passing what is over to the place before. `[3, 10, 8] 10` gives
//    `[4, 0, 8]`.
//
//  So a product of two long numbers is a convolution and then a carry. Each of
//  these does most of one benchmark problem by itself (the maintainer ruled a
//  trivializer welcome, 2026-12-20); disable them for such a benchmark.
//
//  **A base below 2 is refused.** **A carry keeps the number's value**: every
//  place but the first ends in `0 ..< b`. What is carried out of the first
//  place becomes new leading digits when it is positive. When it is negative
//  the number itself is negative, which digits in `0 ..< b` cannot say, so the
//  carry stays as one negative leading element.
//

nonisolated extension Interpreter {

    /// A base an instruction can use: 2 or more.
    static func digitBase(_ base: Int, _ label: PushInstruction) throws(Refusal) -> Int {
        guard base >= 2 else { throw Refusal("\(label) needs a base of 2 or more, not \(base)", kind: .badCount) }
        return base
    }

    /// The digits of a magnitude in `base`, most significant first; `[0]` for 0.
    static func digits(of magnitude: UInt, base: Int) -> [Int] {
        var rest = magnitude
        var digits: [Int] = []
        repeat {
            digits.append(Int(rest % UInt(base)))
            rest /= UInt(base)
        } while rest > 0
        return digits.reversed()
    }

    static let vecIntFromIntBase_Behavior =
        Behavior.operation(.vecIntFromIntBase, takes: IntItem.self, IntItem.self,
                           gives: VecIntItem.self) { n, b throws(Refusal) in
            digits(of: n.magnitude, base: try digitBase(b, .vecIntFromIntBase))
        }
        .described("The digits of an int in a base, most significant first, ignoring its sign: "
                   + "`n b .vecIntFromIntBase`, so `10 2` gives [1, 0, 1, 0]; refuses a base below 2.")

    static let intFromVecIntBase_Behavior =
        Behavior.operation(.intFromVecIntBase, takes: VecIntItem.self, IntItem.self,
                           gives: IntItem.self) { v, b throws(Refusal) in
            let base = try digitBase(b, .intFromVecIntBase)
            var total = 0
            for digit in v {
                total = try IntArithmetic.add(IntArithmetic.multiply(total, base, .intFromVecIntBase), digit,
                                              .intFromVecIntBase)
            }
            return total
        }
        .described("Reads a vector of ints as digits in a base, most significant first: `v b .intFromVecIntBase`, "
                   + "so `[1, 0, 1, 0] 2` gives 10 (any int counts as a digit's value); an empty vector gives 0; "
                   + "refuses a base below 2, or on overflow.")

    static let vecIntConvolve_Behavior =
        Behavior.operation(.vecIntConvolve, takes: VecIntItem.self, VecIntItem.self,
                           gives: VecIntItem.self) { a, b throws(Refusal) in
            guard !a.isEmpty, !b.isEmpty else { return [] }
            var product = [Int](repeating: 0, count: a.count + b.count - 1)
            for (i, x) in a.enumerated() {
                for (j, y) in b.enumerated() {
                    product[i + j] = try IntArithmetic.add(product[i + j],
                                                           IntArithmetic.multiply(x, y, .vecIntConvolve),
                                                           .vecIntConvolve)
                }
            }
            return product
        }
        .described("Multiplies two vectors of ints as polynomials, with no carrying: `a b .vecIntConvolve` gives "
                   + "the sums of a[i] × b[j] for each i + j, so `[1, 2] [3, 4]` gives [3, 10, 8]; the lengths "
                   + "need not match; an empty vector gives an empty one; refuses on overflow.")

    static let vecIntCarry_Behavior =
        Behavior.operation(.vecIntCarry, takes: VecIntItem.self, IntItem.self,
                           gives: VecIntItem.self) { v, b throws(Refusal) in
            let base = try digitBase(b, .vecIntCarry)
            var carried: [Int] = []
            var carry = 0
            for digit in v.reversed() {
                let place = try IntArithmetic.floored(IntArithmetic.add(digit, carry, .vecIntCarry), base,
                                                      .vecIntCarry)
                carried.append(place.remainder)
                carry = place.quotient
            }
            let leading = carry > 0 ? digits(of: carry.magnitude, base: base) : (carry < 0 ? [carry] : [])
            return leading + carried.reversed()
        }
        .described("Carries in a base: `v b .vecIntCarry` reads v as digits, most significant first, and brings "
                   + "each into 0 up to b − 1, passing what is over to the place before, so `[3, 10, 8] 10` gives "
                   + "[4, 0, 8]; a carry out of the first place adds leading digits, or one negative element "
                   + "when the number is negative; refuses a base below 2, or on overflow.")

    static let digitBehaviors: [PushInstruction: Behavior] = [
        .vecIntFromIntBase: vecIntFromIntBase_Behavior,
        .intFromVecIntBase: intFromVecIntBase_Behavior,
        .vecIntConvolve: vecIntConvolve_Behavior,
        .vecIntCarry: vecIntCarry_Behavior
    ]
}
