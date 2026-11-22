# NutShell Cache v1.3 — Two-entry L1 MSHR contract

**Status:** This document describes the implemented v1.3 RTL contract. It does
not claim ASIC/PPA sign-off. Functional and scenario evidence, including exact
source fingerprints and remaining gaps, is maintained in
[`dv/v1.3_nonblocking_l1_validation.md`](dv/v1.3_nonblocking_l1_validation.md)
and the current sign-off report.

## Implemented contract

1. Each L1 tracks up to two accepted requests that need MESI service. The
   contexts can independently issue coherence requests for different lines;
   a tested same-core pair handshook at Directory before either miss response.
2. The existing CPU request/response interface is unchanged and has no
   incoming Request ID. Internal transaction IDs associate Grant/refill work
   with a context. Miss responses retire in per-core acceptance order. The
   existing resident-read Hit-under-Miss path is a separately checked response
   class and may bypass an older miss where its eligibility conditions hold.
3. Same-line requests are not merged: the later request is held and re-looked
   up after the earlier request progresses. A third request is backpressured
   while both local contexts are occupied; request payload is held stable.
4. Refill beats are associated with their live transaction. The shared L1
   array has serialized refill/write ownership and arbitration for metadata,
   store, Snoop, and replacement activity. A second miss needing replacement
   waits for the replacement path; two simultaneous victim replacements are
   not promised.
5. Reset cancels the local contexts under the coordinated subsystem reset
   contract. Tested reset cancellation and later ID reuse do not prove every
   reset phase or every simultaneous two-miss reset schedule.
6. Directory contexts, refill MSHRs, shared line-engine ownership, and AXI
   outstanding requests are independent resources. Their observed occupancy
   must be reported separately; a peak at one layer does not establish a peak
   at another.
7. MESI, shared L2, Directory, AXI, MMIO, and APB interfaces/capacities are
   unchanged in this verification increment.

## Evidence and limits

The recorded directed evidence includes two different-set misses from one L1
accepted by Directory before the first response, four total live misses (two
per core), out-of-order AXI read-ID return association, per-core FIFO miss
response checking, MSHR-full backpressure, same-line replay, reset cancellation,
secondary Store handling, and owner-data Snoop progress with two local miss
contexts. The historical run and tool/source fingerprints are recorded in the
validation report. It used a dirty source snapshot based on an earlier commit;
those results are not represented as clean-HEAD evidence. WP8 reruns must bind
results to the final clean source SHA.

The following remain separate required closure points unless a newer test with
an independent checker is recorded:

- same-set/victim collision with clean and dirty victims and arrival-offset
  sweep;
- dirty replacement PutM versus peer owner-data Snoop/GetS/GetM with two
  contexts live;
- the four cross-core same-line GetS/GetM combinations and I/S/E/M starting
  states;
- representative Store byte masks against refill beat timing;
- hit behavior while both MSHRs are full (specified behavior: backpressure
  until a miss retires);
- two-issued-miss reset at AR-before-R, partial R, array refill, and
  Grant-before-ack phases;
- transaction-ID wrap with multiple live contexts and exhaustive
  response/backpressure interleavings.

Any discovered RTL failure is reported with a replayable seed/trace. Product
RTL is frozen for the v1.3 verification closure work; the failure is not hidden
by relaxing a checker, changing expected data, or adding a waiver.

## Resource and ordering contract

- Up to two local MSHRs per L1; up to four allocated contexts system-wide.
- Same-core miss responses retire in accepted order; no cross-core response
  ordering is imposed.
- Grant/refill association uses the live internal transaction ID, which must
  not alias another live transaction in its source namespace.
- Same-line duplicate requests are serialized, not merged.
- Replacement is serialized through the existing per-core replacement
  controller. Do not remove its admission interlock without a separately
  associated replacement context and regression evidence.
- A full local MSHR bank backpressures a new miss and, by current policy, a
  resident hit that cannot use the available hit-under-miss eligibility path.
- Shared L2/Directory and AXI capacity changes, L2 banking, additional SRAM
  ports, and an upstream CPU Request ID are out of scope.

## Related documents

- [Detailed miss-under-miss rules and evidence matrix](l1_miss_under_miss_v1_3_phase2_contract.md)
- [RTL architecture and state ownership](rtl_architecture.md)
- [v1.3 validation history](dv/v1.3_nonblocking_l1_validation.md)
- [Testplan-to-coverage matrix](testplan_to_coverage_matrix.md)
