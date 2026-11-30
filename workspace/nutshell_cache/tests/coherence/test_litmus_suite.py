"""Randomized two-thread litmus suite (MP, SB, LB, 2+2W, S, R, Co*).

Every test runs ``LITMUS_ITERS`` randomized instances per issue mode.  Each
instance uses fresh cache lines, random MESI starting states for every
location, a random core start skew, random inter-op gaps and a random backing
memory latency.  The result histogram is written to
``reports/litmus/litmus_results.json`` for the report.
"""

import json
import os
from collections import Counter
from pathlib import Path

import pytest
from toffee_test import case

from dv.sequences.litmus import CATALOG, LitmusRunner, outcome_key

ITERS = int(os.environ.get("LITMUS_ITERS", "120"))
RESULT_PATH = Path(os.environ.get(
    "LITMUS_RESULT_PATH",
    str(Path(__file__).resolve().parents[2] / "reports" / "litmus" /
        "litmus_results.json"),
))


def _merge_result(name, mode, payload):
    RESULT_PATH.parent.mkdir(parents=True, exist_ok=True)
    data = {}
    if RESULT_PATH.exists():
        try:
            data = json.loads(RESULT_PATH.read_text(encoding="utf-8"))
        except json.JSONDecodeError:
            data = {}
    data.setdefault(name, {})[mode] = payload
    RESULT_PATH.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n",
                           encoding="utf-8")


@pytest.mark.parametrize("mode", ["blocking", "pipelined"])
@pytest.mark.parametrize("test", CATALOG, ids=[t.name for t in CATALOG])
@case
async def test_litmus(coherent_env, test, mode):
    env = await coherent_env(response_delay=2)
    seed = sum(ord(c) * (i + 1) for i, c in enumerate(test.name + mode))
    runner = LitmusRunner(env, seed=seed)
    histogram = Counter()
    forbidden_hits = []
    primes_seen = Counter()
    for _ in range(ITERS):
        outcome = await runner.run_once(test, mode)
        histogram[outcome_key(test, outcome)] += 1
        for loc, state in outcome["_meta"]["primes"].items():
            primes_seen[f"{loc}:{state}"] += 1
        if test.forbidden(outcome):
            forbidden_hits.append(outcome)
    assert int(env.dut.protocol_error.value) == 0

    allowed = test.forbidden_allowed_in(mode)
    _merge_result(test.name, mode, {
        "iterations": ITERS,
        "forbidden": test.forbidden_text,
        "allowed_by": sorted(test.allowed_by),
        "forbidden_permitted_in_mode": allowed,
        "forbidden_observed": len(forbidden_hits),
        "histogram": dict(sorted(histogram.items())),
        "prime_states": dict(sorted(primes_seen.items())),
        "cycles": runner.cycle,
        "first_forbidden": (forbidden_hits[0]["_meta"] if forbidden_hits else None),
    })
    if not allowed:
        assert not forbidden_hits, (
            f"{test.name} [{mode}] forbidden outcome ({test.forbidden_text}) "
            f"observed {len(forbidden_hits)}/{ITERS} times; first replay: "
            f"{forbidden_hits[0]['_meta']} -> "
            f"{ {k: v for k, v in forbidden_hits[0].items() if k != '_meta'} }"
        )
    # Every run must at least observe more than one legal outcome for the
    # multi-outcome tests; otherwise randomization is not exploring anything.
    if test.name in ("MP", "SB", "LB", "CoRR"):
        assert len(histogram) >= 2, f"{test.name} explored only {dict(histogram)}"
