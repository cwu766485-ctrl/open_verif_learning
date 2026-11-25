#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$PROJECT_ROOT"

PACKAGE="docs/coverage_closure_v13_round4_20261123"
PACKAGE_ROOT="$PROJECT_ROOT/$PACKAGE"
(cd "$PACKAGE_ROOT" && sha256sum -c SHA256SUMS)

python3 - "$PACKAGE_ROOT" <<'PY'
import csv
import gzip
import hashlib
import json
import sys
from pathlib import Path

pkg = Path(sys.argv[1])

def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()

def parse_dat(path):
    points = {}
    with gzip.open(path, "rt", encoding="utf-8") as stream:
        if stream.readline().rstrip("\n") != "# SystemC::Coverage-3":
            raise SystemExit(f"FAIL unsupported Verilator coverage format: {path}")
        for lineno, line in enumerate(stream, 2):
            line = line.rstrip("\n")
            if not line:
                continue
            if not line.startswith("C '") or "' " not in line:
                raise SystemExit(f"FAIL malformed coverage record {path}:{lineno}")
            identity, count = line[3:].rsplit("' ", 1)
            fields = []
            for part in identity.split("\x01"):
                if part:
                    key, sep, value = part.partition("\x02")
                    if not sep:
                        raise SystemExit(f"FAIL malformed identity {path}:{lineno}")
                    fields.append(f"{key}={value}")
            canonical = "|".join(fields)
            if canonical in points:
                raise SystemExit(f"FAIL duplicate coverage point {path}:{lineno}")
            points[canonical] = int(count)
    return points

def rows(name):
    with (pkg / name).open(newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))

# Verify every raw dataset against both compressed and decompressed hashes.
manifest = rows("round4_raw_run_manifest.csv")
if len(manifest) != 8:
    raise SystemExit(f"FAIL expected 8 raw datasets, found {len(manifest)}")
for row in manifest:
    artifact = pkg / row["raw_artifact"]
    if digest(artifact) != row["compressed_sha256"]:
        raise SystemExit(f"FAIL compressed SHA: {artifact}")
    with gzip.open(artifact, "rb") as f:
        raw = f.read()
    if hashlib.sha256(raw).hexdigest() != row["raw_sha256"]:
        raise SystemExit(f"FAIL raw SHA: {artifact}")

# Verify baseline/canary/expected merge by native point identity and exact counts.
pipeline = {r["role"]: r for r in rows("round4_pipeline_artifact_manifest.csv")}
required = {"round3_baseline", "canary", "merged_expected"}
if not required.issubset(pipeline):
    raise SystemExit(f"FAIL pipeline roles missing: {sorted(required - set(pipeline))}")
parsed = {}
for role, row in pipeline.items():
    artifact = pkg / row["raw_artifact"]
    if digest(artifact) != row["compressed_sha256"]:
        raise SystemExit(f"FAIL pipeline compressed SHA: {role}")
    with gzip.open(artifact, "rb") as f:
        if hashlib.sha256(f.read()).hexdigest() != row["raw_sha256"]:
            raise SystemExit(f"FAIL pipeline raw SHA: {role}")
    parsed[role] = parse_dat(artifact)
baseline, canary, merged = (parsed[x] for x in ("round3_baseline", "canary", "merged_expected"))
if not (set(baseline) == set(canary) == set(merged)):
    raise SystemExit("FAIL canary pipeline point identity mismatch")
if any(merged[p] != baseline[p] + canary[p] for p in baseline):
    raise SystemExit("FAIL canary pipeline count is not additive")

delta = rows("round4_point_id_delta.csv")
if len(delta) != len(baseline):
    raise SystemExit(f"FAIL point delta row count {len(delta)} != {len(baseline)}")
if any(r["transition"] in {"ZERO_TO_HIT", "HIT_LOST"} for r in delta):
    raise SystemExit("FAIL unexpected zero/hit transition in canary point delta")
if any(r["scope"] == "PRODUCT_RTL" and r["transition"] == "ZERO_TO_HIT" for r in delta):
    raise SystemExit("FAIL canary claims a Product RTL zero-to-hit")

# Verify the current Main Top comparison is unchanged, without merging counts.
round3_round4 = rows("round3_round4_raw_point_id_delta.csv")
if len(round3_round4) != 42189 or any(r["transition"] != "UNCHANGED" for r in round3_round4):
    raise SystemExit("FAIL Round 3/Round 4 Main Top point comparison")

triage = rows("round4_coverage_gap_triage.csv")
if len(triage) != 998 or any(r["closure_status"] != "OPEN" for r in triage):
    raise SystemExit("FAIL OPEN triage row count/disposition")
if any("waiver" in r["disposition"].lower() and "no waiver" not in r["disposition"].lower() for r in triage):
    raise SystemExit("FAIL triage contains a waiver disposition")

tests = rows("round4_directed_test_matrix.csv")
if len(tests) != 6:
    raise SystemExit(f"FAIL expected 6 directed risk scenarios, found {len(tests)}")

print(f"PASS raw manifest: {len(manifest)} datasets; compressed/raw SHA verified")
print(f"PASS pipeline canary: {len(baseline)} point IDs; identity mismatch=0; non-additive=0")
print("PASS canary Product RTL zero-to-hit=0; no cross-Top merge performed")
print("PASS Round 3/Round 4 Main Top comparison: 42,189 identities, all UNCHANGED")
print("PASS triage: 998/998 retained OPEN; waivers approved=0")
print("PASS directed test matrix: 6 scenarios; package integrity checks complete")
print("NOTE canary and merged dataset fingerprints are absent; these artifacts validate arithmetic only")
print("NOTE this script verifies retained artifacts; it does not rerun simulation or sign off coverage")
PY
