"""Report testbench-observed FSM updates against a reviewed RTL inventory."""

from __future__ import annotations

import argparse
import csv
import json
from collections import Counter
from dataclasses import dataclass
from pathlib import Path

from dv.coverage import coverage_raw_runs
from dv.coverage.rtl_coverage_dataset_manifest import ROOT, file_sha256, source_fingerprint

OUT = ROOT / "reports/coherence/rtl_fsm"
NATURAL_SEEDED = tuple(f"natural_{seed}" for seed in (
    "00000001", "00001234", "5EEDC0DE", "DEADBEEF", "2468ACE0",
))
NATURAL = ("natural_smoke", *NATURAL_SEEDED, "natural_multisnoop", "natural_directed")
INTEGRATED_ENGINE_FAULTS = {f"diagnostic_engine_fault_{i}": i for i in (*range(10), 12, 13, 14)}
BLOCK_ENGINE_FAULTS = {f"block_engine_fault_{i}": i for i in range(15)}
DIAGNOSTIC = ("diagnostic", "diagnostic_directed", *INTEGRATED_ENGINE_FAULTS)
BLOCK = ("engine_block", "block_invalid", *BLOCK_ENGINE_FAULTS)
Point = tuple[str, str, int, int]


@dataclass(frozen=True)
class Machine:
    source: str
    states: tuple[str, ...]
    arcs: tuple[tuple[int, int], ...]
    excluded: dict[tuple[int, int], str]


def machine(source, prefix, names, edges, excluded=None):
    # The states appear in RTL encoding order. An edge row lists its source
    # code followed by every distinct destination code for that source.
    arcs = []
    for row in edges.split():
        origin, targets = row.split(":")
        arcs.extend((int(origin), int(target)) for target in targets.split(","))
    return Machine("rtl/" + source, tuple(prefix + name for name in names.split()),
                   tuple(arcs), excluded or {})


PRIMARY = machine("l1/MesiL1Controller.sv", "CPU_",
                  "IDLE SEND_REQ WAIT_GRANT REFILL META_WRITE RESP ERROR",
                  "0:1,4,5,6 1:2 2:3,4,6 3:4,6 4:5 5:0")
SECONDARY = machine("cluster/DualL1MesiCluster.sv", "SEC_",
                    "IDLE SEND WAIT_GRANT REFILL META COMMIT",
                    "0:1 1:2 2:3 3:4 4:5 5:0")
SNOOP = machine("l1/MesiL1Controller.sv", "SNP_",
                "IDLE SEND_RSP READ_LINE SEND_DATA META_WRITE ERROR",
                "0:1,2,4 1:0 2:1,3 3:4,5 4:1",
                {(3, 0): "Both paths to SNP_READ_LINE set snoop_state_change_q. "
                         "A read miss clears it and goes directly to SNP_SEND_RSP."})
DIRECTORY = machine("directory/DirectoryController.sv", "DIR_",
                    "IDLE START_XFER WAIT_XFER SEND_SNOOP WAIT_SNOOP COMMIT "
                    "SEND_GRANT WAIT_GRANT_COMMIT FINISH ERROR",
                    "0:1,3,5,9 1:2 2:5 3:4 4:1,5,9 5:6 6:7 7:8 8:0",
                    {(4, 3): "In the two-core subsystem each request targets at most one core. "
                             "Shared masks exclude the requester; a unique owner is one-hot."})
ENGINE_NORMAL = "0:1,6,7,8,9,10,11,12 1:2 2:3 3:4 4:5 5:6 6:8 7:9 8:0 9:0 10:11 11:0 12:13 13:12,14 14:1,6"
ENGINE_FAULT = " ".join(f"{code}:15" for code in range(15))
ENGINE_BLOCK = machine("coherence/SharedLineEngine.sv", "ENGINE_",
                       "IDLE VICTIM_READ VICTIM_WRITE_REQ VICTIM_WRITE_STREAM "
                       "VICTIM_WRITE_WAIT_RSP VICTIM_MARK_CLEAN VICTIM_INVALIDATE PUTM_STREAM "
                       "MEM_REQ XFER_DONE GRANT_READ GRANT_STREAM VICTIM_SNOOP_SEND "
                       "VICTIM_SNOOP_WAIT VICTIM_CLEAR_DIR ERROR",
                       ENGINE_NORMAL + " " + ENGINE_FAULT)
ENGINE_TIED_OFF = {10, 11}
ENGINE_INTEGRATED = Machine(
    ENGINE_BLOCK.source, ENGINE_BLOCK.states,
    tuple(arc for arc in ENGINE_BLOCK.arcs if not ENGINE_TIED_OFF.intersection(arc)),
    {arc: "CoherentCacheSubsystem ties shared_line_engine.dir_grant_valid low."
     for arc in ENGINE_BLOCK.arcs if ENGINE_TIED_OFF.intersection(arc)},
)
MMIO = machine("interconnect/CpuMmioRouter.sv", "MMIO_", "IDLE SEND_REQ WAIT_RESP",
               "0:1 1:2 2:0")
MMIO_EVENTS = ("collision_core0", "collision_core1", "request_stall",
               "response_stall", "unsolicited_response")

MACHINES = {
    "l1_primary.0": PRIMARY, "l1_primary.1": PRIMARY,
    "l1_secondary.0": SECONDARY, "l1_secondary.1": SECONDARY,
    **{f"directory.{context}": DIRECTORY for context in range(4)},
    "shared_line.integrated": ENGINE_INTEGRATED,
    "shared_line.block": ENGINE_BLOCK,
    "snoop.0": SNOOP, "snoop.1": SNOOP,
    "mmio": MMIO,
}
KINDS = {"0": "arc", "1": "reset", "2": "invalid_recovery", "state": "state"}


def read_run(path: Path, *, standalone: bool) -> Counter[Point]:
    expected = {"shared_line.block"} if standalone else set(MACHINES) - {"shared_line.block"}
    monitors = set()
    counts: Counter[Point] = Counter()
    for line in path.read_text().splitlines():
        if line.startswith("RTL_FSM_MONITOR,"):
            _, instance = line.split(",")
            if instance in monitors:
                raise ValueError(f"{path}: duplicate monitor {instance}")
            monitors.add(instance)
        elif line.startswith("RTL_FSM,"):
            _, instance, kind, source, target, count = line.split(",")
            key = (instance, KINDS[kind], int(source), int(target))
            if instance not in expected or key in counts or int(count) <= 0:
                raise ValueError(f"{path}: invalid sample {line}")
            counts[key] = int(count)
        elif line.startswith("RTL_FSM_EVENT,"):
            _, instance, event, count = line.split(",")
            key = (instance, event, -1, -1)
            if standalone or instance != "mmio" or event not in MMIO_EVENTS or key in counts or int(count) < 0:
                raise ValueError(f"{path}: invalid event {line}")
            counts[key] = int(count)
    if monitors != expected:
        raise ValueError(f"{path}: monitor mismatch (missing {expected - monitors}, extra {monitors - expected})")
    if not standalone and any(("mmio", event, -1, -1) not in counts for event in MMIO_EVENTS):
        raise ValueError(f"{path}: missing MMIO protocol event counts")
    return counts


def native_counts(path):
    points = coverage_raw_runs.read_points(path)
    totals, _ = coverage_raw_runs.metric_counts({}, points)
    result = {kind: totals[kind] for kind in ("fsm_state", "fsm_arc")}
    if any(total == 0 for _, total in result.values()):
        raise ValueError(f"{path}: missing native FSM points")
    return result


def expected_points(instance, spec):
    for index in range(len(spec.states)):
        if instance == "shared_line.integrated" and index in ENGINE_TIED_OFF:
            yield "state", index, index, "EXCLUDED", "Grant path is tied off in this elaboration."
        else:
            yield "state", index, index, "REQUIRED", ""
    for origin, target in spec.arcs:
        yield "arc", origin, target, "REQUIRED", ""
    for (origin, target), reason in spec.excluded.items():
        yield "arc", origin, target, "EXCLUDED", reason
    for origin in range(1, len(spec.states)):
        if instance == "shared_line.integrated" and origin in ENGINE_TIED_OFF:
            yield "reset", origin, 0, "EXCLUDED", "Grant path is tied off in this elaboration."
        else:
            yield "reset", origin, 0, "REQUIRED", "Synchronous reset."
    if instance == "mmio":
        for event in MMIO_EVENTS:
            yield event, -1, -1, "REQUIRED", ""
    # Invalid encodings enter only through direct corruption. The separate
    # recovery category tracks the default branches that change these registers.
    invalid = {
        PRIMARY.source: {"l1_primary": (7, 0), "snoop": (7, 0)},
        SECONDARY.source: {"l1_secondary": (7, 0)},
        DIRECTORY.source: {"directory": (15, 9)},
        ENGINE_BLOCK.source: {"shared_line": (31, 15)},
        MMIO.source: {"mmio": (3, 0)},
    }.get(spec.source, {})
    encoding = invalid.get(instance.split(".")[0])
    if encoding:
        yield "invalid_recovery", *encoding, "REQUIRED", "Injected illegal encoding."


def state_name(spec: Machine, code: int) -> str:
    if code < 0:
        return ""
    return spec.states[code] if code < len(spec.states) else f"INVALID_{code}"


# Complete suites can be replayed up to any state observed in their original
# logs. Prefer short directed suites to full seeded regressions.
RESET_STIMULUS = (
    "diagnostic_directed", "natural_directed", "engine_block", "block_invalid",
    "natural_multisnoop", "natural_smoke", "diagnostic", *NATURAL_SEEDED,
)


def reset_replays(runs: dict[str, Counter[Point]]):
    for instance, spec in MACHINES.items():
        for kind, origin, target, requirement, _ in expected_points(instance, spec):
            if kind != "reset" or requirement != "REQUIRED":
                continue
            point = (instance, kind, origin, target)
            if any(runs[run][point] for run in RESET_STIMULUS):
                continue
            state = (instance, "state", origin, origin)
            for stimulus in RESET_STIMULUS:
                if runs[stimulus][state]:
                    yield f"reset_{instance}_{origin}", stimulus, point
                    break
            else:
                raise ValueError(f"No complete stimulus suite reached reset origin {instance}:{origin}")


def read_reset_stimulus(out: Path) -> dict[str, Counter[Point]]:
    return {run: read_run(out / f"{run}.log", standalone=run in BLOCK)
            for run in RESET_STIMULUS}


def render(out: Path) -> bool:
    fingerprint = (out / "source_fingerprint.txt").read_text().strip()
    if fingerprint != source_fingerprint()[0]:
        raise ValueError("Verification sources changed. Rerun make coherence_rtl_fsm_coverage.")
    runs = {run: read_run(out / f"{run}.log", standalone=run in BLOCK)
            for run in NATURAL + DIAGNOSTIC + BLOCK}
    for faults, instance in ((INTEGRATED_ENGINE_FAULTS, "shared_line.integrated"),
                             (BLOCK_ENGINE_FAULTS, "shared_line.block")):
        for run, origin in faults.items():
            if runs[run][instance, "arc", origin, 15] != 1:
                raise ValueError(f"{run}: expected one clocked ERROR transition from code {origin}")
            # The directed run stops as soon as the selected injection is
            # checked. Credit its target edge, leaving incidental prefix
            # traffic to the complete regression runs.
            runs[run] = {(instance, "arc", origin, 15): 1}
    reset_diagnostic, reset_block = [], []
    for label, _, point in reset_replays(runs):
        standalone = point[0] == "shared_line.block"
        counts = read_run(out / f"{label}.log", standalone=standalone)
        if counts[point] != 1:
            raise ValueError(f"{label}: expected one checked synchronous reset on {point[0]}")
        # Only the selected reset is credited. The complete runs account for
        # all ordinary traffic occurring before the reset interrupts the test.
        runs[label] = Counter({point: 1})
        (reset_block if standalone else reset_diagnostic).append(label)
    native = native_counts(out / "native_fsm_clean.dat")
    rows = []
    totals = {}
    unexpected = set()
    for instance, spec in MACHINES.items():
        points = {(instance, kind, origin, target): (requirement, reason)
                  for kind, origin, target, requirement, reason in expected_points(instance, spec)}
        for counts in runs.values():
            for key in counts:
                if key[0] == instance and key not in points:
                    unexpected.add(key)
                    points[key] = ("UNEXPECTED", "Observed point outside the reviewed inventory.")
        per_kind = {kind: [0, 0] for kind in ("state", "arc", "event", "reset", "invalid_recovery")}
        for (identifier, kind, origin, target), (requirement, reason) in points.items():
            point = (identifier, kind, origin, target)
            hits = {run: counts[point] for run, counts in runs.items() if counts.get(point, 0)}
            group = kind if kind in per_kind else "event"
            if requirement == "REQUIRED":
                per_kind[group][0] += bool(hits)
                per_kind[group][1] += 1
            status = requirement
            if requirement == "EXCLUDED" and hits:
                if identifier == "shared_line.integrated" and set(hits) == {"diagnostic"}:
                    # This suite specifically overrides the integrated grant tie-off.
                    status = "EXCLUDED_FORCED_PORT_HIT"
                else:
                    unexpected.add(point)
                    status = "UNEXPECTED"
            elif requirement == "REQUIRED":
                status = "HIT" if hits else "OPEN"
            rows.append({
                "instance": instance, "rtl": spec.source, "kind": kind,
                "from": state_name(spec, origin), "to": state_name(spec, target), "status": status,
                "natural_hits": sum(hits.get(run, 0) for run in NATURAL),
                "diagnostic_hits": sum(hits.get(run, 0) for run in (*DIAGNOSTIC, *reset_diagnostic)),
                "block_hits": sum(hits.get(run, 0) for run in (*BLOCK, *reset_block)),
                "hit_runs": " ".join(hits), "notes": reason,
            })
        totals[instance] = per_kind

    open_rows = [row for row in rows if row["status"] == "OPEN"]
    status = "OPEN" if unexpected or open_rows else "CLOSED"
    report = {
        "status": status, "native_fsm_clean": native, "rtl_derived": totals,
        "source_fingerprint": fingerprint,
        "open_points": open_rows, "unexpected_points": sorted(unexpected),
        "rtl_sha256": {path: file_sha256(ROOT / path)
                       for path in sorted({spec.source for spec in MACHINES.values()}
                                          | {"rtl/top/CoherentCacheSubsystem.sv"})},
        "run_log_sha256": {run: file_sha256(out / f"{run}.log") for run in runs},
        "native_data_sha256": file_sha256(out / "native_fsm_clean.dat"),
    }
    with (out / "transition_matrix.csv").open("w", newline="") as stream:
        writer = csv.DictWriter(stream, rows[0].keys())
        writer.writeheader()
        writer.writerows(rows)
    (out / "summary.json").write_text(json.dumps(report, indent=2) + "\n")
    native_states, native_arcs = ("/".join(map(str, native[k])) for k in ("fsm_state", "fsm_arc"))
    lines = [
        "# RTL-derived FSM coverage", "",
        f"- Native FSM coverage (FSM-clean) **{native_states} states, {native_arcs} arcs**.",
        f"- RTL-derived closure **{status}** with {len(open_rows)} open required points "
        f"and {len(unexpected)} inventory mismatches.", "",
        "Hit counts by run and excluded points are in [the matrix](transition_matrix.csv).", "",
        "| Instance | States | State-changing arcs | Protocol events | Reset arcs | Invalid recovery |",
        "| --- | ---: | ---: | ---: | ---: | ---: |",
    ]
    for instance, counts in totals.items():
        cells = [f"{hit}/{total}" if total else "—" for hit, total in counts.values()]
        lines.append(f"| {instance} | {' | '.join(cells)} |")
    if open_rows:
        lines.extend(("", "## Open required points", ""))
        for row in open_rows:
            point = f"{row['from']} → {row['to']}" if row["from"] != row["to"] else row["from"]
            lines.append(f"- `{row['instance']}` {point or row['kind']}")
    (out / "summary.md").write_text("\n".join(lines) + "\n")
    print(f"Native FSM coverage: {native_states} states, {native_arcs} arcs")
    print(f"RTL-derived FSM coverage: {status}; {len(open_rows)} open points, "
          f"{len(unexpected)} unexpected points; {out / 'summary.md'}")
    if unexpected:
        raise ValueError(f"RTL FSM inventory mismatch: {sorted(unexpected)}")
    return status == "CLOSED"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--require-closure", action="store_true")
    parser.add_argument("--reset-plan", action="store_true", help="List missing reset points and replay suites")
    args = parser.parse_args()
    try:
        if args.reset_plan:
            for label, stimulus, (instance, _, origin, _) in reset_replays(read_reset_stimulus(OUT)):
                print(label, stimulus, instance, origin)
            return 0
        closed = render(OUT)
    except (OSError, KeyError, ValueError) as error:
        parser.exit(1, f"{error}\n")
    return int(args.require_closure and not closed)


if __name__ == "__main__":
    raise SystemExit(main())
