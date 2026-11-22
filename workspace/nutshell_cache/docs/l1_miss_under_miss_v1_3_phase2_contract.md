# v1.3 Same-L1 Miss-under-Miss Contract

**Status:** implemented in RTL and integrated. This contract distinguishes the
implemented behavior from combinations that still need directed verification.
The historical focused run is described in
[`dv/v1.3_nonblocking_l1_validation.md`](dv/v1.3_nonblocking_l1_validation.md);
its recorded evidence came from a dirty source snapshot. It is not clean-HEAD
sign-off evidence. The final report must use reruns tied to its exact source
SHA and tool versions.

## CPU interface and transaction rules

- Each L1 has two miss contexts. Two different-line misses from one core may
  independently handshake at Directory before either miss response retires.
- The public CPU request/response interface remains unchanged and has no
  incoming request ID. Internal transaction IDs route Grant/refill events to
  live contexts. Miss responses retire in that core's request-acceptance
  order; the resident-read Hit-under-Miss bypass is a distinct, explicitly
  checked response class. There is no cross-core response ordering rule.
- A same-line request is backpressured and re-looked-up; requests are not
  merged. A third outstanding miss is held while both local entries are live.
- A context captures request address, operation, data, byte mask, accepted
  order, transaction ID and lifecycle state. Stores commit only after MESI
  permission and array arbitration. Reset cancels live local associations
  according to the coordinated reset contract.
- Transaction ID allocation must avoid reuse while an ID is live. ID wrap
  under multiple live contexts remains a separate test obligation.

## Shared resources and conflicts

Each L1 has one MESI controller, one Snoop path and one replacement controller.
The secondary miss path can issue a second different-set coherence request, but
two MSHRs do not imply two replacement engines or two physical array ports.
Refill, store, metadata commit, Snoop and replacement accesses remain arbitrated;
refill beats must stay associated with their transaction and are streamed to
the array without interleaving partial lines. A miss requiring a live victim
waits for the existing replacement transaction to release the way.

Directory contexts, refill MSHRs, shared line-engine ownership, and AXI read or
write outstanding transactions are separate resources and measurements.
Their capacities and interfaces are unchanged. Same-set interlocks and shared
line/array ports may serialize progress. No claim is made that every four-miss
traffic mix sustains four requests at each layer.

When both local MSHRs are occupied, a new miss is backpressured. A resident hit
that does not satisfy the existing bypass conditions is also backpressured
until capacity is available. This is the current policy, not an unimplemented
feature request.

## Directed evidence recorded so far

The historical targeted run records:

| Scenario | Observation/check | Recorded result |
|---|---|---|
| Same-core different-set misses | Two Directory handshakes before the first CPU miss response; IDs and cycles checked | PASS in recorded dirty-snapshot run |
| Four cold misses | Two contexts/core; Directory, refill MSHR and AXI R peaks measured separately | PASS in recorded dirty-snapshot run |
| Reordered AXI R IDs | Per-ID line/beat association and per-core response order checked | PASS in recorded dirty-snapshot run |
| Full-bank backpressure | Third request held until a context retires | PASS in recorded dirty-snapshot run |
| Same-line duplicate | No duplicate transaction; held request re-lookup checked | PASS in recorded dirty-snapshot run |
| Reset cancellation | Local contexts canceled and later traffic recovers | PASS for tested reset phase |
| Secondary Store / owner-data Snoop | Data and lifecycle checked while contexts are live | PASS for tested schedules |

The test names, seed values, cycle events, resource peaks, exact historical
source fingerprint and artifact paths are in the linked validation report.
Do not interpret these rows as clean-HEAD regression or full closure until
WP8 reruns the tests against one clean source SHA.

## Remaining directed closure matrix

| Rule | Required legal stimulus and checker | Status |
|---|---|---|
| Same-set/victim | Fill a set, then issue two same-set misses; sweep relative arrival timing; separately check clean and dirty victims, reserved `(set, way)` uniqueness and Put completion | OPEN |
| Dirty replacement/Snoop race | Keep two misses live, cause a dirty PutM victim, and issue peer GetS/GetM to that victim; check PutAck/Grant order, data, final directory and bounded completion | OPEN |
| Cross-core same-line misses | GetS/GetS, GetS/GetM, GetM/GetS, GetM/GetM; offsets 0…N and initial I/S/E/M states; check SWMR, data, directory, and both completions | OPEN |
| Store/refill byte masks | Single-byte, halfword, full-word, sparse masks before first refill beat, between beats and after last beat; independent byte-addressed model | OPEN |
| Both MSHRs full hit/miss | Hold request stable under full occupancy, ensure no loss/reordering, then check exactly-once completion after retirement | OPEN; behavior is backpressure |
| Reset phase matrix | With two issued misses, reset at AR-before-R, partial R, array refill, and Grant-before-ack; check epoch cancellation, no stale response, ID reuse | OPEN |
| ID wrap under occupancy | Allocate/recycle IDs through wrap with two contexts live; check no live alias and correct line association | OPEN |

Each rule must map to a test function, independent checker, observed monitor
events, and checked coverage bin. Credit is added only after the checker passes.
A negative result is preserved as a failure/reproducer; it is not converted into
an OPEN-free result or a waiver.

## Historical source-ownership notes

Earlier sections of the proposal described a single-issued-miss design before
the secondary issue/refill path was implemented. Those statements are retained
as design history in Git, not as the current contract. Current RTL ownership is
summarized in [`rtl_architecture.md`](rtl_architecture.md).
