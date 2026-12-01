"""Directed regressions for the RTL bugs found by the litmus suite.

Bug L1 (hit-under-miss store bypass): a read issued right behind a pending
S-state store (Upgrade) was answered by the hit-under-miss bypass with the
pre-store value, and consuming that bypass response also committed the store
data into the still-S line, which raised an L1 array protocol error and
hung the store response.

Bug L2 (stale Upgrade refill deadlock): a store hit in S captured the
replacement pointer as its allocation way. When a racing Upgrade from the
other core invalidated the line first, the Directory converted the stale
Upgrade into a DataM grant and the L1 tried to refill into the replacement
way. In a full set that way still held a live line, so refill_ready stayed
low forever.

See docs/bug_case_studies.md (cases 4 and 5).
"""

from toffee import ClockCycles
from toffee_test import case

from dv.agents.coherent_cpu_agent import CpuRequest


@case
async def test_store_then_read_same_line_back_to_back(coherent_env):
    """Bug L1: R x issued right behind W x (S->Upgrade) must see the store."""
    env = await coherent_env(response_delay=2)
    d, mem, cpu = env.dut, env.memory, env.cpu
    x = 0x0600_0000
    mem.lines[x] = [0] * 8
    await cpu.access(0, x)
    await cpu.access(1, x)  # x is now S in both L1s

    d.cpu_resp_ready.value = 0
    d.cpu_req_addr.value = x
    d.cpu_req_write.value = 1
    d.cpu_req_wmask.value = 0xFF
    d.cpu_req_wdata.value = 0x1111
    d.cpu_req_valid.value = 1
    phase, responses = 0, []
    for _ in range(200):
        await ClockCycles(d, 1)
        assert int(d.protocol_error.value) == 0, (
            f"protocol error detail={int(d.protocol_error_detail.value):#x}"
        )
        ready = int(d.cpu_req_ready.value) & 1
        valid = int(d.cpu_resp_valid.value) & 1
        if valid and not int(d.cpu_resp_ready.value) & 1:
            responses.append((int(d.cpu_resp_write.value) & 1,
                              int(d.cpu_resp_rdata.value) & ((1 << 64) - 1)))
        if phase == 0 and ready:
            phase = 1  # store accepted; immediately offer the load
            d.cpu_req_write.value = 0
            d.cpu_req_wmask.value = 0
        elif phase == 1 and ready:
            phase = 2
            d.cpu_req_valid.value = 0
        d.cpu_resp_ready.value = valid
        if phase == 2 and len(responses) == 2:
            break
    assert phase == 2 and len(responses) == 2, (
        f"store/load did not both complete: phase={phase}, {responses}"
    )
    assert responses[0][0] == 1, "store must complete before the load"
    assert responses[1] == (0, 0x1111), (
        f"load after own store returned {responses[1]}, expected (0, 0x1111)"
    )


@case
async def test_stale_upgrade_refill_into_full_set(coherent_env):
    """Bug L2: a losing Upgrade must refill into its own (now free) way."""
    env = await coherent_env(response_delay=4)
    mem, cpu = env.memory, env.cpu
    set_stride = 128 * 64  # same L1 set
    base = 0x0700_0000
    fillers = [base + i * set_stride for i in range(3)]
    x = base + 3 * set_stride
    for line in fillers + [x]:
        mem.lines[line] = [0] * 8
    races = 0
    for delay in range(0, 8):
        # Fill all four ways in core1 with x last, so the replacement pointer
        # names a filler way, then share x with core0.
        for line in fillers:
            await cpu.access(1, line)
        await cpu.access(1, x)
        await cpu.access(0, x)
        value0, value1 = 0x100 + delay, 0x200 + delay
        await cpu.access_pair(
            CpuRequest(x, True, value0), CpuRequest(x, True, value1),
            request_delay_cycles={1: delay}, max_cycles=2000,
        )
        final = await cpu.access(0, x)
        assert final in (value0, value1)
        assert await cpu.access(1, x) == final
        races += 1
        # Rotate to a fresh set for the next skew.
        fillers = [line + 64 for line in fillers]
        x += 64
        for line in fillers + [x]:
            mem.lines[line] = [0] * 8
    assert races == 8
    assert int(env.dut.protocol_error.value) == 0
