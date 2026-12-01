#!/usr/bin/env python3
"""Minimal RV64IM instruction-set simulator that records D-side memory traces.

Purpose: turn real compiled RISC-V programs (workloads/kernels/*.c) into
per-core load/store traces that drive the dual-L1 MESI subsystem. Only what
bare-metal ``-march=rv64im`` code needs is implemented: RV64I, the M
extension, FENCE as a no-op and ECALL for a tiny syscall ABI:

    a7 = 1   trace on   (start recording memory accesses)
    a7 = 2   trace off
    a7 = 93  exit(a0)

Each recorded access is ``(kind, addr, size, value, gap)``: ``kind`` is "R"
or "W", ``value`` the loaded/stored value (zero-extended to ``size`` bytes)
and ``gap`` the number of non-memory instructions retired since the previous
traced access. Replaying ``gap`` as idle cycles models an in-order core with
CPI=1 for non-memory instructions.
"""

from __future__ import annotations

import argparse
import gzip
import json
import struct
import sys
from pathlib import Path

MASK64 = (1 << 64) - 1


def sext(value: int, bits: int) -> int:
    value &= (1 << bits) - 1
    return value - (1 << bits) if value >> (bits - 1) else value


def s64(value: int) -> int:
    return sext(value, 64)


class Memory:
    """Sparse byte-addressable little-endian memory in 4 KiB pages."""

    def __init__(self):
        self.pages: dict[int, bytearray] = {}

    def _page(self, addr: int) -> bytearray:
        page = self.pages.get(addr >> 12)
        if page is None:
            page = self.pages[addr >> 12] = bytearray(4096)
        return page

    def read(self, addr: int, size: int) -> int:
        if (addr & 0xFFF) + size <= 4096:
            page = self._page(addr)
            off = addr & 0xFFF
            return int.from_bytes(page[off:off + size], "little")
        return int.from_bytes(bytes(self.read(addr + i, 1) for i in range(size)),
                              "little")

    def write(self, addr: int, size: int, value: int):
        data = (value & ((1 << (8 * size)) - 1)).to_bytes(size, "little")
        for i, byte in enumerate(data):
            self._page(addr + i)[(addr + i) & 0xFFF] = byte

    def load(self, addr: int, blob: bytes):
        for i, byte in enumerate(blob):
            self._page(addr + i)[(addr + i) & 0xFFF] = byte


def load_elf(path: Path, mem: Memory) -> tuple[int, dict[str, int]]:
    """Load PT_LOAD segments; return the entry point and the symbol table."""
    data = path.read_bytes()
    if data[:4] != b"\x7fELF" or data[4] != 2 or data[18] != 243:
        raise ValueError(f"{path} is not a 64-bit RISC-V ELF")
    entry, phoff, shoff = struct.unpack_from("<QQQ", data, 24)
    phentsize, phnum, shentsize, shnum, shstrndx = struct.unpack_from(
        "<HHHHH", data, 54)
    for i in range(phnum):
        p_type, _flags, p_off, p_vaddr, _pa, p_filesz, p_memsz, _al = \
            struct.unpack_from("<IIQQQQQQ", data, phoff + i * phentsize)
        if p_type == 1:  # PT_LOAD
            mem.load(p_vaddr, data[p_off:p_off + p_filesz])
            mem.load(p_vaddr + p_filesz, bytes(p_memsz - p_filesz))
    symbols = {}
    sections = [struct.unpack_from("<IIQQQQIIQQ", data, shoff + i * shentsize)
                for i in range(shnum)]
    for sh in sections:
        if sh[1] == 2:  # SHT_SYMTAB
            strtab = sections[sh[6]]
            for off in range(sh[4], sh[4] + sh[5], 24):
                name, _info, _other, _shndx, value, _size = struct.unpack_from(
                    "<IBBHQQ", data, off)
                end = data.index(b"\0", strtab[4] + name)
                symbols[data[strtab[4] + name:end].decode()] = value
    return entry, symbols


class Hart:
    def __init__(self, mem: Memory, entry: int, core_id: int,
                 max_instructions: int = 50_000_000):
        self.mem = mem
        self.pc = entry
        self.x = [0] * 32
        self.x[10] = core_id  # a0
        self.tracing = False
        self.trace: list[tuple] = []
        self.gap = 0
        self.retired = 0
        self.exit_code = None
        self.snapshot: dict[int, bytes] = {}
        self.max_instructions = max_instructions

    def _rec(self, kind: str, addr: int, size: int, value: int):
        if self.tracing:
            self.trace.append((kind, addr, size, value, self.gap))
            self.gap = 0

    def run(self):
        x, mem = self.x, self.mem
        while self.exit_code is None:
            if self.retired >= self.max_instructions:
                raise RuntimeError("instruction limit reached")
            inst = mem.read(self.pc, 4)
            op = inst & 0x7F
            rd = (inst >> 7) & 0x1F
            f3 = (inst >> 12) & 7
            rs1 = (inst >> 15) & 0x1F
            rs2 = (inst >> 20) & 0x1F
            f7 = inst >> 25
            next_pc = self.pc + 4
            is_mem = False
            val = None
            if op == 0x37:    # LUI
                val = sext(inst & 0xFFFFF000, 32)
            elif op == 0x17:  # AUIPC
                val = self.pc + sext(inst & 0xFFFFF000, 32)
            elif op == 0x6F:  # JAL
                imm = (((inst >> 31) & 1) << 20 | ((inst >> 12) & 0xFF) << 12 |
                       ((inst >> 20) & 1) << 11 | ((inst >> 21) & 0x3FF) << 1)
                val = next_pc
                next_pc = self.pc + sext(imm, 21)
            elif op == 0x67:  # JALR
                val = next_pc
                next_pc = (x[rs1] + sext(inst >> 20, 12)) & ~1
            elif op == 0x63:  # BRANCH
                imm = (((inst >> 31) & 1) << 12 | ((inst >> 7) & 1) << 11 |
                       ((inst >> 25) & 0x3F) << 5 | ((inst >> 8) & 0xF) << 1)
                a, b = x[rs1], x[rs2]
                taken = {0: a == b, 1: a != b, 4: s64(a) < s64(b),
                         5: s64(a) >= s64(b), 6: a < b, 7: a >= b}[f3]
                if taken:
                    next_pc = self.pc + sext(imm, 13)
            elif op == 0x03:  # LOAD
                is_mem = True
                addr = (x[rs1] + sext(inst >> 20, 12)) & MASK64
                size = 1 << (f3 & 3)
                raw = mem.read(addr, size)
                self._rec("R", addr, size, raw)
                val = raw if f3 & 4 else sext(raw, 8 * size)
            elif op == 0x23:  # STORE
                is_mem = True
                imm = sext(((inst >> 25) << 5) | ((inst >> 7) & 0x1F), 12)
                addr = (x[rs1] + imm) & MASK64
                size = 1 << f3
                value = x[rs2] & ((1 << (8 * size)) - 1)
                mem.write(addr, size, value)
                self._rec("W", addr, size, value)
            elif op == 0x13:  # OP-IMM
                imm = sext(inst >> 20, 12)
                a = x[rs1]
                sh = (inst >> 20) & 0x3F
                val = {0: a + imm, 2: int(s64(a) < imm), 3: int(a < (imm & MASK64)),
                       4: a ^ imm, 6: a | imm, 7: a & imm, 1: a << sh}.get(f3)
                if f3 == 5:
                    val = (s64(a) >> sh) if (inst >> 30) & 1 else (a >> sh)
            elif op == 0x1B:  # OP-IMM-32
                a = x[rs1] & 0xFFFFFFFF
                sh = (inst >> 20) & 0x1F
                if f3 == 0:
                    val = sext(a + sext(inst >> 20, 12), 32)
                elif f3 == 1:
                    val = sext(a << sh, 32)
                else:
                    val = sext((sext(a, 32) >> sh) if (inst >> 30) & 1 else (a >> sh), 32)
            elif op == 0x33:  # OP
                a, b = x[rs1], x[rs2]
                if f7 == 1:   # M extension
                    sa, sb = s64(a), s64(b)
                    if f3 == 0:
                        val = a * b
                    elif f3 == 1:
                        val = (sa * sb) >> 64
                    elif f3 == 2:
                        val = (sa * b) >> 64
                    elif f3 == 3:
                        val = (a * b) >> 64
                    elif f3 == 4:
                        val = -1 if b == 0 else (sa if (sa == -(1 << 63) and sb == -1)
                                                 else int(sa / sb))
                    elif f3 == 5:
                        val = MASK64 if b == 0 else a // b
                    elif f3 == 6:
                        val = sa if b == 0 else (0 if (sa == -(1 << 63) and sb == -1)
                                                 else sa - sb * int(sa / sb))
                    else:
                        val = a if b == 0 else a % b
                else:
                    sh = b & 0x3F
                    val = {0: (a - b) if f7 == 0x20 else (a + b), 1: a << sh,
                           2: int(s64(a) < s64(b)), 3: int(a < b), 4: a ^ b,
                           6: a | b, 7: a & b}.get(f3)
                    if f3 == 5:
                        val = (s64(a) >> sh) if f7 == 0x20 else (a >> sh)
            elif op == 0x3B:  # OP-32
                a, b = x[rs1] & 0xFFFFFFFF, x[rs2] & 0xFFFFFFFF
                sa, sb = sext(a, 32), sext(b, 32)
                sh = b & 0x1F
                if f7 == 1:
                    if f3 == 0:
                        val = a * b
                    elif f3 == 4:
                        val = -1 if b == 0 else (sa if (sa == -(1 << 31) and sb == -1)
                                                 else int(sa / sb))
                    elif f3 == 5:
                        val = 0xFFFFFFFF if b == 0 else a // b
                    elif f3 == 6:
                        val = sa if b == 0 else (0 if (sa == -(1 << 31) and sb == -1)
                                                 else sa - sb * int(sa / sb))
                    else:
                        val = a if b == 0 else a % b
                else:
                    val = {0: (a - b) if f7 == 0x20 else (a + b), 1: a << sh}.get(f3)
                    if f3 == 5:
                        val = (sa >> sh) if f7 == 0x20 else (a >> sh)
                val = sext(val, 32)
            elif op == 0x0F:  # FENCE
                pass
            elif op == 0x73 and inst == 0x73:  # ECALL
                call = x[17]
                if call == 1:
                    self.tracing, self.gap = True, 0
                    # Memory image at trace start: replay preloads it.
                    self.snapshot = {k: bytes(v) for k, v in mem.pages.items()}
                elif call == 2:
                    self.tracing = False
                elif call == 93:
                    self.exit_code = x[10]
                else:
                    raise RuntimeError(f"unknown ecall {call} at {self.pc:#x}")
            else:
                raise RuntimeError(f"illegal instruction {inst:#010x} at {self.pc:#x}")
            if val is not None and rd:
                x[rd] = val & MASK64
            self.pc = next_pc & MASK64
            self.retired += 1
            if not is_mem and self.tracing:
                self.gap += 1
        return self.exit_code


def run_elf(path: Path, core_id: int):
    mem = Memory()
    entry, symbols = load_elf(path, mem)
    hart = Hart(mem, entry, core_id)
    code = hart.run()
    return {"exit_code": code, "retired": hart.retired, "trace": hart.trace,
            "symbols": symbols, "snapshot": hart.snapshot}


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("elf", type=Path)
    ap.add_argument("--core", type=int, default=0)
    ap.add_argument("--out", type=Path, help="write trace as gzip JSON lines")
    args = ap.parse_args()
    result = run_elf(args.elf, args.core)
    trace = result["trace"]
    reads = sum(1 for t in trace if t[0] == "R")
    print(json.dumps({"elf": str(args.elf), "core": args.core,
                      "exit_code": result["exit_code"],
                      "instructions": result["retired"],
                      "accesses": len(trace), "reads": reads,
                      "writes": len(trace) - reads}))
    if args.out:
        with gzip.open(args.out, "wt") as fh:
            for item in trace:
                fh.write(json.dumps(item) + "\n")
    return 0 if result["exit_code"] == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
