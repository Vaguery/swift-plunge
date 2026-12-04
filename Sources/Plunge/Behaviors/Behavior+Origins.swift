//
//  Behavior+Origins.swift
//  Plunge
//
//  Rearranging element origins for a container built from another. Each is
//  called inside a `members:` or `pieces(_:)` autoclosure, so origins are read
//  only when provenance is recorded (2026-12-04: read eagerly before, they cost
//  an item copy per element on every run, recording or not).
//

nonisolated extension Behavior {
    /// The origins at `indices`, in their order.
    static func picked(_ indices: [Int], from origins: [Origin]) -> [Origin] {
        indices.map { origins[$0] }
    }

    /// The origins rotated left by `k` (0 ≤ k ≤ count).
    static func rotated(_ origins: [Origin], by k: Int) -> [Origin] {
        Array(origins[k...] + origins[..<k])
    }

    /// The origins `times` times over.
    static func repeated(_ origins: [Origin], times: Int) -> [Origin] {
        var out: [Origin] = []
        out.reserveCapacity(origins.count * times)
        for _ in 0..<times { out.append(contentsOf: origins) }
        return out
    }
}
