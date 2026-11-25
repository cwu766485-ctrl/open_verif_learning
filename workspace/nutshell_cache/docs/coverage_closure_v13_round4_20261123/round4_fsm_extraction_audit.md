# Round 4 FSM Extraction Audit

## Result

**FSM extraction audit: PARTIAL / OPEN.** The raw datasets provide Verilator-extracted FSM counters, but the retained Round 4 artifacts do not contain a complete mapping from every extracted state/arc point to a reviewed RTL transition graph. Therefore, zero-count arcs are not classified as unreachable, and no waiver is inferred from the extraction report.

## Main Top extracted counters

| Extracted FSM group | State hits / points | Arc hits / points | Audit status |
|---|---:|---:|---|
| `DirectoryController` | 18/40 | 9/36 | Extractor output observed; point-to-RTL transition review incomplete |
| `MesiL1MissContext` | 19/28 | 5/24 | Extractor output observed; point-to-RTL transition review incomplete |
| `MesiL1SnoopEngine` | 10/12 | 4/10 | Extractor output observed; point-to-RTL transition review incomplete |
| **Main Top total** | **47/80** | **18/70** | Raw extracted totals only |

These are counts from the Main Top dataset. Independent block/AXI Tops have different extraction scopes and are not combined with this table.

## What is and is not established

Established:

- Main Top Raw `.dat` has 80 extracted state points and 70 extracted arc points for the listed FSM groups.
- The current Main Top dataset hit 47 state points and 18 arcs.
- The retained point-level Main Top comparison has no point identity changes between Round 3 and Round 4.

Not established:

- A complete source-derived transition graph for all three FSMs, including every current state, guard, and next state.
- Whether all extracted points correspond one-to-one with architecturally meaningful RTL transitions.
- Whether reset-related multiple assignments or extraction heuristics omit or duplicate transitions.
- Reachability of any individual zero-count state/arc.
- Independent monitor evidence for every RTL transition.

No zero-count state or arc is classified `PROVEN_UNREACHABLE` or `TOOL_EXTRACTION_LIMITATION` in this report. Those classifications require an explicit source/parameter analysis or reproducible proof. Formal was not run in Round 4.

## Required next audit

For each FSM, derive a source-level table with `RTL source/line, instance, current state, guard, next state, reset behavior, extracted point ID, raw count, existing test, independent checker, disposition`. Compare that graph against the Verilator point inventory. Separately investigate reset and error transitions and preserve the original FSM instrumentation denominator. If an arc cannot be mapped to an extractor point, label the mapping issue as unresolved rather than converting it to a hit or waiver.

## Sign-off

FSM State/Arc closure remains **OPEN**. The reported raw counters are valid dataset observations, not proof that the FSM transition obligations are complete.

