//
//  Platform Math Probe.swift
//  PlungeTests
//
//  Does the platform's math library give the same doubles here as on another
//  platform? Thirteen of the language's instructions hand their arithmetic to
//  it, twelve by way of RealModule and `.doublePow` directly: the sine, cosine,
//  tangent, exponential, logarithm and power, and the inverse trigonometric and
//  hyperbolic functions. Two good libraries can differ in the last place, and
//  then one program gives answers a last place apart on two machines. The
//  maintainer ruled on 2026-12-30 to rely on the library and compare such
//  results approximately; this probe is how the size of the difference is
//  measured.
//
//  It runs each function over a fixed sample, built from integers so that it is
//  the same everywhere, and prints a digest of the results' bits for each block
//  of 16 inputs, 1,024 blocks a function. Run it on two platforms and compare
//  the lines: a block whose digest differs holds at least one input the two
//  libraries disagree on, and the share of such blocks gives the share of such
//  inputs.
//
//  Measured on 2026-12-30 between a Mac (arm64) and Linux (x86_64): the sine
//  and the cosine differed on about 3.5% of inputs, the tangent on a third or
//  more, the exponential on 0.16%, the power on 0.15%, the logarithm on 0.01%;
//  the arcsine on 3.0%, the arccosine on 19%, the arctangent on 2.5%, the
//  hyperbolic sine on 28%, the hyperbolic cosine on 7.6% and the hyperbolic
//  tangent on more than 35%; the angle of a point on 0.3%. Among the first
//  1,024 results of each function, two that differed were one double apart,
//  and two apart at the most (10 results of the tangent, 7 of the hyperbolic
//  tangent). The tests of these instructions allow four.
//
//  Off unless `PUSH_PLATFORM_MATH` is set. Run:
//
//      PUSH_PLATFORM_MATH=1 swift test --filter PlatformMathProbe
//
//  Each line reads `PLATFORM-MATH <function> <1,024 digests>`, a digest's low
//  32 bits in hexadecimal; the first line names the platform. A second line for
//  each function, `PLATFORM-MATH-VALUES <function> <1,024 results>`, gives the
//  bits of its first 1,024 results in full, so that two platforms' output also
//  says how far apart the differing results are.
//

import Foundation
@testable import Plunge
import RealModule
import Testing

/// A fixed stream of 64-bit numbers (SplitMix64) and the doubles made from
/// them, with integer arithmetic and exact conversions alone.
struct PlatformSample {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// A double in (−1, 1), evenly spread.
    mutating func unit() -> Double {
        let magnitude = Double(next() >> 11) * 0x1p-53
        return next() & 1 == 0 ? magnitude : -magnitude
    }

    /// A double of either sign whose size is between 2 to the `low` and 2 to
    /// the `high`, every exponent as likely as another, with random fraction bits.
    mutating func scaled(_ low: Int, _ high: Int) -> Double {
        let exponent = low + Int(next() % UInt64(high - low))
        let magnitude = Double(bitPattern: (UInt64(0x3ff + exponent) << 52) | (next() >> 12))
        return next() & 1 == 0 ? magnitude : -magnitude
    }

    /// `count` inputs: half in (−1, 1), half spread over `low`…`high`.
    static func mixed(_ count: Int, seed: UInt64, _ low: Int, _ high: Int) -> [Double] {
        var sample = PlatformSample(state: seed)
        return (0..<count).map { $0 % 2 == 0 ? sample.unit() : sample.scaled(low, high) }
    }

    /// `count` inputs spread over `low`…`high`.
    static func spread(_ count: Int, seed: UInt64, _ low: Int, _ high: Int) -> [Double] {
        var sample = PlatformSample(state: seed)
        return (0..<count).map { _ in sample.scaled(low, high) }
    }

    /// The bits of every value folded into one number (FNV-1a, each double's
    /// eight bytes from the lowest up).
    static func digest(_ values: some Sequence<Double>) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for value in values {
            var bits = value.bitPattern
            for _ in 0..<8 {
                hash = (hash ^ (bits & 0xff)) &* 0x0000_0100_0000_01b3
                bits >>= 8
            }
        }
        return hash
    }
}

@Suite
struct PlatformMathProbe {

    nonisolated static let enabled = ProcessInfo.processInfo.environment["PUSH_PLATFORM_MATH"] != nil

    static let blocks = 1_024
    static let blockSize = 16
    static let valueCount = 1_024

    /// The function's two lines over `inputs`: a digest for each block of its
    /// results, and its first results in full. Each input is given to the
    /// function once, in order.
    static func line(_ name: String, _ inputs: [Double], _ function: (Double) -> Double) -> String {
        let results = inputs.map(function)
        let digests = (0..<blocks).map { block in
            let slice = results[(block * blockSize)..<((block + 1) * blockSize)]
            return String(PlatformSample.digest(slice) & 0xffff_ffff, radix: 16)
        }
        let values = results.prefix(valueCount).map { String($0.bitPattern, radix: 16) }
        return "PLATFORM-MATH \(name) " + digests.joined(separator: " ")
            + "\nPLATFORM-MATH-VALUES \(name) " + values.joined(separator: " ")
    }

    @Test(.enabled(if: PlatformMathProbe.enabled))
    func `the platform's math library, block by block`() {
        let count = Self.blocks * Self.blockSize
        #if os(macOS)
        let platform = "macOS"
        #elseif os(Linux)
        let platform = "Linux"
        #else
        let platform = "another platform"
        #endif
        #if arch(arm64)
        let architecture = "arm64"
        #elseif arch(x86_64)
        let architecture = "x86_64"
        #else
        let architecture = "another architecture"
        #endif
        var lines = ["PLATFORM-MATH platform \(platform) \(architecture)"]

        let angles = PlatformSample.mixed(count, seed: 21, -20, 20)
        lines.append(Self.line("sin", angles, Double.sin))
        lines.append(Self.line("cos", angles, Double.cos))
        lines.append(Self.line("tan", angles, Double.tan))
        lines.append(Self.line("exp", PlatformSample.mixed(count, seed: 22, -30, 10), Double.exp))
        lines.append(Self.line("log", PlatformSample.spread(count, seed: 23, -300, 300).map(abs)) { Double.log($0) })
        let bases = PlatformSample.spread(count, seed: 24, -10, 10).map(abs)
        let exponents = PlatformSample.spread(count, seed: 25, -5, 5)
        var next = 0
        lines.append(Self.line("pow", bases) { base in
            defer { next += 1 }
            return Foundation.pow(base, exponents[next])
        })
        lines.append(Self.line("asin", PlatformSample.mixed(count, seed: 1, -40, 0), Double.asin))
        lines.append(Self.line("acos", PlatformSample.mixed(count, seed: 2, -40, 0), Double.acos))
        lines.append(Self.line("atan", PlatformSample.mixed(count, seed: 3, -40, 70), Double.atan))
        let ys = PlatformSample.spread(count, seed: 9, -30, 30)
        let xs = PlatformSample.spread(count, seed: 10, -30, 30)
        var pair = 0
        lines.append(Self.line("atan2", ys) { y in
            defer { pair += 1 }
            return Double.atan2(y: y, x: xs[pair])
        })
        lines.append(Self.line("sinh", PlatformSample.mixed(count, seed: 6, -30, 10), Double.sinh))
        lines.append(Self.line("cosh", PlatformSample.mixed(count, seed: 7, -30, 10), Double.cosh))
        lines.append(Self.line("tanh", PlatformSample.mixed(count, seed: 8, -30, 6), Double.tanh))

        for line in lines { print(line) }
        fflush(nil)
    }
}
