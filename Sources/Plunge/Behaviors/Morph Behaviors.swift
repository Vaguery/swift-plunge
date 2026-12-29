//
//  Morph Behaviors.swift
//  Plunge
//
//  The points along one shortest path of edits from a sequence to another
//  (2026-12-29; the path and its rule are in `EditPath.swift`). For strings and
//  for each vector type:
//
//  - `a b .xMorph` builds an iterator over the points, `a` first and `b` last;
//  - `a b k .xMorphNth` gives point k alone.
//
//  The maintainer asked for the iterator ("a walk instruction that takes two
//  items of the same type as starting points; it would be an interesting
//  iterator"). The `Nth` is what each emitted point records, so that a point
//  taken out of the loop has a crux that makes it without the loop, and it is
//  the blend of two sequences a search can write: the sequence k edits from
//  one answer toward another.
//

nonisolated extension Interpreter {

    /// The path between two sequences, or the refusal of a table over the limit.
    static func editPath<Element: Hashable>(
        _ first: [Element], _ second: [Element], _ label: PushInstruction
    ) throws(Refusal) -> EditPath {
        guard let path = EditPath(from: first, to: second) else {
            throw Refusal(editPathRefusal(label), kind: .sizeRefusal)
        }
        return path
    }

    /// What an instruction says when its edit table would be over the limit.
    static func editPathRefusal(_ label: PushInstruction) -> String {
        "\(label): the table of edits between the two is over the limit of \(IteratorItem.collectionLimit) cells"
    }

    /// `a b k .vecXMorphNth`: point k of the path from a to b, k held to the
    /// points there are, as `.vecXNth` holds an index. Each element keeps its
    /// origin: one matched in both is a's own, one inserted or substituted is b's.
    static func morphNthBehavior<V: VectorItem>(_ label: PushInstruction, _ type: V.Type) -> Behavior {
        Behavior.assembling(label, takes: V.self, V.self, IntItem.self,
                            gives: V.self) { a, b, k throws(Refusal) in
            let path = try editPath(a.value.map(V.key), b.value.map(V.key), label)
            let index = path.clamped(k.value)
            return Built(path.point(index, from: a.value, to: b.value),
                         members: path.origins(index, from: a.origins(0), to: b.origins(1)))
        }
        .described("Partway from one vector to another: `a b k .\(label)` gives a with the first k edits made of "
                   + "one shortest path of insertions, deletions and substitutions to b, k clamped to 0 through "
                   + "their number; the shared front and back are kept, and the edits are made from the left; "
                   + "refuses a table of edits over the size limit.")
    }

    /// `a b k .stringMorphNth`: as `morphNthBehavior`, by character.
    static let stringMorphNth_Behavior =
        Behavior.assembling(.stringMorphNth, takes: StringItem.self, StringItem.self, IntItem.self,
                            gives: StringItem.self) { a, b, k throws(Refusal) in
            let (first, second) = (Array(a.value), Array(b.value))
            let path = try editPath(first, second, .stringMorphNth)
            let index = path.clamped(k.value)
            return Built(String(path.point(index, from: first, to: second)),
                         members: path.origins(index, from: a.origins(0), to: b.origins(1)))
        }
        .described("Partway from one string to another: `s t k .stringMorphNth` gives s with the first k edits "
                   + "made of one shortest path of insertions, deletions and substitutions of a char to t, k "
                   + "clamped to 0 through their number; the shared front and back are kept, and the edits are "
                   + "made from the left; refuses a table of edits over the size limit.")

    /// `a b .xMorph`: an unplayed iterator over the points of the path from a to
    /// b, one a pass, a itself first and b itself last. An iterator, as the pairs
    /// are: the order is fixed and each point is worked out from the cursor and
    /// the path, so a pass delivers one within the step budget,
    /// `.iteratorSetCounter` goes straight to any point, and laps go round again.
    /// Two equal sequences have one point, so it always has something to emit; it
    /// refuses only a table of edits over the size limit.
    static func morphBehavior(_ label: PushInstruction, _ stack: PushStack, _ summary: String) -> Behavior {
        Behavior(label, requires: [.takes(stack), .takes(stack)], tags: [.fallible], behaviorClass: .operation,
                 body: .values { a, recording in
            // Written `a b`, so b arrives on top.
            var iterator = IteratorItem(kind: .morphing, origin: a[1], destination: a[0], body: nil, emits: true)
            guard iterator.source.path != nil else {
                return [Router(.error, ErrorItem(editPathRefusal(label), kind: .sizeRefusal, source: label)
                    .observed(by: label, recording))]
            }
            iterator.call = recording(iterator.reconstruction())
            return iteratorBuilt(iterator, by: label, recording)
        }, produces: .results([.iterator]))
        .described(summary)
    }

    static func vectorMorphBehavior(_ label: PushInstruction, _ stack: PushStack) -> Behavior {
        morphBehavior(label, stack,
                      "From one vector to another: `a b .\(label)` builds an unplayed iterator whose pass k emits a "
                      + "with the first k edits made of one shortest path of insertions, deletions and "
                      + "substitutions to b, a itself first and b last; refuses a table of edits over the size "
                      + "limit.")
    }

    static let stringMorph_Behavior =
        morphBehavior(.stringMorph, .string,
                      "From one string to another: `s t .stringMorph` builds an unplayed iterator whose pass k "
                      + "emits s with the first k edits made of one shortest path of insertions, deletions and "
                      + "substitutions of a char to t, s itself first and t last; refuses a table of edits over "
                      + "the size limit.")

    static let morphBehaviors: [PushInstruction: Behavior] = [
        .stringMorph: stringMorph_Behavior,
        .vecBoolMorph: vectorMorphBehavior(.vecBoolMorph, .vecBool),
        .vecIntMorph: vectorMorphBehavior(.vecIntMorph, .vecInt),
        .vecDoubleMorph: vectorMorphBehavior(.vecDoubleMorph, .vecDouble),
        .vecStringMorph: vectorMorphBehavior(.vecStringMorph, .vecString),
        .stringMorphNth: stringMorphNth_Behavior,
        .vecBoolMorphNth: morphNthBehavior(.vecBoolMorphNth, VecBoolItem.self),
        .vecIntMorphNth: morphNthBehavior(.vecIntMorphNth, VecIntItem.self),
        .vecDoubleMorphNth: morphNthBehavior(.vecDoubleMorphNth, VecDoubleItem.self),
        .vecStringMorphNth: morphNthBehavior(.vecStringMorphNth, VecStringItem.self)
    ]
}
