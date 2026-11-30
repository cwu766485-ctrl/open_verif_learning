# Verification Sign-off Status

**Status: OPEN — not a release sign-off.** This file is the current coverage-closure status view for branch `codex/v1.3-coverage-closure`.

Python/Toffee coherence closure: functional 49/49 required bins (49 total records); cross 19/19 required bins (19 total records).
Full-system checked closure artifact: functional 53/53; cross 35/35. These are separate from the RTL point denominator.
Current RTL point matrix: 74,831 total; 43,074 raw-hit; 31,757 zero-count.
Approved coverage waivers: 0.
Reviewed/eligible RTL coverage: not computed; point-by-checker review is incomplete.
Required local gate summary: all eight named regression records are `PASS`; the release gate remains `OPEN` because the zero-count point review is incomplete. Gate unit tests: `17/17 PASS`.
The authoritative status, tested source SHA, source fingerprint, and log hashes are in [`rtl_release_gate_status.json`](../closure/rtl_release_gate_status.json). This local report does not establish a remote GitHub Actions result.
PPA, STA, real SRAM macro implementation, and chip-level physical implementation are excluded.
