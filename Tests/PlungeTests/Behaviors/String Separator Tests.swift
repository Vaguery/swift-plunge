//
//  String Separator Tests.swift
//  PlungeTests
//
//  The separator appends (2026-12-09): `.stringAppendComma`,
//  `.stringAppendNewline` and `.stringAppendSpace`, the common separators of
//  printed and file formats in one step.
//

@testable import Plunge
import Testing

@Suite
struct StringSeparatorTests {
    var inty = Interpreter.recordingProvenance()

    @Test func `the separator appends add their char to the top string, recorded`() {
        loadStrings(inty, strings: ["ab", "cd"])
        doThis(.stringAppendComma, to: inty)
        doThis(.stringAppendSpace, to: inty)
        doThis(.stringAppendNewline, to: inty)
        #expect((topItem(inty, .string) as? StringItem)?.value == "ab, \n")
        #expect(stackString(inty, .string).hasSuffix("\"cd\" ]"), "the string beneath is untouched")
        #expect(callString(topItem(inty, .string)).hasSuffix(".stringAppendNewline )"))
        // A separator taken out keeps a history that names the instruction that made it.
        doThis(.stringLast, to: inty)
        #expect(callString(topItem(inty, .char)) == "( \"\" .stringAppendNewline .stringFirst )")
    }

    @Test func `a separator append on an empty stack does nothing`() {
        doThis(.stringAppendNewline, to: inty)
        #expect(stackString(inty, .string) == "[ ]")
    }
}
