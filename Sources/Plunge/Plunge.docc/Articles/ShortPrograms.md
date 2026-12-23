# Small Problems, Short Programs

Eight small problems, each solved in a handful of tokens, to show what the
language's larger instructions are for.

## Overview

A search finds a short program far more easily than a long one. Much of Plunge
is there to make programs short: instructions that work on a whole collection,
masks and positions that are ordinary values, functions that cost nothing to
make, and variables that can serve as a table.

This page shows those ideas at work. Seven of the problems come from the
benchmark suites that genetic programming researchers use for program
synthesis (PSB1 and PSB2). Each program here was written by hand, to show a
route that exists. None was found by a search, and a search may well find a
different one.

Every program on this page is run by the library's tests, on the inputs shown.
The notation is the one the rest of the documentation uses
(<doc:ThePushLanguage>): a program reads left to right, an arrow shows what it
leaves, and a stack's items are listed top first.

## One value against every element

**Negative To Zero.** Given a vector of ints, give it back with every negative
element replaced by 0.

```
.input0 0 .vecIntMaxInt

with input0 = [3, -1, 0, -7, 5]     →  .vecInt holds [3, 0, 0, 0, 5]
```

Three tokens. `v k .vecIntMaxInt` keeps the larger of each element and one int,
so there is no loop, no test and no function. Arithmetic and the comparisons
each have a form like this one, whose name ends in the type of the single value
(<doc:Collections>).

## Positions are values

**Substitution Cipher.** Given an alphabet, a substitute alphabet and a
message, replace each char of the message by the char at the same place in the
substitute alphabet.

```
.input0 .input2 .stringIndexOfAll .input1 .stringGather

with input0 = "abc", input1 = "xyz", input2 = "cabba"
    →  .string holds "zxyyx" on top; .vecInt holds [2, 0, 1, 1, 0]
```

Five tokens, in two moves:

- `t p .stringIndexOfAll` looks up every char of the message in the alphabet at
  once, and gives their positions as a vector of ints.
- `v p .stringGather` takes the chars of the substitute alphabet at those
  positions.

The positions in between are an ordinary vector, left on `.vecInt` afterward. A
program could have sorted them, counted them or used them on a third string.

The order of the tokens matters, and for one reason. The lookup reads the top
two strings, so it has to run before the substitute alphabet is pushed. Written
as `.input0 .input1 .input2`, with both instructions after, the lookup would
search the wrong string.

**When a char is missing.** A message with a char the alphabet lacks refuses
the whole lookup, because a miss never answers with a made-up position
(<doc:ErrorsAndRefusals>). With `"cab!"` as the message, no positions are
pushed, the gather starves, and no answer is left.

## Variables as a table

The same problem can be solved by storing the cipher instead of searching it.
Keys on `.binding` are ints, and a char has a code, so each substitute char can
be bound under the code of the char it replaces (<doc:Variables>):

```
.input1 .input0 .vecIntFromString .stringBindEach
.input2 .vecIntFromString .stringFromBindings

with the same inputs     →  .string holds "zxyyx" on top
```

Seven tokens. The first line writes the table: `v keys .stringBindEach` binds
each char of the substitute alphabet under the matching key. The second line
reads it: `keys .stringFromBindings` gives the value under each key, as a
string.

A table earns its two extra tokens when it is read more than once, or when the
keys are computed. Here is one that is computed.

**Words of each length.** Given a sentence, count how many words there are of
each length.

```
.input0 " " .stringSplitOn .vecStringLengths .vecStringBindEach
.bindingKeys .vecIntFromKeyDepths

with input0 = "the cat sat on a warm mat"
    →  .vecInt holds [1, 1, 4, 1] on top, then [1, 2, 3, 4]
```

Seven tokens. The first line binds each word under its own length. A key that
is bound twice keeps both values, so the words fall into groups. `.bindingKeys`
gives the distinct keys, ascending, and `keys .vecIntFromKeyDepths` counts the
bindings of each: one word of one letter, one of two, four of three and one of
four. The groups themselves are still there to read:

```
… 3 .vecStringFromKey     →  .vecString holds ["the", "cat", "sat", "mat"]
```

## A table that runs in step with another

**Scrabble Score.** Given a word, give the sum of its letters' scores.

```
[1, 3, 3, 2, 1, 4, 2, 4, 1, 8, 5, 1, 3, 1, 1, 3, 10, 1, 1, 1, 1, 4, 4, 8, 4, 10]
"abcdefghijklmnopqrstuvwxyz" .input0 .stringLower
.stringIndexOfAll .vecIntGather .vecIntSum

with input0 = "Quiz"     →  .int holds 22
```

Seven tokens. The alphabet and the scores are two collections that run in
step: the score of a letter is at the letter's own position. So the positions
that `.stringIndexOfAll` finds in the alphabet are the places to gather from
the scores. That is a join, made of one lookup and one gather.

**A trap worth knowing.** This program is right only for a word made of
letters. Given `"Hi, Quiz!"` it answers 87, and so it does for every other
input that holds a space or a punctuation mark. The lookup refuses, since a
comma is not in the alphabet. The gather then starves, and takes nothing. And
`.vecIntSum` sums the only vector of ints there is: the table of scores, whose
total is 87. Two errors are on `.error`, and nothing on `.int` says that
anything went wrong.

A search will find programs like this one. The errors a run leaves, and the
crux of its answer, are how to tell them from programs that work
(<doc:ObservingARun>, <doc:Provenance>): the crux of that 87 never mentions the
input.

Two more tokens drop what is not a letter before the lookup, and the program is
right for any text:

```
… .input0 .stringLower ( .charIsLetter ) .stringFilterDo
.stringIndexOfAll .vecIntGather .vecIntSum

with input0 = "Hi, Quiz!"     →  .int holds 27
```

## Two results from one instruction

**Coin Sums.** Given a number of cents, give the fewest quarters, dimes,
nickels and pennies that make it.

```
.input0 25 .intDivMod 10 .intDivMod 5 .intDivMod

with input0 = 99     →  .int holds 4 0 2 3
```

Seven tokens. `a b .intDivMod` divides once and gives two results: the quotient,
and the remainder on top of it. Each division therefore leaves its count of
coins where it is and hands the remainder straight to the next. For 99 cents
that is 3 quarters, 2 dimes, no nickels and, on top, 4 pennies.

`.intDivMod` rounds toward zero, so a negative number gives a negative
remainder. `.intFloorDivMod` rounds down instead, and its remainder is never
negative when the divisor is positive: the form to use for a clock, a calendar
or anything else that wraps around.

## A starved instruction is a function

**Leaders.** Given a vector of ints, give the elements that are at least as
great as every element after them.

```
.intMax
.input0 .vecIntReverse .vecIntScan .vecIntReverse
.input0 .vecIntEqEach
.input0 .vecIntKeepWhere

with input0 = [16, 17, 4, 3, 5, 2]     →  .vecInt holds [17, 5, 2] on top
```

Nine tokens, and four ideas:

- **The first token starves.** `.intMax` finds no ints, so it leaves a *missing
  arguments* error and is set aside on `.function`, as a function of two ints.
  The program never builds a function: it gets one for free
  (<doc:Functions>).
- **A scan uses it.** `.vecIntScan` takes the topmost function that fits, and
  gives the running maximum. Reversing before and after makes it the maximum
  from each position to the end: `[17, 17, 5, 5, 5, 2]`.
- **A comparison gives a mask.** An element leads when it equals that maximum.
  `.vecIntEqEach` compares the two vectors element by element and gives
  `[false, true, false, false, true, true]`.
- **A mask chooses.** `v m .vecIntKeepWhere` keeps the elements where the mask
  is true.

The comparison read its two vectors and left them, so the input and the running
maximum are still on `.vecInt` under the answer, and the mask is still on
`.vecBool`.

## A choice without a branch

**Fizz Buzz.** Given an int, give `"Fizz"` if 3 divides it, `"Buzz"` if 5 does,
`"FizzBuzz"` if both do, and otherwise the number as text.

```
"Fizz" .input0 3 .intIsMultipleOf .intFromBool .stringRepeat
"Buzz" .input0 5 .intIsMultipleOf .intFromBool .stringRepeat
.stringConcat .input0 .stringFromInt .stringIfEmpty

with input0 = 15     →  .string holds "FizzBuzz"
with input0 = 9      →  .string holds "Fizz"
with input0 = 7      →  .string holds "7"
```

Sixteen tokens, and no code block. Each of the first two lines makes its word
once or not at all: the test gives a bool, the bool becomes 1 or 0, and the
word is repeated that many times. The two are joined. Then
`a b .stringIfEmpty` gives the joined text unless it is empty, and the number
otherwise.

Two things follow from having no branch. Each line is right or wrong by
itself, so a search can find the three parts one at a time. And the answer's
crux holds the whole computation, both words and the fallback, where a value
made inside a `.codeIf` remembers only the branch that ran (<doc:Provenance>).

## The same problem two ways

**Spin Words.** Given a sentence, reverse every word of five letters or more.

By a mask:

```
.stringReverse
.input0 " " .stringSplitOn
.vecStringLengths 5 .vecIntGTEInt
.vecStringDup .vecStringMap .vecStringSwap
.vecStringSelect " " .vecStringJoin

with input0 = "Hey fellow warriors of code"
    →  .string holds "Hey wollef sroirraw of code"
```

Thirteen tokens. The first one starves and becomes the function the map will
use. The second line splits the sentence into words. The third measures every
word and compares every length with 5, which gives a mask. The fourth reverses
a copy of all the words, and puts the copy below the originals. Then
`a b m .vecStringSelect` takes the reversed word where the mask is true and the
original elsewhere. The lengths, the mask and the reversed words are each an
ordinary item on a stack, and each could be used again.

By a map with a code block as its body:

```
.input0 " " .stringSplitOn
( .stringLength 4 .intGT ( .stringReverse ) .codeWhen ) .vecStringMapDo
" " .vecStringJoin

with the same input     →  the same string
```

Seven tokens outside the body, and five items in it. `v ( body ) .vecStringMapDo`
runs the body on each word, apart from the program's own stacks, and collects
each word's result (<doc:Functions>).

This one is shorter, and it leans on a detail. A body's result is the last
thing it pushed. For a long word that is the reversed word. For a short word
the last push is the bool, which `.codeWhen` then takes away, so nothing is
left where the result would be, and the map passes the word through unchanged.
The program is right because of that rule, and a small change to the body could
make it wrong.

The first program is longer and has no such detail in it. Both routes are in
the language on purpose, since nobody can say in advance which one a search
will find (<doc:DesignOfPlunge>).

## See Also

- <doc:ThePushLanguage>
- <doc:Collections>
- <doc:Functions>
- <doc:Variables>
- <doc:Provenance>
