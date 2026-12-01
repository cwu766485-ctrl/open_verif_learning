"""Unit tests for per-DUT Verilator code-coverage capture and LCOV filtering."""

from dv.coverage import code_coverage_capture as capture
from dv.coverage import python_code_coverage as pycov


class FakeDut:
    def __init__(self):
        self.coverage = None

    def SetCoverage(self, filename):
        self.coverage = filename


def test_attach_disabled_without_env(monkeypatch):
    monkeypatch.delenv(capture.ENV_VAR, raising=False)
    dut = FakeDut()
    assert capture.attach(dut, "tests/x.py::test_a", "ds") is None
    assert dut.coverage is None


def test_attach_gives_unique_files_and_records_expected(monkeypatch, tmp_path):
    monkeypatch.setenv(capture.ENV_VAR, str(tmp_path))
    first, second = FakeDut(), FakeDut()
    p1 = capture.attach(first, "tests/x.py::test_a[seed 1]", "ds")
    p2 = capture.attach(second, "tests/x.py::test_a[seed 1]", "ds")
    assert p1 != p2
    assert first.coverage == str(p1) and second.coverage == str(p2)
    assert p1.parent == (tmp_path / "ds").resolve()
    assert " " not in p1.name and "[" not in p1.name and p1.suffix == ".dat"
    expected = (tmp_path / "ds" / "expected.txt").read_text().splitlines()
    assert [row.split("\t")[0] for row in expected] == [str(p1), str(p2)]


def test_check_expected_reports_missing(monkeypatch, tmp_path):
    monkeypatch.setenv(capture.ENV_VAR, str(tmp_path))
    written = capture.attach(FakeDut(), "t::written", "ds")
    capture.attach(FakeDut(), "t::lost", "ds")
    written.write_text("")
    present, missing = pycov.check_expected(tmp_path / "ds")
    assert present == [written]
    assert len(missing) == 1 and missing[0].startswith("t::lost")


def test_product_only_info_drops_wrappers_and_branches(tmp_path):
    product = sorted(pycov.PRODUCT)[0]
    src = tmp_path / "in.info"
    src.write_text(
        f"SF:{pycov.ROOT / product}\nDA:1,3\nBRDA:1,0,0,1\nBRF:1\nBRH:1\nend_of_record\n"
        f"SF:{pycov.ROOT / 'dv/rtl/CoherentCachePythonWrapper.sv'}\nDA:2,1\nend_of_record\n",
        encoding="utf-8",
    )
    dst = tmp_path / "out.info"
    pycov.product_only_info(src, dst)
    text = dst.read_text()
    assert product in text and "Wrapper" not in text
    assert "BRDA" not in text and "DA:1,3" in text


def _point(f, page, o, h, count):
    fields = {"f": f, "l": "120", "n": "46", "t": "branch", "page": page,
              "o": o, "S": "120", "h": h}
    body = "\x01".join(f"{k}\x02{v}" for k, v in fields.items())
    return f"C '\x01{body}' {count}\n"


def test_portable_points_match_across_tops(tmp_path):
    src = "rtl/directory/DirectoryController.sv"
    py = tmp_path / "py.dat"
    sv = tmp_path / "sv.dat"
    py.write_text(_point(str(pycov.ROOT / src), "v_branch/DirectoryController__T3", "cond_then",
                         "TOP.CoherentCachePythonWrapper_top.CoherentCachePythonWrapper.cache."
                         "directory_controller", 5))
    sv.write_text(_point("directory/DirectoryController.sv", "v_branch/DirectoryController__T4",
                         "cond_then", "CoherentCacheSubsystem_tb.dut.directory_controller", 0))
    a = pycov.read_portable_points(py, pycov.SUBSYSTEM_PREFIXES["coherent_python"])
    b = pycov.read_portable_points(sv, pycov.SUBSYSTEM_PREFIXES["sv_main"])
    assert set(a) == set(b) and len(a) == 1
