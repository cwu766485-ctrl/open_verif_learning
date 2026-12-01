"""Replay compiled RISC-V workload traces on both cores (real access patterns).

Build the ELFs first: ``workloads/build.sh`` (``make coherence_workloads``
does both). Results go to reports/workloads/trace_replay.json.
"""

import json
import os
from pathlib import Path

import pytest
from toffee_test import case

from dv.sequences.trace_replay import load_workload, preload, replay

ROOT = Path(__file__).resolve().parents[2]
BUILD = ROOT / "workloads" / "build"
RESULT = Path(os.environ.get(
    "TRACE_REPLAY_RESULT", str(ROOT / "reports" / "workloads" / "trace_replay.json")))
KERNELS = ("stream", "matmul", "ptrchase", "histogram")


def _p(values, q):
    ordered = sorted(values)
    return ordered[min(len(ordered) - 1, int(q * len(ordered)))] if ordered else None


@pytest.mark.parametrize("kernel", KERNELS)
@case
async def test_trace_replay(coherent_env, kernel):
    elf = BUILD / f"{kernel}.elf"
    if not elf.exists():
        pytest.skip(f"{elf} missing; run workloads/build.sh")
    env = await coherent_env(response_delay=int(os.environ.get("TRACE_MEM_DELAY", "20")))
    workload = load_workload(elf)
    preload(env.memory, workload)
    before = env.perf.counts.snapshot()
    stats, cycles = await replay(env.dut, workload)
    after = env.perf.counts.snapshot()
    perf = {k: after[k] - before[k] for k in after}

    for c in range(2):
        assert not stats[c].mismatches, f"core{c} load mismatches: {stats[c].mismatches}"
        assert stats[c].accesses == len(workload["traces"][c])
    assert int(env.dut.protocol_error.value) == 0

    cores = []
    for c in range(2):
        st = stats[c]
        cores.append({
            "accesses": st.accesses,
            "instructions": st.instructions,
            "finish_cycle": st.finish_cycle,
            "ipc": round(st.instructions / st.finish_cycle, 4),
            "mean_access_latency": round(sum(st.latencies) / len(st.latencies), 2),
            "p95_access_latency": _p(st.latencies, 0.95),
            "checked_loads": st.checked_loads,
            "l1_hit_rate": round(perf[f"l1_hit_core{c}"] /
                                 max(1, perf[f"l1_hit_core{c}"] + perf[f"l1_miss_core{c}"]), 4),
        })
    result = {
        "kernel": kernel,
        "memory_response_delay": env.memory.response_delay,
        "total_cycles": cycles,
        "shared_written_lines": workload["shared_written_lines"],
        "cores": cores,
        "l2_refill_hit": perf["l2_refill_hit"],
        "l2_refill_miss": perf["l2_refill_miss"],
        "snoops": perf["snoops"],
        "dirty_writebacks": perf["dirty_writebacks"],
    }
    RESULT.parent.mkdir(parents=True, exist_ok=True)
    data = json.loads(RESULT.read_text()) if RESULT.exists() else {}
    data[kernel] = result
    RESULT.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n")
