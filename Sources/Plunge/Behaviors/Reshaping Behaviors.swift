//
//  Reshaping Behaviors.swift
//  Plunge
//
//  Shift, pad and uninterleave (2026-12-20), for the four vectors and strings.
//
//  - **`v x n .vecIntShift`** moves every element n places toward the front:
//    the first n fall off and x fills the n places left at the end.
//    `[1, 2, 3, 4] 0 1` gives `[2, 3, 4, 0]`. A negative n moves them toward the
//    back and fills the front. The length never changes, where `Rotate` brings
//    the elements round again and `Drop` gives a shorter vector. A shift by one
//    puts each element beside its neighbor, so an element-by-element
//    comparison with the original compares neighbors and gives a mask as long
//    as the collection.
//  - **`v x n .vecIntPadEnd`** and **`.vecIntPadStart`** add x at the end (the
//    start) until there are n elements. A collection with n or more already is
//    left as it is: padding never shortens.
//  - **`v .vecIntUninterleave`** gives two results, the elements at even
//    positions (0, 2, 4, …) and then those at odd positions on top, so that
//    `.vecIntInterleave` puts v back together.
//
//  **The fill is written before the number** (the maintainer's ruling,
//  2026-12-20): `v x n`, as `v x m .vecIntSetWhere` writes the value before
//  what says where it goes. On `.vecInt` both are ints: n is the top int and x
//  the one below it. All three arguments are taken.
//
//  Provenance: an element that was in v is that element still, and a fill is
//  the x that went in. Uninterleave's two results record selecting cruxes, as a
//  cut's do (law 5).
//

nonisolated extension Interpreter {

    // MARK: - Where each element of the result comes from

    /// The position in the collection that each place of a shift by `n` takes
    /// its element from, nil for a place the fill takes.
    static func shiftSlots(_ count: Int, by n: Int) -> [Int?] {
        let moved = Int(min(n.magnitude, UInt(count)))
        let fill = [Int?](repeating: nil, count: moved)
        return n >= 0 ? (moved..<count).map(Optional.some) + fill
                      : fill + (0..<(count - moved)).map(Optional.some)
    }

    /// The same for a pad to `n` elements. Refuses `n` over the size limit.
    static func padSlots(_ count: Int, to n: Int, atStart: Bool,
                         _ label: PushInstruction) throws(Refusal) -> [Int?] {
        let kept = (0..<count).map(Optional.some)
        guard n > count else { return kept }
        try checkSize(n, label)
        let fill = [Int?](repeating: nil, count: n - count)
        return atStart ? fill + kept : kept + fill
    }

    // MARK: - A collection, a fill and a number

    enum Filling: CaseIterable {
        case shift, padStart, padEnd

        var suffix: String {
            switch self {
            case .shift: "Shift"
            case .padStart: "PadStart"
            case .padEnd: "PadEnd"
            }
        }

        func summary(_ label: PushInstruction, _ collection: PushStack) -> String {
            let element = elementStack[collection]!
            let (v, x, elements) = collection == .string ? ("s", "c", "chars") : ("v", "x", "elements")
            let found = "where \(v) is the top \(collection.noun), n the top int and \(x) the top \(element.noun)"
                + (element == .int ? " below it" : "")
            switch self {
            case .shift:
                return "Shifts toward the front: `\(v) \(x) n .\(label)` drops the first n \(elements) and fills "
                    + "the n places left at the end with \(x), \(found); a negative n shifts toward the back and "
                    + "fills the front; the length stays the same, and n at or past the length gives all \(x)."
            case .padStart, .padEnd:
                let side = self == .padStart ? "start" : "end"
                return "Pads at the \(side): `\(v) \(x) n .\(label)` adds \(x) at the \(side) until there are n "
                    + "\(elements), \(found); one with n or more already is left as it is; refuses n over the "
                    + "size limit."
            }
        }
    }

    /// `v x n .label` over a vector: each place of the result is taken from `v`
    /// or is the fill `x`, as `shiftSlots` or `padSlots` says. A shift cannot
    /// refuse, so it is not declared fallible; a pad can.
    static func fillingBehavior<V: VectorItem>(_ label: PushInstruction, _ type: V.Type,
                                               _ filling: Filling) -> Behavior {
        @Sendable func filled(_ v: V, _ x: V.Scalar, _ places: [Int?]) -> Built<V.Value> {
            Built(places.map { $0.map { v.value[$0] } ?? x.value },
                  members: { let origins = v.origins(0)
                             return places.map { $0.map { origins[$0] } ?? Origin.item(x) } }())
        }
        let behavior = switch filling {
        case .shift:
            Behavior.assembling(label, takes: V.self, V.Scalar.self, IntItem.self, gives: V.self) { v, x, n in
                filled(v, x, shiftSlots(v.value.count, by: n.value))
            }
        case .padStart, .padEnd:
            Behavior.assembling(label, takes: V.self, V.Scalar.self, IntItem.self,
                                gives: V.self) { v, x, n throws(Refusal) in
                filled(v, x, try padSlots(v.value.count, to: n.value, atStart: filling == .padStart, label))
            }
        }
        return behavior.described(filling.summary(label, V.pushStack))
    }

    /// The same over a string and a char.
    static func stringFillingBehavior(_ label: PushInstruction, _ filling: Filling) -> Behavior {
        @Sendable func filled(_ s: StringItem, _ c: CharItem, _ characters: [Character],
                              _ places: [Int?]) -> Built<String> {
            Built(String(places.map { $0.map { characters[$0] } ?? c.value }),
                  members: { let origins = s.origins(0)
                             return places.map { $0.map { origins[$0] } ?? Origin.item(c) } }())
        }
        let behavior = switch filling {
        case .shift:
            Behavior.assembling(label, takes: StringItem.self, CharItem.self, IntItem.self,
                                gives: StringItem.self) { s, c, n in
                let characters = Array(s.value)
                return filled(s, c, characters, shiftSlots(characters.count, by: n.value))
            }
        case .padStart, .padEnd:
            Behavior.assembling(label, takes: StringItem.self, CharItem.self, IntItem.self,
                                gives: StringItem.self) { s, c, n throws(Refusal) in
                let characters = Array(s.value)
                return filled(s, c, characters,
                              try padSlots(characters.count, to: n.value, atStart: filling == .padStart, label))
            }
        }
        return behavior.described(filling.summary(label, .string))
    }

    // MARK: - Fill
    //
    // `x n .vecIntFill` (2026-12-22): n copies of one value, as a collection.
    // The route from a scalar to its collection that needs no vector to start
    // from. Written `x n`, the value before the number, as the pads write
    // theirs; on `.vecInt` n is the top int and x the one below it. n of 0 or
    // less gives an empty collection, and n over the size limit is refused.

    static func fillBehavior<V: VectorItem>(_ label: PushInstruction, _ type: V.Type) -> Behavior {
        Behavior.assembling(label, takes: V.Scalar.self, IntItem.self, gives: V.self) { x, n throws(Refusal) in
            let count = max(0, n.value)
            try checkSize(count, label)
            return Built(Array(repeating: x.value, count: count),
                         members: Array(repeating: Origin.item(x), count: count))
        }
        .described("Fills: `x n .\(label)` gives a \(V.pushStack.noun) of n copies of x, where n is the top int and "
                   + "x the top \(V.Scalar.pushStack.noun)"
                   + (V.Scalar.pushStack == .int ? " below it" : "")
                   + "; n of 0 or less gives an empty one; refuses n over the size limit.")
    }

    static let stringFill_Behavior =
        Behavior.assembling(.stringFill, takes: CharItem.self, IntItem.self,
                            gives: StringItem.self) { c, n throws(Refusal) in
            let count = max(0, n.value)
            try checkSize(count, .stringFill)
            return Built(String(repeating: c.value, count: count),
                         members: Array(repeating: Origin.item(c), count: count))
        }
        .described("Fills: `c n .stringFill` gives a string of n copies of the char c, where n is the top int; n "
                   + "of 0 or less gives an empty one; refuses n over the size limit.")

    // MARK: - Uninterleave

    static func uninterleaveBehavior<V: VectorItem>(_ label: PushInstruction, _ type: V.Type) -> Behavior {
        Behavior.splitting(label, takes: V.self, gives: V.self) { v in
            let evens = Array(stride(from: 0, to: v.value.count, by: 2))
            let odds = Array(stride(from: 1, to: v.value.count, by: 2))
            return (Built(evens.map { v.value[$0] }, members: Behavior.picked(evens, from: v.origins())),
                    Built(odds.map { v.value[$0] }, members: Behavior.picked(odds, from: v.origins())))
        }
        .described("Uninterleaves: `v .\(label)` pushes the elements at even positions (0, 2, 4, …), then those at "
                   + "odd positions on top, so `.\(V.pushStack.rawValue)Interleave` puts v back together.")
    }

    static let stringUninterleave_Behavior =
        Behavior.splitting(.stringUninterleave, takes: StringItem.self, gives: StringItem.self) { s in
            let characters = Array(s.value)
            let evens = Array(stride(from: 0, to: characters.count, by: 2))
            let odds = Array(stride(from: 1, to: characters.count, by: 2))
            return (Built(String(evens.map { characters[$0] }), members: Behavior.picked(evens, from: s.origins())),
                    Built(String(odds.map { characters[$0] }), members: Behavior.picked(odds, from: s.origins())))
        }
        .described("Uninterleaves: `s .stringUninterleave` pushes the chars at even positions (0, 2, 4, …), then "
                   + "those at odd positions on top, so `.stringInterleave` puts s back together.")

    // MARK: - The family

    static let reshapingBehaviors: [PushInstruction: Behavior] = {
        var family: [PushInstruction: Behavior] = [
            .vecBoolUninterleave: uninterleaveBehavior(.vecBoolUninterleave, VecBoolItem.self),
            .vecIntUninterleave: uninterleaveBehavior(.vecIntUninterleave, VecIntItem.self),
            .vecDoubleUninterleave: uninterleaveBehavior(.vecDoubleUninterleave, VecDoubleItem.self),
            .vecStringUninterleave: uninterleaveBehavior(.vecStringUninterleave, VecStringItem.self),
            .stringUninterleave: stringUninterleave_Behavior,
            .vecBoolFill: fillBehavior(.vecBoolFill, VecBoolItem.self),
            .vecIntFill: fillBehavior(.vecIntFill, VecIntItem.self),
            .vecDoubleFill: fillBehavior(.vecDoubleFill, VecDoubleItem.self),
            .vecStringFill: fillBehavior(.vecStringFill, VecStringItem.self),
            .stringFill: stringFill_Behavior
        ]
        func name(_ stack: PushStack, _ filling: Filling) -> PushInstruction {
            PushInstruction(rawValue: stack.rawValue + filling.suffix)!
        }
        func add<V: VectorItem>(_ type: V.Type, _ filling: Filling) {
            let label = name(V.pushStack, filling)
            family[label] = fillingBehavior(label, type, filling)
        }
        for filling in Filling.allCases {
            add(VecBoolItem.self, filling)
            add(VecIntItem.self, filling)
            add(VecDoubleItem.self, filling)
            add(VecStringItem.self, filling)
            family[name(.string, filling)] = stringFillingBehavior(name(.string, filling), filling)
        }
        return family
    }()
}
