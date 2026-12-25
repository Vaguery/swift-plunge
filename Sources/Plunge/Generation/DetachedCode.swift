//
//  DetachedCode.swift
//  Plunge
//
//  Code with nothing in it that names the program it came from.
//

/// **Code that can be moved: every constant written in as its value.**
///
/// A constant slot's token (`.constant3`) means something only beside the
/// constants it was written for. Code taken from one program and put into
/// another, a crux joined to a crux or grafted into a parent, carries its tokens
/// with it, and in the new program slot 3 may hold another value or none. That
/// is so wherever the token sits, and a token inside a function's body is the
/// easiest to miss: a function is data, kept in a constant slot or written into
/// the code, and its body runs only when something applies it.
///
/// Detaching writes each slot's token as the value the slot holds, at the top
/// level, in code blocks and in function bodies, however deep. The value a
/// substituted function holds is detached too.
///
/// **Which value.** The one `constants` binds: that is what the code does where
/// it stands. Failing that, the value the token read when its history was
/// recorded (``InstructionItem/readValue``), which a function derived in an
/// earlier program still has. A token with neither is left as it is and listed
/// in ``unbound``.
///
/// **What is left alone, and counted.**
/// - A slot that binds a code block: a block written into code is not the same
///   as a token that pushes one, so its token stays (``codeValued``).
/// - `.constantNth`, which chooses its slot when it runs: no one value can
///   stand for it, and the code still needs the constants it was written for
///   (``computedLookups``).
/// - Input tokens: every program of a problem has the same inputs.
///
/// **Marks.** With `plainMarks`, a stand-in (`«observed .intStackDepth: 4»`)
/// is written as the plain value it stands for (``Item/plainLiteral``): the mark
/// is true of the run that made it and of no other. Without it stand-ins are
/// left as they are.
public nonisolated struct DetachedCode: Sendable {
    /// The code, its constants written in.
    public let program: [any Item]
    /// Slot tokens left in place because nothing gave them a value, each once, in
    /// the order met.
    public let unbound: [PushInstruction]
    /// How many slot tokens were left because their slot binds a code block.
    public let codeValued: Int
    /// How many `.constantNth` the code holds.
    public let computedLookups: Int

    /// Whether the code now names no constant slot at all, so it means the same
    /// beside any constants.
    public var isWhole: Bool { unbound.isEmpty && codeValued == 0 && computedLookups == 0 }

    /// `program` with each constant slot's token written as its value.
    public init(_ program: [any Item], constants: [PushInstruction: any Item], plainMarks: Bool = false) {
        var walk = Walk(constants: constants, plainMarks: plainMarks)
        self.program = walk.detached(program)
        unbound = walk.unbound
        codeValued = walk.codeValued
        computedLookups = walk.computedLookups
    }

    private struct Walk {
        let constants: [PushInstruction: any Item]
        let plainMarks: Bool
        var unbound: [PushInstruction] = []
        var codeValued = 0
        var computedLookups = 0
        /// The slots whose values are being written in, outermost first.
        var expanding: Set<PushInstruction> = []

        mutating func detached(_ items: [any Item]) -> [any Item] {
            var result: [any Item] = []
            result.reserveCapacity(items.count)
            for item in items { result.append(detached(item)) }
            return result
        }

        mutating func detached(_ item: any Item) -> any Item {
            if let token = item.exactly(InstructionItem.self) { return written(token) }
            if let block = item.exactly(CodeItem.self) {
                var rebuilt = CodeItem(detached(block.value))
                rebuilt.call = block.call
                return rebuilt
            }
            if let function = item.exactly(FunctionItem.self) { return function.withBody(detached(function.value)) }
            if plainMarks, item.exactly(StandInItem.self) != nil { return detached(item.plainLiteral) }
            return item
        }

        /// A token as detached code holds it: a slot's token as the slot's value.
        private mutating func written(_ token: InstructionItem) -> any Item {
            let name = token.value
            if name == .constantNth { computedLookups += 1 }
            guard name.isConstant else { return token }
            // A function that names its own slot in its body, however far down, has
            // no value that can be written there.
            guard !expanding.contains(name), let value = constants[name] ?? token.readValue else {
                if !unbound.contains(name) { unbound.append(name) }
                return token
            }
            if value.exactly(CodeItem.self) != nil {
                codeValued += 1
                return token
            }
            // The value as a literal: a slot's value has no history of its own. One
            // that is a function may name slots in its body.
            var literal = Interpreter.constantValue(value)
            literal.call = []
            guard let function = literal.exactly(FunctionItem.self) else { return literal }
            expanding.insert(name)
            defer { expanding.remove(name) }
            return function.withBody(detached(function.value))
        }
    }
}
