# Collections

Work with vectors and strings as wholes: combine them element by element, pick
elements out by a mask or by their positions, sort, count, cut into pieces, and
convert.

## Overview

The four vector types (`.vecBool`, `.vecInt`, `.vecDouble`, `.vecString`) and
strings share most of their instructions: the name says the container first
(`.vecIntSort`, `.stringSort`), and close analogues differ only by type. This
article covers the operations on a collection as a whole. Taking elements out
and putting them in is on each type's reference page; applying a function to
each element is in <doc:Functions>.

A name written here with an X, as in `.vecXSort`, stands for one instruction for
each vector type (`.vecIntSort`, `.vecStringSort` and so on). A bare ending such
as `Rotate` stands for every instruction that ends that way.

**On the order of arguments.** Two rules cover everything on this page, and
they are the same two as everywhere else in the language:

- When two collections are combined, write them in the order of the operation:
  `a b .vecIntSubtract` is a − b, element by element. The last one written is
  on top of the stack.
- When something chooses from a collection, write the collection first and the
  chooser last: an index (`v i .vecIntNth`), a mask (`v m .vecIntKeepWhere`), a
  vector of positions (`v p .vecIntGather`), a vector of counts
  (`v c .vecIntReplicate`).

A chooser that is a vector (a mask, positions, counts) is only read: the
instruction takes the collection and leaves the chooser on its stack, ready to
be used on another collection.

## Element by element

Many scalar instructions have a form that works on a whole collection. There
are three ways one can: on two collections, on a collection and one value, and
on a collection alone. Each gives, for every element, what the scalar
instruction gives for that element, and refuses where the scalar would,
naming the element's index.

### Two collections

`.vecIntAdd`, `.vecIntSubtract`, `.vecIntMultiply`, `.vecIntQuot` and
`.vecIntMod` combine two vectors of ints element by element, as the scalar
instructions combine two ints; `.vecDoubleAdd` and its siblings do the same for
doubles, with `.vecDoubleDivide`. `.vecBoolAnd`, `.vecBoolOr` and `.vecBoolXor`
combine vectors of bools. `.vecIntDot` and `.vecDoubleDot` give the dot product.

`a b .vecIntMaxPairwise` keeps the larger of each pair of elements, and
`.vecIntMinPairwise` the smaller, with the same two for doubles. Their names
end in `Pairwise` because the bare name is taken: `.vecIntMax` is the one
greatest element of a vector.

The two collections must have the same length, and the second is found by its
length: see *How the second vector is found*, below.

### Every element and one value

`v k .vecIntAddInt` adds one int to every element, and `.vecIntSubtractInt`,
`.vecIntMultiplyInt`, `.vecIntQuotInt` and `.vecIntModInt` do the rest of the
arithmetic. Doubles have the same five, with `Divide` for `Quot`
(`.vecDoubleMultiplyDouble`), and vectors of bools have `.vecBoolAndBool`,
`.vecBoolOrBool` and `.vecBoolXorBool`. The value's type ends the name. So a
vector can be scaled or shifted without a second vector of constants as long as
itself.

`v k .vecIntMaxInt` keeps the larger of every element and one int, and
`.vecIntMinInt` the smaller, so `v 0 .vecIntMaxInt` raises every negative
element to zero; doubles have `.vecDoubleMaxDouble` and `.vecDoubleMinDouble`.

### Every element by itself

`.vecIntAbs` and `.vecDoubleAbs` take the absolute value of every element, as
`.intAbs` and `.doubleAbs` take one number's. Every instruction that gives one
int or one double another has such a form: `.vecIntNegate` and `.vecIntSign`,
and for doubles `Negate`, `Sign`, `Sqrt`, `Exp`, `Log`, `Floor`, `Ceil` and
`Round` (`.vecDoubleCeil`). `.vecBoolNot` negates every bool. Each is a map with
its function already chosen: `.doubleCeil` followed by `v .vecDoubleMap` gives
the same vector.

### Comparisons

A comparison made element by element gives a vector of bools, and its name ends
in `Each`, since the bare name compares the wholes (`.vecIntGT` compares two
vectors). `.vecXEqEach` compares two vectors, and ints, doubles and strings
also have `LTEach`, `GTEach`, and `LTEEach` and `GTEEach` for "at most" and "at
least". Two strings compare char by char with `.stringEqEach` and the same
four.

To compare every element with one value, `v k .vecIntGTInt` gives whether each
element is greater than k. There are five such comparisons: `EqInt`, `LTInt`,
`GTInt`, and `LTEInt` and `GTEInt` for "at most" and "at least". Doubles
(`.vecDoubleGTEDouble`) and strings (`.vecStringEqString`) have the same five,
and `s c .stringEqChar` and its four kin compare a string's chars with one
char.

`.stringIsDigitEach` gives whether each char of a string is a digit, and
`.stringIsLetterEach`, `.stringIsWhitespaceEach`, `.stringIsUpperEach` and
`.stringIsLowerEach` ask the other questions a single char can be asked.
`.stringIsVowelEach` marks the vowels: a, e, i, o and u, in either case, with
or without accents. An é is a vowel; a y is not, and neither is a letter that
is not a plain vowel under its marks, such as ø or æ.

Like every comparison, these leave their arguments in place.

### Masks

A vector of bools made this way is a *mask*: it says which elements are meant.
`.vecBoolIndicesOfTrue` gives their positions, and `v m .vecIntKeepWhere` keeps
the elements of v where m is true, with a form for every collection
(`.stringKeepWhere` for a string's chars). The mask is found as a second vector
is: v is the top collection, and m is the first vector of bools, from the top of
`.vecBool` down, with as many elements as v. Keeping takes the collection and
leaves the mask, so one mask can be laid over several collections in turn.

Two more instructions use a mask the same way. `a b m .vecIntSelect` chooses
element by element between two vectors of one length: `a[i]` where m is true and
`b[i]` elsewhere, the one written first taken on true, as `.codeIf` takes its
first code block. `v x m .vecIntSetWhere` puts the one value x wherever m is
true. Both have a form for every collection.

All three are written with the collection first and the mask last, as
`v i .vecIntNth` puts the index last: what says *which* comes after what it
chooses from. The order only shows where the collection is itself a vector of
bools. There the mask is the top vector, and the collection is the first one
below it of the same length: `v m .vecBoolKeepWhere`.

### Positions

Positions can be had as a vector of ints, too. `.vecIntIndices` gives every
position of a collection, `[0, 1, …]`, and `v x .vecIntIndicesOf` gives every
position where x occurs, where `.vecIntIndexOf` gives only the first. A value
that is absent is nowhere: the result is an empty vector, not a refusal.

`v p .vecIntGather` takes the elements of v at the positions in p, in p's order:
`[10, 20, 30]` gathered at `[2, 0, 0]` is `[30, 10, 10]`. It is `.vecIntNth` at
every position at once, each position clamped into range as an index is, and it
has a form for every collection (`.stringGather` for a string's chars). Gathering
takes the collection and leaves the positions, so one vector of positions can
put several collections in the same order.

`v counts .vecIntReplicate` repeats each element by its own count:
`"abc" [2, 0, 1] .stringReplicate` is `"aac"`. Counts of 0 and 1 keep what a mask
keeps, and a count below zero gives no copies. The counts are found as a mask
is, the first vector of ints with as many elements as v, and are left in place.
`v n .vecIntReplicateInt` repeats every element n times (`"abc"` and 2 give
`"aabbcc"`), where `.vecIntRepeat` repeats the whole (`"abcabc"`). Both have a
form for every collection, and both refuse a result over the size limit.

`.vecIntGrade` gives the positions that would sort a collection: `[30, 10, 20]`
grades to `[1, 2, 0]`. Gathering a collection at its own grade sorts it, and
gathering another at that grade puts it in the first one's order, so
`names scores .vecDoubleGrade .vecStringGather` is the names in order of their
scores. `.vecIntRank` gives each element's place in the sorted order instead,
`[2, 0, 1]` for the same vector. Both take the collection, as `.vecIntSort`
does, order as the sorts order, and are stable: equal elements keep their order,
and no two share a rank.

### Looking up and counting several at once

`t p .vecStringIndexOfAll` looks up several values at once: for each element of
p, the position of its first occurrence in the table t. With a second table that
runs in step with the first, that is a join:
`prices names wanted .vecStringIndexOfAll .vecDoubleGather` is the price of each
name wanted. A value that is absent refuses the whole lookup, naming its index,
as `.vecStringIndexOf` refuses one. `t p .vecStringContainsEach` gives whether
each element of p occurs in t, a mask over p, so `.vecStringKeepWhere` can drop
the absent ones first. Both leave the table and the probes in place.

`v keys .stringOccurrencesOfAll` counts several values at once: for each element
of keys, how many times it occurs in v. `"banana"` counted for `"nab"` is
`[2, 3, 1]`. A key that is absent counts 0, so it never refuses, and the answer
is as long as the keys whatever v holds. Two counts over the same keys therefore
line up: the letters two words share, with repeats, are the sum of
`.vecIntMinPairwise` of their counts over one alphabet. `v .vecIntTally` is the
count of every number from 0 up to the largest element, with no keys to supply:
`[2, 0, 2, 2]` tallies to `[1, 0, 3]`. A negative element is not counted.

### How the second vector is found

**The second vector is found, not just taken.** Written `a b .vecIntAdd`, `b`
is the top vector and `a` is the **first vector below it with the same length**.
A vector of another length in between is passed over and left where it is:

```
[100, 200] [7] [1, 2] .vecIntAdd     →  .vecInt holds [101, 202] [7]
```

So two vectors of the same length can be combined even when a vector of
another length has landed between them.

If no vector below has the same length, the instruction misses: it refuses
with ``ErrorKind/notFound``, and the arithmetic still takes `b` (comparisons and
dot products read their vectors and leave them). A lone vector starves the
instruction. Arithmetic refuses as the scalar instruction does, on overflow or
division by zero, and its error names the index.

Comparisons follow the vector rules: every NaN is one value, greater than every
number. Bools order false before true, here and everywhere else (`.boolLT`,
`.vecBoolSort`).

## Order and position

- **Sort:** `.vecXSort` and `.stringSort` sort ascending, stably; NaN sorts
  last, false before true. For descending order, reverse afterward.
- **Where the extremes are:** `.vecIntIndexOfMax`, `.vecIntIndexOfMin` and their
  double and string siblings give the index of the first greatest or least
  element, leaving the vector.
- **The last occurrence:** `.vecXLastIndexOf` and `.stringLastIndexOf`, beside
  the first-occurrence `IndexOf`.
- **Rearrange:** `Rotate` (left by n, any sign), `Interleave` (a[0] b[0] a[1]
  …), and `Repeat` (the whole vector n times).

- **Shift:** `v x n .vecIntShift` moves every element n places toward the front.
  The first n fall off, and x fills the places left at the end, so the length
  stays the same: `[1, 2, 3, 4] 0 1` gives `[2, 3, 4, 0]`. A negative n moves
  the elements toward the back and fills the front. (`Rotate` brings the
  elements that fall off round to the other end instead.)
- **Pad:** `v x n .vecIntPadEnd` adds x at the end until there are n elements,
  and `.vecIntPadStart` adds it at the start: `"42" '0' 5 .stringPadStart` is
  `"00042"`. Padding never shortens, so a collection that already has n elements
  or more is left as it is.
- **Uninterleave:** `v .vecIntUninterleave` undoes an `Interleave`. It gives two
  results: the elements at even positions (0, 2, 4, …), and on top of them the
  elements at odd positions. A flat list of points `[x0, y0, x1, y1, …]` comes
  apart into the xs and the ys.

In `Shift` and the two pads, **the fill value is written before the number**:
`v x n`. On `.vecInt` both are ints, so n is the top int and x the one below it.

A shift by one sets each element beside its neighbor. Compare the result with
the original, element by element, and you have compared every element with the
next one:

```
"aabcc" "aabcc" ' ' 1 .stringShift .stringEqEach
  →  .vecBool holds [true, false, false, true, false]
```

The mask is as long as the string, so `.stringKeepWhere` can use it directly.

Rearranging keeps each element's history, so an element taken out of a sorted
vector replays as the element that went in.

## Counting and summing

- `.vecIntProduct` and `.vecDoubleProduct` (empty gives 1), beside the sums;
  `.vecIntMean` and `.vecDoubleMean` give a double and refuse an empty vector.
- `.vecIntPrefixSums` and `.vecDoublePrefixSums` give running totals.
- `.vecIntAdjacentDifferences` and `.vecDoubleAdjacentDifferences` go the other
  way: each element less the one before it, so `[1, 4, 9, 16]` gives
  `[3, 5, 7]`. The result is one shorter than the vector. The differences of a
  vector's running totals are the vector without its first element.
- `.vecXFrequencies` and `.stringFrequencies` give two results: the distinct
  elements in ascending order, then a vector of ints with how many times each
  occurs. Two strings are anagrams when their frequencies are equal.
- `a b .stringIntersect` and `a b .stringDifference` keep the chars of a that
  occur in b, or do not; `.stringIsSubset` tells whether all of them do. There
  is one of each for the four vectors, strings and code blocks. They ask only
  whether an element occurs in b at all, so one "l" in b accounts for every
  "l" in a.
- The same three with `Bag` on the end count the repeats, pairing elements off
  one for one: `"hello" "lo" .stringDifferenceBag` is `"hel"`, where
  `.stringDifference` gives `"he"`. The first occurrences are the ones paired
  off, so `.stringIntersectBag` keeps exactly what the difference removes.
  `a b .stringIsSubsetBag` tells whether no char occurs more often in a than in
  b: whether b has the letters to spell a.

## Questions about a whole collection

Three instructions ask a yes-or-no question about a collection and leave it
where it was. Each has a form for the four vectors and for strings.

- `.vecIntAllEqual`: is every element the same as the first?
- `.vecIntIsDistinct`: does no value occur twice? This is true exactly when
  `.vecIntDistinct` would remove nothing.
- `.vecIntIsSorted`: is it in ascending order? Equal neighbors are allowed, so
  `[1, 2, 2, 3]` is sorted. This is true exactly when `.vecIntSort` would change
  nothing. For strictly ascending, ask `IsSorted` and `IsDistinct` both.

An empty collection passes all three, and so does one with a single element:
there is no pair of elements to fail on.

## Ranges, digits and conversions

- `x n .vecIntFill` gives n copies of one value: `7 3` gives `[7, 7, 7]`. The
  value is written first and the count last, so on `.vecInt` the count is the
  top int. `c n .stringFill` does the same with a char.
- `a b .vecIntRange` counts from a toward b, leaving b out: `2 5` gives
  `[2, 3, 4]`, and `3 0` gives `[3, 2, 1]`. `a b s .vecIntRangeBy` steps by s,
  and refuses a step of 0 or one that goes the wrong way.
- `.vecIntFromInt` gives an int's decimal digits, most significant first
  (`-305` gives `[3, 0, 5]`); `.intFromVecInt` reads them back.
- `n b .vecIntFromIntBase` and `v b .intFromVecIntBase` do the same in any
  base from 2 up: `10 2` gives `[1, 0, 1, 0]`.
- A number too long for an int can be worked on as its digits.
  `a b .vecIntConvolve` multiplies two digit vectors as polynomials, with no
  carrying, and `v b .vecIntCarry` then brings every digit into range for the
  base, passing what is over to the place before. So 12 × 34 is
  `[1, 2] [3, 4] .vecIntConvolve`, which gives `[3, 10, 8]`, and
  `10 .vecIntCarry` makes that `[4, 0, 8]`. A carry out of the first place adds
  leading digits.
- `.vecIntFromStringDigits` reads a string of digits as their values (`"305"`
  gives `[3, 0, 5]`), and `.stringFromVecIntDigits` writes them back. Do not
  confuse these with `.vecIntFromString`, which gives the chars' codes
  (`[51, 48, 53]`). A char that is not one of 0 to 9, or an int outside 0 to 9,
  is refused, and the refusal names its index.
- `.vecStringLengths` gives the length of each string as a vector of ints, and
  leaves the strings in place.
- `.vecDoubleFromVecInt`, `.vecIntFromVecDouble` (truncating) and
  `.vecIntFromVecBool` (true is 1) convert whole vectors.
- A bool is `true` or `false` as a string, and `'1'` or `'0'` as a char. So
  `.stringFromVecBool` writes a vector of bools as a string of bits (`"101"`),
  and `.vecBoolFromString` reads one back; `.vecStringFromVecBool` and
  `.vecBoolFromVecString` do the same with the words. Reading is strict: any
  other string or char is refused, as text that is not a number is.
- Every conversion between two scalar types has a form like these, which
  converts each element of a collection: `.vecStringFromVecInt` gives each
  int's text, `.vecIntFromVecString` parses each string, and `.vecIntFromString`
  and `.stringFromVecInt` go between a string and its chars' codes. A form
  converts an element as its scalar does (`.intFromString`, `.charFromInt`), and
  where the scalar would refuse, it refuses and names the index of the element.

## Pieces

`v n .vecIntChunks` cuts a vector into consecutive pieces of n elements, the
last possibly shorter, and `v n .vecIntWindows` gives every run of n consecutive
elements, sliding by one. The pieces come as **one code block** on `.code`, to
walk with `.iteratorOverCodeRoot` or take apart with `.codeNthRoot`:

```
[1, 2, 3, 4, 5] 2 .vecIntChunks     →  .code holds ( [1, 2] [3, 4] [5] )
```

`.stringChunks` and `.stringWindows` give a vector of strings instead.

`v m .vecIntSplitAt` cuts where a mask says to, and gives its pieces the same
way. **A true marks the start of a piece**: the vector is cut just before each
element whose mask is true. The mask is found by length and left in place, as
for `KeepWhere`. With the mask of a string's capital letters, it splits
camelCase into words:

```
"oneTwoThree" .stringIsUpperEach .stringSplitAt
  →  .vecString holds ["one", "Two", "Three"]
```

(`.stringIsUpperEach` leaves the string where it was, so the split finds it
still on top.)

The first element always starts a piece, whatever its mask says, so no piece is
empty. To cut by a test of two neighbors instead of a mask, see `SplitWhere` in
<doc:Functions>.

Code blocks gain the root-level operations the vectors have: `.codeReverseRoot`,
`.codeFirstRoot`, `.codeLastRoot`, `.codeTakeRoot` and `.codeDropRoot`.

### Working with the pieces

Pieces arrive as a code block, and a code block's **root items** (the items
directly inside its outer parentheses) can be treated as a collection in their
own right.

- **Apply a function to each piece.** `c f .codeMapRoot` takes the topmost
  function with a hole and an output, and applies it to every root item of the
  type its first hole takes. The sum of each chunk, as a vector:

  ```
  .vecIntSum [1, 2, 3, 4, 5] 2 .vecIntChunks .codeMapRoot     →  .code holds ( 3 7 5 )
  .vecFromCode                                                 →  .vecInt holds [3, 7, 5]
  ```

  A root item of any other type **passes through unchanged**, so an increment
  mapped over `( 1 "a" 2 )` gives `( 2 "a" 3 )`. A nested code block counts as
  one item: the map does not reach inside it.
- **Apply a function at every depth.** `c f .codeMapPoints` is `.codeMapRoot`
  at every level of the code block, deepest first. The items of a nested code
  block are mapped, and then the nested block itself is offered to the
  function as one item:

  ```
  .intInc ( 1 ( 2 ( 3 ) ) ) .codeMapPoints                    →  .code holds ( 2 ( 3 ( 4 ) ) )
  .codeReverseRoot ( 1 ( 2 ( 3 4 ) ) 5 ) .codeMapPoints       →  .code holds ( 1 ( ( 4 3 ) 2 ) 5 )
  ```

  In the second line `( 3 4 )` is reversed first, and then the block that
  holds it. The outermost code block is not offered to the function, so the
  result is always a code block. See "Why the map over every depth works
  deepest first" below for the order, which matters.
- **Pick out the items of one type.** `.vecIntFromCodeItems` gives the root
  items that are ints, in order, as a vector, and skips everything else. There
  is one for each of the four vectors, and `.stringFromCodeItems` collects the
  chars. (`.vecFromCode` is stricter: it refuses a code block whose items are
  not all one type.)
- **Go the other way.** `.codeFromVecInt` gives a vector's elements as the root
  items of a code block: `[1, 2, 3]` becomes `( 1 2 3 )`. `.codeFromString` does
  the same with a string's chars. This is not `.vecIntQuote`, which wraps the
  whole vector as one item, `( [1, 2, 3] )`.
- **Choose and reorder.** `c p .codeGatherRoot` takes the root items at the
  positions in p, and `c m .codeKeepWhereRoot` keeps the ones where a mask is
  true. They follow `Gather` and `KeepWhere` exactly: the code block is taken,
  and the positions or the mask are left in place.
- **Rearrange.** `c n .codeRotateRoot`, `a b .codeInterleaveRoot`,
  `c n .codeChunksRoot` and `c n .codeWindowsRoot` do for root items what
  `Rotate`, `Interleave`, `Chunks` and `Windows` do for a vector's elements. The
  pieces of a code block are code blocks, so `( 1 2 3 ) 2 .codeChunksRoot` gives
  `( ( 1 2 ) ( 3 ) )`.
- **Ask which items are of one type.** `.codeIsIntEach` reads a code block,
  leaves it, and gives a mask: true where a root item is an int. There is one
  for each kind of value a code block can hold as a literal (`Bool`, `Int`,
  `Double`, `Char`, `String`, the four vectors, and `Code` for a nested code
  block), and `.codeIsInstructionEach` for instructions. Because the code block
  is left in place and the mask is as long as it is, `.codeKeepWhereRoot` can
  use the mask at once. This keeps a program's instructions and drops its
  literals:

  ```
  ( 1 .intDup 2 .intAdd ) .codeIsInstructionEach .codeKeepWhereRoot
    →  .code holds ( .intDup .intAdd )
  ```

### Why the map over every depth works deepest first

`.codeMapPoints` could have been built in either of two orders, and only one of
them is safe.

**The order it uses: deepest first.** The map goes to the bottom of the code
block, applies the function to the items there, rebuilds the block that held
them, and only then offers that block to the function. What an application
returns is put in place and never looked into. So the function is applied at
most once for each point of the code block it was given, and a code block has
at most 1,000 points. The map always ends.

**The order it must not use: top down.** That order applies the function to an
item and then maps whatever came back. It looks equivalent, and it is for a
function like `.intInc`. It is not for a function whose result holds something
of the type its own hole takes. Take a function that wraps a code block in
another, `x .codeWrap`, mapped over `( ( 1 ) )`:

```
top down (never built):
  apply to ( 1 )        →  ( ( 1 ) )
  enter the result, which holds a code block, ( 1 )
  apply to ( 1 )        →  ( ( 1 ) )
  enter the result, which holds a code block, ( 1 )
  …
```

The function is handed its own output without end, until the run's steps are
gone. A function that doubles its argument, `x .codeDup .codeConcat`, does stop
in that order, but only after it has been applied to every copy it made: the
work grows with the size of the results and not with the size of the code block
given. An evolved program would find such functions quickly, since wrapping and
doubling are one or two instructions.

Deepest first, the wrap is applied once to `( 1 )` and the map is done, with
`( ( ( 1 ) ) )`. The doubling function is as harmless. Mapped over
`( 1 )` nested twelve levels deep, it doubles the tree at each level until a doubling
would pass 1,000 points. That application gives no result (the limit applies
inside the function's own run), its block passes through unchanged, and the map
finishes with a few hundred points and no error.

Two limits back this up, and they apply to `.codeMapRoot` as well:

- Each application runs under the run's remaining steps, and a map refuses
  when they run out.
- Both maps add up the points and the weight of the result as they build it.
  When a code block of the result passes a size limit the map refuses there,
  without making the applications still to come. A map of 600 ints that turns
  each into a 1,000-element vector stops at the hundredth.

## From one collection to another

`a b k .vecIntMorphNth` gives the vector partway from a to b: a with the first k
edits made of one shortest path of edits to b. An edit inserts, deletes or
substitutes one element, and the fewest that turn a into b is their Levenshtein
distance. k is clamped, so 0 or less gives a, and anything past the last edit
gives b:

```
"abcd" "zyxwee" 2 .stringMorphNth    →  "zycd"
```

`a b .vecIntMorph` builds an iterator over every point of the path, a first and
b last (<doc:Iterators>):

```
"abcd" "zyxwee" .stringMorph .codeFromIterator
  →  .code holds ( "abcd" "zbcd" "zycd" "zyxd" "zyxw" "zyxwe" "zyxwee" )
```

Strings and the four kinds of vector have both. There are usually many shortest
paths, and these instructions always take the same one:

- What the two share at the front, and then at the back, is kept.
- Between those, the two are matched from the left: `abcd` is matched with the
  `zyxw` of `zyxwee`, and the `ee` is added after.
- The edits are made from the left.

So every point is a front part of b followed by a back part of a, and the path
from b to a is a different one, since its own left end changes first.

Each element of a point keeps its history. One that a and b share is a's own,
and one that was inserted or substituted is b's.

Finding the path costs the product of the two lengths between the shared ends,
and it is done inside one step, where the step limit can't bound it. Both
instructions refuse when that product is over 100,000.

## Rows and columns

There are no vectors of vectors, so a table is a flat vector plus a row width
that the program knows. Three points, each an x and a y, are six numbers in
three rows of width 2:

```
xa ya
xb yb        [xa, ya, xb, yb, xc, yc] 2 .vecDoubleTranspose
xc yc          →  [xa, xb, xc, ya, yb, yc]
```

`v w .vecIntTranspose` lays v out in rows of w elements and gives the elements
back column by column. **The int is the width of a row**, not the number of
rows: a program usually knows the width (a point has two coordinates), while
the number of rows changes with the input.

If the last row is short, it stays short, and a column skips the places that
row does not have:

```
1 2
3 4          [1, 2, 3, 4, 5] 2 .vecIntTranspose   →  [1, 3, 5, 2, 4]
5
```

So the result is always a rearrangement of v. Nothing is padded or dropped, and
a transpose never refuses. A width below 1 counts as 1.

Two instructions that take a function work on rows too (<doc:Functions>):
`v n f .vecIntReduceChunks` folds every row of n elements to one value, and
`a b f .vecIntOuter` builds a table, row by row, from every pair of a's and b's
elements.

`v w .vecIntIndicesByColumn` gives the positions instead of the elements:
`[0, 2, 4, 1, 3]` for the five elements above. It reads v and w and leaves both.
Positions are worth having for two reasons. `Gather` at those positions
transposes any other collection that runs in step with v. And `.vecIntGrade` of
the positions is the reverse rearrangement, so gathering at the grade puts a
transposed collection back the way it was.

## Points and directions

A point, or a direction, is a vector of doubles holding its coordinates. Four
instructions do the geometry that would otherwise take a handful of tokens each.

- `v .vecDoubleNorm` gives the length of v: `[3, 4]` gives 5. It leaves v where
  it was.
- `a b .vecDoubleDistance` gives the distance between two points. It leaves
  both, and pairs them by length as `.vecDoubleDot` does: b is the top vector,
  and a is the first one below it with the same number of elements.
- `a b .vecDoubleCross` is the cross product, paired the same way and leaving
  both. What it gives depends on the size. For two vectors of **two** elements
  it gives one double, a[0] × b[1] − a[1] × b[0], which is positive when b
  points counter-clockwise of a. That sign is the "does this path turn left?"
  test. For two vectors of **three** elements it gives the vector at right
  angles to both. Any other size is refused.
- `v .vecDoublePerp` turns a direction in the plane a quarter turn
  counter-clockwise: `[x, y]` becomes `[−y, x]`. It takes v, and refuses a
  vector that does not have exactly two elements.

## Size

Every instruction that builds something large (`Range`, `Repeat`, `Replicate`,
`Tally`, `Windows`, the pads, `Outer`) checks the size first and refuses, with ``ErrorKind/sizeRefusal``, before
building anything over the limit. See <doc:LimitsAndGuards>.

## See Also

- <doc:Functions>
- <doc:Iterators>
- <doc:SearchingTheStacks>
- <doc:VecIntInstructions>
- <doc:StringInstructions>
