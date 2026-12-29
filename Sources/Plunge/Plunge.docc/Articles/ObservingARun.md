# Observing a Run

Say what you want to know about a run before it starts, and read it from the
result afterward.

## Overview

A run reports nothing unless it is asked. The interpreter that ran a program is
thrown away when the run ends, so there are no stacks to inspect afterward.
Instead you describe, ahead of time, what to watch: each description is a
*recorder*, and what a recorder collects is a *trace*.

This design is what lets evaluation happen somewhere else. A ``RecorderSpec``
is a plain value with no closure in it, so it can be encoded and sent to
another process along with the programs, and the answer that comes back holds
exactly what was asked for and nothing more.

## Recorders

A ``RecorderSpec`` has a name, a target and a policy. Recorders go in the
``RunnerConfiguration``, and apply to every evaluation made with it:

```swift
let configuration = RunnerConfiguration(recorders: [
    RecorderSpec("answer", observing: .top(.int), keeping: .finalOnly),
    RecorderSpec("errors", observing: .count(.error), keeping: .finalOnly),
    RecorderSpec("steps", observing: .counter, keeping: .finalOnly),
    RecorderSpec("finished", observing: .isEmpty(.exec), keeping: .finalOnly),
])
```

The **target** (``RecorderTarget``) says what to look at:

| Target | Observes | Trace |
|---|---|---|
| `.top(stack)` | the top item of a stack | items |
| `.second(stack)` | the item below the top | items |
| `.nth(stack, depth:)` | the item at a depth, where 0 is the top | items |
| `.count(stack)` | how many items a stack holds | ints |
| `.isEmpty(stack)` | whether a stack is empty | bools |
| `.stack(stack)` | every item on a stack, top first | item lists |
| `.counter` | how many steps the run has taken | ints |
| `.pushes(stack)` | every distinct item pushed onto a stack during the run, in the order made | one item list |
| `.decisions` | every choice a conditional or a selection made during the run, in order | decisions |
| `.refusals` | every error the run recorded that was not starvation, in order, each with its step | refusals |

Copying a whole stack after every step is costly, so use `.stack` with
`.finalOnly` unless you want its history.

`.pushes` sees what `.stack` can't: the intermediate results a run makes and
then consumes, such as each partial result of a loop. An item counts once per
history node (dup and yank copies share one), and a literal once per value. It
is read once, at the end, whatever the policy. It can't see inside a sandbox:
a map, any other application of a function, or an iterator drained by a
collector such as `.vecFromIterator`. Only their collected results appear. An
iterator that is played or stepped runs its passes on the program's own stacks,
where they are seen.

`.decisions` keeps what a crux leaves out. A crux follows data, not control:
`.codeIf`, `.codeWhen` and `.codeDoIf` record nothing in any item's history, so
the Boolean that chose a branch is in no result's crux. Each ``Decision`` holds
that Boolean, history and all (the condition), the code block each way would
run, and the step. The same conditional reached on different cases gives the
same blocks, each case's condition, and which way it went. Like `.pushes`, it is
read once, at the end, and doesn't see inside sandboxes.

A **selection** is logged too (``Decision/selections``): a stack instruction
that picks by a computed depth or count (`.intYank`, `.codeShove`,
`.boolPopItems` and the rest), a binding looked up by a computed key
(`.bindingDeref` and kin), a point of a code block run by a computed index
(`.codeDoNth` and kin), or an input or a constant read by a computed slot
(`.inputNth`, `.constantNth`). Moving an item, or running or reading what a key,
an index or a slot found, records nothing in any history, so the int that
picked is in no crux either.
Its ``Decision`` holds that int, history and all, its ``Decision/options``, and
the one it ``Decision/chosen``. Depths and indices are clamped, so an option is
the lowest position for each different thing it could do; keys are the keys
bound within reach, top first, and an unbound key (a refusal) is the option past
the last. A selection that could do only one thing is no choice and isn't
logged.

For a read by slot, the options are the slots that hold a value, lowest first:
a run with inputs 0, 1, 2 and 4 has four options, and `2 .inputNth` takes the
third. A slot past either end is clamped to the end slot, as a depth is. A slot
between two options that holds nothing is not one of them: `3 .inputNth` in that
run refuses, as `.input3` would, and logs no decision. The value's own crux
keeps the lookup when the slot could differ from case to case, and is the
slot's token when it could not (<doc:InputsAndConstants>); the log holds the
choice in both cases, and is what a forced choice works on.

A **search for an item of matching size** is logged as a lookup by key. An
element-by-element instruction takes the top collection and the first one below
it of the same length, and a mask or a vector of counts is found the same way
(<doc:Collections>). The key is the length looked for, as an int whose history
is the asking of it, `( .input0 .vecIntLength 1 .vecIntPopItems )` for a
collection read from input 0. The options are the lengths the search could have
taken, from the top down, and a miss is the option past the last. Such a search
can't be forced: a collection of another length is one the instruction can't
pair. A search for a function is not logged, since what is on `.function`
follows from what the program did before.

A counted loop's **count** is logged as a selection named
``Decision/Naming/count``: `.codeDoCount`, `.codeDoTimes` and `.codeDoRange`
(and the function forms, which run as these), and `DupTimes`, which copies an
item n times a pass at a time. Its ``Decision`` holds the int
that set the count (for a range, its end, and its start in
``Decision/rangeStart``), with its history, and the number of passes in
``Decision/chosen``.

A loop that runs **while a Boolean holds** has no count to log: nothing sets how
many passes it makes but the Booleans its body leaves, one at a time. So each
test is logged as a conditional's decision. Every firing of `.codeWhile` or
`.codeDoWhile` takes a Boolean and decides whether another pass follows, and a
loop of n passes logs n + 1 decisions, the last of them false. Flipping one ends
the loop early, or lets it run one more pass and test again. `.functionWhile`
runs as `.codeWhile`. A long loop can fill the log; see the limit below.

An **iterator's passes** are logged as a count too, once, when its loop
starts: a play on an iterator that has taken no passes yet. What set the count
depends on the kind of loop.

- A loop over a collection has as many passes as the collection has elements.
  No int on any stack says so, so the log holds one made for it: the
  collection's length, with the history a program would have recorded by asking
  for it. For a loop over input 0 its crux is
  `( .input0 .vecIntLength 1 .vecIntPopItems )`, which gives the right count on
  any case.
- A counting iterator logs its end, and its start in ``Decision/rangeStart``,
  as `.codeDoRange` does.
- Where no instruction gives the count (the words of a string, the pairs of a
  vector, the points of a morph), it is an observed stand-in, true of that run
  only.

The count is what the loop was set to do when it began; a body that re-aims or
restarts its own iterator changes it afterward. A loop with an end can be
forced to another number of passes; one that walks a collection has no end to
move, and a forced count leaves it as it was. The collectors
(`.vecFromIterator`, `.codeFromIterator`) are not logged: they give one item
whose crux is the whole loop, so they hide no choice. An iterator stepped by
hand and then played is not logged either.

A delayed play (`.iteratorPlayDelayed`) takes an int first: how deep in the
rest of the program the loop queues its next pass, or, when the int is negative,
that this pass is the last. That int is logged as a pick by position, before the
loop's count.

`.refusals` keeps the other thing that can part two runs of one program: an
instruction that has its arguments and can't use them. `10 x .intQuot` refuses
where x is 0 and divides everywhere else, and from that step on the two runs
differ. Each ``RecordedRefusal`` holds the step and the error with its history,
whose crux reproduces the refusal from its arguments: `( 10 .input0 .intQuot )`.
A lookup that found nothing, a conversion with no answer, a push refused for its
size and a missing input are all recorded. Starvation is not: an instruction
with too few arguments took nothing, and what left the stack short was something
earlier.

Refusals are kept apart from decisions on purpose. A refusal has no other way
to go, so it can't be flipped or forced, and it takes no place among the
decisions; installing the recorder changes nothing about the decision log. Line
the two up by their steps.

A **counterfactual run** shows the branch a run didn't take. Name decisions in
``InterpreterSettings/flippedDecisions``, by their place among the run's
decisions (0 for the first), and each is taken the other way: the program runs
as though that Boolean had been the other one. The Boolean keeps its history, so
the logged decision has the same condition as in the plain run, marked
``Decision/flipped``. Run a program plainly and then once with each of its
decisions flipped, and every branch it reached is seen both ways, even when
every case went the same way. ``InterpreterSettings/forcedChoices`` does the same
for a selection, naming the option to take, and for a count, the number of
passes to make; the int keeps its history.
Conditionals and selections share one count of places.

The log keeps at most ``InterpreterSettings/maxLoggedDecisions`` decisions,
10,000 by default, and is cut off there. Decisions past the limit are still
counted as places, so one can still be flipped or forced.

The **policy** (``RecordingPolicy``) says how much to keep:

- `.everyStep`, the default, keeps one reading after each step: the whole
  history of that target, for tracing and debugging.
- `.finalOnly` keeps only the reading after the last step: the state the run
  ended in. Use it for scoring.

The difference matters at scale. An every-step recorder on a 5,000-step run
holds 5,000 readings, and with provenance recording on, each item among them
holds its own history. Kept for every run of a whole population, those traces
are the dominant cost of an evaluation. Record every step only for the runs you
mean to look at.

## Reading a trace

Each ``CaseResult`` has a dictionary of traces, keyed by recorder name. A
``RecordedTrace`` is an enumeration with one case for each kind of reading. Most
cases hold an array of optional readings, one for each step kept; the decision
log holds the run's decisions in order:

```swift
let result = await runner.evaluate(pairings: [pairing])[0]

if case .items(let readings)? = result.traces["answer"],
   let answer = readings.last ?? nil {
    print(answer.item.pretty())
}
if case .ints(let counts)? = result.traces["errors"], let errors = counts.last ?? nil {
    print(errors)
}
```

A reading is `nil` when there was nothing to observe: the top of an empty
stack, for example. That is why the code above writes `readings.last ?? nil`:
`last` is optional because the array may be empty, and the reading inside it is
optional too.

An item reading is an ``AnyItem``, a wrapper that makes any item `Codable`. Its
``AnyItem/item`` is the item itself. Cast it to a concrete type to read its
value:

```swift
if let int = answer.item as? IntItem { print(int.value + 1) }
```

Two details are worth knowing:

- With `.everyStep`, the reading at index *i* is the state after step *i* + 1.
  A program of three items that all run gives three readings.
- A run that takes no steps (an empty program) records nothing at all, so its
  traces are empty arrays even with `.finalOnly`.

## What to record

- **The answer.** Usually the top of one stack at the end. A problem with
  several outputs can use `.top` on several stacks, or `.nth` for several
  outputs on one stack.
- **Printed output.** Printing moves an item onto the `.print` stack (an
  iterator is copied there, and stays where it was), so what
  a program printed is a sequence of items, not text. `.stack(.print)` records
  all of them, top first, which is the latest first; reverse the list for the
  order they were printed. `.top(.print)` is the last item printed and
  `.count(.print)` how many there were. Each type has a print instruction
  (`.intPrint`, `.stringPrint`, `.codePrint` and the rest). No instruction can
  read `.print`, so a program can't change what it has printed.
- **Errors.** `.count(.error)` for how many, `.top(.error)` for the last one.
  See <doc:ErrorsAndRefusals>.
- **Whether the run finished.** A run stopped by the step limit leaves items
  on `.exec`, so `.isEmpty(.exec)` is false, and `.counter` has reached the limit.
  See <doc:LimitsAndGuards>.

## The rest of a result

Besides its traces, a ``CaseResult`` carries:

- ``CaseResult/individual`` and ``CaseResult/trainingCase``, the identifiers of
  the pairing it answers;
- ``CaseResult/unresolved``, true when the pairing named an individual or a
  training case the runner didn't have, in which case nothing ran;
- ``CaseResult/duration``, the time the run took, for finding the programs
  that are slow;
- ``CaseResult/cruxMentionsInput``, which says for each item recorder whether
  the final item depended on the inputs, when
  ``RunnerConfiguration/cruxInputTokens`` asks for it. See <doc:Provenance>.

## Histories don't travel by default

In memory, a recorded item keeps its history, and you can ask it for its
``Item/crux()``. Encoded, a trace keeps values only: ``AnyItem`` encodes an
item's type and value, and not its history. To save or send items with their
histories, put them in an ``ItemArchive``. See <doc:Provenance>.

## See Also

- <doc:EvaluatingPrograms>
- ``RecorderSpec``
- ``RecorderTarget``
- ``RecordingPolicy``
- ``RecordedTrace``
- ``CaseResult``
