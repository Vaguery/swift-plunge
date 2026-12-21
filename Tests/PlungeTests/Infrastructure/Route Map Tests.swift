//
//  Route Map Tests.swift
//  PlungeTests
//
//  The one-step routes between stacks (`RouteMap`), read off the signatures:
//  what counts as a route, how sure it is, and the shape of the whole map,
//  pinned so that a change to the language's connections is noticed.
//

@testable import Plunge
import Testing

@Suite
struct RouteMapTests {

    static let map = Interpreter.routeMap

    static func names(_ routes: [RouteMap.Route]) -> Set<PushInstruction> { Set(routes.map(\.instruction)) }

    /// `gaps` as text, `from>to`, for a readable pin.
    static func text(_ pairs: [RouteMap.Pair]) -> [String] { pairs.map { "\($0.from)>\($0.to)" } }


    // MARK: - What a route is

    @Test func `a route takes from one stack and gives to another`() {
        #expect(Self.map.directRoutes(from: .int, to: .code).contains(.intQuote))
        #expect(Self.map.directRoutes(from: .vecInt, to: .vecBool).contains(.vecIntEqEach))
    }

    @Test func `an instruction that reads its argument is a route too`() {
        #expect(Self.map.directRoutes(from: .string, to: .int).contains(.stringLength))
    }

    @Test func `an instruction that takes any number of items is a route from their stack`() {
        #expect(Self.map.directRoutes(from: .int, to: .vecInt).contains(.vecIntConstruct))
    }

    @Test func `the map leaves out the channels and exec`() {
        #expect(!Self.map.stacks.contains(.exec))
        #expect(!Self.map.stacks.contains(.error))
        #expect(!Self.map.stacks.contains(.print))
        #expect(Self.map.stacks.count == PushStack.allCases.count - 3)
    }

    @Test func `rearranging or measuring a stack is not a route`() {
        let all = Self.names(Self.map.stacks.flatMap { from in
            Self.map.stacks.flatMap { Self.map.routes(from: from, to: $0) }
        })
        #expect(!all.contains(.intDup))
        #expect(!all.contains(.intStackDepth))
        #expect(!all.contains(.codeDo))
    }


    // MARK: - How sure a route is

    @Test func `a route through a function is not direct`() throws {
        let routes = Self.map.routes(from: .vecInt, to: .vecString)
        let route = try #require(routes.first { $0.instruction == .vecIntMap })
        #expect(route.usesFunction)
        #expect(!route.isDirect)
        #expect(!Self.map.directRoutes(from: .vecInt, to: .vecString).contains(.vecIntMap))
    }

    @Test func `a route that starts on function does not count the function against itself`() throws {
        let routes = Self.map.routes(from: .function, to: .code)
        let route = try #require(routes.first { $0.instruction == .codeFromFunction })
        #expect(!route.usesFunction)
        #expect(route.isDirect)
    }

    @Test func `only what every alternative gives is certain`() throws {
        // `.bindingUnpack` gives the key to `.int` whatever the value is, and the
        // value to one stack of many.
        func unpack(to stack: PushStack) -> RouteMap.Route? {
            Self.map.routes(from: .binding, to: stack).first { $0.instruction == .bindingUnpack }
        }
        let key = try #require(unpack(to: .int))
        let value = try #require(unpack(to: .string))
        #expect(key.isCertain)
        #expect(!value.isCertain)
    }

    @Test func `routes come sorted by name`() {
        let routes = Self.map.routes(from: .int, to: .int).map(\.instruction.rawValue)
        #expect(routes == routes.sorted())
    }


    // MARK: - The shape of the whole map

    /// The map's gaps, pinned so that a change to the language's connections is
    /// noticed. Adding a conversion closes one on purpose: update the numbers and
    /// say so in the commit.
    @Test func `the map's gaps`() {
        // 2026-12-18: first pinned at 63. 13 stacks, 156 ordered pairs of different ones.
        // Later that day: the lifted conversions close 8, all between collections.
        // Then the comparisons with one scalar close 3: a double, a char and a
        // string each reach a vector of bools. Then `.stringKeepWhere` closes 1:
        // a vector of bools reaches a string, as the mask that says which chars stay.
        // Then the IndicesOf family closes 3: a bool, a double and a char each
        // reach a vector of ints, as the value whose positions are sought.
        // 2026-12-19: the Choose family closes 3: a bool reaches a char, a vector
        // of doubles and a vector of strings, as what chooses between two of them.
        // 2026-12-21: the five `FromCodeItems` close 5: a code block reaches a string
        // and each of the four vectors, as the root items of that type. (The other
        // way had routes already, through `Quote`.)
        #expect(Self.map.gaps.count == 40)
        // Nothing leads to `.function` by a direct route but two function instructions.
        #expect(Self.map.gaps.count { $0.to == .function } == 12)
    }

    /// The collections' own grid. 10 of its 20 pairs had no direct route until the
    /// scalar conversions were lifted over collections (2026-12-18). That left two,
    /// between a string and a vector of bools: no scalar conversion goes between
    /// a char and a bool. `.stringEqChar` and its kin then gave a string its route
    /// to a vector of bools, and `.stringKeepWhere` takes a vector of bools to a
    /// string, as its mask. So every collection now reaches every other directly.
    @Test func `the gaps between collections`() {
        let collections = Set(Interpreter.functionCollections)
        let gaps = Self.map.gaps.filter { collections.contains($0.from) && collections.contains($0.to) }
        #expect(Self.text(gaps).isEmpty)
    }


    // MARK: - Distances and counts

    @Test func `distance counts the fewest direct routes`() {
        #expect(Self.map.distance(from: .int, to: .int) == 0)
        #expect(Self.map.distance(from: .int, to: .code) == 1)
        for pair in Self.map.gaps {
            #expect((Self.map.distance(from: pair.from, to: pair.to) ?? 2) >= 2, "\(pair.from) to \(pair.to)")
        }
    }

    @Test func `one step's count is the number of direct routes`() {
        for from in Self.map.stacks {
            for to in Self.map.stacks {
                let direct = Self.map.directRoutes(from: from, to: to).count
                #expect(Self.map.routeCount(from: from, to: to, within: 1) == direct)
            }
        }
        #expect(Self.map.routeCount(from: .int, to: .code, within: 0) == 0)
    }

    @Test func `more steps never give fewer routes`() {
        for from in Self.map.stacks {
            for to in Self.map.stacks {
                let counts = (1...4).map { Self.map.routeCount(from: from, to: to, within: $0) }
                #expect(counts == counts.sorted(), "\(from) to \(to): \(counts)")
            }
        }
    }
}
