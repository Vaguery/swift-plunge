//
//  ProgramForm.swift
//  Plunge
//
//  The abstract and skeleton keys of a crux, read straight off its distilled
//  program rolled as a program (2026-11-30, PlungeGP's D9).
//

/// **A crux's abstract or skeleton form, read off its rolled program.**
///
/// ``AbstractCrux`` is built on the crux's history: it rolls the history's
/// repeated passes (`HistoryRewrite.foldedPass`), then writes the result out as
/// a tree with holes, which gives it the subtrees construction cuts and extends.
/// Where only the form's identity is wanted (which cruxes share a structure),
/// this is the cheaper route. It rolls the distilled program itself
/// (`CruxCompression.rolledByIndex`, which only ever shortens it and also rolls
/// passes that differ by an index), and puts holes in that program directly:
///
/// - **every constant becomes a hole:** each constant slot (one hole per
///   distinct slot), each value distilling put in place of constant work, and
///   each literal, a loop's count among them;
/// - **inputs stay in place** in the abstract form, as instructions, and are
///   holes too in the skeleton form (one hole per distinct slot);
/// - **bookkeeping stays as it is:** the depth before a yank, the count before a
///   query's clean-up pops (`.xPopItems`), and index rolling's
///   ``CruxCompression/loopKey``;
/// - **a value used twice is written once,** as the program builds it once and
///   copies it with dup or yank; a tree would write it twice.
///
/// Holes inside a loop's body are marked there. The key prints like an abstract
/// crux's key, `«fn (int, int) -> int: .input0 $0 .intAdd»`, but the two are not
/// interchangeable: they roll differently and write reuse differently. Nothing
/// is replayed, so a roll that changed what the crux computes (rare) changes
/// only which key it gets.
public nonisolated struct ProgramForm: Sendable {
    /// The rolled program, with a marker at each hole (as ``AbstractCrux/template``).
    public let template: [any Item]
    /// The stack each hole takes its filler from, by hole number; nil where a
    /// constant or input read no value to tell it by.
    public let holeStacks: [PushStack?]
    /// The stack the result rests on.
    public let output: PushStack

    /// The form's printed key: cruxes that differ only in their constants (and,
    /// in a skeleton, their inputs) share it.
    public var key: String {
        let signature = holeStacks.map { $0?.tag ?? "?" }.joined(separator: ", ")
        return "«fn (\(signature)) -> \(output.tag): \(AbstractCrux.printed(template))»"
    }

    /// The form of `program`, whose result rests on `output`: rolled, then holes
    /// put in; inputs too if `inputHoles`.
    public init(rolling program: [any Item], output: PushStack, inputHoles: Bool) {
        var writer = Writer(inputHoles: inputHoles)
        template = writer.write(CruxCompression.rolledByIndex(program))
        holeStacks = writer.holeStacks
        self.output = output
    }

    /// Puts holes in a program, left to right, into code blocks too.
    private struct Writer {
        let inputHoles: Bool
        var holeStacks: [PushStack?] = []
        /// The hole each slot already has.
        var slotHoles: [PushInstruction: Int] = [:]

        mutating func write(_ items: [any Item]) -> [any Item] {
            items.indices.map { index in
                let item = items[index]
                if let block = item.exactly(CodeItem.self) { return CodeItem(write(block.value)) }
                let next = index + 1 < items.count ? items[index + 1] : nil
                return hole(for: item, before: next) ?? item
            }
        }

        /// The marker that replaces `item`, or nil if it stays.
        mutating func hole(for item: any Item, before next: (any Item)?) -> (any Item)? {
            if let token = item.exactly(InstructionItem.self) {
                let dependence = CruxDependence.token(token.value)
                guard dependence.contains(.constant) || (inputHoles && dependence.contains(.input)) else {
                    return nil
                }
                if let number = slotHoles[token.value] { return AbstractCrux.marker(number) }
                let number = place(token.readValue.flatMap(PushStack.defaultStack(for:)))
                slotHoles[token.value] = number
                return AbstractCrux.marker(number)
            }
            if let standIn = item.exactly(StandInItem.self) {
                guard standIn.reason == .distilled else { return nil }
                return AbstractCrux.marker(place(PushStack.defaultStack(for: standIn.value)))
            }
            if item is FunctionItem || Self.isBookkeeping(item, before: next) { return nil }
            return AbstractCrux.marker(place(PushStack.defaultStack(for: item)))
        }

        mutating func place(_ stack: PushStack?) -> Int {
            holeStacks.append(stack)
            return holeStacks.count - 1
        }

        /// Whether `item` is a literal the crux's own writing put there: a yank's
        /// depth, a clean-up's count, or the fixed key an index loop binds.
        static func isBookkeeping(_ item: any Item, before next: (any Item)?) -> Bool {
            guard let value = item.exactly(IntItem.self)?.value else { return false }
            if value == CruxCompression.loopKey { return true }
            guard let name = next?.exactly(InstructionItem.self)?.value.rawValue else { return false }
            return name.hasSuffix("Yank") || name.hasSuffix("YankDup") || name.hasSuffix("PopItems")
        }
    }
}

nonisolated extension DistilledCrux {
    /// The abstract form read off the rolled program: constants as holes, inputs
    /// in place. See ``ProgramForm``. Nil when the result's stack is unknown.
    public var abstractForm: ProgramForm? {
        PushStack.defaultStack(for: item).map { ProgramForm(rolling: program, output: $0, inputHoles: false) }
    }

    /// The skeleton form read off the rolled program: constants and inputs both
    /// holes. See ``ProgramForm``. Nil when the result's stack is unknown.
    public var skeletonForm: ProgramForm? {
        PushStack.defaultStack(for: item).map { ProgramForm(rolling: program, output: $0, inputHoles: true) }
    }
}
