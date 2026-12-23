//
//  Language Questions Examples Tests.swift
//  PlungeTests
//
//  The code in the DocC article *Writing Programs in Swift* that asks about
//  lifts and about routes between types, run through the public API. Keep the
//  article and this file identical.
//

import Plunge
import Testing

@Suite
struct LanguageQuestionsExamplesTests {

    /// *Writing Programs*, "Which instructions do the same work" and "How a
    /// value gets from one type to another".
    @Test func `writing programs: lifts and routes`() {
        let runner = Runner()
        #expect(runner.lifts(of: .intAdd).map(\.lifted) == [.vecIntAddInt, .vecIntAdd])
        #expect(runner.lifts(of: .intAdd).map(\.kind) == [.withScalar, .pairwise])
        #expect(runner.lift(giving: .vecStringFromVecInt)?.scalar == .stringFromInt)
        #expect(runner.lift(giving: .intAdd) == nil)

        let map = runner.routeMap
        #expect(map.directRoutes(from: .int, to: .code).contains(.intQuote))
        #expect(map.distance(from: .vecBool, to: .char) == 2)
        #expect(map.gaps.contains(RouteMap.Pair(from: .vecBool, to: .char)))
        #expect(map.routes(from: .vecInt, to: .vecInt).contains { $0.usesFunction })
    }
}
