"""Unit checks for tools/rv64_iss.py (the trace generator for workload replay)."""

import shutil
import struct
import subprocess
from pathlib import Path

import pytest

from tools.rv64_iss import Hart, Memory, run_elf

ROOT = Path(__file__).resolve().parents[2]


def _run(words, regs=None, steps=None):
    """Execute raw instruction words followed by an exit ecall."""
    mem = Memory()
    exit_seq = [0x05D00893, 0x00000073]  # li a7,93 ; ecall
    blob = b"".join(struct.pack("<I", w) for w in list(words) + exit_seq)
    mem.load(0x1000, blob)
    hart = Hart(mem, 0x1000, core_id=0)
    for reg, value in (regs or {}).items():
        hart.x[reg] = value & ((1 << 64) - 1)
    hart.run()
    return hart


def test_div_rem_corner_cases():
    # div a2,a0,a1 ; rem a3,a0,a1 ; divu a4,a0,a1 with a1 = 0
    h = _run([0x02B54633, 0x02B566B3, 0x02B55733], {10: 7, 11: 0})
    assert h.x[12] == (1 << 64) - 1      # div by zero -> -1
    assert h.x[13] == 7                  # rem by zero -> dividend
    assert h.x[14] == (1 << 64) - 1      # divu by zero -> all ones
    # Signed overflow: INT64_MIN / -1 = INT64_MIN, rem = 0
    h = _run([0x02B54633, 0x02B566B3], {10: 1 << 63, 11: -1})
    assert h.x[12] == 1 << 63
    assert h.x[13] == 0


def test_word_ops_sign_extend():
    # addiw a0,a0,1 with a0 = 0x7fffffff -> 0xffffffff80000000
    h = _run([0x0015051B], {10: 0x7FFFFFFF})
    assert h.x[10] == 0xFFFFFFFF80000000


def test_load_sign_and_zero_extension_and_trace():
    # a7=1 trace on; sb a1,0(a0); lb a2,0(a0); lbu a3,0(a0)
    h = _run([0x00100893, 0x00000073, 0x00B50023, 0x00050603, 0x00054683],
             {10: 0x2000, 11: 0x80})
    assert h.x[12] == (1 << 64) - 0x80
    assert h.x[13] == 0x80
    kinds = [(k, a, s, v) for (k, a, s, v, _g) in h.trace]
    assert kinds == [("W", 0x2000, 1, 0x80), ("R", 0x2000, 1, 0x80),
                     ("R", 0x2000, 1, 0x80)]


@pytest.mark.skipif(shutil.which("riscv64-unknown-elf-gcc") is None,
                    reason="RISC-V cross compiler not installed")
@pytest.mark.parametrize("kernel", ["stream", "matmul", "ptrchase", "histogram"])
def test_kernels_self_check(kernel):
    subprocess.run([str(ROOT / "workloads" / "build.sh")], check=True,
                   capture_output=True)
    for core in (0, 1):
        result = run_elf(ROOT / "workloads" / "build" / f"{kernel}.elf", core)
        assert result["exit_code"] == 0, f"{kernel} core{core} failed its self-check"
        assert result["trace"], "no memory accesses traced"
