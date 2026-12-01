"""Per-DUT Verilator code-coverage capture for Picker/Toffee tests.

Picker builds the Python DUTs with ``-c`` (Verilator line/branch/toggle/FSM
instrumentation), but ``ToffeeRequest.create_dut`` ignores
``coverage_filename`` unless pytest runs with ``--toffee-report``. Without a
filename every DUT writes the same default ``V<top>_coverage.dat`` inside the
Picker build directory, so each test overwrites the previous one.

When ``RTL_CODE_COV_DIR`` is set, :func:`attach` points each DUT instance at its
own raw file ``$RTL_CODE_COV_DIR/<dataset>/<test>__<pid>_<n>.dat`` and appends
the expected path to ``expected.txt``. Each Picker DUT instance owns its own
Verilator coverage context (counts are not cumulative across instances in one
process), so the raw files can be merged directly with ``verilator_coverage``.
The expected list lets the merge step detect a DUT that never reached
``Finish()`` instead of silently losing its data.
"""

from __future__ import annotations

import itertools
import os
import re
from pathlib import Path

ENV_VAR = "RTL_CODE_COV_DIR"
_COUNTER = itertools.count()


def _safe_name(nodeid: str) -> str:
    name = re.sub(r"[^A-Za-z0-9_.-]+", "_", nodeid).strip("_")
    return name[-160:] or "unnamed"


def attach(dut, nodeid: str, dataset: str) -> Path | None:
    """Give ``dut`` a unique coverage file when capture is enabled."""
    root = os.environ.get(ENV_VAR)
    if not root:
        return None
    out_dir = Path(root) / dataset
    out_dir.mkdir(parents=True, exist_ok=True)
    path = (out_dir / f"{_safe_name(nodeid)}__{os.getpid()}_{next(_COUNTER)}.dat").resolve()
    dut.SetCoverage(str(path))
    with open(out_dir / "expected.txt", "a", encoding="utf-8") as handle:
        handle.write(f"{path}\t{nodeid}\n")
    return path
