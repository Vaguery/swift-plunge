# Variables and Bindings

Name a value with an int key, look it up later, shadow it, and bind it for the
length of a code block.

## Overview

On a stack, a value is reachable only while it is near the top. A variable lets
a program put a value aside under a name and get it back from anywhere, however
the stacks have changed in between.

The `.binding` stack holds **bindings**: pairs of an int key and any item,
written `«bind: 3 -> "x"»`. A variable is every binding with one key. The topmost is
its current value; older ones below it are shadowed, not lost, so each variable
is a stack of its own values.

Where an instruction takes both a value and a key, the value is written first
and the key last, as a collection comes before its index: `7 3 .intRefAs` binds
the value 7 under the key 3.

Instructions that work on the stack are named for it, as everywhere in the
language: `.bindingDeref`, `.bindingPopKey`. The one exception is the verb
**ref**, which makes a binding *from* another stack's item, just as `.intQuote`
makes a code block from an int: `.intRef`, `.stringRef`, and so on.

## Keys

Keys are ints, and any int can be a key, negative ones included. Because keys
are ints, a program can compute them: arithmetic can turn one key into another,
which no fixed set of names would allow.

The `.binding` stack is empty when a run starts. The keys divide in two:

- **Fresh keys are negative.** A key the interpreter hands out, for `.intRef`
  and its kin, comes from a counter that starts at −1 and counts down: −1, −2,
  −3. They are the same in every run of the same program: nothing about a key
  is random.
- **The keys from 0 up are the program's own.** Nothing is bound there unless
  the program binds it, so a program can use a computed int as a key (a score,
  a char's code, a position) and build a table: a lookup, a tally or a
  grouping. A search for the nearest key at or below a number
  (`.bindingFloorKey`) finds only what the program put there.

The inputs are not on `.binding`. To read an input by a computed number, use
`k .inputNth` (<doc:InputsAndConstants>). Until 2026-12-22 each input was also
bound under its slot number and fresh keys counted up from 10, which put both
in the way of any table keyed by small ints.

## Binding and looking up

`.intRef` (and `.boolRef`, `.stringRef`, `.codeRef`, one for each type of value)
binds a copy of the top item of its stack to a fresh key, leaves the item where
it was, and pushes the key onto `.int`:

```
7 .intRef                        →  .binding holds «bind: -1 -> 7»; .int holds -1 7
```

Lookups read a key from the top of `.int` and leave it there:

- `.bindingDeref` runs what the key holds. A code block's contents run, and any
  other item lands on its stack.
- `.bindingDerefToCode` delivers it to `.code` as data, a code block as it is
  and anything else wrapped in a one-item code block.
- `.bindingDerefFrom` and `.bindingDerefToCodeFrom` take a depth from `.int` and
  look from there down, which reaches the older, shadowed bindings of the same
  key.

A key with no binding is a miss: the lookup refuses with a *not found* error and
pushes nothing.

## Assignment

`.intRefAs` (one for each type) is assignment: it takes a value and a key and
binds the one to the other, shadowing whatever that key held before. The key is
on top, so for ints the value is just below it:

```
7 3 .intRefAs                    →  key 3 now holds 7
"x" 3 .stringRefAs               →  key 3 now holds "x", and 7 is shadowed
```

A key isn't tied to a type: key 3 held an int and now holds a string.

`.bindingRekey` gives the top binding a new key, whatever its type. So `7
.intRef .intPop 3 .bindingRekey` also binds 7 to key 3, but leaves the 7 where
it was (the pop clears the fresh key that `.intRef` pushed).

## Scoped bindings

`.intWith` (one for each type) binds the top item of its stack for the length of
a code block taken from `.code`, then removes the binding. Inside the code
block, the binding's key is on top of `.int`:

```
5 ( .bindingDerefToCode ) .intWith     →  .code holds ( 5 ); the binding is gone
```

`.bindingScope` does the same for a key that is already bound:
`k ( body ) .bindingScope` runs the body, then pops k's binding.

## Removing bindings

Each removal pops a key's topmost binding, so its previous value comes back:

- `.bindingPopKey` discards it.
- `k .bindingFlushKey` discards every binding of k at once, the shadowed ones
  included, and leaves the other keys alone. A key with no binding is left as
  it is, with no refusal.
- `.bindingDo` runs its value as it pops it, as `.codeDo` runs the code block it
  takes: `.bindingDeref` is the reading form, `.bindingDo` the consuming one.
- `.bindingUnpack` takes the top binding apart, its value onto its own stack (a
  code block as data) and its key onto `.int` above it. `.bindingUnpack
  .intRefAs` puts an int binding back as it was.

## Asking about keys

These read a key from `.int` and leave it. An unbound key is an answer here, not
a refusal:

- `.bindingContainsKey` gives whether the key is bound.
- `.bindingOccurrencesOfKey` gives how many bindings it has, the shadowed ones
  included.

## Finding keys

Each of these refuses when there is nothing to find:

- `.bindingKeyDepth` gives how deep a key's topmost binding is.
- `.bindingNearestKey` gives the bound key nearest a given int.
- `.bindingFloorKey` gives the largest bound key at or below it, and
  `.bindingCeilingKey` the smallest at or above it.
- `.bindingKeyOf` gives the key bound to a value, the value given as a code
  block on `.code`.

They are useful because keys are ints: arithmetic can walk from one variable to
the next, and these find the bound keys near wherever it lands.

`.bindingFreshKey` pushes a fresh key without binding anything.

## Tables

Because keys are ints and a key keeps its older bindings, `.binding` can hold a
table, and a vector of keys reads or writes many entries at once. The keys from
0 up are free for this: fresh keys are negative, and nothing else is bound
there.

**Writing a table.** `v keys .vecIntBindEach` binds v[i] under keys[i]. There is
one for each vector, and `.stringBindEach` binds a string's chars. It takes the
collection and leaves the keys:

```
"DCBA" [60, 70, 80, 90] .stringBindEach     →  60 holds 'D', 70 'C', 80 'B', 90 'A'
85 .bindingFloorKey .bindingDeref           →  .char holds 'B'
```

The second line is a step function: the greatest key at or below 85 is 80.

**Reading several entries.** `keys .stringFromBindings` gives the newest value
under each key, as a collection, and leaves the keys. With each char's code as
its key, a substitution is a table and one lookup:

```
"xyz" [97, 98, 99] .stringBindEach          →  'a' (97) holds 'x', 'b' 'y', 'c' 'z'
[99, 97, 98, 97] .stringFromBindings        →  .string holds "zxyx"
```

A key that holds no value of the type asked for is a miss, and the whole lookup
refuses and names the key.

**Grouping.** A key that is bound twice keeps both values, so binding each
element under a computed key sorts the elements into groups. `k .vecIntFromKey`
gives everything under k, oldest first. Numbers grouped by their last digit:

```
[12, 25, 32, 45, 52] [2, 5, 2, 5, 2] .vecIntBindEach
2 .vecIntFromKey                            →  .vecInt holds [12, 32, 52]
.bindingKeys                                →  .vecInt holds [2, 5]
[0, 2, 5] .vecIntFromKeyDepths              →  .vecInt holds [0, 3, 2]
```

`.bindingKeys` gives the distinct keys bound, ascending.
`keys .vecIntFromKeyDepths` counts the bindings of each key, with a 0 for a key
that has none: a tally. `FromKey` skips values of another type, and gives an
empty collection for a key with none.

**One entry at a time.**

- `k ( default ) .bindingDerefOr` runs what k holds, as `.bindingDeref` does,
  and runs the default code block where `.bindingDeref` would refuse.
- `a b .bindingMoveKey` gives key a's newest binding the key b and puts it on
  top of `.binding`, where it shadows any older binding of b. The older
  bindings of a stay under a. It refuses when a is unbound.
- `k f .bindingMemo` pushes the value bound to k. When k is unbound, it applies
  a function of an int to k, pushes the result and binds it under k, so the
  next lookup of k finds it. The function is the topmost one whose first hole
  is an int and whose result is a value, not itself a binding, and it is taken
  either way. It runs in its
  own sandbox, as every function does (<doc:Functions>), and cannot see
  `.binding` from there: a function cannot look up its own earlier results.

## Bindings as data

`.bindingQuote` turns a binding into the code block `( k value )`, and
`.bindingFromCode` turns such a code block back into a binding. A binding
written in a program lands on `.binding`, as a code block lands on `.code`.

## See Also

- <doc:BindingInstructions>
- <doc:InputsAndConstants>
- <doc:SearchingTheStacks>
