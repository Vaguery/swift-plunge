# Inputs and Constants

Give a program its data: inputs that change with each training case, and
constants that belong to the individual.

## Overview

A program reaches values from outside itself in two ways, and both are
instructions that take no arguments:

| | Instructions | Supplied by | Changes |
|---|---|---|---|
| **Inputs** | `.input(0)`, `.input(1)`, … | a ``TrainingCase`` | with every training case |
| **Constants** | `.constant(0)`, `.constant(1)`, … | an ``Individual`` | with every individual |

Each is a numbered family with no last member: `.input(k)` and `.constant(k)`
exist for every `k` of 0 or more. A program prints them as `.input0` and
`.constant12`, and those are also their names when encoded.

Both are maps from an instruction to an item. The `bindings(_:)` function
builds such a map from plain Swift values:

```swift
let trainingCase = TrainingCase(id: "case 1", inputs: bindings([
    .input(0): 5,
    .input(1): [1, 2, 3],
]))
let individual = Individual(
    id: "candidate 1",
    program: program { PushInstruction.input(0); PushInstruction.constant(0); PushInstruction.intAdd },
    constants: bindings([.constant(0): 10]))
```

## Inputs

An input instruction pushes the item its training case binds to it. The item can
be of any type, so `.input0` may be an int in one problem and a vector of
strings in another; the instruction is the same. A configuration can declare
each input's type and name (see *Declaring a problem's inputs*, below). An input reaches its stack by
way of `.exec`, one step after the instruction runs, exactly as if the value had
been written in the program at that point. A code block bound to an input
therefore comes to rest on `.code`, as any code block does.

An input instruction with nothing bound pushes nothing and leaves an error of
kind ``ErrorKind/missingInput``. That is ordinary in a search: a program drawn
from the whole language will mention inputs the problem doesn't have. A program
can count these misses for itself with `.errorMissingInputCount`.

A program can compute which input to read: `k .inputNth` reads input k, with k
taken from `.int` and clamped to
the inputs the run binds, and `k .constantNth` does the same for the constants.
The value read is exactly `.inputK`'s.

Its crux depends on where k came from:

- When k was made from literals and constants only, it names the same slot on
  every case, and the crux is the slot's own token: `2 .inputNth` has the crux
  `( .input2 )`.
- When k reads an input or the state of the run, the slot can differ from case
  to case, and the crux keeps the lookup: `.input8 1 .vecIntNth .inputNth`, "the
  input that the second element of input 8 names", has itself for its crux.
  That crux is right on every case, where `( .input2 )` would be right only on
  the cases that happen to pick slot 2.

Either way the decision log records the choice, when more than one slot holds
a value (<doc:ObservingARun>).

## Declaring a problem's inputs

A ``RunnerConfiguration`` can declare a problem's inputs, in slot order, as
``InputSlot``s. Each may give a name and a type:

```swift
let configuration = RunnerConfiguration(inputSlots: [
    InputSlot("b", stack: .int),
    InputSlot("x1", stack: .vecInt),
    InputSlot("x2", stack: .vecInt),
])
```

**The type is checked.** ``Runner/register(trainingCases:)`` doesn't keep a
training case that binds an undeclared input, or a value that doesn't rest on
the declared stack, and returns an ``InputMismatch`` for each such input. A run
leaves a refused input unbound, so `.inputN` reports it missing. Under this
configuration, `configuration.signature(of: .input(0))` says that `.input0` gives
an int, where the language alone can't say. Declaring nothing, the default,
allows any input of any type.

For an input whose values have different types from case to case, declare
`.binding` and bind each value inside a ``BindingItem``: the slot then has one
type, whatever the pair holds.

**The name is for people.** `labeled(_:)` writes a program or a crux with each
named input shown by its name:

```swift
configuration.labeled(program { PushInstruction.input(1); PushInstruction.input(0) })
// ".input-x1 .input-b"
```

The name never changes what a program means. The program, its crux, its
encoding and `pretty()` all keep `.input0`, so the same program means the same
thing whatever problem it runs on. `inputSlotIssues` describes names that are
empty, contain white space or repeat.

## Constants

A constant instruction pushes a value that belongs to the individual.

Constants exist so that a program's *structure* and its *numbers* can vary
separately. A program that mentions `.constant(3)` instead of a literal 42 can be
given a different value for `.constant(3)` without changing a single item of the
program, so a search can adjust a program's constants by one method while it
rearranges programs by another. Two individuals with the same program and
different constants are different individuals, and need different identifiers.

**A constant has no type.** Its slot holds an item of any type, including a
Boolean, a code block or a function, and the item goes to its own stack when the
instruction runs. So changing a constant means changing the value an individual
binds to it: its instruction only says which slot to read, and naming a
different slot reads a different value, not another of the same type. (Until
2026-11-19 constants had typed names, ten of each type: `.int3` became
`.constant(3)`, `.double3` became `.constant(13)`, and `.vecBool9` became
`.constant(79)`.)

**To ask what a constant holds, ask the genome or the individual,** since the
slot can't say. The answer is the stack its value rests on:

```swift
let genome = Genome(tokens: [.constant(3), .constant(0)],
                    constants: [.constant(3): DoubleItem(1.5), .constant(0): IntItem(7)])
genome.constantStack(of: .constant(3))    // .double
genome.constantStack(of: .constant(4))    // nil: nothing is bound there
genome.constantStacks                     // [.constant(0): .int, .constant(3): .double]
genome.constantSlots(holding: .double)    // [.constant(3)]
```

An ``Individual`` answers the same three questions, and
``PushStack/stack(of:)`` gives the stack of any one item.

A constant instruction whose slot is empty pushes nothing and leaves an error of
kind ``ErrorKind/missingConstant``; `.errorMissingConstantCount` counts them.

Like an input, a constant reaches its stack by way of `.exec`, one step after
its instruction runs.

### Numbers the language names

Three numbers have instructions of their own: `.doublePi` pushes π, `.doubleE`
pushes e, the base of the natural logarithm, and `.doublePhi` pushes φ, the
golden ratio. Each takes nothing, so it never starves, and pushes the nearest
double to its number:

```
2.0 .doublePi .doubleMultiply       →  .double holds 6.283185307179586
.doublePhi 1.0 .doubleSubtract      →  .double holds 0.6180339887498949
```

These are not constants in the sense above. The value belongs to the language
and not to an individual: it is the same in every run and nothing binds another
to it, so a search that adjusts an individual's constants leaves it alone. In a
crux the number stands by name, as `.doublePi`, where a constant's token carries
the value its slot held on that run.

## Refusing constants

A ``RunnerConfiguration`` can refuse constants by the type of their values,
with a ``ConstantFilter``: a problem's rule that its programs get no int
constant, say, or no constant at all.

```swift
let noInts = RunnerConfiguration(constantFilter: ConstantFilter(refusedStacks: [.int]))
let none = RunnerConfiguration(constantFilter: ConstantFilter(refusesEverything: true))
```

**A refused constant is left unbound for the run.** Its instruction pushes
nothing and leaves the same ``ErrorKind/missingConstant`` error as an empty
slot. The individual still holds the value, and the rest of its program runs.

**The rule is on the value, not the slot,** because a slot has no type. An
`IntItem` is refused under `[.int]` whichever slot holds it. Each type is
judged alone: a vector of ints is refused only under `[.vecInt]`, and a code
block that holds ints is a code block.

**Only constants are filtered.** A literal written in a program's code is not
a constant, and neither is a value an instruction reads from the run's state
(`.pushStepCount`, `.intStackDepth`). A search that keeps its programs as
genomes has no literals in them, so the filter then reaches every value a
program was given.

## Putting sets together

`merged(_:)` combines maps, with later ones winning, which is convenient for
laying an individual's own values over a shared set:

```swift
let shared = bindings([.constant(0): 10, .constant(1): 100, .constant(2): "seed"])
let constants = merged(shared, bindings([.constant(0): 42]))   // constant0 is 42
```

## How many slots

As many as a problem and an individual need: the families have no last member.
The language *lists* the first few of each wherever it lists its instructions:
ten inputs (`.input(0)` to `.input(9)`, ``PushInstruction/listedInputCount``)
and eighty constants (`.constant(0)` to `.constant(79)`,
``PushInstruction/listedConstantCount``). Those are the ones random code draws
from; any other member behaves the same way.

```swift
let runner = Runner()
runner.instructions(role: .input)       // the listed inputs
runner.instructions(role: .constant)    // the listed constants
runner.signature(of: .input(25))        // the same as .input(0)'s
```

Random code fills the listed constants by a convention of its own, ten of each
type (``PushInstruction/conventionalConstantStacks``). The language does not
check it.

## Inputs, constants and provenance

Inputs and constants belong to the *environment* of a run: they are supplied
from outside and are the same every time the same pairing is evaluated. So when
an item's crux mentions `.input0` or `.constant3`, it mentions them by name, and the
crux reproduces the item when it is run with the same inputs and constants.
That is also how the library can tell you whether an answer depends on its
inputs at all (``RunnerConfiguration/cruxInputTokens``). See <doc:Provenance>.

## See Also

- <doc:WritingPrograms>
- <doc:EvaluatingPrograms>
- ``TrainingCase``
- ``Individual``
- ``InputSlot``
- ``bindings(_:)``
- ``merged(_:)``
