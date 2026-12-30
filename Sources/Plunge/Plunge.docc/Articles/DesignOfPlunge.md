# Why Plunge Works the Way It Does

The decisions that make Plunge a dialect of its own, and the reason for each.

## Overview

Plunge keeps what defines Push: one stack for each type, programs that are
lists of items, code that is also data, an `.exec` stack that holds the rest of
the program, and the rule that every program runs. It also keeps the familiar
instructions for copying and reordering a stack's items, and most of the diverse
Push suite of instructions that manipulate code and data.

It adds a good deal more, though. This page collects those decisions in one
place, each with its reason, for readers who know another Push interpreter and
for anyone wondering why an instruction behaves as it does. The dialect is still
being developed, and details may change before version 1.0.

## The interpreter knows nothing about search

The library runs programs and reports what it was asked to observe. It doesn't
generate programs, score them, or choose which to keep, and it has no idea of a
population or a generation. Expected outputs never enter it: a
``TrainingCase`` holds inputs only, and comparing an answer with the right one
is the caller's work.

The reason is reuse. The same interpreter can serve a desktop application, a
server that evaluates programs for searches running elsewhere, or a script, and
none of them has to accept another's idea of how a search should go. For the
same reason, everything that crosses the boundary is a plain value that can be
encoded and sent. See <doc:EvaluatingPrograms>.

## Every failure is recorded

Where other Push interpreters treat an instruction that can't run as a no-op,
Plunge leaves an item on `.error` that says what happened, and gives it a kind
that can be counted.

The running program itself can see and read values from that record. Error
messages distinguish a program that reached a wrong answer cleanly, from one
that got there by dividing by zero, from one that failed to find an argument or
match a pattern. A silent failure can also mislead the program itself: an index
lookup that answered −1 for "not found" would hand the next instruction that
very "message" number, and it might accept it as an index. In Plunge, a lookup
that finds nothing pushes no answer. See <doc:ErrorsAndRefusals>.

## Printing makes items, not text

In Clojush and Propeller, a print instruction pops its argument and appends that
argument's text to one output string, and `print_newline` appends a line break.
A problem that prints is scored by comparing the whole string with the expected
text.

In Plunge, a print instruction (`.intPrint`, `.stringPrint`, `.codePrint` and
the rest) moves the item itself onto `.print`. That stack is a *channel*, like
`.error`: the program writes to it, and no instruction can read, reorder, count
or pop it. What a program printed is therefore a sequence of typed items, each
with its type, its value and, with provenance recording on, its crux. There is
no newline instruction, because there is no text to break into lines.

The reason is the one behind recording every failure: text throws away
information that a search can use. Printed one after another, 12 and 3 make the
same text as 123. How a number is formatted, or which separator falls between
two items, can decide whether an answer counts as right while saying nothing
about whether the program computed it. Keeping items leaves that choice to the
caller. A caller can render the items as text to compare with a published
benchmark, or score them as items: the right item was printed, and nothing else
was. See <doc:ObservingARun>.

A program can still leave its answer on an ordinary stack, as it does for every
other result, and a caller is free to read answers there and not use `.print`
at all.

## A starved instruction becomes a function

An instruction without enough arguments is the most common event in a randomly
assembled program, both in older and this new Push dialect. In earlier versions,
the instruction is simply discarded, without consuming arguments. In Plunge,
instead of being discarded it's put on the `.function` stack as a first-class
function, where map, filter, reduce and other functional programming
instructions can apply it later. Thus, most programs get their first functions
without having to construct any. See <doc:Functions>.

## Code is data until an instruction runs it

In earlier interpreters, a code block processed from the `.exec` stack is
unpacked and run, and instructions such as `exec_if` (in Clojush and Propeller)
take their branches from the unfiltered code that remains below them on the
`.exec` stack. In Plunge, a code block met on `.exec` is immediately moved to
the `.code` stack, untouched, and every instruction that consumes a code block
as an argument takes it from `.code`. Plunge's `.codeIf` takes both its branches
from `.code`, and it is named for `.code`, as every instruction is named for the
stack it works on. So are the other branches, loops and combinators: Push's
`exec_while` and `exec_y` are `.codeWhile` and `.codeY` here. Until version
0.10.0 Plunge kept the Push names, `.execIf` and the rest, though none of them
took anything from `.exec`.

Two things follow from this. A code block that is about to be run is an ordinary
item first, which the program can build, copy, measure, edit, or bind to a
variable before deciding to run it. And a program reads the same way throughout:
the body of a loop is written before the loop instruction, exactly as the
operands of an addition are written before `.intAdd`. The `.exec` stack holds
what is about to run, and is not also a place to keep arguments. No instruction
takes an item from it. A program can ask how much of itself is left
(`.execStackDepth`) and can stop (`.execFlush`), and that is all it can do to
what it has not yet run. See <doc:CodeAndControl>.

## Questions leave their arguments

A comparison, a measurement or any other query _reads_ its arguments and leaves
them in place on the stacks. Asking whether one `int` is greater than another
doesn't cost the program either value. A program that wants them gone after
checking can actively `pop` them. When a consuming instruction has a twin that
only looks, the twin's name contains `Peek`. For example, `.vecIntNth` consumes
both a `vecInt` and an `int` index, and produces only the element at the
indicated index, while `.vecIntPeekNth` produces the indexed element without
consuming the `vecInt` item.

Some arguments only say *which*: a mask, a vector of positions, a vector of
counts. These are read and left too, even by an instruction that consumes the
collection it works on. Keeping changes the collection, so it is used up; the
mask is only consulted, and it is often the saved result of a computation that
is wanted again for a second collection that runs in step with the first.

## Arguments are written in the order they are said

An instruction's arguments are written as a person would write them, first to
last, and the last is on top of the stack: `a b .intSubtract` is a − b. The
thing worked on comes first, and whatever chooses from it comes last. An index
follows its collection (`v i .vecIntNth`), a mask follows what it masks
(`v m .vecIntKeepWhere`), and the bool of a `Choose` follows the two values it
chooses between (`x y b .intChoose`, where true picks the one written first).
The same holds inside a function: fillers for several holes of one type go in
written order.

The reason is that a rule a person can state in a sentence is one a search can
find its way around, and one that stays the same as instructions are added.

## Arguments are found, not only taken

Most arguments are the top items of their stacks, but not all. An instruction
that needs a function takes the topmost one on `.function` that *fits* the job,
passing over those that don't. An instruction that combines two vectors element
by element takes the top one, and then the first one below it with the same
length. A mask is the first vector of bools as long as the collection.

In a randomly assembled program the item on top of a stack is often the wrong
shape, and the right one is often a little way down. Taking the first that fits
lets it be used. When nothing fits, the instruction misses: it refuses, with an
error that says so.

Lengths must match exactly. An instruction never truncates the longer vector or
recycles the shorter one, because a length that doesn't match usually means the
computation is wrong, and a lenient rule would turn that into a plausible
number.

## Collections are worked on whole

Many scalar instructions have a form that works on every element of a vector or
a string: on two collections, on a collection and one value, or on a collection
alone. A form gives, for each element, exactly what the scalar gives, and
refuses where the scalar would. Comparisons made this way give a vector of
bools, a *mask*, and positions can be had as a vector of ints, so "which
elements" is an ordinary value that a program can compute, keep and use more
than once.

These are redundant on purpose. Anything they do can be written as a loop or a
map, and the library keeps a table of which instruction is which scalar applied
across a collection, so that a search can rewrite one into the other. The short
forms are there because a search finds one instruction far more easily than the
several that must meet to make a loop.

## A choice can be a value

`.codeIf` chooses between two code blocks and runs one. `x y b .intChoose`
chooses between two values that are already made, and there is one for every
type; `.vecIntSelect` makes the same choice for each element, by a mask; and
`a b .stringIfEmpty` gives a unless it is empty, and then b. None of them
involves a code block.

The difference shows in what a result remembers. A conditional over code
records nothing, so a value made in a branch looks as if no branch had been
there. A choice between values is an ordinary operation: its result records
both alternatives and what chose between them. See <doc:Provenance>.

What a conditional chose is not lost, though. A run can keep a log of its
decisions, apart from any item's history: each Boolean that picked a branch,
and each int that picked an item by its depth, a binding by its key or an input
by its slot. See <doc:ObservingARun>.

## An index is clamped; only emptiness refuses

An evolved program computes indices to collections using arithmetic that was
never "designed", and there have been several ways that Push interpreters have
avoided "out of range" errors, including modulo arithmetic or failing out of
range. As a rule, Plunge brings an out-of-range index or count value into the
required range by saturating at the lowest or highest values of the context, so
that any `int` read as an index can land on a real position. The exception for
this is an empty collection, where no position exists: asking one for any
element (indexed or not) is a refusal.

Clamping is for positions a program supplies. A search that looks for a value
and doesn't find it is a different case: it refuses, as described above, and
never answers with a position that means "nowhere".

## Nothing is random (yet)

An instruction's result depends only on its arguments and on the state of the
run. There is no random-number instruction, and nothing that leaks an arbitrary
order such as a runtime hash. Fresh variable keys and other generated values are
the same in every run of the same program, given the same input assignments.

The design decision here is that randomness "belongs" to the search, at least
until truly stochastic variables or functions are added for simulation
applications. Keeping it out of the language means that a program's result can
be reproduced exactly, in any order of evaluation, and that an item's crux, run
again, produces the same result. On another machine it is reproduced exactly
too, but for the last place of the functions the next section names.

## Thirteen instructions can differ in the last place between machines

A program's result should not depend on where it runs, and most of the
language's arithmetic can't: IEEE 754 fixes addition, subtraction,
multiplication, division, square roots and rounding to the last bit. The
functions that a math library approximates are another matter, since two good
libraries can differ in the last place of a result.

Thirteen instructions use such functions: `.doubleSin`, `.doubleCos`,
`.doubleTan`, `.doubleExp`, `.doubleLog` and `.doublePow` (and the vector forms
of the exponential and the logarithm), and the inverse trigonometric and
hyperbolic ones, `.doubleAsin`, `.doubleAcos`, `.doubleAtan`, `.doubleAtan2`,
`.doubleSinh`, `.doubleCosh` and `.doubleTanh`. They take their values from
[swift-numerics](https://github.com/apple/swift-numerics), which hands a double
to the platform's own math library. On one machine a program that uses them
gives the same result every time. On two different platforms its results can
be a last place apart.

**So compare such results approximately, never for exact equality across
machines.** The interpreter's own tests hold these instructions to within a few
last places of the expected value. Measured between a Mac (arm64) and Linux
(x86_64) on 2026-12-30, the two differed on about 3.5% of sampled inputs for the
sine and the cosine, a third or more for the tangent and the hyperbolic sine
and tangent, 19% for the arccosine, and well under 1% for the exponential, the
power and the logarithm. Where two results differed they were one double apart,
and two at the most (seen for the tangent and the hyperbolic tangent), among
the first 1,024 results of each function. The `Platform Math Probe` in the
package's tests repeats the measurement.

## Everything is bounded

Steps, stack depths, item sizes and total memory all have limits, and numbers
can't overflow or become infinite. Any program synthesis search can try to write
an endless loop sooner or later, and our interpreter has to survive it. See
<doc:LimitsAndGuards>, which also explains where each limit's number came from.

## Equality is about values

Two items are equal when their values are equal. A 5 computed as `2 3 .intAdd`
equals a 5 written as a literal. How an item was made (its provenance and
`crux`) never affects what a program computes, which is why turning provenance
recording on or off can't change a result.

## One order for everything

Wherever items are compared or sorted, the order is the same: false comes before
true (despite that having no meaning in logical settings), and in vectors, every
not-a-number counts as one value, greater than every number. So every sort has
one well-defined result, even at the edges, and sorts are also stable: items
that compare equal keep their order.

## Loops, variables and functions are items

A loop in progress is represented in Plunge by an `iterator` on the `.iterator`
stack. A variable is (one or more) items on `.binding` with a specific key. A
function is an item on `.function`. Each can be copied, reordered, stored and
examined by the same family of instructions that work on `int` items and other
basic types. Thus, in Plunge a program can pause a loop and change where it will
stop, shadow a variable and restore it, or compose two functions, without the
language needing additional syntax (outside of new imperative instructions) for
any of that. See <doc:Iterators>, <doc:Variables> and <doc:Functions>.

## Variable keys are ints, and they are the program's own

A variable's key is an int, so a program can compute one: a score, the code of
a char, a position. Bound that way, the `.binding` stack holds a table, and one
instruction reads or writes many entries at once from a vector of keys.

For that to work, the small keys have to be free. So the interpreter binds
nothing of its own on `.binding`. A run starts with the stack empty, the keys
the interpreter hands out are negative, and an input is read by its own
instruction and not by a key. Earlier versions bound each input under its slot
number and counted fresh keys up from 10, and both got in the way of any table
keyed by small ints. See <doc:Variables>.

## Names explain how an instruction works

An instruction's name starts with the stack it works on: `.intAdd`, `.codeDo`,
`.bindingDeref`. When it makes something for another stack out of an item, the
verb follows the stack the item came from: `.intQuote` makes a code block from
an `int`, and `.intRef` makes a binding from one. Suffixes carry the same
meaning everywhere: `Peek` reads without taking, and `From` starts a lookup or a
find at a given position. The instructions that every stack of values has
(`Dup`, `Swap`, `Yank` and the rest) are named alike on each. Knowing one
stack's instructions tells you most of another's.

The endings that say how an instruction treats a collection are fixed too:

| Ending | Means | Example |
|---|---|---|
| a type's name | every element, with one value of that type | `.vecIntAddInt`, `.stringEqChar` |
| `Each` | a test of every element, giving a vector of bools | `.vecIntGTEach`, `.stringIsDigitEach` |
| `Pairwise` | the matching elements of two collections, where the bare name means the whole | `.vecIntMaxPairwise` |
| `OfAll` | several values looked up or counted at once | `.vecIntIndexOfAll`, `.stringOccurrencesOfAll` |
| `Where` | chosen by a mask, or by a predicate | `.vecIntKeepWhere`, `.vecIntIndexOfWhere` |
| `Bag` | a set operation that counts repeats | `.stringDifferenceBag` |

## A large language, narrowed softly

Plunge has over a thousand instructions, on purpose. Most small jobs can be
done by more than one short sequence of them, which gives a search more than
one way to find each. The instructions that turn one kind of data into another
are especially worth having, because an unexpected solution often works by
changing how the problem or its data structures are represented.

Unlike many earlier Push implementations, Plunge is intended to have the
_entire core language_ (aside from domain-specific extensions) always available.
The interpreter is here to run programs. Responsibility for composing them, or
searching for improved programs, is where types and instructions should
be managed—and preferably dynamically.

For more on the many types and styles of instructions, see
<doc:TaggingInstructions>.

## Results explain themselves

A program built by evolutionary search can grow quite long, and much of that
code tends to be "bloat" that doesn't contribute to calculating the desired
answer. With the Plunge interpreter's provenance recording on, every item on
every stack remembers the process that created it, and can write that out as a
*crux*: a short runnable Push program that produces that item and nothing else.
A program's crux shows what a program _actually_ does, and for example tells you
immediately whether an observed value depends on the inputs, or only matched a
target by accident. But more importantly, the crux of an item available at
runtime is actual Push data itself, and a runnable, trustable, _editable_ piece
of evidence linking inputs to behavior. See <doc:Provenance>.

## See Also

- <doc:ThePushLanguage>
- <doc:HowTheInterpreterRuns>
