# Contributing

The library is under intense development, with major architectural changes
planned before version 1.0. Contributions and feedback aren't being sought until
those are finished.

## Working on the code

How to build, test and document changes to the interpreter. Read
[ARCHITECTURE.md](ARCHITECTURE.md) first for how the pieces fit, and
[STYLE.md](STYLE.md) for how to write about the language: the names for
values, items and stacks, how instructions and programs are written, and the
vocabulary the documentation shares.

## Build and test

```sh
swift build
swift test
```

The suite has about 2,000 tests and takes a minute or two. Most of the time is
in `Tests/PlungeTests/Acceptance Tests (Slow)/`: fuzzers that run random
programs and replay every result's history, and stress runs. While working on one
area, run its suites with `swift test --filter`, and run the whole suite before
committing a change to the language.

The tests are grouped by what they cover:

| Folder | Covers |
|---|---|
| `Behaviors/` | instructions, one suite per family |
| `Infrastructure/` | the interpreter, provenance, limits and the language tables |
| `Runner Tests/`, `Public API Tests/` | the public boundary |
| `Generation Tests/` | random code, genomes, backward chaining |
| `Documentation/` | the instruction reference, the article and README examples, and the stated counts |
| `Acceptance Tests (Slow)/` | fuzzing, crux replay, stress and measurements |
| `Analysis Tools/` | tools for studying runs, off unless asked for: which program tokens each result comes from, a program combed into its results' cruxes, a stream of code harvested for cruxes |

`Test Support.swift` holds the helpers every suite shares. Write a program by
instruction name as `instructions(.input(0), .constant(0), .intAdd)`, and use
`instruction(.intAdd)` for one instruction inside an array that also holds
literal items: `[IntItem(2), IntItem(3), instruction(.intAdd)]`.

Several tests pin counts that describe the whole language: how many
instructions are in each Behavior class and role, and the shape of the
input-output map. Adding instructions changes them on purpose; update them and
say so in the commit. The README and the DocC landing page also state the
instruction and stack counts in prose; `Stated Counts Tests.swift` fails until
they match the language.

## Adding an instruction

1. Add the case to `InstructionName` in `Instruction Infrastructure.swift`.
2. Add its shorthand to `PushInstruction+Names.swift`, so that `.intAdd` can be
   written where a `PushInstruction` is wanted. That file is generated, but the
   package won't compile without the line, so add it by hand and regenerate the
   file afterward (below).
3. Write the Behavior in the matching file in `Behaviors/`, preferably with a typed
   constructor (`Typed Operations.swift`), and give it a summary with
   `.described("…")`.
4. Register it in that file's dictionary. A new file's dictionary also needs a
   line where `Interpreter.swift` assembles the language.
5. If it is a scalar instruction applied across a collection, list the pair in
   `InstructionLifts.swift`. `Instruction Lift Tests` then runs it against its
   scalar on every element.
6. Test it in `Tests/PlungeTests/Behaviors/`. If its body reads a stack beyond
   its arguments, include the case where an argument is the only item there
   (*Never use an argument twice*, below).
7. Regenerate the name list and the instruction reference (below), and update
   any pinned counts.

```sh
PUSH_WRITE_NAMES=1 swift test --filter InstructionFamilyTests
```

The language's conventions:

- **Name an instruction for the stack it works on**: `.intAdd`, `.codeDo`,
  `.bindingDeref`. A verb follows its source stack when it makes something from
  it (`.intQuote`, `.intRef`). A branch, loop or combinator is named for `.code`,
  where its code blocks are (`.codeIf`, `.codeDoTimes`), not for `.exec`, where
  it puts what runs next. Only an instruction that stops or measures the rest of
  the program is named for `.exec`.
- **Write arguments in written order**: the order a program pushes them. The
  thing worked on comes first and whatever chooses from it comes last: the
  container and then what is sought (`v x .vecIntIndexOf`), the collection and
  then its index, mask, positions or counts (`v m .vecIntKeepWhere`), two
  values and then the bool that chooses (`x y b .intChoose`, true picking the
  first). Fillers for a function's holes follow the same order.
- **Return a result or an error, never nothing**: arguments of the wrong value are
  a `Refusal`, never a silent no-op. An instruction that looks for something and
  finds nothing refuses too (a *miss*, with the `notFound` kind). No instruction
  answers −1, or a length, to mean "not found". The one exception is a question
  whose answer is a collection, such as "where are all of them": none is an
  empty collection.
- **Queries read and leave their arguments**; transforms consume their subject. A
  non-destructive form of a consuming instruction is a `Peek` form. A mask, a
  vector of positions or a vector of counts is read and left, even by an
  instruction that takes the collection.
- **Never use an argument twice.** An argument is out of play while its
  instruction works, whether it is taken or read and left: think of a read
  argument as popped for the length of the work and put back at the end. The
  planner gives each declared requirement an item of its own, so two arguments
  on one stack are always two items. The risk is a body that looks at a stack
  again once its arguments are gathered (through a `ReadContext`: for a
  function's fillers, a search, a count). An argument it only read is still on
  that stack, and `context.items(of:)` hands it back. Read the stack with
  `context.itemsBesideArguments(of:)`, or declare what you need as a
  requirement. Until 2026-12-30 forty collection queries could fill a
  function's hole with their own collection this way, and recorded the one item
  as two (#155). Test such an instruction with its argument as the only item of
  its type on the stack: it should starve, miss or refuse, and never answer.
- **Code block arguments come from `.code`**, never from `.exec`. Nothing takes
  an item from `.exec` or rearranges it.
- **Clamp indices and counts** into range rather than refusing them. Never wrap
  one round with a remainder.
- **Pair two collections by equal length.** The second is the first one down
  the stack as long as the top one (`Behavior.sameLength`), and none is a miss.
  Don't truncate the longer or recycle the shorter.
- **Agree with the scalar.** A form that applies a scalar instruction to every
  element gives what the scalar gives and refuses where it refuses, naming the
  index. Share one definition between them (`IntArithmetic`,
  `DoubleArithmetic`) so they can't drift apart.
- **End the name as its family does.** The type of a one-value argument ends
  the name (`.vecIntAddInt`); `Each` ends an element-by-element test that gives
  a vector of bools; `Pairwise` ends an element-by-element operation whose bare
  name already means the whole collection. [STYLE.md](STYLE.md) has the rules.
- **A redundant instruction is welcome.** One instruction that does what
  several others can do together gives a search another route. Say what it
  duplicates, and build it.
- **Nothing random**: an instruction's result depends only on its arguments and
  the run's state.
- **Record history** through the typed constructors, or by hand following the
  provenance laws in `Items.swift`. The crux fuzzers (`Crux RoundTrip Tests`) replay
  every result of every instruction and will find a history that doesn't
  reproduce its value.

## Summaries and the instruction reference

Every instruction has a one-sentence summary, declared with `.described(…)`,
written as [STYLE.md](STYLE.md) describes. The DocC instruction reference is generated from these summaries and the
Behaviors' declarations. After changing the language, regenerate it:

```sh
PUSH_WRITE_REFERENCE=1 swift test --filter InstructionReferenceTests
```

Without the variable, the same test fails if the committed pages are out of date.

## Documentation

The DocC catalog is `Sources/Plunge/Plunge.docc/`. Build or
preview the site with the DocC plugin:

```sh
swift package --disable-sandbox preview-documentation --target Plunge
swift package --disable-sandbox generate-documentation --target Plunge
```

Code in the articles is compiled and run by the two example suites in
`Tests/PlungeTests/Documentation/` (`Documentation Examples Tests.swift` for
the language articles, `Documentation Usage Examples Tests.swift` for the
articles on using the library). They import the module without `@testable`, so
examples can use only the public API. Change an example in both places.

Public API needs a documentation comment, and the articles share one
vocabulary and one notation. [STYLE.md](STYLE.md) sets out both; the DocC
*Vocabulary* article defines the terms for readers.

## Code style

- Swift 6 with strict concurrency; the package is `nonisolated` throughout.
- Run [SwiftLint](https://github.com/realm/SwiftLint) on the files you change,
  and add no new violations. `.swiftlint.yml` records the conventions the code
  follows on purpose (short closure names, the `_Behavior` suffix, `as!` on
  planner-checked arguments); keep lines within 120 characters.
- One commit per change, with a message that says why.
