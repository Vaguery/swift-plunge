//
//  EditPath.swift
//  Plunge
//
//  A shortest path of edits from one sequence to another, and the points along
//  it (2026-12-29). The `Morph` instructions are built on it: `a b .stringMorph`
//  is an iterator over the points, and `a b k .stringMorphNth` is one of them.
//

/// **One shortest path of edits from a sequence to another**: the points a first
/// sequence passes through as it is turned into a second by the fewest
/// insertions, deletions and substitutions of one element (the Levenshtein
/// distance). Point 0 is the first sequence, each point after is one edit on, and
/// the last is the second.
///
/// There are usually many shortest paths. This one is fixed:
///
/// - What the two share at the front, and then at the back, is kept, and only
///   what lies between is edited.
/// - The two are matched from the left. Read back from the end of the table
///   (Wagner and Fischer's), an insertion is taken before a deletion and a
///   deletion before a matched pair, so `abcd` is matched with the `zyxw` of
///   `zyxweeee`, not with its last four letters.
/// - The edits are made from the left.
///
/// So every point is a front part of the second sequence followed by a back part
/// of the first, and a `Cut` says where the two meet. The path from the second
/// to the first is another path, since its own left end changes first.
///
/// The table costs the product of the two lengths between the shared ends. It is
/// filled inside one step, so the step limit does not bound it;
/// `IteratorItem.collectionLimit` does, as it bounds every loop that runs inside
/// a step. Over that the path is `nil`, and the caller refuses.
///
/// A class, immutable, so that an iterator holds its path behind one reference:
/// an iterator is copied on every pass.
nonisolated final class EditPath: Sendable {

    /// Where a point is cut: it is the first `taken` elements of the second
    /// sequence followed by the first sequence's elements from `kept` on.
    struct Cut: Sendable, Equatable {
        let taken: Int
        let kept: Int
    }

    /// The cut of every point, the first sequence's (nothing taken, all kept)
    /// first. One more than the edit distance.
    let cuts: [Cut]

    /// For each element of the second sequence that a point can take, the
    /// position in the first of the element it was matched with, or -1 where it
    /// was inserted or substituted. A matched element is the first sequence's
    /// own, left where it was, so that is where its history is.
    let matches: [Int]

    /// The two strings' chars, when the path is between two strings. A pass of a
    /// morph builds its point from them, and taking a string apart into chars
    /// costs its length, so it is done once.
    let characters: (first: [Character], second: [Character])?

    /// The fewest edits between the two.
    var distance: Int { cuts.count - 1 }

    /// `index` held to the points there are, as `.stringNth` holds an index.
    func clamped(_ index: Int) -> Int { min(max(index, 0), distance) }

    /// The path from `first` to `second`, or `nil` when its table would hold more
    /// than `limit` cells.
    init?<Element: Hashable>(from first: [Element], to second: [Element],
                             limit: Int = IteratorItem.collectionLimit,
                             characters: (first: [Character], second: [Character])? = nil) {
        let (front, back) = Self.sharedEnds(first, second)
        let (rows, columns) = (first.count - front - back, second.count - front - back)
        let (cells, overflowed) = (rows + 1).multipliedReportingOverflow(by: columns + 1)
        guard !overflowed, cells <= limit else { return nil }
        // What lies between the shared ends, each distinct element as a number: the
        // table compares every pair, and two numbers compare faster than two
        // chars or two strings.
        var numbers: [Element: Int32] = [:]
        func numbered(_ part: ArraySlice<Element>) -> [Int32] {
            part.map { element in
                if let number = numbers[element] { return number }
                let number = Int32(numbers.count)
                numbers[element] = number
                return number
            }
        }
        let (from, to) = (numbered(first[front..<front + rows]), numbered(second[front..<front + columns]))
        let cost = Self.costs(from, to)
        let width = columns + 1

        // Read back from the end. Each edit is noted by where it ends: how much
        // of each sequence is behind it.
        var ends: [Cut] = []
        var matches = Array(0..<front) + [Int](repeating: -1, count: columns)
        var (row, column) = (rows, columns)
        while row > 0 || column > 0 {
            let here = cost[row * width + column]
            let end = Cut(taken: front + column, kept: front + row)
            if column > 0, here == cost[row * width + column - 1] + 1 {
                ends.append(end)
                column -= 1
            } else if row > 0, here == cost[(row - 1) * width + column] + 1 {
                ends.append(end)
                row -= 1
            } else {
                if from[row - 1] == to[column - 1] {
                    matches[front + column - 1] = front + row - 1
                } else {
                    ends.append(end)
                }
                (row, column) = (row - 1, column - 1)
            }
        }
        self.cuts = [Cut(taken: 0, kept: 0)] + ends.reversed()
        self.matches = matches
        self.characters = characters
    }

    /// The path between two strings, by char, keeping their chars.
    convenience init?(from first: String, to second: String, limit: Int = IteratorItem.collectionLimit) {
        let characters = (first: Array(first), second: Array(second))
        self.init(from: characters.first, to: characters.second, limit: limit, characters: characters)
    }

    /// How many elements the two share at the front, and then at the back of
    /// what is left.
    static func sharedEnds<Element: Equatable>(_ first: [Element], _ second: [Element]) -> (front: Int, back: Int) {
        let shorter = min(first.count, second.count)
        var front = 0
        while front < shorter, first[front] == second[front] { front += 1 }
        var back = 0
        while back < shorter - front, first[first.count - 1 - back] == second[second.count - 1 - back] { back += 1 }
        return (front, back)
    }

    /// Wagner and Fischer's table, by rows: the cell at `row * (to.count + 1) +
    /// column` is the fewest edits from the first `row` elements of `from` to the
    /// first `column` of `to`. The elements are numbers (see `init`), and the
    /// cells are reached through buffers: this loop is the whole cost of a path.
    static func costs(_ from: [Int32], _ to: [Int32]) -> [Int32] {
        let (rows, columns) = (from.count, to.count)
        let width = columns + 1
        var cost = [Int32](repeating: 0, count: (rows + 1) * width)
        cost.withUnsafeMutableBufferPointer { cell in
            for row in 0...rows { cell[row * width] = Int32(row) }
            for column in 0...columns { cell[column] = Int32(column) }
            guard rows > 0, columns > 0 else { return }
            to.withUnsafeBufferPointer { target in
                for row in 1...rows {
                    let element = from[row - 1]
                    let (above, here) = ((row - 1) * width, row * width)
                    for column in 1...columns {
                        let matched = cell[above + column - 1] &+ (element == target[column - 1] ? 0 : 1)
                        cell[here + column] = min(matched, min(cell[above + column], cell[here + column - 1]) &+ 1)
                    }
                }
            }
        }
        return cost
    }

    /// Point `index` of the path between the sequences it was made from: `first`
    /// with the first `index` edits made. `index` must be one of the points.
    func point<Element>(_ index: Int, from first: [Element], to second: [Element]) -> [Element] {
        let cut = cuts[index]
        return Array(second[..<cut.taken]) + first[cut.kept...]
    }

    /// Where each element of point `index` came from, given the two sequences'
    /// own element origins: a matched element and everything past the cut from
    /// the first, an inserted or substituted element from the second.
    func origins(_ index: Int, from first: [Origin], to second: [Origin]) -> [Origin] {
        let cut = cuts[index]
        var made: [Origin] = []
        made.reserveCapacity(cut.taken + first.count - cut.kept)
        for position in 0..<cut.taken {
            made.append(matches[position] >= 0 ? first[matches[position]] : second[position])
        }
        made.append(contentsOf: first[cut.kept...])
        return made
    }
}
