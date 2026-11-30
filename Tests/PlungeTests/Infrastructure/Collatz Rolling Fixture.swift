//
//  Collatz Rolling Fixture.swift
//  PlungeTests
//
//  A history a Collatz Numbers search saved because rolling it ran long
//  (PlungeGP, 2026-11-29, `plunge-search --slow-dump`): an ItemArchive of the
//  distilled item and the original. 63 distinct nodes; rolling it took about a
//  minute in a debug build before the fix. Its rolled form nests copies of its
//  loops' bodies (one storage each) inside one another: 239 items, but 149
//  million characters written out in full, from a crux of under 4,000.
//

enum CollatzRollingFixture {
    /// The archive's JSON, split into lines only to keep them short.
    static let archive = ##"""
{"roots":[68,68],"nodes":[{"scalar":{"type":"instruction","read":{"value":5196,"type":"int"},"value":"input0"}
},{"scalar":{"type":"int","value":5196},"call":[0]},{"scalar":{"type":"instruction","read":{"value":5196,"type
":"int"},"value":"input0"}},{"scalar":{"type":"int","value":5196},"call":[2]},{"scalar":{"type":"instruction",
"read":{"value":5196,"type":"int"},"value":"input0"}},{"scalar":{"type":"int","value":5196},"call":[4]},{"scal
ar":{"type":"instruction","value":"intPeekMin"}},{"scalar":{"type":"instruction","value":"intSwap"}},{"scalar"
:{"type":"instruction","value":"intPop"}},{"scalar":{"type":"int","value":5196},"call":[3,5,6,7,8,7,8]},{"scal
ar":{"type":"int","value":5196},"call":[9,1,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[1,10,6,7
,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[10,11,6,7,8,7,8]},{"scalar":{"type":"int","value":5196}
,"call":[12,11,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[11,13,6,7,8,7,8]},{"scalar":{"type":"
int","value":5196},"call":[13,14,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[15,14,6,7,8,7,8]},{
"scalar":{"type":"int","value":5196},"call":[14,16,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[1
6,17,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[18,17,6,7,8,7,8]},{"scalar":{"type":"int","valu
e":5196},"call":[17,19,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[19,20,6,7,8,7,8]},{"scalar":{
"type":"int","value":5196},"call":[21,20,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[20,22,6,7,8
,7,8]},{"scalar":{"type":"int","value":5196},"call":[22,23,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"
call":[24,23,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[23,25,6,7,8,7,8]},{"scalar":{"type":"in
t","value":5196},"call":[25,26,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[27,26,6,7,8,7,8]},{"s
calar":{"type":"int","value":5196},"call":[26,28,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[28,
29,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[30,29,6,7,8,7,8]},{"scalar":{"type":"int","value"
:5196},"call":[29,31,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[31,32,6,7,8,7,8]},{"scalar":{"t
ype":"int","value":5196},"call":[33,32,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[32,34,6,7,8,7
,8]},{"scalar":{"type":"int","value":5196},"call":[34,35,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"ca
ll":[36,35,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[35,37,6,7,8,7,8]},{"scalar":{"type":"int"
,"value":5196},"call":[37,38,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[39,38,6,7,8,7,8]},{"sca
lar":{"type":"int","value":5196},"call":[38,40,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[40,41
,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[42,41,6,7,8,7,8]},{"scalar":{"type":"int","value":5
196},"call":[41,43,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[43,44,6,7,8,7,8]},{"scalar":{"typ
e":"int","value":5196},"call":[45,44,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[44,46,6,7,8,7,8
]},{"scalar":{"type":"int","value":5196},"call":[46,47,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call
":[48,47,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[47,49,6,7,8,7,8]},{"scalar":{"type":"int","
value":5196},"call":[49,50,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[51,50,6,7,8,7,8]},{"scala
r":{"type":"int","value":5196},"call":[50,52,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[52,53,6
,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[54,53,6,7,8,7,8]},{"scalar":{"type":"int","value":519
6},"call":[53,55,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[55,56,6,7,8,7,8]},{"scalar":{"type"
:"int","value":5196},"call":[57,56,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[56,58,6,7,8,7,8]}
,{"scalar":{"type":"int","value":5196},"call":[58,59,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":
[60,59,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[59,61,6,7,8,7,8]},{"scalar":{"type":"int","va
lue":5196},"call":[61,62,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[63,62,6,7,8,7,8]},{"scalar"
:{"type":"int","value":5196},"call":[62,64,6,7,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[64,65,6,7
,8,7,8]},{"scalar":{"type":"int","value":5196},"call":[66,65,6,7,8,7,8]},{"scalar":{"type":"int","value":5196}
,"call":[65,67,6,7,8,7,8]}]}
"""##.replacing("\n", with: "")
}
