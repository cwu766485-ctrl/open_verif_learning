"""Replay RV64IM program traces (tools/rv64_iss.py) on the dual-L1 subsystem.

Each core models an in-order, blocking LSU: it issues its next memory access
``gap`` cycles after the previous one completes, where ``gap`` is the number
of non-memory instructions the ISS retired in between (CPI=1 for them).

Address map (all below the 0x3000_0000 MMIO window):

* private program data/stack 0x0100_0000.. -> core0 0x1000_0000.., core1
  0x1800_0000.. (two independent copies, like two processes)
* ``.shared`` 0x0200_0000.. -> 0x2000_0000.. for both cores (one physical
  copy, so the L1s really share and contend for those lines)

Every load is checked against the value the ISS observed, except loads from
shared lines that some core writes during the trace (their value legally
depends on the interleaving).
"""

from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path

from toffee import ClockCycles

from tools.rv64_iss import run_elf

PRIVATE_BASE = 0x0100_0000
SHARED_BASE = 0x0200_0000
CORE_WINDOW = (0x1000_0000, 0x1800_0000)
SHARED_WINDOW = 0x2000_0000
MASK64 = (1 << 64) - 1


def map_addr(core: int, addr: int) -> int:
    if SHARED_BASE <= addr < SHARED_BASE + 0x0100_0000:
        return SHARED_WINDOW + (addr - SHARED_BASE)
    if PRIVATE_BASE <= addr < PRIVATE_BASE + 0x0100_0000:
        return CORE_WINDOW[core] + (addr - PRIVATE_BASE)
    raise ValueError(f"trace address {addr:#x} outside the workload map")


def is_shared(addr: int) -> bool:
    return SHARED_WINDOW <= addr < SHARED_WINDOW + 0x0100_0000


@dataclass
class Access:
    kind: str
    addr: int        # mapped byte address
    size: int
    value: int
    gap: int
    check: bool = True

    @property
    def word_addr(self) -> int:
        return self.addr & ~7

    @property
    def wmask(self) -> int:
        return ((1 << self.size) - 1) << (self.addr & 7)

    @property
    def wdata(self) -> int:
        return (self.value << (8 * (self.addr & 7))) & MASK64

    def extract(self, word: int) -> int:
        return (word >> (8 * (self.addr & 7))) & ((1 << (8 * self.size)) - 1)


@dataclass
class CoreStats:
    accesses: int = 0
    instructions: int = 0
    finish_cycle: int = 0
    latencies: list = field(default_factory=list)
    checked_loads: int = 0
    mismatches: list = field(default_factory=list)


def load_workload(elf: Path) -> dict:
    """Run the ELF once per core and return mapped traces + memory images."""
    traces, images, retired = [], [], []
    for core in range(2):
        result = run_elf(elf, core)
        if result["exit_code"] != 0:
            raise RuntimeError(f"{elf} self-check failed on core {core}")
        traces.append([Access(k, map_addr(core, a), s, v, g)
                       for (k, a, s, v, g) in result["trace"]])
        images.append(result["snapshot"])
        retired.append(result["retired"])
    shared_written = {a.word_addr & ~0x3F for t in traces for a in t
                      if a.kind == "W" and is_shared(a.addr)}
    for t in traces:
        for a in t:
            if a.kind == "R" and (a.word_addr & ~0x3F) in shared_written:
                a.check = False
    return {"traces": traces, "images": images, "retired": retired,
            "shared_written_lines": len(shared_written)}


def preload(memory, workload: dict):
    """Seed the backing-memory model with each touched line's initial data."""
    for core, trace in enumerate(workload["traces"]):
        for acc in trace:
            line = acc.addr & ~0x3F
            if line in memory.lines:
                continue
            if is_shared(line):
                src, image = SHARED_BASE + (line - SHARED_WINDOW), workload["images"][0]
            else:
                src = PRIVATE_BASE + (line - CORE_WINDOW[core])
                image = workload["images"][core]
            page = image.get(src >> 12, bytes(4096))
            off = src & 0xFFF
            memory.lines[line] = [
                int.from_bytes(page[off + 8 * b: off + 8 * b + 8], "little")
                for b in range(8)
            ]


async def replay(dut, workload: dict, *, max_cycles: int = 5_000_000):
    """Run both cores' traces concurrently; return per-core statistics."""
    traces = workload["traces"]
    stats = [CoreStats(), CoreStats()]
    pc = [0, 0]
    next_issue = [traces[c][0].gap if traces[c] else 0 for c in range(2)]
    offered = [None, None]
    outstanding = [None, None]   # (access, accept_cycle)
    retiring = [None, None]
    cycle = 0
    d = dut

    def drive():
        valid = write = wmask = addr = data = 0
        for c, acc in enumerate(offered):
            if acc is None:
                continue
            valid |= 1 << c
            addr |= acc.word_addr << (32 * c)
            if acc.kind == "W":
                write |= 1 << c
                wmask |= acc.wmask << (8 * c)
                data |= acc.wdata << (64 * c)
        d.cpu_req_addr.value = addr
        d.cpu_req_write.value = write
        d.cpu_req_wmask.value = wmask
        d.cpu_req_wdata.value = data
        d.cpu_req_valid.value = valid

    def choose():
        for c in range(2):
            if (offered[c] is None and outstanding[c] is None and
                    retiring[c] is None and pc[c] < len(traces[c]) and
                    cycle >= next_issue[c]):
                offered[c] = traces[c][pc[c]]

    d.cpu_resp_ready.value = 0
    choose()
    drive()
    while cycle < max_cycles:
        await ClockCycles(d, 1)
        cycle += 1
        retired_now = set()
        for c in range(2):
            if retiring[c] is not None:
                retired_now.add(c)
                acc, accept_cycle, word = retiring[c]
                st = stats[c]
                st.accesses += 1
                st.latencies.append(cycle - accept_cycle)
                if acc.kind == "R" and acc.check:
                    st.checked_loads += 1
                    got = acc.extract(word)
                    if got != acc.value and len(st.mismatches) < 8:
                        st.mismatches.append((hex(acc.addr), got, acc.value))
                retiring[c] = None
                pc[c] += 1
                if pc[c] < len(traces[c]):
                    next_issue[c] = cycle + traces[c][pc[c]].gap
                else:
                    st.finish_cycle = cycle
        ready = int(d.cpu_req_ready.value)
        for c in range(2):
            if offered[c] is not None and (ready >> c) & 1:
                outstanding[c] = (offered[c], cycle)
                offered[c] = None
        valid = int(d.cpu_resp_valid.value)
        rdata = int(d.cpu_resp_rdata.value)
        resp_ready = 0
        for c in range(2):
            if c in retired_now or not (valid >> c) & 1:
                continue
            if outstanding[c] is None:
                raise AssertionError(f"core{c} response with nothing outstanding")
            acc, accept_cycle = outstanding[c]
            retiring[c] = (acc, accept_cycle, (rdata >> (64 * c)) & MASK64)
            outstanding[c] = None
            resp_ready |= 1 << c
        choose()
        drive()
        d.cpu_resp_ready.value = resp_ready
        if int(d.protocol_error.value):
            raise AssertionError(
                f"protocol_error detail={int(d.protocol_error_detail.value):#x} "
                f"at replay cycle {cycle}, pcs={pc}")
        if all(pc[c] >= len(traces[c]) for c in range(2)) and not resp_ready:
            break
    else:
        raise TimeoutError(f"trace replay did not finish, pcs={pc}")
    d.cpu_req_valid.value = 0
    d.cpu_resp_ready.value = 0
    for c in range(2):
        stats[c].instructions = (sum(a.gap for a in traces[c]) + len(traces[c]))
    return stats, cycle
