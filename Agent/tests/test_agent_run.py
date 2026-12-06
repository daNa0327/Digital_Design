"""Phase 8-3: run_agent (가짜 시뮬레이터 + 가짜 LLM, Vivado/네트워크 불필요).

확인 사항
- 입력 검사: RTL/TB 없음, TB 후보 여러 개, [TB] 마커 없음은 실행 불가. spec 없음, CHECK_FAIL 없음, 생성 TB는 경고.
- 시뮬레이션 PASS면 Agent 없이 끝, TIMEOUT이면 파형 끊김 경고, LLM 설정이 없으면 FAIL이어도 Agent를 돌리지 않는다.
- 등급: 검증된 수정(rerun PASS)이 있으면 verified, rtl_bug만 있으면 hypothesis(한 번 더 실행해 일치 여부), 그 밖은 unknown.
- 전송 실패(형식 오류 연속)는 1회 다시 실행한다.
- 리포트에 등급별 측정 신뢰도와 검증된 수정 diff가 들어간다.
"""

import json
from pathlib import Path

import pytest

from core.agent_run import RELIABILITY, classify, collect_input, render_report, run_agent, same_place
from core.evaluator import Judged
from llm import FakeLLM, LLMClient

BUGGY = "module a(input x, output y);\n  assign y = ~x;\nendmodule\n"
TB = ('module tb;\n  reg x; wire y;\n  a u(.x(x), .y(y));\n  initial begin\n'
      '    $display("CHECK_FAIL t=1 ns sig=y exp=1 got=0");\n    $display("[TB] PASS");\n    $display("[TB] FAIL: 1");\n'
      '  end\nendmodule\n')
FAIL_LOG = "CHECK_FAIL t=27 ns sig=y exp=1 got=0 (x=1)\nCHECKS total=10 mismatches=1\n[TB] FAIL: 1\n"
EMPTY = ("", "MALFORMED_FUNCTION_CALL")


class Runner:
    """a.v에 '~'가 있으면 FAIL (버그), 없으면 PASS. status를 고정하면 그 값으로."""
    def __init__(self, fixed=None):
        self.fixed, self.calls = fixed, []

    def __call__(self, files, top, workdir):
        self.calls.append(workdir)
        if self.fixed:
            return Judged(self.fixed, None, "## run all\n", 0.1, workdir, None)
        a = next(f for f in files if f.replace("\\", "/").endswith("/a.v"))
        bad = "~" in Path(a).read_text(encoding="utf-8")
        return Judged("FAIL" if bad else "PASS", "FAIL" if bad else "PASS",
                      FAIL_LOG if bad else "CHECKS total=10 mismatches=0\n[TB] PASS\n", 0.1, workdir, None)


def tool(name, **a):
    return json.dumps({"thought": "t", "action": "tool", "tool": name, "args": a})


def final(ids=(), line=2, verdict="rtl_bug"):
    rep = {"verdict": verdict, "location": {"file": "rtl/a.v", "line": line}, "summary": "s",
           "root_cause": "y is inverted", "evidence": [{"step": 1, "observation": "o"}],
           "fix_proposal_ids": list(ids), "confidence": "high"}
    return json.dumps({"thought": "d", "action": "final", "report": rep})


FIX = [tool("propose_fix", file="rtl/a.v", find="assign y = ~x;", replace="assign y = x;"),
       tool("rerun_sim", proposal_id=1)]


@pytest.fixture
def dut(tmp_path):
    d = tmp_path / "mydut"
    (d / "rtl").mkdir(parents=True)
    (d / "tb").mkdir()
    (d / "rtl" / "a.v").write_text(BUGGY)
    (d / "tb" / "tb_a_sc.v").write_text(TB)
    (d / "spec.md").write_text("y = x")
    return d


def go(dut, responses, runner=None, **kw):
    inp, problems, _ = collect_input(dut)
    assert not problems
    fake = FakeLLM(responses)
    res = run_agent(inp, runner or Runner(), LLMClient(fake), dut.parent / "work", **kw)
    return res, fake


# ---------------------------------------------------------------------------------------------
# 입력 검사
# ---------------------------------------------------------------------------------------------
def test_정상_입력은_통과하고_top과_spec을_찾는다(dut):
    inp, problems, warnings = collect_input(dut)
    assert problems == [] and inp.tb_top == "tb" and inp.dut_top == "a" and inp.spec == "y = x" and warnings == []


def test_실행을_막는_입력_문제(tmp_path, dut):
    assert "RTL이 없습니다" in collect_input(tmp_path / "none")[1][0]
    (dut / "tb" / "tb_a_sc.v").unlink()
    assert "TB가 없습니다" in collect_input(dut)[1][0]
    (dut / "tb" / "x.v").write_text(TB)
    (dut / "tb" / "y.v").write_text(TB)
    assert "여러 개" in collect_input(dut)[1][0]
    (dut / "tb" / "y.v").unlink()
    (dut / "tb" / "x.v").write_text("module tb; initial $finish; endmodule\n")
    assert "판정 마커" in collect_input(dut)[1][0]               # 2-4


def test_경고는_실행을_막지_않는다(dut):
    (dut / "spec.md").unlink()
    (dut / "tb" / "tb_a_sc.v").write_text(TB.replace("CHECK_FAIL", "MISMATCH"))
    inp, problems, warnings = collect_input(dut, generated_tb=True)
    assert inp and not problems
    assert any("spec.md" in w for w in warnings) and any("CHECK_FAIL" in w for w in warnings)
    assert any("생성한 TB" in w for w in warnings)


# ---------------------------------------------------------------------------------------------
# 실행과 등급
# ---------------------------------------------------------------------------------------------
def test_시뮬레이션_PASS면_Agent_없이_끝난다(dut):
    (dut / "rtl" / "a.v").write_text(BUGGY.replace("~", ""))
    inp, _, _ = collect_input(dut)
    res = run_agent(inp, Runner(), None, dut.parent / "work")
    assert res.tier == "pass" and res.runs == [] and "PASS" in render_report(res)


def test_TIMEOUT이면_파형이_끊겼다고_경고한다(dut):
    inp, _, _ = collect_input(dut)
    res = run_agent(inp, Runner(fixed="TIMEOUT"), None, dut.parent / "work")
    assert res.tier == "not_run" and any("중간에 끊긴" in w for w in res.warnings)          # 3-1


def test_LLM_설정이_없으면_FAIL이어도_Agent를_돌리지_않는다(dut):
    inp, _, _ = collect_input(dut)
    res = run_agent(inp, Runner(), None, dut.parent / "work")
    assert res.tier == "not_run" and res.sim["status"] == "FAIL" and "LLM 설정" in res.notes[0]


def test_검증된_수정이_있으면_verified이고_리포트에_diff와_신뢰도가_있다(dut):
    res, fake = go(dut, [tool("read_rtl", file="rtl/a.v")] + FIX + [final(ids=[1])])
    assert res.tier == "verified" and len(res.runs) == 1 and res.report["fix_proposal_ids"] == [1]
    md = render_report(res)
    assert "검증됨" in md and RELIABILITY["verified"] in md and "+  assign y = x;" in md


def test_가설이면_한_번_더_실행하고_일치_여부를_표시한다(dut):
    res, _ = go(dut, [tool("read_rtl", file="rtl/a.v"), final(),          # 1번째: 수정 없이 rtl_bug
                      tool("read_rtl", file="rtl/a.v"), final(line=3)])   # 2번째: 1줄 차이 -> 같은 위치
    assert res.tier == "hypothesis" and len(res.runs) == 2 and res.agreement is True
    md = render_report(res)
    assert RELIABILITY["hypothesis"] in md and "같은 위치" in md


def test_가설_재실행에서_검증된_수정을_찾으면_verified로_올린다(dut):
    res, _ = go(dut, [tool("read_rtl", file="rtl/a.v"), final(),
                      tool("read_rtl", file="rtl/a.v")] + FIX + [final(ids=[1])])
    assert res.tier == "verified" and res.final_run == 1 and "다시 실행해" in res.notes[-1]


def test_no_rerun이면_가설에서_재실행하지_않는다(dut):
    res, fake = go(dut, [tool("read_rtl", file="rtl/a.v"), final()], rerun_hypothesis=False)
    assert res.tier == "hypothesis" and len(res.runs) == 1 and res.agreement is None


def test_전송_실패는_한_번_다시_실행한다(dut):
    res, _ = go(dut, [EMPTY] * 9 + [tool("read_rtl", file="rtl/a.v")] + FIX + [final(ids=[1])])
    assert res.runs[0]["status"] == "format_errors" and res.tier == "verified" and "전송 실패" in res.notes[0]


def test_분류와_위치_비교():
    assert classify({"status": "final", "report": {"verdict": "unknown"}}) == "unknown"
    assert classify({"status": "max_steps", "report": None}) == "unknown"
    assert classify({"status": "final", "report": {"verdict": "tb_issue"}}) == "hypothesis"
    a = {"location": {"file": "rtl/a.v", "line": 10}}
    assert same_place(a, {"location": {"file": "rtl/a.v", "line": 12}})
    assert not same_place(a, {"location": {"file": "rtl/a.v", "line": 13}})
    assert not same_place(a, {"location": {"file": "rtl/b.v", "line": 10}}) and not same_place(None, a)


# ---------------------------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------------------------
def test_CLI_입력검사와_리포트_생성(dut, tmp_path, capsys, monkeypatch):
    from scripts import run_agent as cli
    assert cli.main([]) == 2 and "--dut" in capsys.readouterr().out
    monkeypatch.setattr("builtins.input", lambda prompt="": "")          # bat 더블클릭: 빈 입력이면 종료
    assert cli.main(["--ask"]) == 2 and "후보" in capsys.readouterr().out
    monkeypatch.setattr("builtins.input", lambda prompt="": f'"{dut}"')  # 따옴표 붙은 경로도 받는다
    assert cli.main(["--ask", "--check-only"]) == 0
    monkeypatch.setattr("builtins.input", lambda prompt="": f'﻿"{dut}"')  # PowerShell 파이프 입력의 BOM
    assert cli.main(["--ask", "--check-only"]) == 0
    assert cli.main(["--dut", str(dut), "--check-only"]) == 0
    out = tmp_path / "out"
    rc = cli.main(["--dut", str(dut), "--out", str(out)], runner=Runner(),
                  client=LLMClient(FakeLLM([tool("read_rtl", file="rtl/a.v")] + FIX + [final(ids=[1])])))
    assert rc == 0 and (out / "result.json").is_file() and "검증됨" in (out / "report.md").read_text(encoding="utf-8")
    assert json.loads((out / "result.json").read_text(encoding="utf-8"))["tier"] == "verified"


def test_make_mutant_dut는_변형_적용_폴더를_만들고_정답은_넣지_않는다(tmp_path):
    """scripts.make_mutant_dut: rtl(변형 적용)/tb/spec.md를 만들고, 변형 설명은 폴더 어디에도 없다. run_agent 입력 검사를 통과한다."""
    from scripts.make_mutant_dut import make_mutant_dut
    out, bug, applied = make_mutant_dut("spi", "B15", tmp_path / "m")
    assert (out / "rtl" / bug.file).read_text(encoding="utf-8").count(bug.replace) >= 1
    assert sorted(p.name for p in (out / "tb").iterdir()) == ["tb_spi_sc.v"] and (out / "spec.md").is_file()
    texts = [p.read_text(encoding="utf-8", errors="replace") for p in out.rglob("*") if p.is_file()]
    assert not any(bug.description in t or bug.id in t for t in texts)
    inp, problems, _ = collect_input(out)
    assert inp and not problems and inp.dut_top == "spi_system"
    with pytest.raises(ValueError):
        make_mutant_dut("spi", "B9", tmp_path / "x")                     # B9는 없음 (B09만 있음)


def test_run_agent는_한글_요약과_원인을_받고_평가_프롬프트는_그대로다(dut):
    """리포트는 summary_ko/root_cause_ko를 쓰고(없으면 영어), 한글 요청은 run_agent에서만 프롬프트에 들어간다."""
    from core.debug_protocol import build_system_prompt
    ko = json.loads(final(ids=[1]))
    ko["report"].update(summary_ko="y가 반전된다", root_cause_ko="assign y = ~x; 때문에 반전된다")
    res, fake = go(dut, [tool("read_rtl", file="rtl/a.v")] + FIX + [json.dumps(ko)])
    md = render_report(res)
    assert "- 요약: y가 반전된다" in md and "- 원인: assign y = ~x; 때문에 반전된다" in md
    specs = [{"name": "read_rtl", "description": "d", "input_schema": {"properties": {}}}]
    assert "summary_ko" not in build_system_prompt(specs) and "summary_ko" in build_system_prompt(specs, korean=True)


# ---------------------------------------------------------------------------------------------
# 8-37: 근거와 실제 재시뮬레이션 결과 대조
# ---------------------------------------------------------------------------------------------
def _run_with(evidence, status="FAIL", mismatches=81):
    sim = {"proposal_ids": [1], "status": status, "mismatches": mismatches}
    return {"report": {"evidence": [{"step": s, "observation": o} for s, o in evidence]},
            "turns": [{"step": 1, "assistant": json.dumps({"tool": "read_rtl"}), "observation": "{}"},
                      {"step": 2, "assistant": json.dumps({"tool": "rerun_sim"}), "observation": json.dumps(sim)},
                      {"step": 3, "assistant": "잘린 형식 오류 원문 {", "observation": "{}"}]}


@pytest.mark.parametrize("text,status,mm,want", [
    ("Rerunning simulation after the fix resulted in a PASS.", "FAIL", 81, {2: "FAIL, 불일치 81"}),   # B09
    ("rerun_sim passed with 0 mismatches out of 162 checks.", "PASS", 0, {}),
    ("rerun_sim still FAILs, so the root cause is incomplete.", "FAIL", 3, {}),
    ("rerun_sim passed with 0 mismatches.", "PASS", 4, {2: "PASS, 불일치 4"}),                 # 불일치 수가 다름
    ("The patch did not pass the testbench.", "FAIL", 3, {}),                                  # 부정어: 판단하지 않음
    ("Proposal 2 alone failed to compile (rd_gray_next undeclared).", "COMPILE_ERROR", None, {}),
    ("It passed some checks but failed others.", "PASS", 0, {}),                               # 두 상태: 애매
])
def test_근거의_재시뮬_결과가_실제와_다르면_표시한다(text, status, mm, want):
    from core.agent_run import evidence_conflicts
    assert evidence_conflicts(_run_with([(2, text)], status, mm)) == want


def test_재시뮬_단계가_아닌_근거는_대조하지_않는다():
    from core.agent_run import evidence_conflicts
    assert evidence_conflicts(_run_with([(1, "FIFO read PASSES through"), (3, "PASS")])) == {}
    assert evidence_conflicts({"report": None, "turns": []}) == {}


def test_리포트에_근거_불일치_경고가_실린다(dut):
    """B09 재현: 재시뮬 FAIL인데 근거가 PASS라고 쓰면 그 근거 옆에 실제 결과가 붙는다."""
    rep = {"verdict": "rtl_bug", "location": {"file": "rtl/a.v", "line": 2}, "summary": "s", "root_cause": "c",
           "evidence": [{"step": 2, "observation": "rerun_sim resulted in a PASS"}], "fix_proposal_ids": [],
           "confidence": "high"}
    flow = [tool("propose_fix", file="rtl/a.v", find="assign y = ~x;", replace="assign y = ~~x;"),
            tool("rerun_sim", proposal_id=1),
            json.dumps({"thought": "d", "action": "final", "report": rep})]
    res, _ = go(dut, flow, rerun_hypothesis=False)
    md = render_report(res)
    assert "step 2: rerun_sim resulted in a PASS — ⚠️ **실제 도구 결과와 다름 (실제: FAIL, 불일치 1)**" in md
