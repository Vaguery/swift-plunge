//
//  Transpose Behaviors.swift
//  Plunge
//
//  A flat collection read as rows, and taken column by column (2026-12-20,
//  #79), for the four vectors and strings.
//
//  The language has no nested vectors, so a table is a flat vector and a row
//  width a program knows. Six numbers that are three points, x then y, are
//  three rows of width 2:
//
//      xa ya
//      xb yb        [xa, ya, xb, yb, xc, yc] 2 .vecDoubleTranspose
//      xc yc          gives [xa, xb, xc, ya, yb, yc]
//
//  - **`v w .vecIntTranspose`** lays v out in rows of w elements and gives the
//    elements column by column.
//  - **`v w .vecIntIndicesByColumn`** gives the positions the transpose would
//    take them from, as a vector of ints: `[0, 2, 4, 1, 3, 5]` above. `Gather`
//    at those positions transposes, and it transposes any other collection that
//    runs in step with v the same way. `.vecIntGrade` of the positions is the
//    inverse, so gathering at the grade puts a transposed collection back.
//
//  **The int is the width of a row** (the maintainer's ruling, 2026-12-20; #79
//  proposed the number of rows). A program knows the width as a constant (a
//  point has two coordinates) where the number of rows changes with the input,
//  and `Chunks`, `Windows` and `ReduceChunks` each take a run length too.
//
//  **A last row that is short stays short.** Five elements in rows of 2 are
//
//      1 2
//      3 4          [1, 2, 3, 4, 5] 2 .vecIntTranspose gives [1, 3, 5, 2, 4]
//      5
//
//  and a column skips the places the last row does not have. So the result is
//  always a rearrangement of v: nothing is padded, dropped or refused. A width
//  below 1 counts as 1, as `Chunks` has it, and a width of 1 or of the whole
//  length or more leaves v as it is (one column, or one row).
//
//  With no remainder, transposing by the number of rows undoes it: six
//  elements transposed by 2 and then by 3 are back as they were. With a
//  remainder that does not hold, and the grade is the inverse.
//
//  `Transpose` takes v and w, as `Rotate` takes its own. `IndicesByColumn`
//  reads both and leaves them, as `Indices` and `IndicesOf` do.
//
//  Provenance: a transpose rearranges, so each element is the element that
//  went in, as a `Gather`'s and a sort's are.
//

nonisolated extension Interpreter {

    /// The positions of `count` elements laid out in rows of `width`, read
    /// column by column; a short last row is skipped where it has no element.
    static func columnOrder(_ count: Int, width: Int) -> [Int] {
        let width = max(1, width)
        guard width < count else { return Array(0..<count) }
        var positions: [Int] = []
        positions.reserveCapacity(count)
        for column in 0..<width { positions.append(contentsOf: stride(from: column, to: count, by: width)) }
        return positions
    }

    private static func transposeSummary(_ label: PushInstruction, _ v: String, _ elements: String) -> String {
        "Reads rows as columns: `\(v) w .\(label)` lays \(v) out in rows of w \(elements), the last row possibly "
        + "short, and gives the \(elements) column by column, skipping the places a short last row lacks; w below "
        + "1 counts as 1, and w of 1 or of the length or more leaves \(v) as it is."
    }

    private static func indicesSummary(_ label: PushInstruction, _ v: String, _ stack: PushStack) -> String {
        let elements = stack == .string ? "chars" : "elements"
        return "Pushes the positions `.\(stack.rawValue)Transpose` would take \(v)'s \(elements) from: "
        + "`\(v) w .\(label)` gives them as a vector of ints, leaving both \(v) and w; gathering at them "
        + "transposes, and gathering at their grade undoes it."
    }

    static func transposeBehavior<V: VectorItem>(_ label: PushInstruction, _ type: V.Type) -> Behavior {
        Behavior.assembling(label, takes: V.self, IntItem.self, gives: V.self) { v, w in
            let order = columnOrder(v.value.count, width: w.value)
            return Built(order.map { v.value[$0] }, members: Behavior.picked(order, from: v.origins()))
        }
        .described(transposeSummary(label, "v", "elements"))
    }

    static func indicesByColumnBehavior<V: VectorItem>(_ label: PushInstruction, _ type: V.Type) -> Behavior {
        Behavior.operation(label, reads: V.self, IntItem.self, gives: VecIntItem.self) { v, w in
            columnOrder(v.count, width: w)
        }
        .described(indicesSummary(label, "v", V.pushStack))
    }

    static let stringTranspose_Behavior =
        Behavior.assembling(.stringTranspose, takes: StringItem.self, IntItem.self, gives: StringItem.self) { s, w in
            let characters = Array(s.value)
            let order = columnOrder(characters.count, width: w.value)
            return Built(String(order.map { characters[$0] }), members: Behavior.picked(order, from: s.origins()))
        }
        .described(transposeSummary(.stringTranspose, "s", "chars"))

    static let stringIndicesByColumn_Behavior =
        Behavior.operation(.stringIndicesByColumn, reads: StringItem.self, IntItem.self,
                           gives: VecIntItem.self) { s, w in
            columnOrder(s.count, width: w)
        }
        .described(indicesSummary(.stringIndicesByColumn, "s", .string))

    static let transposeBehaviors: [PushInstruction: Behavior] = [
        .vecBoolTranspose: transposeBehavior(.vecBoolTranspose, VecBoolItem.self),
        .vecIntTranspose: transposeBehavior(.vecIntTranspose, VecIntItem.self),
        .vecDoubleTranspose: transposeBehavior(.vecDoubleTranspose, VecDoubleItem.self),
        .vecStringTranspose: transposeBehavior(.vecStringTranspose, VecStringItem.self),
        .stringTranspose: stringTranspose_Behavior,
        .vecBoolIndicesByColumn: indicesByColumnBehavior(.vecBoolIndicesByColumn, VecBoolItem.self),
        .vecIntIndicesByColumn: indicesByColumnBehavior(.vecIntIndicesByColumn, VecIntItem.self),
        .vecDoubleIndicesByColumn: indicesByColumnBehavior(.vecDoubleIndicesByColumn, VecDoubleItem.self),
        .vecStringIndicesByColumn: indicesByColumnBehavior(.vecStringIndicesByColumn, VecStringItem.self),
        .stringIndicesByColumn: stringIndicesByColumn_Behavior
    ]
}
