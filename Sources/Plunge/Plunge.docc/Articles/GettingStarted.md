# Getting Started

Add the package, write a small program, and run it against some inputs.

## Before you start

Plunge runs programs written in a small stack language called Push. You will
rarely write those programs yourself. They are meant to be produced by a
*search*, such as genetic programming, which makes thousands of candidate
programs, runs each one on a set of test inputs, and keeps the ones that do
best. This library is the part that does the running. It takes programs and
inputs, runs them safely and quickly, and tells you what you asked to know.

Still, the quickest way to see how the pieces fit is to write one tiny program
by hand and run it, so that is what this page does. If stack languages are new
to you, don't worry about the program itself yet; <doc:ThePushLanguage> takes
that slowly.

## Add the package

Plunge is a Swift package. Add it to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/Vaguery/swift-plunge.git", from: "0.11.0"),
],
targets: [
    .target(name: "MySearch", dependencies: [
        .product(name: "Plunge", package: "swift-plunge"),
    ]),
]
```

The library needs Swift 6.4. On Apple platforms it needs macOS 26 or iOS 26,
and it also builds on Linux. Its runtime dependencies are `DequeModule` and
`OrderedCollections` from
[swift-collections](https://github.com/apple/swift-collections), and `RealModule` from
[swift-numerics](https://github.com/apple/swift-numerics).

## Run a program

You hand the library *programs* and *inputs*, and it hands back what you asked
it to observe. A search wants to run many programs on many inputs, so the API
is built around naming each of those and then asking for combinations. Four
types carry that conversation:

- ``Individual``: a program to run, with an identifier (and, optionally, the
  values of its constants).
- ``TrainingCase``: the inputs for one run, with an identifier.
- ``Pairing``: "run this individual on that training case".
- ``RecorderSpec``: what to observe while it runs, such as the top of a stack.

A ``Runner`` holds individuals and training cases, evaluates pairings of them
concurrently, and returns one ``CaseResult`` for each pairing.

This program squares its input. It has three items: push the input, push the
input again, multiply.

```swift
import Plunge

let square = Individual(id: "square", program: program {
    PushInstruction.input(0)
    PushInstruction.input(0)
    PushInstruction.intMultiply
})
let cases = [
    TrainingCase(id: "three", inputs: [.input(0): IntItem(3)]),
    TrainingCase(id: "minus five", inputs: [.input(0): IntItem(-5)]),
]

let runner = Runner(configuration: RunnerConfiguration(recorders: [
    RecorderSpec("answer", observing: .top(.int), keeping: .finalOnly)
]))
await runner.register(individuals: [square])
await runner.register(trainingCases: cases)

let results = await runner.evaluate(pairings: cases.map {
    Pairing(individual: square.id, trainingCase: $0.id)
})
for result in results {
    if case .items(let answers)? = result.traces["answer"], let answer = answers.last ?? nil {
        print(result.trainingCase, answer.item.pretty())   // three 9, minus five 25
    }
}
```

## What just happened

**The program.** `program { … }` is a result builder (``PushProgram``) that
turns instructions and Swift literals into items. A program is nothing more
than an array of items, and <doc:WritingPrograms> shows the other ways to make
one.

**The inputs.** Each training case gives a value for input 0. In Swift that
input is written `.input(0)`; when a program is printed it appears as
`.input0`, and that is how the rest of this documentation writes it. The same
program ran twice, once for each case, on a new interpreter each time, so
nothing from one run could leak into the other.

**The run.** Push keeps a separate stack for each type of value. On the first
case the interpreter took the program's three items one at a time:

1. `.input0` pushed 3 onto the `.int` stack.
2. `.input0` pushed 3 again, so `.int` held two 3s.
3. `.intMultiply` took both of them and pushed 9.

<doc:ThePushLanguage> explains the model, and <doc:HowTheInterpreterRuns> the
machinery.

**The recorder.** A Push program doesn't return a value. It leaves things on
stacks, and you say which stack holds the answer you care about. Here the
recorder named `answer` watched the top of the `.int` stack, and `.finalOnly`
kept only its last reading, the one taken when the program finished. A run
reports only what it was asked to, which keeps a search that runs millions of
programs from drowning in data. A recorder can also keep a reading for every
step, for tracing. See <doc:ObservingARun>.

**The result.** Each ``CaseResult`` holds one trace for each recorder, under
the recorder's name. A trace of items is an array of optional readings, which
is why the code asks for `answers.last ?? nil`: the array may be empty, and a
reading is `nil` when the stack was.

## When a program goes wrong

Change the program to multiply before it has pushed anything:

```swift
program {
    PushInstruction.intMultiply
    PushInstruction.input(0)
}
```

In most languages this would be an error that stops everything. Here nothing
throws and nothing stops. When `.intMultiply` runs, the `.int` stack is empty,
so it has nothing to multiply. Three things happen:

- it leaves an item on the `.error` stack, saying it was short of arguments;
- it takes nothing, since there was nothing to take;
- it is set aside on the `.function` stack, as a function still waiting for two
  ints, where a later instruction could make use of it.

Then the run simply carries on to the next item, which pushes the input. So
with an input of 3 the program ends with 3 on `.int`, one error on `.error`,
and one function on `.function`. The answer recorded is 3, the input itself.

This is the central idea of Push: **every program runs**, whatever is in it. A
search depends on that, because nearly all the programs it tries are wrong, and
it needs each of them to run to the end and be scored. To see what went wrong,
add a recorder for the errors:

```swift
RecorderSpec("errors", observing: .count(.error), keeping: .finalOnly)
```

<doc:ErrorsAndRefusals> describes everything that can land there.

## Where to go next

- <doc:ThePushLanguage> explains what a Push program is and how it computes.
- <doc:InputsAndConstants>, <doc:EvaluatingPrograms> and <doc:ObservingARun>
  cover the rest of the conversation between a search and the library.
- <doc:LimitsAndGuards> describes what keeps every run finite.
- <doc:InstructionReference> lists every instruction.
