# ``Plunge``

An interpreter for Plunge, a dialect of the Push programming language, built to
run the programs that genetic programming and other kinds of search produce.

## Overview

Genetic programming finds a program by search instead of by design: make many
candidate programs, run them, keep the best, vary those, and repeat. For that
to work, the candidates have to be runnable, and in an ordinary language almost
no randomly assembled program is.

Push is a stack-based language designed around that problem. It is meant to be
written by evolution instead of by people, and **every program runs, however
it was assembled**. An instruction that can't do its job leaves an error behind
and the program carries on. That makes Push a good target for genetic
programming, and for any other search that generates, varies and selects
programs.

Plunge is a dialect of Push. It keeps Push's central ideas (one stack for each
type, code that is also data, no program that fails to run) and adds
first-class loops, keyed variables, functions, instructions that work on whole
collections at once, and a record of how every result was made.
<doc:DesignOfPlunge> lists where it departs from other Push interpreters, and
why.

This package is the interpreter alone, and contains no search. You give it
programs and inputs; it runs them, concurrently and within strict limits, and
reports what you asked it to observe. The language has 1,481 instructions over
14 typed stacks: bools, numbers, text, vectors, code, loops, variables and
functions. Two more stacks collect what a program emits: its errors, and
whatever it prints.

If Push is new to you, that is the expected case, and the documentation is
written for it. You need to be comfortable reading code; you don't need to know
anything about genetic programming or stack languages.

### Where to start

- To run a first program, read <doc:GettingStarted>.
- To learn the language, read <doc:ThePushLanguage>. It walks through a program
  one step at a time, and spends its time on the two things newcomers find
  strangest: which argument is which, and what an instruction does when it
  can't run. Then read the articles under *The language* below.
  <doc:Vocabulary> defines the terms they use.
- To see what the language can do in a few tokens, read <doc:ShortPrograms>:
  eight small problems, each with a short program that solves it.
- To connect a search to the library, read <doc:WritingPrograms>,
  <doc:InputsAndConstants>, <doc:EvaluatingPrograms> and <doc:ObservingARun>.
- To understand what a run can and can't do, read <doc:HowTheInterpreterRuns>,
  <doc:ErrorsAndRefusals> and <doc:LimitsAndGuards>.

## Topics

### Essentials

- <doc:GettingStarted>
- <doc:ThePushLanguage>
- <doc:ShortPrograms>
- <doc:HowTheInterpreterRuns>
- <doc:DesignOfPlunge>
- <doc:Vocabulary>

### Using the library

- <doc:WritingPrograms>
- <doc:InputsAndConstants>
- <doc:Genomes>
- <doc:EvaluatingPrograms>
- <doc:ObservingARun>
- <doc:ErrorsAndRefusals>
- <doc:LimitsAndGuards>

### The language

- <doc:CodeAndControl>
- <doc:Iterators>
- <doc:Variables>
- <doc:SearchingTheStacks>
- <doc:Collections>
- <doc:Functions>
- <doc:Provenance>
- <doc:CruxForms>
- <doc:TaggingInstructions>
- <doc:InstructionReference>

### Running programs

- ``Runner``
- ``RunnerConfiguration``
- ``Individual``
- ``Genome``
- ``GenomePiece``
- ``GenomeEncoding``
- ``TrainingCase``
- ``InputSlot``
- ``ConstantFilter``
- ``InputMismatch``
- ``Pairing``
- ``CaseResult``
- ``EvaluationRequest``
- ``evaluate(request:)``
- ``evaluate(streaming:)``
- ``InterpreterSettings``

### Observing a run

- ``RecorderSpec``
- ``RecorderTarget``
- ``RecordingPolicy``
- ``RecordedTrace``
- ``Decision``
- ``RecordedRefusal``

### Writing programs

- ``PushProgram``
- ``program(_:)-(()->[Item])``
- ``program(_:)-([Any])``
- ``pushItem(_:)``
- ``bindings(_:)``
- ``merged(_:)``

### Items

- ``Item``
- ``IntItem``
- ``DoubleItem``
- ``BoolItem``
- ``CharItem``
- ``StringItem``
- ``VecIntItem``
- ``VecDoubleItem``
- ``VecBoolItem``
- ``VecStringItem``
- ``CodeItem``
- ``InstructionItem``
- ``IteratorItem``
- ``BindingItem``
- ``FunctionItem``
- ``ErrorItem``
- ``ErrorKind``
- ``Pretty``

### The language's vocabulary

- ``PushInstruction``
- ``InstructionName``
- ``PushStack``
- ``InstructionSignature``
- ``InstructionLift``
- ``RouteMap``
- ``Produces``
- ``BehaviorClass``
- ``InstructionRole``
- ``InstructionTag``
- ``InstructionTagging``
- ``TagFacet``
- ``TagProvenance``
- ``IteratorKind``
- ``PointsEmission``

### Recording provenance

- ``StandInItem``
- ``ProvenanceRecording``
- ``CallMeasure``
- ``CruxCompression``
- ``HistoryNode``
- ``SourceTrace``

### Forms of a crux

- ``DistilledCrux``
- ``DerivedConstant``
- ``CruxDependence``
- ``AbstractCrux``
- ``TunableCrux``
- ``TuningSite``
- ``TunerOverlay``
- ``ProgramForm``
- ``LoopMinimization``
- ``CruxCase``
- ``RebuiltLoops``
- ``CruxAnswer``

### Saving and sending items

- ``AnyItem``
- ``ItemArchive``
- ``ArchiveError``
- ``ItemBindingCoding``

### Testing

- ``RandomCode``
