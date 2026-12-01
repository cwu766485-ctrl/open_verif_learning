"""Focused latency/bandwidth microbenchmarks for RTL optimization A/B runs.

Latency = CPU request accept -> response handshake (DualCoreCpuDriver).
Results are merged into reports/perf/perf_ab.json under $PERF_LABEL
(default "current"), so successive RTL versions can be compared.
"""

import json
import os
from pathlib import Path
from statistics import mean

from toffee_test import case

ROOT = Path(__file__).resolve().parents[2]
RESULT = ROOT / "reports" / "perf" / "perf_ab.json"
LABEL = os.environ.get("PERF_LABEL", "current")
SET_STRIDE = 128 * 64  # same L1 set


def _last_latency(cpu, core=0):
    return cpu.latencies[core][-1]


@case
async def test_perf_ab(coherent_env):
    env = await coherent_env(response_delay=20)
    cpu, mem = env.cpu, env.memory
    res = {}

    # L1 read hit (word 0 and word 5 of a resident line).
    base = 0x0800_0000
    mem.lines[base] = list(range(8))
    await cpu.access(0, base)
    hits = []
    for word in (0, 5, 3, 7):
        await cpu.access(0, base + 8 * word)
        hits.append(_last_latency(cpu))
    res["l1_hit_latency"] = mean(hits)

    # L2 hit: bring A in, evict it from L1 with 4 same-set lines, re-read A
    # at different word offsets (critical-word position matters for O1).
    l2_hit = {}
    for word in (0, 3, 7):
        a = 0x0900_0000 + word * 0x40_0000
        fillers = [a + (i + 1) * SET_STRIDE for i in range(4)]
        for line in [a] + fillers:
            mem.lines[line] = [line + b for b in range(8)]
        await cpu.access(0, a)
        for line in fillers:
            await cpu.access(0, line)
        got = await cpu.access(0, a + 8 * word)
        assert got == a + word
        l2_hit[word] = _last_latency(cpu)
    res["l2_hit_latency_by_word"] = l2_hit
    res["l2_hit_latency"] = mean(l2_hit.values())

    # L2 miss (memory response delay 20), word 0 and word 7.
    l2_miss = {}
    for word in (0, 7):
        a = 0x0A00_0000 + word * 0x1000
        mem.lines[a] = [a + b for b in range(8)]
        got = await cpu.access(0, a + 8 * word)
        assert got == a + word
        l2_miss[word] = _last_latency(cpu)
    res["l2_miss_latency_by_word"] = l2_miss
    res["memory_response_delay"] = mem.response_delay

    # Cold sequential stream: one read per line, 128 lines, back-to-back.
    start = cpu.cycle
    n = 128
    for i in range(n):
        a = 0x0B00_0000 + 64 * i
        mem.lines[a] = [a] * 8
        assert await cpu.access(0, a) == a
    cycles = cpu.cycle - start
    res["cold_stream_cycles_per_line"] = cycles / n
    res["cold_stream_bytes_per_cycle"] = 64 * n / cycles

    # Same stream, both cores on disjoint halves (shared-resource contention).
    start = cpu.cycle
    from dv.agents.coherent_cpu_agent import CpuRequest
    for i in range(n // 2):
        a0 = 0x0C00_0000 + 64 * i
        a1 = 0x0D00_0000 + 64 * i
        mem.lines[a0] = [a0] * 8
        mem.lines[a1] = [a1] * 8
        r = await cpu.access_pair(CpuRequest(a0), CpuRequest(a1))
        assert r == (a0, a1)
    cycles = cpu.cycle - start
    res["dual_stream_bytes_per_cycle"] = 64 * n / cycles

    # Ownership transfer: the line is M in the peer L1 (dirty owner data must
    # move). Store (GetM) and load (GetS) requester, word 0 and word 5.
    owner = {}
    for kind, write in (("getm", True), ("gets", False)):
        for word in (0, 5):
            a = 0x0E00_0000 + (0x1000 if write else 0) + word * 0x40
            mem.lines[a] = [a + b for b in range(8)]
            await cpu.access(1, a, write=True, data=0x5A5A)
            await cpu.access(0, a + 8 * word, write=write, data=0x6B6B)
            owner[f"{kind}_w{word}"] = _last_latency(cpu)
            if not write:
                assert cpu.transactions[-1]["response_data"] == (
                    0x5A5A if word == 0 else a + word)
    res["owner_transfer_latency"] = owner

    assert int(env.dut.protocol_error.value) == 0
    RESULT.parent.mkdir(parents=True, exist_ok=True)
    data = json.loads(RESULT.read_text()) if RESULT.exists() else {}
    data[LABEL] = res
    RESULT.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n")
    print("PERF", LABEL, json.dumps(res))
