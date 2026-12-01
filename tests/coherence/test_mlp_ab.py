"""Memory-level parallelism microbenchmark: independent read misses issued
back-to-back (pipelined LSU, up to two in flight) vs strictly blocking.

The blocking driver of the other benchmarks never exposes the L1 secondary
miss (miss-under-miss) path; this one does. Results are merged into
reports/perf/perf_ab.json under $PERF_LABEL as "mlp".
"""

import json
import os
from pathlib import Path

from toffee import ClockCycles
from toffee_test import case

ROOT = Path(__file__).resolve().parents[2]
RESULT = ROOT / "reports" / "perf" / "perf_ab.json"
LABEL = os.environ.get("PERF_LABEL", "current")
MASK64 = (1 << 64) - 1


async def _run(dut, addrs, *, pipelined, core=0):
    """Issue reads to ``addrs`` on one core; return cycles and responses."""
    outstanding = []
    responses = {}
    pc = 0
    cycles = 0
    retiring = False
    dut.cpu_resp_ready.value = 0
    dut.cpu_req_valid.value = 0
    # Keep looping until the final response handshake has also retired.
    while len(responses) < len(addrs) or retiring:
        offer = None
        if pc < len(addrs) and (pipelined or not outstanding) and len(outstanding) < 2:
            offer = addrs[pc]
        dut.cpu_req_addr.value = (offer or 0) << (32 * core)
        dut.cpu_req_write.value = 0
        dut.cpu_req_wmask.value = 0
        dut.cpu_req_wdata.value = 0
        dut.cpu_req_valid.value = (1 << core) if offer is not None else 0
        await ClockCycles(dut, 1)
        cycles += 1
        if retiring:
            retiring = False
            dut.cpu_resp_ready.value = 0
            # The valid sampled now still belongs to the retiring response.
        else:
            valid = (int(dut.cpu_resp_valid.value) >> core) & 1
            if valid:
                got = (int(dut.cpu_resp_addr.value) >> (32 * core)) & 0xFFFFFFFF
                data = (int(dut.cpu_resp_rdata.value) >> (64 * core)) & MASK64
                cand = [a for a in outstanding if (a & ~0x3F) == (got & ~0x3F)]
                assert cand, f"cycle {cycles}: response {got:#x} not outstanding {[hex(a) for a in outstanding]} pc={pc} pipelined={pipelined}"
                match = cand[0]
                outstanding.remove(match)
                responses[match] = data
                dut.cpu_resp_ready.value = 1 << core
                retiring = True
        if offer is not None and (int(dut.cpu_req_ready.value) >> core) & 1:
            outstanding.append(offer)
            pc += 1
        assert cycles < 20000, "MLP benchmark did not finish"
    dut.cpu_req_valid.value = 0
    dut.cpu_resp_ready.value = 0
    await ClockCycles(dut, 2)
    return cycles, responses


@case
async def test_mlp_ab(coherent_env):
    env = await coherent_env(response_delay=20)
    dut, mem = env.dut, env.memory
    n = 32
    res = {}
    for mode, base in (("blocking", 0x0F00_0000), ("pipelined", 0x0F80_0000)):
        # One line per L1 set (set stride 64 B), all cold: independent misses.
        addrs = [base + 64 * i for i in range(n)]
        for a in addrs:
            mem.lines[a] = [a + b for b in range(8)]
        cycles, responses = await _run(dut, addrs, pipelined=(mode == "pipelined"))
        assert all(responses[a] == a for a in addrs), "MLP benchmark data mismatch"
        res[f"{mode}_cycles"] = cycles
        res[f"{mode}_misses_per_kcycle"] = round(1000 * n / cycles, 2)
    res["speedup"] = round(res["blocking_cycles"] / res["pipelined_cycles"], 3)
    assert int(dut.protocol_error.value) == 0
    RESULT.parent.mkdir(parents=True, exist_ok=True)
    data = json.loads(RESULT.read_text()) if RESULT.exists() else {}
    data.setdefault(LABEL, {})["mlp"] = res
    RESULT.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n")
    print("MLP", LABEL, json.dumps(res))
