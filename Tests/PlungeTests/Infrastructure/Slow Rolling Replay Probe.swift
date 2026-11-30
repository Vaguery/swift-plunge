//
//  Slow Rolling Replay Probe.swift
//  PlungeTests
//
//  A probe, not a test (2026-11-29): replays the rolling of a history a search
//  saved because rolling it ran long (PlungeGP's `--slow-dump`), and times each
//  form built from it. Runs only when SLOW_ROLLING_DUMP names the saved
//  ItemArchive (the distilled item, then the original).
//

import Foundation
import Testing
@testable import Plunge

struct SlowRollingReplayProbe {

    static var dumpPath: String? { ProcessInfo.processInfo.environment["SLOW_ROLLING_DUMP"] }

    static func timed<T>(_ label: String, _ body: () -> T) -> T {
        let clock = ContinuousClock()
        let start = clock.now
        let result = body()
        print("\(label): \(clock.now - start)")
        return result
    }

    @Test(.enabled(if: dumpPath != nil))
    func `replay a saved slow rolling`() throws {
        let path = try #require(Self.dumpPath)
        let archive = try JSONDecoder().decode(ItemArchive.self, from: Data(contentsOf: URL(filePath: path)))
        let distilled = try #require(archive.items.first)
        print("distinct nodes: \(HistoryRewrite.postOrder(distilled).count)")
        var depth = 0
        var cursor = distilled
        while let first = cursor.call.first, !first.call.isEmpty { depth += 1; cursor = first }
        print("first-argument chain depth: \(depth)")
        print("distilled crux length: \(Self.timed("crux") { distilled.crux() }.count)")
        let crux = DistilledCrux(item: distilled, program: [], derived: [])
        print("rolled length: \(Self.timed("rolled") { crux.rolledProgram }.count)")
        let byProgram = Self.timed("program roller") { CruxCompression.rolledByIndex(distilled.crux()) }
        let writtenOut = CodeItem(byProgram).prettyProgram().count
        print("program-rolled length: \(byProgram.count), written out \(writtenOut) chars")
        // Replay both with the inputs and constants the history read.
        let program = distilled.crux()
        var bindings: [PushInstruction: any Item] = [:]
        var pending: [any Item] = program
        while let item = pending.popLast() {
            if let block = item as? CodeItem { pending.append(contentsOf: block.value) }
            if let token = item as? InstructionItem, token.value.isInput || token.value.isConstant,
               let read = token.readValue { bindings[token.value] = read }
        }
        func top(_ crux: [any Item]) -> String {
            let inty = Interpreter.recordingProvenance()
            inty.load(inputs: bindings.filter { $0.key.isInput }, constants: bindings.filter { $0.key.isConstant },
                      program: crux)
            inty.run(stepLimit: 100_000)
            let stack = PushStack.defaultStack(for: distilled) ?? .int
            return inty.stacks[stack]?.first?.pretty() ?? "nothing"
        }
        print("bindings: \(bindings.map { "\($0.key)=\($0.value.pretty())" }.sorted())")
        print("value \(distilled.pretty()); distilled crux replays \(top(program)); program-rolled \(top(byProgram))")
        print("program-rolled: \(CodeItem(byProgram).prettyProgram())")
        if ProcessInfo.processInfo.environment["SLOW_ROLLING_ABSTRACT"] != nil {
            let abstract = Self.timed("abstract") { crux.abstracted() }
            print("abstract: \(abstract.map { "\($0.template.count) items" } ?? "nil")")
        }
    }
}

/// A probe, not a test (2026-11-29): for every saved history in the folder
/// SLOW_ROLLING_DIGESTS names, a digest of each form built from it, so two
/// builds of the rollers can be checked to give the same forms.
struct SlowRollingDigestProbe {
    static var folder: String? { ProcessInfo.processInfo.environment["SLOW_ROLLING_DIGESTS"] }

    /// FNV-1a over the items as they would print, walking into code blocks
    /// without writing the whole program out: a history that edits code can
    /// hold shared blocks whose text is far too long to build. Stops after
    /// `budget` items and says so.
    static func digest(_ items: [any Item], budget: Int = 1_000_000) -> String {
        var hash = UInt64(14_695_981_039_346_656_037)
        func mix(_ text: String) {
            for byte in text.utf8 { hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211 }
        }
        var pending: [(items: [any Item], next: Int)] = [(items, 0)]
        var spent = 0
        while var top = pending.popLast(), spent < budget {
            guard top.next < top.items.count else {
                mix(")")
                continue
            }
            let item = top.items[top.next]
            top.next += 1
            pending.append(top)
            spent += 1
            if let block = item.exactly(CodeItem.self) {
                mix("(")
                pending.append((block.value, 0))
            } else {
                mix(item.prettyKey() + " ")
            }
        }
        return String(hash, radix: 16) + (spent >= budget ? " (capped)" : "") + " \(spent) items"
    }

    @Test(.enabled(if: folder != nil))
    func `digest every saved history's forms`() throws {
        let folder = URL(filePath: try #require(Self.folder))
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        for file in files {
            let archive = try JSONDecoder().decode(ItemArchive.self, from: Data(contentsOf: file))
            let distilled = try #require(archive.items.first)
            let crux = DistilledCrux(item: distilled, program: [], derived: [])
            let rolled = Self.digest(crux.rolledProgram)
            let abstract = crux.abstracted().map { Self.digest($0.template) } ?? "nil"
            let skeleton = crux.skeleton().map { Self.digest($0.template) } ?? "nil"
            print("digest \(file.lastPathComponent): rolled \(rolled), abstract \(abstract), skeleton \(skeleton)")
        }
    }
}
