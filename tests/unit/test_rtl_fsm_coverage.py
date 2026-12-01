from collections import Counter

import pytest

from dv.coverage import rtl_fsm_coverage as coverage

from dv.coverage.rtl_fsm_coverage import read_run


def test_block_run_preserves_clocked_and_reset_arcs(tmp_path):
    log = tmp_path / "engine_block.log"
    log.write_text(
        "RTL_FSM_MONITOR,shared_line.block\n"
        "RTL_FSM,shared_line.block,0,8,0,4\n"
        "RTL_FSM,shared_line.block,1,8,0,2\n"
    )
    counts = read_run(log, standalone=True)
    assert counts["shared_line.block", "arc", 8, 0] == 4
    assert counts["shared_line.block", "reset", 8, 0] == 2


def test_block_log_cannot_replace_integrated_evidence(tmp_path):
    log = tmp_path / "wrong_top.log"
    log.write_text("RTL_FSM_MONITOR,shared_line.block\n")
    with pytest.raises(ValueError, match="monitor mismatch"):
        read_run(log, standalone=False)


def test_duplicate_samples_fail_the_run(tmp_path):
    log = tmp_path / "duplicate.log"
    sample = "RTL_FSM,shared_line.block,0,8,0,4\n"
    log.write_text("RTL_FSM_MONITOR,shared_line.block\n" + sample + sample)
    with pytest.raises(ValueError, match="invalid sample"):
        read_run(log, standalone=True)


def test_reset_replay_prioritizes_short_suites_and_preserves_instance_identity(monkeypatch):
    instance = "snoop.0"
    monkeypatch.setattr(coverage, "MACHINES", {instance: coverage.SNOOP})
    target = (instance, "reset", 2, 0)
    runs = {run: Counter() for run in coverage.RESET_STIMULUS}
    runs["natural_smoke"].update(
        (instance, "reset", state, 0) for state in (1, 3, 4, 5)
    )
    runs["natural_smoke"]["snoop.1", "reset", 2, 0] = 1
    runs["natural_smoke"][instance, "state", 2, 2] = 1
    runs["diagnostic_directed"][instance, "state", 2, 2] = 1

    assert list(coverage.reset_replays(runs)) == [
        ("reset_snoop.0_2", "diagnostic_directed", target)
    ]
    runs["natural_smoke"][target] = 1
    assert not list(coverage.reset_replays(runs))


def test_reset_plan_fails_when_no_suite_reaches_the_origin(monkeypatch):
    monkeypatch.setattr(coverage, "MACHINES", {"snoop.0": coverage.SNOOP})
    runs = {run: Counter() for run in coverage.RESET_STIMULUS}
    with pytest.raises(ValueError, match="reached reset origin snoop.0:1"):
        list(coverage.reset_replays(runs))
