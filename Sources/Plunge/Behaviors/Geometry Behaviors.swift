//
//  Geometry Behaviors.swift
//  Plunge
//
//  Geometry on a vector of doubles (2026-12-22): a point or a direction is a
//  vector of its coordinates.
//
//  - **`v .vecDoubleNorm`** gives v's length, the square root of the sum of its
//    squares. It reads v and leaves it, as `Sum` does. An empty vector gives 0.
//  - **`a b .vecDoubleDistance`** gives the distance between two points, the
//    norm of their difference. It reads both and leaves them, and pairs them by
//    equal length, as `.vecDoubleDot` does: b is the top vector and a the first
//    one below it of the same length.
//  - **`a b .vecDoubleCross`** is the cross product. Of two vectors of two
//    elements it is one double, a[0] × b[1] − a[1] × b[0]: twice the signed
//    area of the triangle they span, positive where b is counter-clockwise of
//    a. Of two vectors of three elements it is the vector at right angles to
//    both. It pairs and reads as `Dot` does, and refuses any other length.
//  - **`v .vecDoublePerp`** turns a direction in the plane a quarter turn
//    counter-clockwise: `[x, y]` becomes `[−y, x]`. It takes v, as a transform
//    does, and refuses a vector that does not have two elements.
//
//  Each refuses a result that is not finite, as the arithmetic does.
//

nonisolated extension Interpreter {

    static let vecDoubleNorm_Behavior =
        Behavior.operation(.vecDoubleNorm, reads: VecDoubleItem.self, gives: DoubleItem.self) { v throws(Refusal) in
            try DoubleArithmetic.finite(v.reduce(0.0) { $0 + $1 * $1 }.squareRoot(), .vecDoubleNorm,
                                        "the norm of \(v.count) elements")
        }
        .described("Pushes the length of a vector of doubles, the square root of the sum of its squares, leaving "
                   + "the vector; an empty vector gives 0; refuses a result that is not finite.")

    static let vecDoubleDistance_Behavior =
        Behavior.operation(.vecDoubleDistance, reads: VecDoubleItem.self, VecDoubleItem.self, gives: DoubleItem.self,
                           pairedBy: Behavior.sameLength) { a, b throws(Refusal) in
            var sum = 0.0
            for index in a.indices { sum += (a[index] - b[index]) * (a[index] - b[index]) }
            return try DoubleArithmetic.finite(sum.squareRoot(), .vecDoubleDistance,
                                               "a distance in \(a.count) dimensions")
        }
        .described("Pushes the distance between two points: `a b .vecDoubleDistance`, where b is the top vector "
                   + "of doubles and a the first one below it of the same length (a miss if there is none); "
                   + "leaves both; empty vectors give 0; refuses a result that is not finite.")

    static let vecDoubleCross_Behavior =
        Behavior.typed(.vecDoubleCross, stacks: [.vecDouble, .vecDouble], reading: true, gives: .double,
                       produces: .alternatives([[.double], [.vecDouble]]), tags: [.fallible],
                       pairing: Behavior.sameLength) { args, call, recording throws(Refusal) in
            guard let a = args[call.positions[0]].exactly(VecDoubleItem.self)?.value,
                  let b = args[call.positions[1]].exactly(VecDoubleItem.self)?.value else { return [] }
            func checked(_ value: Double) throws(Refusal) -> Double {
                try DoubleArithmetic.finite(value, .vecDoubleCross, "a cross product")
            }
            switch a.count {
            case 2:
                let z = try checked(a[0] * b[1] - a[1] * b[0])
                return [Router(.double, DoubleItem(z, call: recording(call.recorded(producing: .double))))]
            case 3:
                let product = [try checked(a[1] * b[2] - a[2] * b[1]), try checked(a[2] * b[0] - a[0] * b[2]),
                               try checked(a[0] * b[1] - a[1] * b[0])]
                return [Router(.vecDouble, VecDoubleItem(product,
                                                         call: recording(call.recorded(producing: .vecDouble))))]
            default:
                throw Refusal("a cross product needs two or three elements, not \(a.count)", kind: .undefined)
            }
        }
        .described("Pushes the cross product: `a b .vecDoubleCross`, where b is the top vector of doubles and a "
                   + "the first one below it of the same length (a miss if there is none); leaves both. Of two "
                   + "elements each it is one double, a[0] × b[1] − a[1] × b[0], positive where b is "
                   + "counter-clockwise of a; of three, the vector at right angles to both; refuses any other "
                   + "length, or a result that is not finite.")

    static let vecDoublePerp_Behavior =
        Behavior.operation(.vecDoublePerp, takes: VecDoubleItem.self, gives: VecDoubleItem.self) { v throws(Refusal) in
            guard v.count == 2 else {
                throw Refusal("a quarter turn needs two elements, not \(v.count)", kind: .undefined)
            }
            return [-v[1], v[0]]
        }
        .described("Turns a direction in the plane a quarter turn counter-clockwise: `[x, y]` becomes `[−y, x]`; "
                   + "refuses a vector that does not have two elements.")

    static let geometryBehaviors: [PushInstruction: Behavior] = [
        .vecDoubleNorm: vecDoubleNorm_Behavior,
        .vecDoubleDistance: vecDoubleDistance_Behavior,
        .vecDoubleCross: vecDoubleCross_Behavior,
        .vecDoublePerp: vecDoublePerp_Behavior
    ]
}
