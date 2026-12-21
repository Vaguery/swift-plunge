# The Push Language

A language designed to be written by evolution: every program runs, whatever it
contains.

## Overview

*Genetic programming* is a way of getting a program without writing it. You
make a great many small programs more or less at random, run them all, keep the
ones that come closest to doing what you want, make new ones by varying and
recombining those, and go round again. Over many rounds the programs get
better.

That only works if the programs you make at random can be run at all. In most
languages nearly every random string of tokens is a syntax error, and most of
the rest are type errors.
[Push](https://faculty.hampshire.edu/lspector/push.html), designed by Lee
Spector and colleagues, is a language built to remove that obstacle: **any
sequence of Push tokens is a program, and every program runs**. There are no
syntax errors and no type errors. An instruction that can't do its job leaves a
note saying so, and the program carries on with whatever comes next.

This library implements **Plunge**, a dialect of Push. It keeps the classic
ideas and departs from earlier interpreters in a number of places, listed at
the end of this article. In this documentation, *Push* means the family of
languages and the ideas they share, and *Plunge* means this dialect.

If you have used a stack language before (Forth, PostScript, a calculator in
reverse Polish notation), much of this will feel familiar. Two things probably
won't. There is a separate stack for each type of value, and an instruction
that can't run is never an error that stops anything. Both take a little
getting used to, so this article goes slowly over them and repeats itself where
it helps.

## Stacks and items

A Push interpreter keeps **one stack for each type**. Every value is an *item*,
and every item lives on the stack for its type:

| Stack | Holds |
|---|---|
| `.bool` | `true` and `false` |
| `.int` | 64-bit integers |
| `.double` | 64-bit floating-point numbers |
| `.char` | single characters |
| `.string` | text |
| `.vecBool`, `.vecInt`, `.vecDouble`, `.vecString` | vectors of each |
| `.code` | code blocks: lists of any items, nested (see <doc:CodeAndControl>) |
| `.iterator` | loops in progress (see <doc:Iterators>) |
| `.binding` | keyed bindings: variables (see <doc:Variables>) |
| `.function` | functions: bodies with typed holes (see <doc:Functions>) |
| `.exec` | the program still to run |
| `.error` | what went wrong, one item for each problem |
| `.print` | whatever the program printed, as items (see <doc:ObservingARun>) |

The last two are *channels*: the program writes to them and never reads them. No
instruction can pop, reorder or count what is on `.print`, and only a few can
count `.error`, so a program can't edit what it has printed or hide what went
wrong. A caller reads both with recorders.

An instruction takes its arguments from the tops of the stacks it needs, and
pushes its results onto the stacks of the results' types. `.intAdd` takes two
items from `.int`, and only from `.int`, and pushes their sum back onto `.int`.
`.stringLength` looks at a string on `.string` and pushes an int onto `.int`.

This is the trick that lets a random program run. Because each type has its own
stack, an instruction never meets an argument of the wrong type. Whatever order
the instructions come in, each one either finds arguments of the right types
waiting for it, or finds too few and says so.

## Programs

A program is a list of items: literals and instructions. Running it puts the
whole list on `.exec`, and the interpreter then takes one item at a time from
the top of `.exec` and acts on it:

- a **literal** goes onto the stack for its type;
- an **instruction** runs;
- a **code block** goes onto `.code`, as data.

So Push is *postfix*: the arguments come first, and the instruction that uses
them comes after. Where another language writes `2 + 3`, a Push program writes
`2 3 .intAdd`.

## How this documentation writes programs

The library has no text format for programs; they are built in Swift (see
<doc:WritingPrograms>). The documentation still needs to show them, so it uses
the form that ``Pretty/pretty()`` prints:

| Written | Is |
|---|---|
| `3`, `2.5`, `true` | an int, a double, a bool |
| `"hello"`, `'h'` | a string, a char |
| `[1, 2, 3]` | a vector |
| `.intAdd` | an instruction, with a leading dot |
| `( 1 .intAdd )` | a code block |
| `«bind: 3 -> "x"»` | a binding of key 3 to `"x"` |
| `«fn (int) -> int: $0 2 .intAdd»` | a function that takes an `int` and gives one; `$0` is its hole |
| `«iter 0 to 5 by 1 at 2»` | an iterator counting from 0 toward 5, two passes in |
| `«err missingArgument: .intAdd»` | an error: its kind, then the instruction that raised it |

A program is written left to right in the order it runs, and an arrow shows
what it leaves:

```
3 4 .intAdd 2 .intMultiply          →  .int holds 14
"hello" .stringLength               →  .int holds 5
( 1 .intAdd ) 3 .codeDo             →  .int holds 4
```

Where a stack is left holding several items, they are listed **top first**:
after `1 2 3`, `.int` holds 3 2 1.

## A first program, one step at a time

Here is a whole program: `2 3 .intAdd 4 .intMultiply`. In another language it
would be `(2 + 3) * 4`. This is what the interpreter does with it, one step for
each item. Both stacks are shown top first.

| Step | It takes | What happens | `.exec` afterward | `.int` afterward |
|---|---|---|---|---|
| | | the program is loaded | `2 3 .intAdd 4 .intMultiply` | empty |
| 1 | `2` | a literal, so it goes onto `.int` | `3 .intAdd 4 .intMultiply` | 2 |
| 2 | `3` | another literal | `.intAdd 4 .intMultiply` | 3 2 |
| 3 | `.intAdd` | takes 3 and 2, pushes 5 | `4 .intMultiply` | 5 |
| 4 | `4` | a literal | `.intMultiply` | 4 5 |
| 5 | `.intMultiply` | takes 4 and 5, pushes 20 | empty | 20 |

`.exec` is empty, so the run is over, and the answer, 20, is on `.int`.

Nothing in the program says "and then return 20". A Push program doesn't
return anything. It leaves things on stacks, and whoever ran it decides which
stack to look at for the answer.

## Which argument is which

This is the part that trips people up, so here it is three ways.

**The rule.** Write an instruction's arguments in the order you would say them,
then write the instruction. The last argument you wrote is the one on top of
the stack.

**In symbols.** `a b .intSubtract` gives a − b. The program pushed `a` first
and `b` second, so `b` is on top and `a` is under it, and the instruction knows
that the one underneath came first.

**With numbers.**

```
10 3 .intSubtract     →  .int holds 7     (10 − 3, not 3 − 10)
7 2 .intQuot          →  .int holds 3     (7 ÷ 2, rounded toward zero)
3 5 .intLT            →  .bool holds true (3 < 5)
"ab" "cd" .stringConcat     →  .string holds "abcd"
```

Read each one left to right, put the operator between the two arguments, and
you have what it computes. That is all "written order" means, and the
documentation always shows an instruction this way when the order matters.

When an instruction's arguments are different kinds of thing, the order has a
second rule: **the thing being worked on comes first, and whatever chooses from
it comes last.**

| Written | Means |
|---|---|
| `v i .vecIntNth` | element i of the vector v |
| `s c .stringIndexOf` | where the char c is in the string s |
| `v m .vecIntKeepWhere` | the elements of v that the mask m marks |
| `x y b .intChoose` | x if the bool b is true, y otherwise |
| `b ( then ) ( else ) .codeIf` | run the first code block if b is true, the second otherwise |
| `n ( body ) .codeDoTimes` | run the body n times |

```
[10, 20, 30] 1 .vecIntNth              →  .int holds 20
10 20 true .intChoose                  →  .int holds 10
true ( "yes" ) ( "no" ) .codeIf        →  .string holds "yes"
0 3 ( 1 .intAdd ) .codeDoTimes         →  .int holds 3
```

Notice that in the last two the code blocks are written *before* the
instruction that runs them, exactly as the numbers are written before
`.intAdd`. Arguments always come first in Push, and a loop's body is an
argument like any other.

One more thing, easy to miss: when the arguments live on different stacks, how
you interleave them doesn't matter. `[10, 20, 30] 1 .vecIntNth` and
`1 [10, 20, 30] .vecIntNth` do the same thing, because the vector goes to
`.vecInt` and the 1 goes to `.int` either way. Order only matters between
arguments that share a stack.

## What happens when an instruction runs

In most languages a call either works or throws an exception. A Push
instruction has four possible outcomes, and none of them stops the program.
Whatever happens, the interpreter goes on to the next item.

### It works

The stacks hold what it needs. It takes its arguments, computes, and pushes its
result. Everything above was an example of this.

### It starves

A stack it needs holds too few items. This is by far the most common event in a
randomly made program, so it is worth knowing exactly what follows.

```
5 .intAdd     →  .int holds 5; .error holds «err missingArgument: .intAdd»;
                 .function holds «fn (int, int) -> int: $0 $1 .intAdd»
```

`.intAdd` wanted two ints and found one. Three things happened:

- **It took nothing.** The 5 is still on `.int`, where it was.
- **It left a note** on `.error`: a *missing arguments* error.
- **It was set aside as a function.** The instruction itself went onto the
  `.function` stack, as a function with two holes where its arguments would
  have gone.

That last one is unusual, and it is one of Plunge's own ideas. The starved
instruction isn't thrown away. It waits, and a later instruction can hand it
arguments:

```
5 .intAdd 1 2 .functionApply     →  .int holds 3 5
```

`.functionApply` took the waiting `.intAdd`, gave it 1 and 2, and pushed 3. The
5 was never touched. Functions made this way are what map, filter and the other
function instructions work with. See <doc:Functions>.

### It refuses

It has all its arguments, and they are values it can't use: a division by zero,
an element asked of an empty vector, a sum too large for an int.

```
10 0 .intQuot     →  .int is empty; .error holds «err divideByZero: .intQuot»
```

Compare this with starving, because the difference matters. A starved
instruction takes nothing. An instruction that refuses has already taken its
arguments, so they are gone: the 10 and the 0 are used up, there is an error
that says why, and there is no result. Nothing is pushed in place of an answer:
no zero, no placeholder.

### It misses

It went looking for something and didn't find it. This is a refusal of one
particular kind, common enough to have its own name.

```
"hello" 'l' .stringIndexOf     →  .int holds 2
"hello" 'z' .stringIndexOf     →  nothing on .int;
                                  .error holds «err notFound: .stringIndexOf»
```

There is no `'z'` in `"hello"`, so there is no position to report, and the
instruction reports none. It does **not** answer −1, as many languages would.
A −1 is a perfectly good int, and the next instruction along would use it as
one. An error and no answer can't be mistaken for an answer.

### The four at a glance

| Outcome | When | Its arguments | What it leaves |
|---|---|---|---|
| works | it has what it needs | taken (or read: see below) | its result |
| starves | a stack is too short | all left alone | a *missing arguments* error, and itself on `.function` |
| refuses | the values can't be used | taken | an error saying why, and no result |
| misses | it looked and found nothing | as a refusal | a *not found* error, and no result |

<doc:ErrorsAndRefusals> goes through each in detail.

## Asking is not taking

In the last example, both times, `"hello"` and the char were still on their
stacks afterward. That is a rule, and it is the second thing to get used to.

**An instruction that asks a question reads its arguments and leaves them
where they are.** An instruction that makes something new out of its arguments
takes them.

```
3 5 .intLT                           →  .bool holds true; .int still holds 5 3
3 5 .intLT .intAdd                   →  .bool holds true; .int holds 8
"hello" .stringLength .stringLength  →  .int holds 5 5; .string still holds "hello"
```

In the second line, `.intLT` asked whether 3 is less than 5 and left both ints
alone, so `.intAdd` could still add them. In the third, the string's length was
asked twice, because asking didn't use the string up. A program that wants an
argument gone after asking about it pops it.

So comparisons, lengths, searches and tests *read*; arithmetic, conversions and
rearrangements *take*. The instruction reference marks every argument that is
only read.

A third kind of argument is also read and left: one that only says *which*. A
mask says which elements to keep, and the instruction that uses it takes the
vector and leaves the mask, so the same mask can be used on a second vector
that runs alongside the first:

```
[1, 2, 3] [true, false, true] .vecIntKeepWhere
    →  .vecInt holds [1, 3]; .vecBool still holds [true, false, true]
```

## An index out of range is brought into range

A random program computes its indices by arithmetic nobody designed, so most of
them are out of range. An index that is too large or too small is *clamped*: it
lands on the nearest real position.

```
[10, 20, 30] 7 .vecIntNth      →  .int holds 30     (7 is past the end: the last element)
[10, 20, 30] -4 .vecIntNth     →  .int holds 10     (−4 is before the start: the first)
```

It is never wrapped round with a remainder. The one case with no answer is an
empty collection, which has no position to land on, and asking it for an
element is a refusal.

Clamping is for a position the program supplies. A search that fails, like the
`'z'` above, is a miss. Don't confuse the two: "the index was too big" has a
nearest sensible answer, and "it isn't there" does not.

## Some arguments are found

Usually an argument is simply the top item of its stack. A few instructions are
choosier, and look down the stack for the first item that *fits*.

```
[5, 6] [1, 2, 3] [10, 20] .vecIntAdd     →  .vecInt holds [15, 26] [1, 2, 3]
```

`.vecIntAdd` adds two vectors element by element, so they must be the same
length. It took the top one, `[10, 20]`, and then needed a partner with two
elements. The next vector down, `[1, 2, 3]`, has three, so it was passed over
and left where it was. The one below that fits.

Map, filter and their relatives choose their function the same way: the topmost
one on `.function` whose holes suit the job. In a random program the item on
top is often the wrong shape and a usable one is a little way down, so this
lets a good deal more work get done. When nothing fits, the instruction misses.

## Values, items and stacks

The documentation keeps four things apart, and spells each its own way:

| Talking about | Written as | Example |
|---|---|---|
| the value an item expresses | its Swift type | `17` is an `Int`; `"foo"` is a `String` |
| the item itself, on a stack or taken as an argument | its item type | an ``IntItem``, a ``StringItem`` |
| what an instruction takes or gives, in passing | the stack's name, without a dot | takes two `int` items, gives a `vecInt` |
| a stack | the stack's name, with a dot | the `.int` stack, `.exec` |

An instruction is always written with its dot, `.intAdd`, in sentences as in
programs. The parenthesized lists of items on `.code` are always called *code
blocks*.

## Nothing runs forever

Because any program at all can be run, some of them will try to loop forever or
build a string a billion characters long. Nothing is allowed to grow without
bound. Strings, vectors, code blocks and stacks all have size limits, and a run
stops after a fixed number of steps. <doc:LimitsAndGuards> describes the
limits.

## Code is data

A code block such as `( 2 .intMultiply )` is an item like any other. When the
interpreter meets one it does **not** run it. The code block goes onto the
`.code` stack and sits there, as data, until an instruction asks for it:

```
( 2 .intMultiply ) 5 .codeDo     →  .int holds 10
```

Step by step: the code block went onto `.code`. The 5 went onto `.int`. Then
`.codeDo` took the code block from `.code` and put its contents, `2` and
`.intMultiply`, onto `.exec`, where they ran like any other part of the
program: 2 was pushed, and 5 times 2 is 10.

Every instruction that controls what runs works this way. `.codeDo` runs one
code block, `.codeIf` chooses between two, `.codeDoTimes` repeats one, and the
iterators run one for each element of a collection. This is how Push has
conditionals, loops and subroutines with no special syntax for any of them.
And since a code block is data until it runs, a program can copy it, take it
apart or build a new one first. See <doc:CodeAndControl>.

## Inputs and constants

A program on its own computes the same thing every time. It meets the outside
world through two kinds of instruction:

- **Inputs**, such as `.input0`, push the values for the case being run. A
  search usually has many cases (many sets of inputs, each with a right
  answer), and runs the same program once on each. A set of inputs is a
  ``TrainingCase``.
- **Constants**, such as `.constant3`, push values that belong to the program's
  owner, the ``Individual``, and not to the program text. That lets a search
  adjust a program's numbers without changing its structure.

In Swift these are written `.input(0)` and `.constant(3)`; `.input0` and
`.constant3` are how they print.

Inputs are also bound on the `.binding` stack at the start of every run, each
under its slot number, so a program can reach them by key as well as by name.
See <doc:InputsAndConstants>.

## Differences from other Push interpreters

If you know Push from Clojush, Propeller or PushGP, these are the differences
most likely to surprise you. <doc:DesignOfPlunge> gives the reasons for each.

- **Code blocks rest on `.code`.** Earlier interpreters unpacked a code block
  met on `.exec` and ran it. Here, code is data until an instruction runs it,
  and every control instruction takes its body from `.code`.
- **Nothing takes an argument from `.exec`.** There is no `exec_dup` or
  `exec_swap`. A program can stop itself and ask how much of it is left, and
  that is all it can do to what has not run yet.
- **The control instructions are named for `.code`.** The branches, loops and
  combinators take their code blocks from `.code`, so `exec_if`, `exec_while`
  and `exec_y` (in Clojush and Propeller) are `.codeIf`, `.codeWhile` and
  `.codeY` here, beside `.codeDo`. Only the instructions that stop or measure
  the rest of the program are named for `.exec`. Plunge itself used the Push
  names until version 0.10.0.
- **Queries don't consume.** Comparisons and other questions leave their
  arguments on the stack, and so do masks and other arguments that only say
  which elements are meant.
- **Failures are recorded.** Where other interpreters quietly do nothing, this
  one leaves an ``ErrorItem`` that says what went wrong, and a starved
  instruction becomes a function.
- **An index is clamped, and a search that finds nothing refuses.** An index
  out of range lands on the nearest position, with no wrapping. A lookup with
  no match leaves an error and no answer: there is no −1.
- **Arguments can be found, not only taken.** An instruction that needs a
  function, or a second vector of the same length, takes the first one down the
  stack that fits.
- **Collections are worked on whole.** Many scalar instructions have a form for
  every element of a vector or a string, and masks and vectors of positions are
  ordinary values, so much of what other dialects write as a loop is one
  instruction here. See <doc:Collections>.
- **A choice can be a value.** `x y b .intChoose` chooses between two values
  with no code blocks, and there is one for every type. See
  <doc:CodeAndControl>.
- **Printing makes items, not text.** A print instruction moves its item onto
  `.print`, a channel no instruction can read, in place of appending text to
  an output string. There is no newline instruction. Whether and how the items
  become text is the caller's choice.
- **Loops, variables and functions are items.** Each has a stack of its own,
  and a program can inspect, change and store them.
- **Nothing is random.** An instruction's result depends only on its arguments
  and the state of the run, so the same program always gives the same result.
- **Results remember how they were made.** With provenance recording on, every
  item carries a *crux*: a short program that reproduces it. A search can use it
  to explain or reuse what a program computed. See <doc:Provenance>.
