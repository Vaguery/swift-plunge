//
//  Exec Stack Family Tests.swift
//  PlungeTests
//
//  `.exec` holds what is about to run, not arguments, and it has two of the
//  stack family's fifteen: `.execFlush` and `.execStackDepth`.
//  `.execStackIsEmpty` was removed 2026-12-21, as true only when nothing was
//  left to run. Its twelve rearrangements (`.execDup`, `.execSwap`,
//  `.execPop` and the rest) were removed 2026-12-19: they were the last
//  instructions that took anything from `.exec`, and `.code`'s family does the
//  same jobs on code blocks that are arguments.
//

@testable import Plunge
import Testing

@Suite
struct ExecStackFamilyTests {

    @Test func `exec has Flush and its depth, and nothing else of the family`() {
        let onExec = Interpreter.stackFamily(for: .exec).keys.map(\.rawValue).sorted()
        #expect(onExec == ["execFlush", "execStackDepth"])
        #expect(Interpreter.stackFamily(for: .code).count == 15)
        for suffix in ["Dup", "DupItems", "DupTimes", "DeepDup", "Pop", "PopItems", "Rot", "Swap", "Shove",
                       "Yank", "YankDup", "DeleteAtDepth", "StackIsEmpty"] {
            #expect(PushInstruction(rawValue: "exec\(suffix)") == nil, "exec\(suffix)")
            #expect(PushInstruction(rawValue: "code\(suffix)") != nil, "code\(suffix)")
        }
    }

    /// The point of the removal: nothing in the language takes, reads or needs an
    /// item on `.exec`, so starving an instruction cannot make a function with a
    /// hole there.
    @Test func `no instruction asks for an item on exec`() {
        for (name, behavior) in Interpreter.language {
            #expect(behavior.staticNeeds[.exec] == nil, "\(name) needs .exec")
            #expect(!FunctionItem(bare: instruction(name)).holes.contains { $0.stack == .exec },
                    "\(name) starves into a hole on .exec")
        }
    }

    @Test func `execFlush still stops a program`() {
        let inty = Interpreter()
        inty.load(program: [IntItem(1), instruction(.execFlush), IntItem(2)])
        inty.run()
        #expect(stackString(inty, .int) == "[ 1 ]")
        #expect(inty.stacks[.exec]!.isEmpty)
    }
}
