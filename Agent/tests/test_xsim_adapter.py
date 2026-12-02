"""sim/xsim.py의 XsimSim 검증.

앞의 6개는 run_tool을 가짜로 바꿔(monkeypatch) 조율 로직만 검증한다:
단계 순서, 중단 정책, 입력 검증, 생성 파일.
마지막 1개는 실제 Vivado로 끝까지 실행한다 (Vivado가 없으면 건너뜀).
"""

import os
import shutil
from pathlib import Path

import pytest

from core.models import StepResult
from sim.xsim import XsimSim


def _fake_run_tool(returncodes: dict[str, int]):
    """단계 이름별 종료 코드를 돌려주는 가짜 run_tool과, 호출된 단계 기록 리스트를 만든다."""
    calls: list[str] = []

    def fake(name, args, cwd, timeout=None):
        calls.append(name)
        return StepResult(
            name=name, cmd=[name, *args],
            returncode=returncodes.get(name, 0),
            stdout="", duration_s=0.0,
        )

    return fake, calls


@pytest.fixture
def src(tmp_path):
    """내용이 중요하지 않은 최소 소스 파일 하나."""
    p = tmp_path / "a.v"
    p.write_text("module a; endmodule\n")
    return p


def test_all_steps_run_in_order(tmp_path, src, monkeypatch):
    """모두 성공하면 xvlog -> xelab -> xsim 순서로 실행되고 중단 기록은 없다."""
    fake, calls = _fake_run_tool({})
    monkeypatch.setattr("sim.xsim.run_tool", fake)
    res = XsimSim().run([str(src)], "a", str(tmp_path / "w1"))
    assert calls == ["xvlog", "xelab", "xsim"]
    assert res.stopped_at is None


def test_stops_after_xvlog_failure(tmp_path, src, monkeypatch):
    """xvlog가 실패하면 xelab 이후는 실행하지 않는다 (실패한 컴파일 위의 파생 에러 방지)."""
    fake, calls = _fake_run_tool({"xvlog": 1})
    monkeypatch.setattr("sim.xsim.run_tool", fake)
    res = XsimSim().run([str(src)], "a", str(tmp_path / "w1"))
    assert calls == ["xvlog"]               # xelab은 실행되지 않아야 함
    assert res.stopped_at == "xvlog"


def test_stops_after_xelab_failure(tmp_path, src, monkeypatch):
    """xelab이 실패하면 xsim은 실행하지 않는다."""
    fake, calls = _fake_run_tool({"xelab": 1})
    monkeypatch.setattr("sim.xsim.run_tool", fake)
    res = XsimSim().run([str(src)], "a", str(tmp_path / "w1"))
    assert calls == ["xvlog", "xelab"]
    assert res.stopped_at == "xelab"


def test_missing_source_raises(tmp_path):
    """소스 파일이 없으면 호출 측 실수이므로 FileNotFoundError (DUT 결과가 아님)."""
    with pytest.raises(FileNotFoundError):
        XsimSim().run([str(tmp_path / "nope.v")], "a", str(tmp_path / "w1"))


def test_existing_workdir_raises(tmp_path, src):
    """이미 있는 작업 폴더는 거부한다 (이전 xsim.dir 재사용으로 에러가 가려지는 것을 방지)."""
    (tmp_path / "w1").mkdir()
    with pytest.raises(FileExistsError):
        XsimSim().run([str(src)], "a", str(tmp_path / "w1"))


def test_generated_files(tmp_path, src, monkeypatch):
    """files.f(절대경로), run.tcl(VCD 덤프 명령)이 만들어지고 RunResult.sources에 입력 소스가 기록된다."""
    fake, _ = _fake_run_tool({})
    monkeypatch.setattr("sim.xsim.run_tool", fake)
    wd = tmp_path / "w1"
    res = XsimSim().run([str(src)], "a", str(wd))
    assert [Path(s).name for s in res.sources] == ["a.v"]
    listed = (wd / "files.f").read_text(encoding="mbcs" if os.name == "nt" else "utf-8").splitlines()
    assert len(listed) == 1 and listed[0].startswith('"') and Path(listed[0].strip('"')).samefile(src)
    tcl = (wd / "run.tcl").read_text(encoding="utf-8")
    assert "open_vcd dump.vcd" in tcl and "run all" in tcl


def test_files_f는_공백이_있는_경로를_따옴표로_감싼다(tmp_path, monkeypatch):
    """1-5: 공백이 있는 경로가 xvlog -f에서 쪼개지지 않게 한 줄에 하나씩 따옴표로 감싼다."""
    d = tmp_path / "my rtl"
    d.mkdir()
    (d / "a.v").write_text("module a; endmodule\n")
    fake, _ = _fake_run_tool({})
    monkeypatch.setattr("sim.xsim.run_tool", fake)
    wd = tmp_path / "work dir"
    XsimSim().run([str(d / "a.v")], "a", str(wd))
    line = (wd / "files.f").read_text(encoding="mbcs" if os.name == "nt" else "utf-8").strip()
    assert line == f'"{(d / "a.v").resolve().as_posix()}"' and " " in line


@pytest.mark.skipif(shutil.which("xvlog") is None, reason="Vivado 없음")
def test_공백과_한글이_있는_경로에서도_xsim이_끝까지_돈다(tmp_path):
    """1-5 실제 Vivado: 공백과 한글이 있는 소스·작업 폴더에서도 PASS까지 간다 (수정 전에는 xvlog가 Can not find file)."""
    from core.analyzer import analyze
    root = Path(__file__).resolve().parents[1]
    d = tmp_path / "소스 폴더"
    d.mkdir()
    for f in list((root / "dut" / "sync_fifo" / "rtl").glob("*.v")) + [root / "dut" / "sync_fifo" / "tb" / "tb_sync_fifo_sc.v"]:
        shutil.copy(f, d / f.name)
    rr = XsimSim().run(sorted(str(p) for p in d.glob("*.v")), "sync_fifo_sc_tb", str(tmp_path / "work dir" / "run"))
    assert rr.stopped_at is None and analyze(rr).status == "PASS"



@pytest.mark.skipif(shutil.which("xvlog") is None, reason="Vivado 없음")
def test_async_fifo_end_to_end(tmp_path):
    """실제 Vivado로 async FIFO를 끝까지 실행: 세 단계 모두 종료 코드 0, 402ns에 $finish, VCD 생성."""
    root = Path(__file__).resolve().parents[1] / "Manual_test"
    names = ["async_fifo.v", "bin2gray.v", "fifo_ctrl.v", "fifo_mem.v", "synchronizer.v"]
    files = [str(root / "dut" / n) for n in names] + [str(root / "tb" / "tb_async_fifo.v")]
    res = XsimSim().run(files, "async_fifo_tb", str(tmp_path / "run"))
    assert res.stopped_at is None
    assert [s.returncode for s in res.steps] == [0, 0, 0]
    assert "$finish called at time : 402 ns" in res.steps[-1].stdout
    assert res.vcd_path is not None
