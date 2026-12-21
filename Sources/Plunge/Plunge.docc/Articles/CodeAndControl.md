# Code and Control

Code blocks are data until an instruction runs them; running them is how a
program branches, repeats and recurs.

## Code blocks

A **code block** is a list of items in parentheses: `( 2 .intMultiply )`. It can
hold anything, other code blocks included, so it is also the language's one
container for items of mixed types. Code blocks live on the `.code` stack.

A code block in a program doesn't run when the interpreter reaches it. It goes
onto `.code` intact, as data, where code instructions can measure it, take it
apart, search it and build new code blocks from it. To run a code block, an
instruction takes it from `.code` and puts its contents onto `.exec`, the stack
of things still to run:

```
( 1 .intAdd ) 3 .codeDo        →  .int holds 4
```

Every instruction that runs a code block takes it from `.code`, so a code block
is always written before the instruction that uses it. That keeps the code block
an ordinary item until the moment it runs: a program can copy it, edit it or
bind it to a variable first. The branches, loops and combinators are named for
`.code` too: `.codeIf`, `.codeDoTimes`, `.codeY`. <doc:DesignOfPlunge> says more
about this choice.

## Inside a code block

Code instructions address a code block in three ways:

- its **root items**, the items at its top level (`.codePeekNthRoot`,
  `.codeLengthRoot`);
- its **points**, every node of the tree in order, the code block itself first
  (`.codePeekNth`, `.codeLength`): `( ( 1 2 ) 3 )` has five points, which are
  the whole code block, `( 1 2 )`, 1, 2 and 3;
- its **gaps**, the places between items where something can be inserted or the
  code block cut (`.codeInsertAtGap`, `.codeCutAtGap`).

An index into a code block is clamped into range, not refused. Only an empty
code block, which has no items, can refuse to give one up.

## Branching

A condition is a bool on `.bool`, and the branches are code blocks on `.code`,
written before the instruction:

```
true ( 10 ) ( 20 ) .codeIf      →  .int holds 10; the other code block is discarded
false ( 10 ) ( 20 ) .codeIf     →  .int holds 20
```

The order to remember: the code block for *true* is written first and the one
for *false* second, as "then" comes before "else", and the instruction comes
after both. The bool lives on a different stack, so it can be written anywhere
before the instruction.

- `.codeIf` chooses between two code blocks, and discards the one it doesn't
  run.
- `.codeWhen` runs one code block when the bool is true, and discards it
  otherwise.
- `.codeDoIf` runs one code block when the bool is true, and otherwise leaves it
  on `.code` untouched.

### Choosing a value, with no code blocks

`Choose` picks between two values that are already made. It is written with
the values first and the bool last, and true picks the first-written:

```
10 20 true .intChoose     →  .int holds 10
```

There is one for every stack but `.exec`: `.intChoose`, `.stringChoose`,
`.vecIntChoose`, `.codeChoose`, `.functionChoose` and the rest. Each takes all
three arguments. On `.bool` all three are bools, and the top one chooses.

The difference from `.codeIf` is in what a result remembers
(<doc:Provenance>). A conditional over code records nothing: a value made in a
branch looks as if no branch had been there, and the branch not taken never
ran, so it has no history at all. `Choose` is an ordinary operation of three
values, so its result's crux holds both values and the bool, and gives the
other value on a case where the bool comes out the other way. A function made
from a code block (<doc:Functions>) keeps the whole choice for the same reason.

`.vecIntSelect` and its siblings (<doc:Collections>) are the same choice made
for each element, by a mask.

`IfEmpty` is the choice a collection makes for itself: `a b .stringIfEmpty`
gives a, unless a is empty, and then b.

```
"" "none" .stringIfEmpty     →  .string holds "none"
```

There is one for each collection: strings, code blocks and the four vectors.
Each takes both arguments and records both, as `Choose` does, so the crux of a
value that was kept still gives the fallback on a case where it comes out
empty. Only an empty collection counts as nothing here: a search that misses
still refuses.

## Repeating

The loop instructions take a count from `.int` and a body from `.code`:

```
1 3 ( 2 .intMultiply ) .codeDoTimes    →  .int holds 8; the body returns to .code
```

- `.codeDoTimes` runs the body n times.
- `.codeDoCount` pushes 0, 1, …, n − 1 in turn, running the body after each.
- `.codeDoRange` counts from one int toward another, stopping short of it, as
  every counted loop does (equal bounds make one pass).
- `.codeWhile` runs the body as long as the bool on top of `.bool` is true,
  taking a new bool before each pass; `.codeDoWhile` runs it once first.

When a loop finishes, its body goes back onto `.code`, so the next instruction
can run it again or take it apart. A loop doesn't use up its body.

## Recursion and combinators

`.codeY` runs a code block and then queues itself to run the code block again,
which is how a program recurs. It stops when the code block stops it or the run
reaches its step limit. `.codeK` and `.codeS` are the K and S combinators of
combinatory logic, over code blocks: `( a ) ( b ) .codeK` runs a and drops b,
and `( a ) ( b ) ( c ) .codeS` runs a, c, b, then c again.

## The rest of the program

`.exec` holds what is about to run, and is not a place to keep arguments. No
instruction takes an item from it or rearranges it. A program can ask how much
of itself is left, with `.execStackDepth` and `.execStackIsEmpty`, and it can
stop, with `.execFlush`, which empties `.exec`. To copy, drop or reorder code
that has not run yet, a program does it to a code block on `.code`, and then
runs that.

## Stored code

A run has ten numbered slots, apart from every stack, for code it wants to keep
and call. They are called ADFs, after the *automatically defined functions* of
genetic programming. Each holds one item, and all ten are empty when a run
starts.

- **Storing.** `x k .codeStore` puts the top code block in slot k, replacing
  what was there. Every other stack that holds something has a store of its
  own, which takes the top item of that stack: `.functionStore`,
  `.bindingStore`, `.iteratorStore`, and one for each kind of value
  (`.intStore`, `.stringStore`, `.vecIntStore` and the rest). A slot number out
  of range is clamped. The value is written first and the slot number last, so
  in `x k .intStore`, where both are ints, k is the top int and x is the one
  below it.
- **Storing and running at once.** `( X ) k .codeStoreDo` stores a code block
  in slot k and then runs it. A program can define a fragment at the place it
  is first used, and call it as `.adfK` from then on.
- **Calling.** `.adf0` to `.adf9` each run one slot by name, and `k .codeCall`
  runs slot k. What that means depends on what the slot holds: a code block's
  contents run; a function is applied, taking its arguments from the stacks; a
  binding's value runs, and its key goes onto `.int`; an iterator runs one pass
  and stays in the slot, advanced, so a stored iterator is a generator; any
  other value is pushed. The slot keeps what it holds, so it can be called
  again, and a call can call itself until the step limit ends it.
- **Reading.** `k .codeLoad` pushes a copy of what slot k holds onto `.code`, as
  data.

Calling or reading an empty slot is a miss. A function applied in a sandbox
sees every slot empty.

A code block can also be reused without a slot. `.codePeekDo` runs the top code
block and **leaves it on `.code`**, where `.codeDo` takes it. So the same code
block can be run again, or handed to something else, without copying it first.

## Code blocks as functions

`.codePushAllFunctions` turns a code block into the functions its pushes
compute, with a hole wherever the code block reached for an argument it did not
have, and puts them on `.function` for map, filter and reduce. See
<doc:Functions>.

## Loops as items

The loops above run to completion once started. An *iterator* is a loop that is
also an item: it can be paused, inspected, adjusted and resumed. See
<doc:Iterators>.

## See Also

- <doc:CodeInstructions>
- <doc:ExecInstructions>
- <doc:Functions>
