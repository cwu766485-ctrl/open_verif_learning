#!/usr/bin/env bash
# Build the bare-metal RV64IM workload kernels used by trace replay.
set -euo pipefail
cd "$(dirname "$0")"
CC=${RISCV_CC:-riscv64-unknown-elf-gcc}
mkdir -p build
for k in kernels/*.c; do
  name=$(basename "$k" .c)
  "$CC" -march=rv64im -mabi=lp64 -mcmodel=medany -O2 -ffreestanding -nostdlib \
    -fno-builtin -fno-tree-loop-distribute-patterns -static -Wl,--no-warn-rwx-segments \
    -T common/link.ld common/crt0.S common/rt.c "$k" -o "build/$name.elf"
done
echo "built: $(ls build | tr '\n' ' ')"
