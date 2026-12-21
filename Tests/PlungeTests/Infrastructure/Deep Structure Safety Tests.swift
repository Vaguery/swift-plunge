//
//  Deep Structure Safety Tests.swift
//  PlungeTests
//
//  Walking or releasing a nested structure costs a stack frame per level, and a
//  concurrency worker thread's stack is small (512 KB) — the thread every Runner
//  evaluation, and every server-side run, uses. The dual-mode stress run killed
//  the process twice this way: `crux()` recursing through a 2,463-deep call tree,
//  and then the release of that same tree. These pin the fixes: `crux()` is
//  iterative; provenance deeper than `maxCallDepth` is elided at push; a block
//  nested deeper than `maxCodeDepth` is refused at push; and a deep history is
//  freed from a work list (`CallStorage.drain`), after a 1,000-deep chain of
//  blocks crashed the soak on its release (2026-11-10). Each deep case runs on a
//  detached task, so a regression crashes here rather than in a long run.
//

@testable import Plunge
import Testing

@Suite
struct DeepStructureSafetyTests {

    /// The recursive definition `crux()` used to have, for comparison.
    func recursiveCrux(_ item: any Item) -> [any Item] {
        item.call.isEmpty ? [item] : item.call.flatMap(recursiveCrux)
    }

    /// The flattened tree, which is the crux of any history with nothing shared.
    /// A shared node (`c` in `d`, `b` in `e`) is built once by `crux()` itself
    /// (`CruxSharing`; see `Crux Sharing Tests`), so the comparison is with the
    /// flattening, the walk that must survive depth.
    @Test func `the iterative crux matches the recursive definition`() {
        // A small tree with branching, nesting and shared nodes.
        let a = IntItem(1)
        let b = IntItem(2, call: [a, instruction(.intInc)])
        let c = IntItem(3, call: [b, a, instruction(.intAdd)])
        let d = IntItem(6, call: [c, c, instruction(.intAdd)])
        let e = BoolItem(true, call: [d, b, instruction(.intGT)])
        for item in [a, b, c, d, e] as [any Item] {
            #expect(CodeItem(CruxSharing.flattened(item)).pretty() == CodeItem(recursiveCrux(item)).pretty())
        }
    }

    @Test func `call measure tracks weight and depth`() {
        let leaf = IntItem(1)
        let one = IntItem(2, call: [leaf, instruction(.intInc)])
        let two = IntItem(3, call: [one, instruction(.intInc)])
        #expect(leaf.callDepth == 0)
        #expect(one.callDepth == 1)
        #expect(two.callDepth == 2)
        #expect(two.callWeight == 1 + one.callWeight + 1)
    }

    /// Small items must stay within the three words an `any Item` stores inline;
    /// one more stored field and every one of them is boxed on the heap. This is
    /// why `callWeight` and `callDepth` share one `CallMeasure`.
    @Test func `small items still fit inline in an existential`() {
        #expect(MemoryLayout<IntItem>.size <= 24)
        #expect(MemoryLayout<BoolItem>.size <= 24)
        #expect(MemoryLayout<DoubleItem>.size <= 24)
        #expect(MemoryLayout<InstructionItem>.size <= 24)
    }

    /// A loop's chain is folded rather than elided (`CruxCompression.folded`):
    /// one level over its seed, so it is no longer too deep.
    @Test func `a chain deeper than maxCallDepth is folded at push`() {
        let inty = Interpreter.recordingProvenance()
        inty.config.maxCallDepth = 3
        var item = IntItem(0)
        for level in 1...5 { item = IntItem(level, call: [item, instruction(.intInc)]) }   // depth 5
        inty.push(item, to: .int)
        let kept = inty.stacks[.int]!.first!
        #expect(CodeItem(kept.crux()).pretty() == "( 0 ( .intInc ) 5 .codeDoTimes .codePop )")
        #expect(kept.callDepth == 1)
    }

    @Test func `provenance deeper than maxCallDepth is elided at push`() {
        let inty = Interpreter.recordingProvenance()
        inty.config.maxCallDepth = 3
        // Alternating levels, so it is not a loop's chain and does not fold.
        var item = IntItem(0)
        for level in 1...5 {
            item = IntItem(level, call: [item, InstructionItem(level % 2 == 1 ? .intInc : .intDec)])   // depth 5
        }
        inty.push(item, to: .int)
        // Over-deep provenance is dropped, as over-weight is, and a stand-in marks
        // the drop and names the instruction that produced the value.
        let call = inty.stacks[.int]!.first!.call
        #expect(call.count == 1)
        #expect(call.first?.pretty() == "«elided .intInc: 5»")
        #expect((inty.stacks[.int]!.first as? IntItem)?.value == 5, "the value is kept")
    }

    /// A loop whose counter-like accumulator would record a chain 5,000 deep, run
    /// with recording on, on a worker thread, and released there.
    @Test func `a long recording run on a worker thread stays shallow and survives`() async {
        let (value, deepest, bound) = await Task.detached {
            let inty = Interpreter()
            inty.config.recordsProvenance = true
            inty.config.stepLimit = 100_000
            inty.load(program: [IntItem(0), CodeItem([IntItem(1), instruction(.intAdd)]),
                                IntItem(5_000), instruction(.codeDoTimes)])
            inty.run()
            let deepest = PushStack.allStacks.flatMap { inty.stacks[$0]! }.map(\.callDepth).max() ?? 0
            return ((inty.stacks[.int]!.first as? IntItem)?.value, deepest, inty.config.maxCallDepth)
        }.value
        #expect(value == 5_000)
        #expect(deepest <= bound)
    }

    /// A loop that wraps a block once per pass. Wrapping adds a level and no
    /// points or weight, so before `maxCodeDepth` was enforced this built a block
    /// thousands deep that crashed the thread that released or printed it.
    @Test func `endless wrapping is refused at maxCodeDepth, on a worker thread`() async {
        let (deepest, refusals, bound) = await Task.detached {
            let inty = Interpreter()
            inty.config.stepLimit = 100_000
            // Each wrap adds a point too (since 2026-12-15 the point cap counts code blocks), so with
            // the default caps `maxCodePoints` refuses it a level before `maxCodeDepth`; this test is
            // about the depth cap, so the point cap is set out of its way.
            inty.config.maxCodePoints = 100_000
            inty.load(program: [CodeItem([IntItem(7)]), CodeItem(instructions(.codeWrap)),
                                IntItem(5_000), instruction(.codeDoTimes)])
            inty.run()
            let deepest = inty.stacks[.code]!.compactMap { ($0 as? CodeItem)?.nestingDepth }.max() ?? 0
            let refusals = inty.stacks[.error]!.filter { $0.errorMessage.contains("maxCodeDepth") }.count
            return (deepest, refusals, inty.config.maxCodeDepth)
        }.value
        #expect(deepest <= bound)
        #expect(refusals > 0, "the over-deep wrap is refused, not silently built")
    }

    /// Blocks and iterators nested inside each other, `rounds` times: each round
    /// puts the block into an iterator and quotes that iterator into a block, two
    /// levels at a time. (A runaway guard rendering this, thousands deep, killed a
    /// worker thread in the second dual-mode stress run.)
    func alternating(rounds: Int) -> CodeItem {
        var block = CodeItem([IntItem(1)])
        for _ in 0..<rounds {
            let iterator = IteratorItem(kind: .repeating(into: nil), origin: block,
                                        destination: IntItem(3), emits: true)
            block = CodeItem([iterator])
        }
        return block
    }

    @Test func `nesting through iterators counts toward maxCodeDepth`() {
        let block = alternating(rounds: 600)
        #expect(block.nestingDepth == 1 + 2 * 600)
        #expect(block.blockDepth == 1, "`.codeDepth` still counts blocks only")
        let inty = Interpreter()
        inty.push(block, to: .code)
        #expect(inty.stacks[.code]!.isEmpty, "over-deep alternation is refused")
        #expect(inty.stacks[.error]!.contains { $0.errorMessage.contains("maxCodeDepth") })
        inty.push(alternating(rounds: 400), to: .code)
        #expect(inty.stacks[.code]!.count == 1, "within the limit it is accepted")
    }

    /// At the default limit, rendering and releasing must be safe on a worker
    /// thread: that is what the limit is for.
    @Test func `structure nested to the limit renders and releases on a worker thread`() async {
        let length = await Task.detached {
            let block = alternating(rounds: InterpreterSettings().maxCodeDepth / 2)
            return block.pretty().count
        }.value
        #expect(length > 0)
    }

    /// A history far deeper than any walk could survive is freed without
    /// recursion, whatever its items: blocks, iterators and bindings are freed
    /// by more stack per level than ints.
    @Test func `a deep history of large items is freed on a worker thread`() async {
        let freed = await Task.detached { () -> Int in
            var made = 0
            let seeds: [any Item] = [
                CodeItem([IntItem(1)]),
                BindingItem(key: 1, bound: IntItem(2)),
                IteratorItem(kind: .counting(stride: 1), origin: IntItem(0), destination: IntItem(5), emits: true)
            ]
            for seed in seeds {
                var item = seed
                for _ in 0..<20_000 {
                    var next = item
                    next.call = [item, instruction(.codeReplace)]
                    item = next
                }
                item = IntItem(0)
                made += 1
            }
            return made
        }.value
        #expect(freed == 3)
    }
}
