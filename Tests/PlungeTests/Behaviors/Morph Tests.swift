//
//  Morph Tests.swift
//  PlungeTests
//
//  `a b .xMorph` and `a b k .xMorphNth` (2026-12-29): the points of one
//  shortest path of edits from a sequence to another, as an unplayed iterator,
//  and one point of it. These tests pin the path's rule (shared ends kept, the
//  two matched from the left, edits made from the left), that it is a shortest
//  path, the ways of using the iterator, the refusal, and that every point's
//  crux makes that point alone.
//

@testable import Plunge
import Testing
import DequeModule

@Suite
struct MorphTests {

    func run(_ program: [any Item]) -> Interpreter {
        let inty = Interpreter.recordingProvenance()
        inty.stacks[.exec] = Deque(program)
        inty.run()
        return inty
    }

    func errors(_ inty: Interpreter) -> [String] { inty.stacks[.error]!.compactMap { ($0 as? ErrorItem)?.value } }

    /// A stack's strings, the first emitted first.
    func strings(_ inty: Interpreter) -> [String] {
        inty.stacks[.string]!.reversed().compactMap { ($0 as? StringItem)?.value }
    }

    /// Every point of the path between two strings.
    func points(_ first: String, _ second: String) throws -> [String] {
        let (a, b) = (Array(first), Array(second))
        let path = try #require(EditPath(from: a, to: b))
        return (0...path.distance).map { String(path.point($0, from: a, to: b)) }
    }

    /// The fewest edits between two sequences, by the plain table, to check against.
    func distance<Element: Equatable>(_ a: [Element], _ b: [Element]) -> Int {
        var row = Array(0...b.count)
        for (i, x) in a.enumerated() {
            var next = [i + 1]
            for (j, y) in b.enumerated() {
                next.append(min(row[j] + (x == y ? 0 : 1), row[j + 1] + 1, next[j] + 1))
            }
            row = next
        }
        return row[b.count]
    }

    let ends: [any Item] = [StringItem("abcd"), StringItem("zyxwee"), InstructionItem(.stringMorph)]
    let path = ["abcd", "zbcd", "zycd", "zyxd", "zyxw", "zyxwe", "zyxwee"]

    // MARK: - the path

    @Test func `the two are matched from the left, and the edits made from the left`() throws {
        #expect(try points("abcd", "zyxwee") == path)
        #expect(try points("kitten", "sitting") == ["kitten", "sitten", "sittin", "sitting"])
        #expect(try points("", "abc") == ["", "a", "ab", "abc"])
        #expect(try points("abc", "") == ["abc", "bc", "c", ""])
        #expect(try points("same", "same") == ["same"])
        #expect(try points("", "") == [""])
    }

    @Test func `what the two share at the front and the back is kept`() throws {
        #expect(try points("the cat sat", "the dog sat")
                == ["the cat sat", "the dat sat", "the dot sat", "the dog sat"])
        #expect(try points("xxabc", "xxabcabc") == ["xxabc", "xxabca", "xxabcab", "xxabcabc"])
    }

    @Test func `the other way is another path`() throws {
        #expect(try points("zyxwee", "abcd") == ["zyxwee", "ayxwee", "abxwee", "abcwee", "abcdee", "abcde", "abcd"])
    }

    /// Over many short sequences of few symbols: there are as many edits as the
    /// plain table says, and every point is as many edits from the first end as
    /// its place, and the rest from the second, so no path is shorter.
    @Test func `every point lies on a shortest path`() throws {
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next(_ bound: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(bound))
        }
        for _ in 0..<600 {
            let symbols = 2 + next(2)
            let a = (0..<next(9)).map { _ in next(symbols) }
            let b = (0..<next(9)).map { _ in next(symbols) }
            let path = try #require(EditPath(from: a, to: b))
            let whole = distance(a, b)
            #expect(path.distance == whole, "\(a) to \(b)")
            let points = (0...path.distance).map { path.point($0, from: a, to: b) }
            #expect(points.first == a && points.last == b)
            for (place, point) in points.enumerated() {
                #expect(distance(a, point) == place && distance(point, b) == whole - place,
                        "\(a) to \(b), point \(place): \(point)")
            }
        }
    }

    @Test func `a table over the limit has no path, and shared ends are not counted in it`() {
        let (a, b) = (Array(repeating: 1, count: 40), Array(repeating: 2, count: 40))
        #expect(EditPath(from: a, to: b, limit: 1_680) == nil, "41 by 41 cells")
        #expect(EditPath(from: a, to: b, limit: 1_681)?.distance == 40)
        let shared = Array(repeating: 7, count: 500)
        #expect(EditPath(from: shared + a + shared, to: shared + b + shared, limit: 1_681)?.distance == 40)
    }

    // MARK: - the iterator

    @Test func `it builds an unplayed iterator, with both ends as points`() throws {
        let inty = run(ends)
        let iterator = try #require(inty.stacks[.iterator]!.first as? IteratorItem)
        #expect(iterator.kind == .morphing)
        #expect(iterator.sourceCount == 7)
        #expect(inty.stacks[.string]!.isEmpty)
        #expect(iterator.pretty().contains("morphing \"abcd\" into \"zyxwee\""), "\(iterator.pretty())")
    }

    @Test func `played, it gives every point in order`() {
        let inty = run(ends + [InstructionItem(.iteratorPlay)])
        #expect(strings(inty) == path)
        #expect(inty.stacks[.iterator]!.isEmpty)
    }

    @Test func `collected into a code block, the first end first`() {
        let inty = run(ends + [InstructionItem(.codeFromIterator)])
        #expect(stackString(inty, .code)
                == "[ ( \"abcd\" \"zbcd\" \"zycd\" \"zyxd\" \"zyxw\" \"zyxwe\" \"zyxwee\" ) ]")
    }

    @Test func `the cursor goes straight to any point`() {
        let inty = run(ends + [IntItem(4), InstructionItem(.iteratorSetCounter), InstructionItem(.iteratorStep)])
        #expect(strings(inty) == ["zyxw"])
    }

    @Test func `with laps it goes round again`() {
        let inty = run([StringItem("ab"), StringItem("b"), InstructionItem(.stringMorph), IntItem(2),
                        InstructionItem(.iteratorSetLaps), InstructionItem(.iteratorPlay)])
        #expect(strings(inty) == ["ab", "b", "ab", "b"])
    }

    @Test func `two equal ends have one point`() {
        #expect(strings(run([StringItem("same"), StringItem("same"), InstructionItem(.stringMorph),
                             InstructionItem(.iteratorPlay)])) == ["same"])
        #expect(strings(run([StringItem(""), StringItem(""), InstructionItem(.stringMorph),
                             InstructionItem(.iteratorPlay)])) == [""])
    }

    @Test func `each vector type has it`() {
        #expect(stackString(run([VecIntItem([1, 2, 3]), VecIntItem([1, 9, 3, 4]), InstructionItem(.vecIntMorph),
                                 InstructionItem(.codeFromIterator)]), .code)
                == "[ ( [1, 2, 3] [1, 9, 3] [1, 9, 3, 4] ) ]")
        #expect(stackString(run([VecDoubleItem([0.5]), VecDoubleItem([1.5, 0.5]), InstructionItem(.vecDoubleMorph),
                                 InstructionItem(.codeFromIterator)]), .code)
                == "[ ( [0.5] [1.5, 0.5] ) ]")
        #expect(stackString(run([VecBoolItem([true, true]), VecBoolItem([false, false]),
                                 InstructionItem(.vecBoolMorph), InstructionItem(.codeFromIterator)]), .code)
                == "[ ( [true, true] [false, true] [false, false] ) ]")
        #expect(run([VecStringItem(["a", "b"]), VecStringItem(["b"]), InstructionItem(.vecStringMorph),
                     InstructionItem(.iteratorPlay)]).stacks[.vecString]!.count == 2)
    }

    /// Doubles are compared as every vector operation compares them, so a NaN in
    /// both is one shared element and not an edit.
    @Test func `a vector of doubles matches a NaN with a NaN`() throws {
        let inty = run([VecDoubleItem([.nan, 1]), VecDoubleItem([.nan, 2]), InstructionItem(.vecDoubleMorph)])
        #expect((inty.stacks[.iterator]!.first as? IteratorItem)?.sourceCount == 2)
    }

    @Test func `a table of edits over the limit is refused`() {
        let (a, b) = (String(repeating: "a", count: 400), String(repeating: "b", count: 400))
        let inty = run([StringItem(a), StringItem(b), InstructionItem(.stringMorph)])
        #expect(inty.stacks[.iterator]!.isEmpty)
        #expect(errors(inty).contains { $0.contains("over the limit") })
        let one = run([StringItem(a), StringItem(b), IntItem(3), InstructionItem(.stringMorphNth)])
        #expect(one.stacks[.string]!.isEmpty)
        #expect(errors(one).contains { $0.contains("over the limit") })
    }

    @Test func `its start is the first end, and it has no end bound to read or set`() {
        let start = run(ends + [InstructionItem(.iteratorPeekStart)])
        #expect(strings(start) == ["abcd"])
        let end = run(ends + [InstructionItem(.iteratorPeekEnd)])
        #expect(end.stacks[.string]!.isEmpty && end.stacks[.int]!.isEmpty)
        let reaimed = run(ends + [CodeItem([StringItem("q")]), InstructionItem(.iteratorSetEnd)])
        #expect(errors(reaimed).contains { $0.contains("walking iterator") })
    }

    @Test func `a new start is a new path to the same end, and one of another type ends the loop`() {
        let inty = run(ends + [CodeItem([StringItem("zyx")]), InstructionItem(.iteratorSetStart),
                               InstructionItem(.iteratorPlay)])
        #expect(strings(inty) == ["zyx", "zyxw", "zyxwe", "zyxwee"])
        let ended = run(ends + [CodeItem([IntItem(3)]), InstructionItem(.iteratorSetStart)])
        #expect(ended.stacks[.iterator]!.isEmpty)
    }

    // MARK: - one point

    @Test func `the Nth gives the point the iterator's pass gives, its index clamped`() {
        for (index, point) in path.enumerated() {
            let inty = run([StringItem("abcd"), StringItem("zyxwee"), IntItem(index), InstructionItem(.stringMorphNth)])
            #expect(strings(inty) == [point])
        }
        #expect(strings(run([StringItem("abcd"), StringItem("zyxwee"), IntItem(-5),
                             InstructionItem(.stringMorphNth)])) == ["abcd"])
        #expect(strings(run([StringItem("abcd"), StringItem("zyxwee"), IntItem(99),
                             InstructionItem(.stringMorphNth)])) == ["zyxwee"])
        #expect(stackString(run([VecIntItem([1, 2, 3]), VecIntItem([1, 9, 3, 4]), IntItem(1),
                                 InstructionItem(.vecIntMorphNth)]), .vecInt) == "[ [1, 9, 3] ]")
    }

    // MARK: - provenance

    /// Both ends made by instructions, so that a point's history has theirs in it.
    let made: [any Item] = [StringItem("ab"), StringItem("cd"), InstructionItem(.stringConcat),
                            StringItem("zy"), StringItem("xwee"), InstructionItem(.stringConcat)]

    /// A point's crux makes that point alone, whatever its cursor.
    @Test func `each point's crux makes it alone`() {
        let inty = run(made + [InstructionItem(.stringMorph), InstructionItem(.iteratorPlay)])
        #expect(strings(inty) == path)
        for item in inty.stacks[.string]! {
            let replay = run(item.crux())
            #expect(replay.stacks[.string]!.count == 1, "\(CodeItem(item.crux()).pretty())")
            #expect(replay.stacks[.string]!.first?.isEqual(to: item) == true, "\(CodeItem(item.crux()).pretty())")
            #expect(replay.stacks[.iterator]!.isEmpty && replay.stacks[.error]!.isEmpty)
            let again = replay.stacks[.string]!.first!
            #expect(CodeItem(again.crux()).pretty() == CodeItem(item.crux()).pretty(), "a fixed point")
        }
    }

    @Test func `the ends are emitted as the items they were`() throws {
        let inty = run(made + [InstructionItem(.stringMorph), InstructionItem(.iteratorStep)])
        let first = try #require(inty.stacks[.string]!.first)
        #expect(CodeItem(first.crux()).pretty() == "( \"ab\" \"cd\" .stringConcat )")
    }

    @Test func `the iterator's crux rebuilds it, and it carries on`() throws {
        let step = InstructionItem(.iteratorStep)
        let inty = run(made + [InstructionItem(.stringMorph), IntItem(2), InstructionItem(.iteratorSetLaps),
                               step, step, step])
        let live = try #require(inty.stacks[.iterator]!.first as? IteratorItem)
        let rebuilt = try #require(run(live.crux()).stacks[.iterator]!.first as? IteratorItem)
        #expect(rebuilt.isEqual(to: live), "\(CodeItem(live.crux()).pretty())")
        #expect(strings(run(live.crux() + [step])) == ["zyxd"], "pass 3")
    }

    /// A char of a point between the ends: one the first end kept is that end's
    /// own, and one substituted in is the second's.
    @Test func `an element of a point keeps its history`() throws {
        for (place, char, source) in [(0, Character("z"), "\"zy\""), (2, Character("c"), "\"cd\"")] {
            let inty = run(made + [InstructionItem(.stringMorph), IntItem(1), InstructionItem(.iteratorSetCounter),
                                   InstructionItem(.iteratorStep), IntItem(place), InstructionItem(.stringNth)])
            let element = try #require(inty.stacks[.char]!.first as? CharItem)
            #expect(element.value == char)
            let crux = CodeItem(element.crux()).pretty()
            #expect(crux.contains(source), "\(crux)")
            #expect(run(element.crux()).stacks[.char]!.first?.isEqual(to: element) == true, "\(crux)")
        }
    }

    @Test func `the Nth's own result has a crux that makes it`() throws {
        let inty = run(made + [IntItem(2), InstructionItem(.stringMorphNth)])
        let point = try #require(inty.stacks[.string]!.first)
        #expect((point as? StringItem)?.value == "zycd")
        let replay = run(point.crux())
        #expect(replay.stacks[.string]!.first?.isEqual(to: point) == true, "\(CodeItem(point.crux()).pretty())")
    }
}
