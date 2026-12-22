//
//  Code Map Points Tests.swift
//  PlungeTests
//
//  `.codeMapPoints`: `.codeMapRoot` at every level of a code block, deepest
//  first. And the size both maps count as they go.
//

@testable import Plunge
import Testing

@Suite
struct CodeMapPointsTests {

    static func run(_ program: [any Item]) -> Interpreter { FunctionInstructionTests.run(program) }

    static func errorKinds(_ inty: Interpreter) -> [ErrorKind] { FunctionInstructionTests.errorKinds(inty) }

    /// A function of one x, written `x body…`.
    static func function(_ body: [any Item], on stack: PushStack, giving output: PushStack) -> FunctionItem {
        FunctionItem(body: body, holes: [FunctionItem.Hole(stack: stack, positions: [0])], output: output)
    }

    /// `x .codeDup .codeConcat`: a code block twice over. Applied to its own
    /// result it doubles again, which is what makes the order matter.
    static let doubled = function([instruction(.codeDup), instruction(.codeConcat)], on: .code, giving: .code)

    /// `x 1000 .vecIntFill`: a small item made a heavy one.
    static let thousandOf = function([IntItem(1_000), instruction(.vecIntFill)], on: .int, giving: .vecInt)

    /// `( 1 )` wrapped in `levels - 1` more code blocks.
    static func nested(_ levels: Int) -> CodeItem {
        (1..<levels).reduce(CodeItem([IntItem(1)])) { inner, _ in CodeItem([inner]) }
    }

    // MARK: - Every depth

    @Test func `the items at every depth are mapped`() {
        let code = CodeItem([IntItem(1), CodeItem([IntItem(2), CodeItem([IntItem(3)])])])
        let inty = Self.run([instruction(.intInc), code, instruction(.codeMapPoints)])
        #expect(stackString(inty, .code) == "[ ( 2 ( 3 ( 4 ) ) ) ]")
        #expect(inty.stacks[.function]!.isEmpty, "the function is taken")
        #expect(Self.errorKinds(inty) == [.missingArgument], "only the bare instruction's own, when it was shelved")
        #expect(FunctionInstructionTests.replays(inty, .code))
    }

    @Test func `items of another type pass through at every depth`() {
        let code = CodeItem([StringItem("a"), IntItem(1), CodeItem([CharItem("b"), IntItem(2)])])
        let inty = Self.run([instruction(.intInc), code, instruction(.codeMapPoints)])
        #expect(stackString(inty, .code) == #"[ ( "a" 2 ( 'b' 3 ) ) ]"#)
        let untouched = Self.run([instruction(.intInc), CodeItem([StringItem("a"), CodeItem([CharItem("b")])]),
                                  instruction(.codeMapPoints)])
        #expect(stackString(untouched, .code) == #"[ ( "a" ( 'b' ) ) ]"#)
    }

    @Test func `on a flat code block it is codeMapRoot`() {
        let flat = CodeItem([IntItem(4), IntItem(-4), StringItem("a")])
        let points = Self.run([instruction(.intIsPositive), flat, instruction(.codeMapPoints)])
        let root = Self.run([instruction(.intIsPositive), flat, instruction(.codeMapRoot)])
        #expect(stackString(points, .code) == #"[ ( true false "a" ) ]"#)
        #expect(stackString(points, .code) == stackString(root, .code))
    }

    // MARK: - The order

    /// A nested code block's items are mapped first, and then the block is one
    /// item for a function of a code block. The code block given is not offered.
    @Test func `a function of a code block takes each nested one after its contents, and not the whole`() {
        let code = CodeItem([IntItem(1), CodeItem([IntItem(2), CodeItem([IntItem(3), IntItem(4)])]), IntItem(5)])
        let inty = Self.run([instruction(.codeReverseRoot), code, instruction(.codeMapPoints)])
        #expect(stackString(inty, .code) == "[ ( 1 ( ( 4 3 ) 2 ) 5 ) ]",
                "( 3 4 ) is reversed, then ( 2 ( 4 3 ) ); the root's own order is kept")
    }

    /// Two nested code blocks, so two applications. Had the map entered what the
    /// function returned, each `( 1 1 )` would have been doubled again.
    @Test func `a result is not entered`() {
        let inty = Self.run([Self.doubled, Self.nested(3), instruction(.codeMapPoints)])
        #expect(stackString(inty, .code) == "[ ( ( ( 1 1 ) ( 1 1 ) ) ) ]")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    /// The function the other order never finishes with: a wrap returns a code
    /// block holding the one it was given. Here it is applied once.
    @Test func `a wrapping function is applied once to each nested code block`() {
        let inty = Self.run([instruction(.codeWrap), Self.nested(2), instruction(.codeMapPoints)])
        #expect(stackString(inty, .code) == "[ ( ( ( 1 ) ) ) ]")
        #expect(inty.counter < 50, "one application, not a run to the step limit")
    }

    /// An int made a code block that holds an int: the new int is left alone.
    @Test func `an item a result holds is not mapped, though it is of the hole's type`() {
        let quoted = Self.function([instruction(.intQuote)], on: .int, giving: .code)
        let inty = Self.run([quoted, CodeItem([IntItem(1), CodeItem([IntItem(2)])]), instruction(.codeMapPoints)])
        let result = inty.stacks[.code]!.first as? CodeItem
        #expect(result?.pointCount == 6, "( ( 1 ) ( ( 2 ) ) ): each int wrapped once")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    /// Deepest first, a doubling at each of twelve levels is bounded by the
    /// limit on a sandbox's own result: a doubling past 1,000 points gives
    /// nothing, and its code block passes through.
    @Test func `growth at every level stalls at the size limit and the map ends`() {
        let inty = Self.run([Self.doubled, Self.nested(12), instruction(.codeMapPoints)])
        let result = inty.stacks[.code]!.first as? CodeItem
        #expect(result != nil)
        #expect((result?.pointCount ?? .max) <= 1_000)
        #expect((result?.pointCount ?? 0) > 500, "it did grow")
        #expect(inty.stacks[.error]!.isEmpty)
    }

    // MARK: - The size, counted on the way

    /// 150 results of weight 1,001 are over the item weight of 100,000. The map
    /// refuses at the hundredth, however many items follow it.
    @Test(arguments: [PushInstruction.codeMapRoot, .codeMapPoints])
    func `a result over the weight limit is refused before it is all built`(_ map: PushInstruction) {
        let ints = CodeItem((0..<150).map { IntItem($0) })
        let inty = Self.run([Self.thousandOf, ints, instruction(map)])
        #expect(Self.errorKinds(inty) == [.sizeRefusal])
        let message = (inty.stacks[.error]!.first as? ErrorItem)?.value ?? ""
        #expect(message.hasPrefix("\(map):"), "refused by the map, not at the push: \(message)")
        #expect(inty.stacks[.code]!.isEmpty)
        let longer = Self.run([Self.thousandOf, CodeItem((0..<600).map { IntItem($0) }), instruction(map)])
        #expect(Self.errorKinds(longer) == [.sizeRefusal])
        #expect(inty.counter == longer.counter, "four times the items cost no more steps: both stop at the hundredth")
    }

    @Test func `a nested code block over the limit on points refuses the map`() {
        // Six ints become six code blocks of 400 points each inside one nested code block.
        let big = CodeItem((0..<399).map { IntItem($0) })
        let swap = FunctionItem(body: [instruction(.intPop), big],
                                holes: [FunctionItem.Hole(stack: .int, positions: [0])], output: .code)
        let code = CodeItem([CodeItem((0..<6).map { IntItem($0) })])
        let inty = Self.run([swap, code, instruction(.codeMapPoints)])
        #expect(Self.errorKinds(inty) == [.sizeRefusal])
        #expect(inty.stacks[.code]!.isEmpty)
    }

    // MARK: - What it shares with codeMapRoot

    @Test func `an empty code block maps to an empty one, and with no function it waits`() {
        let empty = Self.run([instruction(.intInc), CodeItem([]), instruction(.codeMapPoints)])
        #expect(stackString(empty, .code) == "[ ( ) ]")
        let waiting = Self.run([CodeItem([IntItem(1)]), instruction(.codeMapPoints)])
        #expect(Self.errorKinds(waiting) == [.missingArgument])
        #expect(stackString(waiting, .code) == "[ ( 1 ) ]", "nothing is taken")
    }
}
