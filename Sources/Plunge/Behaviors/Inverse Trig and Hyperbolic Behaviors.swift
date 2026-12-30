//
//  Inverse Trig and Hyperbolic Behaviors.swift
//  Plunge
//
//  The inverse trigonometric functions (arcsine, arccosine, arctangent and the
//  angle of a point) and the hyperbolic ones (sine, cosine, tangent), for
//  doubles. The maintainer asked for them on 2026-12-30, for the Feynman
//  problems and engineering problems in general.
//
//  They are RealModule's (swift-numerics), which hands a double to the
//  platform's math library. So, like the sine and the exponential, a result
//  can differ in the last place between two platforms; tests compare them
//  approximately (`Inverse Trig and Hyperbolic Tests`).
//
//  Angles are in radians. Each takes its argument, as sine, cosine and tangent
//  do, and refuses where the function has no finite real value.
//

nonisolated extension Interpreter {

    static let doubleAsin_Behavior =
        Behavior.operation(.doubleAsin, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            try DoubleArithmetic.arcsine(x, .doubleAsin)
        }
        .described("Takes the arcsine, an angle in radians from −π/2 to π/2; refuses an input outside −1 to 1.")

    static let doubleAcos_Behavior =
        Behavior.operation(.doubleAcos, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            try DoubleArithmetic.arccosine(x, .doubleAcos)
        }
        .described("Takes the arccosine, an angle in radians from 0 to π; refuses an input outside −1 to 1.")

    static let doubleAtan_Behavior =
        Behavior.operation(.doubleAtan, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            try DoubleArithmetic.arctangent(x, .doubleAtan)
        }
        .described("Takes the arctangent, an angle in radians between −π/2 and π/2; refuses a non-finite input.")

    /// `y x .doubleAtan2`: the angle of the point (x, y). The y comes first, as
    /// in every language's `atan2`, and as the ratio y / x is written.
    static let doubleAtan2_Behavior =
        Behavior.operation(.doubleAtan2, takes: DoubleItem.self, DoubleItem.self,
                           gives: DoubleItem.self) { y, x throws(Refusal) in
            try DoubleArithmetic.angle(y, x, .doubleAtan2)
        }
        .described(
            "Gives the angle of a point: `y x .doubleAtan2` is the angle in radians, from −π to π, from the positive "
            + "x axis to the point (x, y); refuses when both are 0 or either is not finite."
        )

    static let doubleSinh_Behavior =
        Behavior.operation(.doubleSinh, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            try DoubleArithmetic.hyperbolicSine(x, .doubleSinh)
        }
        .described("Takes the hyperbolic sine; refuses a result that is not finite.")

    static let doubleCosh_Behavior =
        Behavior.operation(.doubleCosh, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            try DoubleArithmetic.hyperbolicCosine(x, .doubleCosh)
        }
        .described("Takes the hyperbolic cosine; refuses a result that is not finite.")

    static let doubleTanh_Behavior =
        Behavior.operation(.doubleTanh, takes: DoubleItem.self, gives: DoubleItem.self) { x throws(Refusal) in
            try DoubleArithmetic.hyperbolicTangent(x, .doubleTanh)
        }
        .described("Takes the hyperbolic tangent, between −1 and 1; refuses a non-finite input.")


    static let inverseTrigAndHyperbolicBehaviors: [PushInstruction: Behavior] = [
        .doubleAsin: doubleAsin_Behavior,
        .doubleAcos: doubleAcos_Behavior,
        .doubleAtan: doubleAtan_Behavior,
        .doubleAtan2: doubleAtan2_Behavior,
        .doubleSinh: doubleSinh_Behavior,
        .doubleCosh: doubleCosh_Behavior,
        .doubleTanh: doubleTanh_Behavior
    ]
}
