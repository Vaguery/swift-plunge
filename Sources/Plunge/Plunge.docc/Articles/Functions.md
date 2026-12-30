# Functions: Map, Filter and Reduce

Apply a function to every element of a vector or string, keep the elements a
function approves of, or fold them into one value.

## Overview

A **function** is an item on the `.function` stack: a body with typed **holes**.
Filling every hole gives a runnable program. A function is data: met on `.exec`,
it comes to rest on `.function`, as a code block comes to rest on `.code`, and
nothing runs it except an instruction that applies it.

A code block can already be run on each element of a collection (see
<doc:Iterators>). A function adds one thing a code block lacks: it says what it
needs. Its holes are typed, so an instruction looking for something to apply can
tell which functions on the stack would do the job, and take the first that
fits.

**Where does the function go?** Functions have a stack of their own, so a
function can be written anywhere before the instruction that uses it, and the
other arguments keep their usual order among themselves. The examples here
write the function first: `.intAdd 10 [1, 2, 3] .vecIntMap`.

A function prints as a signature and a body: `«fn (int) -> int: $0 2 .intAdd»`
takes one `int` and gives one. The signature lists the holes' stacks, then the
stack the result lands on, each by its short tag (`str` for `.string`, `dbl` for
`.double`, `fn` for `.function`). In the body each hole is written `$0`, `$1`
and so on, in the signature's order, so this function adds 2 to its argument.

## Where functions come from

Functions come from two places.

**Starvation.** An instruction that comes up short for arguments records its
missing-arguments error, as always, and is also put on `.function` as a *bare*
function: the instruction alone, whose holes are the arguments it wanted.
Nothing it found is bound into it or taken. `.intAdd` on an empty `.int` leaves
`«fn (int, int) -> int: $0 $1 .intAdd»`. How a function was made is not part
of its value: a bare function equals a derived one with the same body, holes
and output, and prints the same. Every instruction does this, the ones that
copy and reorder a stack included, so `.intDup` and `.intSwap` reach
`.function` too.

**`.codePushAllFunctions`.** It takes a code block from `.code` and runs it in a
sandbox, supplying a placeholder for every argument an instruction is missing.
Every item the code block makes from a placeholder becomes a function, with a
hole where the placeholder was:

```
( 2 .intAdd .intMultiply ) .codePushAllFunctions
    →  .function holds «fn (int, int) -> int: $0 $1 2 .intAdd .intMultiply»
                       «fn (int) -> int: $0 2 .intAdd»
```

The code block made two items from placeholders, a sum and then a product, so it
yields two functions, and the one made last is on top.

Four things are worth knowing about a derivation:

- **One hole can sit in several places.** `( .intDup .intMultiply )` yields
  `«fn (int) -> int: $0 .intDup .intMultiply»`, which squares its one
  argument.
- **An instruction with two results gives two functions.** `a b .intDivMod`
  divides once and gives the quotient and then the remainder, so
  `( 10 .intDivMod )` yields a function for each, the remainder's on top. A
  *bare* `.intDivMod`, shelved by starvation, is one function, and its output
  is the last result: the remainder.
- **It runs the code block once**, so it follows only the branch its
  placeholders take. A code block that chooses with `.codeIf` yields the branch
  it ran, not the choice.
- **It is paid for.** A code block whose derivation runs too long yields nothing
  and leaves one error, and errors the code block raises inside the sandbox stay
  there. A run pays in steps for deriving a code block the first time it
  converts one with those contents; later copies cost nothing more.

## Applying a function

`.vecIntMap`, `.vecIntFilter`, `.vecIntReduce`, their siblings for the other
vector types, and `.stringMap`, `.stringFilter` and `.stringReduce` each take a
collection and the **topmost function on `.function` that fits** the job:

- **map** needs a hole of the element's type and a value a collection can hold;
- **filter** needs a hole of the element's type and a bool;
- **reduce** needs two holes of the element's type and a value of that type.

Every starved instruction lands on `.function`, so the function on top is often
the wrong shape for the job. Taking the first that fits, instead of whatever is
on top, lets a suitable one further down be used.

The element fills the function's first hole of its type. For reduce, the running
value fills the first and the next element the second: a left fold from the
first element. **Every other hole is filled from the top of the program's own
stacks**, read and left in place, so every element sees the same values:

```
.intAdd 10 [1, 2, 3] .vecIntMap     →  .vecInt holds [11, 12, 13], and 10 is still on .int
```

Here `.intAdd` starved and became a function with two int holes. The map gave
each element to the first hole, and filled the second from the 10 on `.int`.
Two or more such holes of one type take the top items of that stack in the
order they were written, as `.functionApply` takes them: with `10 100` on
`.int`, the earlier hole gets 10 and the later one 100.

**An instruction's own arguments are never fillers**, whether it takes them or
reads them and leaves them. A search such as `.vecIntOccurrencesWhere` leaves
its vector on `.vecInt`, and a hole of that type is filled from below it:

```
.vecIntContains [1, 2] [2, 3, 2] .vecIntOccurrencesWhere     →  .int holds 2
```

`.vecIntContains` starved and became a function with a vector hole and an int
hole. The search gave each element of `[2, 3, 2]` to the int hole and filled the
vector hole with `[1, 2]`, the vector below its own, and two of the elements are
in `[1, 2]`. A program that wants the collection itself in the hole duplicates
it first, with `.vecIntDup`.

Each application runs the filled function in a sandbox, which sees the
program's inputs and constants. Its **result** is the top of the function's
output stack afterward. An application that leaves nothing there passes its
element through (map), drops it (filter) or keeps the running value (reduce). A
map's results must all be one type, or the map is refused. An empty collection
maps to an empty collection of the type the function gives, the type a full
one would map to.

```
( 2 .intMultiply ) .codePushAllFunctions [1, 2, 3] .vecIntMap     →  .vecInt holds [2, 4, 6]
( 2 .intMod 0 .intEq ) .codePushAllFunctions [1, 2, 3, 4] .vecIntFilter     →  .vecInt holds [2, 4]
( .intAdd ) .codePushAllFunctions [1, 2, 3, 4] .vecIntReduce     →  .int holds 10
```

## More jobs for a function

The same choice of the topmost function that fits serves more instructions,
each over the four vector types and strings. What fits depends on the job:

| Job | Instructions | The function needs |
|---|---|---|
| map | `Map` | a hole of the element's type; a bool, int, double, string or char |
| filter, predicate | `Filter`, the searches and cuts below | a hole of the element's type; a bool |
| fold | `Reduce`, `Scan` | two holes of the element's type; a value of that type |
| seeded fold | `Fold` | a hole of its own value's type and a hole of the element's type |
| zip | `Zip` | two holes of the element's type; a value a collection can hold |
| neighbors | `ZipAdjacent` | two holes of the element's type; a value a collection can hold |
| neighbor test | `SplitWhere` | two holes of the element's type; a bool |
| fold of each run | `ReduceChunks` | two holes of the element's type; a value of that type |
| seeded fold of each run | `FoldChunks` | as `Fold`, and its value must be one a collection can hold |
| every pair | `Outer` | two holes of the element's type; a value a collection can hold |
| key | `SortBy`, `MinBy`, `MaxBy` | a hole of the element's type; a bool, int, double, string or char |
| map over a code block | `.codeMapRoot` | a hole and a value, of any types (<doc:Collections>) |
| map over every depth of a code block | `.codeMapPoints` | as `.codeMapRoot`; deepest first (<doc:Collections>) |

- **Zip** applies the function to matching elements of two collections of the
  same length: `a b f .vecIntZip` puts a[i] and b[i] in its first two holes. As
  for the element-by-element operations (<doc:Collections>), `b` is the top
  vector and `a` the first one below it with the same length.
- **`.functionZip`** zips two collections that need not be of one type, and
  the function names them. It takes the topmost function whose value a
  collection can hold and which has two holes of an element's type (bool, int,
  double, string or char); the first two such holes say which stacks the
  collections are on. A char and an int ask for a string and a vecInt:

  ```
  ( .stringFromChar .stringRepeat ) .codePushAllFunctions "abc" [1, 2, 3] .functionZip
      →  .vecString holds ["a", "bb", "ccc"]
  ```

  The first hole's collection is the top of its stack, and the second hole's
  is the topmost one of the same length on its own stack. When the two holes
  are of one type it is that type's `Zip`: `a b f .functionZip` puts a[i] in
  the first hole. Any other hole is read from the stacks and left, as for map.
  Two empty collections give an empty collection of the function's value's
  type.
- **ZipAdjacent** is a zip of a collection with itself, one place along. It
  applies the function to each element and the next one, so
  `v f .vecIntZipAdjacent` gives f(v[0], v[1]), f(v[1], v[2]) and so on. The
  earlier element goes in the first hole.

  ```
  .intSubtract [1, 4, 9, 16] .vecIntZipAdjacent     →  .vecInt holds [-3, -5, -7]
  .intLT [1, 4, 2, 2] .vecIntZipAdjacent            →  .vecBool holds [true, false, false]
  ```

  There is one result for each pair of neighbors, so **the result is one
  shorter than v**. That matters if you mean to use it as a mask: a mask of
  three bools does not fit a vector of four, and `.vecIntKeepWhere` will miss.
  When you want a mask as long as the collection, shift a copy by one and
  compare element by element instead (`.vecIntShift` in <doc:Collections>). A
  collection with fewer than two elements has no neighbors, and gives an empty
  collection of the function's value's type.
- **SplitWhere** cuts a collection between two neighbors wherever a test of the
  two holds, and gives the pieces. `v f .vecIntSplitWhere` with `.intGT` cuts
  wherever an element is greater than the next, which leaves the ascending
  runs:

  ```
  .intGT [1, 2, 5, 3, 4, 1] .vecIntSplitWhere     →  .code holds ( [1, 2, 5] [3, 4] [1] )
  ```

  The pieces come as `Chunks` gives them: a vector's pieces as one code block
  of vectors on `.code`, and a string's pieces as a vector of strings. No piece
  is ever empty. An empty collection gives no pieces, and a single element
  gives one.
  When you already have a mask that says where each piece starts,
  `v m .vecIntSplitAt` makes the same kind of cut without a function
  (<doc:Collections>).
- **Scan** folds as reduce does, keeping every running value:
  `.intAdd` scanned over `[1, 2, 3, 4]` gives `[1, 3, 6, 10]`.
- **ReduceChunks** folds each run of n elements to one value, as reduce folds a
  whole collection: `v n f .vecIntReduceChunks`. If you read v as rows of n, it
  gives the fold of every row.

  ```
  .intAdd [1, 2, 3, 4, 5, 6] 2 .vecIntReduceChunks     →  .vecInt holds [3, 7, 11]
  ```

  A last run that is short is folded as it is, and n below 1 counts as 1, as
  for `Chunks`.
- **FoldChunks** is the same with a seed, as `Fold` is to `Reduce`:
  `seed v n .vecIntFoldChunks`. Every run is folded starting from the one seed,
  so the values may be of another type than the elements. This sums the codes
  of each pair of chars:

  ```
  ( .intFromChar .intAdd ) .codePushAllFunctions 0 "abcd" 2 .stringFoldChunks     →  .vecInt holds [195, 199]
  ```

  The function and the seed are found as `Fold` finds them. When the seed is an
  int too, n is the top int and the seed is the one below it.
- **Outer** applies the function to every pair: each element of one collection
  with each element of another. `a b f .vecIntOuter` puts a's element in the
  first hole and b's in the second, where b is the top vector and a the next
  one below it. Unlike zip, the two need not be the same length.

  ```
  .intMultiply [1, 2, 3] [1, 10] .vecIntOuter     →  .vecInt holds [1, 10, 2, 20, 3, 30]
  ```

  The result is flat, and goes **row by row**: all of a[0]'s pairs, then all of
  a[1]'s. So it is a table whose rows are as wide as b, and that width is what
  `Chunks`, `ReduceChunks` and `Transpose` (<doc:Collections>) each ask for.
  The table has a's length times b's length elements, and one over the size
  limit is refused before the function is applied at all.
- **`.functionOuter`** is `Outer` for two collections that need not be of one
  type, as `.functionZip` is for zip. The function's first two holes of an
  element's type say which stacks the collections are on, and the first hole's
  collection gives the rows. Each collection is the top of its own stack:

  ```
  ( .stringFromChar .stringRepeat ) .codePushAllFunctions "ab" [1, 2, 3] .functionOuter
      →  .vecString holds ["a", "aa", "aaa", "b", "bb", "bbb"]
  ```
- **Fold** is a fold from a seed, written `seed v .vecIntFold`, and its running
  value may be of another type than the elements. Reduce starts from the first
  element, so it can only give a value of the elements' type; a fold can count
  chars into an int, or collect them into a vector:

  ```
  ( .intFromChar .intAdd ) .codePushAllFunctions 0 "abc" .stringFold     →  .int holds 294
  ```

  The function is found first: the topmost with a hole of its own value's type,
  for the running value, and a hole of the element's type. The seed is then
  taken from the stack of the function's value. When the two types are one, the
  function has two such holes and the first is the running value, as reduce's
  is, so a fold is then reduce with a start of its own. An empty collection
  gives the seed, where reduce refuses. With no seed on that stack the fold is
  short an argument, and waits on `.function` like any other.
- **Keys** order elements by the value the function gives each: `.stringLength`
  as a key sorts words by length, stably. Keys order as everything else does:
  false before true, NaN above every number. An element with no key refuses.
- **Searches** read the collection and leave it: `OccurrencesWhere` counts the
  elements the predicate holds for, `ContainsWhere` and `AllWhere` test them,
  `IndexOfWhere`, `LastIndexOfWhere` and `FindWhere` locate the first or last
  (a miss when none holds).
- **Cuts** take it: `TakeWhile` and `DropWhile` keep or drop the longest prefix
  that holds, and `Partition` gives the elements that hold below the others.

```
.charIsDigit "ab3c4" .stringFindWhere     →  .char holds '3'
```

A test of one value is a predicate as it stands. For chars these are the five
classes (`.charIsDigit`) and `.charIsVowel`, and for numbers `.intIsZero`,
`.intIsNegative` and `.intIsPositive`, with the same three for doubles. Each of
those three gives what a comparison with 0 gives. `.intIsEven` asks whether an
int is even. All of them leave what they test in place. For two ints,
`a b .intIsMultipleOf` tells whether a is a whole multiple of b. It never
refuses: only 0 is a multiple of 0. With the divisor in a block it is a
predicate too:

```
( 3 .intIsMultipleOf ) .codePushAllFunctions [3, 4, 6, 9, 10] .vecIntFilter     →  [3, 6, 9]
```

## Working with functions themselves

- **`.functionApply`** runs the topmost function with an output on the program's
  own values, **taking** a filler for each hole from its stack as the
  instruction itself would: with a bare `.intSubtract` on `.function`,
  `10 3 .functionApply` gives 7. The result lands on the function's output
  stack; an application that leaves nothing there refuses.
- **`.functionCompose`**, written `f g .functionCompose`, makes f after g: g's
  program goes into f's first hole of g's output type, wherever that hole
  occurs.
- **`.functionFill`** is partial application: the topmost function with a hole
  takes the top item of its first hole's stack, which fills its last hole of
  that type wherever it occurs. The top of a stack is the last argument
  written, so filling and then applying gives what applying alone does.
  `.intSubtract` with 10 filled is `«fn (int) -> int: $0 10 .intSubtract»`,
  its argument minus ten.
- **`.functionArity`** counts the holes of the top function, leaving it.
- **`.functionIterate`**, written `x n .functionIterate`, applies the topmost
  *step* function (one with a hole of its own output's type) n times from x.
- **`.functionIterateUntil`**, written `x p f`, gives the orbit x, f(x),
  f(f(x)), … up to and including the first value the predicate p holds for, as a
  vector: f is the topmost step function and p the topmost predicate on its type
  below it. Halving from 16 until 1 gives `[16, 8, 4, 2, 1]`.
- **`.functionOrbit`**, written `x n .functionOrbit`, is the orbit of a set
  length: the topmost step function applied n times from x, every value kept,
  as a vector (a string for chars). The orbit includes x, so it has n + 1
  values: `.intInc` from 5 with n = 3 gives `[5, 6, 7, 8]`, and its last value
  is what `.functionIterate` gives.
- **`.functionUntil`**, written `x p f`, gives the first of x, f(x), f(f(x)), …
  that the predicate p holds for, alone: the last value of
  `.functionIterateUntil`'s orbit. Halving from 16 until 1 gives 1. Its answer
  need not be a value a vector holds.
- **`.functionRef`**, `.functionWith` and `.functionRefAs` bind functions to
  keys, as the other types' binders do (<doc:Variables>).
- **`.functionWhen`**, written `p f .functionWhen`, makes the function that is
  f(x) where the predicate p holds for x, and x itself where it does not. f is
  the topmost function on `.function` from a type to itself, and p the next
  predicate on that type. Negating where negative, mapped over `[-3, 4, -5]`,
  gives `[3, 4, 5]`.
- **`.functionWhenElse`**, written `p f g`, makes the function that is f(x)
  where p holds and g(x) where it does not. g is the topmost function of one
  argument, f the next with the same argument and output, and p the next
  predicate on that argument. Halving where even and tripling and adding one
  where odd is the Collatz step, and `.functionIterateUntil` gives its orbit.

The predicate and the functions each take one argument; one with more is given
the others first, with `.functionFill`. **Only the chosen function runs.** The
function made holds all of them and applies the predicate, picks one of the other two with
`.functionChoose`, and applies it. So a function that would refuse where the
test fails (dividing, guarded by a test for zero) never runs there. Where the
chosen function does refuse, there is no result, as when it is applied alone.
Where the predicate gives no bool, nothing is chosen, and there is no result.

Three more instructions make a test out of tests:

- **`.functionNot`**, written `p .functionNot`, makes the function that is not
  p. It takes the topmost function that gives a bool, with however many
  arguments, and the function it makes has the same ones. A bare `.charEq` asks
  whether two chars are equal; negated, it asks whether they differ:

  ```
  .charEq .functionNot "aaabbc" .stringSplitWhere     →  .vecString holds ["aaa", "bb", "c"]
  ```
- **`.functionBoth`**, written `p q .functionBoth`, makes the function that is
  p(x) and q(x).
- **`.functionEither`**, written `p q .functionEither`, makes the function that
  is p(x) or q(x).

For `Both` and `Either`, q is the topmost predicate of one argument on
`.function`, and p is the next predicate on the same type of argument. **p is
asked first, and q only where the answer is still open**, as `&&` and `||` work
in most programming languages. In a `Both`, q runs only where p holds; in an
`Either`, only where p does not. So p can guard q: "x is not zero" and then "100
divided by x is 5" never divides by zero. Where p gives no bool there is no
result, and the same where q is asked and gives none.

A starved instruction waits on `.function` as a bare function, so these three
are a way to make new tests out of the ones a program already happens to have
there.

The four loops are one table: a count or a test stops the loop, and it gives the last
value or the whole orbit.

| | The last value | The whole orbit |
| --- | --- | --- |
| **A count** | `.functionIterate` | `.functionOrbit` |
| **A test** | `.functionUntil` | `.functionIterateUntil` |

Each is one instruction, finished in one step of the program. An orbit made a
value at a time is `.iteratorUnfolding` (<doc:Iterators>), whose end counts
passes: one ended at n emits n values, where `x n .functionOrbit` gives n + 1.

## Functions as loop bodies

A function can also run **as code**, on the program's own stacks instead of in a
sandbox: `.codeFromFunction` gives its body as a code block, its holes left out,
so each hole is simply an argument its instructions take from the stacks as they
run. The loops do that for you: `.functionDo`, `.functionDoTimes`,
`.functionDoCount`, `.functionDoRange`, `.functionWhile` and `.functionIf` each
rewrite themselves into the code loop of the same name, over the top function's
body (`n f .functionDoTimes` is `n f .codeFromFunction .codeDoTimes`). A bare
`.intAdd` repeated three times over `1 2 3 4` leaves 10. As every loop's body
does, the body returns to `.code` as a code block when the loop ends.

## When there is no function

- An **empty** `.function` starves the instruction: it takes nothing, and is
  itself put on `.function`.
- A `.function` with **nothing that fits**, or a function whose other holes
  can't be filled from the program's stacks, is a miss: the instruction takes
  its arguments and refuses with a ``ErrorKind/notFound`` error.

## Cost

Every step a function takes counts against the program's own step limit, and so
does every step `.codePushAllFunctions` spends deriving a code block. A map that
would run past the limit is refused, so a function can't be used to escape it.
See <doc:LimitsAndGuards>.

## Another way to map

An iterator with a body maps too, **stack-fed**: for each element,
`.vecFromIterator` runs the element and then the body in a sandbox, so the
element arrives on its own stack, and it collects what the body leaves. The
`.iteratorOver…` instructions build such an iterator in one step from a
collection and a code block. The difference is in how the work is chosen: an
iterator carries the one code block it was built with, and a function
instruction picks, from all the functions on the stack, the first that fits.

### A code block as the body, directly

`v ( body ) .vecIntMapDo` is that map in one instruction, with no iterator:

```
[1, 2, 3] ( .intDup .intMultiply ) .vecIntMapDo     →  .vecInt holds [1, 4, 9]
["a", "bcd"] ( .stringLength ) .vecStringMapDo      →  .vecInt holds [1, 3]
[3, -1, 0, 7] ( 0 .intGT ) .vecIntFilterDo          →  .vecInt holds [3, 7]
```

There is a `MapDo` and a `FilterDo` for each of the four vectors and for
strings. Each takes the collection and the code block.

**A body's result is the last thing it pushed.** Each element is pushed onto
its stack in a sandbox, the body runs there, and the item on top of whichever
stack was pushed to last is that element's result. Everything else the body
left in the sandbox is discarded. So a body has to *end* on its answer:

```
[1, 2] ( "note" .intInc ) .vecIntMapDo      →  .vecInt holds [2, 3]; the strings are gone
[1, 2] ( .intInc "note" ) .vecIntMapDo      →  .vecString holds ["note", "note"]
```

This is a deliberate simplification, and a lossy one. A body that computes two
things, such as a quotient and a remainder, can return only the second. It
holds until the language has a way for one run to return several values
together.

From that rule:

- A body that pushes nothing leaves the element as its result, so `MapDo`
  passes that element through.
- `MapDo`'s results must all be of one type that a collection holds, or it
  refuses. Chars collect into a string.
- `FilterDo` keeps an element when the last push is the bool `true`. Anything
  else drops it, a non-bool included.
- An empty collection comes back as it is, and the body is not run.

### Keeping everything a body leaves

`v ( body ) .vecIntMapDoVerbose` is the map that throws nothing away. It runs
the body on each element as `MapDo` does, and gives one code block for each
element, holding **everything** that was left on the sandbox's stacks. The
blocks come inside one code block on `.code`:

```
[47, 23] ( 10 .intDivMod ) .vecIntMapDoVerbose     →  .code holds ( ( 4 7 ) ( 2 3 ) )
[47, 23] ( 10 .intDivMod ) .vecIntMapDo            →  .vecInt holds [7, 3]
```

`.intDivMod` gives a quotient and a remainder. `MapDo` can return only the
remainder, the last thing pushed; the verbose map keeps both.

**The order inside a block.** Each stack's items are listed from the bottom of
the stack to the top, and the stacks come in a fixed order: bools, ints,
doubles, code blocks, chars, strings, the four vectors, then iterators,
bindings and functions. So a block is a program: run with `.codeDo`, it puts
every stack back as the body left it.

```
[5, -2] ( 0 .intGT ) .vecIntMapDoVerbose     →  .code holds ( ( true 5 0 ) ( false -2 0 ) )
```

The comparison read its two ints and left them, so they are in the block
beside the bool, and the bool comes first because `.bool` is the first stack.
From that rule:

- An element the body never took is still on its stack, so it is in its block.
- A body that leaves nothing gives the empty block `( )`. There is always one
  block for each element, in the collection's order.
- An empty collection gives `( )`.
- An error the body raises stays in the sandbox, as it does for a function.
  `.error` and `.print` are never part of a block.

The result is a code block of code blocks, so the instructions for root items
work on it (<doc:Collections>): `.codeNthRoot` takes one element's block, and
`.codeMapRoot` applies a function to each. There is a `MapDoVerbose` for each
of the four vectors and for strings.

## See Also

- <doc:FunctionInstructions>
- <doc:Collections>
- <doc:Iterators>
- <doc:ErrorsAndRefusals>
