"""Two-thread litmus tests for the dual-L1 MESI subsystem.

A litmus test is a tiny concurrent program plus one *forbidden* outcome.  The
question it asks is not "did the data come back right" but "which
interleavings can the memory system make visible?".  Running it thousands of
times with different start skews, MESI starting states and memory latencies
explores interleavings that ordinary directed tests never line up.

Each test records which program-order relaxations would be needed to observe
its forbidden outcome:

* ``WW``: a store overtakes an older store to a different address.
* ``WR``: a load overtakes an older store (store buffer / TSO behaviour).
* ``RW``: a store overtakes an older load.
* ``RR``: a load overtakes an older load.

Same-address (coherence, ``Co*``) tests list no relaxation: every memory model
in use (SC, TSO, RVWMO, ARMv8) forbids them, so observing one is always a
hardware bug.

The issue *mode* defines the relaxations the cache may legally expose:

* ``blocking``: the LSU issues an operation only after the previous response.
  The system must then be sequentially consistent: no forbidden outcome may
  appear for any test.
* ``pipelined``: the LSU issues the next operation as soon as the previous one
  is accepted.  The L1 hit-under-miss path lets a resident read hit complete
  while an older read miss is still waiting, i.e. it can perform ``RR``
  reordering.  Stores still block the controller, so ``WW``/``WR``/``RW``
  must remain impossible.  Forbidden outcomes are therefore allowed only for
  tests whose allowing set contains ``RR`` (MP), and coherence tests must still
  never fail.

Multi-copy-atomicity tests such as IRIW and WRC need three or four hardware
threads and cannot be run on a two-core subsystem; see ``docs/litmus.md``.
"""

from __future__ import annotations

import random
from dataclasses import dataclass, field
from typing import Callable

from toffee import ClockCycles

import os
DEBUG = bool(os.environ.get('LITMUS_DEBUG'))
RELAXATIONS = ("WW", "WR", "RW", "RR")
MODE_RELAXATIONS = {
    "blocking": frozenset(),
    "pipelined": frozenset({"RR"}),
}
PRIME_STATES = ("I", "S", "E0", "E1", "M0", "M1")


@dataclass(frozen=True)
class Op:
    kind: str            # "W" or "R"
    loc: str             # location name, e.g. "x"
    value: int = 0       # store value
    reg: str | None = None  # destination register for loads


def W(loc: str, value: int) -> Op:
    return Op("W", loc, value)


def R(loc: str, reg: str) -> Op:
    return Op("R", loc, reg=reg)


@dataclass(frozen=True)
class LitmusTest:
    name: str
    threads: tuple[tuple[Op, ...], tuple[Op, ...]]
    forbidden: Callable[[dict], bool]
    forbidden_text: str
    allowed_by: frozenset
    summary: str

    @property
    def locations(self) -> tuple[str, ...]:
        seen = []
        for thread in self.threads:
            for op in thread:
                if op.loc not in seen:
                    seen.append(op.loc)
        return tuple(seen)

    @property
    def is_coherence(self) -> bool:
        return not self.allowed_by

    def forbidden_allowed_in(self, mode: str) -> bool:
        return bool(self.allowed_by & MODE_RELAXATIONS[mode])


def _fs(*items):
    return frozenset(items)


CATALOG: tuple[LitmusTest, ...] = (
    LitmusTest(
        "MP",
        ((W("x", 1), W("y", 1)), (R("y", "r0"), R("x", "r1"))),
        lambda o: o["r0"] == 1 and o["r1"] == 0,
        "r0=1 && r1=0",
        _fs("WW", "RR"),
        "Message passing: seeing the flag must imply seeing the data.",
    ),
    LitmusTest(
        "SB",
        ((W("x", 1), R("y", "r0")), (W("y", 1), R("x", "r1"))),
        lambda o: o["r0"] == 0 and o["r1"] == 0,
        "r0=0 && r1=0",
        _fs("WR"),
        "Store buffering: both loads miss the other core's store (TSO allows).",
    ),
    LitmusTest(
        "LB",
        ((R("x", "r0"), W("y", 1)), (R("y", "r1"), W("x", 1))),
        lambda o: o["r0"] == 1 and o["r1"] == 1,
        "r0=1 && r1=1",
        _fs("RW"),
        "Load buffering: each load sees a store that is later in the other thread.",
    ),
    LitmusTest(
        "2+2W",
        ((W("x", 1), W("y", 2)), (W("y", 1), W("x", 2))),
        lambda o: o["x"] == 1 and o["y"] == 1,
        "final x=1 && y=1",
        _fs("WW"),
        "Two writers: both locations end with the first store of a thread.",
    ),
    LitmusTest(
        "S",
        ((W("x", 2), W("y", 1)), (R("y", "r0"), W("x", 1))),
        lambda o: o["r0"] == 1 and o["x"] == 2,
        "r0=1 && final x=2",
        _fs("WW", "RW"),
        "S shape: a store that causally follows W x=2 cannot be overwritten by it.",
    ),
    LitmusTest(
        "R",
        ((W("x", 1), W("y", 1)), (W("y", 2), R("x", "r0"))),
        lambda o: o["y"] == 2 and o["r0"] == 0,
        "final y=2 && r0=0",
        _fs("WW", "WR"),
        "R shape: store-to-store order observed through a later load.",
    ),
    LitmusTest(
        "CoRR",
        ((W("x", 1),), (R("x", "r0"), R("x", "r1"))),
        lambda o: o["r0"] == 1 and o["r1"] == 0,
        "r0=1 && r1=0",
        _fs(),
        "Read-read coherence: a core may not read a value older than one it saw.",
    ),
    LitmusTest(
        "CoWW",
        ((W("x", 1), W("x", 2)), (R("x", "r0"), R("x", "r1"))),
        lambda o: o["x"] != 2 or (o["r0"] == 2 and o["r1"] == 1),
        "final x!=2 || (r0=2 && r1=1)",
        _fs(),
        "Write-write coherence: program-order stores to one line stay ordered.",
    ),
    LitmusTest(
        "CoRW",
        ((R("x", "r0"), W("x", 1)), (W("x", 2),)),
        lambda o: o["r0"] == 2 and o["x"] == 2,
        "r0=2 && final x=2",
        _fs(),
        "Read-write coherence: a load cannot see a store ordered after its own store.",
    ),
    LitmusTest(
        "CoWR",
        ((W("x", 1), R("x", "r0")), (W("x", 2),)),
        lambda o: o["r0"] == 0 or (o["r0"] == 2 and o["x"] == 1),
        "r0=0 || (r0=2 && final x=1)",
        _fs(),
        "Write-read coherence: a core reads its own store or a coherence-later one.",
    ),
)

CATALOG_BY_NAME = {test.name: test for test in CATALOG}


@dataclass
class _ThreadState:
    ops: tuple[Op, ...]
    start_cycle: int
    gaps: list[int]
    pc: int = 0
    next_issue_cycle: int = 0
    outstanding: list = field(default_factory=list)  # [(op, addr)] oldest first
    completed: int = 0
    resp_pending: tuple | None = None  # (op, data) handshaking this cycle

    def done(self) -> bool:
        return self.completed == len(self.ops)


class LitmusRunner:
    """Drive two independent per-core programs on the packed CPU ports."""

    def __init__(self, env, *, seed: int, base_addr: int = 0x0500_0000):
        self.env = env
        self.dut = env.dut
        self.memory = env.memory
        self.rng = random.Random(seed)
        self._next_line = base_addr
        self.cycle = 0

    # -- address management -------------------------------------------------
    def _fresh_lines(self, count: int) -> list[int]:
        lines = []
        for _ in range(count):
            # Stride by 0x1040 so consecutive iterations rotate through L1/L2
            # sets instead of hammering a single set.
            line = self._next_line
            self._next_line += 0x1040
            self.memory.lines[line] = [0] * 8
            lines.append(line)
        return lines

    # -- blocking helper used for priming and final reads -------------------
    async def _blocking(self, core: int, addr: int, write=False, data=0) -> int:
        return await self.env.cpu.access(core, addr, write=write, data=data)

    async def _prime(self, addr: int, state: str):
        if state == "I":
            return
        if state == "S":
            await self._blocking(0, addr)
            await self._blocking(1, addr)
        elif state in ("E0", "E1"):
            await self._blocking(int(state[1]), addr)
        elif state in ("M0", "M1"):
            await self._blocking(int(state[1]), addr, write=True, data=0)
        else:
            raise ValueError(state)

    # -- concurrent engine ---------------------------------------------------
    async def _run_threads(self, threads: list[_ThreadState], addr_of: dict,
                           pipelined: bool, max_cycles: int = 4000) -> dict:
        d = self.dut
        regs = {}
        mask64 = (1 << 64) - 1
        d.cpu_req_valid.value = 0
        d.cpu_resp_ready.value = 0
        offered = [None, None]
        local_cycle = 0

        def drive():
            valid = write = wmask = addr = data = 0
            for core, op in enumerate(offered):
                if op is None:
                    continue
                valid |= 1 << core
                addr |= (addr_of[op.loc] & 0xFFFFFFFF) << (32 * core)
                if op.kind == "W":
                    write |= 1 << core
                    wmask |= 0xFF << (8 * core)
                    data |= (op.value & mask64) << (64 * core)
            d.cpu_req_addr.value = addr
            d.cpu_req_write.value = write
            d.cpu_req_wmask.value = wmask
            d.cpu_req_wdata.value = data
            d.cpu_req_valid.value = valid

        def choose_offers():
            for core, t in enumerate(threads):
                if offered[core] is not None:
                    continue
                if t.pc >= len(t.ops) or local_cycle < t.next_issue_cycle:
                    continue
                if not pipelined and t.outstanding:
                    continue
                if pipelined and len(t.outstanding) >= 2:
                    continue
                offered[core] = t.ops[t.pc]

        choose_offers()
        drive()
        for _ in range(max_cycles):
            await ClockCycles(d, 1)
            local_cycle += 1
            self.cycle += 1

            # Responses whose ready was driven last cycle retire at this
            # sample.  The valid seen at this same sample still belongs to
            # that retiring transaction, so the core is skipped below.
            retired_now = set()
            for core, t in enumerate(threads):
                if t.resp_pending is not None:
                    retired_now.add(core)
                    op, data = t.resp_pending
                    if op.kind == "R":
                        regs[op.reg] = data
                    t.completed += 1
                    t.resp_pending = None
                    if not pipelined and t.pc < len(t.ops):
                        t.next_issue_cycle = local_cycle + t.gaps[t.pc]

            req_ready = int(d.cpu_req_ready.value)
            if DEBUG:
                print(f"c{local_cycle} off={[o and (o.kind+o.loc) for o in offered]} rdy={req_ready:02b} rv={int(d.cpu_resp_valid.value):02b} ra={int(d.cpu_resp_addr.value):#x} out={[[o.kind+o.loc for o in t.outstanding] for t in threads]}")
            for core, t in enumerate(threads):
                op = offered[core]
                if op is not None and (req_ready >> core) & 1:
                    t.outstanding.append(op)
                    t.pc += 1
                    offered[core] = None
                    if pipelined and t.pc < len(t.ops):
                        t.next_issue_cycle = local_cycle + t.gaps[t.pc]

            resp_valid = int(d.cpu_resp_valid.value)
            resp_addr = int(d.cpu_resp_addr.value)
            resp_data = int(d.cpu_resp_rdata.value)
            ready = 0
            for core, t in enumerate(threads):
                if core in retired_now or not (resp_valid >> core) & 1:
                    continue
                got_addr = (resp_addr >> (32 * core)) & 0xFFFFFFFF
                got_data = (resp_data >> (64 * core)) & mask64
                # Match the oldest outstanding operation to this line.  Same
                # line operations cannot overtake each other, so oldest-first
                # matching is unambiguous.
                match = None
                for idx, op in enumerate(t.outstanding):
                    if (addr_of[op.loc] & ~0x3F) == (got_addr & ~0x3F):
                        match = idx
                        break
                if match is None:
                    raise AssertionError(
                        f"core{core} response {got_addr:#x} matches no outstanding op"
                    )
                op = t.outstanding.pop(match)
                t.resp_pending = (op, got_data)
                ready |= 1 << core

            choose_offers()
            drive()
            d.cpu_resp_ready.value = ready
            if all(t.done() for t in threads) and not ready:
                d.cpu_req_valid.value = 0
                d.cpu_resp_ready.value = 0
                return regs
            if int(d.protocol_error.value):
                raise AssertionError(
                    "protocol_error asserted during litmus run, detail="
                    f"{int(d.protocol_error_detail.value):#05x}, threads="
                    f"{[(t.pc, t.completed) for t in threads]}"
                )
        raise TimeoutError(
            f"litmus threads did not finish: "
            f"{[(t.pc, t.completed, len(t.ops)) for t in threads]}"
        )

    def random_plan(self, test: LitmusTest) -> dict:
        rng = self.rng
        return {
            "primes": {loc: rng.choice(PRIME_STATES) for loc in test.locations},
            "delay": rng.choice((1, 2, 4, 8, 16)),
            "skew": rng.randint(-12, 12),
            "gaps": [[rng.choice((0, 0, 0, 1, 2, 5)) for _ in test.threads[core]]
                     for core in range(2)],
        }

    async def run_once(self, test: LitmusTest, mode: str,
                       plan: dict | None = None) -> dict:
        """Run one instance (random unless ``plan`` replays a recorded one)."""
        plan = plan or self.random_plan(test)
        lines = self._fresh_lines(len(test.locations))
        addr_of = dict(zip(test.locations, lines))
        primes = plan["primes"]
        for loc in test.locations:
            await self._prime(addr_of[loc], primes[loc])

        self.memory.response_delay = plan["delay"]
        skew = plan["skew"]
        threads = [
            _ThreadState(
                ops=test.threads[core],
                start_cycle=max(0, skew) if core == 1 else max(0, -skew),
                gaps=list(plan["gaps"][core]),
            )
            for core in range(2)
        ]
        for t in threads:
            t.next_issue_cycle = t.start_cycle
        try:
            regs = await self._run_threads(threads, addr_of,
                                           mode == "pipelined")
        except (AssertionError, TimeoutError) as exc:
            raise type(exc)(
                f"{test.name}[{mode}] replay plan={plan} "
                f"addrs={ {k: hex(v) for k, v in addr_of.items()} }: {exc}"
            ) from exc

        outcome = dict(regs)
        for loc in test.locations:
            outcome[loc] = await self._blocking(0, addr_of[loc])
        outcome["_meta"] = dict(plan, addrs={k: hex(v) for k, v in addr_of.items()})
        return outcome


def outcome_key(test: LitmusTest, outcome: dict) -> str:
    regs = sorted(k for k in outcome if k.startswith("r"))
    parts = [f"{k}={outcome[k]}" for k in regs]
    parts += [f"{loc}={outcome[loc]}" for loc in test.locations]
    return " ".join(parts)
